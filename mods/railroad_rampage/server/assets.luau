--!nonstrict
-- Looks up and places the mod's prefabs, tools, and sounds.

local Tuning = require("./tuning")

local MOD = "railroad_rampage"
local Assets = {}

local prefabs = {}

function Assets.prefab(name: string)
	local p = prefabs[name]
	if not p then
		p = assert(Content.Prefab.Get(`{MOD}:prefabs/{name}`), "no prefab " .. name)
		prefabs[name] = p
	end
	return p
end

local TURNS = {
	Enum.Orientation.Z_Positive_0,
	Enum.Orientation.Z_Positive_90,
	Enum.Orientation.Z_Positive_180,
	Enum.Orientation.Z_Positive_270,
}

-- The orientation of heading d: 1 is +X, 2 is +Y, 3 is -X, 4 is -Y.
function Assets.orientation(d: number)
	return TURNS[d]
end

-- Places prefab name with the bottom center of its footprint at (x, y, z).
function Assets.place(name: string, x: number, y: number, z: number, d: number?)
	return Assets.prefab(name)
		:Place(Vector3i(math.round(x), math.round(y), math.round(z)), TURNS[d or 1])
end

function Assets.brick(
	asset: string,
	x: number,
	y: number,
	z: number,
	d: number?,
	size: any,
	color: any,
	hidden: boolean?
)
	local b = Builder()
	b.asset = assert(Content.BrickAsset.Get(asset), "no brick " .. asset)
	if size then
		b.size = size
	end
	if color then
		b.color = color
	end
	b.indestructible = true
	b.visible = not hidden
	if hidden then
		b.collision = Enum.BrickCollision.None
	end
	return b:Place(Vector3i(math.round(x), math.round(y), math.round(z)), TURNS[d or 1])
end

-- For each tool, its item at each level of Sharper Tools.
Assets.tools = { axe = {}, pickaxe = {} }
for level in require("../define/tool_colors") :: any do
	for name, items in Assets.tools do
		items[level] = assert(Content.Weapon.Get(`{MOD}:tools/{name}_{level}`))
	end
end

-- The models of the tools that hang on the crafter wagon, by level.
Assets.pickups = { axe = {}, pickaxe = {} }
for level in require("../define/tool_colors") :: any do
	for name, items in Assets.pickups do
		items[level] = assert(Content.Pickup.Get(`{MOD}:pickups/{name}_{level}`))
	end
end

-- the model of first aid
Assets.firstAid = assert(Content.Pickup.Get("base:pickups/health_medium"))

-- what the turret fires, and what its shots and the lightning do where they hit
Assets.shell = assert(Content.Projectile.Get(`{MOD}:projectiles/shell`))
Assets.flash = assert(Content.Explosion.Get(`{MOD}:explosions/flash`))
Assets.zap = assert(Content.Explosion.Get(`{MOD}:explosions/zap`))
-- the dust where a tool hits something
Assets.chip = assert(Content.Explosion.Get(`{MOD}:explosions/chip`))

-- what drones and the enemies on the rim fire
Assets.droneShot = assert(Content.Projectile.Get(`{MOD}:projectiles/drone_shot`))
Assets.droneBomb = assert(Content.Projectile.Get(`{MOD}:projectiles/drone_bomb`))
Assets.rocket = assert(Content.Projectile.Get(`{MOD}:projectiles/rocket`))
Assets.harpoon = assert(Content.Projectile.Get(`{MOD}:projectiles/harpoon`))

-- what holds a wagon that a player carries, to set it down with
Assets.hold = assert(Content.Weapon.Get(`{MOD}:tools/hold`))

-- the first aid that players carry
Assets.kit = assert(Content.Weapon.Get(`{MOD}:tools/kit`))
-- what players vote on new wagons with
Assets.vote = assert(Content.Weapon.Get(`{MOD}:tools/vote`))
-- and to end a train stop with
Assets.skip = assert(Content.Weapon.Get(`{MOD}:tools/skip`))

Assets.claws = assert(Content.Weapon.Get(`{MOD}:tools/claws`))

-- The spears of each kind of thing players carry, by level of the throw upgrade, and what they
-- fly as.
Assets.spears = {}
local thrown = {}
for _, spear in require("../define/spears") :: any do
	local items = {}
	Assets.spears[spear.kind] = items
	for level in require("../define/throw_speeds") :: any do
		local name = `{spear.kind}_{level}`
		items[level] = assert(Content.Weapon.Get(`{MOD}:tools/spear_{name}`))
		table.insert(thrown, {
			kind = spear.kind,
			projectile = assert(Content.Projectile.Get(`{MOD}:projectiles/{name}`)),
		})
	end
end

-- The pipe bombs by level: the item, what it flies as, and its model.
Assets.bombs = {}
for level in require("../define/bomb_colors") :: any do
	Assets.bombs[level] = {
		item = assert(Content.Weapon.Get(`{MOD}:tools/bomb_{level}`)),
		projectile = assert(Content.Projectile.Get(`{MOD}:projectiles/bomb_{level}`)),
		decoy = assert(Content.Projectile.Get(`{MOD}:projectiles/decoy_{level}`)),
		pickup = assert(Content.Pickup.Get(`{MOD}:pickups/bomb_{level}`)),
	}
end

-- The level of a flying pipe bomb or decoy, or nil for other projectiles, and whether it is a decoy.
function Assets.bombOf(projectileType): (number?, boolean)
	for level, bomb in Assets.bombs do
		if bomb.projectile == projectileType or bomb.decoy == projectileType then
			return level, bomb.decoy == projectileType
		end
	end
	return nil, false
end

-- What a spear in someone's hands is, or nil for other items.
function Assets.spearKind(itemType): string?
	for kind, items in Assets.spears do
		if table.find(items, itemType) then
			return kind
		end
	end
	return nil
end

-- What a flying spear carries, or nil for other projectiles.
function Assets.spearOf(projectileType): string?
	for _, spear in thrown do
		if spear.projectile == projectileType then
			return spear.kind
		end
	end
	return nil
end

-- the guns by kind and rarity, and what each one fires
Assets.guns, Assets.gunAmmo = {}, {}
do
	local guns = require("../define/guns") :: any
	for i, gun in guns.GUNS do
		Assets.guns[i], Assets.gunAmmo[i] = {}, {}
		for level in guns.RARITIES do
			Assets.guns[i][level] = assert(Content.Weapon.Get(`{MOD}:tools/gun_{i}_{level}`))
			Assets.gunAmmo[i][level] = assert(Content.WeaponResource.Get(guns.ammoOf(gun, level)))
		end
	end
end

-- The kind and rarity of a gun, or nil for other weapons.
function Assets.gunOf(weaponType): (number?, number?)
	for i, kinds in Assets.guns do
		for level, gun in kinds do
			if gun == weaponType then
				return i, level
			end
		end
	end
	return nil, nil
end

-- the minigun of the minigun wagon, and the ammo it fires
Assets.minigun = assert(Content.Weapon.Get(`{MOD}:tools/wagon_minigun`))
Assets.trainAmmo = assert(Content.WeaponResource.Get(`{MOD}:resources/train_ammo`))
Assets.atTrack = assert(Content.WeaponResource.Get(`{MOD}:resources/at_track`))
Assets.atGuns = assert(Content.WeaponResource.Get(`{MOD}:resources/at_guns`))

Assets.LABELS = {
	wood = "wood",
	ore = "ore",
	track = "track",
	gold = "gold",
	health = "first aid",
	crate_storage = "Storage wagon",
	crate_crafter = "Crafter wagon",
	crate_turret = "Turret wagon",
	crate_bomb = "Pipe Bomb wagon",
	crate_magnet = "Magnet wagon",
	crate_medic = "Medicine wagon",
	crate_minigun = "Minigun wagon",
	crate_tesla = "Tesla wagon",
	crate_brake = "Brake wagon",
	crate_converter = "Converter wagon",
	crate_mint = "Mint wagon",
	crate_compactor = "Compactor wagon",
	crate_passenger = "Passenger Princess wagon",
	crate_dj = "DJ wagon",
	bomb = "pipe bomb",
	axe = "Axe",
	pickaxe = "Pickaxe",
}

-- the wagons that chests and bosses have
Assets.CRATES = {
	"crate_storage",
	"crate_crafter",
	"crate_turret",
	"crate_bomb",
	"crate_magnet",
	"crate_medic",
	"crate_minigun",
	"crate_tesla",
	"crate_brake",
	"crate_converter",
	"crate_mint",
	"crate_compactor",
	"crate_passenger",
	"crate_dj",
}

-- "axe" or "pickaxe" for one of the mode's tools, else nil.
function Assets.toolName(itemType): string?
	for name, items in Assets.tools do
		if table.find(items, itemType) then
			return name
		end
	end
	return nil
end

local SOUNDS = {
	chop = "base:sounds/interface/building/cue_brick_break",
	pickup = "base:sounds/interface/main/ui_health_pickup",
	place = "base:sounds/interface/building/ui_brick_move",
	refuse = "base:sounds/interface/main/ui_error",
	bell = "base:sounds/interface/main/ui_checkpoint_acquire",
	arrive = "base:sounds/gamemodes/bricktionary/round_win",
	depart = "base:sounds/gamemodes/deathmatch/round_start",
	over = "base:sounds/gamemodes/deathmatch/round_end",
}
-- those that bricks can play
local BRICK_SOUNDS = {
	brake = "OBA_Air_Brake",
	wood = "BOSA_Materials_Wood_Impact_Randomized",
	wood_break = "BOSA_Materials_Wood_Break_Randomized",
	ore = "BOSA_Materials_Metal_Impact_Randomized",
	ore_break = "BOSA_Destruction_Metal_Break",
	wreck = "BOSA_Destruction_Burst",
	stomp = "BOSA_Destruction_Sub_Hit",
	screech = "BOSA_Materials_Metal_Screech_Randomized",
	spike = "BOSA_Materials_Deep_Metal_Impact_Randomized",
	spike_again = "BOSA_Materials_Metal_Impact_Randomized",
	tie = "BOSA_Materials_Wood_Impact_Randomized",
	take_wood = "BOSA_Materials_Wood_Impact_Randomized",
	take_ore = "BOSA_Materials_Metal_Impact_Randomized",
	take_track = "BOSA_Materials_Metal_Slide_Randomized",
	take_bomb = "BOSA_Materials_Metal_Canister_Impact_Randomized",
	take_crate = "BOSA_Materials_Wood_Impact_Springy",
}

local function soundOf(name: string)
	local brick = BRICK_SOUNDS[name] and Content.OneShotAudio.Get(BRICK_SOUNDS[name])
	return if brick then brick.sound else Content.Sound.Get(SOUNDS[name] or name)
end

-- Plays a sound that only the player of a character hears.
function Assets.soundFor(character, name: string, volume: number?, pitch: number?)
	local s = character.player and soundOf(name)
	if s then
		s:PlayForPlayer(character.player, volume or 1, pitch or 1)
	end
end

-- those of the train and of bosses, which are heard from farther away
local FAR = { brake = true, wreck = true, stomp = true, screech = true }
-- by player and sound: when it last played for them, so that a crowd at work doesn't pile up
local heardAt = {}

-- Plays a sound for the players close to a point, quieter the farther they are. The game itself plays
-- many sounds as loud everywhere.
local function playNear(name: string, s, at: Vector3, volume: number, pitch: number)
	local reach = if FAR[name] then Tuning.trainSoundUnits else Tuning.soundUnits
	local now = os.clock()
	for _, player in Game.Players() do
		local c = player.character
		local near = if c then 1 - c.position:Dist(at) / reach else 0
		if near <= 0 then
			continue
		end
		local k = `{player} {name}`
		if now - (heardAt[k] or 0) >= Tuning.soundGapSeconds then
			heardAt[k] = now
			s:PlayForPlayer(player, volume * near * near, pitch)
		end
	end
end

-- Plays a sound around a point, or for everyone without one.
function Assets.sound(name: string, at: Vector3?, volume: number?, pitch: number?)
	local s = soundOf(name)
	if not s then
		return
	elseif at then
		playNear(name, s, at, volume or 1, pitch or 1)
	else
		s:Play2D(volume or 1, pitch or 1)
	end
end

-- Two blows of a hammer on a rail and the wood under it.
function Assets.hammer(at: Vector3)
	Assets.sound("spike", at, 0.9, 1.1)
	Assets.sound("tie", at, 1, 0.8)
	task.delay(0.2, function()
		Assets.sound("spike_again", at, 0.8, 1.3)
	end)
end

-- The sound of picking something up, by what it is made of.
local function takeName(kind: string): string
	local name = "take_" .. (if string.sub(kind, 1, 6) == "crate_" then "crate" else kind)
	return if BRICK_SOUNDS[name] then name else "pickup"
end

function Assets.takeSound(kind: string, at: Vector3)
	Assets.sound(takeName(kind), at, 0.7, 1.15)
end

-- The same, only for the one who picked it up.
function Assets.takeSoundFor(character, kind: string)
	Assets.soundFor(character, takeName(kind), 0.7, 1.15)
end

return Assets
