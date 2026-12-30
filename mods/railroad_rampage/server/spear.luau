--!nonstrict
-- Wood, ore, and track as spears: a thrown one takes its load to the player or the train it
-- hits, or leaves it on the ground where it lands. A right click puts one into a wagon
-- up close, or all of them on the ground.

local Assets = require("./assets")
local Carry = require("./carry")
local Loot = require("./loot")
local Mobs = require("./mobs")
local State = require("./state")
local Train = require("./train")
local Tuning = require("./tuning")
local hi = require("./text").hi

local Spear = {}

-- how close to a wagon a spear has to land for its load to go on the train: along it, to the side,
-- and up
local ALONG, ASIDE, UP = 125, 75, 170

-- by thrower and type: the loads of spears in the air, oldest first
local flying = {}
local hooks = nil

-- Puts a load that fell out of the world back on the train.
local function lost(kind: string, n: number)
	local got = Train.stow(kind, n)
	local wagon = Train.wagons()[1]
	if wagon and wagon.grid.alive then
		local p = Loot.beside(wagon, Train.wagons())
		Loot.drop(kind, n - got, p.x, p.y, p.z, "still")
	end
end

-- Brings n of a kind to where a spear landed. entity and brick are what it hit, if anything.
-- normal is the way out of what it hit. Returns "player", "train", or "ground".
function Spear.land(
	kind: string,
	n: number,
	from,
	at: Vector3,
	entity,
	brick,
	normal: Vector3?
): string
	local label = Assets.LABELS[kind]
	for _, c in hooks.players() do
		if c == entity and c ~= from then
			local got = Carry.give(c, kind, n)
			if got == 0 then
				Assets.sound("refuse", at)
			else
				Assets.takeSoundFor(c, kind)
				hooks.tell(c, `You caught {hi(got)} {label}`)
			end
			Loot.drop(kind, n - got, at.x, at.y, at.z, "still")
			return "player"
		end
	end
	local wagon = nil
	for _, w in Train.wagons() do
		if w.grid and w.grid.alive and not w.coming then
			local q = w.grid.transform:InverseTransformPos(at)
			if
				table.find(w.grids, entity)
				or (brick and table.find(w.grids, brick.grid))
				or (math.abs(q.x) < ALONG and math.abs(q.y) < ASIDE and q.z > -20 and q.z < UP)
			then
				wagon = w
			end
		end
	end
	if wagon then
		local got = Train.put(wagon, kind, n)
		Assets.sound(if got > 0 then "place" else "refuse", at)
		if got < n and from then
			hooks.tell(from, Train.refusal(wagon, kind))
		end
		if got < n then
			local side = Loot.beside(wagon, Train.wagons())
			Loot.drop(kind, n - got, side.x, side.y, side.z, "still", { lost = lost })
		end
		return "train"
	end
	-- far enough out that it doesn't start inside a wall
	local out = if normal then at + normal * 30 else at
	Loot.drop(kind, n, out.x, out.y, out.z, "still", { lost = lost })
	return "ground"
end

-- Puts all that a character has of a kind on the ground it looks at, as one pile.
local function putDown(character, kind: string): boolean
	local eye, aim = character.eyePosition, character.aimDirection
	local hit = nil
	for _, target in { Enum.TraceTarget.WorldStatic, Enum.TraceTarget.Brick } do
		local h = Game.Raycast(eye, aim, Tuning.putUnits, nil, target)
		if h and (not hit or h.distance < hit.distance) then
			hit = h
		end
	end
	if not hit then
		hooks.tell(character, "Look at a wagon or the ground up close")
		return false
	elseif hit.brick and Train.withBrick(hit.brick) then
		hooks.tell(character, "Get closer to the wagon to load it")
		return false
	end
	local n = Carry.take(character, kind, Carry.of(character)[kind])
	local at = hit.position + hit.normal * 30
	Loot.drop(kind, n, at.x, at.y, at.z, "still", { by = character })
	Assets.takeSound(kind, at)
	return true
end

-- Puts one of a kind from a character's pack into the wagon it looks at. Returns whether it did.
function Spear.load(character, kind: string): boolean
	local hit = Game.Raycast(
		character.eyePosition,
		character.aimDirection,
		Tuning.useUnits,
		nil,
		Enum.TraceTarget.Brick
	)
	local w = hit and Train.withBrick(hit.brick)
	if Carry.of(character)[kind] < 1 then
		return false
	elseif not w then
		return putDown(character, kind)
	end
	local got = Train.put(w, kind, 1)
	if got == 0 then
		Assets.soundFor(character, "refuse", 0.7)
		hooks.tell(character, Train.refusal(w, kind))
		return false
	end
	Carry.take(character, kind, got)
	Assets.takeSoundFor(character, kind)
	return true
end

function Spear.clear()
	flying = {}
end

-- h has players(), the characters that play, tell(character, text), lays(character),
-- whether a click with track in hand lays it, and lay(character), which does.
function Spear.start(h)
	hooks = h
	-- the events don't tell two projectiles apart: a player's spears of a type land in the order
	-- they were thrown
	local function queueOf(e)
		local k = `{e.instigator} {e.projectileType}`
		flying[k] = flying[k] or {}
		return flying[k]
	end
	Weapon.Triggered:Where({ event = "Load" }):Observe(function(e)
		local kind = Assets.spearKind(e.weaponType)
		if kind and e.character and e.character.alive then
			Spear.load(e.character, kind)
		end
	end)
	Weapon.Triggered:Where({ event = "Lay" }):Observe(function(e)
		if e.character and e.character.alive then
			hooks.lay(e.character)
		end
	end)
	Projectile.Spawned:Observe(function(e)
		local kind = Assets.spearOf(e.projectileType)
		local thrower = e.instigator and e.instigator.character
		if kind and thrower then
			local n = 0
			if kind == "track" and hooks.lays(thrower) then
				-- its game didn't know yet that a click lays track here, and threw it
				hooks.lay(thrower)
			else
				n = Carry.take(thrower, kind, State.throws(State.who(thrower)), 0.35)
			end
			table.insert(queueOf(e), { kind = kind, n = n, from = thrower })
		end
	end)
	local function landed(e, entity, brick, normal)
		if not Assets.spearOf(e.projectileType) then
			return
		end
		local load = table.remove(queueOf(e), 1)
		if load and load.n > 0 then
			local from = load.from.alive and load.from or nil
			if entity then
				Mobs.hit(entity, Tuning.spearDamage, from)
			end
			Spear.land(load.kind, load.n, from, e.location, entity, brick, normal)
		end
	end
	Projectile.Stopped:Observe(function(e)
		landed(e, e.hitEntity, e.hitBrick, e.normal)
	end)
	Projectile.TimedOut:Observe(function(e)
		landed(e)
	end)
end

return Spear
