--!nonstrict
-- The small enemies that come in packs with the zombies, and the sniper. Those that hit from afar warn
-- first, like the ones in Natives.

local Assets = require("./assets")
local Map = require("./map")
local Natives = require("./natives")
local Tuning = require("./tuning")

local Swarm = {}

local UP = Vector3(0, 0, 1)
local LASER = ByteColor(255, 30, 20, 255)

-- How far a point is from the line from one point along a way, and how far along it that is.
function Swarm.beside(at: Vector3, from: Vector3, way: Vector3): (number, number)
	local to = at - from
	local far = to:Dot(way)
	return (to - way * far):Len(), far
end

-- Runs at players from side to side, so that it is hard to hit.
function Swarm.runner(mob)
	local mobs, now, bot = Natives.mobs(), os.clock(), mob.bot
	if not bot.botAI then
		return
	end
	local prey, d, seen = Natives.closest(mob, Tuning.weaveUnits)
	if not seen or d < 160 or now < (mob.straightTill or 0) or not bot.isGrounded then
		return mobs.brute(mob)
	elseif mobs.held(mob, now) then
		-- something is in its way
		mob.straightTill = now + 2
		return
	end
	if mob.goal then
		mob.goal, mob.around = nil, nil
		bot.botAI:StopMove()
	end
	mob.sway = mob.sway or mobs.hooks().rng:next() * 6
	local turn = math.sin(now * Tuning.weaveSpeed + mob.sway) * math.rad(Tuning.weaveTurn)
	mobs.steer(mob, prey.position.x, prey.position.y, turn)
end

-- Hops onto players.
function Swarm.hopper(mob)
	local mobs, now, bot = Natives.mobs(), os.clock(), mob.bot
	if not bot.botAI or Natives.busy(mob, now) then
		return
	end
	mob.readyAt = mob.readyAt or now + 0.5
	local prey, d, seen = Natives.closest(mob, Tuning.hopperUnits)
	if not seen or now < mob.readyAt or d < 110 or not bot.isGrounded then
		return mobs.brute(mob)
	end
	mob.readyAt = now + Tuning.hopperRest * (0.8 + mobs.hooks().rng:next() * 0.4)
	local to = Natives.footing(prey)
	Assets.sound("stomp", bot.position, 0.5, 2.4)
	Natives.threaten(mob, prey, "zone_hop", to, 0, Tuning.hopperAim, function()
		mobs.pounce(mob, to + UP * 50, Tuning.hopperSpeed)
		local way = Vector3(to.x - bot.position.x, to.y - bot.position.y, 0):Normalized()
		local began, down = os.clock(), false
		repeat
			task.wait()
			local since = os.clock() - began
			-- it comes down on the sign
			local _, left = Swarm.beside(to, bot.position, way)
			if not down and left < 30 then
				down = true
				bot.velocity = UP * -350
			end
		until not Natives.living(mob) or Natives.landed(bot, since) or since > 2.5
		mob.air = nil
		if Natives.living(mob) then
			Assets.sound("stomp", bot.position, 0.8, 1.5)
			Natives.around(mob, Natives.footing(bot), Tuning.hopperReach, Tuning.hopperDamage, 180)
		end
	end, Tuning.hopperTired)
end

-- Throws stones from afar.
Swarm.pitcher = Natives.thrower({
	key = "pitch",
	prefab = "stone",
	sign = "zone_stone",
	arc = 45,
	warns = "take_ore",
	pitch = 0.8,
	lands = 1.1,
})

-- Whether somebody can come up out of the ground at a point.
local function open(at: Vector3): boolean
	local tile = Map.under(at)
	return tile ~= nil and tile.kind == "open" and not Map.blocker(at.x, at.y, 30)
end

-- The place to come up at that is closest to a player: right there, or beside the track or tree there. Nil
-- when there is none.
local function hole(at: Vector3): Vector3?
	if open(at) then
		return at
	end
	for i = 0, 7 do
		local a = i * math.pi / 4
		local p = at + Vector3(math.cos(a), math.sin(a), 0) * 120
		if open(p) then
			return Natives.grounded(p)
		end
	end
	return nil
end

local function dust(at: Vector3)
	Explosion.Spawn(Assets.chip, at, UP, nil, 4, 0)
	Assets.sound("tie", at, 1.2, 0.5)
end

-- Digs itself in, and comes up under a player.
function Swarm.digger(mob)
	local mobs, now, bot = Natives.mobs(), os.clock(), mob.bot
	if not bot.botAI or Natives.busy(mob, now) then
		return
	end
	mob.readyAt = mob.readyAt or now + 1
	local prey, d = Natives.closest(mob, Tuning.digUnits)
	local digs = prey and now >= mob.readyAt and d > 220 and bot.isGrounded
	local to = digs and hole(Natives.footing(prey))
	if not to then
		return mobs.brute(mob)
	end
	mob.readyAt = now + Tuning.digRest * (0.8 + mobs.hooks().rng:next() * 0.4)
	mob.size = mob.size or bot.scale
	dust(Natives.grounded(bot.position))
	Natives.threaten(
		mob,
		prey,
		"zone_dig",
		to,
		0,
		Tuning.digAim,
		function()
			-- beside the middle, where somebody may stand
			local side = Vector3(bot.position.x - to.x, bot.position.y - to.y, 0):Normalized() * 45
			bot.transform = Transform(to + side + UP * 30, bot.transform.rotation)
			bot.scale = mob.size
			bot.velocity = UP * 260
			dust(to)
			Natives.around(mob, to, Tuning.digReach, Tuning.digDamage, 260)
		end,
		Tuning.digTired,
		function(f)
			-- it is gone after the first part of the warning
			bot.scale = mob.size * math.max(1 - f * 3, 0.1)
		end
	)
end

-- Stays behind the others, and its drum makes them faster.
function Swarm.drummer(mob)
	local mobs, now, bot = Natives.mobs(), os.clock(), mob.bot
	if not bot.botAI then
		return
	end
	local prey, d = Natives.closest(mob, 20 * Tuning.tileUnits)
	if not prey then
		return mobs.wander(mob)
	elseif d > Tuning.drumStands * 1.3 then
		mobs.goTo(mob, prey.position.x, prey.position.y, prey)
	elseif d < Tuning.drumStands * 0.7 then
		local p = bot.position
		local away = (p - prey.position) * (300 / math.max(d, 1))
		mobs.goTo(mob, p.x + away.x, p.y + away.y)
	elseif mob.goal then
		mob.goal = nil
		bot.botAI:StopMove()
		bot.botAI:AimAtCharacter(prey)
	end
	if now < (mob.drumAt or 0) then
		return
	end
	mob.drumAt = now + Tuning.drumSeconds
	if mobs.hurry(mob, Tuning.drumUnits, Tuning.drumLasts) > 0 then
		for i = 0, 2 do
			task.delay(i * 0.22, function()
				if Natives.living(mob) then
					Assets.sound("stomp", bot.position, 1, if i == 2 then 1.3 else 1.8)
				end
			end)
		end
	end
end

-- The rotation that turns +x to a way.
local function towards(way: Vector3)
	local pitch = math.atan2(way.z, math.sqrt(way.x * way.x + way.y * way.y))
	return Quat.FromAxisAngle(UP, math.atan2(way.y, way.x))
		* Quat.FromAxisAngle(Vector3(0, 1, 0), -pitch)
end

-- A red line that ends at a point: far is about how long it is.
local function laser(far: number)
	local spawned = Assets.prefab("mark"):Spawn(Transform(Vector3(0, 0, 0), Quat.identity))
	local grid = spawned and spawned.grid
	if not grid then
		return nil
	end
	grid.frozen = true
	local half = math.max(math.floor(far / 2), 10)
	local b = Builder()
	b.asset = assert(Content.BrickAsset.Get("PB_DefaultMicroBrick"))
	b.material = Enum.BrickMaterial.Hologram
	b.collision = Enum.BrickCollision.None
	b.color = LASER
	b.size = Vector3i(half, 1, 1)
	b.grid = grid
	-- its end is where the grid is
	b:Place(Vector3i(-half, 0, 0), Enum.Orientation.Z_Positive_0)
	return grid
end

-- Takes aim at a player with a laser, holds it still for a moment, and shoots along it. A step to the side
-- in that moment is enough, and so is anything solid to stand behind.
function Swarm.sniper(mob)
	local mobs, now, bot = Natives.mobs(), os.clock(), mob.bot
	local ai = bot.botAI
	if not ai or Natives.busy(mob, now) or now < (mob.readyAt or 0) then
		return
	end
	local prey = mobs.seen(bot, Tuning.snipeTiles * Tuning.tileUnits, 6)
	if not prey then
		mob.readyAt = now + 0.4
		return
	end
	mob.plan = { sure = now + Tuning.snipeAimSeconds + Tuning.snipeHoldSeconds + 3 }
	ai.aimTurnRate = Tuning.nestTurn * 4
	ai:AimAtCharacter(prey)
	Assets.sound("bell", bot.position, 1, 2.2)
	Assets.sound("bell", prey.position, 0.5, 2.2)
	task.spawn(function()
		local line = laser(bot.eyePosition:Dist(prey.position))
		local began, sawAt, at, lookAt = now, now, prey.position, 0
		repeat
			local t = os.clock()
			if t > lookAt then
				lookAt = t + 0.15
				sawAt = if prey.alive and mobs.sees(bot, prey) then t else sawAt
			end
			if prey.alive and not prey.dead then
				at = prey.position + UP * 15
			end
			if line and line.alive then
				line.transform = Transform(at, towards(at - bot.eyePosition))
			end
			task.wait()
			local lost = not prey.alive or prey.dead or os.clock() - sawAt > 0.5
			local stunned = os.clock() < (mob.stunned or 0)
		until lost
			or stunned
			or not Natives.living(mob)
			or os.clock() - began > Tuning.snipeAimSeconds
		local shoots = os.clock() - began > Tuning.snipeAimSeconds and Natives.living(mob)
		if shoots then
			ai:AimAtPoint(at)
			Assets.sound("spike", at, 0.6, 2)
			task.wait(Tuning.snipeHoldSeconds)
			shoots = Natives.living(mob)
		end
		if line and line.alive then
			line:Delete()
		end
		if shoots then
			local eye = bot.eyePosition
			local way = (at - eye):Normalized()
			mobs.fill(bot)
			ai:SetItemInput(Enum.WeaponInput.PrimaryFire, true)
			for _, c in mobs.hooks().players() do
				local off, far = Swarm.beside(c.position + UP * 15, eye, way)
				if off < Tuning.snipeReach and far > 0 and mobs.sees(bot, c) then
					local push = Vector3(way.x, way.y, 0) * 260 + UP * 160
					Natives.hurt(mob, c, Tuning.snipeDamage, push)
					break
				end
			end
			task.wait(0.2)
			if bot.alive and bot.botAI then
				ai:SetItemInput(Enum.WeaponInput.PrimaryFire, false)
			end
		end
		mob.readyAt = os.clock() + (if shoots then Tuning.snipeRestSeconds else 0.5)
		mob.plan = nil
	end)
end

return Swarm
