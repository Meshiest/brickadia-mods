--!nonstrict
-- The world: a floating ribbon of tiles around a winding path that goes up and down. The
-- path is made one tile at a time, ahead of the train; each path tile makes the ground
-- nearest to it, and takes that ground away when the train is far enough past.

local Tuning = require("./tuning")
local Assets = require("./assets")
local State = require("./state")
local Ground = require("./ground")
local Rng = require("./rng")
local Canyon = require("./canyon")

local Map = {}

local T = Tuning.tileUnits
local R = Tuning.ribbon
local HEADINGS = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }
Map.HEADINGS = HEADINGS

-- What the mode puts on the ground, by the look of the land. NAMES tells which of the game's
-- biomes gets which, and what to call it. tree is what players call its trees, where that is another
-- word, and foes which enemies come there, in Tuning.foes. Outside of canyons, a run starts in one with start set.
local KITS = {
	green = {
		foes = "forest",
		trees = { "tree_oak", "tree_oak_b", "tree_birch" },
		rocks = { "rock_gray", "rock_gray_b" },
		boulders = { "boulder_gray", "boulder_gray_b" },
		walls = { "wall_gray", "wall_gray_b" },
	},
	sand = {
		foes = "desert",
		tree = "cactus",
		trees = { "tree_cactus", "tree_cactus" },
		rocks = { "rock_sand", "rock_sand_b" },
		boulders = { "boulder_sand", "boulder_sand_b" },
		walls = { "wall_sand", "wall_sand_b" },
	},
	ice = {
		foes = "snow",
		trees = { "tree_pine", "tree_pine", "tree_pine_b" },
		rocks = { "rock_ice", "rock_ice_b" },
		boulders = { "boulder_ice", "boulder_ice_b" },
		walls = { "wall_ice", "wall_ice_b" },
	},
	ash = {
		foes = "ash",
		trees = { "tree_dead", "tree_dead" },
		rocks = { "rock_ash", "rock_ash_b" },
		boulders = { "boulder_ash", "boulder_ash_b" },
		walls = { "wall_ash", "wall_ash_b" },
	},
	jungle = {
		foes = "jungle",
		trees = { "tree_jungle", "tree_jungle", "tree_bamboo" },
		rocks = { "rock_moss", "rock_moss_b" },
		boulders = { "boulder_moss", "boulder_moss_b" },
		walls = { "wall_moss", "wall_moss_b" },
	},
	autumn = {
		foes = "autumn",
		trees = { "tree_maple", "tree_maple_b", "tree_birch" },
		rocks = { "rock_gray", "rock_gray_b" },
		boulders = { "boulder_gray", "boulder_gray_b" },
		walls = { "wall_gray", "wall_gray_b" },
	},
	savanna = {
		foes = "savanna",
		trees = { "tree_acacia", "tree_acacia_b" },
		rocks = { "rock_sand", "rock_sand_b" },
		boulders = { "boulder_sand", "boulder_sand_b" },
		walls = { "wall_sand", "wall_sand_b" },
	},
	crystal = {
		foes = "crystal",
		trees = { "tree_violet", "tree_violet" },
		rocks = { "rock_crystal", "rock_crystal_b" },
		boulders = { "boulder_crystal", "boulder_crystal_b" },
		walls = { "wall_crystal", "wall_crystal_b" },
	},
	swamp = {
		foes = "swamp",
		trees = { "tree_willow", "tree_willow", "tree_mangrove" },
		rocks = { "rock_moss", "rock_moss_b" },
		boulders = { "boulder_moss", "boulder_moss_b" },
		walls = { "wall_moss", "wall_moss_b" },
	},
	blossom = {
		foes = "blossom",
		trees = { "tree_cherry", "tree_cherry", "tree_cherry_b" },
		rocks = { "rock_gray", "rock_gray_b" },
		boulders = { "boulder_gray", "boulder_gray_b" },
		walls = { "wall_gray", "wall_gray_b" },
	},
	oasis = {
		foes = "oasis",
		tree = "palm",
		trees = { "tree_palm", "tree_palm_b" },
		rocks = { "rock_sand", "rock_sand_b" },
		boulders = { "boulder_sand", "boulder_sand_b" },
		walls = { "wall_sand", "wall_sand_b" },
	},
}
local NAMES = {
	ForestCanyon = { label = "Forest Canyon", kit = KITS.green },
	DesertCanyon = { label = "Desert Canyon", kit = KITS.sand },
	SnowCanyon = { label = "Snow Canyon", kit = KITS.ice },
	AshCanyon = { label = "Ash Canyon", kit = KITS.ash },
	JungleCanyon = { label = "Jungle Canyon", kit = KITS.jungle },
	AutumnCanyon = { label = "Autumn Canyon", kit = KITS.autumn },
	SavannaCanyon = { label = "Savanna Canyon", kit = KITS.savanna },
	CrystalCanyon = { label = "Crystal Canyon", kit = KITS.crystal },
	SwampCanyon = { label = "Swamp Canyon", kit = KITS.swamp },
	BlossomCanyon = { label = "Blossom Canyon", kit = KITS.blossom },
	OasisCanyon = { label = "Oasis Canyon", kit = KITS.oasis },
	-- the game's own Wilds
	Alpine = { label = "Alpine", kit = KITS.green },
	Cliffs = { label = "Cliffs", kit = KITS.green },
	Crystal = { label = "Crystal", kit = KITS.crystal },
	Dunes = { label = "Dunes", kit = KITS.sand },
	Fields = { label = "Fields", kit = KITS.green, start = true },
	Glacier = { label = "Glacier", kit = KITS.ice },
	Island = { label = "Island", kit = KITS.green },
	Karst = { label = "Karst", kit = KITS.green },
	Mesa = { label = "Mesa", kit = KITS.sand },
	PaintedHills = { label = "Painted Hills", kit = KITS.sand },
	SaltFlats = { label = "Salt Flats", kit = KITS.sand },
	SnowHills = { label = "Snow Hills", kit = KITS.ice },
	Swamp = { label = "Swamp", kit = KITS.swamp },
	Volcanic = { label = "Volcanic", kit = KITS.ash },
	Ocean = { label = "Ocean", kit = KITS.green },
}
local PLAIN = { label = "Wilds", kit = KITS.green }

-- Kinds of tiles that nothing can be done about.
local SOLID = { boulder = true, wall = true }

local function key(ix: number, iy: number): number
	return ix * 65536 + iy + 32768
end

-- Smooth value noise from 0 to 1.
local function noise(seed: number)
	local function corner(ix, iy)
		local r = Rng.new(seed * 7919 + ix * 374761 + iy * 668265)
		r:next()
		return r:next()
	end
	return function(x: number, y: number): number
		local ix, iy = math.floor(x), math.floor(y)
		local fx, fy = x - ix, y - iy
		fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
		local a = corner(ix, iy) * (1 - fx) + corner(ix + 1, iy) * fx
		local b = corner(ix, iy + 1) * (1 - fx) + corner(ix + 1, iy + 1) * fx
		return a * (1 - fy) + b * fy
	end
end

-- Plans ------------------------------------------------------------------------------------
-- A plan is the world as plain data. Nodes are the route's tiles in order, and tiles hold
-- { ix, iy, top, low, kind, node }: top is the height of the middle of the ground, and low of
-- its lowest corner. Kinds are open, tree, rock, boulder, wall, chest, and wild, which has one
-- of the land's own trees, and water; the track adds rail.

-- square(x, y, near) gives the ground as Ground.square does. In a canyon the route follows
-- its floor, else it finds its own way over the land. inside(point) tells whether a point where square
-- gives nothing is in the middle of a wall, and not on ground that isn't there yet.
function Map.newPlan(
	seed: number,
	ix: number,
	iy: number,
	top: number,
	square,
	canyon: boolean?,
	inside: ((Vector3) -> boolean)?
)
	local plan = {
		rng = Rng.new(seed),
		square = square,
		inside = inside,
		path = { { ix = ix, iy = iy, top = top } },
		onPath = { [key(ix, iy)] = 1 },
		tiles = {},
		made = 0,
		d = 1,
		home = 1,
		run = Tuning.startTiles,
		stone = noise(seed + 2),
		cliff = noise(seed + 3),
		grove = noise(seed + 5),
		-- by route tile: what lies across the route there
		belts = {},
		beltAt = Tuning.startTiles + 3,
		decided = 0,
		chestAt = Tuning.startTiles + 4,
		need = { tree = 0, rock = 0 },
		-- the last trees and rocks along the route
		last = { tree = {}, rock = {} },
		-- in a canyon: its number, the branch that the route is in, those it takes when it gets to
		-- them, and where across the floor it goes
		row = if canyon then Canyon.row(iy * T) else nil,
		arm = 0,
		takes = {},
		side = noise(seed + 4),
		waits = 0,
	}
	return plan
end

local function center(ix: number, iy: number): (number, number)
	return ix * T + T / 2, iy * T + T / 2
end

-- Whether the route can't cross a tile that was made before.
local function blocked(plan, ix: number, iy: number): boolean
	local k = key(ix, iy)
	local tile = plan.tiles[k]
	return plan.onPath[k] ~= nil
		or (tile ~= nil and (SOLID[tile.kind] or tile.kind == "chest" or tile.kind == "rail"))
end

-- How hard a stretch from a tile would be to build on, or nil when its start isn't solid.
local function effort(plan, at, d: number, length: number): number?
	local h, near, sum = HEADINGS[d], at.top, 0
	for i = 1, length do
		local x, y = center(at.ix + h[1] * i, at.iy + h[2] * i)
		local z, _, tall = plan.square(x, y, near)
		if blocked(plan, at.ix + h[1] * i, at.iy + h[2] * i) then
			return if i <= 3 then nil else sum / i + 1
		elseif not z then
			-- too far to see, or a drop
			return if i <= 3 then nil else (sum + 3 * (length - i + 1)) / length
		end
		local rise = (z - near) / Tuning.climbUnits
		sum += rise * rise + (if tall then 0.5 else 0)
		near = z
	end
	return sum / length
end

local function reverse(d: number): number
	return (d + 1) % 4 + 1
end

-- Opens a way out of a dead end: takes away what is solid around a route tile.
local function unblock(plan, at)
	for d, h in HEADINGS do
		for i = 1, if d == reverse(plan.d) then 0 else 3 do
			local tile = plan.tiles[key(at.ix + h[1] * i, at.iy + h[2] * i)]
			if tile and (SOLID[tile.kind] or tile.kind == "chest") then
				Map.clearTile(tile)
			end
		end
	end
end

-- how close a branch is to its canyon where the route can go into it or leave it
local JOINED = 300

-- How far the canyon's floor is to the north of a route tile, a little further along.
local function drift(plan, at): number
	local x, y = center(at.ix, at.iy)
	x += 1.2 * T
	local row = plan.row
	if math.abs(Canyon.arm(x, row, plan.arm)) < JOINED then
		plan.arm = 0
	end
	for _, side in { 1, -1 } do
		local off = math.abs(Canyon.arm(x, row, side))
		if off < JOINED then
			plan.takes[side] = plan.side(x / 7000, 9 * side) > 0.5
		elseif plan.arm == 0 and plan.takes[side] and off < 3 * JOINED then
			-- only where it leaves, and not where it comes back
			if math.abs(Canyon.arm(x + T, row, side)) > off then
				plan.arm = side
			end
		end
	end
	local middle = Canyon.line(x, row, plan.arm)
	-- not beside the walls, and in the middle when the way was blocked
	local across = if plan.waits > 0 then 0 else 2 * plan.side(x / 1500, 0) - 1
	return middle + across * 0.4 * Canyon.half(x, plan.row) - y
end

-- Turns the route toward the canyon's floor ahead. It never goes back west, and goes east
-- between two turns, so it can't meet itself.
local function steer(plan, at)
	local rng = plan.rng
	local off = drift(plan, at) / T
	local want = if math.abs(off) < 1.5 then 1 elseif off > 0 then 2 else 4
	if want == reverse(plan.d) then
		-- turn around over the side
		want = if want == 1 then (if off > 0 then 2 else 4) else 1
	end
	plan.d = want
	-- where the canyon runs at a slant, look again after each tile
	local x = center(at.ix, at.iy)
	local rise = Canyon.line(x + 3 * T, plan.row, plan.arm) - Canyon.line(x, plan.row, plan.arm)
	local slant = math.abs(rise) / (3 * T)
	local east = if slant > 0.45 or at.wet then 1 else rng:int(2, 3)
	plan.run = if want == 1 then east else math.clamp(math.round(math.abs(off)), 2, 8)
end

-- Forgets the part of the route that has no tiles yet.
local function rewind(plan)
	local path = plan.path
	for n = #path, plan.made + 2, -1 do
		plan.onPath[key(path[n].ix, path[n].iy)] = nil
		path[n] = nil
		if plan.belts[n] then
			plan.belts[n] = nil
			plan.beltAt = n
		end
	end
	plan.decided = math.min(plan.decided, #path)
	local a, b = path[#path - 1], path[#path]
	for d, h in HEADINGS do
		if a and b.ix - a.ix == h[1] and b.iy - a.iy == h[2] then
			plan.d = d
		end
	end
	plan.run = 0
	local x, y = center(b.ix, b.iy)
	plan.arm = Canyon.branch(x, y, plan.row)
end

-- Whether a cliff goes up from a tile, or from part of it.
local function shutIn(plan, x: number, y: number, z: number): boolean
	if not plan.inside then
		return false
	end
	for _, s in { { 0, 0 }, { 50, 50 }, { 50, -50 }, { -50, 50 }, { -50, -50 } } do
		if plan.inside(Vector3(x + s[1], y + s[2], z)) then
			return true
		end
	end
	return false
end

-- Adds the next tile of the route, which takes the easiest way that doesn't turn back.
-- Returns false where the ground isn't solid yet.
local function grow(plan): boolean
	local rng, path = plan.rng, plan.path
	local n = #path + 1
	local at = path[n - 1]
	if plan.run <= 0 and plan.row then
		steer(plan, at)
	elseif plan.run <= 0 then
		local best, bestD, bestRun = math.huge, nil, 0
		for d, h in HEADINGS do
			if d == reverse(plan.d) or d == reverse(plan.home) then
				continue
			end
			local length = if d == plan.d then rng:int(3, 6) else rng:int(4, 11)
			local e = effort(plan, at, d, length)
			if e then
				e += rng:next() * 1.2 + (if d == plan.d then 0.5 else 0)
				if e < best then
					best, bestD, bestRun = e, d, length
				end
			end
		end
		if not bestD then
			unblock(plan, at)
			return false
		end
		plan.d, plan.run = bestD, bestRun
	end
	local h = HEADINGS[plan.d]
	local ix, iy = at.ix + h[1], at.iy + h[2]
	local x, y = center(ix, iy)
	local z = plan.square(x, y, at.top)
	local wet = z ~= nil and plan.row ~= nil and z < at.top - 25 and Canyon.river(x, y) > 0
	if wet then
		-- the track goes on over it, toward the height of the other bank
		local climb = Tuning.climbUnits
		z = at.top + math.clamp(Canyon.floor(x, plan.row) - at.top, -climb, climb)
	end
	-- the banks of a river can differ, but a wall is still a wall
	local step = if at.wet or wet then 120 else 60
	if plan.row and n > Tuning.startTiles then
		local tile = plan.tiles[key(ix, iy)]
		if tile and (SOLID[tile.kind] or tile.kind == "chest") then
			Map.clearTile(tile)
		end
		local shut = not z and shutIn(plan, x, y, at.top + 100)
		if shut or (z and (blocked(plan, ix, iy) or math.abs(z - at.top) > step)) then
			-- something is in the way: go along the middle, and clear it
			plan.waits += 1
			unblock(plan, at)
			if plan.waits % 20 == 1 and #path > plan.made + 1 then
				rewind(plan)
			else
				plan.run = 0
			end
			if plan.waits % 20 == 0 then
				-- over a river the route can end up far above the ground: go on from the ground itself
				local ax, ay = center(at.ix, at.iy)
				local ground = plan.square(ax, ay, at.top)
				at.wet = ground ~= nil and Canyon.river(ax, ay) > 0
				at.top = if at.wet
					then math.max(ground :: number, Canyon.floor(ax, plan.row))
					else ground or at.top
			end
			return false
		elseif not z then
			return false
		end
	elseif not z or blocked(plan, ix, iy) then
		-- a wall or a pit on the way: try the other ways next time
		if n > Tuning.startTiles then
			plan.run = 0
		end
		return false
	end
	plan.run -= 1
	path[n] = { ix = ix, iy = iy, top = z, wet = wet }
	plan.onPath[key(ix, iy)] = n
	return true
end

local RING = {}
for ix = -R, R do
	for iy = -R, R do
		if ix * ix + iy * iy <= R * R then
			table.insert(RING, { ix, iy, ix * ix + iy * iy })
		end
	end
end
table.sort(RING, function(a, b)
	if a[3] ~= b[3] then
		return a[3] < b[3]
	end
	return a[1] * 100 + a[2] < b[1] * 100 + b[2]
end)

-- Looks at a tile's ground, starting from the height near.
local function look(plan, ix: number, iy: number, near: number, node: number, dist: number)
	local x, y = center(ix, iy)
	local top, low, tall = plan.square(x, y, near)
	if not top then
		return nil
	end
	-- a river's banks are steep: what looks tall there is only ground
	local bank = plan.row and Canyon.river(x, y) > 0
	local tile = {
		ix = ix,
		iy = iy,
		top = top,
		low = low,
		kind = if bank and top < Canyon.WATER
			then "water"
			elseif tall and not bank then "wild"
			else "open",
		bank = bank,
		node = node,
		dist = dist,
	}
	plan.tiles[key(ix, iy)] = tile
	return tile
end

-- How far past the tiles that are made the route is known.
local AHEAD = R + 5

-- Decides what blocks the route at tile m, before any ground near it is made: a belt of trees
-- or rocks straight across the way the route goes, at times with a cliff that closes all of the
-- way but a gap in the belt.
local function block(plan, m: number)
	if m < plan.beltAt then
		return
	end
	local rng, path = plan.rng, plan.path
	local level = m // Tuning.tilesPerLevel
	local a, b = path[m - 3], path[m + 3]
	local dx, dy = b.ix - a.ix, b.iy - a.iy
	local len = math.max(math.sqrt(dx * dx + dy * dy), 1)
	for i = m - 2, m + 5 do
		if path[i] and path[i].wet then
			-- a river is enough
			return
		end
	end
	local kinds = {}
	for i = 1, rng:int(2, 3) + (if level >= 3 then 1 else 0) do
		-- further on, one belt can need both tools
		kinds[i] = if i > 1 and (level < 2 or rng:next() < 0.5)
			then kinds[i - 1]
			elseif rng:next() < 0.55 then "tree"
			else "rock"
	end
	plan.belts[m] = {
		ix = path[m].ix,
		iy = path[m].iy,
		dx = dx / len,
		dy = dy / len,
		kinds = kinds,
		cliff = rng:next() < Tuning.cliffChance,
	}
	local every = math.max(Tuning.beltEvery - level, Tuning.beltLeast)
	plan.beltAt = m + #kinds + math.max(math.round(every * (0.7 + 0.6 * rng:next())), 3)
end

-- What stands on new open ground, or nil. at is the closest route tile, and off how far from
-- it.
local function grown(plan, ix: number, iy: number, at: number, off: number, onPath: boolean)
	local rng = plan.rng
	for m = at - 9, at + 9 do
		local belt = plan.belts[m]
		if belt then
			local along = (ix - belt.ix) * belt.dx + (iy - belt.iy) * belt.dy
			-- this thick, a line of tiles has no holes at any angle
			if belt.cliff and off >= 1.5 and math.abs(along) <= 0.71 then
				return "wall"
			end
			local kind = belt.kinds[math.round(along) + 1]
			if kind then
				return if onPath or rng:next() < 0.92 then kind else nil
			end
		end
	end
	if onPath then
		return if rng:next() < 0.2 then rng:pick({ "tree", "rock" }) else nil
	elseif plan.cliff(ix / 3, iy / 3) > 0.82 and off >= 2 then
		return "boulder"
	elseif plan.stone(ix / 4, iy / 4) + rng:next() * 0.25 > 0.8 then
		return "rock"
	elseif plan.grove(ix / 3.5, iy / 3.5) + rng:next() * 0.3 > 0.72 then
		return "tree"
	end
	return nil
end

-- The route tile closest to a tile, from route tile n on, and its distance.
local function closest(plan, ix: number, iy: number, n: number): (number, number)
	local best, at = math.huge, n
	for m = n, math.min(n + AHEAD, #plan.path) do
		local p = plan.path[m]
		local d = (p.ix - ix) ^ 2 + (p.iy - iy) ^ 2
		if d < best then
			best, at = d, m
		end
	end
	return at, math.sqrt(best)
end

-- The route tile that is closest to a point, from route tile n on. It works from any height, so track
-- on top of the canyon's walls goes along the route below it.
function Map.nearest(plan, x: number, y: number, n: number): number
	local ix, iy = Map.tileAt(x, y)
	local best, at = math.huge, n
	for m = n, #plan.path do
		local p = plan.path[m]
		local d = (p.ix - ix) ^ 2 + (p.iy - iy) ^ 2
		if d < best then
			best, at = d, m
		end
	end
	return at
end

-- how much higher or lower than the route a tree or rock can stand to count as within reach
local REACHABLE = 130

-- Makes the tiles around the next one of the route, and gives them as a list, or nil when
-- the ground there isn't solid yet.
function Map.planNode(plan)
	local n = plan.made + 1
	while #plan.path < n + AHEAD do
		if not grow(plan) then
			return nil
		end
	end
	-- only now it got past what was in the way: the route is cut back and tries again until then
	plan.made, plan.waits = n, 0
	for m = plan.decided + 1, n + AHEAD - 3 do
		block(plan, m)
		plan.decided = m
	end
	local rng = plan.rng
	local node = plan.path[n]
	local made, free, banks = {}, {}, {}
	for _, r in RING do
		local ix, iy = node.ix + r[1], node.iy + r[2]
		local k = key(ix, iy)
		if plan.tiles[k] then
			continue
		end
		-- look from the height of the next tile toward the route
		local tx, ty = ix, iy
		if math.abs(r[1]) >= math.abs(r[2]) then
			tx -= math.sign(r[1])
		else
			ty -= math.sign(r[2])
		end
		local beside = plan.tiles[key(tx, ty)]
		local near = if r[3] == 0 then node.top elseif beside then beside.top else nil
		local d = math.sqrt(r[3])
		local tile = near and look(plan, ix, iy, near, n, d)
		if not tile then
			continue
		end
		table.insert(made, tile)
		local at, off = closest(plan, ix, iy, n)
		if tile.kind ~= "open" then
			continue
		elseif tile.bank then
			if off >= 1.5 and tile.top > Canyon.WATER + 30 and tile.top - tile.low < 60 then
				table.insert(banks, tile)
			end
			continue
		elseif at > Tuning.startTiles + 1 then
			local onPath = plan.onPath[k] ~= nil
			local kind = grown(plan, ix, iy, at, off, onPath)
			if kind then
				tile.kind = kind
			elseif not onPath then
				table.insert(free, tile)
			end
		elseif off >= 2.5 then
			-- the start is open, with something to gather on its sides
			table.insert(free, tile)
		end
	end
	if n > 2 then
		rng:shuffle(free)
		rng:shuffle(banks)
		-- what the track of a tile takes there, and some to spare
		local least = State.trackCost() * Tuning.tileUnits / Tuning.pieceUnits
		local margin = math.max(
			Tuning.resourceMargin * State.forCrew(Tuning.crewResources),
			least * Tuning.resourceSpare
		)
		-- more before a river, because little grows along one, and for the bridge
		local ahead = plan.path[n + AHEAD - 1]
		if ahead and ahead.wet then
			plan.need.tree += margin + Tuning.bridgeCost
			plan.need.rock += margin
		end
		-- keep enough trees and rocks close by: what a tile lacks is made up at once, on the banks
		-- of a river if there is no other room. The land's own trees are extra, because what looks
		-- like one can be a rock, or stand on a ledge
		local function near(t): boolean
			return math.abs(t.top - node.top) <= REACHABLE
		end
		local function take(from): any
			for i = #from, 1, -1 do
				if near(from[i]) then
					return table.remove(from, i)
				end
			end
			return nil
		end
		for _, r in { { "tree", Tuning.treeWood, 1 }, { "rock", Tuning.rockOre, Tuning.oreMore } } do
			local kind, gives = r[1], r[2]
			local have = 0
			for _, t in made do
				if t.kind == kind and near(t) then
					have += gives
				end
			end
			plan.need[kind] = math.max(plan.need[kind] + margin * r[3] - have, -3)
			while plan.need[kind] > 0 do
				local t = take(free) or take(banks)
				if not t and kind == "rock" and plan.need.tree <= 0 then
					-- ore takes the place of a tree
					for _, other in made do
						if other.kind == "tree" and other.dist >= 2 and near(other) then
							t = other
							plan.need.tree += Tuning.treeWood
							break
						end
					end
				end
				if not t then
					break
				end
				t.kind = kind
				plan.need[kind] -= gives
			end
			-- where there is no room for more, the last ones hold more
			for _, t in made do
				if t.kind == kind and near(t) then
					table.insert(plan.last[kind], t)
				end
			end
			while #plan.last[kind] > Tuning.richTiles do
				table.remove(plan.last[kind], 1)
			end
			for i = #plan.last[kind], 1, -1 do
				local t = plan.last[kind][i]
				if t.kind ~= kind then
					-- there was no room for it after all
					table.remove(plan.last[kind], i)
					continue
				end
				local more = math.min(plan.need[kind], Tuning.richMost - (t.extra or 0))
				if more > 0 then
					more = math.ceil(more)
					t.extra = (t.extra or 0) + more
					plan.need[kind] -= more
				end
			end
		end
		if n >= plan.chestAt then
			for i, t in free do
				if t.dist >= 3 then
					t.kind = "chest"
					table.remove(free, i)
					local every = Tuning.chestEvery / State.forCrew(Tuning.crewChests)
					plan.chestAt = n + math.max(math.round(every * (0.65 + 0.7 * rng:next())), 2)
					break
				end
			end
		end
	end
	return made
end

-- Makes sure that there is enough ore and wood beside the start, whatever the land is like there.
-- Returns how much ore and wood is still missing when there was no room.
function Map.stock(plan): (number, number)
	local more = State.forCrew(Tuning.crewResources) * State.trackCost()
	local spots, count = {}, { rock = 0, tree = 0 }
	for _, t in plan.tiles do
		local at, off = closest(plan, t.ix, t.iy, 1)
		local close = at <= Tuning.startTiles and math.abs(t.top - plan.path[at].top) <= REACHABLE
		if not close or t.bank then
			continue
		elseif count[t.kind] then
			count[t.kind] += 1
		end
		if off >= 1.5 and (t.kind == "open" or t.kind == "tree") then
			-- open ground a bit away from the track first, then the trees, then beside the track
			local rank = if t.kind == "tree" then 1 elseif off >= 2.5 then 0 else 2
			table.insert(spots, { tile = t, rank = rank, k = key(t.ix, t.iy), off = off })
		end
	end
	table.sort(spots, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		elseif a.off ~= b.off then
			return a.off < b.off
		end
		return a.k < b.k
	end)
	local least = {
		rock = math.ceil(Tuning.startOre * more / Tuning.rockOre),
		tree = math.ceil(Tuning.startWood * more / Tuning.treeWood),
	}
	for _, kind in { "rock", "tree" } do
		for _, s in spots do
			if count[kind] >= least[kind] then
				break
			end
			local was = s.tile.kind
			-- ore takes the place of trees that aren't needed
			if was == "open" or (kind == "rock" and was == "tree" and count.tree > least.tree) then
				s.tile.kind = kind
				count[kind] += 1
				if was == "tree" then
					count.tree -= 1
				end
			end
		end
	end
	return math.max(least.rock - count.rock, 0) * Tuning.rockOre,
		math.max(least.tree - count.tree, 0) * Tuning.treeWood
end

-- The world --------------------------------------------------------------------------------

local plan = nil
local site = nil
-- the ore and wood that there was no room for at the start
local missing = { ore = 0, wood = 0 }
local nodes = {}
local first = 1
local queue = {}
local queueHead = 1
local onChest = nil

-- fn(tile, placed) is called for each chest that is placed.
function Map.onChest(fn)
	onChest = fn
end

-- A tile, or nil where there is no solid ground. Players may build away from the route, so
-- tiles next to a known one are made when asked for.
function Map.tile(ix: number, iy: number)
	if not plan then
		return nil
	end
	local tile = plan.tiles[key(ix, iy)]
	if tile then
		return tile
	end
	for _, h in HEADINGS do
		local beside = plan.tiles[key(ix + h[1], iy + h[2])]
		if beside then
			local made = look(plan, ix, iy, beside.top, beside.node, beside.dist + 1)
			if made then
				-- it goes when its neighbor does
				table.insert(nodes[beside.node] or {}, made)
			end
			return made
		end
	end
	return nil
end

Map.center = center

function Map.tileAt(x: number, y: number): (number, number)
	return math.floor(x / T), math.floor(y / T)
end

function Map.under(p)
	return Map.tile(Map.tileAt(p.x, p.y))
end

-- The route tile that made the ground at (x, y). Where the route didn't make it, the one that would
-- have at that part of the route, from tile n on.
function Map.nodeAt(x: number, y: number, n: number): number
	local tile = Map.under({ x = x, y = y })
	if tile and tile.dist <= R then
		return tile.node
	end
	return if plan then math.max(Map.nearest(plan, x, y, math.max(n, 1)) - R, n) else n
end

-- The world height of the middle of a tile.
function Map.top(tile): number
	return tile.top
end

-- The ground's height at (x, y) on a tile.
function Map.height(tile, x: number, y: number): number
	return Ground.at(x, y, tile.top) or tile.top
end

-- The height for track to aim for at a point with ground at that height: over a river, the height
-- of its banks, or of the bridge that players built.
function Map.grade(x: number, y: number, ground: number?): number?
	if not plan or not plan.row or not ground or Ground.bridged(x, y, ground) then
		return ground
	elseif Canyon.river(x, y) > 0 then
		return math.max(ground, Canyon.floor(x, Canyon.row(y)))
	end
	return ground
end

-- The height that nobody can build above at a point, or nil where there is no canyon.
function Map.ceiling(x: number, y: number): number?
	return if plan and plan.row then Canyon.floor(x, Canyon.row(y)) + Tuning.bridgeHighest else nil
end

-- A point on top of the canyon's wall beside route tile n: side is 1 for north and -1 for
-- south. nil where there is no canyon, or its ground isn't solid.
function Map.rim(n: number, side: number): Vector3?
	local node = plan and plan.row and plan.path[math.min(n, #plan.path)]
	if not node then
		return nil
	end
	local x, at = center(node.ix, node.iy)
	local y = Canyon.rim(x, plan.row, side, Canyon.branch(x, at, plan.row))
	local z = Ground.below(x, y, node.top + 3500, 3300)
	return if z and z > node.top + 600 then Vector3(x, y, z) else nil
end

-- A flat place high up in the side of the canyon beside route tile n: the closest one that good allows and
-- hidden says is out of sight, or else the closest one that good allows. side is as in Map.rim. nil where
-- there is none, or the ground isn't solid.
function Map.ledge(
	n: number,
	side: number,
	good: (Vector3) -> boolean,
	hidden: (Vector3) -> boolean
): Vector3?
	local node = plan and plan.row and plan.path[math.min(n, #plan.path)]
	if not node then
		return nil
	end
	local x, at = center(node.ix, node.iy)
	local first, before = nil, nil
	for off = Tuning.ledgeFrom, Tuning.ledgeTo, Tuning.ledgeStep do
		local y = at + side * off
		local z = Ground.below(x, y, node.top + 3500, 3300)
		-- a place is flat when the ground a step farther back is about as high
		if before and z and math.abs(z - before.z) < Tuning.ledgeStep and good(before) then
			if hidden(before) then
				return before
			end
			first = first or before
		end
		local up = if z then z - node.top else 0
		before = if up > Tuning.ledgeHigh and up < Tuning.ledgeMost then Vector3(x, y, z) else nil
	end
	return first
end

-- The name and the pieces of the land at a point.
local function landAt(x: number, y: number, z: number)
	local world = Terrain.world
	return NAMES[world and world:BiomeAt(Vector3(x, y, z)) or ""] or PLAIN
end

-- The number of the canyon that the route is in, or nil in other land.
function Map.canyon(): number?
	return if plan then plan.row else nil
end

-- The name and the pieces of the land at a tile of the route.
function Map.biome(n: number)
	local node = plan and plan.path[math.min(n, #plan.path)]
	if not node then
		return PLAIN
	end
	if not node.biome then
		local x, y = center(node.ix, node.iy)
		node.biome = landAt(x, y, node.top)
	end
	return node.biome
end

-- The next fork of the canyon past route tile n: at tells it from others, tiles is how far it is, and
-- left and right are the names of the lands there. nil where there is no canyon, or when the route is
-- in a branch that doesn't get to it.
function Map.fork(n: number): { at: number, tiles: number, left: string, right: string }?
	local node = plan and plan.row and plan.path[math.min(n, #plan.path)]
	if not node then
		return nil
	end
	local row, x, y = plan.row, center(node.ix, node.iy)
	local fork, branch = Canyon.fork(x, row), Canyon.branch(x, y, row)
	if branch ~= fork.side and Canyon.apart(fork.x, row, branch) then
		return nil
	end
	local z = Canyon.floor(fork.full, row)
	local on = landAt(fork.full, Canyon.middle(fork.full, row), z).label
	local off = landAt(fork.full, Canyon.line(fork.full, row, fork.side), z).label
	return {
		at = math.round(fork.x),
		tiles = (fork.x - x) / T,
		left = if fork.side < 0 then off else on,
		right = if fork.side < 0 then on else off,
	}
end

-- Whether track that turns from one heading to another would lead back along the canyon.
function Map.back(from: number, to: number): boolean
	return plan ~= nil and plan.row ~= nil and Canyon.back(from, to)
end

function Map.node(n: number)
	return plan and plan.path[n]
end

function Map.plan()
	return plan
end

-- Whether the ground covers something that was placed: hardly any of it sticks out, so nobody could hit
-- it, and it would still be in the way of the track.
local function sunken(placed): boolean
	local top = nil
	for _, b in placed.bricks do
		if not top or b.position.z > top.z then
			top = b.position
		end
	end
	if not top then
		return false
	end
	local ground, inside = Ground.at(top.x, top.y, top.z)
	if not ground then
		-- deep inside a cliff there is only ground above
		return Ground.buried(Vector3(top.x, top.y, top.z)) ~= nil
	end
	return inside == true or ground > top.z - Tuning.sunkenUnits
end

-- how far above its ground the bricks of a tree or rock start to count, since roots may be in the
-- ground, and the share of them that may be in a wall
local ROOTS, IN_WALL = 25, 0.12

-- Whether a tree or rock at (x, y) stands in a wall: its trunk does, or a good part of its bricks.
local function walled(tile, x: number, y: number): boolean
	for up = 40, 120, 40 do
		if Ground.inside(Vector3(x, y, tile.top + up)) then
			return true
		end
	end
	local all, covered = 0, 0
	for _, b in tile.placed.bricks do
		local p = b.position
		if p.z > tile.top + ROOTS then
			all += 1
			if Ground.inside(Vector3(p.x, p.y, p.z)) then
				covered += 1
			end
		end
	end
	return covered > all * IN_WALL
end

-- Has the wood or ore of a tile that couldn't be placed grow farther on.
local function owe(tile)
	if plan and (tile.kind == "tree" or tile.kind == "rock") then
		local gives = if tile.kind == "tree" then Tuning.treeWood else Tuning.rockOre
		plan.need[tile.kind] += gives + (tile.extra or 0)
	end
end

-- the ore in the models of the rocks, and what it is in the golden ones
local ORE, GOLD = ByteColor(214, 126, 64, 255), ByteColor(255, 200, 24, 255)

-- Turns the orange ore of a rock into gold.
local function gild(placed)
	for _, b in placed.bricks do
		local c = b.color
		if c.r == ORE.r and c.g == ORE.g and c.b == ORE.b then
			b.color, b.material = GOLD, Enum.BrickMaterial.Metal
		end
	end
end

local function placeTile(tile)
	local rng = Rng.new(key(tile.ix, tile.iy))
	rng:next()
	local kit = Map.biome(tile.node).kit
	local name = if tile.kind == "tree"
		then rng:pick(kit.trees)
		elseif tile.kind == "rock" then rng:pick(kit.rocks)
		elseif tile.kind == "boulder" then rng:pick(kit.boulders)
		elseif tile.kind == "wall" then rng:pick(kit.walls)
		elseif tile.kind == "chest" then "chest"
		else nil
	if not name then
		return
	end
	local x, y = center(tile.ix, tile.iy)
	local z = if tile.kind == "chest" then Map.height(tile, x, y) else tile.low
	-- off the middle, so rows of them look grown. Cliffs fill their tile
	if tile.kind == "tree" or tile.kind == "rock" then
		tile.sx, tile.sy = rng:int(-22, 22), rng:int(-22, 22)
		x, y = x + tile.sx, y + tile.sy
	end
	tile.placed = Assets.place(name, x, y, z, rng:int(1, 4))
	if not tile.placed then
		owe(tile)
		tile.kind = "open"
	elseif
		(tile.kind == "tree" or tile.kind == "rock")
		and (sunken(tile.placed) or walled(tile, x, y))
	then
		owe(tile)
		Map.clearTile(tile)
	elseif tile.kind == "rock" and rng:next() < Tuning.goldenShare then
		tile.golden = true
		gild(tile.placed)
	elseif tile.kind == "chest" and onChest then
		onChest(tile, tile.placed)
	end
end

-- Puts the pieces of new tiles in line to be placed.
local function enqueue(list)
	for _, tile in list do
		if tile.kind ~= "open" and tile.kind ~= "wild" then
			table.insert(queue, tile)
		end
	end
end

-- Makes the world as far as route tile n, or as far as the ground is solid, and at most so many tiles
-- of the route at once. The pieces are placed over the next ticks.
function Map.extend(n: number, most: number?)
	local stop = plan.made + (most or math.huge)
	while plan.made < math.min(n, stop) do
		local list = Map.planNode(plan)
		if not list then
			return
		end
		nodes[plan.made] = list
		enqueue(list)
	end
end

-- Places queued tiles for at most budget seconds. Returns how many are left.
function Map.step(budget: number): number
	local stop = os.clock() + budget
	while queueHead <= #queue and os.clock() < stop do
		local tile = queue[queueHead]
		queue[queueHead] = false
		queueHead += 1
		if not tile.gone then
			placeTile(tile)
		end
	end
	if queueHead > #queue then
		queue, queueHead = {}, 1
	end
	return #queue - queueHead + 1
end

-- How far from its middle each kind of thing reaches, with its lowest branches and shards.
local REACH = { tree = 55, rock = 62, boulder = 62, chest = 28 }

-- The kind of the first thing the mode put within reach units of a point, or will put there in a
-- moment, or nil. solid leaves out trees and rocks.
function Map.blocker(x: number, y: number, reach: number, solid: boolean?): string?
	local cx, cy = Map.tileAt(x, y)
	for ix = cx - 1, cx + 1 do
		for iy = cy - 1, cy + 1 do
			local tile = plan and plan.tiles[key(ix, iy)]
			local soft = solid and tile and (tile.kind == "tree" or tile.kind == "rock")
			if tile and not soft and (tile.placed or REACH[tile.kind]) then
				local tx, ty = center(ix, iy)
				local dx = math.abs(tx + (tile.sx or 0) - x)
				local dy = math.abs(ty + (tile.sy or 0) - y)
				if tile.kind == "wall" then
					-- walls fill their tile
					dx, dy = math.max(dx - T / 2, 0), math.max(dy - T / 2, 0)
				end
				if dx * dx + dy * dy < ((REACH[tile.kind] or 0) + reach) ^ 2 then
					return tile.kind
				end
			end
		end
	end
	return nil
end

-- The tiles with something on them that reaches within some units of a point. wild adds those where the
-- land's own trees can be.
function Map.within(p, reach: number, wild: boolean?)
	local out = {}
	local cx, cy = Map.tileAt(p.x, p.y)
	local most = math.ceil((reach + 62) / T)
	for ix = cx - most, cx + most do
		for iy = cy - most, cy + most do
			local tile = plan and plan.tiles[key(ix, iy)]
			local own = tile
				and (tile.placed and REACH[tile.kind] or (wild and tile.kind == "wild" and 0))
			if own then
				local x, y = center(ix, iy)
				local dx, dy = x + (tile.sx or 0) - p.x, y + (tile.sy or 0) - p.y
				if dx * dx + dy * dy < (reach + own) ^ 2 then
					table.insert(out, tile)
				end
			end
		end
	end
	return out
end

-- Knocks down the trees and rocks within reach of a point. Returns how many.
function Map.smash(p, reach: number): number
	local n, cx, cy = 0, Map.tileAt(p.x, p.y)
	local far = math.ceil(reach / T)
	for ix = cx - far, cx + far do
		for iy = cy - far, cy + far do
			local tile = plan and plan.tiles[key(ix, iy)]
			local x, y = center(ix, iy)
			if
				tile
				and (tile.kind == "tree" or tile.kind == "rock")
				and (x - p.x) ^ 2 + (y - p.y) ^ 2 < reach * reach
			then
				Map.clearTile(tile)
				n += 1
			end
		end
	end
	return n
end

-- Removes what stands on a tile and leaves it open.
function Map.clearTile(tile)
	if tile.placed then
		tile.placed:Delete()
		tile.placed = nil
	end
	tile.kind = "open"
	tile.hits, tile.pieces, tile.sx, tile.sy, tile.golden = nil, nil, nil, nil, nil
end

-- Looks at a tile's ground again after it changed.
function Map.refresh(tile)
	if tile.kind ~= "open" and tile.kind ~= "wild" then
		return
	end
	local x, y = center(tile.ix, tile.iy)
	local top, low, tall = plan.square(x, y, tile.top)
	if top then
		tile.top, tile.low = top, low
		tile.kind = if tall then "wild" else "open"
	end
end

-- Blows a burnt hole in the ground, along with what the mode put there. Track stays.
function Map.blast(p, radius: number)
	Ground.crater(p, radius, Tuning.craterDepth)
	for dx = -1, 1 do
		for dy = -1, 1 do
			local ix, iy = Map.tileAt(p.x + dx * radius, p.y + dy * radius)
			local tile = plan and plan.tiles[key(ix, iy)]
			if tile and (tile.kind == "tree" or tile.kind == "rock" or tile.kind == "boulder") then
				Map.clearTile(tile)
			end
		end
	end
	-- the hole is there a moment later
	task.delay(0.5, function()
		for dx = -1, 1 do
			for dy = -1, 1 do
				local ix, iy = Map.tileAt(p.x + dx * radius, p.y + dy * radius)
				local tile = plan and plan.tiles[key(ix, iy)]
				if tile then
					Map.refresh(tile)
				end
			end
		end
	end)
end

-- Whether a tile is far from every part of the route from tile n on. The world is made far ahead of the
-- track, so the end of the track is well before the last tile that is made.
function Map.strays(path: { any }, n: number, tile): boolean
	for i = math.max(n, 1), #path do
		if (path[i].ix - tile.ix) ^ 2 + (path[i].iy - tile.iy) ^ 2 <= Tuning.strayTiles ^ 2 then
			return false
		end
	end
	return true
end

-- Whether a tile is in another branch of the canyon than the route is beside it.
local function elsewhere(tile): boolean
	local row = plan.row
	local x, y = center(tile.ix, tile.iy)
	local on = Canyon.branch(x, y, row)
	-- the latest part first: what was made in the other branch stays in the route
	for n = #plan.path, first, -1 do
		local node = plan.path[n]
		if node.ix == tile.ix then
			local _, at = center(node.ix, node.iy)
			local side = Canyon.branch(x, at, row)
			return side ~= on and math.abs(Canyon.arm(x, row, side) - Canyon.arm(x, row, on)) > 1200
		end
	end
	return false
end

-- Makes the route go on from a tile, heading d, when the players build away from it.
function Map.follow(tile, d: number)
	local path = plan.path
	if plan.row then
		-- the route stays on the floor of a canyon: from the top of a wall there is no way down
		local x, y = center(tile.ix, tile.iy)
		if tile.top > Canyon.floor(x, Canyon.row(y)) + Tuning.bridgeHighest then
			return
		end
	end
	if not Map.strays(path, first, tile) and not (plan.row and elsewhere(tile)) then
		return
	end
	-- the new route may cross the old one, or it could find no way on
	for _, node in path do
		plan.onPath[key(node.ix, node.iy)] = nil
	end
	for n = #path, plan.made + 1, -1 do
		path[n], plan.belts[n] = nil, nil
	end
	plan.decided = plan.made
	plan.beltAt = math.min(plan.beltAt, plan.made + 6)
	path[plan.made + 1] = { ix = tile.ix, iy = tile.iy, top = tile.top, wet = tile.wet }
	plan.onPath[key(tile.ix, tile.iy)] = plan.made + 1
	plan.d, plan.home, plan.run = d, d, 0
	if plan.row then
		local x, y = center(tile.ix, tile.iy)
		plan.row = Canyon.row(y)
		plan.arm, plan.takes = Canyon.branch(x, y, plan.row), {}
	end
end

-- Whether a part of the route that is still there is within reach of a point.
function Map.near(p, reach: number): boolean
	for n = first, if plan then #plan.path else 0 do
		local x, y = center(plan.path[n].ix, plan.path[n].iy)
		if (x - p.x) ^ 2 + (y - p.y) ^ 2 < reach * reach then
			return true
		end
	end
	return false
end

-- how far beside the route players may have dug
local DUG = 600

-- Takes away what the mode put around the route before tile n.
function Map.dropBefore(n: number)
	while first < n and nodes[first] do
		local node = plan.path[first]
		local x, y = center(node.ix, node.iy)
		Ground.changed(Vector3(x, y, node.top), DUG)
		for _, tile in nodes[first] do
			tile.gone = true
			if tile.placed then
				tile.placed:Delete()
			end
			plan.tiles[key(tile.ix, tile.iy)] = nil
		end
		nodes[first] = nil
		first += 1
	end
end

function Map.clear()
	for _, list in nodes do
		for _, tile in list do
			tile.gone = true
			if tile.placed then
				tile.placed:Delete()
			end
		end
	end
	plan, nodes, first, site = nil, {}, 1, nil
	queue, queueHead = {}, 1
	Ground.reset()
end

-- Picks where a run starts, and gives the point on the ground to bring the players to, where the
-- train will stand: the ground there is solid only once they are close.
function Map.pick(seed: number): Vector3
	Map.clear()
	local rng = Rng.new(seed)
	rng:next()
	local world = assert(Terrain.world, "Railroad Rampage needs a world with voxel terrain")
	if table.find(world.biomes, Canyon.MARK) then
		site = { seed = seed, at = Canyon.start(rng), canyon = true }
		Ground.setWater(Canyon.WATER)
		local x, y = center(Map.tileAt(site.at.x, site.at.y))
		x += Tuning.startPieces * Tuning.pieceUnits - 3.5 * T
		return Vector3(x, y, Canyon.floor(x, Canyon.row(y)))
	end
	local starts = {}
	for _, name in world.biomes do
		if NAMES[name] and NAMES[name].start then
			table.insert(starts, name)
		end
	end
	table.sort(starts)
	local from = Vector3(rng:int(-8, 8) * 20000, rng:int(-8, 8) * 20000, 0)
	site = {
		seed = seed,
		at = assert(
			world:FindBiome(if #starts > 0 then rng:pick(starts) else world.biomes[1], from),
			"no land to start on"
		),
	}
	return site.at
end

function Map.missing()
	return missing
end

-- how far to each side of the first track nothing may stand, and how far apart to look for it
local BESIDE, LOOK = 105, 35
-- digs that take what stands on the ground: how big each is, and how high. A tree only goes with a dig
-- that is big enough for it, so each time what still stands gets a bigger one
local CUTS = { { 140, 150 }, { 200, 150 }, { 260, 205 } }

-- Looks for what stands where the first track goes: the land's own trees reach far from their trunks.
-- dig is how often it was dug away before, or nil to only look. The ground is evened out after each dig.
-- Returns at how many places something stands.
function Map.clearStart(dig: number?): number
	local from, digs, found = plan.path[1], {}, 0
	local cut = dig and CUTS[math.min(dig + 1, #CUTS)]
	for _, h in plan.holes or {} do
		Ground.flatten(h.x, h.y, h.z, 100)
	end
	plan.holes = {}
	local x0, y0 = center(from.ix, from.iy)
	for along = 0, Tuning.startPieces * Tuning.pieceUnits + T, LOOK do
		local x = x0 - T / 2 + along
		local top = plan.path[math.min(along // T + 1, #plan.path)].top
		for off = -BESIDE, BESIDE, LOOK do
			local y, free = y0 + off, true
			-- from higher up too, for branches that hang over the track
			for _, up in { 0, 60 } do
				local z, inside = Ground.at(x, y, top + up)
				free = free and not inside and not (z and z - top > Tuning.cutUnits / 2)
			end
			if free then
				continue
			end
			found += 1
			local done = not cut
			for _, d in digs do
				done = done or (d.x - x) ^ 2 + (d.y - y) ^ 2 < 70 ^ 2
			end
			if not done then
				table.insert(digs, { x = x, y = y, z = top })
			end
		end
	end
	for _, d in digs do
		Ground.collapse(d.x, d.y, d.z + cut[2], cut[1])
		-- the first one is too small to reach the ground
		if dig > 0 then
			table.insert(plan.holes, d)
		end
	end
	return found
end

-- Makes the start of the world when the ground there is solid. Returns whether it did.
function Map.start(): boolean
	if plan then
		return true
	end
	local ix, iy = Map.tileAt(site.at.x, site.at.y)
	local x, y = center(ix, iy)
	local top = Ground.square(x, y, site.at.z + 60)
	if not top then
		return false
	end
	local made = Map.newPlan(site.seed, ix, iy, top, Ground.square, site.canyon, Ground.inside)
	while made.made < Tuning.startTiles do
		local list = Map.planNode(made)
		if not list then
			nodes = {}
			return false
		end
		nodes[made.made] = list
	end
	plan = made
	local ore, wood = Map.stock(made)
	missing = { ore = ore, wood = wood }
	-- the start is open ground
	for i = 1, Tuning.startTiles do
		enqueue(nodes[i])
		for _, tile in nodes[i] do
			if tile.kind == "wild" and tile.dist <= 1.5 then
				local tx, ty = center(tile.ix, tile.iy)
				for _, s in { { 0, 0 }, { 50, 50 }, { 50, -50 }, { -50, 50 }, { -50, -50 } } do
					local z, inside = Ground.at(tx + s[1], ty + s[2], tile.top)
					if inside or (z and z - tile.top > 50) then
						Ground.fell(tx + s[1], ty + s[2], tile.top)
					end
				end
				tile.kind = "open"
			end
		end
	end
	return true
end

return Map
