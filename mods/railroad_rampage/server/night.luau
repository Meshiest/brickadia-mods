--!strict
-- The sounds of the night and the morning: crickets from before the sun goes down until it comes up, birds
-- for a moment after that, and nothing during the day. Each fades in and out.

local Helpers = require("@lib_helpers/server/api")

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
-- The loudest and the quietest a run's sounds get. Few worlds have these on their own, so they help to
-- tell a sound that an earlier run left behind from the world's own.
local LOUD, SILENT = 0.99, 0.0001
-- what plays, and how loud from 0 to 1
local playing: string? = nil
local volume = 0
local sent = -1
local evening: boolean? = nil
-- when the sounds of the morning end
local quietAt = -math.huge
local last: number? = nil
-- the world's own sound, while a run has another. It is kept when these scripts are loaded again
local own: { sound: { type: any, volume: number }? } = Helpers.keep(
	"railroad_rampage:ambience",
	function()
		return {}
	end
)

-- whether an earlier run left things behind, and so maybe its sounds
local leftovers = false

function Night.expectLeftovers()
	leftovers = true
end

function Night.hasCrickets(hour: number): boolean
	return hour < DAWN or hour >= EVENING
end

-- A volume some seconds later, on its way to another.
function Night.fade(from: number, to: number, seconds: number): number
	local most = seconds / FADE
	return from + math.clamp(to - from, -most, most)
end

-- Whether a sound is one that a run played, by its volume.
local function ours(kind: any, loud: number): boolean
	if math.abs(loud - SILENT) < SILENT / 10 then
		return true
	end
	-- a fade ends at LOUD, and stops at steps on the way
	return (kind == SOUNDS.crickets or kind == SOUNDS.forest) and loud < LOUD + 1e-4
end

-- How loud a run plays a sound, for a volume from 0 to 1.
local function loudness(v: number): number
	return SILENT + v * (LOUD - SILENT)
end

-- Fades to the sound that belongs to the time of day. now is the clock.
function Night.step(now: number)
	local sky, ambience = Environment.sky, Environment.ambience
	if not sky or not ambience then
		return
	end
	if not own.sound then
		local sound = { type = ambience.ambienceType, volume = ambience.ambienceVolume }
		if leftovers and ours(sound.type, sound.volume) then
			-- which one the world had isn't known any more
			if sound.type == SOUNDS.crickets or sound.type == SOUNDS.forest then
				sound.type = nil
			end
			sound.volume = 1
		end
		own.sound = sound
		leftovers = false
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
		ambience.ambienceVolume, sent = SILENT, 0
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
		ambience.ambienceVolume = loudness(volume)
	end
end

-- Gives the world its own sound back.
function Night.clear()
	local ambience = Environment.ambience
	if own.sound and ambience then
		ambience.ambienceType, ambience.ambienceVolume = own.sound.type, own.sound.volume
	end
	own.sound = nil
	playing, volume, sent = nil, 0, -1
	evening, quietAt, last = nil, -math.huge, nil
end

return Night
