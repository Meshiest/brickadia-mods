--!nonstrict
-- A run: the train follows the track players lay along the winding path until it runs out.
--
-- States: idle (nobody plays), travel (the players are brought to where the run starts, and
-- the ground there loads), ready (the train is about to leave), going, and over.

local Helpers = require("@lib_helpers/server/api")
local Tuning = require("./tuning")
local Ailments = require("./ailments")
local Assets = require("./assets")
local Shop = require("./shop")
local Works = require("./works")
local Compactor = require("./compactor")
local State = require("./state")
local Rng = require("./rng")
local Map = require("./map")
local Track = require("./track")
local Train = require("./train")
local Loot = require("./loot")
local Carry = require("./carry")
local Harvest = require("./harvest")
local Mobs = require("./mobs")
local Squads = require("./squads")
local Night = require("./night")
local Hunt = require("./hunt")
local Jukebox = require("./jukebox")
local Drones = require("./drones")
local Pace = require("./pace")
local Spear = require("./spear")
local Bridge = require("./bridge")
local Bombs = require("./bombs")
local Magnet = require("./magnet")
local Medic = require("./medic")
local Gunner = require("./gunner")
local Stuck = require("./stuck")
local Pocket = require("./pocket")
local Stops = require("./stops")
local Health = require("./health")
local Hud = require("./hud")
local Use = require("./use")
local Ground = require("./ground")
local Text = require("./text")
local Tips = require("./tips")
local Guns = require("../define/guns") :: any
local hi, good = Text.hi, Text.good

local Run = {}

local log = Helpers.logger("railroad_rampage")
local T = Tuning.tileUnits

local run = { state = "idle" }
-- bots that tests play with, on top of the server's players
local actors = {}
local best = 0
-- each player's last character, whose tool the next one gets
local lastBody = {}
-- by player: the ammo of one who died in this run and isn't back yet
local fallen = {}

function Run.get()
	return run
end

function Run.actors(list)
	actors = list
end

-- Every living character that plays.
local function characters()
	local out = {}
	for _, p in Game.Players() do
		local c = p.character
		if c and c.alive and not c.dead then
			table.insert(out, c)
		end
	end
	for _, c in actors do
		if c.alive and not c.dead then
			table.insert(out, c)
		end
	end
	return out
end
Run.characters = characters

-- by tostring(player): when it last had a living character
local seenAt = {}

-- How many play, which sets how hard the run is. Those in builder mode don't count, and neither do
-- those who watch: they have no character for longer than it takes to respawn.
local function crewSize(): number
	local now, n = os.clock(), 0
	for _, p in Game.Players() do
		local k, c = tostring(p), p.character
		if c and c.alive and not c.dead then
			seenAt[k] = now
		end
		local building = p.team and p.team.isBuilder
		if not building and now - (seenAt[k] or -math.huge) < Tuning.awaySeconds then
			n += 1
		end
	end
	for _, c in actors do
		if c.alive and not c.dead then
			n += 1
		end
	end
	return n
end
Run.crewSize = crewSize

local function tell(character, text: string)
	if character.player then
		Hud.toast(character.player, text)
	else
		run.lastTold = text
	end
end

local function say(text: string)
	run.lastSaid = text
	for _, p in Game.Players() do
		Hud.toast(p, text, 5)
	end
end

-- tiles around a wagon to stand on, the closest first, and places on each of them
local AROUND =
	{ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 }, { 0, 2 }, { 0, -2 }, { 2, 0 }, { -2, 0 } }
local CORNERS = { { 45, 45 }, { -45, -45 }, { 45, -45 }, { -45, 45 } }
-- how far apart players are put, and from the train, past its running boards
local APART, CLEAR = 85, 68
-- how far above or below a wagon the ground beside it can be, and how high above a wagon players are
-- put when there is none
local LEVEL, ROOF = 80, 140
-- how far to the side of the track the rows of players are before there is a train
local ROWS = { 125, -125, 210, -210 }
-- where players were put a moment ago: { x, y, at }
local given = {}

local function builds(character): boolean
	local team = character.player and character.player.team
	return team ~= nil and team.isBuilder
end

-- Whether a character goes where it wants, through the ground too: in builder mode, or flying. It only
-- comes along to where a new run starts.
local function roams(character): boolean
	return character.isFlying or builds(character)
end

-- A spot on the ground beside the train for a character, away from all others: x, y, and the
-- ground's height. When it's crowded, the one with the most room, and on a bridge, a roof.
local function beside(character): (number, number, number)
	local now, others = os.clock(), {}
	for i = #given, 1, -1 do
		if now - given[i].at > 2 then
			table.remove(given, i)
		else
			table.insert(others, given[i])
		end
	end
	for _, c in characters() do
		if c ~= character then
			table.insert(others, c.position)
		end
	end
	local best, room = nil, -1
	for _, w in Train.wagons() do
		if w.coming or not w.grid.alive then
			continue
		end
		local p = w.grid.position
		for _, o in AROUND do
			local tile = Map.under({ x = p.x + o[1] * T, y = p.y + o[2] * T })
			if not tile or tile.kind ~= "open" then
				continue
			end
			local mx, my = Map.center(tile.ix, tile.iy)
			for _, c in CORNERS do
				local x, y = mx + c[1], my + c[2]
				local _, off = Train.nearest(Vector3(x, y, p.z))
				if off < CLEAR then
					continue
				end
				local least = math.huge
				for _, q in others do
					least = math.min(least, math.sqrt((q.x - x) ^ 2 + (q.y - y) ^ 2))
				end
				if least > room then
					-- beside a bridge the ground is the bed of the river, far below the train
					local z, inside = Ground.at(x, y, p.z)
					z = z or Map.top(tile)
					if not inside and math.abs(z - p.z) < LEVEL then
						best, room = { x = x, y = y, z = z, at = now }, least
					end
				end
				if room >= APART then
					break
				end
			end
			if room >= APART then
				break
			end
		end
		if room >= APART then
			break
		end
	end
	if best then
		table.insert(given, best)
		return best.x, best.y, best.z
	end
	-- the whole train is on a bridge: on a roof
	for _, w in Train.wagons() do
		if w.coming or not w.grid.alive then
			continue
		end
		for _, along in { -60, 0, 60 } do
			local at = w.grid.transform:TransformPos(Vector3(along, 0, ROOF))
			local least = math.huge
			for _, q in others do
				least = math.min(least, math.sqrt((q.x - at.x) ^ 2 + (q.y - at.y) ^ 2))
			end
			if least > room then
				best, room = { x = at.x, y = at.y, z = at.z, at = now }, least
			end
		end
	end
	if best then
		table.insert(given, best)
		return best.x, best.y, best.z
	end
	-- no train yet: in two rows on each side of the place it comes to
	local p = Train.position() or run.site or Vector3(0, 0, 0)
	local x, y = p.x, p.y
	for n = 0, 59 do
		x, y = p.x + (2 - n // 4) * APART, p.y + ROWS[n % 4 + 1]
		local free = true
		for _, q in others do
			free = free and (q.x - x) ^ 2 + (q.y - y) ^ 2 > (APART - 10) ^ 2
		end
		if free then
			break
		end
	end
	table.insert(given, { x = x, y = y, z = p.z, at = now })
	return x, y, p.z + 60
end

-- The height of the train, below which players fell off the world.
local function trainHeight(): number
	local p = Train.position()
	return if p then p.z else 0
end

local function sendToTrain(character)
	if run.state ~= "travel" and roams(character) then
		return
	end
	local x, y, z = beside(character)
	character.transform = Transform(Vector3(x, y, z + 60), Quat.identity)
	character.velocity = Vector3(0, 0, 0)
end

-- Gives a new character its gun and its player's tool, beside the train.
local function setUp(character)
	if character.player then
		local id = tostring(character.player)
		Carry.inherit(lastBody[id], character)
		lastBody[id] = tostring(character)
	end
	Carry.of(character).ready = true
	character:ClearInventory()
	Carry.equip(character)
	local had = character.player and fallen[tostring(character.player)]
	if had then
		fallen[tostring(character.player)] = nil
		Carry.sameAmmo(character, had)
	end
	sendToTrain(character)
end

-- Using the train ---------------------------------------------------------------------------

-- Loads what a character carries into a wagon. track is loaded only when asked. Returns
-- how much was loaded, and the first material that found no room.
local function load(w, character, kinds): (number, string?)
	local total, full = 0, nil
	local shared = not Train.SUPPLY[w.kind] and w.kind ~= "compactor"
	for _, kind in kinds do
		local lot = Carry.of(character).blocks[kind]
		if shared and lot then
			-- blocks stay whole on the train
			local n, has = Carry.takeBlocks(character, kind, Train.roomForBlocks(kind, lot.n))
			Train.stowBlocks(kind, n, has)
			total += n
		end
		-- there is no use in pressing blocks again
		local have = if w.kind == "compactor"
			then Carry.loose(character, kind)
			else Carry.of(character)[kind]
		if have > 0 then
			local got = Carry.take(character, kind, Train.put(w, kind, have))
			total += got
			full = full or (if got < have then kind else nil)
		end
	end
	return total, full
end

-- Turns 1 ore into ammo for the train: one that a character carries, or else one of the train's.
local function fillAmmo(character): (boolean, string?)
	local store, most = Train.store(), Train.capacity("ammo")
	if math.ceil(store.ammo) >= most then
		return false, "The ammo box is full"
	elseif Carry.take(character, "ore", 1) == 0 then
		if store.ore < 1 then
			return false, "Bring ore to fill the ammo box"
		end
		store.ore -= 1
	end
	store.ammo = math.min(store.ammo + Tuning.ammoPerOre, most)
	return true
end

-- Puts down everything that a character carries, to free its arms for a wagon.
local function putDownAll(character)
	if Carry.of(character).crate then
		Run.setDown(character)
	end
	local p = character.position
	for _, item in Carry.empty(character) do
		Loot.drop(item.kind, item.n, p.x, p.y, p.z, "still", { by = character, load = item.load })
	end
end

-- the train can't do without these
local NEEDED = { storage = true, crafter = true }

local function takeWagon(w, character)
	if w.kind == "engine" then
		return tell(character, "The engine stays on the train")
	elseif Gunner.busy(w) then
		return tell(character, "Someone sits in this wagon")
	elseif NEEDED[w.kind] and Train.count(w.kind) == 1 then
		return tell(character, `The train needs at least one {Train.NAMES[w.kind]}`)
	end
	putDownAll(character)
	Carry.giveCrate(character, w.kind, w.load)
	local at, side = w.grid.position, Loot.beside(w, Train.wagons())
	for kind, n in Train.remove(w) or {} do
		Loot.drop(kind, n, side.x, side.y, side.z)
	end
	Assets.sound("place", at, 1, 0.6)
end

-- Sets the wagon that a character carries down in front of it.
function Run.setDown(character)
	local d, p = character.aimDirection, character.position
	local flat = Vector3(d.x, d.y, 0)
	local kind, load = Carry.takeCrate(character)
	if not kind then
		return
	end
	local way = if flat.x == 0 and flat.y == 0 then Vector3(1, 0, 0) else flat:Normalized()
	-- not through a wall
	local hit = Game.Raycast(p, way, Tuning.setDownUnits + 30)
	local far = if hit then math.max(hit.distance - 40, 0) else Tuning.setDownUnits
	local at = p + way * far
	Loot.drop("crate_" .. kind, 1, at.x, at.y, at.z + 20, "still", { load = load })
	Assets.sound("place", at, 1, 0.6)
end

-- Adds the wagon that a character carries behind wagon w of the train.
local function addWagon(w, character)
	local pack = Carry.of(character)
	local ok, why = Train.insert(pack.crate, w, pack.crateLoad)
	if not ok then
		Assets.soundFor(character, "refuse", 0.7)
		tell(character, why)
		return
	end
	Carry.takeCrate(character)
	-- the same click can use the wagon too
	pack.placedAt = os.clock()
	Assets.sound("place", character.position, 1, 0.7)
end

-- Adds the wagon that a character carries behind the one it looks at or stands next to.
function Run.placeWagon(character)
	if not Carry.of(character).crate or (run.state ~= "going" and run.state ~= "ready") then
		return
	end
	local hit = Game.Raycast(
		character.eyePosition,
		character.aimDirection,
		Tuning.useUnits,
		nil,
		Enum.TraceTarget.Brick
	)
	local w = hit and Train.withBrick(hit.brick)
	if not w then
		local near, d = Train.nearest(character.position)
		w = if d < Tuning.useUnits then near else nil
	end
	if not w then
		Assets.soundFor(character, "refuse", 0.7)
		tell(character, "Get close to the train to add the wagon, or right click to set it down")
	elseif not w.coming then
		addWagon(w, character)
	end
end

local FULL = "You can't carry more of that"

local function tellFull(character)
	Assets.soundFor(character, "refuse", 0.7)
	tell(character, if Carry.of(character).crate then "Set your wagon down first" else FULL)
end

-- Gives a character as much of the track that is ready as it can carry.
local function takeTrack(character)
	local store = Train.store()
	local got = Carry.give(character, "track", store.track)
	if got > 0 then
		store.track -= got
		return Assets.takeSoundFor(character, "track")
	end
	Assets.soundFor(character, "refuse", 0.7)
	return tell(
		character,
		if store.track > 0
			then FULL
			elseif
				math.min(store.wood, store.ore) < State.trackCost()
			then "The crafter needs wood and ore"
			else "The next track isn't ready yet"
	)
end

local function chat(text: string)
	for _, p in Game.Players() do
		p:Message(text)
	end
end

-- Tells everyone in chat who bought something for the train.
local function tellBought(character, what: string)
	local name = character.player and character.player.displayName
	if name then
		chat(`{Text.bold(hi(Text.name(name)))} bought {what}`)
	end
end

-- The game's kill feed would list every enemy, so it is off during a run. By team: the rule that hides
-- it.
local NO_FEED = Content.GameRule.Get("BRGameModeTeamRule_RestrictedDeathNotifications")
local quiet = {}

local function hideFeed()
	for _, team in GameMode.Teams() do
		local k = tostring(team)
		if NO_FEED and not quiet[k] then
			quiet[k] = { team = team, rule = team:AddRule(NO_FEED) }
		end
	end
end

local function showFeed()
	for _, q in quiet do
		if q.rule and q.rule.alive and q.team.alive then
			q.team:RemoveRule(q.rule)
		end
	end
	quiet = {}
end

function Run.useWagon(w, part: string, character)
	if run.state == "over" or w.coming then
		return
	end
	local pack, at = Carry.of(character), character.position
	if pack.mounted then
		return tell(character, "Get up from the minigun first")
	elseif pack.crate then
		return addWagon(w, character)
	elseif os.clock() - (pack.placedAt or 0) < 0.5 then
		return
	elseif State.UPGRADES[part] then
		local who = State.who(character)
		local ok, why = State.buy(part, who)
		if not ok then
			Assets.soundFor(character, "refuse", 0.7)
			-- one at its highest level has no price
			if State.price(part, who) then
				Tips.gold(who)
			end
			return tell(character, why)
		end
		local u, level = State.UPGRADES[part], State.has(part, who)
		if u.own then
			Assets.soundFor(character, "bell")
			Carry.equip(character)
			if part == "Gun" then
				return tell(character, `You have a {State.gunName(State.gunOf(who))} now`)
			end
			return tell(character, `{u.label} {hi(level)}: {State.detail(part, level)}`)
		end
		Assets.sound("bell", at)
		local news = `{Text.bold(u.label)} {hi(level)}: {State.detail(part, level)}`
		say(news)
		tellBought(character, news)
		for _, c in characters() do
			Carry.equip(c)
		end
		Train.showTools()
		return
	elseif part == "Upgrade" or part == "Damage" then
		local ok, why = Train.upgrade(w, part)
		if not ok then
			Assets.soundFor(character, "refuse", 0.7)
			if Train.price(w, part) then
				Tips.gold(State.who(character))
			end
			return tell(character, why)
		end
		Assets.sound("bell", at)
		local u, level = Train.hatch(w, part)
		tellBought(
			character,
			`{Text.bold(u.label)}, level {hi(level + 1)}, for the {Train.NAMES[w.kind]}`
		)
		return say(`{u.label}: level {hi(level + 1)}`)
	elseif part == "Guns" then
		local who = State.who(character)
		if State.nextGun(who) == State.gunOf(who) then
			Assets.soundFor(character, "refuse", 0.7)
			return tell(character, "Chests and bosses have blueprints for more guns")
		end
		Carry.nextGun(character)
		return Assets.soundFor(character, "pickup")
	elseif part == "Ammo" then
		local ok, why = fillAmmo(character)
		if ok then
			return Assets.sound("place", at)
		end
		Assets.soundFor(character, "refuse", 0.7)
		return tell(character, why)
	elseif Assets.tools[string.lower(part)] then
		Carry.setTool(character, string.lower(part))
		return Assets.soundFor(character, "pickup")
	elseif part == "Track" then
		return takeTrack(character)
	elseif (part == "ToWood" or part == "ToOre") and Stops.on() then
		Assets.soundFor(character, "refuse", 0.7)
		return tell(character, "The wagons rest until the train goes on")
	elseif part == "ToWood" or part == "ToOre" then
		local ok, why = Works.convert(w, if part == "ToOre" then "ore" else "wood")
		if ok then
			return Assets.takeSound(if part == "ToOre" then "ore" else "wood", at)
		end
		Assets.soundFor(character, "refuse", 0.7)
		return tell(character, why)
	elseif part == "Power" or part == "Song" or part == "BuySong" then
		local ok, why = Jukebox.press(w, part)
		Assets.soundFor(character, if ok then "pickup" else "refuse", 0.7)
		if not ok then
			if part == "BuySong" and Jukebox.about(w).price then
				Tips.gold(State.who(character))
			end
			return tell(character, why)
		elseif part == "BuySong" then
			return say(`New song on the jukebox: {Text.bold(hi(why))}`)
		end
		return tell(character, why)
	elseif part == "BlockWood" or part == "BlockOre" then
		local kind = if part == "BlockOre" then "ore" else "wood"
		local n = Compactor.take(w, kind, character)
		if n > 0 then
			return Assets.takeSoundFor(character, kind)
		end
		Assets.soundFor(character, "refuse", 0.7)
		return tell(
			character,
			if w.load.blocks[kind].n > 0 then FULL else `No compacted {kind} is ready yet`
		)
	elseif character.crouched then
		return takeWagon(w, character)
	elseif w.kind == "brake" then
		local seconds, why = Works.brake(w)
		if not seconds then
			Assets.soundFor(character, "refuse", 0.7)
			return tell(character, why)
		end
		Assets.sound("brake", at, 2)
		local name = character.player and character.player.displayName
		return say(
			`{Text.bold(hi(Text.name(name or "Someone")))} pulled the brake. The train is slow for {hi(
				seconds
			)} seconds`
		)
	end
	if w.kind == "bomb" and Bombs.take(w, character) > 0 then
		return Assets.takeSoundFor(character, "bomb")
	end
	if w.kind == "medic" and Medic.take(w, character) then
		return
	end
	local needs = Train.SUPPLY[w.kind]
	local loaded, full = load(w, character, if needs then { needs } else { "wood", "ore" })
	if loaded > 0 then
		return Assets.sound("place", at)
	elseif full then
		return tell(character, Train.refusal(w, full))
	elseif w.kind == "bomb" then
		return tell(
			character,
			if w.load.bombs > 0
				then FULL
				elseif w.load.supply < 1 then "Pipe bombs need ore"
				else "The next pipe bomb isn't ready yet"
		)
	elseif w.kind == "medic" then
		return tell(
			character,
			if w.load.kits > 0
				then "You aren't hurt"
				elseif w.load.supply < Tuning.kitWood then "First aid needs wood"
				else "The next first aid isn't ready yet"
		)
	elseif w.kind ~= "crafter" then
		return
	end
	if Train.store().track == 0 and load(w, character, { "track" }) > 0 then
		return Assets.sound("place", at)
	end
	takeTrack(character)
end

-- What using a part of a wagon does: a line of text, or a card for an upgrade.
local function wagonHint(w, part: string, character): any
	local pack = Carry.of(character)
	if pack.crate then
		return `Click to add your wagon behind the {Train.NAMES[w.kind]}`
	end
	local u = State.UPGRADES[part]
	if u then
		return Hud.card(part, State.who(character))
	elseif part == "Upgrade" or part == "Damage" then
		return Hud.wagonCard(w, part)
	elseif part == "Seat" and w.kind == "passenger" then
		return "Sit down and enjoy the ride"
	elseif part == "Seat" then
		return Hud.seatCard(w, Gunner.shots(w, Train.store().ammo), Gunner.busy(w))
	elseif part == "Guns" then
		return Hud.gunCard(State.who(character))
	elseif part == "Ammo" then
		return Hud.ammoCard(pack.ore + Train.store().ore)
	elseif Assets.tools[string.lower(part)] then
		return if pack.tool == string.lower(part) or pack.both
			then `You have the {string.lower(part)}`
			else `Take the {string.lower(part)}`
	elseif part == "Track" then
		return Hud.trackCard(pack, Carry.room(character, "track"))
	elseif part == "ToWood" or part == "ToOre" then
		return Hud.tradeCard(w, if part == "ToOre" then "ore" else "wood", Works.trade(w))
	elseif w.kind == "dj" and not character.crouched then
		return Hud.songCard(part, Jukebox.about(w))
	elseif part == "BlockWood" or part == "BlockOre" then
		local kind = if part == "BlockOre" then "ore" else "wood"
		return Hud.blockCard(w, kind, Carry.room(character, kind))
	elseif character.crouched and w.kind ~= "engine" then
		return `Take the {Train.NAMES[w.kind]} off the train`
	elseif w.kind == "crafter" then
		return Hud.trackCard(pack)
	elseif w.kind == "bomb" then
		return Hud.bombCard(w, pack, Carry.room(character, "bomb"))
	elseif w.kind == "mint" then
		return Hud.mintCard(w, pack)
	elseif w.kind == "tesla" then
		return Hud.teslaCard(w, pack)
	elseif w.kind == "brake" then
		return Hud.brakeCard(w, Works.brakeWait(w))
	elseif w.kind == "compactor" then
		return Hud.compactCard(w, pack)
	elseif w.kind == "medic" then
		return Hud.medicCard(w, pack, Medic.hurt(character))
	end
	return Hud.loadCard(w, pack)
end

-- Laying track ------------------------------------------------------------------------------

-- The turn that leads the track toward a character, or nil when it stands at the end of the track
-- or behind it.
function Run.turnOf(character): number?
	local p, tip = character.position, Track.last()
	if (p.x - tip.x) ^ 2 + (p.y - tip.y) ^ 2 < 70 ^ 2 then
		return nil
	end
	return Track.toward(p.x, p.y, run.turn)
end

-- how long after laying track the flag does nothing, so that using both in a row by mistake doesn't
-- take the new piece back
local FLAG_REST = 0.6
local laidAt = 0

local function underway(): boolean
	return run.state == "going" or run.state == "ready"
end

local function answer(character, ok: boolean, why: string?, laid: boolean?): boolean
	if ok and laid then
		Assets.hammer(character.position)
	elseif ok then
		Assets.sound("place", character.position)
	else
		Assets.soundFor(character, "refuse", 0.7)
		tell(character, why)
	end
	return ok
end

-- What using the preview does: lays the piece it shows.
function Run.layNext(character, turn: number?): boolean
	if not underway() then
		return false
	elseif Carry.of(character).track == 0 then
		return answer(character, false, "Bring track from the crafter")
	end
	local ok, why = Track.lay(turn or Track.shown() or 0)
	if ok then
		laidAt = os.clock()
		Tips.laid(State.who(character))
		-- a moment later, so the click that lays the last one doesn't fire the gun
		Carry.take(character, "track", 1, 0.35)
	end
	return answer(character, ok, why, true)
end

-- Why a character can't take the last piece of track back, or nil if it can.
local function keepsLast(character): string?
	return if Carry.room(character, "track") == 0
		then "You can't carry more track"
		else Track.held(Train.at())
end

-- What using the flag does: takes the last piece of track back.
function Run.takeLast(character): boolean
	if not underway() or os.clock() - laidAt < FLAG_REST then
		return false
	end
	local why = keepsLast(character)
	if why then
		return answer(character, false, why)
	end
	local ok, reason = Track.takeBack(Train.at())
	if ok then
		Carry.give(character, "track", 1)
	end
	return answer(character, ok, reason)
end

local function flagHint(character): string?
	return if underway() then keepsLast(character) or "Take the last piece of track back" else nil
end

-- Whether a click with track in hand lays it: when the player looks at the place for it.
local function lays(character): boolean
	return underway()
		and Carry.of(character).track > 0
		and Track.aimed(character.eyePosition, character.aimDirection, Tuning.layUnits)
end

-- How much a character is at work on the next piece: 3 when it has track in hand and looks at the place
-- for it, 2 with track in hand, 1 with some in its pack, and 0 without or too far away.
local function atWork(character, tip): number
	local p, held = character.position, character.heldItem and character.heldItem.type
	if
		Carry.of(character).track == 0
		-- it would be in the way of where the bridge goes
		or held == Assets.claws
		or (p.x - tip.x) ^ 2 + (p.y - tip.y) ^ 2 > Tuning.layUnits ^ 2
	then
		return 0
	end
	if not held or Assets.spearKind(held) ~= "track" then
		return 1
	end
	return if lays(character) then 3 else 2
end

-- Which step of laying track a character is at, for the guide: 1 to take it to the end of the track, 2 to
-- stand where it should go, and 3 to click. nil when it needs no guide now.
local function layStep(character): number?
	if
		not underway()
		or Tips.knowsLaying(State.who(character))
		or Carry.of(character).track == 0
		or (character.heldItem and character.heldItem.type == Assets.claws)
	then
		return nil
	end
	local tip = Track.last()
	local work = if tip then atWork(character, tip) else 0
	local _, why = Track.shown()
	return if work < 2 then 1 elseif work == 2 or why then 2 else 3
end

-- Shows the next piece, which bends toward one of the players: the one most at work on it. That one
-- keeps it until another is more so, and the closest gets it when nobody had it.
local function showNext(list)
	local tip = Track.last()
	if run.tip ~= tip then
		run.tip, run.turn = tip, 0
	end
	local layer, most, near = nil, 0, math.huge
	for _, c in tip and list or {} do
		local n = atWork(c, tip)
		local d = if c == run.layer
			then -1
			else math.sqrt((c.position.x - tip.x) ^ 2 + (c.position.y - tip.y) ^ 2)
		if n > most or (n > 0 and n == most and d < near) then
			layer, most, near = c, n, d
		end
	end
	run.layer = layer
	if layer then
		run.turn = Run.turnOf(layer) or run.turn
		Track.preview(run.turn)
		local name = layer.player and layer.player.displayName
		Track.sign(`<icon>road</> {if name then Text.name(name) else "Track"}`)
	else
		Track.hidePreview()
	end
end

-- Tells the game of each player with track in hand what a click does.
local function markLaying()
	for _, c in characters() do
		local held = c.heldItem and c.heldItem.type
		if held and Assets.spearKind(held) == "track" then
			local now = if lays(c) then 1 else 0
			if c:GetResource(Assets.atTrack) ~= now then
				c:SetResource(Assets.atTrack, now)
			end
		end
	end
end

-- by tostring(character): when it last fired, and when it last used a hatch with a gun
local firedAt, pickedAt = {}, {}

-- The gun rack or the hatch for better guns that a character looks at from close by, or nil.
local function gunHatch(origin: Vector3, direction: Vector3)
	local hit = Game.Raycast(origin, direction, Tuning.pickUnits, nil, Enum.TraceTarget.Brick)
	local entry = hit and Use.of(hit.brick)
	return if entry and (entry.part == "Guns" or entry.part == "Gun") then entry else nil
end

-- Keeps up to date which players look at one with a gun in hand, whose next click then uses it. In a fight,
-- when they just fired or an enemy is close, it always fires.
local function markGuns()
	local now = os.clock()
	for _, c in characters() do
		local held = c.heldItem and c.heldItem.type
		if held and Assets.gunOf(held) then
			local at = if now - (firedAt[tostring(c)] or 0) > Tuning.pickCalmSeconds
					and gunHatch(c.eyePosition, c.aimDirection)
					and not Mobs.near(c.position, Tuning.pickFightUnits)
				then 1
				else 0
			if c:GetResource(Assets.atGuns) ~= at then
				c:SetResource(Assets.atGuns, at)
			end
		end
	end
end

local function pickWithGun(character)
	local k, now = tostring(character), os.clock()
	-- the new gun is in hand before the click is over
	local again = now - (pickedAt[k] or 0) < 0.8
	local entry = not again and gunHatch(character.eyePosition, character.aimDirection)
	if entry then
		pickedAt[k] = now
		-- after the click, since the gun in hand can go away
		task.defer(function()
			if character.alive and not character.dead then
				entry.use(character)
			end
		end)
	end
end

local function layHint(character): string?
	local turn, why, gap = Track.shown()
	if gap then
		return `{why}. Bring wood or ore, and hold {hi("Place Bridge")}`
	elseif Carry.of(character).track == 0 then
		return "Bring track here to lay it"
	end
	turn = turn or 0
	local held = character.heldItem and character.heldItem.type
	local how = if held and Assets.spearKind(held) == "track" then "Click to lay" else "Lay"
	return why
		or `{how} track {if turn == 0
			then "straight ahead"
			elseif turn > 0 then "to the right"
			else "to the left"}`
end

-- Loot --------------------------------------------------------------------------------------

local function takeLoot(kind: string, n: number, character, load: any?): number
	if kind == "gold" then
		State.earn(n)
		Assets.soundFor(character, "bell", 0.8, 1.3)
		return n
	elseif kind == "health" then
		return if Medic.heal(character) then n else 0
	elseif string.sub(kind, 1, 6) == "crate_" then
		putDownAll(character)
		Carry.giveCrate(character, string.sub(kind, 7), load)
		Assets.takeSoundFor(character, kind)
		return 1
	end
	local got = if kind == "bomb"
		then Carry.giveBombs(character, n, (if load then load.level else 0) + 1)
		else Carry.give(character, kind, n)
	if got > 0 then
		Assets.takeSoundFor(character, kind)
	end
	return got
end

-- Unlocks a gun for everyone. Returns false when they have them all.
local function findBlueprint(): boolean
	local kind = State.unlockGun(run.rng:next())
	if not kind then
		return false
	end
	local name = Text.bold(hi(Guns.GUNS[kind].name))
	Assets.sound("bell")
	say(`You found a blueprint: {name}! Pick it at the gun rack of the Storage wagon`)
	chat(`The {name} is unlocked for everyone. Pick it at the gun rack of the Storage wagon`)
	return true
end

local function openChest(tile, character)
	if tile.kind ~= "chest" then
		return
	end
	local x, y = Map.center(tile.ix, tile.iy)
	Map.clearTile(tile)
	Assets.sound("arrive", Vector3(x, y, Map.top(tile)), 0.7)
	local rng = run.rng
	Loot.drop("gold", rng:int(2, 3), x, y, nil, "hop")
	if State.now().tiles >= run.blueprintAt and findBlueprint() then
		run.blueprintAt = State.now().tiles + Tuning.blueprintEvery
		return
	end
	local roll = rng:next()
	if roll < Tuning.chestWagons then
		Loot.drop(rng:pick(Assets.CRATES), 1, x + 60, y)
		tell(character, "A wagon! Carry it to the train")
	elseif roll < 0.5 then
		Loot.drop("health", 1, x + 60, y, nil, "hop")
	else
		Loot.drop(rng:pick({ "wood", "ore" }), 3, x + 60, y, nil, "hop")
	end
end
Run.openChest = openChest

-- Stages ------------------------------------------------------------------------------------

-- Deletes the pieces of an earlier run that the world was saved with. They belong to nobody and can't
-- be destroyed, unlike what players build.
local function clearSaved()
	local n = 0
	for _, b in Game.globalGrid:Bricks() do
		if b.ownerId == 0 and b.indestructible then
			b:Delete()
			n += 1
		end
	end
	for _, grid in Game.Grids() do
		local first = grid ~= Game.globalGrid and grid.ownerId == 0 and grid:Bricks()[1]
		if first and first.indestructible then
			grid:Delete()
			n += 1
		end
	end
	for _, e in Game.Entities() do
		if string.find(tostring(e), "Wheel_Railroad", 1, true) and e.ownerId == 0 then
			e:Delete()
			n += 1
		end
	end
	if n > 0 then
		log(`cleared {n} pieces of an earlier run`)
	end
end
local cleared = false

function Run.stop()
	run = { state = "idle" }
	showFeed()
	Mobs.clear()
	Drones.clear()
	Loot.sweep(true)
	Gunner.clear()
	Stuck.clear()
	Pocket.clear()
	Train.reset()
	Track.clear()
	Map.clear()
	Use.clear()
	Harvest.clear()
	Spear.clear()
	Bridge.clear()
	Pace.clear(characters())
	Health.clear(characters())
	for _, p in Game.Players() do
		Hud.wipe(p)
	end
end

-- whether players were told that this world can't have a run
local warned = false

function Run.start(seed: number?)
	Run.stop()
	if not Terrain.world then
		log("can't start: this world has no voxel terrain")
		if not warned then
			warned = true
			chat(
				"Railroad Rampage needs a world with voxel terrain. Add some in Terrain Settings, and pick Railroad Canyons under Set From Mod"
			)
		end
		return
	end
	warned = false
	if not cleared then
		cleared = true
		clearSaved()
	end
	State.reset()
	State.setCrew(crewSize())
	Shop.reset()
	Hunt.clear()
	Stops.reset()
	Carry.clear()
	seed = seed or os.time() % 1000000
	run = {
		state = "travel",
		seed = seed,
		rng = Rng.new(seed + 7),
		site = Map.pick(seed),
		tryUntil = os.clock() + Tuning.travelSeconds,
	}
	fallen, firedAt, pickedAt = {}, {}, {}
	Ailments.clear()
	hideFeed()
	for _, c in characters() do
		setUp(c)
	end
end

-- Lays the first track and makes the train, once the ground is solid. Returns false when
-- this isn't a place to start.
local function depart(): boolean
	local node = Map.node(1)
	Track.start(Map.tile(node.ix, node.iy))
	for n = 1, Tuning.startPieces do
		local ok, why = Track.lay(0)
		if not ok then
			log(`can't start here, after {n - 1} pieces: {why}`)
			return false
		end
	end
	run.state = "ready"
	run.departAt = os.clock() + Tuning.startSeconds
	Train.reset(
		{ "engine", "crafter", "storage" },
		(Tuning.startPieces * Tuning.pieceUnits - 3 * T) / 10
	)
	local store, missing = Train.store(), Map.missing()
	store.track = math.min(Tuning.startTrack + State.crew() - 1, Train.capacity("track"))
	-- what there was no room for on the ground
	store.ore = math.min(missing.ore, Train.capacity("ore"))
	store.wood = math.min(missing.wood, Train.capacity("wood"))
	run.startAt = Train.at()
	run.mobAt = os.clock() + Tuning.startSeconds
	run.openMobsAt = os.clock() + Tuning.openSeconds
	run.packAt, run.nestAt = run.mobAt, run.mobAt
	run.bossAt = Tuning.bossTiles
	run.payAt = Tuning.payTiles
	run.blueprintAt = Tuning.blueprintFirst
	-- they are beside it already, but for who walked or fell away
	local p = Train.position()
	for _, c in characters() do
		Carry.refill(c)
		if p and c.position:Dist(p) > Tuning.startUnits then
			sendToTrain(c)
		end
	end
	log(`run started, seed {run.seed}`)
	return true
end

local function travel(now: number)
	if Map.start() then
		run.clearFrom = run.clearFrom or now
		if now < (run.openAt or 0) then
			return
		end
		run.openAt = now + 0.5
		local dig = nil
		if now >= (run.digAt or 0) then
			run.digAt = now + Tuning.digSeconds
			dig = run.digs or 0
			run.digs = dig + 1
		end
		local left, took = Map.clearStart(dig), math.round((now - run.clearFrom) * 10) / 10
		if left == 0 and depart() then
			log(`the start was clear after {took} seconds`)
			return
		elseif took < Tuning.clearSeconds then
			-- better than bringing everyone to another place
			return
		end
		log(`gave up on a start after {took} seconds, with {left} places not clear`)
	elseif now < run.tryUntil then
		return
	end
	Run.start(run.seed + 1)
end

-- Leaves at once instead of waiting for the clock.
function Run.go()
	if run.state == "ready" then
		run.departAt = os.clock()
	end
end

-- The engine blows up at the end of the track, and the wagons behind it roll in after it.
local function finish()
	run.state = "over"
	run.restartAt = os.clock() + Tuning.restartSeconds
	best = math.max(best, State.now().tiles)
	run.summary =
		`The train ran out of track\n<size="24">Distance {good(State.now().tiles)}   Best {good(
			best
		)}</>`
	Train.setSpeed(
		math.max(State.trainSpeed(), #Train.wagons() * Tuning.wagonSpacing / Tuning.wreckSeconds)
	)
	Train.blowUp()
	Mobs.clear()
	Drones.clear()
	Assets.sound("over")
	log(`run over: distance {State.now().tiles}`)
end

-- Makes the world ahead and takes it away behind.
local function moveWorld()
	local node = Track.node(Train.at())
	State.now().tiles =
		math.max(State.now().tiles, math.floor((Train.at() - run.startAt) / (T / 10)))
	local cost = State.trackCost()
	if State.now().tiles >= Tuning.trackCostTiles and cost > (run.trackCost or 0) then
		run.trackCost = cost
		say(`Track takes {hi(cost)} wood and {hi(cost)} ore now`)
	end
	if State.now().tiles >= run.payAt then
		run.payAt += Tuning.payTiles
		local n = State.dearest()
		State.earn(n)
		say(`{hi(State.now().tiles)} tracks! The train earned {hi(n)} gold`)
	end
	local tip = Track.nextTile() or Track.beyond()
	if tip then
		Map.follow(tip, math.round(Track.last().yaw / 90) % 4 + 1)
	end
	local front = math.max(node, Track.node(Track.length()), if tip then tip.node or 1 else 1)
	-- there is something to find for those who scout ahead of the track, too
	local scout = front
	for _, c in characters() do
		local p = c.position
		scout = math.max(scout, Map.nodeAt(p.x, p.y, front))
	end
	Map.extend(math.min(scout, front + Tuning.scoutTiles) + Tuning.tilesAhead, Tuning.tilesAtOnce)
	-- behind the train stays enough for all the wagons that can still be added
	local more = (Tuning.maxWagons - #Train.wagons()) * Tuning.wagonSpacing
	Track.trim(Train.tail() - math.max(more, T / 10) - 2 * T / 10)
	Map.dropBefore(math.min(node - Tuning.tilesBehind, Track.firstNode()))
	Loot.sweep()
end

-- Ticks -------------------------------------------------------------------------------------

-- seconds between the slower work
local SLOW = 0.2
local lastTick = os.clock()

-- How many studs the train has to go to its next stop, or nil when there is none.
local function toStop(): number?
	local at = Stops.next()
	return if at then run.startAt + at * T / 10 - Train.at() else nil
end

-- Who can vote: everyone alive who plays, and not those in builder mode.
local function voters(): { string }
	local list = {}
	for _, c in characters() do
		if not builds(c) then
			table.insert(list, State.who(c))
		end
	end
	return list
end

-- Stops the train for a while.
local function stop(now: number)
	local seconds = Stops.begin(now, State.now().tiles)
	Train.setSpeed(0)
	Assets.sound("brake", Train.position(), 2)
	say(`Train stop for {hi(seconds)} seconds. Get your upgrades!`)
end

-- Blows the horn now and then as the train goes along.
local HORNS = { { 0.35, 1.1 }, { 1.4 }, { 0.8, 0.8, 0.3, 1.3 }, { 0.4, 0.4 } }
local function toot(now: number)
	if run.state == "going" and not Stops.on() and now > (run.hornAt or 0) then
		run.hornAt = now + Tuning.hornSeconds * (0.6 + run.rng:next() * 0.8)
		Train.horn(run.rng:pick(HORNS))
	end
end

-- Goes on when the time is up or enough players want to.
local function waitAtStop(now: number)
	Train.setSpeed(0)
	local votes, needed = Stops.count(voters())
	if Stops.left(now) > 0 and votes < needed then
		return
	end
	Stops.finish()
	run.noticed = nil
	Assets.sound("depart")
	Train.horn({ 0.35, 1.1 })
	say("The train is moving again! Keep the track ahead of it")
end

-- Tells players a while before a stop. Returns how long it is until then, or nil while it is far away.
local function noticeStop(): number?
	local gap = toStop()
	if not gap then
		return nil
	end
	local left = math.max(gap, 0) / math.max(State.trainSpeed() * Works.pace(), 0.01)
	if left > Tuning.stopNoticeSeconds and not run.noticed then
		return nil
	end
	if not run.noticed then
		run.noticed = true
		Assets.sound("bell", nil, 0.8, 1.2)
		local seconds = hi(State.rule().stopSeconds)
		say(`The train stops soon for {seconds} seconds. Get ready to upgrade!`)
	end
	return left
end

-- Tells players about a fork of the canyon a while before the track gets there.
local function noticeFork()
	local fork = Map.fork(Track.node(Track.length()))
	if fork and fork.tiles <= Tuning.forkTiles and run.forkAt ~= fork.at then
		run.forkAt = fork.at
		say(`The canyon forks ahead!\nLeft: {hi(fork.left)}   Right: {hi(fork.right)}`)
	end
end

function Run.skipStop(character)
	if run.state ~= "going" or not Stops.vote(State.who(character)) then
		return
	end
	Assets.soundFor(character, "pickup")
	local votes, needed = Stops.count(voters())
	if votes == 1 and needed > 1 then
		local name = character.player and character.player.displayName
		chat(
			`{Text.bold(hi(Text.name(name or "Someone")))} wants to skip the train stop. `
				.. "Vote with the green potion in your hotbar"
		)
	end
end

function Run.tick()
	local now = os.clock()
	local dt = math.min(now - lastTick, 0.25)
	lastTick = now
	if run.state == "idle" then
		return
	end
	if run.state == "travel" then
		return travel(now)
	end
	Map.step(0.003)
	if run.state == "over" then
		if now >= run.restartAt then
			if #characters() > 0 then
				Run.start()
			elseif crewSize() == 0 then
				Run.stop()
			end
			-- or else it waits for those who come back to life
			return
		elseif #Train.wagons() > 0 and Train.left() <= 0 then
			Train.blowUp()
		end
	elseif run.state == "ready" then
		if now >= run.departAt then
			run.state = "going"
			Assets.sound("depart")
			Assets.sound("brake", Train.position(), 2)
			Train.horn({ 0.35, 1.1 })
			run.hornAt = now + Tuning.hornSeconds
			say("The train is moving! Keep the track ahead of it")
		end
	elseif Stops.on() then
		waitAtStop(now)
	elseif (toStop() or 1) <= 0 then
		stop(now)
	elseif Train.left() <= 0 then
		finish()
	else
		-- it brakes over the last bit of track or before a stop, but never so much that it doesn't get
		-- there
		local gap = math.min(Train.left(), toStop() or math.huge)
		local braking = gap * 4 < State.trainSpeed()
		if braking and not run.braking then
			Assets.sound("brake", Train.position(), 2)
		end
		run.braking = braking
		Train.setSpeed(math.min(State.trainSpeed() * Works.pace(), math.max(gap * 4, 0.5)))
	end
	Pace.step(characters())
	Train.step()
	Gunner.step()
	if run.state ~= "over" and not Stops.on() then
		Train.work(dt)
		Bombs.work(dt)
		Medic.work(dt)
		Works.mint(dt)
		Compactor.work(dt)
	end
end

local function spawnMobs(now: number)
	if not State.rule().mobs or #characters() == 0 then
		return
	end
	local node = Track.node(Train.at())
	if State.now().tiles >= run.bossAt and now > (run.bossTryAt or 0) then
		-- again soon when there is no room for it
		run.bossTryAt = now + 1
		if Mobs.spawnNear(node + 4, "boss") then
			run.bossAt += Tuning.bossTiles
			Assets.sound("over", nil, 1, 0.6)
			say("A Railbreaker is coming!")
		end
	end
	-- a run with many players starts with a wave
	if now < run.openMobsAt then
		return
	elseif not run.wave then
		local zombies, brutes = State.opening()
		run.wave = { zombie = zombies, brute = brutes }
		run.open = zombies > 0
		if run.open then
			Assets.sound("over", nil, 1, 0.8)
			say("They're already here! Defend the train")
		end
	end
	local wave = run.wave
	local kind = if wave.zombie > 0 and (wave.brute == 0 or run.rng:next() < 0.8)
		then "zombie"
		elseif wave.brute > 0 then "brute"
		else nil
	-- one at a time, so that they don't all have to be made at once
	if kind and Mobs.spawnNear(node, kind, run.rng:next() < Tuning.edgeChance) then
		wave[kind] -= 1
	end
	if not run.open and State.now().tiles < State.firstMobTile() then
		return
	end
	State.ease(now)
	Hunt.step(characters(), now)
	local more = State.spare(Train.left())
	local front = Track.node(Track.length())
	local share = Tuning.frontShare + (Tuning.frontMost - Tuning.frontShare) * more
	if now > run.packAt then
		run.packAt = now + State.packSeconds(run.rng:next()) / (1 + more)
		local ahead = run.rng:next() < share
		Mobs.pack(if ahead then front else node, ahead)
	end
	local squads = Mobs.share(node, "squad")
	if Squads.on() and squads > 0 and now > (run.squadAt or 0) then
		run.squadAt = now
			+ Tuning.squadSeconds
				* (0.7 + run.rng:next() * 0.6)
				/ (State.crowd() * (1 + more) * squads)
		if Squads.count() < Squads.most() then
			Mobs.squad(if run.rng:next() < share then front else node)
		end
	end
	local nests = Mobs.share(front, "gunner")
	if nests > 0 and now > run.nestAt then
		run.nestAt = now + Tuning.nestSeconds * (0.7 + run.rng:next() * 0.6) / ((1 + more) * nests)
		local most = math.min(State.level() // 2, math.ceil(Tuning.nestsMost * State.tough()))
		if Mobs.count("gunner") < most then
			Mobs.nest(front)
		end
	end
	local level = State.level()
	local snipers = if level >= Mobs.KINDS.sniper.level then Mobs.share(node, "sniper") else 0
	local rockets = if level >= Mobs.KINDS.rocketeer.level then Mobs.share(node, "rocketeer") else 0
	local perches = snipers + rockets
	if perches > 0 and now > (run.perchAt or 0) then
		run.perchAt = now
			+ Tuning.perchSeconds * (0.7 + run.rng:next() * 0.6) / (State.crowd() * perches)
		local most = math.min(level // 3, Tuning.perchesMost) * State.crowd()
		if Mobs.perched() < most then
			Mobs.perch(node, if run.rng:next() * perches < rockets then "rocketeer" else "sniper")
		end
	end
	local drones = Mobs.share(node, "drone")
	if drones > 0 and now > (run.droneAt or 0) then
		run.droneAt = now
			+ Tuning.droneSeconds * (0.7 + run.rng:next() * 0.6) / (State.crowd() * drones)
		if Drones.count() < Drones.most(level) * State.crowd() * State.tough() then
			Drones.come()
		end
	end
	if now > (run.steadyAt or 0) and Mobs.load() < State.steadyMobs() then
		run.steadyAt = now + Tuning.steadySeconds / State.crowd()
		Mobs.trickle(if run.rng:next() < share then front else node)
	end
	if now > run.mobAt then
		run.mobAt = now
			+ Tuning.mobEverySeconds
				/ (1 + more)
				* 0.9 ^ State.level()
				* (0.7 + run.rng:next() * 0.6)
				/ State.forCrew(Tuning.crewMobs)
				/ State.tough()
		local limit = math.min(Tuning.mobLimit, 3 + State.level())
			* State.forCrew(Tuning.crewMobs)
			* State.tough()
			* (1 + more)
		-- the horde doesn't keep the others away
		if Mobs.count() - Mobs.horde() < limit and Mobs.load() < State.mostMobs() then
			local at = if run.rng:next() < share then front else node
			Mobs.spawnNear(at, nil, run.rng:next() < Tuning.edgeChance)
		end
	end
end

function Run.view()
	local v = {
		state = run.state,
		distance = State.now().tiles,
		runsOutIn = 0,
		threat = Mobs.threat(),
		bosses = Mobs.bosses(),
		target = Mobs.target,
	}
	if run.state == "idle" or run.state == "travel" then
		return v
	end
	v.summary = run.summary
	v.restartIn = (run.restartAt or 0) - os.clock()
	v.departIn = (run.departAt or 0) - os.clock()
	v.biome = Map.biome(Track.node(Train.at())).label
	v.vote = if run.state ~= "over" then Shop.view() else nil
	v.runsOutIn = Train.left() / math.max(State.trainSpeed(), 0.01) + Stops.left(os.clock())
	if run.state == "going" and Stops.on() then
		local votes, needed = Stops.count(voters())
		v.stop = { on = true, left = Stops.left(os.clock()), votes = votes, needed = needed }
	elseif run.state == "going" then
		local left = noticeStop()
		v.stop = if left then { on = false, left = left } else nil
	end
	return v
end

local function warn(v)
	local stage = if v.runsOutIn < Tuning.alarmSeconds
		then 2
		elseif v.runsOutIn < Tuning.warnSeconds then 1
		else 0
	-- there may be enough track, and nobody who lays it
	local ready = Train.store().track
	Train.point(stage > 0 and ready > 0)
	if stage > (run.warned or 0) then
		Assets.sound("bell", nil, 1, if stage == 2 then 0.7 else 0.9)
		if ready > 0 then
			local are = if ready == 1 then "track is" else "tracks are"
			say(
				`{hi(ready)} {are} ready at the Crafter! Take some, and lay it at the end of the line`
			)
		end
		if stage == 2 then
			Train.horn({ 0.25, 0.25, 0.25 })
		end
	end
	run.warned = stage
end

-- Refills the guns of the players close to the train from its stockpile.
local function refill(list, now: number)
	local store = Train.store()
	for _, c in list do
		local _, d = Train.nearest(c.position)
		if d < Tuning.ammoUnits then
			if store.ammo > 0 then
				local took, wasOut = Carry.addAmmo(c, SLOW / Tuning.ammoSeconds)
				store.ammo = math.max(store.ammo - took * Tuning.ammoPerFill, 0)
				if wasOut then
					Assets.soundFor(c, "pickup")
				end
			elseif now > (run.noAmmoAt or 0) then
				run.noAmmoAt = now + 60
				say("The train is out of ammo. Buy more with ore at the Storage wagon")
			end
		end
	end
end

-- Gives everyone the potions for votes while there is something to vote on.
local function offerWagons(now: number)
	local open = Shop.open()
	for _, c in characters() do
		Carry.setVoting(c, open)
		Carry.setSkipping(c, Stops.on())
	end
	if open and not run.offered and not Shop.view() and now > (run.offerAt or 0) then
		run.offerAt = now + 60
		say(
			"It's time to vote on the next wagon. Hold the purple potion in your hotbar to pick one"
		)
	end
	run.offered = open
end

-- Slower work, a few times a second: the world, rescues, pickups, enemies, and the HUD.
local function showBridges()
	if run.state == "going" or run.state == "ready" then
		Bridge.show(characters())
	end
end

function Run.slow()
	Night.step(os.clock())
	if run.state == "idle" then
		return
	end
	local now = os.clock()
	local list = characters()
	for _, c in list do
		if c.player and not Carry.of(c).ready then
			setUp(c)
		elseif run.state ~= "travel" and c.position.z < trainHeight() - Tuning.fallUnits then
			sendToTrain(c)
		end
	end
	State.setCrew(crewSize())
	for _, c in list do
		-- someone alone gets both tools
		if c.player and Carry.of(c).ready and Carry.setBoth(c, State.crew() == 1) then
			tell(
				c,
				`You aren't alone any more, so you keep the {hi(Carry.of(c).tool)}. Swap it at the crafter`
			)
		end
	end
	toot(now)
	Health.step(list)
	for _, c in list do
		local k = tostring(c)
		if c.player and Carry.of(c).ready then
			Carry.noteAmmo(c)
		end
		if Ailments.burns(k, now) then
			Mobs.harm({}, c, Tuning.fireDamage * State.tough())
		end
	end
	local v = Run.view()
	if run.state == "going" or run.state == "ready" then
		spawnMobs(now)
	end
	if run.state == "going" then
		warn(v)
		noticeFork()
	end
	if run.state == "going" or run.state == "ready" then
		moveWorld()
		Train.showTrack()
		showNext(list)
		local walking = {}
		for _, c in list do
			if roams(c) then
				Pocket.forget(c)
			else
				table.insert(walking, c)
			end
		end
		Bridge.hold(walking)
		Stuck.step(walking)
		Pocket.step(walking, sendToTrain)
		refill(list, now)
		Loot.touch(list)
		Magnet.pull()
		Shop.step(now)
		offerWagons(now)
		Mobs.think()
		Works.turrets(now)
		Works.tesla(now)
	end
	for _, player in Game.Players() do
		local c = player.character
		local hint, tip = nil, ""
		if c and c.alive and not c.dead then
			if run.state ~= "over" then
				tip = Tips.text(State.who(c), c.health, c.maxHealth, layStep(c))
			end
			local hit = Game.Raycast(
				c.eyePosition,
				c.aimDirection,
				Tuning.useUnits,
				nil,
				Enum.TraceTarget.Brick
			)
			local entry = hit and Use.of(hit.brick)
			hint = entry and entry.hint and entry.hint(c)
			if not hint and c:GetResource(Assets.atTrack) > 0 then
				local held = c.heldItem and c.heldItem.type
				hint = if held and Assets.spearKind(held) == "track" then layHint(c) else nil
			end
			if not hint and c.heldItem and c.heldItem.type == Assets.vote then
				hint = Hud.shopCard(Shop.about(c))
			elseif not hint and c.heldItem and c.heldItem.type == Assets.skip then
				hint = if Stops.voted(State.who(c))
					then "You voted to skip this stop"
					else `{Text.CLICK} Vote to skip this stop`
			end
		end
		Hud.draw(player, c, v, hint, tip)
	end
end

function Run.hook()
	Harvest.start(tell)
	Spear.start({
		players = characters,
		tell = tell,
		lays = lays,
		lay = function(character)
			Run.layNext(character)
		end,
	})
	Bombs.start(function()
		return run.state == "going" or run.state == "ready"
	end)
	Ground.onMark(Track.stain)
	Weapon.Triggered:Where({ event = "Build" }):Observe(function(e)
		local c = e.character
		if not c or not c.alive then
			return
		elseif e.weaponType ~= Assets.claws then
			return
		elseif run.state ~= "going" and run.state ~= "ready" then
			return
		end
		local ok, why = Bridge.build(c, characters())
		if ok then
			Assets.sound("place", c.position)
		else
			Assets.soundFor(c, "refuse", 0.7)
			tell(c, why)
		end
	end)
	Weapon.Triggered:Where({ event = "Pick" }):Observe(function(e)
		if e.character and e.character.alive and run.state ~= "idle" then
			pickWithGun(e.character)
		end
	end)
	Weapon.Fired:Observe(function(e)
		if e.character and e.character.player then
			firedAt[tostring(e.character)] = os.clock()
		end
	end)
	Weapon.Triggered:Where({ event = "PlaceWagon" }):Observe(function(e)
		if e.character and e.character.alive then
			Run.placeWagon(e.character)
		end
	end)
	Weapon.Triggered:Where({ event = "DropWagon" }):Observe(function(e)
		if e.character and e.character.alive then
			Run.setDown(e.character)
		end
	end)
	Weapon.Triggered:Where({ event = "SkipStop" }):Observe(function(e)
		if e.character and e.character.alive then
			Run.skipStop(e.character)
		end
	end)
	Weapon.Triggered:Where({ event = "NextWagon" }):Observe(function(e)
		if e.character and e.character.alive and Shop.open() then
			Shop.turn(e.character)
		end
	end)
	Weapon.Triggered:Where({ event = "PickWagon" }):Observe(function(e)
		if e.character and e.character.alive and run.state ~= "over" then
			Shop.pick(e.character)
		end
	end)
	Shop.handlers({
		voters = voters,
		rng = Rng.new(os.time() + 1),
		say = say,
		tell = tell,
		chat = chat,
		drop = function(kind)
			local wagons = Train.wagons()
			local w = wagons[#wagons]
			local at = if w
					and w.grid.alive
					and not w.coming
				then Loot.beside(w, wagons)
				else Train.position() + Vector3(0, 110, 40)
			Loot.drop("crate_" .. kind, 1, at.x, at.y, at.z)
		end,
	})
	Mobs.handlers({
		players = characters,
		rng = Rng.new(os.time()),
		say = say,
		blueprint = findBlueprint,
		-- what the guns of everyone who plays do in a second, with a guess for those who are down, and how
		-- many players that is
		firepower = function(): (number, number)
			local sum, n, away = 0, 0, 0
			for _, c in characters() do
				if Hunt.away(c) then
					away += 1
				else
					sum += State.firepower(State.who(c))
					n += 1
				end
			end
			if n == 0 then
				return Guns.RARITIES[1].perSecond, 1
			end
			local playing = math.max(crewSize() - away, n)
			return sum / n * playing, playing
		end,
		-- how much more a player's shot does than the game's own gun
		power = function(weaponType, character)
			local mounted = Gunner.power(weaponType, character)
			local kind, level = Assets.gunOf(weaponType)
			return mounted or (if kind then State.gunPower(kind, level) else State.damage())
		end,
		knock = function(character, velocity, damage, mob)
			Mobs.harm(mob, character, damage)
			if character.alive and not character.dead then
				character:Launch(velocity)
			end
		end,
		afflict = function(character, kind: string)
			if
				character.alive
				and not character.dead
				and Ailments.give(tostring(character), kind, os.clock())
			then
				tell(
					character,
					if kind == "frost"
						then "You're freezing! You're slow for a moment"
						else "You're on fire! First aid puts it out"
				)
			end
		end,
	})
	Mobs.start()
	Drones.handlers({
		players = characters,
		rng = Rng.new(os.time() + 2),
		power = function(weaponType, character): number
			local kind, level = Assets.gunOf(weaponType)
			return Gunner.power(weaponType, character)
				or (if kind then State.gunPower(kind, level) else State.damage())
		end,
	})
	Drones.start()
	local flown = os.clock()
	task.every(0.05, function()
		local now = os.clock()
		Drones.step(now, math.min(now - flown, 0.2))
		flown = now
	end)
	Loot.onTake(takeLoot)
	Loot.onRefuse(tellFull)
	Loot.onPlayers(characters)
	Train.handlers(Run.useWagon, wagonHint)
	Map.onChest(function(tile, placed)
		tile.entry = Use.register(placed.bricks, {
			use = function(character)
				openChest(tile, character)
			end,
			hint = function()
				return "Open the chest"
			end,
		})
	end)
	Track.onPost(function(post)
		Use.register(post.bricks, { use = Run.takeLast, hint = flagHint })
	end)
	local shown = nil
	Track.onGhost(function(bricks)
		Use.forget(shown)
		shown = Use.register(bricks, { use = Run.layNext, hint = layHint })
	end)

	Character.Interact:Observe(function(e)
		local entry = Use.of(e.brick)
		if entry and entry.use and run.state ~= "over" then
			entry.use(e.character)
		end
	end)
	-- the gun and the tool can't be dropped or lost
	Character.DropItem:Intercept(function(e)
		if run.state == "idle" then
			return
		end
		e:Cancel()
		local c = e.character
		if not e.fromDeath and c and Carry.of(c).crate then
			task.defer(Run.setDown, c)
		end
	end)
	-- a wagon that is put away is set down
	Item.Unwielded:Where({ itemType = Assets.hold }):Observe(function(e)
		local c = e.character
		if c and c.alive and not c.dead and Carry.of(c).crate then
			-- not when what was in hand before only just went away
			task.defer(if Carry.justHeld(c) then Carry.hold else Run.setDown, c)
		end
	end)
	-- what lies around is only to look at: tools on the train, and what enemies drop
	Pickup.Touch:Intercept(function(e)
		if run.state ~= "idle" then
			e:Cancel()
		end
	end)
	-- players don't hurt each other
	Character.Damage:Intercept(function(e)
		local by = e.attackerPlayer or (e.attacker and e.attacker.player)
		if run.state ~= "idle" and by and e.entity.player and e.entity ~= e.attacker then
			e:Cancel()
		end
	end)
	Weapon.Hit:Intercept(function(e)
		local target, by = e.hitEntity, e.attacker
		if run.state == "idle" or not target or not by or target == by or not by.player then
			return
		elseif typeof(target) == "Character" and target.player or table.find(actors, target) then
			e.damage = 0
		end
	end)

	Character.Damage:Observe(function(e)
		local c = e.entity
		-- a blast can take the character away before this runs
		if run.state ~= "idle" and c and c.alive and (c.player or table.find(actors, c)) then
			Ground.blood(c.position, 40)
		end
	end)
	Character.Died:Observe(function(e)
		local killed = e.player and e.character and run.state ~= "idle" and Mobs.killed(e.character)
		-- it doesn't get easier for the others when somebody who is away dies
		if killed and not Hunt.away(e.character) then
			State.fell(tostring(e.player), os.clock())
		end
		local c = e.character
		if e.player and c and (run.state == "going" or run.state == "ready") then
			fallen[tostring(e.player)] = Carry.of(c).ammo or {}
		end
		if c and c.alive and (c.player or e.player or table.find(actors, c)) then
			local p = c.position
			for _, item in Carry.empty(c) do
				Loot.drop(item.kind, item.n, p.x, p.y, p.z, nil, { load = item.load })
			end
			Ground.blood(p, 80)
		end
	end)
	-- The game mode doesn't let players change teams, but those who may always change could still join
	-- the enemies.
	Player.TeamChanged:Observe(function(e)
		if e.team and e.team == Mobs.team() then
			task.defer(function()
				if e.player.alive then
					e.player:SetTeam(nil, true, false)
				end
			end)
		end
	end)
	-- a run goes on only while the game mode has the rule
	local rule = assert(Content.GameRule.Get("railroad_rampage:settings"))
	local function begin()
		task.delay(1, function()
			local on = GameMode.FindRule(rule) and State.rule().autoStart
			if on and run.state == "idle" and #Game.Players() > 0 then
				Run.start()
			end
		end)
	end
	rule.Added:Observe(begin)
	rule.Removed:Observe(function()
		-- a change to the rule can take it away and add it again
		task.delay(1, function()
			if run.state ~= "idle" and not GameMode.FindRule(rule) then
				Run.stop()
			end
		end)
	end)
	Player.Joined:Observe(begin)
	begin()
	Player.Left:Observe(function(e)
		Hud.forget(e.player)
	end)

	task.every(0.05, Run.tick)
	task.every(0.05, showBridges)
	task.every(0.1, markLaying)
	task.every(0.1, markGuns)
	task.every(SLOW, Run.slow)
end

return Run
