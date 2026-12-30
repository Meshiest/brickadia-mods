--!nonstrict
-- The enemies that live in only one of the lands, and what all those share that warn first: each shows in
-- red on the ground where it will strike, and strikes a moment later, so that players can step away.

local Assets = require("./assets")
local Ground = require("./ground")
local State = require("./state")
local Tuning = require("./tuning")

local Natives = {}

local UP = Vector3(0, 0, 1)

-- players(), flat(a, b), sees(bot, character), goTo(mob, x, y, character), brute(mob), wander(mob), and
-- hooks(), which has knock and afflict. Swarm also uses steer(mob, x, y, turn), held(mob, now), fill(bot),
-- seen(bot, reach, most), hurry(mob, bot, seconds), and pounce(mob, to): see Mobs
local mobs = {}

function Natives.handlers(m)
	mobs = m
end

function Natives.mobs()
	return mobs
end

function Natives.living(mob): boolean
	return not mob.removed and not mob.dead and mob.bot.alive and not mob.bot.dead
end

-- Whether a bot that jumped so many seconds ago is down again: on the ground, or held up by somebody it
-- landed on.
function Natives.landed(bot, since: number): boolean
	return since > 0.3 and (bot.isGrounded or bot.velocity:Len() < 40)
end

-- The closest player on about the same height as a mob, how far away it is, and whether the mob sees it.
function Natives.closest(mob, reach: number): (any, number, boolean)
	local p, best, bestD = mob.bot.position, nil, reach
	for _, c in mobs.players() do
		local d = mobs.flat(p, c.position)
		if d < bestD and math.abs(c.position.z - p.z) < 260 then
			best, bestD = c, d
		end
	end
	return best, bestD, best ~= nil and mobs.sees(mob.bot, best)
end

-- Hurts a character, throws it, and leaves it with what the enemy has.
function Natives.hurt(mob, c, damage: number, velocity: Vector3, leaves: string?)
	local hooks = mobs.hooks()
	hooks.knock(c, velocity, damage * State.harm(), mob)
	if leaves then
		hooks.afflict(c, leaves)
	end
end

-- The point of the ground below one near a height, or the point itself where there is none.
function Natives.grounded(at: Vector3): Vector3
	local z = Ground.at(at.x, at.y, at.z + 60)
	return Vector3(at.x, at.y, if z and math.abs(z - at.z) < 200 then z else at.z)
end

-- The point under a character's feet: on the ground, or on what it stands on.
function Natives.footing(c): Vector3
	local p = c.position
	local ground = Natives.grounded(p)
	return if p.z - ground.z < 90 then ground else p - UP * 40
end

-- Hurts every player around a point, and throws them up.
function Natives.around(
	mob,
	at: Vector3,
	reach: number,
	damage: number,
	up: number,
	leaves: string?
)
	for _, c in mobs.hooks().players() do
		if mobs.flat(c.position, at) < reach and math.abs(c.position.z - at.z) < 110 then
			Natives.hurt(mob, c, damage, UP * up, leaves)
		end
	end
end

-- Shows a red sign on the ground.
local function sign(name: string, at: Vector3, yaw: number)
	local spawned = Assets.prefab(name):Spawn(Transform(at, Quat.FromAxisAngle(UP, yaw)))
	local grid = spawned and spawned.grid
	if grid then
		grid.frozen = true
	end
	return grid
end

local function clear(grid)
	if grid and grid.alive then
		grid:Delete()
	end
end

-- Lets a mob stand and look at somebody while a sign shows for so long, and then strike. Its think
-- function does nothing until that and its rest are over. The sign stays until the strike is over, or goes
-- when the mob dies before it. meanwhile(f) runs all the time before the strike, with f from 0 to 1.
function Natives.threaten(
	mob,
	prey,
	name: string,
	at: Vector3,
	yaw: number,
	seconds: number,
	strike,
	rest: number?,
	meanwhile: ((f: number) -> ())?
)
	local ai = mob.bot.botAI
	mob.goal, mob.last, mob.around = nil, nil, nil
	mob.plan = { sure = os.clock() + seconds + 3 }
	ai:StopMove()
	ai:AimAtCharacter(prey)
	local grid = sign(name, at, yaw)
	task.spawn(function()
		local ends = os.clock() + seconds
		repeat
			task.wait()
			if meanwhile and Natives.living(mob) then
				meanwhile(math.clamp(1 - (ends - os.clock()) / seconds, 0, 1))
			end
		until os.clock() >= ends or not Natives.living(mob)
		if Natives.living(mob) then
			strike()
		end
		clear(grid)
		if rest then
			task.wait(rest)
		end
		mob.plan = nil
	end)
end

-- Whether a mob is in the middle of a strike.
function Natives.busy(mob, now: number): boolean
	if mob.plan and now > mob.plan.sure then
		mob.plan = nil
	end
	return mob.plan ~= nil
end

-- How far along a line from a point a character is, and how far beside it.
local function along(at: Vector3, way: Vector3, c): (number, number)
	local x, y = c.position.x - at.x, c.position.y - at.y
	return x * way.x + y * way.y, math.abs(y * way.x - x * way.y)
end

-- The flat way from a mob to a character, and its angle.
local function wayTo(mob, c): (Vector3, number)
	local p, q = mob.bot.position, c.position
	local yaw = math.atan2(q.y - p.y, q.x - p.x)
	return Vector3(math.cos(yaw), math.sin(yaw), 0), yaw
end

-- Keeps away from players, and throws something to where one of them stands. how has the prefab of what it
-- throws, that of the sign, how high it flies, what it leaves on those it hits, and as key what the
-- numbers for it start with in Tuning.
function Natives.thrower(how)
	local tune = function(name: string): number
		return Tuning[how.key .. name]
	end
	return function(mob)
		local now, bot = os.clock(), mob.bot
		if not bot.botAI or Natives.busy(mob, now) then
			return
		end
		local prey, d, seen = Natives.closest(mob, 20 * Tuning.tileUnits)
		if not prey then
			return mobs.wander(mob)
		end
		mob.readyAt = mob.readyAt or now + 1
		if not seen or d > tune("Units") then
			return mobs.goTo(mob, prey.position.x, prey.position.y, prey)
		elseif now < mob.readyAt then
			-- it backs off from those who come close
			if d < tune("Units") * 0.4 then
				local way = wayTo(mob, prey)
				local p = bot.position - way * 250
				mobs.goTo(mob, p.x, p.y)
			end
			return
		end
		mob.readyAt = now + tune("Rest") * (0.8 + mobs.hooks().rng:next() * 0.4)
		local to = Natives.footing(prey)
		Assets.sound(how.warns, bot.position, 0.7, how.pitch)
		Natives.threaten(mob, prey, how.sign, to, 0, tune("Aim"), function()
			Natives.lob(mob, how, bot.eyePosition, to)
		end)
	end
end

-- Throws something from a point to another, and waits until it lands.
function Natives.lob(mob, how, from: Vector3, to: Vector3)
	local spawned = Assets.prefab(how.prefab):Spawn(Transform(from, Quat.identity))
	local lump = spawned and spawned.grid
	if lump then
		lump.frozen = true
	end
	Assets.sound("take_bomb", from, 1, 0.6)
	local began, flies = os.clock(), Tuning[how.key .. "Flies"]
	repeat
		task.wait()
		local f = math.min((os.clock() - began) / flies, 1)
		if lump and lump.alive then
			local at = from + (to - from) * f + UP * (4 * how.arc * f * (1 - f))
			lump.transform = Transform(at, Quat.FromAxisAngle(UP, f * 5))
		end
	until f >= 1
	clear(lump)
	Explosion.Spawn(Assets.chip, to, UP, nil, 3, 0)
	Assets.sound("tie", to, 1, how.lands)
	Natives.around(mob, to, Tuning[how.key .. "Reach"], Tuning[how.key .. "Damage"], 60, how.leaves)
end

-- A toad that spits mud, which slows down those it hits.
Natives.spitter = Natives.thrower({
	key = "spit",
	prefab = "mud",
	sign = "zone_spit",
	leaves = "mud",
	arc = 180,
	warns = "screech",
	pitch = 2,
	lands = 0.5,
})

-- Runs at players, and dashes through them along a line.
function Natives.duelist(mob)
	local now, bot = os.clock(), mob.bot
	if not bot.botAI or Natives.busy(mob, now) then
		return
	end
	mob.readyAt = mob.readyAt or now + 1
	local prey, d, seen = Natives.closest(mob, Tuning.dashUnits * 0.8)
	if not seen or now < mob.readyAt or d < 90 or not bot.isGrounded then
		return mobs.brute(mob)
	end
	mob.readyAt = now + Tuning.dashRest * (0.8 + mobs.hooks().rng:next() * 0.4)
	local from = bot.position
	local way, yaw = wayTo(mob, prey)
	local middle = Natives.grounded(from + way * (Tuning.dashUnits / 2))
	Assets.sound("spike", from, 1.2, 1.7)
	Natives.threaten(mob, prey, "zone_dash", middle, yaw, Tuning.dashAim, function()
		-- something moved it off its line
		if mobs.flat(bot.position, from) > 80 then
			return
		end
		Assets.sound("take_track", from, 1.4, 1.6)
		local hit, far, movedAt = {}, 0, os.clock()
		-- just off the ground, which would slow it down
		bot:Launch(way * Tuning.dashSpeed + UP * 130)
		repeat
			bot.velocity =
				Vector3(way.x * Tuning.dashSpeed, way.y * Tuning.dashSpeed, bot.velocity.z)
			for _, c in mobs.hooks().players() do
				local k = tostring(c)
				local ahead, beside = along(bot.position, way, c)
				if
					not hit[k]
					and ahead > -50
					and ahead < Tuning.dashReach
					and beside < Tuning.dashWidth
					and math.abs(c.position.z - bot.position.z) < 90
				then
					hit[k] = true
					Natives.hurt(mob, c, Tuning.dashDamage, way * 320 + UP * 220)
				end
			end
			task.wait()
			local at = along(from, way, bot)
			if at > far + 2 then
				far, movedAt = at, os.clock()
			end
		-- it ends at a ledge or a rock too
		until not Natives.living(mob) or far > Tuning.dashUnits or os.clock() - movedAt > 0.12
		if Natives.living(mob) then
			bot.velocity = Vector3(0, 0, bot.velocity.z)
		end
		-- out of breath: the moment to shoot it
	end, Tuning.dashTired)
end

-- Throws a harpoon along a line, and pulls the first one it hits to itself.
function Natives.harpooner(mob)
	local now, bot = os.clock(), mob.bot
	if not bot.botAI or Natives.busy(mob, now) then
		return
	end
	mob.readyAt = mob.readyAt or now + 1
	local prey, d, seen = Natives.closest(mob, Tuning.harpoonUnits * 0.9)
	if not seen or now < mob.readyAt or d < 150 then
		return mobs.brute(mob)
	end
	mob.readyAt = now + Tuning.harpoonRest * (0.8 + mobs.hooks().rng:next() * 0.4)
	local from = bot.position
	local way, yaw = wayTo(mob, prey)
	local slope = (prey.position.z - from.z) / math.max(d, 1)
	local middle = Natives.grounded(from + way * (Tuning.harpoonUnits / 2))
	Assets.sound("bell", from, 1, 1.4)
	Natives.threaten(mob, prey, "zone_harpoon", middle, yaw, Tuning.harpoonAim, function()
		local eye = bot.eyePosition
		Projectile.Spawn(
			Assets.harpoon,
			eye + way * 40,
			Vector3(way.x, way.y, slope):Normalized() * Tuning.harpoonSpeed
		)
		Assets.sound("take_track", eye, 1.3, 0.8)
		local best, least = nil, Tuning.harpoonUnits
		for _, c in mobs.hooks().players() do
			local far, beside = along(from, way, c)
			local up = math.abs(c.position.z - from.z - slope * far)
			if far > 0 and far < least and beside < Tuning.harpoonReach and up < 90 then
				best, least = c, far
			end
		end
		if best and mobs.sees(bot, best) then
			task.wait(least / Tuning.harpoonSpeed)
			if Natives.living(mob) and best.alive and not best.dead then
				Assets.sound("brake", best.position, 0.8, 1.5)
				local pull = math.clamp(least * 1.1, 200, 700)
				Natives.hurt(mob, best, Tuning.harpoonDamage, way * -pull + UP * 260)
			end
		end
	end)
end

return Natives
