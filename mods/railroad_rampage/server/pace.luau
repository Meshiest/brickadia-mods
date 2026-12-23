--!nonstrict
-- How fast players walk and run: faster with better boots, and slower with frost. A hidden Set Player Rule gate gives each
-- player their own Enhanced Brickadians rule, which has the speeds.

local Ailments = require("./ailments")
local Assets = require("./assets")
local State = require("./state")

local Pace = {}

local RULE = "BRGameModeTeamRule_EnhancedBrickadians"
local SETTINGS = { "WalkSpeedMultiplier", "SprintWalkSpeedMultiplier" }

-- a gate for each setting: one only writes what it holds when the tick ends
local gates = {}
-- by tostring(character)
local set = {}

local function gate(i: number)
	local brick = gates[i]
	if not brick or not brick.alive then
		brick = Assets.brick("B_1x1_Gate_Exec_SetPlayerRuleProperty", i * 20, 5, -19000)
		gates[i] = brick
		if brick then
			brick.components[1].ruleType = RULE
			brick.components[1].propertyName = SETTINGS[i]
		end
	end
	return brick and brick.components[1]
end

local function update(character): boolean
	local k = tostring(character)
	local want = State.pace(State.who(character)) * Ailments.pace(k, os.clock())
	if (set[k] or 1) == want then
		return false
	end
	set[k] = want
	for i in SETTINGS do
		local g = gate(i)
		if g then
			g.character = character
			g.value = want
			g:Exec()
		end
	end
	return true
end

-- Sets the speed of the first character whose speed changed. Call it every tick: the gates
-- do one character a tick.
function Pace.step(characters)
	for _, c in characters do
		if update(c) then
			return
		end
	end
end

-- Gives everyone their normal speed back.
function Pace.clear(characters)
	for _, c in characters do
		for _, rule in c:Rules() do
			if string.find(tostring(rule), RULE, 1, true) then
				c:RemoveRule(rule)
			end
		end
	end
	set = {}
end

return Pace
