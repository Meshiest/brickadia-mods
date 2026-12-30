--!nonstrict
-- railroad_rampage's in-game tests on plain data: legs that can always be crossed and
-- always hold enough to build with, and the numbers upgrades change.

local Assets = require("./assets")
local Ailments = require("./ailments")
local Blocks = require("./blocks")
local Boss = require("./boss")
local Bridge = require("./bridge")
local Canyon = require("./canyon")
local Carry = require("./carry")
local Compactor = require("./compactor")
local Curve = require("./curve")
local Drones = require("./drones")
local Swarm = require("./swarm")
local Jukebox = require("./jukebox")
local Gunner = require("./gunner")
local Ground = require("./ground")
local Harvest = require("./harvest")
local Hunt = require("./hunt")
local Magnet = require("./magnet")
local Squads = require("./squads")
local Map = require("./map")
local Medic = require("./medic")
local Tips = require("./tips")
local Mobs = require("./mobs")
local Night = require("./night")
local Rng = require("./rng")
local Shop = require("./shop")
local State = require("./state")
local Track = require("./track")
local Train = require("./train")
local Tuning = require("./tuning")
local Works = require("./works")
local Stops = require("./stops")
local Guns = require("../define/guns") :: any
local toolColors = require("../define/tool_colors") :: any
local bombColors = require("../define/bomb_colors") :: any

-- Hills as plain data, in place of the voxel terrain. Trees stand here and there.
local function hills(seed: number)
	return function(x: number, y: number, near: number)
		local z = 2000 + 300 * math.sin(x / 1900 + seed) + 260 * math.sin(y / 1500 - seed)
		if z > near + 100 or z < near - 800 then
			return nil
		end
		return z, z - 6, math.sin(x * 12.9 + y * 78.2 + seed) > 0.93
	end
end

local function newPlan(seed: number)
	return Map.newPlan(seed, 0, 0, hills(seed)(80, 80, 2300), hills(seed))
end

-- How far a point is from the closest middle line of canyon row, in floor half widths.
local function across(x: number, y: number, row: number): number
	local best = math.huge
	for i = -8, 8 do
		local at = x + i * 80
		for side = -1, 1 do
			local line = Canyon.line(at, row, side)
			best = math.min(best, math.sqrt((at - x) ^ 2 + (line - y) ^ 2) / Canyon.half(at, row))
		end
	end
	return best
end

-- Long tests rest often, so a server with players doesn't stutter while they run.
local began = 0
local function breathe()
	if os.clock() - began > 0.003 then
		-- only a task can wait: without one, the tests go on at once
		pcall(task.wait)
		began = os.clock()
	end
end

-- Makes the first tiles of a run through a canyon, or says why it can't.
local function through(seed: number, count: number): (any, string?)
	local rng = Rng.new(seed)
	rng:next()
	local from = Canyon.start(rng)
	local row = Canyon.row(from.y)
	local function height(x: number, y: number): number
		local wall = across(x, y, row) > 1
		local z = 1800 + 130 * math.sin(x / 1500 + row) + (if wall then 500 else 0)
		-- rivers go underground at the walls
		return z + (if wall then 0 else (1350 - z) * Canyon.river(x, y))
	end
	local function square(x: number, y: number, near: number)
		local z = height(x, y)
		-- as in the world, there is nothing to see from inside of a wall
		if z > near + 100 or z < near - 800 then
			return nil
		end
		-- the land's own trees, which can't be counted on
		return z, z - 6, math.sin(x * 12.9 + y * 78.2 + seed) > 0.9
	end
	local ix, iy = Map.tileAt(from.x, from.y)
	local plan = Map.newPlan(seed, ix, iy, from.z, square, true, function(p)
		return height(p.x, p.y) > p.z
	end)
	local tries = 0
	while plan.made < count do
		breathe()
		if not Map.planNode(plan) then
			tries += 1
			if tries > 400 then
				return plan, `seed {seed}: the route stops at tile {plan.made}`
			end
		end
	end
	return plan, nil
end

-- Follows the route of a run through a canyon and says what is wrong with it.
local function canyon(seed: number, count: number): string?
	local plan, bad = through(seed, count)
	if bad then
		return bad
	end
	local row = plan.row
	-- twice the wood that the track and bridges up to each tile take has to grow before it
	local wood, uses = {}, 0
	for _, t in plan.tiles do
		if t.kind == "tree" then
			wood[t.node] = (wood[t.node] or 0) + Tuning.treeWood + (t.extra or 0)
		end
	end
	local grew = 0
	for n = 1, count do
		grew += wood[n] or 0
		uses += if n <= Tuning.startTiles then 0 elseif plan.path[n].wet then 2 else 1
		if grew < 2 * uses then
			return `seed {seed}: {grew} wood up to route tile {n}, which takes {uses}`
		end
	end
	local wet, crossed = 0, 0
	for n = 1, count do
		local p, q = plan.path[n], plan.path[n + 1]
		wet = if p.wet then wet + 1 else 0
		crossed += if wet == 1 then 1 else 0
		if n <= Tuning.startTiles and p.wet then
			return `seed {seed}: starts at a river`
		-- one that runs at a slant takes more tiles to cross
		elseif wet > 20 then
			return `seed {seed}: route tile {n} goes along a river`
		end
		local tile = plan.tiles[p.ix * 65536 + p.iy + 32768]
		if tile and (tile.kind == "boulder" or tile.kind == "wall") then
			return `seed {seed}: route tile {n} is solid`
		elseif across(p.ix * 160 + 80, p.iy * 160 + 80, row) > 0.95 then
			return `seed {seed}: route tile {n} is at a wall`
		elseif q.ix < p.ix then
			return `seed {seed}: route tile {n} turns back`
		end
	end
	if crossed == 0 then
		return `seed {seed}: no river to cross`
	end
	return nil
end

-- Counts what blocks the route of a run: the times there is something to clear on it, the
-- longest stretch without, and the cliffs that leave only a gap.
local function blocks(seed: number, count: number): (number, number, number)
	local function flat()
		return 1800, 1800, false
	end
	local plan = Map.newPlan(seed, 0, 0, 1800, flat)
	for _ = 1, count * 3 do
		if plan.made < count then
			Map.planNode(plan)
		end
	end
	local times, clear, longest, cliffs, before = 0, 0, 0, 0, false
	for n = Tuning.startTiles + 1, plan.made do
		local p = plan.path[n]
		local t = plan.tiles[p.ix * 65536 + p.iy + 32768]
		local full = t ~= nil and (t.kind == "tree" or t.kind == "rock")
		times += if full and not before then 1 else 0
		clear = if full then 0 else clear + 1
		longest, before = math.max(longest, clear), full
		cliffs += if plan.belts[n] and plan.belts[n].cliff then 1 else 0
	end
	return times, longest, cliffs
end

-- Makes the first nodes of a world as plain data and says what is wrong with it.
local function check(seed: number, count: number): string?
	local plan = newPlan(seed)
	local tally = { tree = 0, wild = 0, rock = 0, chest = 0 }
	for n = 1, count do
		-- a way that turns out blocked is tried again
		local made = Map.planNode(plan) or Map.planNode(plan) or Map.planNode(plan)
		if not made then
			return `the route stops at tile {n}`
		end
		for _, t in made do
			tally[t.kind] = (tally[t.kind] or 0) + 1
		end
	end
	for n = 1, count - Tuning.ribbon do
		local p, q = plan.path[n], plan.path[n + 1]
		local t = plan.tiles[p.ix * 65536 + p.iy + 32768]
		if not t then
			return `route tile {n} is missing`
		elseif t.kind == "boulder" or t.kind == "chest" or t.kind == "wall" then
			return `route tile {n} has a {t.kind}`
		elseif math.abs(p.ix - q.ix) + math.abs(p.iy - q.iy) ~= 1 then
			return `route tile {n} doesn't touch the next`
		end
	end
	local made = count - Tuning.startTiles
	if
		tally.tree * Tuning.treeWood + tally.wild * Tuning.wildWood < 1.5 * count
		or tally.rock * Tuning.rockOre < 1.5 * count
	then
		return "too little to build with"
	elseif tally.chest < made / Tuning.chestEvery / 2 then
		return "too few chests"
	end
	return nil
end

return function(T)
	local describe, it, expect = T.describe, T.it, T.expect

	describe("the crew", function()
		it("gets a faster train and more of everything", function()
			local now, speeds, crafts = State.now(), {}, {}
			local crew, speed = now.crew, now.speed
			local hits, first = {}, {}
			now.speed = nil
			for _, n in { 1, 4, 16 } do
				now.crew = n
				table.insert(speeds, State.trainSpeed())
				table.insert(first, State.firstMobTile())
				table.insert(crafts, State.craftSeconds())
				table.insert(hits, State.hits(Tuning.treeHits) + State.has("Tools"))
			end
			now.crew, now.speed = crew, speed
			expect(first[1] > first[2] and first[2] >= first[3] and first[3] >= 1).toBe(true)
			expect(speeds[1] < speeds[2] and speeds[2] < speeds[3]).toBe(true)
			expect(crafts[1] > crafts[2] and crafts[2] > crafts[3]).toBe(true)
			expect(speeds[3] < speeds[1] * 16).toBe(true)
			expect(hits[1] < hits[3] and hits[3] <= hits[1] * 3).toBe(true)
		end)

		it("gets a faster train and tougher trees farther on, however big it is", function()
			local now = State.now()
			local crew, speed, tiles, laid = now.crew, now.speed, now.tiles, now.laid
			local rows = {}
			now.speed = nil
			for _, n in { 1, 16 } do
				now.crew = n
				for _, far in { 0, 5, 1000 } do
					now.tiles, now.laid = far * Tuning.tilesPerLevel, far * Tuning.tilesPerLevel
					table.insert(rows, { State.trainSpeed(), State.hits(Tuning.treeHits) })
				end
			end
			now.crew, now.speed, now.tiles, now.laid = crew, speed, tiles, laid
			for i = 1, 4, 3 do
				expect(rows[i][1] < rows[i + 1][1]).toBe(true)
				expect(rows[i][2] < rows[i + 2][2]).toBe(true)
				expect(rows[i + 2][2] <= rows[i][2] * Tuning.hitsMost + Tuning.toolHits).toBe(true)
			end
		end)
	end)

	describe("the world", function()
		for batch = 0, 3 do
			it(`can always be crossed, with enough to build and find ({batch + 1})`, function()
				local bad = nil
				for seed = batch * 2 + 1, batch * 2 + 2 do
					bad = bad or check(seed * 7717, 80)
				end
				expect(bad).toBeNil()
			end)
		end
		for batch = 0, 3 do
			it(`leads along the canyons ({batch + 1})`, function()
				local bad = nil
				for seed = batch * 3 + 1, batch * 3 + 3 do
					bad = bad or canyon(seed * 5531, 150)
				end
				expect(bad).toBeNil()
			end)
		end
		it("goes on after it ended up high above the ground", function()
			local plan, bad = through(5, 40)
			expect(bad).toBeNil()
			local last = plan.path[#plan.path]
			last.top += 236
			local tries = 0
			while plan.made < 80 and tries < 400 do
				breathe()
				if not Map.planNode(plan) then
					tries += 1
				end
			end
			expect(plan.made).toBe(80)
		end)
		it("goes on after it ended up at the bottom of a river", function()
			local stuck = nil
			for seed = 1, 3 do
				local plan, bad = through(seed * 5531, 30)
				-- as far as the first river
				while not bad and not plan.path[#plan.path].wet and plan.made < 150 do
					breathe()
					Map.planNode(plan)
				end
				local last, tries, from = plan.path[#plan.path], 0, plan.made
				last.top, last.wet = last.top - 300, false
				while plan.made < from + 40 and tries < 400 do
					breathe()
					if not Map.planNode(plan) then
						tries += 1
					end
				end
				if bad or plan.made < from + 40 then
					stuck = `seed {seed}: stuck at tile {plan.made} of {from + 40}`
				end
			end
			expect(stuck).toBeNil()
		end)
		it("has ore and wood beside every start", function()
			local bad = nil
			for seed = 1, 8 do
				local plan, why = through(seed * 977, Tuning.startTiles)
				local ore, wood = Map.stock(plan)
				local rocks = 0
				for _, t in plan.tiles do
					rocks += if t.kind == "rock" then 1 else 0
				end
				if why or ore + wood > 0 or rocks * Tuning.rockOre < Tuning.startOre then
					bad = why or `seed {seed}: {rocks} rocks, {ore} ore and {wood} wood missing`
				end
			end
			expect(bad).toBeNil()
		end)
		it("blocks the way often, with things to clear and cliffs to pass", function()
			local bad = nil
			for seed = 1, 4 do
				local times, longest, cliffs = blocks(seed * 313, 100)
				if times < 6 or longest > 24 or cliffs < 1 then
					bad = `seed {seed}: {times} times, {longest} tiles clear, {cliffs} cliffs`
				end
			end
			expect(bad).toBeNil()
		end)
		it("comes out the same for the same seed", function()
			local a, b = newPlan(42), newPlan(42)
			local same = true
			for _ = 1, 20 do
				Map.planNode(a)
				Map.planNode(b)
			end
			for k, t in a.tiles do
				same = same
					and b.tiles[k] ~= nil
					and b.tiles[k].kind == t.kind
					and b.tiles[k].top == t.top
			end
			expect(same).toBe(true)
		end)

		it("can be followed forward everywhere, and back nowhere", function()
			for row = -20, 20 do
				for side = -1, 1 do
					for x = -20000, 20000, 80 do
						local climb = Canyon.line(x + 20, row, side)
							- Canyon.line(x - 20, row, side)
						local east = math.deg(math.atan2(climb, 40))
						local west = math.deg(math.atan2(-climb, -40))
						-- with room to go around things
						local spare = if east < 0 then -30 else 30
						if Canyon.back(0, east + spare) or not Canyon.back(0, west) then
							error(`row {row}, side {side}, x {x}: {east}`)
						end
					end
				end
			end
			-- track that leads back already can turn out of it, and not further
			expect(Canyon.back(150, 120)).toBe(false)
			expect(Canyon.back(150, 165)).toBe(true)
			expect(Canyon.back(-150, -120)).toBe(false)
		end)

		it("goes on below track that runs along the top of the canyon", function()
			local plan, bad = through(5, 40)
			expect(bad).toBeNil()
			local node, from = 40 - Tuning.ribbon, plan.path[40]
			for i = 1, 60 do
				local x, y = Map.center(from.ix + i, from.iy + 14)
				node = math.max(Map.nearest(plan, x, y, node) - Tuning.ribbon, node)
				local tries = 0
				while plan.made < node + Tuning.tilesAhead and tries < 60 do
					breathe()
					if not Map.planNode(plan) then
						tries += 1
					end
				end
			end
			local at = plan.path[node + Tuning.ribbon]
			expect(math.abs(at.ix - from.ix - 60) <= 6).toBe(true)
			expect(plan.made >= node + Tuning.tilesAhead).toBe(true)
		end)
	end)

	describe("the rails", function()
		it("run from end to end, as long as they look", function()
			local from = { x = 0, y = 0, z = 0, yaw = 0 }
			local straight = Curve.new(from, { x = 160, y = 0, z = 0, yaw = 0 })
			local pitch = math.deg(math.atan2(30, 160))
			local climb = Curve.new(
				{ x = 0, y = 0, z = 0, yaw = 0, pitch = pitch },
				{ x = 160, y = 0, z = 30, yaw = 0, pitch = pitch }
			)
			for _, f in { 0.2, 0.5, 0.9 } do
				local x, _, z = Curve.at(climb, f)
				expect(math.abs(z - x * 30 / 160) < 0.01).toBe(true)
			end
			local a = math.rad(22.5)
			local bend =
				Curve.new(from, { x = 160 * math.cos(a), y = 160 * math.sin(a), z = 0, yaw = 45 })
			local x, y, _, yaw = Curve.at(bend, 1)
			expect(math.abs(straight.length - 16) < 0.01).toBe(true)
			-- an arc of 45 degrees over the same chord
			expect(math.abs(bend.length - 16 * (math.pi / 8) / math.sin(math.pi / 8)) < 0.3).toBe(
				true
			)
			expect(math.abs(x - 160 * math.cos(a)) + math.abs(y - 160 * math.sin(a)) < 0.01).toBe(
				true
			)
			expect(math.abs(yaw - 45) < 1).toBe(true)
			local mx, my = Curve.at(straight, 0.25)
			expect(math.abs(mx - 40) < 0.5 and my == 0).toBe(true)
		end)
	end)

	describe("the shop", function()
		it("asks more for each wagon, and knows all that it sells", function()
			for n = 1, 12 do
				expect(Shop.priceOf(n + 1) > Shop.priceOf(n)).toBe(true)
			end
			for kind in Shop.WAGONS do
				expect(Train.NAMES[kind] ~= nil).toBe(true)
			end
		end)

		it("takes the wagon with the most votes, and any of those with as many", function()
			local votes = Shop.count({ a = 2, b = 2, c = 3 })
			expect(Shop.winner(votes, 0.99)).toBe(2)
			votes = Shop.count({ a = 1, b = 3 })
			expect(Shop.winner(votes, 0)).toBe(1)
			expect(Shop.winner(votes, 0.99)).toBe(3)
		end)

		it("never offers both wagons that are only for fun, nor one twice", function()
			local rng, seen = Rng.new(5), {}
			for _ = 1, 400 do
				local dealt, has = Shop.deal(rng, {}), {}
				for _, kind in dealt do
					expect(has[kind]).toBe(nil)
					has[kind], seen[kind] = true, true
				end
				expect(#dealt).toBe(3)
				expect(has.dj and has.passenger).toBeFalsy()
			end
			for kind in Shop.WAGONS do
				expect(seen[kind]).toBe(true)
			end
		end)

		it("offers no second wagon of those that a train needs only one of", function()
			local rng, turrets = Rng.new(6), 0
			local has = { mint = true, dj = true, magnet = true, turret = true }
			for _ = 1, 300 do
				for _, kind in Shop.deal(rng, has) do
					expect(kind == "mint" or kind == "dj" or kind == "magnet").toBe(false)
					turrets += if kind == "turret" then 1 else 0
				end
			end
			expect(turrets > 0).toBe(true)
		end)
	end)

	describe("zombies", function()
		it("come sooner and in bigger packs farther on and with more players", function()
			local now = State.now()
			local tiles, crew, eased = now.tiles, now.crew, now.eased
			now.tiles, now.crew, now.eased = 0, 1, 0
			local seconds, size = State.packSeconds(0.5), State.packSize(0.5)
			now.tiles = 3 * Tuning.tilesPerLevel
			local far, farSize = State.packSeconds(0.5), State.packSize(0.5)
			now.crew = 4
			local many, manySize = State.packSeconds(0.5), State.packSize(0.5)
			now.tiles = 100 * Tuning.tilesPerLevel
			local last, lastSize = State.packSeconds(1), State.packSize(1)
			now.tiles, now.crew, now.eased = tiles, crew, eased
			expect(far < seconds and many < far).toBe(true)
			expect(farSize > size and manySize > farSize).toBe(true)
			expect(last).toBe(Tuning.packLeastSeconds)
			expect(lastSize).toBe(Tuning.packMost)
		end)

		it("have room for more of them with a crowd of players", function()
			local now = State.now()
			local crew = now.crew
			now.crew = 1
			local few = State.mostMobs()
			now.crew = 4 * Tuning.crowdPlayers
			local many = State.mostMobs()
			now.crew = crew
			expect(few).toBe(Tuning.mostMobs)
			expect(many > few).toBe(true)
		end)
	end)

	describe("the wagons that work", function()
		it("let the magnet pull only what fits on the train, and no gold", function()
			local function pulled(wood: number): string
				local piles = {
					{ kind = "wood", n = 5, d = 300 },
					{ kind = "wood", n = 4, d = 100 },
					{ kind = "gold", n = 1, d = 200 },
					{ kind = "health", n = 1, d = 250 },
				}
				local out = {}
				for _, pile in Magnet.pick(piles, { wood = wood, ore = 0, track = 0 }) do
					table.insert(out, pile.kind .. pile.n)
				end
				return table.concat(out, " ")
			end
			expect(pulled(9)).toBe("wood4 health1 wood5")
			expect(pulled(8)).toBe("wood4 health1")
			expect(pulled(3)).toBe("health1")
			expect(pulled(0)).toBe("health1")
		end)
		it("turn the turret the short way around", function()
			expect(Works.turn(170, -170)).toBe(190)
			expect(Works.turn(-170, 170)).toBe(-190)
			expect(Works.turn(725, 10)).toBe(730)
			expect(Works.turn(0, 90)).toBe(90)
		end)

		it("have numbers for each level that they can reach", function()
			expect(#Tuning.teslaTargets).toBe(#Train.UPGRADES.tesla.prices + 1)
			expect(#Tuning.brakeSeconds).toBe(#Train.UPGRADES.brake.prices + 1)
			expect(#Tuning.converts).toBe(#Train.UPGRADES.converter.prices + 1)
			expect(#Tuning.turretPower).toBe(#Train.UPGRADES.turret.prices + 1)
			expect(#Tuning.mintTrack).toBe(#Train.UPGRADES.mint.prices + 1)
			expect(#Tuning.compacts).toBe(#Train.UPGRADES.compactor.prices + 1)
			expect(#Tuning.compactSeconds).toBe(#Tuning.compacts)
		end)

		it("make track that costs the same all the way", function()
			local now = State.now()
			local tiles, first = now.tiles, State.trackCost()
			now.tiles = 5000
			local last = State.trackCost()
			now.tiles = tiles
			expect(last).toBe(first)
		end)

		it("take wood and ore to brake", function()
			local store = Train.store()
			local wood, ore = store.wood, store.ore
			local w = { load = { level = 0 } }
			store.wood, store.ore = Tuning.brakeCost - 1, Tuning.brakeCost
			local poor = Works.brake(w)
			store.wood = Tuning.brakeCost
			local seconds = Works.brake(w)
			local left = store.wood + store.ore
			store.wood, store.ore = wood, ore
			expect(poor).toBeNil()
			expect(seconds).toBe(Tuning.brakeSeconds[1])
			expect(left).toBe(0)
		end)

		it("press wood into blocks, and lose none of it", function()
			local wagons = Train.wagons()
			local load = { level = 0, loose = { wood = 0, ore = 0 }, blocks = Blocks.new() }
			local w = { kind = "compactor", grid = { alive = false }, load = load }
			table.insert(wagons, w)
			local put, wrong = Train.put(w, "wood", 12), Train.put(w, "track", 1)
			local made = 0
			for _ = 1, 4 do
				made += Compactor.work(Tuning.compactSeconds[1])
			end
			table.remove(wagons, table.find(wagons, w))
			expect(put).toBe(12)
			expect(wrong).toBe(0)
			expect(made).toBe(2)
			expect(load.loose.wood).toBe(12 - 2 * Tuning.compacts[1])
			expect(load.blocks.wood.has).toBe(2 * Tuning.compacts[1])
		end)

		it("open the blocks only once nothing loose is left", function()
			local lots = Blocks.new()
			Blocks.add(lots.wood, 3, 15)
			expect(Blocks.saved(lots, "wood", 20)).toBe(12)
			expect(Blocks.saved(lots, "wood", 15)).toBe(12)
			-- one of the three is open now, and still takes the room of one
			expect(Blocks.saved(lots, "wood", 11)).toBe(8)
			local n, has = Blocks.take(lots.wood, 2)
			expect(n).toBe(2)
			expect(has + lots.wood.has).toBe(11)
			expect(Blocks.saved(lots, "wood", 0)).toBe(0)
		end)

		it("mint gold only from enough track", function()
			local wagons, now = Train.wagons(), State.now()
			local gold, earned = now.gold, now.earned
			local w = { kind = "mint", grid = { alive = false }, load = { level = 0, supply = 0 } }
			table.insert(wagons, w)
			local put = Train.put(w, "track", 99)
			local wrong = Train.put(w, "wood", 1)
			w.load.supply = Tuning.mintTrack[1] + 1
			local made = 0
			for _ = 1, 3 do
				made += Works.mint(Tuning.mintSeconds)
			end
			table.remove(wagons, table.find(wagons, w))
			local got = now.gold - gold
			now.gold, now.earned = gold, earned
			expect(put).toBe(Tuning.mintMost)
			expect(wrong).toBe(0)
			expect(got).toBe(made)
			expect(w.load.supply < Tuning.mintTrack[1]).toBe(true)
		end)
	end)

	describe("tuning", function()
		it("changes during a run, and refuses what can't work", function()
			local was = Tuning.crewMobs
			Tuning.set("crewMobs", was + 1)
			local set, listed = Tuning.crewMobs, Tuning.changed()
			Tuning.set("crewMobs", was)
			expect(set).toBe(was + 1)
			expect(string.find(listed, "crewMobs", 1, true) ~= nil).toBe(true)
			for _, bad in
				{
					{ "crewMob", 1 },
					{ "crewMobs", "1" },
					{ "crewMobs", -1 },
					{ "crewMobs", 0 / 0 },
					{ "payTiles", 0 },
					{ "restartSeconds", 0 },
					{ "tileUnits", 200 },
					{ "bombUnits", { 1, 2 } },
				}
			do
				expect(pcall(Tuning.set, bad[1], bad[2])).toBe(false)
			end
			expect(Tuning.crewMobs).toBe(was)
		end)

		it("lets the train start gently", function()
			local now = State.now()
			local speed, tiles = now.speed, now.tiles
			now.speed, now.tiles = nil, 0
			local first = State.trainSpeed()
			now.tiles = Tuning.gentleTiles
			local later = State.trainSpeed()
			now.speed, now.tiles = speed, tiles
			expect(first < later).toBe(true)
		end)

		it("knows how long the track lasts while the train gets up to speed, and brakes", function()
			local now, wagons, tile = State.now(), Train.wagons(), Tuning.tileUnits / 10
			local speed, tiles = now.speed, now.tiles
			-- how long a train takes that goes tile by tile
			local function drive(from: number, count: number): number
				local seconds = 0
				for n = from, from + count - 1 do
					now.tiles = n
					seconds += tile / State.trainSpeed()
				end
				now.tiles = from
				return seconds
			end
			now.speed = nil
			for _, from in { 0, 7, Tuning.gentleTiles, 200 } do
				for _, count in { 3, 12, 40 } do
					local seconds = drive(from, count)
					expect(math.abs(State.secondsFor(count * tile) - seconds) < 0.001).toBe(true)
				end
			end
			expect(State.secondsFor(0)).toBe(0)
			local w = { kind = "brake", load = { slowUntil = os.clock() + 20 } }
			table.insert(wagons, w)
			now.speed = 10
			local share = Tuning.brakeShare
			-- all of it with the brake, the brake for a part of it, and a brake that is over after a wait
			local short, long = Works.secondsFor(30 * share, 0), Works.secondsFor(1000, 0)
			local waited = Works.secondsFor(1000, 25)
			table.remove(wagons, table.find(wagons, w))
			now.speed, now.tiles = speed, tiles
			expect(math.abs(short - 3) < 0.05).toBe(true)
			expect(math.abs(long - (100 + 20 * (1 - share))) < 0.05).toBe(true)
			expect(math.abs(waited - 125) < 0.05).toBe(true)
		end)

		it("gets faster with every piece of track that players lay", function()
			local now = State.now()
			local crew, speed, tiles, laid = now.crew, now.speed, now.tiles, now.laid
			now.speed, now.tiles = nil, Tuning.gentleTiles
			local rows = {}
			for _, n in { 1, 4, 16 } do
				now.crew, now.laid = n, 0
				local row = { State.trainSpeed() }
				for _ = 1, 60 do
					State.lay(1)
					table.insert(row, State.trainSpeed())
				end
				State.lay(-1)
				table.insert(rows, { row = row, back = State.trainSpeed() })
				now.laid = 100000
				table.insert(rows[#rows], State.trainSpeed())
			end
			now.laid = 0
			State.lay(-1)
			local least = now.laid
			now.crew, now.speed, now.tiles, now.laid = crew, speed, tiles, laid
			for _, r in rows do
				for i = 2, #r.row do
					expect(r.row[i] > r.row[i - 1]).toBe(true)
				end
				expect(math.abs(r.back - r.row[60]) < 0.0001).toBe(true)
				expect(r[1] / r.row[1] <= Tuning.speedMost + 0.001).toBe(true)
			end
			-- at first one player gains the most, and larger groups are still faster
			for i = 1, 2 do
				local one, more = rows[i].row, rows[i + 1].row
				expect(one[20] / one[1] > more[20] / more[1]).toBe(true)
				expect(one[20] < more[20]).toBe(true)
			end
			expect(least).toBe(0)
		end)

		it("gives one player two minutes at first, and no long wait with a few tracks", function()
			local now, piece = State.now(), Tuning.pieceUnits / 10
			local crew, speed, tiles, laid = now.crew, now.speed, now.tiles, now.laid
			now.crew, now.speed, now.tiles = 1, nil, 0
			local ahead = 3 * Tuning.tileUnits / 10 - Tuning.noseStuds
			local last, rows = 0, {}
			for n = 0, 19 do
				now.laid = n
				table.insert(rows, State.secondsFor(ahead + n * piece))
			end
			now.crew, now.speed, now.tiles, now.laid = crew, speed, tiles, laid
			for _, seconds in rows do
				-- each track is worth laying
				expect(seconds > last).toBe(true)
				last = seconds
			end
			expect(rows[1] >= 120).toBe(true)
			expect(last <= 420).toBe(true)
		end)
	end)

	describe("train stops", function()
		it("come at a set distance, and end by vote or time", function()
			local every, seconds = State.rule().stopEvery, State.rule().stopSeconds
			-- not in the middle of one that players are in
			if Stops.on() or every == 0 then
				return
			end
			local before = Stops.next()
			Stops.reset()
			local first = Stops.next()
			local long = Stops.begin(100, every)
			local second, left = Stops.next(), Stops.left(110)
			local new, again = Stops.vote("a"), Stops.vote("a")
			Stops.vote("gone")
			local votes, needed = Stops.count({ "a", "b", "c" })
			Stops.finish()
			local late = Stops.vote("b")
			Stops.reset()
			if before > every then
				Stops.begin(0, before - every)
				Stops.finish()
			end
			expect(first).toBe(every)
			expect(second).toBe(2 * every)
			expect(long).toBe(seconds)
			expect(left).toBe(math.max(seconds - 10, 0))
			expect(new and not again and not late).toBe(true)
			expect(votes).toBe(1)
			expect(needed).toBe(2)
			expect(Stops.next()).toBe(before)
		end)
	end)

	describe("track ahead of the train", function()
		it("brings more enemies once there is plenty, up to a limit", function()
			local studs = Tuning.pieceUnits / 10
			expect(State.spare(Tuning.spareTrack * studs)).toBe(0)
			local some = State.spare((Tuning.spareTrack + 10) * studs)
			expect(some > 0 and some < Tuning.spareMost).toBe(true)
			expect(State.spare(1000 * studs)).toBe(Tuning.spareMost)
		end)
	end)

	describe("guns", function()
		it("are unlocked for everyone, and raised by each player", function()
			local now = State.now()
			local before, own, gold, earned = now.guns, now.own, now.gold, now.earned
			now.guns, now.own, now.gold, now.earned = { true }, {}, 0, 1000
			local only, cheap = State.nextGun("a"), State.price("Gun", "a") or 0
			local found = State.unlockGun(0)
			State.pickGun("a", State.nextGun("a"))
			local kind, level = State.gunOf("a")
			local dear = State.price("Gun", "a") or 0
			local bought = State.buy("Gun", "a")
			State.buy("Gun", "a")
			local _, raised = State.gunOf("a")
			local other, others = State.gunLevel("a", 1), State.gunLevel("b", 1)
			for _ = 1, #Guns.RARITIES do
				State.buy("Gun", "a")
			end
			local _, most = State.gunOf("a")
			local price = State.price("Gun", "a")
			while State.unlockGun(0.99) do
			end
			local all = State.gunCount()
			now.guns = { true }
			local locked = State.gunOf("a")
			State.pickGun("a", nil)
			now.guns, now.own, now.gold, now.earned = before, own, gold, earned
			expect(only).toBe(1)
			expect(found).toBe(2)
			expect(kind).toBe(2)
			expect(level).toBe(1)
			expect(bought).toBe(true)
			expect(raised).toBe(3)
			-- each kind is raised on its own
			expect(other).toBe(1)
			expect(others).toBe(1)
			expect(most).toBe(#Guns.RARITIES)
			expect(price).toBeNil()
			expect(dear > cheap).toBe(true)
			expect(all).toBe(#Guns.GUNS)
			expect(locked).toBe(1)
		end)

		it("are as strong as the others of their rarity, times their boost", function()
			for kind, gun in Guns.GUNS do
				for level, rarity in Guns.RARITIES do
					local does = State.gunPower(kind, level) * gun.perSecond
					expect(math.abs(does - rarity.perSecond * (gun.boost or 1)) < 0.001).toBe(true)
					local k, l = Assets.gunOf(Assets.guns[kind][level])
					expect(k == kind and l == level).toBe(true)
				end
			end
		end)

		it("fire ammo that players can have", function()
			for _, gun in Guns.GUNS do
				for level, rarity in Guns.RARITIES do
					local ammo = Content.WeaponResource.Get(Guns.ammoOf(gun, level))
					expect(ammo ~= nil).toBe(true)
					for _, p in Game.Players() do
						local c = p.character
						if c and c.alive and not c.dead then
							-- at least enough for one whole magazine
							local least = if gun.magazine then Guns.shots(gun, rarity) else 1
							expect(c:GetResourceMax(ammo) >= least).toBe(true)
						end
					end
				end
			end
		end)

		it("hold more shots in each rarity", function()
			for _, gun in Guns.GUNS do
				for level = 2, #Guns.RARITIES do
					local a, b = Guns.RARITIES[level - 1], Guns.RARITIES[level]
					expect(Guns.shots(gun, b) > Guns.shots(gun, a)).toBe(true)
				end
				expect(Guns.shots(gun, Guns.RARITIES[1])).toBe(gun.magazine or gun.reserve)
			end
		end)
	end)

	describe("the night", function()
		it("has crickets from before sunset to dawn", function()
			for hour, on in { [0] = true, [5.9] = true, [6] = false, [12] = false, [17.2] = true } do
				expect(Night.hasCrickets(hour)).toBe(on)
			end
		end)

		it("fades its sounds in and out", function()
			local volume = 0
			for _ = 1, 10 do
				volume = Night.fade(volume, 1, 0.2)
			end
			expect(volume > 0.2 and volume < 0.8).toBe(true)
			expect(Night.fade(0.9, 1, 60)).toBe(1)
			expect(Night.fade(0.1, 0, 60)).toBe(0)
		end)
	end)

	describe("enemies", function()
		it("have a gun, health, damage, and a pace for each tier", function()
			local n = #Tuning.tierLevels
			expect(#Mobs.ARMS).toBe(n)
			expect(#Tuning.tierHealth).toBe(n)
			expect(#Tuning.tierHarm).toBe(n)
			expect(#Tuning.tierPace).toBe(n)
			expect(Mobs.tier(0, 0)).toBe(1)
			expect(Mobs.tier(Tuning.tierLevels[3], 1)).toBe(3)
			expect(Mobs.tier(Tuning.tierLevels[3], 0)).toBe(2)
			expect(Mobs.tier(999, 1)).toBe(n)
		end)

		it("wait at the start of a run for a crew of 20 or more", function()
			local now = State.now()
			local crew, waves = now.crew, {}
			for i, n in { 19, 20, 30 } do
				now.crew = n
				local zombies, brutes = State.opening()
				waves[i] = zombies + brutes
			end
			now.crew = crew
			expect(waves[1]).toBe(0)
			for i = 2, 3 do
				expect(waves[i] > waves[i - 1]).toBe(true)
			end
		end)

		it("slow players with frost, and burn them once a second with fire", function()
			expect(Ailments.give("a", "frost", 100)).toBe(true)
			expect(Ailments.give("a", "frost", 101)).toBe(false)
			expect(Ailments.pace("a", 102)).toBe(Tuning.frostPace)
			expect(Ailments.pace("a", 101 + Tuning.frostSeconds)).toBe(1)
			Ailments.give("a", "fire", 100)
			local burns = 0
			for i = 0, 80 do
				burns += if Ailments.burns("a", 100 + i / 4) then 1 else 0
			end
			expect(burns).toBe(Tuning.fireSeconds)
			Ailments.give("a", "fire", 200)
			Ailments.cure("a")
			expect(Ailments.burns("a", 202)).toBe(false)
		end)

		it("leave riders alone, unless they are more than half", function()
			local riding = { a = true, b = true }
			expect(#Hunt.prey({ "a", "b", "c", "d" }, riding)).toBe(2)
			expect(#Hunt.prey({ "a", "b", "c" }, riding)).toBe(3)
			expect(#Hunt.prey({ "a" }, riding)).toBe(1)
			expect(#Hunt.prey({ "c", "d" }, {})).toBe(2)
		end)

		it("come for players who stand still, and then for those left alone", function()
			local still, calm = Tuning.huntStillSeconds, Tuning.huntCalmSeconds
			expect(Hunt.pick({ { still = still - 1, calm = calm - 1 } })).toBeNil()
			local players = {
				{ still = 0, calm = calm + 5 },
				{ still = 0, calm = calm + 50 },
				{ still = 0, calm = 0 },
			}
			expect(Hunt.pick(players)).toBe(2)
			players[3].still = still + 1
			expect(Hunt.pick(players)).toBe(3)
		end)
		it("are stuck under rails that are too low to walk under", function()
			local rails = { { x = 0, y = 0, z = 100 } }
			local function stuck(z: number): boolean
				return Mobs.squeezed({ x = 0, y = 0, z = z }, 1, rails) ~= nil
			end
			expect(stuck(100)).toBe(true)
			expect(stuck(50)).toBe(true)
			-- on top of the track, and far below a bridge
			expect(stuck(145)).toBe(false)
			expect(stuck(-100)).toBe(false)
		end)
		it("come back when they are far away and get no closer", function()
			local limit, gain = Tuning.strayUnits, Tuning.strayGain
			local far, late = limit + 1000, Tuning.straySeconds + 1
			local was, gone = Mobs.behind(nil, far, limit, 0)
			expect(gone).toBe(false)
			expect(select(2, Mobs.behind(was, far, limit, late))).toBe(true)
			-- one that comes closer is on its way, and one that is close is never left behind
			expect(select(2, Mobs.behind(was, far - gain - 1, limit, late))).toBe(false)
			expect(Mobs.behind(was, limit - 1, limit, late)).toBeNil()
		end)
		it("have guns that the game knows, and better ones farther on", function()
			local now = State.now()
			local tiles, eased, seen = now.tiles, now.eased, {}
			now.eased = 0
			for i, arms in Mobs.ARMS do
				expect(Content.Weapon.Get(arms.weapon) ~= nil).toBe(true)
				local from = Tuning.tierLevels[i]
				seen[i] = Mobs.tier(from, 1) == i and Mobs.tier(from, 0) == math.max(i - 1, 1)
			end
			now.tiles = 0
			local first = State.harm()
			now.tiles = 100 * Tuning.tilesPerLevel
			local last = State.harm()
			now.tiles, now.eased = tiles, eased
			for i in Mobs.ARMS do
				expect(seen[i]).toBe(true)
			end
			expect(first).toBe(1)
			expect(last).toBe(Tuning.harmMost)
		end)

		it("ease off slowly when several players die, and come back slowly", function()
			local now = State.now()
			local before = { crew = now.crew, eased = now.eased, easedAt = now.easedAt }
			local falls = now.falls
			now.crew, now.eased, now.easedAt, now.falls = 4, 0, nil, {}
			local clock = 1000
			local function pass(seconds: number): number
				for _ = 1, seconds do
					clock += 1
					State.ease(clock)
				end
				return State.tough()
			end
			State.fell("a", clock)
			local one = pass(20)
			State.fell("b", clock)
			local soon = pass(10)
			State.fell("a", clock)
			State.fell("b", clock)
			local least = pass(Tuning.easeSeconds)
			local back = pass(Tuning.easeFallSeconds + Tuning.hardenSeconds + 5)
			now.crew, now.eased, now.easedAt = before.crew, before.eased, before.easedAt
			now.falls = falls
			expect(one).toBe(1)
			expect(soon < 1 and soon > least).toBe(true)
			expect(math.abs(least - (1 - Tuning.easeMost)) < 0.001).toBe(true)
			expect(back).toBe(1)
		end)
	end)

	describe("bridges", function()
		it("go straight on, up, or down, the way the player looks", function()
			local function climb(degrees: number): number
				local a = math.rad(degrees)
				return Bridge.climb(Vector3(math.cos(a), 0, math.sin(a)))
			end
			expect(climb(0)).toBe(0)
			expect(climb(-15)).toBe(0)
			expect(climb(30) > 0).toBe(true)
			expect(climb(-40) < 0).toBe(true)
			expect(climb(85)).toBe(-climb(-85))
		end)

		it("follow the way the player looks without jumps", function()
			local function climb(degrees: number): number
				local a = math.rad(degrees)
				return Bridge.climb(Vector3(math.cos(a), 0, math.sin(a)))
			end
			local most = 0
			for degrees = -80, 80, 0.5 do
				most = math.max(most, math.abs(climb(degrees + 0.5) - climb(degrees)))
			end
			expect(most > 0 and most < 2).toBe(true)
		end)

		it("come up under those who stand in them, and not under those who build them", function()
			local at, ahead = Vector3(1000, 500, 0), Vector2(0.6, 0.8)
			expect(Bridge.covers(at, ahead, at)).toBe(true)
			expect(Bridge.covers(at, ahead, Vector3(1000 - 0.6 * 150, 500 - 0.8 * 150, 60))).toBe(
				true
			)
			expect(Bridge.covers(at, ahead, Vector3(1000 - 0.6 * 240, 500 - 0.8 * 240, 60))).toBe(
				false
			)
			expect(Bridge.covers(at, ahead, Vector3(1000 - 0.8 * 240, 500 + 0.6 * 240, 60))).toBe(
				false
			)
		end)

		it("take the height of rails nearby without jumps", function()
			local rails = Vector3(0, 0, 60)
			expect(Bridge.base(0, nil, 0, 0)).toBe(0)
			expect(Bridge.base(20, rails, 100, 0)).toBe(60)
			expect(Bridge.base(20, rails, 900, 0)).toBe(20)
			expect(Bridge.base(-200, rails, 100, 0)).toBe(-200)
			local most = 0
			for i = 0, 200 do
				local x, feet = i * 5, i - 80
				most = math.max(
					most,
					math.abs(Bridge.base(20, rails, x + 5, 0) - Bridge.base(20, rails, x, 0))
				)
				most = math.max(
					most,
					math.abs(Bridge.base(feet + 1, rails, 0, 0) - Bridge.base(feet, rails, 0, 0))
				)
			end
			expect(most < 4).toBe(true)
		end)
	end)

	describe("the bay of a crafter", function()
		it("fills up with the track that is ready", function()
			expect(Train.layers(0, 6)).toBe(0)
			expect(Train.layers(1, 6)).toBe(1)
			expect(Train.layers(6, 6)).toBe(6)
			expect(Train.layers(1, 30)).toBe(1)
			expect(Train.layers(15, 30)).toBe(3)
			expect(Train.layers(9, 6)).toBe(6)
			expect(Train.layers(0, 0)).toBe(0)
		end)
	end)

	describe("a boss", function()
		-- how long one lasts when some of the players fire all the time, twice as hard as counts
		local function lasts(players: number, firing: number, perSecond: number): number
			local left, shares, now = Boss.health(players * perSecond), {}, 0
			while left > 0 and now < 600 do
				now += 0.5
				for i = 1, firing do
					left -= Boss.allow(shares, tostring(i), perSecond, perSecond, now)
				end
			end
			return now
		end

		it("lasts as long with any guns, and longer when fewer players fire", function()
			for _, rarity in Guns.RARITIES do
				local most, half = lasts(35, 28, rarity.perSecond), lasts(35, 14, rarity.perSecond)
				local seconds = Tuning.bossSeconds
				expect(math.abs(most - seconds) <= 4).toBe(true)
				expect(math.abs(half - 2 * seconds) <= 5).toBe(true)
			end
		end)
	end)

	describe("a giant", function()
		it("takes a crew no longer than somebody alone", function()
			local alone = Boss.giant(100, 1)
			for players = 2, 35 do
				local health = Boss.giant(100, players)
				expect(health > Boss.giant(100, players - 1)).toBe(true)
				expect(health / players < alone).toBe(true)
			end
		end)

		it("has as much health as its players' guns are strong", function()
			expect(Boss.giant(200, 3)).toBe(2 * Boss.giant(100, 3))
		end)
	end)

	describe("the jukebox", function()
		it("sells every song once, for more and more gold", function()
			local n, last = 2, 0
			while Jukebox.price(n) do
				local price = Jukebox.price(n) or 0
				expect(price > last).toBe(true)
				n, last = n + 1, price
			end
			expect(n).toBe(#Jukebox.SONGS)
			for i in Jukebox.SONGS do
				expect(Jukebox.asset(i) ~= nil).toBe(true)
			end
		end)
	end)

	describe("big enemies", function()
		it("take several players as long as they have the same guns", function()
			local five = Boss.together(5 * 100, 5, 10)
			expect(Boss.together(30 * 100, 30, 10)).toBe(five)
			expect(Boss.together(100, 1, 10)).toBe(five / 5)
			expect(Boss.alone(30 * 100, 30, 1)).toBe(Boss.alone(100, 1, 1))
			-- the shortest fight is a part of the longest, whatever the gun
			expect(Boss.least(1100, 1, 1) < Boss.alone(1100, 1, 1)).toBe(true)
			expect(Boss.least(30 * 100, 30, 1)).toBe(Boss.least(100, 1, 1))
		end)
	end)

	describe("drones", function()
		it("come from a level on, and slow down where they are going", function()
			expect(Drones.most(0)).toBe(0)
			expect(Drones.most(Drones.KINDS.gun.level)).toBe(1)
			expect(Drones.most(1000)).toBe(Tuning.dronesMost)
			local far = Drones.toward(Vector3(0, 0, 0), Vector3(9000, 0, 0), 500)
			local near = Drones.toward(Vector3(0, 0, 0), Vector3(10, 0, 0), 500)
			expect(math.round(far.x)).toBe(500)
			expect(near.x > 0 and near.x < 50).toBe(true)
		end)

		it("sound higher when they fly fast, and die down when they fall", function()
			local still, fast = Drones.hum(0, false, nil, 0), Drones.hum(1, false, nil, 0)
			expect(fast > still and Drones.hum(9, false, nil, 0) == fast).toBe(true)
			expect(Drones.hum(1, true, nil, 0) < fast).toBe(true)
			expect(Drones.hum(1, false, 1, 0) < Drones.hum(1, false, 0.2, 0)).toBe(true)
			expect(Drones.hum(1, false, 60, 0) > 0).toBe(true)
		end)
	end)

	describe("the branches", function()
		it("leave a canyon one after another, and come back", function()
			for row = -3, 3 do
				local x = 0
				for _ = 1, 6 do
					local fork = Canyon.fork(x, row)
					expect(fork.x > x and fork.full > fork.x).toBe(true)
					expect(fork.x - x < 19000 * 1.2).toBe(true)
					expect(Canyon.apart(fork.x + 10, row, fork.side)).toBe(true)
					expect(Canyon.apart(fork.x - 10, row, fork.side)).toBe(false)
					expect(Canyon.apart(fork.x, row, -fork.side)).toBe(false)
					x = fork.x + 10
				end
			end
		end)

		it("have a rim each, with rock between two of them", function()
			local fork = Canyon.fork(0, 0)
			local x, side = fork.full, fork.side
			local on, off = Canyon.line(x, 0, 0), Canyon.line(x, 0, side)
			expect(Canyon.branch(x, off, 0)).toBe(side)
			expect(Canyon.branch(x, on, 0)).toBe(0)
			local rock = (on + off) / 2
			expect(Canyon.rim(x, 0, side, 0)).toBe(rock)
			expect(Canyon.rim(x, 0, -side, side)).toBe(rock)
			expect((Canyon.rim(x, 0, side, side) - off) * side > 1000).toBe(true)
		end)
	end)

	describe("the lands", function()
		it("each have a mix of enemies that no other has", function()
			local mixes = {}
			for _, foes in Tuning.foes do
				local kinds = {}
				for kind, share in foes do
					local known = kind == "squad" or kind == "drone" or Mobs.KINDS[kind] ~= nil
					expect(known and share > 0).toBe(true)
					table.insert(kinds, kind)
				end
				table.sort(kinds)
				local mix = table.concat(kinds, " ")
				expect(mixes[mix]).toBeNil()
				mixes[mix] = true
			end
		end)
	end)

	describe("the price of Sharper Tools", function()
		it("goes up more each time, and what the train earns still pays for most of it", function()
			local u = State.UPGRADES.Tools
			expect(#u.pays).toBe(#u.prices)
			for i = 2, #u.prices do
				local step = u.prices[i] - u.prices[i - 1]
				expect(step > (u.prices[i - 1] - (u.prices[i - 2] or 0))).toBe(true)
				expect(u.pays[i] * Tuning.goldShare >= 0.85 * u.prices[i]).toBe(true)
			end
		end)
	end)

	describe("the names over the next pieces", function()
		it("are higher the farther right a piece goes, and never cover each other", function()
			local rises = Track.nameRises({ [2] = "c", [-1] = "a\nb", [0] = "d" })
			expect(rises[-1]).toBe(6)
			expect(rises[0]).toBe(32)
			expect(rises[2]).toBe(52)
			expect(Track.nameRises({ [1] = "a" })[1]).toBe(0)
		end)
	end)

	describe("a wide swing", function()
		it("never gives more than 12, and usually no more than 8", function()
			local others = Tuning.toolOthers[#Tuning.toolOthers]
			local plain = Tuning.treeWood + others * Harvest.leaves(Tuning.treeWood, true)
			local most = Tuning.rockOre + Tuning.richMost
			expect(plain).toBe(8)
			expect(most + others * Harvest.leaves(most, true)).toBe(12)
		end)

		it("gets less out of what it only takes along, but always something", function()
			expect(Harvest.leaves(3)).toBe(3)
			expect(Harvest.leaves(3, true)).toBe(1)
			expect(Harvest.leaves(8, true)).toBe(2)
			expect(Harvest.leaves(1, true)).toBe(1)
		end)
	end)

	describe("the tools on a wagon", function()
		it("swap the one somebody has, whichever of them it clicks", function()
			expect(Carry.offered({ tool = "axe" }, "axe")).toBe("pickaxe")
			expect(Carry.offered({ tool = "axe" }, "pickaxe")).toBe("pickaxe")
			expect(Carry.offered({ tool = "pickaxe" }, "pickaxe")).toBe("axe")
			expect(Carry.offered({}, "pickaxe")).toBe("pickaxe")
			expect(Carry.offered({ tool = "axe", both = true }, "axe")).toBe("axe")
		end)
	end)

	describe("packs", function()
		it(
			"have other enemies than zombies in every land from the start, and more farther on",
			function()
				for _, foes in Tuning.foes do
					local function share(_, kind)
						return if kind == "zombie" then 1 else foes[kind] or 0
					end
					local first, later = Mobs.packKinds(1, 0, share), Mobs.packKinds(1, 3, share)
					expect(#first >= 2 and #later >= 4).toBe(true)
					local zombies, all = 0, 0
					for _, one in later do
						all += one.weight
						zombies += if one.kind == "zombie" then one.weight else 0
					end
					expect(zombies / all < 0.5).toBe(true)
				end
			end
		)

		it("get tougher more slowly after a while", function()
			local slow = Tuning.healthSlowLevel
			local before = State.stronger(slow) - State.stronger(slow - 1)
			local after = State.stronger(slow + 1) - State.stronger(slow)
			expect(State.stronger(0)).toBe(1)
			expect(after > 0 and after < before / 2).toBe(true)
		end)
	end)

	describe("the sniper", function()
		it("only hits those on its line", function()
			local off, far = Swarm.beside(Vector3(500, 20, 0), Vector3(0, 0, 0), Vector3(1, 0, 0))
			expect(off).toBe(20)
			expect(far).toBe(500)
		end)
	end)

	describe("the route", function()
		it("stays when the track is on it, however far ahead the world is made", function()
			local path = {}
			for n = 1, 160 do
				path[n] = { ix = n, iy = n // 9 }
			end
			for at = 1, 160, 7 do
				expect(Map.strays(path, 1, path[at])).toBe(false)
			end
			local off = { ix = 60, iy = 60 // 9 + Tuning.strayTiles + 3 }
			expect(Map.strays(path, 1, off)).toBe(true)
			-- a part that fell away behind the train doesn't count
			expect(Map.strays(path, 100, path[60])).toBe(true)
		end)
	end)

	describe("squads", function()
		it("stand in a line around the middle, and grow with the crew", function()
			local sum = 0
			for i = 1, 5 do
				sum += Squads.slot(i, 5)[1]
			end
			expect(math.round(sum)).toBe(0)
			expect(Squads.slot(1, 1)[1]).toBe(0)
			local now = State.now()
			local crew = now.crew
			now.crew = 1
			local alone = Squads.size()
			now.crew = Tuning.maxCrew
			local many = Squads.size()
			now.crew = crew
			expect(alone).toBe(Tuning.squadSize[1])
			expect(many).toBe(Tuning.squadSize[2])
		end)

		it("take aim before they fire, and rest after", function()
			local squad =
				{ center = Vector3(0, 0, -90000), firesFrom = 0, firesTill = 0, restTill = 0 }
			Squads.spot(squad, 100)
			local fire = 100 + Tuning.squadAimSeconds
			expect(Squads.fires(squad, 100)).toBe(false)
			expect(Squads.fires(squad, fire + 0.1)).toBe(true)
			local rest = fire + Tuning.squadFireSeconds + 0.1
			Squads.spot(squad, rest)
			expect(Squads.fires(squad, rest)).toBe(false)
			expect(squad.firesFrom).toBe(fire)
			Squads.spot(squad, rest + Tuning.squadRestSeconds)
			expect(squad.firesFrom > rest).toBe(true)
		end)
	end)

	describe("heavy enemies", function()
		it("get more common with a crew", function()
			local now = State.now()
			local crew, tiles = now.crew, now.tiles
			now.tiles, now.crew = Tuning.tilesPerLevel * 5, 1
			local alone = State.heavyShare()
			now.crew = 16
			local many = State.heavyShare()
			now.tiles = 0
			local first = State.heavyShare()
			now.crew, now.tiles = crew, tiles
			expect(first).toBe(0)
			expect(alone > 0 and many > alone and many < 1).toBe(true)
		end)
	end)

	describe("tips", function()
		it(
			"tell about first aid until it was used, and about gold when there is too little",
			function()
				Tips.forget("a")
				local well, low = Tips.text("a", 90, 100), Tips.text("a", 20, 100)
				Tips.healed("a")
				local after = Tips.text("a", 20, 100)
				Tips.gold("a")
				local gold, other = Tips.text("a", 100, 100), Tips.text("b", 100, 100)
				Tips.forget("a")
				expect(well).toBe("")
				expect(string.find(low, "first aid", 1, true) ~= nil).toBe(true)
				expect(after).toBe("")
				expect(string.find(gold, "Get gold", 1, true) ~= nil).toBe(true)
				expect(other).toBe("")
			end
		)

		it("show how to lay track until the first piece is laid", function()
			Tips.forget("a")
			local none = Tips.text("a", 100, 100)
			local first, last = Tips.text("a", 100, 100, 1), Tips.text("a", 100, 100, 3)
			local hurt = Tips.text("a", 20, 100, 1)
			Tips.laid("a")
			local after = Tips.text("a", 100, 100, 2)
			local other = Tips.text("b", 100, 100, 2)
			Tips.forget("a")
			expect(none).toBe("")
			expect(string.find(first, '<color="ff0">1. Hold', 1, true) ~= nil).toBe(true)
			expect(string.find(last, '<color="ff0">3. When', 1, true) ~= nil).toBe(true)
			expect(string.find(hurt, "first aid", 1, true) ~= nil).toBe(true)
			expect(string.find(after, "use the flag", 1, true) ~= nil).toBe(true)
			expect(string.find(other, "Lay your first track", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("random numbers", function()
		it("stay in range", function()
			local rng = Rng.new(5)
			local ok = true
			for _ = 1, 1000 do
				local n = rng:int(3, 7)
				ok = ok and n >= 3 and n <= 7 and n % 1 == 0
			end
			expect(ok).toBe(true)
		end)
	end)

	describe("upgrades", function()
		it("lose no gold to rounding", function()
			local now = State.now()
			local rest, got = now.rest, 0
			now.rest = 0
			for _ = 1, 10 do
				got += State.coins(1)
			end
			now.rest = rest
			expect(got).toBe(math.floor(10 * Tuning.goldShare))
		end)

		it("cost gold and change what they say they change", function()
			local now = State.now()
			local owned, gold, earned = now.owned, now.gold, now.earned
			now.owned, now.gold, now.earned = {}, 0, 0
			State.earn(4)
			local limit, craft, damage = State.carryLimit("a"), State.craftSeconds(), State.damage()
			local first = State.buy("Pack", "a")
			local second = State.buy("Pack", "a")
			local left, limit2 = State.wallet("a"), State.carryLimit("a")
			local others = now.gold == 4
				and State.wallet("b") == 4
				and State.carryLimit("b") == limit
			State.buy("Boots", "b")
			local pace, pace2 = State.pace("a"), State.pace("b")
			now.gold = 100
			State.buy("Crafting", "a")
			now.earned = 100
			State.buy("Arm", "b")
			local arms = State.has("Arm", "b") - State.has("Arm", "a")
			local more = State.throws("b") - State.throws("a")
			State.buy("Gun", "b")
			local craft2, damage2 = State.craftSeconds(), State.damage()
			now.owned, now.gold, now.earned = owned, gold, earned
			now.own.a, now.own.b = nil, nil
			expect(others).toBe(true)
			expect(arms).toBe(1)
			expect(more).toBe(Tuning.throwPerUpgrade)
			expect(pace).toBe(1)
			expect(pace2 > 1).toBe(true)
			expect(first).toBe(true)
			expect(second).toBe(false)
			expect(left).toBe(2)
			expect(limit2).toBe(limit + Tuning.carryPerUpgrade)
			expect(craft2 < craft).toBe(true)
			expect(damage2 > damage).toBe(true)
		end)

		it("make each wagon hold more, by itself", function()
			local now, wagons = State.now(), Train.wagons()
			local gold = now.gold
			local storage = { kind = "storage", load = { level = 0, bombs = 0 } }
			local crafter = { kind = "crafter", load = { level = 0, bombs = 0 } }
			table.insert(wagons, storage)
			table.insert(wagons, crafter)
			local function most()
				return {
					ammo = Train.capacity("ammo"),
					meds = Train.capacity("meds"),
					wood = Train.capacity("wood"),
					track = Train.capacity("track"),
				}
			end
			local before, spent = most(), 0
			now.gold = 0
			local poor = Train.upgrade(storage)
			for _, price in Train.UPGRADES.storage.prices do
				now.gold = price
				spent += if Train.price(storage) == price and Train.upgrade(storage) then 1 else 0
			end
			now.gold = 100
			local more = Train.upgrade(storage)
			Train.upgrade(crafter)
			local after = most()
			table.remove(wagons)
			table.remove(wagons)
			now.gold = gold
			expect(poor).toBe(false)
			expect(more).toBe(false)
			local levels = #Train.UPGRADES.storage.prices
			expect(spent).toBe(levels)
			expect(after.ammo - before.ammo).toBe(levels * Tuning.ammoPerLevel * State.playing())
			expect(after.meds - before.meds).toBe(levels * Tuning.medsPerLevel * State.playing())
			expect(after.wood - before.wood).toBe(levels * Tuning.storagePerLevel)
			expect(after.track - before.track).toBe(Tuning.trackPerLevel)
		end)

		it("leave everyone the same share of ammo and meds, however many play", function()
			local now, store = State.now(), Train.store()
			local crew, ammo, meds = now.crew, store.ammo, store.meds
			local shares = {}
			now.crew = 1
			store.ammo, store.meds = 120, 30
			for _, n in { 1, 4, 20, 2, 1 } do
				local before = State.playing()
				now.crew = n
				Train.shareOut(before)
				table.insert(shares, {
					Train.capacity("ammo") / n,
					Train.capacity("meds") / n,
					Train.refill("ammo") / n,
					Train.refill("meds") / n,
					math.round(store.ammo / n * 1000) / 1000,
					math.round(store.meds / n * 1000) / 1000,
				})
			end
			now.crew, store.ammo, store.meds = crew, ammo, meds
			expect(shares[1][3]).toBe(Tuning.ammoPerOre)
			expect(shares[1][4]).toBe(Tuning.medsPerWood)
			expect(shares[1][5]).toBe(120)
			expect(shares[1][6]).toBe(30)
			for _, share in shares do
				for i, each in share do
					expect(each).toBe(shares[1][i])
				end
			end
		end)

		it("make bombs and magnets reach farther at every level", function()
			expect(#bombColors).toBe(#Tuning.bombUnits)
			for _, reach in { Tuning.bombUnits, Tuning.magnetUnits } do
				for i = 2, #reach do
					expect(reach[i] > reach[i - 1]).toBe(true)
				end
			end
		end)

		it("have a price for each level of a wagon, and later ones cost more", function()
			local u = Train.UPGRADES
			for prices, values in
				{
					[u.bomb.prices] = Tuning.bombUnits,
					[u.magnet.prices] = Tuning.magnetUnits,
					[u.medic.prices] = Tuning.kitSeconds,
					[u.minigun.prices] = Tuning.gunnerAmmo,
					[u.minigun.second.prices] = Tuning.gunnerDamage,
				}
			do
				expect(#prices).toBe(#values - 1)
				for i = 2, #prices do
					expect(prices[i] > prices[i - 1]).toBe(true)
				end
			end
		end)

		it("fill only the wagon's own supply, and only with what it needs", function()
			local store = Train.store()
			local wood, ore = store.wood, store.ore
			local w = { kind = "medic", load = { level = 0, supply = 1 } }
			local first = Train.put(w, "wood", 99)
			local wrong = Train.put(w, "ore", 1)
			expect(first).toBe(Tuning.supplyMost - 1)
			expect(wrong).toBe(0)
			expect(w.load.supply).toBe(Tuning.supplyMost)
			expect(store.wood).toBe(wood)
			expect(store.ore).toBe(ore)
		end)

		it("stop making first aid when the counter is full or the wood is gone", function()
			local wagons = Train.wagons()
			local w = { kind = "medic", load = { level = 0, supply = 100, kits = 0 } }
			local function work(times: number)
				for _ = 1, times do
					Medic.work(Tuning.kitSeconds[1])
				end
				return w.load.kits
			end
			table.insert(wagons, w)
			w.grid = { alive = false }
			local full = work(10)
			local left = w.load.supply
			w.load.kits, w.load.supply = 0, Tuning.kitWood
			local short = work(10)
			table.remove(wagons, table.find(wagons, w))
			expect(full).toBe(Tuning.kitsMost)
			expect(left).toBe(100 - Tuning.kitsMost * Tuning.kitWood)
			expect(short).toBe(1)
		end)

		it("start on enough track for the first wagons", function()
			local engine = (Tuning.startPieces * Tuning.pieceUnits - 3 * Tuning.tileUnits) / 10
			local last = engine - (2 + Tuning.spareWagons) * Tuning.wagonSpacing
			expect(last > Tuning.noseStuds).toBe(true)
			local open = Tuning.startTiles * Tuning.tileUnits
			expect(Tuning.startPieces * Tuning.pieceUnits < open).toBe(true)
		end)

		it("count each wagon on its way in once", function()
			local gap = Tuning.wagonSpacing
			local first, second = { s = 200 }, { s = 200 - gap }
			local coming = { s = 0, coming = true }
			expect(Train.room({ first, second }, 50)).toBe(150 - gap)
			expect(math.abs(Train.room({ first, coming, second }, 50) - (150 - 2 * gap)) < 0.001).toBe(
				true
			)
			expect(math.abs(Train.room({ first, second, coming }, 50) - (150 - 2 * gap)) < 0.001).toBe(
				true
			)
		end)

		it("get more minigun shots from the same ammo at every level", function()
			local w, last = { kind = "minigun", load = { level = 0 } }, 0
			expect(Gunner.shots(w, 200)).toBe(math.floor(200 / Tuning.gunnerAmmo[1]))
			for level = 0, #Tuning.gunnerAmmo - 1 do
				w.load.level = level
				local shots = Gunner.shots(w, 200)
				expect(shots > last).toBe(true)
				last = shots
			end
		end)

		it(
			"have a price for each rarity and tool after the first, and each rarity hits harder",
			function()
				expect(#State.UPGRADES.Gun.prices).toBe(#Guns.RARITIES - 1)
				expect(#State.UPGRADES.Tools.prices).toBe(#toolColors - 1)
				expect(#Tuning.toolOthers).toBe(#toolColors)
				expect(#Tuning.toolSpreadUnits).toBe(#toolColors)
				-- an upgrade either takes a hit off or makes swings hit more things
				for level = 1, #toolColors - 1 do
					expect(Tuning.toolOthers[level + 1] > 0).toBe(level > Tuning.toolHits)
				end
				for i = 2, #Guns.RARITIES do
					local a, b = Guns.RARITIES[i - 1], Guns.RARITIES[i]
					expect(b.damage > a.damage and b.perSecond > a.perSecond).toBe(true)
				end
			end
		)
	end)

	describe("the ground", function()
		it("is put back once, and only where nobody is close", function()
			-- far from every run
			local at = Vector3(3000500, 3000500, 1500)
			local function elsewhere(p)
				return p:Dist(at) > 2000
			end
			local n = Ground.changes()
			Ground.changed(at, 100)
			Ground.changed(at + Vector3(100, 0, 0), 200)
			expect(Ground.changes()).toBe(n + 1)
			expect(Ground.mend(function()
				return true
			end)).toBe(false)
			local reached = 0
			expect(Ground.mend(function(p, radius)
				if not elsewhere(p) then
					reached = radius - p:Dist(at + Vector3(300, 0, 0))
				end
				return elsewhere(p)
			end)).toBe(true)
			-- as far as the farthest change
			expect(reached > 0).toBe(true)
			expect(Ground.changes()).toBe(n)
			expect(Ground.mend(elsewhere)).toBe(false)
		end)
	end)
end
