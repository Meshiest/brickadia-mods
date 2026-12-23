--!nonstrict
-- Tips at the bottom of a player's screen, for what they need right now and may not know yet.

local Tuning = require("./tuning")
local Text = require("./text")
local hi = Text.hi

local Tips = {}

local HEALTH = "Low on health! Pick up first aid that enemies drop, or get it from a Medicine wagon"
local GOLD = "Get gold for the team by defeating enemies and making progress.\n"
	.. "Personal upgrades and train upgrades are purchased separately"
local FLAG = "That's it! If a piece goes the wrong way, use the flag to take it back"

-- How to lay track, one step after the other.
local LAYING = {
	"Hold Place Track, and go to the flag at the end of the track",
	"Stand where you want the track to go. It bends toward you, not where you look",
	`When the piece is green, look at it and {Text.CLICK}`,
}

-- By State.who: who used first aid before, who laid track before, and until when the tips about gold
-- and the flag stay.
local healed: { [string]: boolean } = {}
local laid: { [string]: boolean } = {}
local goldUntil: { [string]: number } = {}
local flagUntil: { [string]: number } = {}

-- A player used first aid, so it knows how that works.
function Tips.healed(who: string)
	healed[who] = true
end

-- A player tried to buy something that there isn't enough gold for.
function Tips.gold(who: string)
	goldUntil[who] = os.clock() + Tuning.tipSeconds
end

-- A player laid a piece of track. The first time, it hears how to take one back.
function Tips.laid(who: string)
	if not laid[who] then
		laid[who] = true
		flagUntil[who] = os.clock() + Tuning.tipSeconds
	end
end

-- Whether a player laid track before, so it needs no guide.
function Tips.knowsLaying(who: string): boolean
	return laid[who] == true
end

-- How to lay track, with the step a player is at in yellow.
local function guide(step: number): string
	local lines = { Text.bold("Lay your first track") }
	for i, line in LAYING do
		table.insert(lines, if i == step then hi(`{i}. {line}`) else `{i}. {line}`)
	end
	return table.concat(lines, "\n")
end

-- The tip for a player now, or "" for none. step is how far it is with laying track, or nil when it
-- has none to lay.
function Tips.text(who: string, health: number, most: number, step: number?): string
	if (goldUntil[who] or 0) > os.clock() then
		return GOLD
	elseif not healed[who] and health > 0 and health < most * Tuning.lowHealth then
		return HEALTH
	elseif step and not laid[who] then
		return guide(step)
	elseif (flagUntil[who] or 0) > os.clock() then
		return FLAG
	end
	return ""
end

-- Forgets what a player knows.
function Tips.forget(who: string)
	healed[who], laid[who], goldUntil[who], flagUntil[who] = nil, nil, nil, nil
end

return Tips
