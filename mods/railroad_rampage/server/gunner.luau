--!nonstrict
-- The minigun wagon: the player in its seat gets its minigun, which fires the train's ammo.

local Tuning = require("./tuning")
local Assets = require("./assets")
local Carry = require("./carry")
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
			return Tuning.gunnerDamage[(w.load.damage or 0) + 1]
		end
	end
	return Tuning.gunnerDamage[1]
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
