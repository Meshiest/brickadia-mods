--!strict
-- What frost, mud, and fire do to players for a while: frost and mud slow them down, and fire keeps hurting
-- them.

local Tuning = require("./tuning")

local Ailments = {}

-- by tostring(character): until when, and when the fire hurts next
local slow: { [string]: number } = {}
local hot: { [string]: { till: number, next: number } } = {}

-- Gives a character frost, mud, or fire, or more time with it. Returns whether it didn't have it yet.
function Ailments.give(who: string, kind: string, now: number): boolean
	if kind ~= "fire" then
		local had = (slow[who] or 0) > now
		slow[who] = now + Tuning.frostSeconds
		return not had
	end
	local fire = hot[who]
	hot[who] = { till = now + Tuning.fireSeconds, next = if fire then fire.next else now + 1 }
	return fire == nil
end

-- How fast a character is, as a share of its normal speed.
function Ailments.pace(who: string, now: number): number
	return if (slow[who] or 0) > now then Tuning.frostPace else 1
end

-- Whether the fire hurts a character now. It does so once a second.
function Ailments.burns(who: string, now: number): boolean
	local fire = hot[who]
	if not fire then
		return false
	elseif now > fire.till + 0.5 then
		hot[who] = nil
		return false
	elseif now < fire.next then
		return false
	end
	fire.next += 1
	return true
end

function Ailments.cure(who: string)
	slow[who], hot[who] = nil, nil
end

function Ailments.clear()
	slow, hot = {}, {}
end

return Ailments
