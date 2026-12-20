--!strict

local NoInteraction = assert(Content.GameRule.Get("no_interact_rule:no_interaction"))
local Seat: any = Component.Seat

-- The rule in force for the character (its own, its team's or the game
-- mode's) decides. Sitting down is an interaction with the seat brick, so a
-- brick with a seat follows Allow Seats and any other brick follows Allow
-- Interactions. Interacting with a bot is left alone.
Character.Interact:Guard(function(ev)
	local brick = ev.brick
	if not brick then
		return
	end
	local rule: any = ev.character:EffectiveRule(NoInteraction)
	if not rule then
		return
	end
	local allowed = if Seat:Get(brick) ~= nil then rule.allowSeats else rule.allowInteractions
	if not allowed then
		ev:Cancel()
	end
end)
