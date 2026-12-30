--!strict
--[[
Railroad Rampage

MIT License

Copyright (c) 2026 Meshiest

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]]

local MOD = "railroad_rampage"

local function text(key: string, source: string)
	return NSLOCTEXT(MOD, key, source)
end

require("@lib_helpers/define/rules").define(MOD, "settings", require("./settings_rule") :: any)

for name, label in require("./prefabs") do
	Content.Prefab.Define(`{MOD}:prefabs/{name}`, {
		file = `assets/prefabs/{name}.brz`,
		displayName = text("prefab_" .. name, label),
		tab = text("tab", "Railroad Rampage"),
		section = text("section", "Pieces"),
		hideFromSpawnMenu = true,
	})
end

-- Gives some color slots of a weapon's model a color. A color's last two digits say how it
-- shines, so those stay.
local function paint(weapon: any, slots: { number }, color: string)
	local colors = weapon.meshColors
	for _, slot in slots do
		colors[slot] = color .. string.sub(colors[slot], 7)
	end
	weapon.meshColors = colors
end

-- The tools swing on the pickaxe's animations and raise Swing halfway through each swing;
-- the server finds what was hit from the player's aim. Players take no damage from them.

-- One version for each level of Sharper Tools. accent is the color slot of the model that shows
-- the level; the rest of the tool keeps its own colors.
local function tool(id: string, name: string, summary: string, base: string, accent: number)
	local pickupBase = string.gsub(base, "weapons", "pickups")
	Content.WeaponStateMachine.Define(`{MOD}:state_machines/{id}`, {
		equipDuration = 0.35,
		unequipDuration = 0.1,
		states = {
			{
				name = "Main",
				transitions = {
					{ target = "WindUp", conditions = { inputsPressed = { "PrimaryFire" } } },
				},
			},
			{
				name = "WindUp",
				playerAnimation = "base:anim_montages/weapons/melee/pickaxe/pickaxe_fig_swing",
				playerAnimationPlayRate = 1.3,
				allowSuspending = false,
				transitions = {
					{ target = "Swing", conditions = { time = { op = ">=", value = 0.25 } } },
				},
			},
			{
				name = "Swing",
				allowSuspending = false,
				behaviors = { { type = "TriggerEvent", eventName = "Swing" } },
				transitions = {
					{ target = "Main", conditions = { time = { op = ">=", value = 0.35 } } },
				},
			},
		},
	})
	for level, color in require("./tool_colors") do
		local weapon = Content.Weapon.Copy(base, `{MOD}:tools/{id}_{level}`, {
			displayName = text("tool_" .. id, name),
			summary = text(`tool_{id}_summary`, summary),
			stateMachine = `{MOD}:state_machines/{id}`,
			maxStackSize = 1,
			allowInteractWhileWielded = true,
			hideInCatalog = true,
		}) :: any
		paint(weapon, { accent }, color)
		-- what hangs on the wagon
		local pickup = Content.ItemPickup.Copy(pickupBase, `{MOD}:pickups/{id}_{level}`, {
			item = `{MOD}:tools/{id}_{level}`,
		}) :: any
		pickup.meshColors = table.clone(weapon.meshColors)
	end
end

tool("axe", "Axe", "Chops trees into wood. Hits enemies too.", "base:weapons/handaxe", 1)
tool("pickaxe", "Pickaxe", "Breaks rocks into ore. Hits enemies too.", "base:weapons/pickaxe", 2)

-- Makes a part of a minigun's definition use another kind of ammo.
local function useAmmo(part: any, ammo: string)
	for k, v in part do
		if type(v) == "table" then
			useAmmo(v, ammo)
		elseif v == "base:resources/ammo_medium" then
			part[k] = ammo
		end
	end
	return part
end

-- Makes a gun's states work with a magazine of another size than the game's own. One that is loaded
-- shot by shot gets a few at a time in a big magazine, so that doesn't take longer.
local function resize(states: any, old: number, new: number)
	local each = math.max(math.round(new / old), 1)
	for _, state in states do
		local single = false
		for _, behavior in state.behaviors or {} do
			for _, change in behavior.type == "Reload" and behavior.resourcesToChange or {} do
				single = change.amount == 1
				change.amount = if single then each else new
			end
		end
		for _, transition in state.transitions or {} do
			local conditions = transition.conditions
			for _, test in conditions and conditions.resources or {} do
				if test.usePlayerValue then
					test.value = if single and test.value == 1 then each else test.value
				elseif test.value == old then
					test.value = new
				elseif single and test.value == old - 1 then
					test.value = new - each
				end
			end
		end
	end
	return states
end

-- 1 while a player looks at where it can pick or improve its gun. The server sets it.
Content.WeaponResource.Define(`{MOD}:resources/at_guns`, {
	displayName = text("at_guns", "Looking at Guns"),
	playerHas = true,
	playerMax = 1,
	playerStarting = 0,
})

-- Makes a click there use it and not fire. The gun waits for the click to end.
local function letPick(states: any)
	local first = states[1]
	for _, state in states do
		-- also while loading shot by shot, which a click ends
		if
			state == first
			or state.name == "Empty"
			or state.name == "ReloadLoop"
			or state.name == "ReloadEnd"
		then
			table.insert(state.transitions, 1, {
				target = "Pick",
				conditions = {
					inputsPressed = { "PrimaryFire" },
					resources = {
						{
							resource = `{MOD}:resources/at_guns`,
							op = ">=",
							value = 1,
							usePlayerValue = true,
						},
					},
				},
			})
		end
	end
	table.insert(states, {
		name = "Pick",
		allowSuspending = false,
		behaviors = { { type = "TriggerEvent", eventName = "Pick" } },
		transitions = {
			{
				target = first.name,
				conditions = {
					inputsReleased = { "PrimaryFire" },
					time = { op = ">=", value = 0.3 },
				},
			},
		},
	})
end

-- how long before a gun can fire again a click counts, in steps of a tenth, and how soon after a shot, so
-- that a slow click isn't two
local EARLY, SOONEST = 4, 0.3
-- how long it takes to fire in the middle of loading shot by shot
local QUICK = 0.35

-- Makes the slow guns remember a click. The game's own only look at whether the trigger is held in the
-- moment they are ready, so a short click between two shots or while loading does nothing.
local function remember(states: any)
	local first = states[1]
	-- the ways to fire
	local shots: { any } = {}
	for _, transition in first.transitions do
		local conditions = transition.conditions
		if
			string.sub(transition.target, 1, 4) == "Fire"
			and transition.target ~= "FireNoAmmo"
			and table.find(conditions.inputsPressed or {}, "PrimaryFire")
		then
			table.insert(shots, transition)
		end
	end
	-- the game takes no table that is used in two places
	local function firing(seconds: number, pressed: boolean): { any }
		local list = {}
		for i, shot in shots do
			local resources = {}
			for j, test in shot.conditions.resources or {} do
				resources[j] = table.clone(test)
			end
			-- the last shot of a magazine is for one shot or less, so also for none
			local loaded = resources[1]
			if loaded and not loaded.usePlayerValue and string.find(loaded.op, "<", 1, true) then
				table.insert(resources, { resource = loaded.resource, op = ">", value = 0 })
			end
			list[i] = {
				target = shot.target,
				conditions = {
					inputsPressed = if pressed then { "PrimaryFire" } else nil,
					time = { op = ">=", value = seconds },
					resources = resources,
				},
			}
		end
		return list
	end
	local made = {}
	-- the name of a state that fires after a while
	local function soon(seconds: number): string
		local name = `Soon{math.round(seconds * 100)}`
		if not made[name] then
			made[name] = true
			local transitions = firing(seconds, false)
			table.insert(
				transitions,
				{ target = first.name, conditions = { time = { op = ">=", value = seconds } } }
			)
			table.insert(states, { name = name, transitions = transitions })
		end
		return name
	end
	for _, state in table.clone(states) do
		local transitions = state.transitions
		local ends = #transitions == 1 and transitions[1]
		local time = ends and ends.target == first.name and ends.conditions.time
		-- a magazine is in the gun a while before it can fire
		local loaded = nil
		for _, behavior in state.behaviors or {} do
			loaded = if behavior.type == "Reload" then behavior.reloadTime else loaded
		end
		if state.name == "ReloadStart" then
			-- with shots left there is no need to load first
			for _, transition in firing(0.1, true) do
				table.insert(transitions, transition)
			end
		elseif state.name == "ReloadEnd" then
			table.insert(
				transitions,
				{ target = soon(SOONEST), conditions = { inputsPressed = { "PrimaryFire" } } }
			)
		elseif state.name == "ReloadLoop" then
			for _, transition in transitions do
				if table.find(transition.conditions.inputsPressed or {}, "PrimaryFire") then
					transition.target = soon(QUICK)
				end
			end
		elseif
			time and (loaded or state.name == "Cooldown" or string.sub(state.name, 1, 4) == "Fire")
		then
			local cooling = state.name == "FireCooldown" or state.name == "Cooldown"
			local least = loaded or (if cooling then 0.1 else SOONEST)
			for i = 1, EARLY do
				local from = time.value - i / 10
				if from < least - 0.001 then
					break
				end
				table.insert(transitions, {
					target = soon(i / 10),
					conditions = {
						inputsPressed = { "PrimaryFire" },
						time = { op = ">=", value = from },
					},
				})
			end
		end
	end
end

-- Makes an empty gun reload by itself while its player has spare ammo, the way it does on Reload.
-- from is the state that has the Reload transitions.
local function reloadEmpty(state: any, from: any, ammo: string)
	local transitions = state.transitions
	local own = {}
	for _, transition in from.transitions do
		local conditions = transition.conditions
		if table.find(conditions.inputsPressed or {}, "Reload") then
			-- the game takes no table that is used in two places
			local resources: { any } = {
				{ resource = ammo, op = "==", value = 0 },
				{ resource = ammo, op = ">", value = 0, usePlayerValue = true },
			}
			for _, test in conditions.resources or {} do
				table.insert(resources, table.clone(test))
			end
			table.insert(
				own,
				{ target = transition.target, conditions = { resources = resources } }
			)
		end
	end
	for i, transition in own do
		table.insert(transitions, i, transition)
	end
end

-- The guns that players pick from, each in every rarity.
local guns = require("./guns")
for i, gun in guns.GUNS do
	for level, rarity in guns.RARITIES do
		local ammo, shots = guns.ammoOf(gun, level), guns.shots(gun, rarity)
		if gun.reserve then
			local reserve = math.round(gun.reserve * rarity.magazine)
			Content.WeaponResource.Define(ammo, {
				displayName = text(`gun_ammo_{i}`, `{gun.name} Ammo`),
				hudIcon = "base:textures/weapons/shared/resources/textures/icon_ammo_medium",
				playerHas = true,
				playerMax = reserve,
				playerStarting = reserve,
			})
		end
		local machine = `{MOD}:state_machines/gun_{i}_{level}`
		local copy = Content.WeaponStateMachine.Copy(
			`base:state_machines/{gun.machine or gun.base}`,
			machine,
			{}
		) :: any
		local resources, states = copy.resources, copy.states
		if gun.magazine then
			resources[1].max, resources[1].starting = shots, shots
			resize(states, gun.magazine, shots)
		end
		if gun.reserve then
			useAmmo(resources, ammo)
			useAmmo(states, ammo)
		end
		remember(states)
		for _, state in states do
			-- some guns wait in a state of its own while they are empty, or while an empty one's trigger
			-- is held
			if state == states[1] or state.name == "Empty" then
				reloadEmpty(state, state, resources[1].resource)
			elseif state.name == "FireNoAmmo" or string.lower(state.name) == "dryfire" then
				reloadEmpty(state, states[1], resources[1].resource)
			end
		end
		letPick(states)
		copy.resources, copy.states = resources, states
		local weapon =
			Content.Weapon.Copy("base:weapons/" .. gun.base, `{MOD}:tools/gun_{i}_{level}`, {
				displayName = text(`gun_{i}_{level}`, `{rarity.name} {gun.name}`),
				stateMachine = machine,
				maxStackSize = 1,
				allowInteractWhileWielded = true,
				hideInCatalog = true,
			}) :: any
		paint(weapon, gun.accents, rarity.color)
		if gun.projectile then
			weapon.defaultProjectile = gun.projectile
		end
		if gun.reserve then
			weapon.ammoCounters = useAmmo(weapon.ammoCounters, ammo)
		end
	end
end

-- The minigun of the minigun wagon. It fires its own kind of ammo, which the server keeps the same as
-- the train's.
Content.WeaponResource.Define(`{MOD}:resources/train_ammo`, {
	displayName = text("train_ammo", "Train Ammo"),
	hudIcon = "base:textures/weapons/shared/resources/textures/icon_ammo_medium",
	playerHas = true,
	playerMax = 9999,
	playerStarting = 0,
})

local spinning = Content.WeaponStateMachine.Copy(
	"base:state_machines/minigun",
	`{MOD}:state_machines/wagon_minigun`,
	{}
) :: any
spinning.resources = useAmmo(spinning.resources, `{MOD}:resources/train_ammo`)
spinning.states = useAmmo(spinning.states, `{MOD}:resources/train_ammo`)
Content.Weapon.Copy("base:weapons/minigun", `{MOD}:tools/wagon_minigun`, {
	displayName = text("wagon_minigun", "Wagon Minigun"),
	summary = text("wagon_minigun_summary", "Fires the train's ammo."),
	stateMachine = `{MOD}:state_machines/wagon_minigun`,
	ammoCounters = {
		{
			widgetType = "base:widgets/in_game/hud/arena_ammo_counter",
			resource = `{MOD}:resources/train_ammo`,
			usePlayerResource = true,
		},
	},
	maxStackSize = 1,
	allowInteractWhileWielded = true,
	hideInCatalog = true,
})

-- Every player's claws, which build bridges: the server finds where from the player's aim.
Content.WeaponStateMachine.Define(`{MOD}:state_machines/claws`, {
	equipDuration = 0.33,
	playerEquipAnimation = "base:anim_montages/weapons/melee/knife/equips/knife_fig_equip",
	playerUnequipAnimation = "base:anim_montages/weapons/melee/knife/equips/knife_fig_unequip",
	states = {
		{
			name = "Main",
			transitions = {
				{ target = "Build", conditions = { inputsPressed = { "PrimaryFire" } } },
			},
		},
		{
			name = "Build",
			playerAnimation = "base:anim_montages/weapons/melee/claws/fig_claws_slash_right",
			allowSuspending = false,
			behaviors = { { type = "TriggerEvent", eventName = "Build" } },
			transitions = {
				{ target = "Main", conditions = { time = { op = ">=", value = 0.8 } } },
			},
		},
	},
})
Content.Weapon.Copy("base:weapons/claws", `{MOD}:tools/claws`, {
	displayName = text("claws", "Bridge Claws"),
	summary = text(
		"claws_summary",
		"Click to build a bridge for 1 wood or 1 ore. Look up or down for a ramp."
	),
	stateMachine = `{MOD}:state_machines/claws`,
	-- as many as the player can build
	maxStackSize = 99,
	allowInteractWhileWielded = true,
	hideInCatalog = true,
})

-- What a player who carries a wagon holds. A click adds the wagon to the train, and a right click sets
-- it down.
local function holdState(name: string, animation: string?, seconds: number?): any
	return {
		name = name,
		playerAnimation = animation,
		allowSuspending = false,
		behaviors = { { type = "TriggerEvent", eventName = name } },
		transitions = {
			{ target = "Main", conditions = { time = { op = ">=", value = seconds or 0.5 } } },
		},
	}
end
Content.WeaponStateMachine.Define(`{MOD}:state_machines/hold`, {
	equipDuration = 0.33,
	playerEquipAnimation = "base:anim_montages/weapons/melee/knife/equips/knife_fig_equip",
	playerUnequipAnimation = "base:anim_montages/weapons/melee/knife/equips/knife_fig_unequip",
	states = {
		-- the click that picked it up isn't one for it
		{
			name = "Start",
			transitions = {
				{
					target = "Main",
					conditions = { inputsReleased = { "PrimaryFire", "SecondaryFire" } },
				},
			},
		},
		{
			name = "Main",
			transitions = {
				{ target = "PlaceWagon", conditions = { inputsPressed = { "PrimaryFire" } } },
				{ target = "DropWagon", conditions = { inputsPressed = { "SecondaryFire" } } },
			},
		},
		holdState("PlaceWagon", "base:anim_montages/weapons/melee/claws/fig_claws_slash_right"),
		holdState("DropWagon", "base:anim_montages/weapons/stick_grenade/fig_item_throw"),
	},
})
Content.Weapon.Copy("base:weapons/claws", `{MOD}:tools/hold`, {
	displayName = text("hold", "Place Wagon"),
	summary = text(
		"hold_summary",
		"Click a wagon to add this one behind it. Right click to set it down."
	),
	stateMachine = `{MOD}:state_machines/hold`,
	maxStackSize = 1,
	allowInteractWhileWielded = true,
	hideInCatalog = true,
})

-- The potion that players vote on new wagons with. A click goes to the next wagon, and a right click
-- votes for the one it shows.
Content.WeaponStateMachine.Define(`{MOD}:state_machines/vote`, {
	equipDuration = 0.25,
	equipSound = "base:sounds/weapons/health_potion/potion_equip",
	playerEquipAnimation = "base:anim_montages/weapons/shared/default_item_wield",
	playerUnequipAnimation = "base:anim_montages/weapons/shared/default_item_unwield",
	states = {
		{
			name = "Main",
			transitions = {
				{ target = "NextWagon", conditions = { inputsPressed = { "PrimaryFire" } } },
				{ target = "PickWagon", conditions = { inputsPressed = { "SecondaryFire" } } },
			},
		},
		holdState("NextWagon", nil, 0.25),
		holdState("PickWagon", nil, 0.5),
	},
})
Content.Weapon.Copy("base:weapons/health_potion", `{MOD}:tools/vote`, {
	displayName = text("vote", "Wagon Vote"),
	summary = text(
		"vote_summary",
		"Click to see the next wagon. Right click to vote for the one you see."
	),
	stateMachine = `{MOD}:state_machines/vote`,
	maxStackSize = 1,
	allowInteractWhileWielded = true,
	hideInCatalog = true,
	-- the liquid is the first and the third
	meshColors = { "7a3fd1", "ffffff", "7a3fd1" },
})

-- First aid from a Medicine wagon. A click uses it, and the server takes it away.
Content.WeaponStateMachine.Define(`{MOD}:state_machines/kit`, {
	equipDuration = 0.25,
	equipSound = "base:sounds/weapons/health_potion/potion_equip",
	playerEquipAnimation = "base:anim_montages/weapons/shared/default_item_wield",
	playerUnequipAnimation = "base:anim_montages/weapons/shared/default_item_unwield",
	states = {
		{
			name = "Main",
			transitions = {
				{ target = "UseKit", conditions = { inputsPressed = { "PrimaryFire" } } },
			},
		},
		holdState("UseKit", "base:anim_montages/weapons/healing/health_potion/potion_fig_drink", 1),
	},
})
Content.Weapon.Copy("base:weapons/health_potion", `{MOD}:tools/kit`, {
	displayName = text("kit", "First Aid"),
	summary = text("kit_summary", "Click to get half your health back."),
	stateMachine = `{MOD}:state_machines/kit`,
	maxStackSize = 10,
	allowInteractWhileWielded = true,
	hideInCatalog = true,
	meshColors = { "d0262b", "ffffff", "d0262b" },
})

-- The potion that players vote to end a train stop with. Either click votes.
Content.WeaponStateMachine.Define(`{MOD}:state_machines/skip`, {
	equipDuration = 0.25,
	equipSound = "base:sounds/weapons/health_potion/potion_equip",
	playerEquipAnimation = "base:anim_montages/weapons/shared/default_item_wield",
	playerUnequipAnimation = "base:anim_montages/weapons/shared/default_item_unwield",
	states = {
		{
			name = "Main",
			transitions = {
				{ target = "SkipStop", conditions = { inputsPressed = { "PrimaryFire" } } },
				{ target = "SkipStop", conditions = { inputsPressed = { "SecondaryFire" } } },
			},
		},
		holdState("SkipStop", nil, 0.5),
	},
})
Content.Weapon.Copy("base:weapons/health_potion", `{MOD}:tools/skip`, {
	displayName = text("skip", "Skip Stop"),
	summary = text("skip_summary", "Click to vote for the train to go on."),
	stateMachine = `{MOD}:state_machines/skip`,
	maxStackSize = 1,
	allowInteractWhileWielded = true,
	hideInCatalog = true,
	meshColors = { "35c24a", "ffffff", "35c24a" },
})

-- 1 while a click lays the next piece of track. The server sets it.
Content.WeaponResource.Define(`{MOD}:resources/at_track`, {
	displayName = text("at_track", "Looking at Track"),
	playerHas = true,
	playerMax = 1,
	playerStarting = 0,
})

-- What players carry is in their hands as spears. A click throws one, and a right click puts one into a
-- wagon. With track in hand at the end of the track, a click lays the next piece.
local function defineSpear(name: string, lays: boolean)
	local clicks: any = {
		{ target = "Raise", conditions = { inputsPressed = { "PrimaryFire" } } },
		{ target = "Load", conditions = { inputsPressed = { "SecondaryFire" } } },
	}
	if lays then
		table.insert(clicks, 1, {
			target = "Lay",
			conditions = {
				inputsPressed = { "PrimaryFire" },
				resources = {
					{
						resource = `{MOD}:resources/at_track`,
						op = ">=",
						value = 1,
						usePlayerValue = true,
					},
				},
			},
		})
	end
	local states: any = {
		{ name = "Main", transitions = clicks },
		{
			name = "Load",
			allowSuspending = false,
			behaviors = { { type = "TriggerEvent", eventName = "Load" } },
			transitions = {
				{ target = "Main", conditions = { time = { op = ">=", value = 0.2 } } },
			},
		},
		{
			name = "Raise",
			playerAnimation = "base:anim_montages/weapons/stick_grenade/fig_item_throw_wind_up",
			allowSuspending = false,
			transitions = {
				{ target = "Throw", conditions = { time = { op = ">=", value = 0.2 } } },
			},
		},
		{
			name = "Throw",
			playerAnimation = "base:anim_montages/weapons/stick_grenade/fig_item_throw",
			weaponSound = "base:sounds/weapons/explosives/stick_grenade/stick_grenade_throw",
			allowSuspending = false,
			behaviors = { { type = "FireProjectile" } },
			transitions = {
				{ target = "Main", conditions = { time = { op = ">=", value = 0.5 } } },
			},
		},
	}
	if lays then
		table.insert(states, {
			name = "Lay",
			allowSuspending = false,
			behaviors = { { type = "TriggerEvent", eventName = "Lay" } },
			-- one piece for each click, and no throw right after
			transitions = {
				{
					target = "Main",
					conditions = {
						inputsReleased = { "PrimaryFire" },
						time = { op = ">=", value = 0.3 },
					},
				},
			},
		})
	end
	Content.WeaponStateMachine.Define(`{MOD}:state_machines/{name}`, {
		equipDuration = 0.4,
		playerEquipAnimation = "base:anim_montages/weapons/melee/spear/fig_spear_equip",
		unequipDuration = 0.1,
		states = states,
	})
end
defineSpear("spear", false)
defineSpear("track", true)

-- Dust and a thud. The game's own impacts push what is near, and would send the load flying.
Content.Explosion.Define(`{MOD}:explosions/spear`, {
	particleEffect = "base:particles/weapons/shared/bullet_impact_generic",
	soundEffect = "base:sounds/weapons/shared/impact/sharp/heavy/impact_sharp_heavy_ground",
	enableRadialDamage = false,
})

for _, spear in require("./spears") do
	local colors = {
		spear.color .. "7f",
		spear.head .. "66",
		spear.color .. "7f",
		spear.head .. "66",
	}
	for level, speed in require("./throw_speeds") do
		Content.Projectile.Define(`{MOD}:projectiles/{spear.kind}_{level}`, {
			displayName = text("spear_" .. spear.kind, spear.name),
			hideInCatalog = true,
			speed = speed,
			maxSpeed = 2000,
			gravityScale = 2.2,
			rotationFollowsVelocity = true,
			collisionRadius = 10,
			lifetime = 8,
			-- each game flies it by itself, so it is smooth and ends where the player sees it land
			replicationMode = "AcceleratedPredictedRPC",
			impactExplosion = `{MOD}:explosions/spear`,
			directHitExplosion = `{MOD}:explosions/spear`,
			explodeOnDirectHit = true,
			explodeOnSlide = true,
			directDamageType = "base:damage_types/spear",
			directDamage = 0,
			showHitmarker = false,
			staticMesh = "base:static_meshes/weapons/melee/spear/spear_pickup",
			meshRotation = { pitch = -90, yaw = 0, roll = 0 },
			meshColors = table.clone(colors),
		})
		Content.Weapon.Copy("base:weapons/spear", `{MOD}:tools/spear_{spear.kind}_{level}`, {
			displayName = text("spear_" .. spear.kind, spear.name),
			summary = if spear.kind == "track"
				then text(
					"track_summary",
					"At the end of the track, look where the next piece should go and click to lay it. Anywhere else, click to throw some. Right click to put one into the wagon you look at, or all of them on the ground."
				)
				else text(
					"spear_summary",
					"Click to throw some to a player, the train, or the ground. Right click to put one into the wagon you look at, or all of them on the ground."
				),
			stateMachine = if spear.kind == "track"
				then `{MOD}:state_machines/track`
				else `{MOD}:state_machines/spear`,
			defaultProjectile = `{MOD}:projectiles/{spear.kind}_{level}`,
			maxStackSize = 99,
			allowInteractWhileWielded = true,
			hideInCatalog = true,
			meshColors = table.clone(colors),
		})
	end
end

-- Pipe bombs: hold a click to wind up, and let go to throw. The server takes the bomb from the pack and
-- does the blast, so the item doesn't remove itself and the projectile ends without a bang.
Content.WeaponStateMachine.Define(`{MOD}:state_machines/bomb`, {
	equipDuration = 0.25,
	equipSound = "base:sounds/weapons/explosives/stick_grenade/stick_grenade_equip",
	playerEquipAnimation = "base:anim_montages/weapons/shared/default_item_wield",
	playerUnequipAnimation = "base:anim_montages/weapons/shared/default_item_unwield",
	states = {
		{
			name = "Main",
			weaponAnimation = "base:anim_montages/weapons/stick_grenade/stick_grenade_idle",
			transitions = {
				{ target = "WindUp", conditions = { inputsPressed = { "PrimaryFire" } } },
				{ target = "WindUpDecoy", conditions = { inputsPressed = { "SecondaryFire" } } },
			},
		},
		{
			name = "WindUpDecoy",
			playerAnimation = "base:anim_montages/weapons/stick_grenade/fig_item_throw_wind_up",
			weaponSound = "base:sounds/weapons/explosives/stick_grenade/stick_grenade_raise",
			allowSuspending = false,
			transitions = {
				{ target = "ThrowDecoy", conditions = { time = { op = ">=", value = 0.23 } } },
			},
		},
		{
			name = "ThrowDecoy",
			weaponAnimation = "base:anim_montages/weapons/stick_grenade/stick_grenade_hide",
			playerAnimation = "base:anim_montages/weapons/stick_grenade/fig_item_throw",
			weaponSound = "base:sounds/weapons/explosives/stick_grenade/stick_grenade_throw",
			allowSuspending = false,
			behaviors = { { type = "FireProjectile", useSecondaryProjectile = true } },
			transitions = {
				{ target = "Main", conditions = { time = { op = ">=", value = 0.6 } } },
			},
		},
		{
			name = "WindUp",
			playerAnimation = "base:anim_montages/weapons/stick_grenade/fig_item_throw_wind_up",
			weaponSound = "base:sounds/weapons/explosives/stick_grenade/stick_grenade_raise",
			allowSuspending = false,
			transitions = {
				{ target = "Ready", conditions = { time = { op = ">=", value = 0.23 } } },
			},
		},
		{
			name = "Ready",
			playerAnimation = "base:anim_montages/weapons/stick_grenade/fig_item_throw_wait",
			allowSuspending = false,
			transitions = {
				{ target = "Throw", conditions = { inputsReleased = { "PrimaryFire" } } },
			},
		},
		{
			name = "Throw",
			weaponAnimation = "base:anim_montages/weapons/stick_grenade/stick_grenade_hide",
			playerAnimation = "base:anim_montages/weapons/stick_grenade/fig_item_throw",
			weaponSound = "base:sounds/weapons/explosives/stick_grenade/stick_grenade_throw",
			allowSuspending = false,
			behaviors = { { type = "FireProjectile" } },
			transitions = {
				{ target = "Main", conditions = { time = { op = ">=", value = 0.6 } } },
			},
		},
	},
})
Content.Explosion.Define(`{MOD}:explosions/none`, { enableRadialDamage = false })
-- what an axe or a pickaxe does where it hits a tree or rock, which already have sounds
Content.Explosion.Define(`{MOD}:explosions/chip`, {
	particleEffect = "base:particles/weapons/shared/bullet_impact_generic",
	enableRadialDamage = false,
})
-- no radial damage, which also pushes: it would send the loot flying
Content.Explosion.Define(`{MOD}:explosions/bomb`, {
	particleEffect = "base:particles/weapons/stick_grenade/stick_grenade_explosion",
	soundEffect = "base:sounds/explosions/default_explosion",
	enableRadialDamage = false,
})
-- what the lightning of the Tesla wagon does where it hits: only to look at
Content.Explosion.Copy("base:explosions/plasma_pistol", `{MOD}:explosions/zap`, {
	enableRadialDamage = false,
})
-- Where the turret fires, and where its shell hits: also only to look at. Each has a small effect, since a
-- turret fires all the time and the smoke of whole rockets makes players' games lag.
Content.Explosion.Copy("base:explosions/bazooka", `{MOD}:explosions/flash`, {
	particleEffect = "base:particles/weapons/shared/bullet_impact_heavy",
	enableRadialDamage = false,
})
Content.Explosion.Define(`{MOD}:explosions/shell`, {
	particleEffect = "base:particles/weapons/sniper/sniper_explosion",
	enableRadialDamage = false,
})
Content.Projectile.Copy("base:projectiles/bazooka", `{MOD}:projectiles/shell`, {
	hideInCatalog = true,
	speed = 6000,
	maxSpeed = 6000,
	directDamage = 0,
	headshotDamage = 0,
	lifetime = 0.5,
	attachedSounds = {},
	trailParticles = "base:particles/weapons/shared/bullet_tracer",
	bounceExplosion = `{MOD}:explosions/shell`,
	impactExplosion = `{MOD}:explosions/shell`,
	directHitExplosion = `{MOD}:explosions/shell`,
	timeoutExplosion = `{MOD}:explosions/none`,
})
-- What drones shoot and drop, and the rockets from the rim. The server does the harm, so that nothing
-- pushes the train.
Content.Explosion.Copy("base:explosions/plasma_pistol", `{MOD}:explosions/drone_shot`, {
	enableRadialDamage = false,
})
Content.Projectile.Copy("base:projectiles/plasma_pistol", `{MOD}:projectiles/drone_shot`, {
	hideInCatalog = true,
	directDamage = 0,
	headshotDamage = 0,
	bounceExplosion = `{MOD}:explosions/drone_shot`,
	impactExplosion = `{MOD}:explosions/drone_shot`,
	directHitExplosion = `{MOD}:explosions/drone_shot`,
	headshotExplosion = `{MOD}:explosions/drone_shot`,
	timeoutExplosion = `{MOD}:explosions/drone_shot`,
})
-- What the Plasma SMG shoots: only what it hits gets hurt, and nothing gets pushed.
Content.Projectile.Copy("base:projectiles/plasma_smg", `{MOD}:projectiles/plasma_smg`, {
	hideInCatalog = true,
	bounceExplosion = `{MOD}:explosions/drone_shot`,
	impactExplosion = `{MOD}:explosions/drone_shot`,
	directHitExplosion = `{MOD}:explosions/drone_shot`,
	headshotExplosion = `{MOD}:explosions/drone_shot`,
	timeoutExplosion = `{MOD}:explosions/drone_shot`,
})
-- what the Rim Crawler shoots
Content.Projectile.Copy("base:projectiles/plasma_pistol", `{MOD}:projectiles/crawler_shot`, {
	hideInCatalog = true,
	directDamage = 0,
	headshotDamage = 0,
	gravityScale = 0,
	bounceExplosion = `{MOD}:explosions/drone_shot`,
	impactExplosion = `{MOD}:explosions/drone_shot`,
	directHitExplosion = `{MOD}:explosions/drone_shot`,
	headshotExplosion = `{MOD}:explosions/drone_shot`,
	timeoutExplosion = `{MOD}:explosions/drone_shot`,
})
for _, p in { { "drone_bomb", "impact_grenade" }, { "rocket", "rocket_launcher" } } do
	Content.Projectile.Copy("base:projectiles/" .. p[2], `{MOD}:projectiles/{p[1]}`, {
		hideInCatalog = true,
		directDamage = 0,
		headshotDamage = 0,
		bounceExplosion = `{MOD}:explosions/spear`,
		impactExplosion = `{MOD}:explosions/spear`,
		directHitExplosion = `{MOD}:explosions/spear`,
		headshotExplosion = `{MOD}:explosions/spear`,
		timeoutExplosion = `{MOD}:explosions/spear`,
	})
end
-- what a harpooner throws
Content.Projectile.Define(`{MOD}:projectiles/harpoon`, {
	displayName = text("harpoon", "Harpoon"),
	hideInCatalog = true,
	speed = 2600,
	maxSpeed = 2600,
	gravityScale = 0,
	rotationFollowsVelocity = true,
	lifetime = 0.3,
	impactExplosion = `{MOD}:explosions/spear`,
	directHitExplosion = `{MOD}:explosions/spear`,
	explodeOnDirectHit = true,
	directDamageType = "base:damage_types/spear",
	directDamage = 0,
	showHitmarker = false,
	staticMesh = "base:static_meshes/weapons/melee/spear/spear_pickup",
	meshRotation = { pitch = -90, yaw = 0, roll = 0 },
	meshColors = { "6b4a2a7f", "c8ccd266", "6b4a2a7f", "c8ccd266" },
})
for level, color in require("./bomb_colors") do
	-- a decoy flies the same way, blinks blue, and lies there longer
	Content.Projectile.Copy("base:projectiles/pipe_bomb", `{MOD}:projectiles/decoy_{level}`, {
		hideInCatalog = true,
		lifetime = 9,
		impactExplosion = `{MOD}:explosions/none`,
		timeoutExplosion = `{MOD}:explosions/none`,
		meshColors = {
			"ffffff66",
			"2f7dff66",
			color .. "a1",
			"00c8ff",
			"ffffff",
			"ffffff",
			"ffffff",
			"ffffff",
		},
	})
	Content.Projectile.Copy("base:projectiles/pipe_bomb", `{MOD}:projectiles/bomb_{level}`, {
		hideInCatalog = true,
		impactExplosion = `{MOD}:explosions/none`,
		timeoutExplosion = `{MOD}:explosions/none`,
		meshColors = {
			"9d9d9d66",
			"41414166",
			color .. "a1",
			"ff002f",
			"ffffff",
			"ffffff",
			"ffffff",
			"ffffff",
		},
	})
	local colors = { "a7a7a766", "3a3a3a66", color .. "a1", "ff0015" }
	Content.Weapon.Copy("base:weapons/pipe_bomb", `{MOD}:tools/bomb_{level}`, {
		summary = text(
			"bomb_summary",
			"Breaks trees and rocks. Hold a click, and let go to throw. Right click to throw it as a "
				.. "decoy that draws enemies before it blows up."
		),
		stateMachine = `{MOD}:state_machines/bomb`,
		defaultProjectile = `{MOD}:projectiles/bomb_{level}`,
		secondaryProjectile = `{MOD}:projectiles/decoy_{level}`,
		maxStackSize = 99,
		allowInteractWhileWielded = true,
		hideInCatalog = true,
		meshColors = table.clone(colors),
	})
	Content.ItemPickup.Copy("base:pickups/pipe_bomb", `{MOD}:pickups/bomb_{level}`, {
		item = `{MOD}:tools/bomb_{level}`,
		meshColors = table.clone(colors),
	})
end

Content.BotAI.Define(`{MOD}:bot_ai/mob`, {
	displayName = text("bot_ai_mob", "Railroad Rampage Mob"),
	hideInCatalog = true,
	thinkInterval = 0.25,
	interactable = false,
})

Content.ChatCommand.Define(`{MOD}:commands/rampage`, {
	name = "rampage",
	description = text("command_rampage", "Railroad Rampage: /rampage start, stop, or help."),
	rawArgs = true,
})

-- The canyons runs are made for. Worlds pick them under "Set From Mod" in Terrain Settings.
do
	local biomes = {}
	for name, label in
		{
			forest_canyon = "Forest Canyon",
			desert_canyon = "Desert Canyon",
			snow_canyon = "Snow Canyon",
			ash_canyon = "Ash Canyon",
			jungle_canyon = "Jungle Canyon",
			autumn_canyon = "Autumn Canyon",
			savanna_canyon = "Savanna Canyon",
			crystal_canyon = "Crystal Canyon",
			swamp_canyon = "Swamp Canyon",
			blossom_canyon = "Blossom Canyon",
			oasis_canyon = "Oasis Canyon",
		}
	do
		local id = `{MOD}:terrain/{name}`
		Content.TerrainBiome.Define(id, {
			file = `assets/terrain/biomes/{name}.luau`,
			displayName = text("biome_" .. name, label),
		})
		table.insert(biomes, id)
	end
	Content.TerrainWorldScript.Define(`{MOD}:terrain/world`, {
		file = "assets/terrain/world.luau",
		displayName = text("terrain_world", "Railroad Canyons"),
	})
	Content.TerrainWorldgenSet.Define(`{MOD}:terrain/canyons`, {
		displayName = text("terrain", "Railroad Canyons"),
		description = text("terrain_summary", "Winding canyons for Railroad Rampage runs."),
		worldScript = `{MOD}:terrain/world`,
		biomes = biomes,
	})
end
