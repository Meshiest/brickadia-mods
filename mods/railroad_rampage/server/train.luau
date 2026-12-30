--!nonstrict
-- The train: wagons that each ride the line on one rigid rail follower, and the store they
-- share. The first wagon keeps the speed; the others keep their distance to the one ahead.

local Jukebox = require("./jukebox")
local Tuning = require("./tuning")
local Assets = require("./assets")
local State = require("./state")
local Blocks = require("./blocks")
local Track = require("./track")
local Use = require("./use")
local hi = require("./text").hi

local Train = {}

-- how much faster than the engine a wagon closes a gap, in studs per second
local CATCH_UP = 12

-- Half the length and width of a wagon's body.
local HALF = { x = 100, y = 25 }

-- how long a blown up wagon's wheels fly around, in seconds
local WRECK_SECONDS = 4
-- how long a wagon stands at the end of the track before it blows up
local FUSE_SECONDS = 0.25

local BOOM = assert(Content.Explosion.Get("base:explosions/pipe_bomb"))

local wagons = {}
local store
local speed = 0
-- where the first wagon was last, for when none are left
local lastAt, lastPosition = 0, nil
-- set by run.luau: handles a player using a part of a wagon, and says what that would do
local onUse, onHint = nil, nil

Train.NAMES = {
	engine = "Engine",
	storage = "Storage",
	crafter = "Crafter",
	turret = "Turret",
	bomb = "Pipe Bomb wagon",
	magnet = "Magnet",
	medic = "Medicine wagon",
	minigun = "Minigun wagon",
	tesla = "Tesla wagon",
	brake = "Brake wagon",
	converter = "Converter wagon",
	mint = "Mint wagon",
	compactor = "Compactor",
	passenger = "Passenger Princess wagon",
	dj = "DJ wagon",
}

-- What the wagons that make something need for it. Players load it into the wagon itself.
Train.SUPPLY = { bomb = "ore", medic = "wood", tesla = "ore", mint = "track" }

-- What the upgrade after a level adds to the damage of shots, given the damage at each level.
local function moreDamage(damage: { number }, level: number): string
	local more = damage[level + 2] / damage[level + 1] - 1
	return `Shots do {hi(math.round(more * 100) .. "%")} more damage`
end

-- What the hatch on a wagon does, by the wagon's kind. prices has one entry per level, and
-- detail(level) says what the next one after a level brings. second is what a Damage hatch does. A
-- wagon's load has the level by the name key, or else level.
Train.UPGRADES = {
	storage = {
		label = "Bigger Storage",
		icon = "boxes-stacked",
		prices = { 2, 5, 12, 25, 50, 90, 150, 250 },
		detail = function()
			local ammo = Tuning.ammoPerLevel * State.playing()
			local meds = Tuning.medsPerLevel * State.playing()
			return `Holds {hi(Tuning.storagePerLevel)} more wood and ore, {hi(ammo)} more ammo, and {hi(
				meds
			)} more meds`
		end,
	},
	crafter = {
		label = "Bigger Crafter",
		icon = "road",
		prices = { 2, 5, 12, 25, 50, 90, 150, 250 },
		detail = function()
			return `Holds {hi(Tuning.trackPerLevel)} more track`
		end,
	},
	bomb = {
		label = "Bigger Blast",
		icon = "bomb",
		prices = { 3, 8, 20, 50, 120 },
		detail = function(level: number)
			local reach = hi(Tuning.bombUnits[level + 2] // 10)
			return `Pipe bombs reach {reach} studs{if level + 2 == Tuning.boulderLevel
				then " and break boulders"
				else ""}`
		end,
	},
	magnet = {
		label = "Stronger Magnet",
		icon = "magnet",
		prices = { 3, 8, 18, 40, 80, 160 },
		detail = function(level: number)
			return `Pulls from {hi(Tuning.magnetUnits[level + 2] // 10)} studs away`
		end,
	},
	medic = {
		label = "Faster Medicine",
		icon = "kit-medical",
		prices = { 3, 8, 18, 40, 80, 160 },
		detail = function(level: number)
			return `Makes first aid every {hi(Tuning.kitSeconds[level + 2])} seconds`
		end,
	},
	turret = {
		label = "Stronger Cannon",
		icon = "burst",
		prices = { 4, 10, 24, 50, 100, 200 },
		detail = function(level: number)
			return moreDamage(Tuning.turretPower, level)
		end,
	},
	mint = {
		label = "Better Mint",
		icon = "coins",
		prices = { 10, 25, 55, 110, 200 },
		detail = function(level: number)
			return `Makes {hi(Tuning.mintGold)} gold from {hi(Tuning.mintTrack[level + 2])} track`
		end,
	},
	tesla = {
		label = "More Lightning",
		icon = "bolt",
		prices = { 5, 12, 28, 60, 120, 220 },
		detail = function(level: number)
			return `Zaps {hi(Tuning.teslaTargets[level + 2])} enemies at once`
		end,
	},
	brake = {
		label = "Stronger Brake",
		icon = "hand",
		prices = { 3, 8, 18, 40, 80, 160 },
		detail = function(level: number)
			return `Slows the train for {hi(Tuning.brakeSeconds[level + 2])} seconds`
		end,
	},
	converter = {
		label = "Better Trade",
		icon = "right-left",
		prices = { 6, 20 },
		detail = function(level: number)
			local trade = Tuning.converts[level + 2]
			return `Turns {hi(trade[1])} into {hi(trade[2])}`
		end,
	},
	compactor = {
		label = "Stronger Press",
		icon = "compress",
		prices = { 6, 18, 45 },
		detail = function(level: number)
			return `Presses {hi(Tuning.compacts[level + 2])} into {hi(1)}, and faster`
		end,
	},
	minigun = {
		label = "Ammo Saver",
		icon = "recycle",
		prices = { 4, 10, 22, 45, 80, 140, 240 },
		detail = function(level: number)
			return `{hi(100)} shots take {hi(math.round(Tuning.gunnerAmmo[level + 2] * 100))} ammo`
		end,
		second = {
			key = "damage",
			label = "Harder Hits",
			icon = "burst",
			prices = { 5, 12, 26, 55, 100, 170, 280 },
			detail = function(level: number)
				return moreDamage(Tuning.gunnerDamage, level)
			end,
		},
	},
}

local function newStore()
	return {
		wood = 0,
		ore = 0,
		track = 0,
		ammo = Tuning.startAmmo * State.playing(),
		meds = Tuning.startMeds * State.playing(),
		craft = 0,
		blocks = Blocks.new(),
	}
end
store = newStore()

function Train.handlers(use, hint)
	onUse, onHint = use, hint
end

function Train.wagons()
	return wagons
end

function Train.store()
	return store
end

function Train.count(kind: string): number
	local n = 0
	for _, w in wagons do
		if w.kind == kind and not w.coming then
			n += 1
		end
	end
	return n
end

-- How often the wagons of a kind were upgraded, all together.
local function levels(kind: string): number
	local n = 0
	for _, w in wagons do
		if w.kind == kind and not w.coming then
			n += w.load.level
		end
	end
	return n
end

function Train.capacity(kind: string): number
	if kind == "ammo" then
		return (Tuning.ammoMost + Tuning.ammoPerLevel * levels("storage")) * State.playing()
	elseif kind == "meds" then
		return (Tuning.medsMost + Tuning.medsPerLevel * levels("storage")) * State.playing()
	end
	if kind == "track" then
		return Tuning.trackPerCrafter * Train.count("crafter")
			+ Tuning.trackPerLevel * levels("crafter")
	end
	local room = Tuning.storagePerWagon * State.trackCost() * Train.count("storage")
		+ Tuning.storagePerLevel * levels("storage")
	-- always enough for a track, or there could be no more of them
	return math.max(room, State.trackCost(), Tuning.brakeCost)
		+ Blocks.saved(store.blocks, kind, store[kind])
end

-- How much ammo 1 ore makes, or how many meds 1 wood does.
function Train.refill(kind: string): number
	return (if kind == "meds" then Tuning.medsPerWood else Tuning.ammoPerOre) * State.playing()
end

-- Makes the ammo and the meds fit the players there are now, when there were a number of them before.
-- Everyone's share stays the same.
function Train.shareOut(before: number)
	local by = State.playing() / before
	store.ammo *= by
	store.meds *= by
end

-- What a hatch of a wagon does, and the level it is at.
function Train.hatch(w, part: string?): (any, number)
	local u = Train.UPGRADES[w.kind]
	if part == "Damage" then
		u = u.second
	end
	return u, u and w.load[u.key or "level"] or 0
end

-- What the next level of a wagon costs, or nil when there is none.
function Train.price(w, part: string?): number?
	local u, level = Train.hatch(w, part)
	return if u then u.prices[level + 1] else nil
end

-- Buys the next level of a wagon with the train's gold. Returns false and the reason when it can't.
function Train.upgrade(w, part: string?): (boolean, string?)
	local u, level = Train.hatch(w, part)
	local price = Train.price(w, part)
	if not price then
		return false, "This wagon is at its highest level"
	elseif not State.pay(price) then
		return false, `{u.label} costs {hi(price)} gold, and the train has {hi(State.now().gold)}`
	end
	w.load[u.key or "level"] = level + 1
	Train.showGoods(w)
	return true
end

-- Puts up to n of a kind on the train. Returns how much fit.
function Train.stow(kind: string, n: number): number
	local got = math.min(n, math.max(Train.capacity(kind) - store[kind], 0))
	store[kind] += got
	return got
end

-- How many of n blocks of a kind fit on the train.
function Train.roomForBlocks(kind: string, n: number): number
	return math.clamp(math.floor(Train.capacity(kind) - store[kind]), 0, n)
end

function Train.stowBlocks(kind: string, n: number, has: number)
	Blocks.add(Blocks.open(store.blocks[kind], store[kind]), n, has)
	store[kind] += has
end

-- The most that a wagon holds of what it needs.
function Train.supplyMost(w): number
	return if w.kind == "mint" then Tuning.mintMost else Tuning.supplyMost
end

-- Puts up to n of a kind into a wagon: into its own supply where it has one, which takes nothing else,
-- or else on the train. Returns how much fit.
function Train.put(w, kind: string, n: number): number
	local needs = Train.SUPPLY[w.kind]
	if w.kind == "compactor" then
		local have = w.load.loose[kind]
		local fits = if have then math.clamp(Tuning.compactHolds - have, 0, n) else 0
		if have then
			w.load.loose[kind] += fits
		end
		return fits
	elseif not needs then
		return Train.stow(kind, n)
	elseif needs ~= kind then
		return 0
	end
	local got = math.clamp(Train.supplyMost(w) - w.load.supply, 0, n)
	w.load.supply += got
	return got
end

-- Why a wagon has no place for a kind.
function Train.refusal(w, kind: string): string
	local needs = Train.SUPPLY[w.kind]
	if w.kind == "compactor" then
		return if w.load.loose[kind]
			then `Compactor is full of {kind}`
			else "The Compactor only takes wood and ore"
	end
	return if needs and needs ~= kind
		then `The {Train.NAMES[w.kind]} only takes {needs}`
		else `{if needs then Train.NAMES[w.kind] else "Train"} is full of {kind}`
end

-- The wagon that a brick is part of, or nil.
function Train.withBrick(brick)
	for _, w in wagons do
		if brick and not w.coming and table.find(w.grids, brick.grid) then
			return w
		end
	end
	return nil
end

local function followerOf(grid)
	for _, b in grid:Bricks() do
		for _, c in b.components do
			if string.find(tostring(c.type), "Follower", 1, true) then
				return c
			end
		end
	end
	return nil
end

-- Blows the horn of the engine: toots lists how many seconds each one lasts. The notes slide up to
-- their pitch, as the air builds up.
function Train.horn(toots: { number })
	local w = wagons[1]
	if not w or #w.horn == 0 or w.tooting then
		return
	end
	w.tooting = true
	local function set(on: boolean, pitch: number)
		for _, voice in w.horn do
			voice.emitter.pitchMultiplier = voice.pitch * pitch
			voice.emitter.enabled = on
		end
	end
	task.spawn(function()
		for _, seconds in toots do
			for _, pitch in { 0.95, 0.965, 0.98, 1 } do
				if not w.grid.alive then
					return
				end
				set(true, pitch)
				task.wait(0.03)
			end
			task.wait(seconds)
			if not w.grid.alive then
				return
			end
			set(false, 1)
			task.wait(0.25)
		end
		w.tooting = false
	end)
end

-- Hangs the tools the team has now on a wagon. The part that holds one is named after it.
local function showTools(w)
	for _, c in w.racks do
		c.pickupClass = Assets.pickups[c.itemNameOverride][State.has("Tools") + 1]
	end
end

function Train.showTools()
	for _, w in wagons do
		if not w.coming then
			showTools(w)
		end
	end
end

-- Shows an arrow over the crafter wagons, or hides it.
function Train.point(on: boolean)
	for _, w in Train.wagons() do
		if w.arrow and w.pointing ~= on then
			w.pointing = on
			w.arrow.text = if on then "<icon>arrow-down</>" else " "
		end
	end
end

-- Shows what lies ready on a wagon: pipe bombs in the color of its level, or first aid.
function Train.showGoods(w)
	for i, c in w.bench or {} do
		if w.kind == "medic" then
			c.pickupClass = if i <= w.load.kits then Assets.firstAid else nil
		else
			c.pickupClass = if i <= w.load.bombs then Assets.bombs[w.load.level + 1].pickup else nil
		end
	end
end

-- the most layers of track in the bay of a crafter wagon
local LAYERS = 6

-- How many layers of track to show for the track that is ready, out of the most there is room for.
function Train.layers(ready: number, most: number): number
	return math.clamp(math.ceil(LAYERS * ready / math.max(most, 1)), 0, LAYERS)
end

-- Stacks the track that is ready in the bays of the crafter wagons.
function Train.showTrack()
	local n = Train.layers(store.track, Train.capacity("track"))
	for _, w in Train.wagons() do
		if w.kind == "crafter" and not w.coming and w.stacked ~= n then
			w.stacked = n
			for i, layer in w.layers do
				for _, b in layer do
					b.visible = i <= n
				end
			end
		end
	end
end

-- load is what a wagon keeps when it is carried around: its levels, its supply, and what lies ready
-- on it.
local function newLoad()
	return {
		level = 0,
		damage = 0,
		supply = 0,
		bombs = 0,
		kits = 0,
		loose = { wood = 0, ore = 0 },
		blocks = Blocks.new(),
	}
end

local function place(kind: string, s: number, load: any?)
	local x, y, z, yaw = Track.at(s)
	local spawned = assert(
		Assets.prefab("wagon_" .. kind)
			:Spawn(Transform(Vector3(x, y, z), Quat.FromAxisAngle(Vector3(0, 0, 1), math.rad(yaw)))),
		"could not make a wagon"
	)
	local grid = spawned.grid
	local follower = assert(followerOf(grid), "the wagon has no rail follower")
	follower.speed = 0
	follower:Connect()
	local w = { kind = kind, spawned = spawned, grid = grid, follower = follower, base = s, s = s }
	w.load = load or newLoad()
	w.entries, w.racks, w.bench, w.layers = {}, {}, {}, {}
	-- the rumble of the wheels
	w.rumble = Component.AudioEmitter:Get(follower.brick)
	w.horn = {}
	-- a part of a wagon that turns is a grid of its own, on a bearing
	w.grids, w.seats = { grid }, {}
	for _, e in spawned.entities do
		if e ~= grid and typeof(e) == "Grid" then
			table.insert(w.grids, e)
		end
	end
	local bricks = {}
	for _, g in w.grids do
		table.move(g:Bricks(), 1, #g:Bricks(), #bricks + 1, bricks)
	end
	for _, b in bricks do
		local bearing = Component.JointRigidBearing:Get(b)
		if bearing and typeof(b.jointTarget) == "Grid" then
			w.bearing = bearing
		end
		local voice = b ~= follower.brick and Component.AudioEmitter:Get(b)
		if voice then
			table.insert(w.horn, { emitter = voice, pitch = voice.pitchMultiplier })
		end
		local seat = Component.Seat:Get(b)
		if seat then
			w.seat = seat
			table.insert(w.seats, seat)
			table.insert(
				w.entries,
				Use.register({ b }, {
					hint = function(character)
						return onHint and onHint(w, "Seat", character)
					end,
				})
			)
		end
		-- the only empty text on a wagon is where its arrow goes
		local sign = Component.TextDisplay:Get(b)
		if sign and sign.text == " " then
			w.arrow = sign
		end
		local model = Component.PickupItem:Get(b)
		if model then
			local n = tonumber(string.match(model.itemNameOverride, "^goods(%d)$"))
			if n then
				w.bench[n] = model
			else
				table.insert(w.racks, model)
			end
		end
		-- the message is the part of the wagon, which players shouldn't see
		local interact = Component.Interact:Get(b)
		local part = interact and interact.message
		if part and part ~= "" then
			interact.message = ""
			local layer = tonumber(string.match(part, "^Track(%d)$"))
			if layer then
				part = "Track"
				w.layers[layer] = w.layers[layer] or {}
				table.insert(w.layers[layer], b)
			end
			table.insert(
				w.entries,
				Use.register({ b }, {
					part = part,
					use = function(character)
						return onUse and onUse(w, part, character)
					end,
					hint = function(character)
						return onHint and onHint(w, part, character)
					end,
				})
			)
		end
	end
	showTools(w)
	Train.showGoods(w)
	if kind == "dj" then
		Jukebox.play(w)
	end
	return w
end

local function drop(w, after: number?)
	for _, e in w.entries do
		Use.forget(e)
	end
	local function delete()
		if w.spawned.alive then
			w.spawned:Delete()
		end
	end
	if after then
		task.delay(after, delete)
	else
		delete()
	end
end

-- Blasts a wagon to pieces. Its bricks can't be destroyed before that. Where the game mode has
-- no destruction, they go with the wheels.
local function wreck(w)
	local at = w.grid.position + Vector3(0, 0, 50)
	local wheels = {}
	for _, e in w.spawned.entities do
		if not table.find(w.grids, e) then
			table.insert(wheels, e)
		end
	end
	w.follower.speed = 0
	for _, g in w.grids do
		for _, b in g:Bricks() do
			b.indestructible = false
		end
	end
	-- players' games learn that before the blast
	task.delay(FUSE_SECONDS, function()
		Explosion.Spawn(BOOM, at, nil, nil, 2.5, 0)
		Assets.sound("wreck", at)
		for _, e in wheels do
			if e.alive then
				e.enableGravity = true
				e.velocity = (e.position - at) * 4 + Vector3(0, 0, 500)
			end
		end
	end)
end

-- Makes a new train whose engine stands at length s.
function Train.reset(kinds: { string }?, s: number?)
	for _, w in wagons do
		if not w.coming then
			drop(w)
		end
	end
	wagons = {}
	store = newStore()
	speed = 0
	lastAt, lastPosition = s or 0, nil
	for i, kind in kinds or {} do
		table.insert(wagons, place(kind, s - (i - 1) * Tuning.wagonSpacing))
	end
end

function Train.setSpeed(v: number)
	speed = v
end

function Train.speed(): number
	return speed
end

-- Where the engine is along the line.
function Train.at(): number
	return if wagons[1] then wagons[1].s else lastAt
end

function Train.tail(): number
	return if wagons[#wagons] then wagons[#wagons].s else lastAt
end

-- The world position of the engine, or of the last wagon to blow up when none are left.
function Train.position()
	local w = wagons[1]
	return if w and not w.coming and w.grid.alive then w.grid.position else lastPosition
end

-- Studs of track left ahead of the engine's nose.
function Train.left(): number
	return Track.length() - Train.at() - Tuning.noseStuds
end

-- The rails' real length differs a little from the line's sums on slopes. The engine's place
-- in the world settles it, for every wagon at once so their gaps stay.
local function correct(engine)
	local p = engine.grid.position
	local off = Track.locate(p.x, p.y, engine.s) - engine.s
	if math.abs(off) > 0.02 and math.abs(off) < 4 then
		for _, w in wagons do
			if not w.coming then
				w.base += off
				w.s += off
			end
		end
	end
end

-- Reads where the wagons are and sets their speeds. A wagon that was just added is only a
-- gap at first: the ones behind fall back, and it appears once the gap is long enough. Call
-- it every tick.
function Train.step()
	local ahead = nil
	for i, w in wagons do
		if w.coming then
			w.s = ahead.s - Tuning.wagonSpacing
			local behind = wagons[i + 1]
			if
				not behind or (not behind.coming and w.s - behind.s >= Tuning.wagonSpacing - 0.5)
			then
				local made = place(w.kind, w.s, w.load)
				wagons[i] = made
				w = made
			end
		elseif w.grid.alive then
			local f = w.follower
			if not f.attached then
				f:Connect()
			end
			w.s = w.base + f.currentPosition
			if i == 1 then
				correct(w)
			end
			local v = speed
			if ahead then
				local gap = ahead.s - Tuning.wagonSpacing - w.s
				if math.abs(gap) > 0.02 then
					v = math.clamp(speed + gap * 4, -CATCH_UP, speed + CATCH_UP)
				end
			end
			if f.speed ~= v then
				f.speed = v
			end
			if w.rumble and w.rumble.enabled ~= (speed > 0) then
				w.rumble.enabled = speed > 0
			end
		end
		ahead = w
	end
end

-- Whether every wagon is at its place behind the one ahead.
function Train.settled(): boolean
	for i = 2, #wagons do
		if wagons[i].coming then
			return false
		end
		if math.abs(wagons[i - 1].s - Tuning.wagonSpacing - wagons[i].s) > 0.3 then
			return false
		end
	end
	return true
end

-- Blows up the first wagon and takes it away, so the next one leads. It hurts nobody.
function Train.blowUp()
	local w = table.remove(wagons, 1)
	if not w then
		return
	end
	lastAt = w.s
	if not w.coming then
		if w.grid.alive then
			lastPosition = w.grid.position
			wreck(w)
		end
		drop(w, WRECK_SECONDS)
	end
	-- one that didn't appear yet has nothing to follow
	while wagons[1] and wagons[1].coming do
		table.remove(wagons, 1)
	end
end

-- Takes a wagon off the train. Returns what no longer fits in the store, by kind.
function Train.remove(w)
	local i = table.find(wagons, w)
	if not i or i == 1 then
		return nil
	end
	table.remove(wagons, i)
	if not w.coming then
		drop(w)
	end
	local spilled = {}
	for _, kind in { "wood", "ore", "track" } do
		local over = store[kind] - Train.capacity(kind)
		if over > 0 then
			store[kind] -= over
			spilled[kind] = over
		end
	end
	return spilled
end

-- How much line there is behind the middle of the last wagon, once all those on their way in are there.
-- Each of them moves the others back by one place. from is where the line starts.
function Train.room(list, from: number): number
	local last, coming = from, 0
	for _, w in list do
		if w.coming then
			coming += 1
		else
			last = w.s
		end
	end
	return last - coming * Tuning.wagonSpacing - from
end

-- Adds a wagon right behind wagon w, with the load it had before. Returns false and the reason when
-- there is no room.
function Train.insert(kind: string, w, load: any?): (boolean, string?)
	local i = table.find(wagons, w)
	if not i then
		return false, "That wagon isn't on the train"
	end
	if #wagons >= Tuning.maxWagons then
		return false, "The train is full"
	end
	if Train.room(wagons, Track.first()) < Tuning.wagonSpacing + Tuning.noseStuds then
		return false, "There isn't enough track behind the train yet"
	end
	table.insert(wagons, i + 1, {
		kind = kind,
		coming = true,
		s = w.s - Tuning.wagonSpacing,
		load = load or newLoad(),
	})
	return true
end

-- The wagon nearest to a world position, the distance to its body in units, and the point of
-- the body that is closest.
function Train.nearest(p, kind: string?)
	local best, bestD, at = nil, math.huge, nil
	for _, w in wagons do
		if not w.coming and w.grid.alive and (not kind or w.kind == kind) then
			local t = w.grid.transform
			local q = t:InverseTransformPos(p)
			local side = t:TransformPos(
				Vector3(math.clamp(q.x, -HALF.x, HALF.x), math.clamp(q.y, -HALF.y, HALF.y), 0)
			)
			local d = side:Dist(p)
			if d < bestD then
				best, bestD, at = w, d, side
			end
		end
	end
	return best, bestD, at
end

-- Whether a point is inside of a Passenger Princess wagon, between its floor and its roof.
function Train.inside(w, p: Vector3): boolean
	local seat = w.seats and w.seats[1]
	if w.kind ~= "passenger" or not seat or not seat.alive then
		return false
	end
	local at = w.grid.transform:InverseTransformPos(p)
	local up = at.z - seat.brick.position.z
	return math.abs(at.x) < 96 and math.abs(at.y) < 40 and up > -30 and up < 60
end

-- Who sits in a Passenger Princess wagon, by tostring(character).
function Train.riders(): { [string]: boolean }
	local out = {}
	for _, w in wagons do
		if w.kind == "passenger" and w.grid.alive then
			for _, seat in w.seats or {} do
				local c = seat.alive and seat.sittingCharacter
				if c then
					out[tostring(c)] = true
				end
			end
		end
	end
	return out
end

-- Crafts track for dt seconds. Returns how much track it made.
function Train.work(dt: number): number
	local made = 0
	local crafters, cost = Train.count("crafter"), State.trackCost()
	if
		crafters > 0
		and store.wood >= cost
		and store.ore >= cost
		and store.track < Train.capacity("track")
	then
		store.craft += dt * crafters / State.craftSeconds()
		while
			store.craft >= 1
			and store.wood >= cost
			and store.ore >= cost
			and store.track < Train.capacity("track")
		do
			store.craft -= 1
			store.wood -= cost
			store.ore -= cost
			store.track += 1
			made += 1
		end
	else
		store.craft = 0
	end
	return made
end

return Train
