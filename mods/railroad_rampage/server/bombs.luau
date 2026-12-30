--!nonstrict
-- Pipe bombs: the bomb wagon makes them from ore, players carry and throw them, and they break what
-- stands in the way. One thrown as a decoy draws enemies first.

local Tuning = require("./tuning")
local Assets = require("./assets")
local State = require("./state")
local Carry = require("./carry")
local Train = require("./train")
local Ground = require("./ground")
local Harvest = require("./harvest")
local Drones = require("./drones")
local Giants = require("./giants")
local Mobs = require("./mobs")

local Bombs = {}

local BANG = assert(Content.Explosion.Get("railroad_rampage:explosions/bomb"))

-- Makes bombs for dt seconds. Returns how many got ready.
function Bombs.work(dt: number): number
	local made = 0
	for _, w in Train.wagons() do
		if w.kind ~= "bomb" or w.coming then
			continue
		end
		if w.load.bombs >= Tuning.bombsMost or w.load.supply < 1 then
			w.making = 0
			continue
		end
		w.making = (w.making or 0) + dt / Tuning.bombSeconds
		if w.making >= 1 then
			w.making = 0
			w.load.supply -= 1
			w.load.bombs += 1
			made += 1
			Train.showGoods(w)
			if w.grid.alive then
				Assets.sound("take_bomb", w.grid.position, 0.8)
			end
		end
	end
	return made
end

-- Gives a character a bomb from a wagon. Returns how many it got: none without a ready one, or room.
function Bombs.take(w, character): number
	local got = Carry.giveBombs(character, math.min(w.load.bombs, 1), w.load.level + 1)
	if got > 0 then
		w.load.bombs -= got
		Train.showGoods(w)
	end
	return got
end

-- Blows up a bomb of a level at a point. It hurts enemies only.
function Bombs.explode(p, level: number)
	local reach = Tuning.bombUnits[level]
	Explosion.Spawn(BANG, p, nil, nil, reach / Tuning.bombUnits[1], 0)
	Ground.scorch(p, reach * 0.6)
	Harvest.blast(p, reach, level >= Tuning.boulderLevel)
	Mobs.blast(p, reach, Tuning.bombDamage * State.damage() ^ 0.5)
	Drones.blast(p, reach, Tuning.bombDamage * State.damage() ^ 0.5)
	Giants.blast(p, reach, Tuning.bombDamage * State.damage() ^ 0.5)
end

-- playing() says whether a run is on.
function Bombs.start(playing: () -> boolean)
	Projectile.Spawned:Observe(function(e)
		local thrower = e.instigator and e.instigator.character
		if thrower and Assets.bombOf(e.projectileType) then
			Carry.take(thrower, "bomb", 1, 0.4)
		end
		local _, decoy = Assets.bombOf(e.projectileType)
		if decoy and playing() then
			Mobs.lure(e.projectile)
		end
	end)
	local function ended(e)
		local level = Assets.bombOf(e.projectileType)
		if level and playing() then
			Bombs.explode(e.location, level)
		end
	end
	Projectile.Stopped:Observe(ended)
	Projectile.TimedOut:Observe(ended)
end

return Bombs
