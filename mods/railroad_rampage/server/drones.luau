--!nonstrict
-- Drones: small machines that fly to players. Some shoot slow bolts, and others drop bombs from above.
-- Each is a model that this module moves by itself. Shots hit it, and everything else goes through it.

local Tuning = require("./tuning")
local Assets = require("./assets")
local Ground = require("./ground")
local Loot = require("./loot")
local Mobs = require("./mobs")
local State = require("./state")

local BOOM = assert(Content.Explosion.Get("base:explosions/pipe_bomb"))

local Drones = {}
local drones = {}
-- by tostring(grid)
local byGrid = {}
local hooks = {}

-- pitch is how high its motor sounds. health is a multiple of a player's, level the first level it appears at, up how high over its prey it
-- flies, aside how far from it, and speed how fast it flies
Drones.KINDS = {
	gun = {
		prefab = "drone_gun",
		health = 1.8,
		level = 3,
		up = 230,
		aside = 340,
		speed = 480,
		pitch = 1.5,
	},
	bomb = {
		prefab = "drone_bomb",
		health = 2.5,
		level = 5,
		up = 330,
		aside = 0,
		speed = 560,
		pitch = 1.15,
	},
}

-- how high over the ground they stay at least
local CLEAR = 140
-- how far under its middle a drone shoots and drops
local MUZZLE = Vector3(0, 0, -34)
-- after how long one that falls blows up anyway, and how long its motor takes to die down
local FALLS, WINDS = 4, 1.6
local SPIN = Gate.EntitySetAngularVelocity
local UP = Vector3(0, 0, 1)
-- how far a drone leans with a rotor gone, in degrees, and how much of its speed it keeps
local LEAN, LAME = 24, 0.55
-- its rotors are this far from its middle, on every side
local ROTOR = 17

-- h has players(), targets(), the ones that enemies go for, rng, and power(weaponType, character).
function Drones.handlers(h)
	hooks = h
end

function Drones.count(): number
	return #drones
end

function Drones.all()
	return drones
end

-- How many can be around at a level, before a crowd makes that more.
function Drones.most(level: number): number
	local from = Drones.KINDS.gun.level
	return if level < from then 0 else math.min(1 + (level - from) // 3, Tuning.dronesMost)
end

-- The speed that brings a drone to a point: slower as it gets there.
function Drones.toward(from: Vector3, to: Vector3, most: number): Vector3
	local v = (to - from) * 1.6
	local len = v:Len()
	return if len > most then v * (most / len) else v
end

local function remove(d)
	local i = table.find(drones, d)
	if i then
		table.remove(drones, i)
	end
	byGrid[d.key] = nil
	if d.grid.alive then
		d.grid:Delete()
	end
end

function Drones.clear()
	for i = #drones, 1, -1 do
		remove(drones[i])
	end
end

-- Adds a drone in the air at a point. Returns it, or nil when there is none.
function Drones.spawn(kind: string, at: Vector3)
	local k = Drones.KINDS[kind]
	local spawned = Assets.prefab(k.prefab):Spawn(Transform(at, Quat.identity))
	local grid = spawned and spawned.grid
	if not grid then
		return nil
	end
	grid.angularDamping = 100
	-- the bricks of the rotor at each corner, by the side of the middle that it is on
	local rotors, voices, spin = {}, {}, nil
	for _, b in grid:Bricks() do
		spin = spin or SPIN:Get(b)
		local voice = Component.AudioEmitter:Get(b)
		if voice then
			voice.volumeMultiplier = if #voices == 0 then Tuning.droneFan else Tuning.droneMotor
			table.insert(voices, voice)
		end
		local p = b.position
		if math.abs(p.x) > ROTOR and math.abs(p.y) > 1 then
			local key = `{if p.x > 0 then 1 else -1} {if p.y > 0 then 1 else -1}`
			local side = Vector3(if p.x > 0 then 1 else -1, if p.y > 0 then 1 else -1, 0)
			rotors[key] = rotors[key] or { side = side, bricks = {}, hurt = 0 }
			table.insert(rotors[key].bricks, b)
		end
	end
	local d = {
		rotors = rotors,
		voices = voices,
		spin = spin,
		pitch = 0,
		lost = 0,
		-- how it is turned: level, or toward the side where a rotor is gone
		turn = Quat.identity,
		kind = kind,
		grid = grid,
		key = tostring(grid),
		health = 100 * k.health * State.stronger() * State.tough() * State.forCrew(
			Tuning.crewHeavyHealth
		),
		angle = hooks.rng:next() * math.pi * 2,
		goal = at,
		v = Vector3(0, 0, 0),
		readyAt = os.clock() + 2,
		thinkAt = 0,
	}
	d.full = d.health
	byGrid[d.key] = d
	table.insert(drones, d)
	return d
end

-- Adds a drone that flies in from out of sight to a random player. Returns it, or nil.
function Drones.come(kind: string?)
	local all = hooks.targets()
	if #all == 0 then
		return nil
	end
	local bombs = State.level() >= Drones.KINDS.bomb.level and hooks.rng:next() < 0.45
	local p, a = all[hooks.rng:int(1, #all)].position, hooks.rng:next() * math.pi * 2
	local at = p + Vector3(math.cos(a) * 1500, math.sin(a) * 1500, 900)
	return Drones.spawn(kind or (if bombs then "bomb" else "gun"), at)
end

local function crash(d)
	if not d.grid.alive then
		remove(d)
		return
	end
	local p = d.grid.position
	Ground.scorch(p, 80)
	Assets.sound("wreck", p, 0.9, 1.3)
	Mobs.explode(p, Tuning.droneCrashUnits, Tuning.droneCrashDamage, 300)
	Mobs.blast(p, Tuning.droneCrashUnits, d.full * 0.3)
	if hooks.rng:next() < Tuning.droneGold / State.forCrew(Tuning.crewMobs) ^ 0.5 then
		Loot.drop("gold", State.coins(1), p.x, p.y, p.z, "hop")
	end
	remove(d)
end

function Drones.hurt(d, amount: number)
	if d.dead then
		return
	end
	d.health -= amount
	local now = os.clock()
	-- a gun that fires fast doesn't need a spark for each shot
	if now > (d.sparkAt or 0) and d.grid.alive then
		d.sparkAt = now + 0.1
		Explosion.Spawn(Assets.flash, d.grid.position, nil, nil, 0.25, 0)
		Assets.sound("chop", d.grid.position, 0.7, 1.6)
	end
	if d.health <= 0 then
		d.dead = now
	end
end

-- The rotor that a brick is part of, or nil.
function Drones.rotorOf(d, brick)
	for _, r in d.rotors do
		if not r.gone and table.find(r.bricks, brick) then
			return r
		end
	end
	return nil
end

-- Hurts one rotor. A drone that loses one leans over and is badly hurt, and one that loses two falls.
function Drones.hurtRotor(d, r, amount: number)
	if d.dead or r.gone or not d.grid.alive then
		return
	end
	r.hurt += amount
	local at = d.grid:ToWorld(r.side * 23 + Vector3(0, 0, 14))
	local now = os.clock()
	if now > (d.sparkAt or 0) then
		d.sparkAt = now + 0.1
		Explosion.Spawn(Assets.flash, at, nil, nil, 0.25, 0)
		Assets.sound("chop", at, 0.8, 1.9)
	end
	if r.hurt < d.full * Tuning.droneRotor then
		return
	end
	r.gone = true
	d.lost += 1
	for _, b in r.bricks do
		if b.alive then
			b:Delete()
		end
	end
	Explosion.Spawn(BOOM, at, nil, nil, 0.4, 0)
	Assets.sound("wreck", at, 0.6, 2)
	if d.lost >= 2 then
		d.dead = now
		return
	end
	d.health -= d.full * Tuning.droneLoss
	if d.health <= 0 then
		d.dead = now
		return
	end
	-- around the line across it, so that the corner without a rotor hangs down
	d.leanBy = Vector3(-r.side.y, r.side.x, 0):Normalized()
	d.burst, d.readyAt = nil, now + 1.5
end

-- Hurts the drones within reach of a blast.
function Drones.blast(p: Vector3, reach: number, damage: number)
	for _, d in table.clone(drones) do
		local far = if d.grid.alive then d.grid.position:Dist(p) else reach
		if far < reach then
			Drones.hurt(d, damage * (1 - far / reach / 2))
		end
	end
end

local function clearTo(from: Vector3, to: Vector3): boolean
	local way = to - from
	local far = way:Len()
	if far < 1 then
		return true
	end
	for _, target in { Enum.TraceTarget.WorldStatic, Enum.TraceTarget.Brick } do
		if Game.Raycast(from, way / far, far, nil, target) then
			return false
		end
	end
	return true
end

local function closest(p: Vector3)
	local best, bestD = nil, math.huge
	for _, c in hooks.targets() do
		local far = c.position:Dist(p)
		if far < bestD then
			best, bestD = c, far
		end
	end
	return best, bestD
end

-- Picks where to go, and shoots or drops something when it can.
local function think(d, now: number)
	local k, p = Drones.KINDS[d.kind], d.grid.position
	local prey, far = closest(p)
	if not prey or far > Tuning.droneUnits then
		remove(d)
		return
	end
	local at = prey.position
	local goal = nil
	if d.kind == "gun" then
		d.angle += 0.14
		goal = at + Vector3(math.cos(d.angle) * k.aside, math.sin(d.angle) * k.aside, k.up)
		if not d.burst and now > d.readyAt and far < Tuning.droneShotUnits then
			if clearTo(p + MUZZLE, prey.eyePosition) then
				-- players hear it aim
				Assets.sound("bell", p, 0.8, 1.7)
				d.burst = { prey = prey, n = Tuning.droneShots, at = now + Tuning.droneAimSeconds }
			end
		end
	elseif now < (d.fleeUntil or 0) then
		goal = at + Vector3(math.cos(d.angle) * 700, math.sin(d.angle) * 700, k.up + 120)
	else
		goal = at + prey.velocity * 0.4 + Vector3(0, 0, k.up)
		local aside = math.sqrt((goal.x - p.x) ^ 2 + (goal.y - p.y) ^ 2)
		if now > d.readyAt and aside < 70 and p.z > at.z + 120 and clearTo(p + MUZZLE, at) then
			d.readyAt = now + Tuning.droneBombSeconds
			d.fleeUntil = now + Tuning.droneBombSeconds * 0.6
			d.angle = hooks.rng:next() * math.pi * 2
			Projectile.Spawn(Assets.droneBomb, p + MUZZLE, Vector3(0, 0, -60))
			Assets.sound("bell", p, 1, 0.8)
		end
	end
	-- over the walls of the canyon and the trees
	local down = Game.Raycast(
		Vector3(goal.x, goal.y, goal.z + 700),
		Vector3(0, 0, -1),
		1200,
		nil,
		Enum.TraceTarget.WorldStatic
	)
	local least = if down then down.position.z + CLEAR else goal.z
	-- apart from the others
	local push = Vector3(0, 0, 0)
	for _, other in drones do
		local way = if other ~= d and other.grid.alive then p - other.grid.position else nil
		local len = if way then way:Len() else 0
		if way and len > 1 and len < 130 then
			push += way * (130 / len)
		end
	end
	d.goal = Vector3(goal.x, goal.y, math.max(goal.z, least)) + push
end

local function fire(d, now: number)
	local burst = d.burst
	if not burst or now < burst.at then
		return
	end
	local prey = burst.prey
	burst.n -= 1
	burst.at = now + 0.22
	if burst.n <= 0 or not prey.alive or prey.dead then
		d.burst, d.readyAt = nil, now + Tuning.droneRestSeconds
	end
	if prey.alive and not prey.dead then
		local from = d.grid.position + MUZZLE
		local way = (prey.eyePosition - from):Normalized()
		Projectile.Spawn(Assets.droneShot, from, way * Tuning.droneShotSpeed)
		Assets.sound("zap", from, 0.5, 1.6)
	end
end

-- How high the fan and motor of a drone sound, as a share of how they do when it flies fast. spin is from
-- 0, in the air on one spot, to 1. One without a rotor strains, and one that falls dies down over a moment.
function Drones.hum(spin: number, lame: boolean, falling: number?, now: number): number
	local pitch = 0.8 + 0.2 * math.clamp(spin, 0, 1)
	if lame then
		pitch *= 0.8 + 0.12 * math.sin(now * 9)
	end
	return pitch * (if falling then math.max(1 - falling / WINDS * 0.7, 0.3) else 1)
end

local function sound(d, now: number)
	if now < (d.humAt or 0) then
		return
	end
	d.humAt = now + 0.1
	local k = Drones.KINDS[d.kind]
	local falling = if d.dead then now - d.dead else nil
	local pitch = k.pitch * Drones.hum(d.v:Len() / k.speed, d.lost > 0, falling, now)
	-- each change is sent to every player
	if math.abs(pitch - d.pitch) < 0.04 then
		return
	end
	d.pitch = pitch
	for _, voice in d.voices do
		voice.pitchMultiplier = pitch
	end
end

-- Lets a drone fall, spinning. It gets one push, and the rest is up to gravity, so that players' games can
-- work out the fall by themselves and it looks smooth.
local function tumble(d)
	local grid = d.grid
	grid.angularDamping, grid.linearDamping = 0, 0
	grid.velocity = d.v - Vector3(0, 0, Tuning.droneDrop)
	if d.spin and d.spin.alive then
		local a = d.angle
		local over = d.leanBy or Vector3(math.cos(a), math.sin(a), 0)
		d.spin.entity = grid
		d.spin.angularVelocity = over * Tuning.droneTumble + UP * Tuning.droneSpin
		d.spin:Exec()
	end
end

-- Moves the drones. Call it often.
function Drones.step(now: number, dt: number)
	for _, d in table.clone(drones) do
		local grid = d.grid
		if grid.alive then
			sound(d, now)
		end
		if not grid.alive then
			remove(d)
		elseif d.dead then
			if not d.falling then
				d.falling = true
				tumble(d)
			end
			-- as far as it gets until the next time
			local under = Game.Raycast(
				grid.position,
				Vector3(0, 0, -1),
				45 + math.max(-grid.velocity.z, 0) * dt * 1.5,
				nil,
				Enum.TraceTarget.WorldStatic
			)
			if under or now - d.dead > FALLS then
				crash(d)
			end
		else
			if now > d.thinkAt then
				d.thinkAt = now + 0.2
				think(d, now)
			end
			if grid.alive then
				fire(d, now)
				local most = Drones.KINDS[d.kind].speed * (if d.leanBy then LAME else 1)
				local v = Drones.toward(grid.position, d.goal, most)
				if d.leanBy then
					-- it sways as it flies
					local sway = math.sin(now * 5)
					v += Vector3(math.cos(now * 3.1), math.sin(now * 2.3), sway * 0.6) * 110
					if now > (d.leanAt or 0) then
						d.leanAt = now + 0.1
						d.turn = Quat.FromAxisAngle(d.leanBy, math.rad(LEAN + 9 * sway))
						grid.transform = Transform(grid.position, d.turn)
					end
				end
				d.v += (v - d.v) * math.min(dt * 4, 1)
				-- blasts tip it over
				if not d.leanBy and grid:ToWorldVector(UP).z < 0.98 then
					grid.transform = Transform(grid.position, Quat.identity)
				end
				-- and against what gravity adds until the next time
				grid.velocity = d.v + Vector3(0, 0, Tuning.droneLift * dt)
			end
		end
	end
end

function Drones.start()
	Projectile.Stopped:Where({ projectileType = Assets.droneShot }):Observe(function(e)
		local c = e.hitEntity
		if c and table.find(hooks.players(), c) then
			Mobs.harm({}, c, Tuning.droneShotDamage * State.harm())
		end
	end)
	Projectile.Stopped:Where({ projectileType = Assets.droneBomb }):Observe(function(e)
		Ground.scorch(e.location, 70)
		Mobs.explode(e.location, Tuning.droneBombUnits, Tuning.droneBombDamage, 350)
	end)
	Weapon.Hit:Intercept(function(e)
		local d = e.hitBrick and #drones > 0 and byGrid[tostring(e.hitBrick.grid)]
		if not d then
			return
		end
		local amount = e.damage * hooks.power(e.weaponType, e.attacker)
		e.damage = 0
		if e.attackerPlayer then
			local r = Drones.rotorOf(d, e.hitBrick)
			if r then
				task.defer(Drones.hurtRotor, d, r, amount)
			else
				task.defer(Drones.hurt, d, amount)
			end
		end
	end)
end

return Drones
