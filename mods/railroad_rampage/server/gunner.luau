--!nonstrict
-- The minigun wagon: the player in its seat gets its minigun, which fires the train's ammo.

local Tuning = require("./tuning")
local Assets = require("./assets")
local Carry = require("./carry")
local State = require("./state")
local Train = require("./train")

local Gunner = {}

-- by wagon: { character, shots }, where shots is how many the minigun had left
local gunners = {}

-- How much of the train's ammo a shot takes.
function Gunner.cost(w): number
	return Tuning.gunnerAmmo[w.load.level + 1]
end

-- How many shots of a wagon an amount of ammo is good for.
function Gunner.shots(w, ammo: number): number
	-- shares such as 0.8 don't add up to exactly what they should
	return math.floor(ammo / Gunner.cost(w) + 0.001)
end

-- Whether someone sits in the seat of a wagon.
function Gunner.busy(w): boolean
	return gunners[w] ~= nil
end

-- How much more a shot does than one of the game's own minigun, or nil for other weapons.
function Gunner.power(weaponType, character): number?
	if weaponType ~= Assets.minigun then
		return nil
	end
	for w, g in gunners do
		if g.character == character then
			local least = State.firepower(State.who(character)) * Tuning.gunnerOverGun
			return math.max(
				Tuning.gunnerDamage[(w.load.damage or 0) + 1],
				least / Tuning.gunnerPerSecond
			)
		end
	end
	return Tuning.gunnerDamage[1]
end

-- How much of a player's hits on a boss count in a second: what its own gun does, and more of it in the
-- seat of a minigun.
function Gunner.share(character): number
	local own = State.firepower(State.who(character))
	for _, g in gunners do
		if g.character == character then
			return own * Tuning.gunnerBoss
		end
	end
	return own
end

local function sitter(w)
	local c = w.grid.alive and w.seat and w.seat.sittingCharacter
	return if c and c.alive and not c.dead then c else nil
end

local function leave(w)
	local c = gunners[w].character
	gunners[w] = nil
	if c.alive and not c.dead then
		Carry.mount(c, nil)
	end
end

-- Hands out and takes back the miniguns, and takes what they fired from the train's ammo. Call it
-- every tick.
function Gunner.step()
	local store = Train.store()
	for w, g in table.clone(gunners) do
		if sitter(w) ~= g.character then
			leave(w)
		end
	end
	for _, w in Train.wagons() do
		if w.kind ~= "minigun" or w.coming then
			continue
		end
		local c = sitter(w)
		if not c then
			continue
		end
		local g = gunners[w]
		if not g then
			g = { character = c, shots = 0 }
			gunners[w] = g
			c:SetResource(Assets.trainAmmo, 0)
			Carry.mount(c, Assets.minigun)
		end
		local left = c:GetResource(Assets.trainAmmo)
		store.ammo = math.max(store.ammo - math.max(g.shots - left, 0) * Gunner.cost(w), 0)
		g.shots = math.min(Gunner.shots(w, store.ammo), Tuning.gunnerMostShots)
		if g.shots ~= left then
			c:SetResource(Assets.trainAmmo, g.shots)
		end
	end
end

function Gunner.clear()
	for w in table.clone(gunners) do
		leave(w)
	end
end

return Gunner
