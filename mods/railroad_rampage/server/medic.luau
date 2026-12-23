--!nonstrict
-- The medicine wagon: turns the wood in it into first aid kits, which lie on its counter until a hurt
-- player takes one.

local Tuning = require("./tuning")
local Ailments = require("./ailments")
local State = require("./state")
local Tips = require("./tips")
local Assets = require("./assets")
local Train = require("./train")

local Medic = {}

-- Makes kits for dt seconds. Returns how many it made.
function Medic.work(dt: number): number
	local made = 0
	for _, w in Train.wagons() do
		if w.kind ~= "medic" or w.coming then
			continue
		end
		local load = w.load
		if load.kits >= Tuning.kitsMost or load.supply < Tuning.kitWood then
			w.making = 0
			continue
		end
		w.making = (w.making or 0) + dt / Tuning.kitSeconds[load.level + 1]
		if w.making >= 1 then
			w.making = 0
			load.supply -= Tuning.kitWood
			load.kits += 1
			made += 1
			Train.showGoods(w)
			if w.grid.alive then
				Assets.sound("place", w.grid.position, 0.6, 1.2)
			end
		end
	end
	return made
end

function Medic.hurt(character): boolean
	return character.health < character.maxHealth
end

-- Heals a hurt character by one first aid kit. Returns whether it did.
function Medic.heal(character): boolean
	if not Medic.hurt(character) then
		return false
	end
	character:Heal(character.maxHealth / 2)
	Ailments.cure(tostring(character))
	Tips.healed(State.who(character))
	Assets.soundFor(character, "pickup", 0.8, 1.2)
	return true
end

-- Uses a kit from the counter of a wagon on a character. Returns whether it did.
function Medic.take(w, character): boolean
	if w.load.kits < 1 or not Medic.heal(character) then
		return false
	end
	w.load.kits -= 1
	Train.showGoods(w)
	return true
end

return Medic
