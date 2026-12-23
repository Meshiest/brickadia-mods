--!nonstrict
-- The chords that Railbreakers play: train horns in minor keys, from hidden speakers that follow the boss.

local Assets = require("./assets")

local Dread = {}

local LOUD = 1.6

-- a note is a waveform, its frequency, and its volume
local D_MINOR = {
	{ "Sawtooth", 73.4, 0.2 },
	{ "Square", 110, 0.1 },
	{ "Sawtooth", 146.8, 0.15 },
	{ "Square", 174.6, 0.1 },
	{ "Sawtooth", 220, 0.1 },
}
local B_FLAT_MINOR = {
	{ "Sawtooth", 58.3, 0.22 },
	{ "Square", 116.5, 0.1 },
	{ "Sawtooth", 138.6, 0.15 },
	{ "Square", 174.6, 0.1 },
	{ "Sawtooth", 233.1, 0.1 },
}
-- minor with a sharp seventh, as in old horror films
local SHARP_SEVENTH = {
	{ "Sawtooth", 69.3, 0.2 },
	{ "Square", 138.6, 0.11 },
	{ "Sawtooth", 164.8, 0.14 },
	{ "Square", 207.7, 0.1 },
	{ "Sawtooth", 261.6, 0.1 },
}
local DIMINISHED = {
	{ "Sawtooth", 77.8, 0.2 },
	{ "Square", 155.6, 0.1 },
	{ "Sawtooth", 185, 0.14 },
	{ "Square", 220, 0.1 },
	{ "Sawtooth", 261.6, 0.09 },
}
-- two pairs of notes a little apart, which beat against each other
local OUT_OF_TUNE = {
	{ "Sawtooth", 73.4, 0.17 },
	{ "Sawtooth", 75.1, 0.15 },
	{ "Triangle", 146.8, 0.2 },
	{ "Sawtooth", 174.6, 0.11 },
	{ "Sawtooth", 178.2, 0.1 },
}

-- What is played when: for each toot its seconds, its notes, and how far its pitch bends by the end.
Dread.CHORDS = {
	arrive = { { 1.5, D_MINOR, 1 }, { 2.4, B_FLAT_MINOR, 0.95 } },
	stalk = { { 2.8, SHARP_SEVENTH, 0.97 } },
	charge = {
		{ 0.3, DIMINISHED, 1 },
		{ 0.3, DIMINISHED, 1 },
		{ 0.3, DIMINISHED, 1 },
		{ 2.2, DIMINISHED, 0.8 },
	},
	leap = { { 2, OUT_OF_TUNE, 1.12 } },
	fall = { { 0.7, D_MINOR, 0.99 }, { 2.4, D_MINOR, 0.86 } },
}

-- by tostring(bot): what stops the chord that it plays
local playing = {}

-- Plays a chord from a bot, in place of the one it already plays.
function Dread.play(bot, name: string)
	local key = tostring(bot)
	local mine = {}
	playing[key] = mine
	local at = bot.position
	local spawned = Assets.prefab("voices"):Spawn(Transform(at, Quat.identity))
	local grid = spawned and spawned.grid
	if not grid then
		return
	end
	grid.frozen = true
	local voices = {}
	for _, b in grid:Bricks() do
		local voice = Component.AudioEmitter:Get(b)
		if voice then
			table.insert(voices, voice)
		end
	end
	task.spawn(function()
		local function on(): boolean
			return grid.alive and playing[key] == mine
		end
		for _, toot in Dread.CHORDS[name] do
			local seconds, notes, bend = toot[1], toot[2], toot[3]
			for i, voice in if on() then voices else {} do
				voice.audioDescriptor = Content.Audio.Get("BA_Synth_Basic_" .. notes[i][1])
				voice.volumeMultiplier = notes[i][3] * LOUD
			end
			local start = os.clock()
			while on() and os.clock() - start < seconds do
				at = if bot.alive then bot.position else at
				grid.transform = Transform(at, Quat.identity)
				local t = os.clock() - start
				-- it slides up to its pitch as the air builds up, and bends in the second half
				local pitch = math.min(0.95 + t / 2, 1)
					* (1 + (bend - 1) * math.max(t / seconds * 2 - 1, 0))
				for i, voice in voices do
					voice.pitchMultiplier = notes[i][2] / 440 * pitch
					voice.enabled = true
				end
				task.wait(0.05)
			end
			for _, voice in if grid.alive then voices else {} do
				voice.enabled = false
			end
			task.wait(0.35)
		end
		if grid.alive then
			grid:Delete()
		end
		if playing[key] == mine then
			playing[key] = nil
		end
	end)
end

return Dread
