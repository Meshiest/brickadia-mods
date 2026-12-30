--!nonstrict
-- What the team has in this run: gold and upgrades, and what they change.

local Helpers = require("@lib_helpers/server/api")
local Tuning = require("./tuning")
local Guns = require("../define/guns") :: any
local hi = require("./text").hi

local State = {}

State.rule =
	Helpers.rule("railroad_rampage:settings", (require("../define/settings_rule") :: any).fields)

-- By the name on the hatches of the engine, and Crafting on those of the crafter wagon. prices has one
-- entry per level.
-- The team buys them together with the train's gold, except for those that are a player's own:
-- each player has gold for those, as much as the train ever got.
State.UPGRADES = {
	Gun = {
		-- of the gun that a player has picked
		label = "Better Gun",
		icon = "gun",
		detail = "your gun gets the next rarity, and holds more shots",
		prices = { 3, 9, 18, 32, 50 },
		own = true,
	},
	Tools = {
		label = "Sharper Tools",
		icon = "hammer",
		-- what each level brings
		detail = function(level: number)
			local others = Tuning.toolOthers[level + 1]
			return if others > 0
				then `every swing hits {hi(others)} more trees or rocks nearby`
				else `trees and rocks take {hi(1)} less hit`
		end,
		prices = { 4, 10, 18, 30, 54, 90, 144, 216 },
		-- what the train earns goes by these, so that higher prices don't pay for themselves
		pays = { 4, 9, 16, 25, 45, 75, 120, 180 },
	},
	Crafting = {
		label = "Faster Crafting",
		icon = "gears",
		detail = `track is made {hi("25%")} faster`,
		prices = { 3, 7, 13 },
	},
	Pack = {
		label = "Bigger Pack",
		icon = "bag-shopping",
		detail = function()
			return `you carry {hi(Tuning.carryPerUpgrade)} more of everything`
		end,
		prices = { 2, 5, 12, 24, 48 },
		own = true,
	},
	Boots = {
		label = "Faster Boots",
		icon = "person-running",
		detail = function()
			return `you run {hi(Tuning.pacePerUpgrade * 100 .. "%")} faster`
		end,
		prices = { 2, 5, 9, 14 },
		own = true,
	},
	Health = {
		label = "Tougher Body",
		icon = "heart",
		detail = function()
			return `you have {hi(Tuning.healthPerUpgrade)} more health`
		end,
		prices = { 2, 6, 14, 28 },
		own = true,
	},
	Arm = {
		label = "Stronger Arm",
		icon = "hand-fist",
		detail = function()
			return `you throw {hi(Tuning.throwPerUpgrade)} more at once, {hi("25%")} farther`
		end,
		prices = { 3, 9, 20 },
		own = true,
	},
}
State.ORDER = { "Gun", "Tools", "Crafting", "Pack", "Boots", "Health", "Arm" }

local now = {
	gold = 0,
	earned = 0,
	rest = 0,
	owned = {},
	guns = { true },
	own = {},
	tiles = 0,
	laid = 0,
	speed = nil,
	crew = nil,
	eased = 0,
	falls = {},
}
local crew = 1
-- and all of them, past the most that it gets harder for
local everyone = 1

-- The values of this run. guns are the kinds that are unlocked, tiles is how far the train has come, and laid how
-- many pieces of track players laid. speed, when a test sets it, is the train's speed in studs per second,
-- and crew the number of players to play for.
function State.now()
	return now
end

function State.reset()
	now = {
		gold = 0,
		earned = 0,
		rest = 0,
		owned = {},
		guns = { true },
		own = {},
		tiles = 0,
		laid = 0,
		speed = now.speed,
		crew = now.crew,
		eased = 0,
		falls = {},
	}
end

-- Sets how many players the run is for. Every number below that depends on it follows at once.
function State.setCrew(n: number)
	crew, everyone = math.clamp(n, 1, Tuning.maxCrew), n
end

-- How much higher the limits for enemies are with this many players: 1 until there is a crowd.
function State.crowd(): number
	return math.max((now.crew or everyone) / Tuning.crowdPlayers, 1) ^ Tuning.crowdPower
end

-- How much wood and how much ore a track takes. It is more with a crowd, which gathers more.
function State.trackCost(): number
	local cost = 1
	for _, players in Tuning.trackCostPlayers do
		cost += if (now.crew or everyone) >= players then 1 else 0
	end
	return cost
end

-- The most enemies there can be at once.
function State.mostMobs(): number
	return math.round(Tuning.mostMobs * State.crowd())
end

-- How many play, also past the most that it gets harder for.
function State.playing(): number
	return math.max(now.crew or everyone, 1)
end

function State.crew(): number
	return now.crew or crew
end

-- How much more there is for this crew than for one player, when each further player adds a
-- share of it.
function State.forCrew(share: number): number
	return 1 + share * (State.crew() - 1)
end

-- How much of a material somebody throws at once.
function State.throws(who: string): number
	return Tuning.throwItems + Tuning.throwPerUpgrade * State.has("Arm", who)
end

-- How far the train comes before enemies do. A bigger crew meets them sooner.
function State.firstMobTile(): number
	return math.ceil(Tuning.firstMobTile / State.forCrew(Tuning.crewSooner))
end

-- How many zombies and brutes a run starts with: none with few players.
function State.opening(): (number, number)
	local step = 0
	for i, players in Tuning.openPlayers do
		step = if (now.crew or everyone) >= players then i else step
	end
	return Tuning.openZombies[step] or 0, Tuning.openBrutes[step] or 0
end

-- What tells the players apart, over all their characters.
function State.who(character): string
	return tostring(character.player or character)
end

local function ownOf(who: string)
	local mine = now.own[who]
	if not mine then
		mine = { spent = 0 }
		now.own[who] = mine
	end
	return mine
end

-- The level of an upgrade. who is needed for a player's own.
function State.has(id: string, who: string?): number
	if id == "Gun" then
		local _, level = State.gunOf(who or "")
		return level - 1
	elseif State.UPGRADES[id].own then
		return who and ownOf(who)[id] or 0
	end
	return now.owned[id] or 0
end

-- Gives gold to the train, and as much to every player.
function State.earn(n: number)
	now.gold += n
	now.earned += n
end

-- How much gold n is worth with Tuning.goldShare. Keeps the rest for the next time, so nothing is lost.
function State.coins(n: number): number
	now.rest += n * Tuning.goldShare
	-- sums of shares like 1.2 end up a hair below the whole number
	local whole = math.floor(now.rest + 1e-6)
	now.rest -= whole
	return whole
end

-- Pays with the train's gold. Returns whether there was enough.
function State.pay(n: number): boolean
	if now.gold < n then
		return false
	end
	now.gold -= n
	return true
end

-- What a level of an upgrade brings.
function State.detail(id: string, level: number): string
	local detail = State.UPGRADES[id].detail
	return if type(detail) == "function" then detail(level) else detail
end

-- How many more trees or rocks a swing of a tool hits, and how close they have to be.
function State.spread(): (number, number)
	local i = State.has("Tools") + 1
	return Tuning.toolOthers[i], Tuning.toolSpreadUnits[i]
end

-- The gold a player has left for its own upgrades.
function State.wallet(who: string): number
	return now.earned - ownOf(who).spent
end

-- What the next level of an upgrade costs, or nil when there is none.
function State.price(id: string, who: string?): number?
	local u, level = State.UPGRADES[id], State.has(id, who)
	local price = u.prices[level + 1]
	if price and id == "Gun" and who then
		price *= Guns.GUNS[(State.gunOf(who))].cost
	end
	return if price and u.own then math.round(price * Tuning.ownRamp ^ level) else price
end

-- How much the train earns now and then, before the gold share: what the most expensive of its next
-- upgrades costs, or what it says that it pays.
function State.dearest(): number
	local most = 0
	for id, u in State.UPGRADES do
		local n = not u.own and (u.pays or u.prices)[State.has(id) + 1]
		most = math.max(most, n or 0)
	end
	return if most > 0 then most else Tuning.payLeast
end

-- Buys the next level of an upgrade. Returns false and the reason when it can't.
function State.buy(id: string, who: string): (boolean, string?)
	local u = State.UPGRADES[id]
	local price = State.price(id, who)
	if not price then
		return false, `{u.label} is at its highest level`
	elseif u.own then
		if State.wallet(who) < price then
			return false,
				`{u.label} costs {hi(price)} personal gold, and you have {hi(State.wallet(who))}`
		end
		local mine = ownOf(who)
		mine.spent += price
		if id == "Gun" then
			local kind, level = State.gunOf(who)
			mine.guns = mine.guns or {}
			mine.guns[kind] = level + 1
		else
			mine[id] = (mine[id] or 0) + 1
		end
	else
		if not State.pay(price) then
			return false, `{u.label} costs {hi(price)} gold, and the train has {hi(now.gold)}`
		end
		now.owned[id] = (now.owned[id] or 0) + 1
	end
	return true
end

function State.carryLimit(who: string): number
	return State.rule().carryLimit + Tuning.carryPerUpgrade * State.has("Pack", who)
end

-- How fast a player walks and runs, as a share of the normal speed.
function State.pace(who: string): number
	return 1 + Tuning.pacePerUpgrade * State.has("Boots", who)
end

-- which gun each player picked, kept over runs
local picks: { [string]: number } = {}

-- The best rarity that a player raised a gun to.
local function best(who: string): number
	local most = 1
	for _, level in (now.own[who] or {}).guns or {} do
		most = math.max(most, level)
	end
	return most
end

-- The rarity a player has a kind of gun in. Each kind starts at the first.
function State.gunLevel(who: string, kind: number): number
	local mine = now.own[who]
	return mine and mine.guns and mine.guns[kind] or 1
end

-- The kind and the rarity of a player's gun: the one it picked, or the first while that is locked.
function State.gunOf(who: string): (number, number)
	local pick = picks[who]
	local kind = if pick and now.guns[pick] then pick else 1
	return kind, State.gunLevel(who, kind)
end

-- Which gun comes after a player's own among those that are unlocked.
function State.nextGun(who: string): number
	local kind = State.gunOf(who)
	repeat
		kind = kind % #Guns.GUNS + 1
	until now.guns[kind]
	return kind
end

-- Picks a gun for a player, or with nil forgets the pick.
function State.pickGun(who: string, kind: number?)
	picks[who] = kind :: any
end

-- Unlocks one of the guns that are still locked, for everyone. roll, from 0 to 1, picks which. Returns
-- its kind, or nil when there is none.
function State.unlockGun(roll: number): number?
	local locked = {}
	for kind in Guns.GUNS do
		if not now.guns[kind] then
			table.insert(locked, kind)
		end
	end
	local kind = locked[math.min(math.floor(roll * #locked) + 1, #locked)]
	if kind then
		now.guns[kind] = true
	end
	return kind
end

-- How many guns are unlocked.
function State.gunCount(): number
	local n = 0
	for _ in now.guns do
		n += 1
	end
	return n
end

-- The name of a gun of a kind and rarity, in the color of that.
function State.gunName(kind: number, level: number): string
	local rarity = Guns.RARITIES[level]
	return `<color="#{rarity.color}">{rarity.name} {Guns.GUNS[kind].name}</>`
end

-- How many times the damage of the game's own version a gun does.
function State.gunPower(kind: number, level: number): number
	local gun = Guns.GUNS[kind]
	return Guns.RARITIES[level].perSecond / gun.perSecond * (gun.boost or 1)
end

-- How much a player's gun does in a second.
function State.firepower(who: string): number
	local _, level = State.gunOf(who)
	return Guns.RARITIES[level].perSecond
end

-- How much stronger what isn't a gun gets, with the best rarity that anyone has.
function State.damage(): number
	local most = 1
	for who in now.own do
		most = math.max(most, best(who))
	end
	return Guns.RARITIES[most].damage
end

-- How many hits something takes that takes n at first, without upgrades and with one player.
function State.hits(n: number): number
	local farther = math.min(1 + Tuning.hitsPerLevel * State.level(), Tuning.hitsMost)
	return math.max(
		math.round(n * State.forCrew(Tuning.crewHits) * farther)
			- math.min(State.has("Tools"), Tuning.toolHits),
		1
	)
end

function State.craftSeconds(): number
	return Tuning.craftSeconds * 0.75 ^ State.has("Crafting") / State.forCrew(Tuning.crewCraft)
end

-- How hard the run is by now, from 0 up.
function State.level(): number
	return now.tiles // Tuning.tilesPerLevel
end

-- Notes that enemies killed a player.
function State.fell(who: string, clock: number)
	now.falls[who] = clock
end

-- Makes the run slowly easier while several of the players keep dying, or the only one, and slowly
-- as hard as before once they don't. Call it often.
function State.ease(clock: number)
	local n = 0
	for _, at in now.falls do
		n += if clock - at < Tuning.easeFallSeconds then 1 else 0
	end
	local share = if n >= math.min(State.playing(), 2) then n / State.playing() else 0
	local goal = math.min(share / Tuning.easeShare, 1)
	local passed = math.min(clock - (now.easedAt or clock), 1)
	now.easedAt = clock
	now.eased = if goal > now.eased
		then math.min(now.eased + passed / Tuning.easeSeconds, goal)
		else math.max(now.eased - passed / Tuning.hardenSeconds, goal)
end

-- How tough and how many enemies are, as a share of what they would be without easing.
function State.tough(): number
	return 1 - Tuning.easeMost * now.eased
end

-- How long until the next pack of zombies, and how many are in one. roll is from 0 to 1. Both grow
-- with the level and the crew, as everything else that attacks does.
function State.packSeconds(roll: number): number
	local seconds = Tuning.packSeconds * Tuning.packSooner ^ State.level() * (0.7 + roll * 0.6)
	seconds =
		math.max(seconds / State.forCrew(Tuning.crewMobs), Tuning.packLeastSeconds / State.crowd())
	return seconds / State.tough()
end
function State.packSize(roll: number): number
	local size = Tuning.packLeast + State.level() + math.round(roll)
	size *= math.sqrt(State.forCrew(Tuning.crewMobs))
	return math.max(math.round(math.min(size, Tuning.packMost * State.crowd()) * State.tough()), 1)
end

-- How often one of the horde is a brute or a stomper.
function State.heavyShare(): number
	if State.level() < Tuning.heavyLevel then
		return 0
	end
	local least, most = Tuning.heavyShare[1], Tuning.heavyShare[2]
	return least + (most - least) * (State.crew() - 1) / (Tuning.maxCrew - 1)
end

-- How many enemies there should be at least between packs.
function State.steadyMobs(): number
	local each = Tuning.steadyLeast + Tuning.steadyPerLevel * State.level()
	return math.min(
		each * State.forCrew(Tuning.crewMobs) * State.crowd() * State.tough(),
		State.mostMobs() * Tuning.steadyShare
	)
end

-- How much more enemies there are for the track that lies ready ahead of the train, in studs: 0 for
-- none, and 1 for twice as many.
function State.spare(studs: number): number
	local pieces = studs * 10 / Tuning.pieceUnits - Tuning.spareTrack
	return math.clamp(pieces * Tuning.sparePush, 0, Tuning.spareMost)
end

-- The share of a pack that has guns.
function State.packGuns(): number
	return math.clamp(
		(State.level() - Tuning.packGunLevel) * Tuning.packGunShare,
		0,
		Tuning.packGunMost
	)
end

-- How many times as much health enemies have as at first, at a level. It grows slower after a while.
function State.stronger(level: number?): number
	local at = level or State.level()
	local fast = math.min(at, Tuning.healthSlowLevel)
	return 1 + Tuning.healthPerLevel * fast + Tuning.healthPerLevelLate * (at - fast)
end

-- How much harder enemies hit than at first.
function State.harm(): number
	return math.min(1 + Tuning.harmPerLevel * State.level(), Tuning.harmMost) * State.tough()
end

-- Notes that players laid n pieces of track, or took them back when it is below 0.
function State.lay(n: number)
	now.laid = math.max(now.laid + n, 0)
end

-- The share of its speed that the train goes at after so many tiles. It takes its time at first, so that
-- everyone finds out what to do.
local function gentle(tiles: number): number
	local far = math.min(tiles / math.max(Tuning.gentleTiles, 1), 1)
	return Tuning.gentleShare + (1 - Tuning.gentleShare) * far
end

-- How many times its first speed the train goes at, by the track that players laid.
local function faster(): number
	local early = Tuning.earlyShare
		/ State.crew()
		* math.min(now.laid / Tuning.earlyTracks, 1)
		* math.max(1 - now.laid / Tuning.earlyUntil, 0)
	return math.min(1 + now.laid * Tuning.speedPerTrack + early, Tuning.speedMost)
end

-- The train's speed in studs per second. Every piece of track that players lay makes it a bit faster.
function State.trainSpeed(): number
	if now.speed then
		return now.speed
	end
	local pace = State.crew() ^ Tuning.crewPace
	local perTile = Tuning.secondsPerTile / pace / faster()
	return Tuning.tileUnits
		/ 10
		/ math.max(perTile, Tuning.crewFastestSecondsPerTile)
		* gentle(now.tiles)
		* State.rule().speedPercent
		/ 100
end

-- How many seconds the train takes for so many studs, with the speed that it still gains at first.
function State.secondsFor(studs: number): number
	local speed = math.max(State.trainSpeed(), 0.01)
	if now.speed then
		return studs / speed
	end
	local full, tile = speed / gentle(now.tiles), Tuning.tileUnits / 10
	local seconds, tiles = 0, now.tiles
	while studs > 0 and tiles < Tuning.gentleTiles do
		local part = math.min(studs, tile)
		seconds += part / (full * gentle(tiles))
		studs -= part
		tiles += 1
	end
	return seconds + studs / full
end

return State
