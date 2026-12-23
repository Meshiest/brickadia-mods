--!nonstrict
-- The jukebox of the DJ wagon: it plays the game's own songs. It has a few at first, and the crew buys the
-- rest one by one, in the order of this list.

local Tuning = require("./tuning")
local State = require("./state")

local Jukebox = {}

-- the name of each song in the game, and what players see
Jukebox.SONGS = {
	{ "MUS_Septilateral_Vibe", "Vibe" },
	{ "MUS_Septilateral_Spunky", "Spunky" },
	{ "MUS_Septilateral_90s", "90s" },
	{ "MUS_Septilateral_Hard_Bass", "Hard Bass" },
	{ "MUS_APX_OpenRange", "Open Range" },
	{ "MUS_Fishy_Thunderpunch_A", "Thunderpunch" },
	{ "MUS_APX_TheEntertainer", "The Entertainer" },
	{ "MUS_Retro_Stage_1", "Retro Stage 1" },
	{ "MUS_Septilateral_SoundsGood", "Sounds Good" },
	{ "MUS_Fishy_El_Duo", "El Duo" },
	{ "MUS_APX_Testarossa", "Testarossa" },
	{ "MUS_Basil_DriveAtDusk", "Drive at Dusk" },
	{ "MUS_APX_Tetsuzanko", "Tetsuzanko" },
	{ "MUS_Retro_Boss", "Retro Boss" },
	{ "MUS_Septilateral_Aesthetics", "Aesthetics" },
	{ "MUS_APX_Fusion", "Fusion" },
	{ "MUS_spzi_AtTheFair", "At the Fair" },
	{ "MUS_Basil_MarchingThroughTheClouds", "Marching Through the Clouds" },
	{ "MUS_Septilateral_Frozen_Moo", "Frozen Moo" },
	{ "MUS_Last_Hurrah", "Last Hurrah" },
}
local FIRST = 2

local assets = nil

-- The game's asset of a song, or nil.
function Jukebox.asset(i: number)
	if not assets then
		assets = {}
		for _, music in Content.Music.All() do
			assets[string.match(tostring(music), "[%w_]+$") or ""] = music
		end
	end
	local song = Jukebox.SONGS[i]
	return song and assets[song[1]]
end

-- What the next song costs when a wagon has n of them, or nil when it has them all.
function Jukebox.price(n: number): number?
	local prices, bought = Tuning.songPrices, n - FIRST + 1
	if n >= #Jukebox.SONGS then
		return nil
	end
	return prices[bought] or prices[#prices] + (bought - #prices) * Tuning.songPriceMore
end

-- What a wagon plays: how many songs it has, which one is next, and whether it is on. It stays with the
-- wagon when somebody carries it.
local function tape(w)
	w.load.tape = w.load.tape or { songs = FIRST, song = 1, on = true }
	return w.load.tape
end

-- Makes the speaker of a wagon play what it should.
function Jukebox.play(w)
	local speaker = w.horn[1] and w.horn[1].emitter
	if not speaker then
		return
	end
	local t = tape(w)
	speaker.audioDescriptor = Jukebox.asset(t.song)
	speaker.enabled = t.on
end

function Jukebox.about(w)
	local t = tape(w)
	local after = Jukebox.SONGS[t.songs + 1]
	return {
		on = t.on,
		name = Jukebox.SONGS[t.song][2],
		songs = t.songs,
		all = #Jukebox.SONGS,
		price = Jukebox.price(t.songs),
		after = after and after[2],
	}
end

-- Presses a button. Returns whether that worked, and the song or what happened.
function Jukebox.press(w, part: string): (boolean, string)
	local t = tape(w)
	if part == "BuySong" then
		local price = Jukebox.price(t.songs)
		if not price then
			return false, "The jukebox has every song"
		elseif not State.pay(price) then
			return false, `The next song costs {price} gold, and the train has {State.now().gold}`
		end
		t.songs += 1
		t.song, t.on = t.songs, true
	elseif part == "Song" then
		t.song = t.song % t.songs + 1
		t.on = true
	else
		t.on = not t.on
	end
	Jukebox.play(w)
	local name = Jukebox.SONGS[t.song][2]
	return true,
		if part == "BuySong" then name elseif t.on then `Now playing: {name}` else "The music is off"
end

return Jukebox
