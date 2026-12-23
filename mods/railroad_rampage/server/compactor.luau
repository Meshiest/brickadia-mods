--!nonstrict
-- The Compactor wagon: presses the wood and ore that players load into it into blocks, which wait on it
-- until a player takes them out.

local Tuning = require("./tuning")
local Assets = require("./assets")
local Blocks = require("./blocks")
local Carry = require("./carry")
local Train = require("./train")

local Compactor = {}

local KINDS = { "wood", "ore" }

-- Presses blocks for dt seconds. Returns how many it made.
function Compactor.work(dt: number): number
	local made = 0
	for _, w in Train.wagons() do
		if w.kind ~= "compactor" or w.coming then
			continue
		end
		local load, level = w.load, w.load.level + 1
		local need, kind = Tuning.compacts[level], nil
		-- the kind with the fewest blocks waiting goes first
		for _, k in KINDS do
			if
				load.loose[k] >= need
				and load.blocks[k].n < Tuning.compactMost
				and (not kind or load.blocks[k].n < load.blocks[kind].n)
			then
				kind = k
			end
		end
		if not kind then
			w.making = 0
			continue
		end
		w.making = (w.making or 0) + dt / Tuning.compactSeconds[level]
		if w.making >= 1 then
			w.making = 0
			load.loose[kind] -= need
			Blocks.add(load.blocks[kind], 1, need)
			made += 1
			if w.grid.alive then
				Assets.sound("place", w.grid.position, 0.7, 0.6)
			end
		end
	end
	return made
end

-- Gives a character as many blocks of a kind as it can carry. Returns how many.
function Compactor.take(w, kind: string, character): number
	local lot = w.load.blocks[kind]
	local n, has = Blocks.take(lot, Carry.room(character, kind))
	if n > 0 then
		Carry.giveBlocks(character, kind, n, has)
	end
	return n
end

return Compactor
