--!nonstrict
-- How much health players have: more with the upgrade on the engine.

local Tuning = require("./tuning")
local State = require("./state")

local Health = {}

-- What characters had before the mode changed it, by tostring(character).
local normal = {}

local function set(character, most: number)
	local more = most - character.maxHealth
	if more == 0 then
		return
	end
	character.maxHealth = most
	if more > 0 then
		character:Heal(more)
	elseif character.health > most then
		character:Damage(character.health - most)
	end
end

-- Gives the characters the health they bought. Call it a few times a second.
function Health.step(characters)
	for _, c in characters do
		local k = tostring(c)
		normal[k] = normal[k] or c.maxHealth
		set(c, normal[k] + Tuning.healthPerUpgrade * State.has("Health", State.who(c)))
	end
end

-- Gives everyone their normal health back.
function Health.clear(characters)
	for _, c in characters do
		local before = normal[tostring(c)]
		if before then
			set(c, before)
		end
	end
	normal = {}
end

return Health
