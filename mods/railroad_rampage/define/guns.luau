--!strict
-- The guns and their rarities. A run starts with the first gun, and blueprints unlock the others for
-- everyone. Each player raises the rarity of its own guns.
--
-- accents are the color slots of the gun's model that get the color of the rarity. ammo is what it
-- fires, and reserve how much of that a player has, for a gun with ammo of its own. magazine is how many
-- shots the game's own version holds, or nil for one that fires its whole reserve. A gun's perSecond is
-- how much that version does in a second, with its reloads, and a rarity's is how much any gun of it does.
-- Its boost is how many times as much it does as the others of its rarity, or nil for as much. Its cost
-- is how many times as much each of its upgrades costs. A rarity's magazine is how many times as many
-- shots its guns hold, and damage is how much stronger the team's bombs and tools are for it.

export type Gun = {
	base: string,
	name: string,
	accents: { number },
	cost: number,
	perSecond: number,
	boost: number?,
	magazine: number?,
	-- the name of its state machine, when that isn't base
	machine: string?,
	-- what it fires in place of the game's own projectile
	projectile: string?,
	ammo: string,
	reserve: number?,
}
export type Rarity = {
	name: string,
	color: string,
	perSecond: number,
	magazine: number,
	damage: number,
}

local GUNS: { Gun } = {
	{
		base = "revolver",
		name = "Revolver",
		accents = { 4, 6, 7 },
		cost = 1,
		perSecond = 52,
		magazine = 6,
		ammo = "base:resources/ammo_magnum",
	},
	{
		base = "submachine_gun",
		name = "Submachine Gun",
		accents = { 2 },
		cost = 1.2,
		perSecond = 105,
		magazine = 36,
		ammo = "base:resources/ammo_light",
	},
	{
		base = "lever_action_rifle",
		name = "Lever-Action Rifle",
		accents = { 3 },
		cost = 1.2,
		perSecond = 27,
		magazine = 10,
		ammo = "base:resources/ammo_magnum",
	},
	{
		base = "pump_shotgun",
		name = "Pump Shotgun",
		accents = { 3, 4 },
		cost = 1.3,
		perSecond = 62,
		magazine = 6,
		ammo = "base:resources/ammo_shotgun",
	},
	{
		base = "classic_assault_rifle",
		name = "Assault Rifle",
		accents = { 3 },
		cost = 1.5,
		perSecond = 106,
		magazine = 30,
		ammo = "base:resources/ammo_medium",
	},
	{
		base = "light_machine_gun",
		name = "Machine Gun",
		accents = { 3, 4, 6 },
		cost = 2,
		perSecond = 146,
		magazine = 100,
		ammo = "railroad_rampage:resources/machine_gun_ammo",
		reserve = 120,
	},
	{
		base = "pulse_carbine",
		name = "Pulse Carbine",
		accents = { 4, 5 },
		cost = 1.7,
		perSecond = 125,
		magazine = 45,
		ammo = "base:resources/ammo_pulse",
	},
	{
		base = "typewriter_smg",
		name = "Typewriter SMG",
		accents = { 2 },
		cost = 1.3,
		perSecond = 102,
		boost = 1.2,
		magazine = 50,
		ammo = "base:resources/ammo_light",
	},
	{
		base = "bolt_action_rifle",
		name = "Bolt-Action Rifle",
		accents = { 3, 6 },
		cost = 1.3,
		perSecond = 37,
		magazine = 5,
		ammo = "base:resources/ammo_heavy",
	},
	{
		base = "auto_shotgun",
		name = "Auto Shotgun",
		accents = { 2 },
		cost = 1.7,
		perSecond = 300,
		magazine = 24,
		ammo = "base:resources/ammo_shotgun",
	},
	{
		base = "plasma_smg",
		name = "Plasma SMG",
		accents = { 4, 5 },
		cost = 1.6,
		perSecond = 90,
		boost = 1.2,
		magazine = 25,
		projectile = "railroad_rampage:projectiles/plasma_smg",
		ammo = "base:resources/ammo_plasma",
	},
	{
		base = "service_rifle",
		machine = "service_r_ifle",
		name = "Service Rifle",
		accents = { 2 },
		cost = 1.4,
		perSecond = 88,
		magazine = 25,
		ammo = "base:resources/ammo_medium",
	},
}

local RARITIES: { Rarity } = {
	{ name = "Common", color = "F4F4F4", perSecond = 52, magazine = 1, damage = 1 },
	{ name = "Uncommon", color = "35C24A", perSecond = 112, magazine = 1.2, damage = 1.3 },
	{ name = "Rare", color = "2478FF", perSecond = 180, magazine = 1.4, damage = 1.7 },
	{ name = "Epic", color = "A23BE0", perSecond = 336, magazine = 1.6, damage = 2.3 },
	{ name = "Legendary", color = "FFB300", perSecond = 438, magazine = 1.8, damage = 3.5 },
	{ name = "Mythic", color = "FF2424", perSecond = 1100, magazine = 2, damage = 5.5 },
}

-- How many shots a gun of a rarity holds.
local function shots(gun: Gun, rarity: Rarity): number
	return math.round((gun.magazine or gun.reserve or 0) * rarity.magazine)
end

-- The ammo that a gun fires at a level. A gun with ammo of its own has more of it at higher levels.
local function ammoOf(gun: Gun, level: number): string
	return if gun.reserve then `{gun.ammo}_{level}` else gun.ammo
end

return { GUNS = GUNS, RARITIES = RARITIES, shots = shots, ammoOf = ammoOf }
