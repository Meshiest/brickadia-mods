--!strict
-- The sounds of the night and the morning: crickets from before the sun goes down until it comes up, birds
-- for a moment after that, and nothing during the day. Each fades in and out.

local Night = {}

-- when the crickets stop and start, in hours: the sun comes up at 6 and goes down at 18
local DAWN, EVENING = 6, 17
-- how long the forest is heard in the morning, and how long a sound takes to fade, in seconds
local MORNING, FADE = 15, 5
-- volumes change in steps this big, because each one is sent to every player
local STEP = 0.05

local SOUNDS = {
	crickets = (Content :: any).Ambience.Get("BP_AmbienceType_Exterior_NightCrickets"),
	forest = (Content :: any).Ambience.Get("BP_AmbienceType_Exterior_NoisyForest"),
}
-- what plays, and how loud from 0 to 1
local playing: string? = nil
local volume = 0
local sent = -1
local evening: boolean? = nil
-- when the sounds of the morning end
local quietAt = -math.huge
local last: number? = nil

function Night.hasCrickets(hour: number): boolean
	return hour < DAWN or hour >= EVENING
end

-- A volume some seconds later, on its way to another.
function Night.fade(from: number, to: number, seconds: number): number
	local most = seconds / FADE
	return from + math.clamp(to - from, -most, most)
end

-- Fades to the sound that belongs to the time of day. now is the clock.
function Night.step(now: number)
	local sky, ambience = Environment.sky, Environment.ambience
	if not sky or not ambience then
		return
	end
	local seconds = math.clamp(now - (last or now), 0, 1)
	last = now
	local was = evening
	evening = Night.hasCrickets(sky.timeOfDay)
	if was and not evening then
		-- the crickets fade first. No morning when a run starts during the day
		quietAt = now + FADE + MORNING
	end
	local want = if evening then "crickets" elseif now < quietAt then "forest" else nil
	if want ~= playing and volume <= 0 then
		playing = want
		ambience.ambienceVolume, sent = 0, 0
		ambience.ambienceType = if want then SOUNDS[want] else nil
	end
	local to = if want == nil or want ~= playing then 0 else 1
	-- quiet by the time the morning is over
	if playing == "forest" and quietAt - now < FADE then
		to = 0
	end
	volume = Night.fade(volume, to, seconds)
	if math.abs(volume - sent) >= STEP or (volume == to and sent ~= to) then
		sent = volume
		ambience.ambienceVolume = volume
	end
end

return Night
