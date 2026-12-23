--!strict
-- Every number that sets how the mode plays. Lengths are tiles or studs along the track
-- unless a name says units (1 stud is 10 units); times are seconds.
--
-- They can change during a run, from any script or the Luau console:
--   local Tuning = require("@railroad_rampage/server/tuning")
--   Tuning.set("crewPace", 0.9)
--   Tuning.changed()
--   Tuning.reset()

local values = {
	-- the world, a ribbon of tiles around a winding path
	tileUnits = 160,
	-- the most the route climbs or drops across one tile where it can choose, and the most the
	-- track does, which is what the ground of the route can. How deep track cuts into the ground,
	-- and how high above it it can stand
	climbUnits = 30,
	slopeUnits = 60,
	cutUnits = 90,
	-- a tree or rock that sticks out of the ground by less than this is taken away
	sunkenUnits = 14,
	bridgeUnits = 240,
	ribbon = 7,
	startTiles = 17,
	-- how much track there is at first, in pieces, and how long a piece is: enough for the longest train
	startPieces = 11,
	pieceUnits = 200,
	tilesAhead = 40,
	-- how far past the track players can scout and still have the world made ahead of them, and how many
	-- tiles of the route are made at once
	scoutTiles = 60,
	tilesAtOnce = 3,
	tilesBehind = 9,
	collapseUnits = 420,
	-- how far from the route players can build before it follows them
	strayTiles = 6,
	-- how far under the train a player is brought back from
	fallUnits = 900,

	-- a piece of track bends in steps of this many degrees, up to the most
	turnStep = 3,
	turnMost = 45,
	-- how close to the end of the track a player chooses where it goes next
	layUnits = 400,

	-- what a stretch of bridge takes, in wood or ore, and how far it reaches
	bridgeCost = 1,
	bridgeSeconds = 0.8,
	bridgeRadius = 200,
	-- how far above the canyon's floor a stretch can be, so that nobody climbs out
	bridgeHighest = 300,
	-- how long the ground of a new stretch takes to get solid
	bridgeSettleSeconds = 3,

	-- What blocks the way: belts of trees or rocks across it every this many tiles, closer
	-- together at each level, and how often a cliff closes all but a gap beside one.
	beltEvery = 11,
	beltLeast = 6,
	cliffChance = 0.6,

	-- trees and rocks: how much wood and ore the mode adds for each tile of the path, which
	-- takes about 1 of each
	resourceMargin = 3,
	-- how much wood and how much ore there is at least beside the start, for one player
	startWood = 24,
	startOre = 36,
	-- how many more hits they take at each level, as a share, and the most times as many
	hitsPerLevel = 0.08,
	hitsMost = 2,
	treeHits = 3,
	treeWood = 3,
	wildHits = 5,
	wildWood = 4,
	-- how wide a trunk has to be to give twice the wood
	bigTreeUnits = 170,
	rockHits = 4,
	-- how much of a tree or a rock is gone just before it gives way
	chopShare = 0.5,
	-- how high above the ground what is left has to reach
	chopSeen = 45,
	rockOre = 3,
	-- a chest about every this many tiles of path
	chestEvery = 8,
	-- the share of chests with a wagon
	chestWagons = 0.12,
	-- the first chest from this tile on has the blueprint of a gun, and then one each time this many more
	-- tiles went by
	blueprintFirst = 20,
	blueprintEvery = 50,

	-- the train
	wagonSpacing = 21.2,
	maxWagons = 8,
	-- what each new wagon costs, how much more each one does after those, and how long a vote takes
	wagonPrices = { 8, 15, 24, 35, 48 },
	wagonPriceMore = 15,
	-- what each new song for the DJ wagon costs, and how much more each one does after the last of these
	songPrices = { 3, 5, 8, 12, 16, 20 },
	songPriceMore = 5,
	voteSeconds = 20,
	noseStuds = 10.5,
	-- how long a player is caught in the train before it lets go
	stuckSeconds = 0.35,
	-- A player under the ground gets out after this long: in the middle of it, in a hollow with no more
	-- than so many ways out, or without moving. pocketUnits is how big a hollow is.
	pocketInsideSeconds = 1.5,
	pocketSeconds = 4,
	pocketGaps = 3,
	pocketStillSeconds = 12,
	pocketStillUnits = 40,
	pocketUnits = 600,
	secondsPerTile = 30,
	speedupPerLevel = 1.06,
	fastestSecondsPerTile = 12.5,
	-- The train starts a run at this share of its speed, and is up to all of it after so many tiles.
	gentleShare = 0.6,
	gentleTiles = 15,
	startSeconds = 60,
	travelSeconds = 20,
	-- how long to clear the land for the first track before another place is tried, how long until what
	-- still stands is dug away again, and how far from the train players can be when it comes without
	-- being brought to it
	clearSeconds = 12,
	digSeconds = 1,
	startUnits = 1200,
	warnSeconds = 20,
	alarmSeconds = 10,
	-- about how long the train takes to blow up wagon by wagon at the end of the track
	wreckSeconds = 5,

	-- wagons
	-- how many tracks' worth of wood and ore a wagon holds at first
	storagePerWagon = 6,
	trackPerCrafter = 6,
	-- how much more a wagon holds with each level
	ammoPerLevel = 100,
	storagePerLevel = 5,
	trackPerLevel = 3,
	craftSeconds = 4,
	startTrack = 4,
	-- a track takes 1 wood and 1 ore, and 1 more of each from each of these numbers of players on
	trackCostPlayers = { 16 },
	-- or, if that is more, this much more of each for every trackCostTiles travelled, up to trackCostMost
	trackCostTiles = 100,
	trackCostMore = 2,
	trackCostMost = 9,
	-- how many times as much wood and ore as its track takes the land has at least
	resourceSpare = 1.3,
	-- how many times as much ore as wood there is, since ammo, bombs, and wagons take ore too
	oreMore = 1.5,
	-- where the land has no room for that, this many of the trees and rocks before it hold up to this much
	-- more
	richTiles = 6,
	richMost = 9,
	turretTiles = 6,
	turretSeconds = 1.2,
	turretDamage = 40,
	-- how much more a shot does at each level of the wagon
	turretPower = { 1, 1.5, 2.1, 3, 4.2, 5.8, 8 },
	-- how close to its target the turret has to point to fire, in degrees, and how long it tries
	turretAim = 8,
	turretAimSeconds = 1.5,
	-- The Tesla wagon: how far it zaps and how often, what a zap does, how many enemies at once at each
	-- level, how long it stops them, and how many times 1 ore is good for.
	teslaUnits = 480,
	teslaSeconds = 1.6,
	teslaDamage = 45,
	teslaTargets = { 2, 3, 4, 6, 8, 10, 13 },
	teslaStunSeconds = 0.7,
	teslaZaps = 10,
	-- The Brake wagon: how fast the train still goes, how long at each level, and how long until the
	-- brake is ready again.
	brakeShare = 0.3,
	brakeSeconds = { 8, 11, 14, 18, 22, 27, 33 },
	brakeReadySeconds = 45,
	-- how much of the train's wood and ore each pull takes
	brakeCost = 3,
	-- what the Converter wagon takes and gives at each level
	converts = { { 3, 2 }, { 4, 3 }, { 3, 3 } },
	-- The Compactor wagon: how many it presses into a block at each level and how long that takes, how
	-- many of a kind it holds to press, and how many blocks of a kind can wait on it.
	compacts = { 5, 6, 8, 10 },
	compactSeconds = { 4, 3.4, 2.8, 2.2 },
	compactHolds = 40,
	compactMost = 6,
	-- how far away enemies go for a decoy
	decoyUnits = 1300,
	-- how much wood or ore a wagon that makes something of it holds for itself
	supplyMost = 6,
	-- The Mint wagon turns this much track into a gold at each level, in this time, and holds so much.
	mintTrack = { 10, 9, 8, 7, 6, 5 },
	mintSeconds = 5,
	mintMost = 20,
	-- The minigun wagon: how much of the train's ammo a shot takes at each level, how much more it does
	-- than one of the game's own minigun, and the most shots its counter shows.
	gunnerAmmo = { 1, 0.8, 0.6, 0.45, 0.3, 0.22, 0.16, 0.1 },
	gunnerDamage = { 2, 2.8, 3.8, 5, 6.5, 8.5, 11, 14.5 },
	gunnerMostShots = 9999,
	-- The bomb wagon makes a pipe bomb from 1 ore in this time, and keeps so many. Its blast reaches
	-- this far at each level, and breaks boulders from one of them on.
	bombSeconds = 20,
	bombsMost = 3,
	bombUnits = { 150, 200, 260, 340, 430, 530 },
	bombDamage = 250,
	boulderLevel = 3,
	-- The medicine wagon turns this much wood into a first aid kit, in this time at each level, and
	-- keeps so many.
	kitWood = 2,
	kitSeconds = { 30, 22, 16, 12, 9, 7, 5 },
	kitsMost = 3,
	-- how far the magnet wagon pulls at each level, how much farther with each further one, and how
	-- fast things come
	magnetUnits = { 300, 450, 600, 800, 1050, 1350, 1700 },
	magnetMore = 0.5,
	magnetSpeed = 380,

	-- how far away sounds can be heard, and those of the whole train
	soundUnits = 450,
	trainSoundUnits = 2500,
	-- how soon a player can hear the same sound again
	soundGapSeconds = 0.12,

	-- players
	-- how many times more each further level of a player's own upgrades costs, on top of its price
	ownRamp = 1,
	carryPerUpgrade = 3,
	pacePerUpgrade = 0.1,
	healthPerUpgrade = 25,
	-- how often the texts on a player's screen are sent again, even when they didn't change
	hudSeconds = 10,
	-- the share of their health below which players who never used first aid are told about it, and how
	-- long the tips about gold and the flag stay
	lowHealth = 0.4,
	tipSeconds = 8,
	-- how close to the train guns get more ammo, and how long an empty one takes to fill
	ammoUnits = 300,
	ammoSeconds = 4,
	-- the train's stockpile, where 10 fill an empty gun: what it starts with, the most it holds, what
	-- each further player adds to that, and what 1 ore makes
	startAmmo = 200,
	ammoMost = 200,
	crewAmmo = 50,
	ammoPerOre = 100,
	-- how much of the train's ammo it takes to fill an empty gun
	ammoPerFill = 10,
	pickupUnits = 60,
	-- how far drops hop to a player
	hopUnits = 700,
	-- how long loot falls before it can be picked up, how many pieces a drop falls apart into, and
	-- how many can lie around
	pickupSeconds = 0.5,
	lootPiles = 3,
	mostLoot = 60,
	-- once that much lies around, how close a pile has to be for a drop to go on it
	pileUnits = 400,
	strayLootSeconds = 120,
	useUnits = 160,
	-- from how close a click with a gun in hand uses the gun rack, how long after a shot, and how close an
	-- enemy is for it to fire anyway
	pickUnits = 70,
	pickCalmSeconds = 1.5,
	pickFightUnits = 900,
	-- how far away a player can put down what they carry
	putUnits = 260,
	swingReachUnits = 90,
	swingDamage = 50,
	-- how much wood, ore, or track goes with one throw, and with each upgrade of the arm
	throwItems = 3,
	throwPerUpgrade = 2,
	-- what thrown wood, ore, or track does to an enemy that it hits
	spearDamage = 15,
	-- How many upgrades of the tools take a hit off trees and rocks. At each level: how many others a swing
	-- also hits, and how close they have to be.
	toolHits = 4,
	toolOthers = { 0, 0, 0, 0, 0, 2, 4, 7, 11 },
	toolSpreadUnits = { 280, 280, 280, 280, 280, 280, 320, 360, 400 },
	-- how far in front of a player a wagon is set down
	setDownUnits = 120,
	restartSeconds = 12,

	-- enemies: one level for this many tiles travelled
	tilesPerLevel = 14,
	firstMobTile = 5,
	-- how much sooner that is with each further player
	crewSooner = 0.8,
	-- With this many players, enemies come from the start of a run, before the train even leaves: so many
	-- zombies and brutes for each of the numbers, one after another, after a moment to look around
	openPlayers = { 20, 30 },
	openZombies = { 8, 16 },
	openBrutes = { 1, 3 },
	openSeconds = 4,
	mobEverySeconds = 70,
	mobLimit = 12,
	-- how often enemies come over the edge of the canyon
	edgeChance = 0.4,
	-- Packs of zombies come on their own, however many other enemies are around: how often at first and
	-- at most, how much sooner at each level, and how many are in one
	packSeconds = 85,
	packLeastSeconds = 18,
	packSooner = 0.82,
	packLeast = 1,
	packMost = 9,
	-- how often a pack goes for a player, wherever that one is, and not for the train, and how many
	-- tiles away from everyone it at least appears then
	packHunts = 0.7,
	packTiles = 2.5,
	mostMobs = 28,
	-- Squads that come for one player: how often one can come, how many are in it at most, how long
	-- somebody has to stay within how many units to count as standing still, and how long somebody
	-- else has to go unhurt
	huntSeconds = 20,
	huntMost = 5,
	huntStillSeconds = 30,
	huntStillUnits = 120,
	huntCalmSeconds = 90,
	-- with more players than crowdPlayers, there can be more enemies in all, bigger packs, and less time
	-- between packs: by how many times as many players there are, to the power of crowdPower
	crowdPlayers = 12,
	crowdPower = 0.5,
	-- Between packs, enemies come one by one while fewer than this are around: steadyLeast and
	-- steadyPerLevel for each player's worth of crew, up to steadyShare of the most there can be. This is
	-- how long until the next one, with a crowd of 1.
	steadyLeast = 0.3,
	steadyPerLevel = 0.35,
	steadyShare = 0.75,
	steadySeconds = 1,
	-- Brutes and stompers: how often one of the horde is one of them, for one player and for a full crew,
	-- and from which level on
	heavyShare = { 0.12, 0.6 },
	heavyLevel = 1,
	-- how long so many players take to bring one down when they shoot at it together, for one with a
	-- health of 10
	heavySeconds = 5,
	heavyPlayers = 5,
	-- the longest that a player takes for a smaller enemy with a health of 1
	smallSeconds = 2,
	-- how long the bar of a big enemy stays after a hit, and how close one is that shows without it
	barSeconds = 6,
	barUnits = 700,
	-- The stomper: how often it leaps, how far, how long it warns, how far from it that hurts, and how much
	stompSeconds = 6,
	stompLeapUnits = 750,
	stompWarnSeconds = 0.8,
	stompUnits = 190,
	stompDamage = 18,
	-- Those on the rim: how often one comes, and how many there can be at most without a crowd
	perchSeconds = 34,
	perchesMost = 3,
	snipeAimSeconds = 1.7,
	snipeFireSeconds = 0.35,
	snipeRestSeconds = 3.5,
	snipeTiles = 16,
	rocketAimSeconds = 1.4,
	rocketRestSeconds = 6,
	rocketTiles = 16,
	rocketSpeed = 1100,
	-- how far from it a rocket hurts, and how much
	rocketUnits = 240,
	rocketDamage = 32,
	-- Drones: how often one comes, how many there can be at most without a crowd, how far from everyone
	-- one gives up, and how often one leaves gold
	droneSeconds = 30,
	dronesMost = 4,
	droneUnits = 4500,
	droneGold = 0.5,
	-- how loud its rotors and its motor are
	droneFan = 0.5,
	droneMotor = 0.3,
	-- how much they are pushed up each second, against gravity
	droneLift = 400,
	-- how much of its health each rotor has, how fast one starts to fall, how
	-- fast it tumbles and spins then, in radians per second, and its blast
	droneRotor = 0.3,
	droneDrop = 200,
	droneTumble = 4,
	droneSpin = 9,
	droneCrashUnits = 190,
	droneCrashDamage = 14,
	droneShotUnits = 1100,
	droneShotSpeed = 1100,
	droneShotDamage = 7,
	droneShots = 3,
	droneAimSeconds = 0.6,
	droneRestSeconds = 2.6,
	droneBombSeconds = 4.5,
	droneBombUnits = 190,
	droneBombDamage = 24,
	-- Which enemies each land has besides zombies, brutes, and Railbreakers, and how often they come: 1 is
	-- as often as their own numbers say, and those that aren't in the list never come there. A squad has
	-- healers too, and drone is for all drones.
	foes = {
		forest = { thief = 1, bandit = 1.5, squad = 1.4, gunner = 1.5 },
		desert = { bandit = 1, squad = 0.8, bomber = 2, sniper = 1.6 },
		snow = { thief = 1, frost = 2.4, stomper = 1.6 },
		jungle = { bomber = 1.5, gunner = 1.3, stomper = 1.2 },
		autumn = { thief = 1.5, bandit = 1, squad = 1, rocketeer = 1 },
		savanna = { bandit = 1, squad = 1, drone = 1.4 },
		crystal = { thief = 0.7, frost = 1.6, drone = 1.1, sniper = 1.4 },
		ash = { bomber = 1, fire = 2.4, drone = 1.6, rocketeer = 1.2 },
	},
	-- how many tiles before a fork of the canyon players are told about it
	forkTiles = 25,
	-- Tiers of zombies, bandits, and gunners: the level each one starts at, and how many times as much
	-- health, damage, and speed it has as the first
	tierLevels = { 0, 2, 4, 7, 11, 16 },
	tierHealth = { 0.8, 0.9, 1.05, 1.25, 1.5, 1.8 },
	tierHarm = { 1, 1.05, 1.1, 1.15, 1.2, 1.3 },
	tierPace = { 1, 1.05, 1.1, 1.16, 1.22, 1.3 },
	-- Frost and fire: the share of a pack that has either, how fast players with frost still are and for
	-- how long, and how much fire hurts each second and for how long
	elementShare = 0.18,
	frostPace = 0.55,
	frostSeconds = 4,
	fireDamage = 4,
	fireSeconds = 5,
	-- about how often the train blows its horn
	hornSeconds = 30,
	-- The Railbreaker: how often it charges or leaps, sooner with a crowd, how long it warns, how far
	-- away it picks somebody, how fast and how long it charges, and how far from its landing it still
	-- hurts, and how much
	bossRageSeconds = 11,
	-- it lasts for bossSeconds while the share bossFiring of the players fires at it, and longer while
	-- fewer do. bossAim is the share of what their guns can do that counts at most, and bossTrain is how
	-- much turrets, lightning, and bombs may add, as a share of everyone's guns.
	bossSeconds = 14,
	bossFiring = 0.8,
	bossAim = 0.5,
	bossTrain = 0.1,
	bossWarnSeconds = 0.9,
	bossUnits = 1500,
	bossChargePace = 2.4,
	bossChargeSeconds = 4,
	bossSlamUnits = 260,
	bossSlamDamage = 35,
	bossStalkSeconds = 16,
	-- the most of those that are bandits
	mostBandits = 12,
	-- Squads of bandits: from which level on, how many are in one for one player and for a full crew, how
	-- often one comes, and how many there can be
	squadLevel = 4,
	squadSize = { 2, 5 },
	squadSeconds = 40,
	squadsMost = 3,
	-- how long the first ones wait for the others at most
	squadWaitSeconds = 14,
	-- how far from a player they stand, how far they see, how long they stay with one player and in one
	-- place, and from how far away one that is alone joins another squad
	squadUnits = 620,
	squadTiles = 14,
	squadPreySeconds = 8,
	squadFlankSeconds = 7,
	squadJoinUnits = 3000,
	-- how long they aim, fire, and rest, how fast they turn, how far off they aim, both in degrees, and
	-- how much faster one runs that fell behind
	squadAimSeconds = 0.8,
	squadFireSeconds = 1.5,
	squadRestSeconds = 1.8,
	squadTurn = 260,
	squadSpread = 5,
	squadHurry = 1.35,
	-- how much of the damage of a lone bandit each one does, since they all fire at once
	squadHarm = 0.65,
	-- how often a healer heals somebody, how much of its full health, and how far away
	healSeconds = 1,
	healShare = 0.1,
	healUnits = 700,
	-- how far below its place an enemy with no ground under it counts as fallen through
	fellUnits = 250,
	-- Pieces of track ahead of the train past spareTrack bring more enemies, sooner: each one adds this
	-- share, up to spareMost.
	spareTrack = 10,
	sparePush = 0.03,
	spareMost = 1,
	-- how many of the enemies start at the end of the track and not at the train, and at most, with a
	-- lot of track ahead
	frontShare = 0.3,
	frontMost = 0.65,
	-- the share of a pack that has guns: how much more with each level after the first ones, and the most
	packGunLevel = 2,
	packGunShare = 0.04,
	packGunMost = 0.35,
	-- Gunner nests stand still and fire a minigun at who they see: how often one comes and how many there
	-- are, how far they see, how long they take to aim, and how long they fire and rest.
	nestSeconds = 50,
	nestsMost = 4,
	nestTiles = 16,
	nestAimSeconds = 1.2,
	nestFireSeconds = 3.5,
	nestRestSeconds = 2.5,
	-- how fast they turn, in degrees a second
	nestTurn = 60,
	-- an enemy that stays within this many units for this long, with nobody close, is stuck
	trappedUnits = 120,
	trappedSeconds = 15,
	-- one this far from everyone and the train is left behind when it doesn't get closer by strayGain in
	-- this time, and comes back near the train
	strayUnits = 1700,
	strayGain = 250,
	straySeconds = 8,
	-- one this close to the middle of the track and squeezed under the rails is stuck when it doesn't get
	-- farther than this in this time, and is put beside them
	wedgeReach = 62,
	wedgeUnits = 40,
	wedgeSeconds = 4,
	healthPerLevel = 0.06,
	-- how much harder enemies hit with each level, and the most, as a multiple
	harmPerLevel = 0.05,
	harmMost = 1.6,
	-- When players keep dying, enemies hit softer, take less, and are fewer, down to this much less.
	-- That is reached when this share of the players died to enemies within so many seconds. It
	-- takes easeSeconds to get there, and hardenSeconds to get back.
	easeMost = 0.5,
	easeShare = 0.5,
	easeFallSeconds = 90,
	easeSeconds = 60,
	hardenSeconds = 180,
	-- how far away and how high up a player can be for a zombie to leap there, and how often it does
	leapUnits = 260,
	leapUp = 260,
	leapSeconds = 2.5,
	bossTiles = 40,
	-- how often the train earns gold for its next upgrade, and how much when it has them all
	payTiles = 25,
	payLeast = 10,
	blastUnits = 280,
	blastDamage = 55,
	craterUnits = 130,
	craterDepth = 35,

	-- What each player past the first adds, as a share of what one player gets. The train's
	-- pace grows by the power crewPace instead, because hands get in each other's way.
	maxCrew = 16,
	-- a player without a character for this long only watches
	awaySeconds = 20,
	crewPace = 0.65,
	crewFastestSecondsPerTile = 4.1,
	-- how long before a stop players hear about it
	stopNoticeSeconds = 20,
	crewMobs = 0.5,
	crewHealth = 0.03,
	crewHeavyHealth = 0.04,
	-- how many more hits trees and rocks take
	crewHits = 0.08,
	crewChests = 0.2,
	crewResources = 0.06,
	crewCraft = 0.15,
}

-- What the ground, the track, and the wagons that are already there were made with.
local FIXED = { "tileUnits", "ribbon", "pieceUnits", "slopeUnits", "wagonSpacing" }
-- Something is divided by these, or happens each time that much has gone by.
local ABOVE_ZERO = {
	"ammoMost",
	"bossTiles",
	"bossSeconds",
	"bossAim",
	"bridgeCost",
	"chestEvery",
	"easeShare",
	"ownRamp",
	"payTiles",
	"rockOre",
	"trackCostTiles",
	"speedupPerLevel",
	"tilesPerLevel",
	"treeWood",
}

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local new = {}
	for k, v in value do
		new[k] = copy(v)
	end
	return new
end

local function show(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local parts = {}
	for k, v in value do
		table.insert(parts, if type(k) == "number" then show(v) else `{k} = {show(v)}`)
	end
	if #value == 0 then
		-- names come in any order
		table.sort(parts)
	end
	return `\{ {table.concat(parts, ", ")} \}`
end

-- Whether a value can take the place of another: numbers for numbers, and the same keys in a table.
local function fits(old: any, new: any): boolean
	if type(old) ~= "table" then
		return type(new) == "number" and new >= 0 and new < math.huge
	elseif type(new) ~= "table" then
		return false
	end
	for k, v in old do
		if not fits(v, new[k]) then
			return false
		end
	end
	for k in new do
		if old[k] == nil then
			return false
		end
	end
	return true
end

local now: any, defaults: any = values, copy(values)
local api = {}

-- Changes a value until the world is loaded again. Returns what it was and is.
function api.set(name: string, value: any): string
	local old = now[name]
	if old == nil then
		local like = {}
		for known in now do
			if string.find(string.lower(known), string.lower(tostring(name)), 1, true) then
				table.insert(like, known)
			end
		end
		table.sort(like)
		error(
			`there is no {name}{if #like > 0 then `, only {table.concat(like, ", ")}` else ""}`,
			2
		)
	elseif table.find(FIXED, name) then
		error(`{name} can't change while the mod runs`, 2)
	elseif not fits(old, value) then
		error(`{name} has to look like {show(old)}, with no number below 0`, 2)
	elseif value == 0 and (table.find(ABOVE_ZERO, name) or string.find(name, "econds")) then
		error(`{name} has to be above 0`, 2)
	end
	now[name] = copy(value)
	return `{name}: {show(old)} -> {show(value)}`
end

-- Puts one value back to what the mod came with, or all of them.
function api.reset(name: string?)
	for known, value in defaults do
		if name == nil or name == known then
			now[known] = copy(value)
		end
	end
end

-- The values that aren't what the mod came with, one on each line.
function api.changed(): string
	local lines = {}
	for name, value in defaults do
		if show(value) ~= show(now[name]) then
			table.insert(lines, `{name}: {show(value)} -> {show(now[name])}`)
		end
	end
	table.sort(lines)
	return if #lines > 0 then table.concat(lines, "\n") else "nothing changed"
end

-- A module's own table can't change once it is loaded, and neither can a table that it leads to, so
-- others look the values up with a function.
return (
	setmetatable(api, {
		__index = function(_, name)
			return values[name]
		end,
	}) :: any
) :: typeof(values) & typeof(api)
