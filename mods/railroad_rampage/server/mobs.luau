--!nonstrict
-- The enemies. Each kind is a row of the table below with a think function, so a new enemy is
-- a new row and a prefab with its avatar. A mob is a bot made by a bot spawn brick, which
-- stays, hidden, for as long as the mob lives.

local Tuning = require("./tuning")
local Assets = require("./assets")
local Boss = require("./boss")
local Map = require("./map")
local Ground = require("./ground")
local State = require("./state")
local Loot = require("./loot")
local Track = require("./track")
local Train = require("./train")
local Squads = require("./squads")
local Natives = require("./natives")
local Swarm = require("./swarm")
local Dread = require("./dread")
local hi = require("./text").hi

local Mobs = {}

local BOOM = assert(Content.Explosion.Get("base:explosions/pipe_bomb"))

local mobs = {}
-- players(): the living characters; targets(): those of them that enemies go for; knock(character, velocity, damage); afflict(character, kind); rng;
-- firepower(): what all guns do in a second, and how many players that is for
-- share(character): what one player can do in a second
local hooks = {}
-- the enemies that still come, one at a time: { heavy, gun, come() }
local coming = {}
-- the living characters while the enemies think, and those they go for, so that they are only looked up once
local crew, marks = nil, nil

local function players()
	return crew or hooks.players()
end

local function targets()
	return marks or hooks.targets()
end

function Mobs.handlers(h)
	hooks = h
	Squads.handlers(h)
end

local function flat(a, b): number
	local dx, dy = a.x - b.x, a.y - b.y
	return math.sqrt(dx * dx + dy * dy)
end

-- Heads for a point without a path, turned by an angle in radians.
local function steer(mob, x: number, y: number, turn: number)
	local p = mob.bot.position
	local a = math.atan2(y - p.y, x - p.x) + turn
	mob.bot.botAI:MoveInDirection(Vector3(math.cos(a), math.sin(a), 0))
end

-- Whether a mob that wants to move has stayed in place for a second.
local function held(mob, now: number): boolean
	local p, last = mob.bot.position, mob.last
	if not last or now - last.seen > 0.8 or flat(p, last) > 30 then
		mob.last = { x = p.x, y = p.y, t = now, seen = now }
		return false
	end
	last.seen = now
	return now - last.t > 1
end

-- Walks toward a point along a path. Paths can be missing, end early, or lead into something
-- solid, so a mob without one heads straight there, and one that is held up tries a way
-- around: to one side, then the other, wider each time. With a character given it follows
-- that one as it moves.
local function goTo(mob, x: number, y: number, character)
	local ai = mob.bot.botAI
	if not ai then
		return
	end
	local now = os.clock()
	local around = mob.around
	if around then
		if now < around.till then
			steer(mob, x, y, around.turn)
			return
		end
		mob.around, mob.goal, mob.last = nil, nil, nil
		ai:StopMove()
	elseif held(mob, now) then
		if Mobs.KINDS[mob.kind].smash and Map.smash(mob.bot.position, 160) > 0 then
			Assets.sound("chop", mob.bot.position, 1, 0.5)
			mob.last = nil
			return
		end
		mob.tries = (mob.tries or 0) % 6 + 1
		local side = if mob.tries % 2 == 0 then -1 else 1
		mob.around = { till = now + 1.2, turn = side * math.rad(25 + 15 * mob.tries) }
		ai:StopMove()
		ai:Jump()
		return
	else
		local status = ai.moveStatus
		if status == Enum.NavMoveStatus.Unreachable or status == Enum.NavMoveStatus.Partial then
			mob.around = { till = now + 1.5, turn = 0 }
			return
		end
	end
	local goal = mob.goal
	if character then
		local moving = ai.moveStatus == Enum.NavMoveStatus.Moving
			or ai.moveStatus == Enum.NavMoveStatus.Pending
		if not goal or goal.character ~= character or not moving then
			mob.goal = { x = x, y = y, t = now, character = character }
			ai:AimAtCharacter(character)
			ai:MoveToCharacter(character, NavMoveOptions(30, true))
		end
		return
	end
	if
		not goal
		or goal.character
		or math.abs(goal.x - x) > 40
		or math.abs(goal.y - y) > 40
		or now - goal.t > 4
	then
		mob.goal = { x = x, y = y, t = now }
		local tile = Map.under(mob.goal)
		ai:MoveTo(Vector3(x, y, (if tile then Map.top(tile) else mob.bot.position.z) + 25))
	end
end

-- Walks a mob off the edge of the canyon and down its wall, to the ground or into a river. Returns
-- whether it still is on the way.
local function descend(mob): boolean
	local p, over = mob.bot.position, mob.over
	if mob.bot.isSwimming or p.z < over.z + 260 and mob.bot.isGrounded then
		mob.over, mob.goal, mob.last, mob.around = nil, nil, nil, nil
		mob.bot.botAI:StopMove()
		return false
	end
	if held(mob, os.clock()) then
		-- caught on a rock at the edge
		local dx, dy = over.x - p.x, over.y - p.y
		local len = math.max(math.sqrt(dx * dx + dy * dy), 1)
		mob.bot:Launch(Vector3(dx / len * 350, dy / len * 350, 420))
		mob.last = nil
	end
	steer(mob, over.x, over.y, 0)
	return true
end

-- Runs off along the route ahead with what it took. It is gone once it had a head start and is far from
-- everyone.
local function flee(mob)
	local p, now = mob.bot.position, os.clock()
	if now - mob.tookAt > Tuning.thiefSeconds then
		local near = math.huge
		for _, c in players() do
			near = math.min(near, flat(c.position, p))
		end
		if near > Tuning.thiefUnits then
			mob.loot = nil
			return Mobs.remove(mob)
		end
	end
	if mob.goal and mob.fleeTo and flat(p, mob.fleeTo) > 200 then
		return goTo(mob, mob.fleeTo.x, mob.fleeTo.y)
	end
	local n = Map.nearest(Map.plan(), p.x, p.y, Track.firstNode())
	for ahead = 8, 1, -1 do
		local node = Map.node(n + ahead)
		local tile = node and Map.tile(node.ix, node.iy)
		if
			tile
			and not tile.gone
			and (tile.kind ~= "tree" and tile.kind ~= "rock" or ahead == 1)
		then
			local x, y = Map.center(tile.ix, tile.iy)
			mob.fleeTo = { x = x, y = y }
			return goTo(mob, x, y)
		end
	end
end

-- Runs to the train, takes from its store, and makes off with it.
local function thief(mob)
	if mob.loot then
		return flee(mob)
	end
	local p = mob.bot.position
	local w, d, at = Train.nearest(p)
	if not w then
		return Mobs.wander(mob)
	end
	if d < 95 then
		local store = Train.store()
		local kind = nil
		for _, k in { "track", "ore", "wood" } do
			if store[k] > 0 and (not kind or store[k] > store[kind]) then
				kind = k
			end
		end
		if kind then
			local n = math.min(store[kind], 2)
			store[kind] -= n
			mob.loot = { kind = kind, n = n }
			mob.tookAt = os.clock()
			mob.goal = nil
			Assets.sound("pickup", p, 0.8, 0.7)
			hooks.say(`A thief took {hi(n)} {kind} from the train!`)
		end
	else
		goTo(mob, at.x, at.y)
	end
end

-- how fast bots pick up speed as they fall
local GRAVITY = 400

-- Leaps up to a player that stands higher, just high enough to land there. Returns whether it did.
local function leap(mob, target: Vector3, far: number): boolean
	local p, now = mob.bot.position, os.clock()
	local rise = target.z - p.z
	if
		rise < 50
		or rise > Tuning.leapUp
		or far > Tuning.leapUnits
		or now < (mob.leapAt or 0)
		or not mob.bot.isGrounded
	then
		return false
	end
	mob.leapAt = now + Tuning.leapSeconds
	mob.goal, mob.last, mob.around = nil, nil, nil
	local up = math.sqrt(2 * GRAVITY * (rise + 25))
	local time = up / GRAVITY + math.sqrt(2 * 25 / GRAVITY)
	mob.bot.botAI:StopMove()
	mob.bot:Launch(Vector3((target.x - p.x) / time, (target.y - p.y) / time, up))
	return true
end

-- how close another player has to be for a mob to forget about the one it came for
local DISTRACTED = 150

-- Hits a player: hurts and throws it, and leaves it with the frost or fire the kind has.
local function strike(mob, c)
	if not c.alive or c.dead then
		return
	end
	local k, p = Mobs.KINDS[mob.kind], mob.bot.position
	local dx, dy = c.position.x - p.x, c.position.y - p.y
	local len = math.max(math.sqrt(dx * dx + dy * dy), 1)
	hooks.knock(
		c,
		Vector3(dx / len * k.push, dy / len * k.push, k.push * 0.6),
		k.damage * State.harm() * (mob.harm or 1),
		mob
	)
	if k.leaves then
		hooks.afflict(c, k.leaves)
	end
end

local function brute(mob)
	local p = mob.bot.position
	local best, bestD = nil, 20 * Tuning.tileUnits
	for _, c in targets() do
		local d = flat(p, c.position)
		if d < bestD then
			best, bestD = c, d
		end
	end
	local prey = mob.hunts
	if prey and not table.find(targets(), prey) then
		mob.hunts = nil
	elseif prey and bestD > DISTRACTED then
		best, bestD = prey, flat(p, prey.position)
	end
	if not best then
		return Mobs.wander(mob)
	end
	local k = Mobs.KINDS[mob.kind]
	local reach = 45 + 18 * mob.bot.scale
	local high = 40 + 30 * mob.bot.scale
	if bestD < reach and math.abs(best.position.z - p.z) < high then
		if os.clock() - (mob.hitAt or 0) > 1.6 then
			mob.hitAt = os.clock()
			-- a boss hits everyone it reaches
			local all = players()
			for _, c in if k.boss then all else { best } do
				if flat(p, c.position) < reach and math.abs(c.position.z - p.z) < high then
					strike(mob, c)
				end
			end
		end
	elseif not (k.climbs and leap(mob, best.position, bestD)) then
		goTo(mob, best.position.x, best.position.y, best)
	end
end

-- Hurts and throws every player within reach of a point. edge is the share of it that is left at the
-- edge, and up is how hard it throws them up.
local function shake(p, reach: number, damage: number, push: number, up: number, edge: number, mob)
	for _, c in players() do
		local d = c.position:Dist(p)
		if d < reach and c.alive and not c.dead then
			local share = 1 - d / reach * (1 - edge)
			local dx, dy = c.position.x - p.x, c.position.y - p.y
			local len = math.max(math.sqrt(dx * dx + dy * dy), 1)
			hooks.knock(
				c,
				Vector3(dx / len * push, dy / len * push, up) * share,
				damage * share * State.harm(),
				mob
			)
		end
	end
end

-- Hurts and throws everyone around the place where a mob lands.
local function slam(mob, reach: number, damage: number)
	local p = mob.bot.position
	Assets.sound("wreck", p, 1.2, 0.6)
	Assets.sound("stomp", p, 1.5, 0.5)
	Map.smash(p, reach * 0.77)
	shake(p, reach, damage, 600, 400, 0.5, mob)
end

-- Jumps in a high arc to a point. With a speed it goes about that fast, and lower.
local function pounce(mob, to: Vector3, speed: number?)
	local p = mob.bot.position
	local time = if speed
		then math.clamp(flat(p, to) / speed, 0.55, 1.2)
		else math.clamp(flat(p, to) / 800, 0.9, 1.7)
	mob.goal, mob.last, mob.around = nil, nil, nil
	mob.air = os.clock()
	mob.bot:Launch(
		Vector3(
			(to.x - p.x) / time,
			(to.y - p.y) / time,
			GRAVITY * time / 2 + math.clamp(to.z - p.z, -300, 300) / time
		)
	)
end

-- Somebody around a boss that it goes for next: anyone, so that nobody can count on being left alone.
local function victim(mob)
	local near = {}
	for _, c in targets() do
		if flat(mob.bot.position, c.position) < Tuning.bossUnits then
			table.insert(near, c)
		end
	end
	return if #near > 0 then near[hooks.rng:int(1, #near)] else nil
end

-- Walks at players with steps that are heard from far away. Every few seconds it warns with a chord, and
-- then charges at one of them, or leaps there.
local function railbreaker(mob)
	local bot, now = mob.bot, os.clock()
	local ai, p = bot.botAI, bot.position
	if not ai then
		return
	elseif not mob.rageAt then
		mob.rageAt = now + Tuning.bossRageSeconds / 2
		mob.stalkAt = now + Tuning.bossStalkSeconds
		Dread.play(bot, "arrive")
	end
	if mob.air then
		local since = now - mob.air
		if Natives.landed(bot, since) or since > 4 then
			mob.air = nil
			slam(mob, Tuning.bossSlamUnits, Tuning.bossSlamDamage)
		end
		return
	end
	local plan = mob.plan
	if plan then
		if now < plan.at then
			return
		end
		mob.plan = nil
		local prey = plan.prey
		if not prey.alive or prey.dead then
			return
		elseif plan.leap then
			pounce(mob, prey.position)
			return
		end
		mob.hunts, mob.chargeUntil = prey, now + Tuning.bossChargeSeconds
		ai.runSpeed = Tuning.bossChargePace
	elseif mob.chargeUntil and now > mob.chargeUntil then
		mob.chargeUntil, mob.hunts = nil, nil
		ai.runSpeed = Mobs.KINDS[mob.kind].speed
	elseif now > mob.rageAt and not mob.chargeUntil then
		mob.rageAt = now
			+ Tuning.bossRageSeconds * (0.8 + hooks.rng:next() * 0.4) / State.crowd()
			+ Tuning.bossChargeSeconds
		local prey = victim(mob)
		if prey then
			local leaps = flat(p, prey.position) > 450 and hooks.rng:next() < 0.6
			mob.plan = { at = now + Tuning.bossWarnSeconds, prey = prey, leap = leaps }
			mob.goal = nil
			ai:StopMove()
			ai:AimAtCharacter(prey)
			Assets.sound("screech", p, 1.2, 0.6)
			Dread.play(bot, if leaps then "leap" else "charge")
			return
		end
	elseif now > mob.stalkAt and not mob.chargeUntil then
		mob.stalkAt = now + Tuning.bossStalkSeconds
		Dread.play(bot, "stalk")
	end
	local was = mob.stepped
	if not was or flat(p, was.at) > 90 and now - was.t > 0.3 then
		mob.stepped = { at = p, t = now }
		Assets.sound("stomp", p, 1, 0.7)
	end
	brute(mob)
end

-- Walks slowly at players. Every few seconds it stops, and then leaps onto one of them.
local function stomper(mob)
	local bot, now = mob.bot, os.clock()
	local ai, p = bot.botAI, bot.position
	if not ai then
		return
	elseif mob.air then
		local since = now - mob.air
		if Natives.landed(bot, since) or since > 4 then
			mob.air = nil
			slam(mob, Tuning.stompUnits, Tuning.stompDamage)
		end
		return
	end
	local plan = mob.plan
	if plan then
		if now >= plan.at then
			mob.plan = nil
			if plan.prey.alive and not plan.prey.dead then
				pounce(mob, plan.prey.position)
			end
		end
		return
	end
	mob.leapAt = mob.leapAt or now + Tuning.stompSeconds / 2
	if now > mob.leapAt and bot.isGrounded then
		mob.leapAt = now + Tuning.stompSeconds * (0.8 + hooks.rng:next() * 0.4)
		local best, bestD = nil, Tuning.stompLeapUnits
		for _, c in targets() do
			local d = flat(p, c.position)
			if d < bestD then
				best, bestD = c, d
			end
		end
		if best then
			mob.plan = { at = now + Tuning.stompWarnSeconds, prey = best }
			mob.goal = nil
			ai:StopMove()
			ai:AimAtCharacter(best)
			Assets.sound("stomp", p, 1.2, 1.2)
			return
		end
	end
	brute(mob)
end

-- Runs at the closest player or wagon, and blows up beside it.
local function bomber(mob)
	local p = mob.bot.position
	if mob.fuse then
		if os.clock() > mob.fuse then
			mob.bot:Damage(100000)
		end
		return
	end
	local best, bestD, who = nil, 20 * Tuning.tileUnits, nil
	for _, c in targets() do
		local d = p:Dist(c.position)
		if d < bestD then
			best, bestD, who = c.position, d, c
		end
	end
	local w, d, at = Train.nearest(p)
	if w and d < bestD then
		best, bestD, who = at, d, nil
	end
	if not best then
		return Mobs.wander(mob)
	elseif bestD < 130 then
		mob.fuse = os.clock() + 0.8
		Assets.sound("bell", p, 1, 1.8)
	else
		goTo(mob, best.x, best.y, who)
	end
end

-- Whether nothing that stops shots is between a bot's eyes and a character.
local function sees(bot, character): boolean
	local eye = bot.eyePosition
	local to = character.eyePosition - eye
	local far = to:Len()
	if far < 1 then
		return true
	end
	-- what shots go through is no cover, such as a laser or a sign on the ground
	local way, shots = to / far, Enum.TraceChannel.Projectile
	return not Game.Raycast(eye, way, far, nil, Enum.TraceTarget.WorldStatic)
		and not Game.Raycast(eye, way, far, shots, Enum.TraceTarget.Brick)
end

-- The closest player within reach that a bot sees, or nil. It looks at so many of them at most.
local function closestSeen(bot, reach: number, most: number)
	local near = {}
	for _, c in targets() do
		local d = c.position:Dist(bot.position)
		if d < reach then
			table.insert(near, { c = c, d = d })
		end
	end
	table.sort(near, function(a, b)
		return a.d < b.d
	end)
	for i = 1, math.min(#near, most) do
		if sees(bot, near[i].c) then
			return near[i].c
		end
	end
	return nil
end

-- Fills up everything that a bot can shoot.
local function fillAmmo(bot)
	for _, ammo in Content.WeaponResource.All() do
		local most = bot:GetResourceMax(ammo)
		if most > 0 then
			bot:SetResource(ammo, most)
		end
	end
end

-- Stands still, and fires at the closest player it sees, after taking a moment to aim. The fire of its
-- kind says how long it aims, fires, and rests, and how far it sees.
local function gunner(mob)
	local how = Mobs.KINDS[mob.kind].fire
	local bot, now = mob.bot, os.clock()
	local ai = bot.botAI
	if not ai then
		return
	end
	local best = closestSeen(bot, Tuning[how.tiles] * Tuning.tileUnits, math.huge)
	if best ~= mob.prey then
		if best then
			ai.aimTurnRate = Tuning.nestTurn
			ai:AimAtCharacter(best)
			-- one who was in its sights a moment ago gets no new warning
			if now - (mob.sawAt or 0) > 1.5 then
				mob.fireAt = now + Tuning[how.aim]
				Assets.sound("bell", bot.position, 1, how.pitch)
			end
		end
		mob.prey = best
	end
	if best then
		mob.sawAt = now
	end
	local since = now - (mob.fireAt or now)
	if since > Tuning[how.fires] then
		mob.fireAt = now + Tuning[how.rest]
	end
	local fires = best ~= nil and since >= 0 and since <= Tuning[how.fires]
	if fires and not mob.fires then
		fillAmmo(bot)
	end
	if fires ~= (mob.fires or false) then
		mob.fires = fires
		ai:SetItemInput(Enum.WeaponInput.PrimaryFire, fires)
	end
end

-- Stands still, and fires a rocket at the player with the most others around, after taking a moment to
-- aim. The rocket goes to where that one was then, so there is time to run.
local function rocketeer(mob)
	local bot, now = mob.bot, os.clock()
	local ai = bot.botAI
	if not ai then
		return
	end
	local plan = mob.plan
	if plan then
		if now >= plan.at then
			mob.plan, mob.readyAt = nil, now + Tuning.rocketRestSeconds
			local prey = plan.prey
			if prey.alive and not prey.dead then
				local eye = bot.eyePosition
				local way = (prey.position - eye):Normalized()
				Projectile.Spawn(Assets.rocket, eye + way * 60, way * Tuning.rocketSpeed)
				Assets.sound("wreck", eye, 1, 1.6)
			end
		end
		return
	elseif now < (mob.readyAt or 0) then
		return
	end
	local all, best, most = targets(), nil, 0
	for _, c in all do
		local n = 0
		if c.position:Dist(bot.position) < Tuning.rocketTiles * Tuning.tileUnits then
			for _, other in all do
				n += if other.position:Dist(c.position) < Tuning.rocketUnits then 1 else 0
			end
		end
		if n > most and sees(bot, c) then
			best, most = c, n
		end
	end
	if best then
		mob.plan = { at = now + Tuning.rocketAimSeconds, prey = best }
		ai:AimAtCharacter(best)
		Assets.sound("screech", bot.position, 1, 1.4)
	else
		-- nobody to see: another look in a moment
		mob.readyAt = now + 0.6
	end
end

-- Keeps to its place in the squad, and hurries when it is far from there.
local function keepUp(mob)
	if not mob.squad or mob.squad.guns == 0 then
		Squads.adopt(mob)
	end
	local slot, ai = mob.slot, mob.bot.botAI
	local far = if slot then flat(mob.bot.position, slot) else 0
	if far > 55 then
		goTo(mob, slot.x, slot.y)
	elseif mob.goal or mob.around then
		mob.goal, mob.around, mob.last = nil, nil, nil
		ai:StopMove()
	end
	local pace = mob.speed * (if far > 300 then Tuning.squadHurry else 1)
	if pace ~= mob.pace then
		mob.pace = pace
		ai.runSpeed = pace
	end
end

local function press(mob, input, down: boolean)
	mob.held = mob.held or {}
	if (mob.held[input] or false) ~= down then
		mob.held[input] = down
		mob.bot.botAI:SetItemInput(input, down)
	end
end

-- Moves with its squad, and fires when the squad does: at the player the squad goes for, or at another one
-- that it sees.
local function raider(mob)
	local bot, now = mob.bot, os.clock()
	local ai = bot.botAI
	if not ai then
		return
	end
	keepUp(mob)
	local squad = mob.squad
	if now > (mob.lookAt or 0) then
		mob.lookAt = now + 0.4
		local prey, reach = squad.prey, Tuning.squadTiles * Tuning.tileUnits
		local seen = prey
			and prey.alive
			and not prey.dead
			and prey.position:Dist(bot.position) < reach
			and sees(bot, prey)
		local best = if seen then prey else closestSeen(bot, reach, 4)
		if best ~= mob.prey then
			mob.prey = best
			if best then
				ai.aimTurnRate = Tuning.squadTurn
				ai:AimAtCharacter(best)
			else
				ai:ClearAim()
			end
		end
		local rng, off = hooks.rng, Tuning.squadSpread
		ai.aimOffset = Rotator((rng:next() * 2 - 1) * off, (rng:next() * 2 - 1) * off, 0)
	end
	if mob.prey and squad.center then
		Squads.spot(squad, now)
	end
	local fires = mob.prey ~= nil and Squads.fires(squad, now)
	if fires and not mob.fires then
		fillAmmo(bot)
	end
	-- a new magazine after each time they fire
	press(mob, Enum.WeaponInput.Reload, mob.fires == true and not fires)
	mob.fires = fires
	local gun = ai.weapon
	local taps = gun and gun.botConfig.weaponClass == Enum.WeaponClass.SingleShot
	local down = fires and ai.isAimingAtTarget
	press(
		mob,
		Enum.WeaponInput.PrimaryFire,
		down and not (taps and mob.held and mob.held[Enum.WeaponInput.PrimaryFire])
	)
end

-- A sign that hops off somebody.
local function plus(at: Vector3, sign: string, r: number, g: number, b: number)
	local spawned = Assets.prefab("mark"):Spawn(Transform(at, Quat.identity))
	local grid = spawned and spawned.grid
	if not grid then
		return
	end
	local text = Component.TextDisplay:Attach(grid:Bricks()[1])
	if text then
		text.billboard = Enum.TextFacing.Full
		text.material = Enum.TextMaterial.Unlit
		text.lineHeight = 26
		text.overrideColor = true
		text.color = ByteColor(r, g, b, 255)
		text.outlineWidth = 3
		text.text = sign
	end
	grid.velocity = Vector3(0, 0, 160)
	task.delay(0.8, function()
		if grid.alive then
			grid:Delete()
		end
	end)
end

-- Stays behind its squad, and heals the one of it that is hurt the most.
local function healer(mob)
	local bot, now = mob.bot, os.clock()
	local ai = bot.botAI
	if not ai then
		return
	end
	keepUp(mob)
	if now < (mob.healAt or 0) then
		return
	end
	local patient = Squads.patient(mob.squad, bot.position, Tuning.healUnits)
	if patient then
		mob.healAt = now + Tuning.healSeconds
		local other = patient.bot
		if patient ~= mob.patient then
			ai:AimAtCharacter(other)
		end
		other:Heal(other.maxHealth * Tuning.healShare)
		plus(other.position + Vector3(0, 0, 60 * other.scale), "+", 70, 230, 90)
		Assets.sound("pickup", bot.position, 0.7, 1.5)
	elseif mob.patient then
		ai:ClearAim()
	end
	mob.patient = patient
end

function Mobs.wander(mob)
	local now = os.clock()
	if now > (mob.wanderAt or 0) and mob.bot.botAI then
		mob.wanderAt = now + 5 + hooks.rng:next() * 4
		mob.goal = nil
		mob.bot.botAI:MoveToRandom(mob.bot.position, 100, 5 * Tuning.tileUnits)
	end
end

-- Makes the enemies around a mob faster for a while. Returns how many there are.
local function hurry(from, reach: number, seconds: number): number
	local n, now = 0, os.clock()
	for _, mob in mobs do
		local k = Mobs.KINDS[mob.kind]
		if
			mob ~= from
			and mob.bot
			and mob.bot.alive
			and mob.bot.botAI
			and not (k.boss or k.still or k.squad or k.armed)
			and mob.bot.position:Dist(from.bot.position) < reach
		then
			n += 1
			if now > (mob.rushed or 0) then
				plus(mob.bot.position + Vector3(0, 0, 55 * mob.bot.scale), "»", 255, 140, 30)
			end
			mob.rushed = now + seconds
			mob.bot.botAI.runSpeed = mob.speed * Tuning.drumPace
		end
	end
	return n
end

Natives.handlers({
	players = targets,
	steer = steer,
	held = held,
	fill = fillAmmo,
	seen = closestSeen,
	hurry = hurry,
	pounce = pounce,
	flat = flat,
	sees = sees,
	goTo = goTo,
	brute = brute,
	wander = function(mob)
		return Mobs.wander(mob)
	end,
	hooks = function()
		return hooks
	end,
})

-- speed is a multiple of a player's, and so is health, but Boss sets it for heavy ones and limits it for
-- the others. level is the first level it appears at, and weight is
-- how common it is. gold is the chance to drop some, and push how hard a hit throws a player.
-- A kind with smash breaks the trees and rocks in its way, and one with climbs leaps up to players
-- on the train or another high place. One with a boss name is a boss, and has a health bar on every
-- screen. holds is what it has in its hands. One that is armed has a gun from Mobs.ARMS, and uses the
-- game's own bot fighting instead of a think function. grows is how much more common it gets with each
-- level. A still one never moves, and shot is what each of its shots does at the start of a run. One that
-- perches shoots from the rim of the canyon. One with a squad moves with others. A heavy one takes several
-- players to bring down, and takes the place of HEAVY others. heavy is its name. pack is how common it is
-- in a pack, where it comes. Swarms are made of light ones. looks is how many prefabs a kind has.
Mobs.KINDS = {
	thief = {
		prefab = "mob_thief",
		health = 1,
		speed = 1.1,
		level = 0,
		weight = 5,
		gold = 0.5,
		think = thief,
	},
	bandit = {
		prefab = "mob_bandit",
		health = 1.8,
		level = 1,
		weight = 4,
		grows = 0.7,
		gold = 0.6,
		tiers = true,
		armed = true,
	},
	-- these take the place of bandits farther on
	raider = {
		prefab = "mob_bandit",
		health = 1.8,
		speed = 0.9,
		level = Tuning.squadLevel,
		weight = 0,
		gold = 0.6,
		tiers = true,
		armed = true,
		squad = true,
		think = raider,
	},
	healer = {
		prefab = "mob_healer",
		health = 1.6,
		speed = 1,
		level = Tuning.squadLevel + 2,
		weight = 0,
		gold = 1,
		squad = true,
		think = healer,
	},
	bomber = {
		prefab = "mob_bomber",
		health = 1.1,
		speed = 1.05,
		level = 2,
		weight = 3,
		pack = 0.8,
		gold = 0.6,
		think = bomber,
	},
	-- each of these lives in one land
	spitter = {
		prefab = "mob_spitter",
		health = 1.7,
		speed = 0.8,
		level = 0,
		weight = 4,
		pack = 1.5,
		gold = 0.6,
		think = Natives.spitter,
	},
	duelist = {
		prefab = "mob_duelist",
		health = 1.9,
		speed = 1,
		level = 0,
		weight = 4,
		pack = 1.5,
		gold = 0.6,
		damage = 9,
		push = 160,
		holds = "base:weapons/sabre",
		think = Natives.duelist,
	},
	harpooner = {
		prefab = "mob_harpooner",
		health = 1.9,
		speed = 0.8,
		level = 0,
		weight = 4,
		pack = 1.5,
		gold = 0.6,
		damage = 12,
		push = 160,
		holds = "base:weapons/spear",
		think = Natives.harpooner,
	},
	brute = {
		prefab = "mob_brute",
		health = 10,
		speed = 0.75,
		level = 3,
		weight = 2.4,
		gold = 2,
		damage = 25,
		push = 450,
		smash = true,
		heavy = "Brute",
		think = brute,
	},
	stomper = {
		prefab = "mob_stomper",
		health = 14,
		speed = 0.42,
		level = 2,
		weight = 0,
		gold = 2,
		damage = 20,
		push = 350,
		smash = true,
		heavy = "Stomper",
		think = stomper,
	},
	gunner = {
		prefab = "mob_gunner",
		health = 2.5,
		speed = 1,
		level = 2,
		weight = 0,
		gold = 1,
		still = true,
		tiers = true,
		shot = 0.8,
		holds = "base:weapons/minigun",
		think = gunner,
		fire = {
			aim = "nestAimSeconds",
			fires = "nestFireSeconds",
			rest = "nestRestSeconds",
			tiles = "nestTiles",
			pitch = 0.5,
		},
	},
	-- one on a stand beside the route
	sniper = {
		prefab = "mob_sniper",
		health = 1.6,
		speed = 1,
		level = 2,
		weight = 0,
		gold = 1,
		still = true,
		lift = 150,
		holds = "base:weapons/sniper_rifle",
		think = Swarm.sniper,
	},
	-- one that stays on the rim of the canyon
	rocketeer = {
		prefab = "mob_rocketeer",
		health = 2.5,
		speed = 1,
		level = 6,
		weight = 0,
		gold = 1,
		still = true,
		perches = true,
		holds = "base:weapons/rocket_launcher",
		think = rocketeer,
	},
	boss = {
		prefab = "mob_boss",
		boss = "Railbreaker",
		speed = 0.95,
		level = 0,
		weight = 0,
		gold = 0,
		damage = 45,
		push = 500,
		smash = true,
		think = railbreaker,
	},
	-- these come in packs
	zombie = {
		prefab = "mob_zombie",
		health = 0.9,
		speed = 0.65,
		level = 0,
		weight = 0,
		gold = 0.25,
		pack = 3,
		damage = 10,
		push = 160,
		climbs = true,
		horde = true,
		tiers = true,
		looks = 4,
		light = true,
		holds = "base:weapons/claws",
		think = brute,
	},
	-- and these among them
	runner = {
		prefab = "mob_runner",
		health = 0.6,
		speed = 1.7,
		level = 0,
		weight = 0,
		pack = 2.5,
		gold = 0.25,
		damage = 7,
		push = 90,
		climbs = true,
		horde = true,
		light = true,
		holds = "base:weapons/claws",
		think = Swarm.runner,
	},
	hopper = {
		prefab = "mob_hopper",
		health = 0.7,
		speed = 0.8,
		level = 0,
		weight = 0,
		pack = 2.5,
		gold = 0.3,
		damage = 7,
		push = 100,
		horde = true,
		light = true,
		holds = "base:weapons/claws",
		think = Swarm.hopper,
	},
	pitcher = {
		prefab = "mob_pitcher",
		health = 0.8,
		speed = 0.75,
		level = 0,
		weight = 0,
		pack = 2,
		gold = 0.3,
		horde = true,
		holds = "base:weapons/claws",
		think = Swarm.pitcher,
	},
	digger = {
		prefab = "mob_digger",
		health = 1,
		speed = 0.75,
		level = 1,
		weight = 0,
		pack = 2,
		gold = 0.35,
		damage = 9,
		push = 140,
		horde = true,
		holds = "base:weapons/pickaxe",
		think = Swarm.digger,
	},
	drummer = {
		prefab = "mob_drummer",
		health = 1.4,
		speed = 0.85,
		level = 1,
		weight = 0,
		pack = 0.8,
		most = 2,
		gold = 0.6,
		horde = true,
		holds = "base:weapons/claws",
		think = Swarm.drummer,
	},
	frost = {
		prefab = "mob_frost",
		health = 1.4,
		speed = 0.85,
		level = 1,
		weight = 0,
		pack = 1.2,
		gold = 0.35,
		damage = 8,
		push = 120,
		climbs = true,
		horde = true,
		leaves = "frost",
		holds = "base:weapons/claws",
		think = brute,
	},
	fire = {
		prefab = "mob_fire",
		health = 1.1,
		speed = 1,
		level = 1,
		weight = 0,
		pack = 1.2,
		gold = 0.35,
		damage = 6,
		push = 120,
		climbs = true,
		horde = true,
		leaves = "fire",
		holds = "base:weapons/claws",
		think = brute,
	},
}

-- The gun of a bandit of each tier, with what a shot does to a player at the start of a run. Faster guns
-- do less.
Mobs.ARMS = {
	{ weapon = "base:weapons/pistol", damage = 8 },
	{ weapon = "base:weapons/micro_smg", damage = 4 },
	{ weapon = "base:weapons/assault_rifle", damage = 6 },
	{ weapon = "base:weapons/light_machine_gun", damage = 7 },
	{ weapon = "base:weapons/bullpup_rifle", damage = 10 },
	{ weapon = "base:weapons/sniper_rifle", damage = 26 },
}

-- The tier of an enemy at a level: mostly the best there is, and sometimes the one before. roll is from 0
-- to 1.
function Mobs.tier(level: number, roll: number): number
	local best = 1
	for i, from in Tuning.tierLevels do
		best = if level >= from then i else best
	end
	return if roll < 0.3 then math.max(best - 1, 1) else best
end

local HEAVY = 5

-- the ones that come in every land
local EVERYWHERE = { zombie = true, brute = true, boss = true }

-- How often a kind comes in the land around route tile n: 0 where it never does.
function Mobs.share(n: number, kind: string): number
	return if EVERYWHERE[kind] then 1 else Tuning.foes[Map.biome(n).kit.foes][kind] or 0
end

-- A brute, or one that leaps, around route tile n. Sometimes nil, for a smaller enemy in place of a brute.
function Mobs.heavyKind(n: number): string?
	if
		State.level() >= Mobs.KINDS.stomper.level
		and hooks.rng:next() < 0.45 * Mobs.share(n, "stomper")
	then
		return "stomper"
	end
	return if hooks.rng:next() < Tuning.bruteShare then "brute" else nil
end

-- What can come in a pack around route tile n at a level: a list of { kind, weight }, always in the same
-- order.
function Mobs.packKinds(n: number, level: number, share: any?): { { kind: string, weight: number } }
	local list = {}
	for kind, k in Mobs.KINDS do
		local weight = if k.pack and level >= k.level
			then k.pack * (share or Mobs.share)(n, kind)
			else 0
		if weight > 0 then
			table.insert(list, { kind = kind, weight = weight })
		end
	end
	table.sort(list, function(a, b)
		return a.kind < b.kind
	end)
	return list
end

-- What the next one of a pack around route tile n is.
function Mobs.packKind(n: number): string
	local list, total = Mobs.packKinds(n, State.level()), 0
	for _, one in list do
		total += one.weight
	end
	local roll = hooks.rng:next() * total
	for _, one in list do
		roll -= one.weight
		if roll < 0 then
			local most = Mobs.KINDS[one.kind].most
			return if most and Mobs.count(one.kind) >= most then "zombie" else one.kind
		end
	end
	return "zombie"
end

-- How common a kind is at this level around route tile n.
function Mobs.weight(kind: string, n: number): number
	local k = Mobs.KINDS[kind]
	return (k.weight + (k.grows or 0) * math.max(State.level() - k.level, 0)) * Mobs.share(n, kind)
end

function Mobs.all()
	return mobs
end

-- How many are around, of one kind or of all.
function Mobs.count(kind: string?): number
	local n = 0
	for _, mob in mobs do
		n += if not kind or mob.kind == kind then 1 else 0
	end
	return n
end

-- How many are around or still come, where a heavy one counts as several.
function Mobs.load(): number
	local n = 0
	for _, one in coming do
		n += if one.heavy then HEAVY else 1
	end
	for _, mob in mobs do
		n += if Mobs.KINDS[mob.kind].heavy then HEAVY else 1
	end
	return n
end

-- How many of those that come in packs are around.
function Mobs.horde(): number
	local n = 0
	for _, mob in mobs do
		n += if Mobs.KINDS[mob.kind].horde then 1 else 0
	end
	return n
end

-- How many enemies are around for each player's worth of crew. A boss counts as three.
function Mobs.threat(): number
	local n = 0
	for _, mob in mobs do
		n += if mob.kind == "boss" then 3 else 1
	end
	return math.ceil(n / State.forCrew(Tuning.crewMobs))
end

-- The bosses that are around: the name of each, and how much of its health is left, from 0 to 1.
function Mobs.bosses()
	local list = {}
	for _, mob in mobs do
		local name = Mobs.KINDS[mob.kind].boss
		if name and mob.bot and mob.bot.alive and not mob.dead then
			local health = math.max(mob.bot.health, 0)
			mob.fullHealth = math.max(mob.fullHealth or 1, health)
			table.insert(list, { name = name, left = health / mob.fullHealth })
		end
	end
	return list
end

function Mobs.remove(mob)
	mob.removed = true
	local i = table.find(mobs, mob)
	if i then
		table.remove(mobs, i)
	end
	if mob.placed then
		mob.placed:Delete()
		mob.placed = nil
	end
end

-- Makes a mob of a kind on a tile, or at a point at the edge of the canyon above it. Returns nil where
-- the ground isn't solid yet, since the mob would fall through it. A weak one is as at the start of a run.
function Mobs.spawn(kind: string, tile, edge: Vector3?, weak: boolean?)
	local x, y = Map.center(tile.ix, tile.iy)
	local k = Mobs.KINDS[kind]
	local ground, inside = Ground.at(x, y, tile.top)
	if not edge and (not ground or inside) then
		return nil
	end
	local at = edge or Vector3(x, y, ground)
	-- above the bumps of the ground, which would block it
	local tier = if k.tiers and not weak then Mobs.tier(State.level(), hooks.rng:next()) else 1
	local prefab = if k.looks then `{k.prefab}_{hooks.rng:int(1, k.looks)}` else k.prefab
	local placed = Assets.place(prefab, at.x, at.y, at.z + 12)
	if not placed or #placed.bricks == 0 then
		return nil
	end
	local spawner = nil
	for _, b in placed.bricks do
		spawner = spawner or Component.BotSpawn:Get(b)
	end
	if not spawner then
		placed:Delete()
		return nil
	end
	local all, playing = hooks.firepower()
	local firepower = if k.boss then all else nil
	-- a boss has none of its own
	local usual = (k.health or 1) * Tuning.tierHealth[tier]
	local health = usual * (if weak then 1 else State.stronger()) * State.tough()
	spawner.healthMultiplier = if firepower
		then Boss.health(firepower) / 100
		elseif k.heavy then Boss.together(all, playing, k.health) * State.tough() / 100
		else math.clamp(
			health * State.forCrew(Tuning.crewHealth),
			if weak then 0 else Boss.least(all, playing, usual) * State.tough() / 100,
			Boss.alone(all, playing, usual) / 100
		)
	local arms = if k.armed then Mobs.ARMS[tier] else nil
	if arms then
		spawner.botWeapon = Content.Weapon.Get(arms.weapon)
		spawner.canTargetPlayers = true
		spawner.aggroRange = 14 * Tuning.tileUnits
	end
	local mob = {
		kind = kind,
		tier = tier,
		harm = Tuning.tierHarm[tier],
		speed = (k.speed or 1) * (if k.horde then Tuning.tierPace[tier] else 1),
		arms = if arms and k.squad
			then { damage = arms.damage * Tuning.squadHarm }
			else arms or (k.shot and { damage = k.shot * Tuning.tierHarm[tier] }),
		placed = placed,
		spawner = tostring(spawner),
		firepower = firepower,
		shares = {},
		tile = tile,
		born = os.clock(),
		over = if edge then Vector3(x, y, tile.top) else nil,
	}
	table.insert(mobs, mob)
	return mob
end

local CLAWS = assert(Content.DamageType.Get("base:damage_types/claws"))
local AI = assert(Content.BotAI.Get("railroad_rampage:bot_ai/mob"))

-- The team of the enemies, or nil in a world that was made without it. Players' games show them that a
-- shot hit only when it hits another team.
function Mobs.team()
	return GameMode.Team("Enemies")
end

local function adopt(bot, spawner: string)
	for _, mob in mobs do
		if mob.spawner == spawner and not mob.bot then
			mob.bot = bot
			local team = Mobs.team()
			if team then
				bot:SetTeam(team)
			end
			local k = Mobs.KINDS[mob.kind]
			if k.armed and not k.think then
				return
			end
			task.defer(function()
				local ai = bot.alive and bot:SetBotAI(AI)
				if ai then
					ai.runSpeed = mob.speed
					ai.canJump = not Mobs.KINDS[mob.kind].still
				end
				local holds = Mobs.KINDS[mob.kind].holds
				if holds and bot.alive then
					bot:GiveItem(Content.Weapon.Get(holds))
					bot:EquipSlot(0)
				end
			end)
			return
		end
	end
end

-- The player that the game lets hurt others, or nil: not one in builder mode.
local function fighter(player)
	local team = player and player.team
	return if team and not team.isBuilder then player else nil
end

-- by State.who(character): the big enemy that a player hit last, and when
local aimed = {}

-- The big enemy that a player fights, or one that is close: its name, and how much of its health is left,
-- from 0 to 1. Returns nil when there is none.
function Mobs.target(character)
	local last = aimed[State.who(character)]
	local best, bestD = nil, Tuning.barUnits
	for _, mob in mobs do
		if not Mobs.KINDS[mob.kind].heavy or mob.dead or not mob.bot or not mob.bot.alive then
			continue
		end
		if last and last.mob == mob and os.clock() - last.at < Tuning.barSeconds then
			best = mob
			break
		end
		local far = mob.bot.position:Dist(character.position)
		if far < bestD then
			best, bestD = mob, far
		end
	end
	if not best then
		return nil
	end
	local health = math.max(best.bot.health, 0)
	local full = math.max(best.bot.maxHealth, health, 1)
	return { name = Mobs.KINDS[best.kind].heavy, left = health / full }
end

-- How much of a hit counts on a mob: all of it, unless it is a boss. character is whose hit it is, or nil
-- for the train's.
local function counts(mob, amount: number, character): number
	if character and Mobs.KINDS[mob.kind].heavy then
		aimed[State.who(character)] = { mob = mob, at = os.clock() }
	end
	if not mob.firepower then
		return amount
	end
	local player = character and character.player
	local who = if player then State.who(character) else "train"
	local share = if player then hooks.share(character) else mob.firepower * Tuning.bossTrain
	return Boss.allow(mob.shares, who, share, amount, os.clock())
end

-- Hurts a mob, and pushes it back from the character that hit it, if one is given. With clean it leaves no
-- blood.
function Mobs.hurt(mob, amount: number, character, clean: boolean?)
	amount = counts(mob, amount, character)
	local at = mob.bot.position
	Assets.sound("chop", at, 0.8, 0.7)
	if character and not Mobs.KINDS[mob.kind].still then
		local dx, dy = at.x - character.position.x, at.y - character.position.y
		local len = math.max(math.sqrt(dx * dx + dy * dy), 1)
		local push = 220 / mob.bot.scale
		mob.bot:Launch(Vector3(dx / len * push, dy / len * push, push / 2))
	end
	if not clean then
		Ground.blood(at, math.clamp(32 + amount * 0.4, 32, 90))
	end
	mob.hurting = true
	mob.bot:Damage(amount, nil, fighter(character and character.player), at)
	mob.hurting = false
end

-- Whether a living enemy is within reach of a point.
function Mobs.near(p: Vector3, reach: number): boolean
	for _, mob in mobs do
		if mob.bot and mob.bot.alive and not mob.dead and mob.bot.position:Dist(p) < reach then
			return true
		end
	end
	return false
end

-- Hurts the mob whose bot this is, if any. Returns whether there was one.
function Mobs.hit(bot, amount: number, character): boolean
	for _, mob in mobs do
		if mob.bot == bot and bot.alive and not mob.dead then
			Mobs.hurt(mob, amount, character)
			return true
		end
	end
	return false
end

-- by tostring(character): when a mob last hurt it
local hurtAt = {}

-- Hurts a player's character. The game shows the player where it came from. kind is the damage type of
-- the weapon, claws when left out.
function Mobs.harm(mob, character, amount: number, kind: any?)
	hurtAt[tostring(character)] = os.clock()
	local from = if mob.bot and mob.bot.alive then mob.bot.position else character.position
	local way = character.position - from
	character:Damage(
		amount,
		kind or CLAWS,
		nil,
		character.position,
		if way:Len() > 1 then way:Normalized() else Vector3(0, 0, 0)
	)
end

-- When a mob last hurt a character, or nil.
function Mobs.hurtTime(character): number?
	return hurtAt[tostring(character)]
end

-- Whether a mob just killed a character that died.
function Mobs.killed(character): boolean
	local at = hurtAt[tostring(character)]
	hurtAt[tostring(character)] = nil
	return at ~= nil and os.clock() - at < 1
end

-- Hurts every mob but one within reach of a blast: half as much at its edge as in its middle.
function Mobs.blast(p, reach: number, damage: number, except: any?)
	local clean = false
	for _, mob in table.clone(mobs) do
		if mob ~= except and mob.bot and mob.bot.alive and not mob.dead then
			local d = mob.bot.position:Dist(p)
			if d < reach then
				-- one of them bleeds for all
				Mobs.hurt(mob, damage * (1 - d / reach / 2), nil, clean)
				clean = true
			end
		end
	end
end

-- Blows something up in the air or where it lands. It hurts and throws players within reach, half as
-- much at its edge as in its middle.
function Mobs.explode(p: Vector3, reach: number, damage: number, push: number)
	Explosion.Spawn(BOOM, p, nil, nil, 1, 0)
	shake(p, reach, damage, push, push * 0.7, 0.5, {})
end

-- Blows a bomber up: a burnt hole, and harm to everyone near it.
local function burst(mob)
	if mob.burst then
		return
	end
	mob.burst = true
	local p = mob.bot.position
	Explosion.Spawn(BOOM, p, nil, nil, 1, 0)
	Map.blast(p, Tuning.craterUnits)
	shake(p, Tuning.blastUnits, Tuning.blastDamage, 700, 350, 0, mob)
	Mobs.blast(p, Tuning.blastUnits, Tuning.blastDamage * 3, mob)
end

-- How often a mob leaves gold. A bigger crew meets more of them, so each one has less, and the crew gets
-- about as much from them as one player would. The horde grows the most, since its packs get bigger too.
local function goldChance(kind: string): number
	local k, more = Mobs.KINDS[kind], State.forCrew(Tuning.crewMobs)
	return k.gold / (if k.horde or k.heavy then more ^ 1.5 else math.sqrt(more * State.crowd()))
end

-- Leaves a dead mob's loot, and removes it soon after.
local function died(mob)
	if mob.dead then
		return
	end
	mob.dead = true
	Ground.blood(mob.bot.position, 80)
	if mob.kind == "bomber" then
		burst(mob)
	end
	local rng, p = hooks.rng, mob.bot.position
	if mob.loot then
		Loot.drop(mob.loot.kind, mob.loot.n, p.x, p.y, p.z, "hop")
	end
	if rng:next() < goldChance(mob.kind) then
		Loot.drop("gold", State.coins(1), p.x, p.y, p.z, "hop")
	end
	if mob.kind == "healer" or rng:next() < 0.15 then
		Loot.drop("health", 1, p.x, p.y, p.z, "hop")
	end
	if mob.kind == "boss" then
		Dread.play(mob.bot, "fall")
		Loot.drop("gold", State.coins(5), p.x, p.y, p.z, "hop")
		Loot.drop(rng:pick(Assets.CRATES), 1, p.x, p.y, p.z, true)
		hooks.say("The Railbreaker is down! It dropped a wagon")
		hooks.blueprint()
	end
	task.delay(1.5, function()
		Mobs.remove(mob)
	end)
end

-- The nearest living mob to a point within reach units, or nil.
function Mobs.nearest(p, reach: number)
	local best, bestD = nil, reach
	for _, mob in mobs do
		if mob.bot and mob.bot.alive and not mob.dead then
			local d = mob.bot.position:Dist(p)
			if d < bestD then
				best, bestD = mob, d
			end
		end
	end
	return best
end

-- Hits the closest mob in front of a swing. Returns whether there was one.
function Mobs.swing(character, origin: Vector3, direction: Vector3): boolean
	local best, bestD = nil, Tuning.swingReachUnits + 20
	for _, mob in mobs do
		if mob.bot and mob.bot.alive and not mob.dead then
			local to = mob.bot.position - origin
			local d = to:Len()
			if d < bestD + 15 * mob.bot.scale and to:Dot(direction) > d * 0.6 then
				best, bestD = mob, d
			end
		end
	end
	if best then
		Mobs.hurt(best, Tuning.swingDamage, character)
		return true
	end
	return false
end

-- Whether a mob has been in one place for long with nobody to attack there, as in a hole.
local function trapped(mob): boolean
	local p, now = mob.bot.position, os.clock()
	local spot = mob.spot
	if not spot or spot.at:Dist(p) > Tuning.trappedUnits then
		mob.spot = { at = p, since = now }
		return false
	elseif now - spot.since < Tuning.trappedSeconds then
		return false
	end
	-- one with a gun can stand still to shoot
	local reach = if mob.arms or mob.squad then 14 * Tuning.tileUnits else 150
	for _, c in players() do
		if c.position:Dist(p) < reach then
			return false
		end
	end
	local _, train = Train.nearest(p)
	return train > 150
end

-- Gets a mob out of the place it is stuck in. A boss goes back to the route, close to the train, and
-- any other is gone, with what it carried left behind.
local function free(mob)
	local p = mob.bot.position
	if Mobs.KINDS[mob.kind].boss then
		local tile
		for ahead = 3, -3, -1 do
			local node = Map.node(Track.node(Train.at()) + ahead)
			tile = tile or (node and Map.tile(node.ix, node.iy))
		end
		mob.air, mob.plan = nil, nil
		mob.spot, mob.goal, mob.around, mob.last, mob.over = nil, nil, nil, nil, nil
		if tile then
			local x, y = Map.center(tile.ix, tile.iy)
			local at = Vector3(x, y, Map.height(tile, x, y) + 60 * mob.bot.scale)
			-- its old tile can fall away behind the train
			mob.tile = tile
			mob.bot.transform = Transform(at, mob.bot.transform.rotation)
			mob.bot.velocity = Vector3(0, 0, 0)
		end
		return
	end
	if mob.loot then
		Loot.drop(mob.loot.kind, mob.loot.n, p.x, p.y, p.z, "hop")
	end
	mob.dead = true
	local bot, placed = mob.bot, mob.placed
	mob.placed = nil
	Mobs.remove(mob)
	-- a moment later, since the game's own bot script still handles the hit that killed it
	task.delay(0, function()
		if bot.alive then
			bot:Delete()
		end
		if placed then
			placed:Delete()
		end
	end)
end

-- Whether a mob fell through ground that wasn't solid: far below its tile, with no ground under it or
-- with ground right above it.
local function fell(mob): boolean
	local p = mob.bot.position
	if p.z > mob.tile.top - Tuning.fellUnits then
		return false
	end
	local ground, inside = Ground.at(p.x, p.y, p.z)
	return not ground or inside == true
end

-- Whether something this far from everyone and the train is left behind: far, and hardly any closer for
-- a while. was is what this returned for it before, or nil. Returns that, and whether it is.
function Mobs.behind(was: any, near: number, limit: number, now: number): (any, boolean)
	if near < limit then
		return nil, false
	elseif not was or near < was.near - Tuning.strayGain then
		return { near = near, at = now }, false
	end
	return was, now - was.at > Tuning.straySeconds
end

local function left(mob): boolean
	-- one that got away with something leaves by itself
	if mob.loot then
		return false
	end
	local p, near = mob.bot.position, math.huge
	local list = players()
	if #list == 0 then
		return false
	end
	for _, c in list do
		near = math.min(near, c.position:Dist(p))
	end
	local _, train = Train.nearest(p)
	near = math.min(near, train or near)
	-- a nest waits for the crew to come
	local limit = Tuning.strayUnits * (if Mobs.KINDS[mob.kind].still then 2.5 else 1)
	local gone
	mob.stray, gone = Mobs.behind(mob.stray, near, limit, os.clock())
	return gone
end

-- Brings an enemy that was left behind back: a new one of its kind comes close to the train.
local function bringBack(mob)
	local k = Mobs.KINDS[mob.kind]
	mob.stray = nil
	free(mob)
	if not k.boss and not k.still then
		Mobs.spawnNear(Track.node(Train.at()) + 2, mob.kind)
	end
end

-- The first of some points along the rails that something at p is squeezed under or between, or nil:
-- its middle is lower than when it stands on the track, and it has no room to walk below.
function Mobs.squeezed(p, scale: number, rails: { any }): any
	for _, at in rails do
		local up = at.z - p.z
		if up > -25 * scale and up < 70 * scale then
			return at
		end
	end
	return nil
end

-- Whether a mob is stuck under the rails, and the point of the rails it is stuck at.
local function wedged(mob): any
	local p, now = mob.bot.position, os.clock()
	local at = Mobs.squeezed(p, mob.bot.scale, Track.points(p, Tuning.wedgeReach))
	local was = mob.wedge
	if not at then
		mob.wedge = nil
	elseif not was or was.at:Dist(p) > Tuning.wedgeUnits then
		mob.wedge = { at = p, since = now }
	elseif now - was.since > Tuning.wedgeSeconds then
		mob.wedge = nil
		return at
	end
	return nil
end

-- Puts a mob on open ground beside the rails at a point, on the side of the closest player. Without
-- any room there, it comes back near the train.
local function putBeside(mob, at)
	local scale, best, bestD = mob.bot.scale, nil, math.huge
	local out = Tuning.wedgeReach + 50 * scale
	for i = 0, 7 do
		local a = i * math.pi / 4
		local x, y = at.x + math.cos(a) * out, at.y + math.sin(a) * out
		local ground, inside = Ground.at(x, y, at.z)
		local q = ground and Vector3(x, y, ground + 60 * scale)
		if
			q
			and not inside
			and math.abs(ground - at.z) < 200
			and #Track.points(q, Tuning.wedgeReach) == 0
			and not Map.blocker(x, y, 30 * scale)
			and (select(2, Train.nearest(q)) or math.huge) > 90
		then
			local d = 0
			for _, c in players() do
				d = if d == 0 then c.position:Dist(q) else math.min(d, c.position:Dist(q))
			end
			if d < bestD then
				best, bestD = q, d
			end
		end
	end
	if best then
		mob.bot.transform = Transform(best, mob.bot.transform.rotation)
		mob.bot.velocity = Vector3(0, 0, 0)
	else
		bringBack(mob)
	end
end

-- the decoys that lie around
local lures = {}

-- Draws enemies to a decoy for as long as it is there.
function Mobs.lure(projectile)
	table.insert(lures, projectile)
end

-- Goes for the closest decoy. Returns whether there is one.
local function lured(mob): boolean
	local p, best, bestD = mob.bot.position, nil, Tuning.decoyUnits
	for i = #lures, 1, -1 do
		local lure = lures[i]
		if not lure.alive then
			table.remove(lures, i)
		elseif lure.position:Dist(p) < bestD then
			best, bestD = lure.position, lure.position:Dist(p)
		end
	end
	if not best then
		return false
	elseif bestD > 70 then
		goTo(mob, best.x, best.y)
	else
		mob.bot.botAI:StopMove()
		mob.goal = nil
	end
	return true
end

-- Hurts a mob with lightning, which also stops it for a moment.
function Mobs.stun(mob, amount: number, seconds: number)
	Mobs.hurt(mob, amount)
	local k = Mobs.KINDS[mob.kind]
	if mob.bot.alive and mob.bot.botAI and k.think and not k.boss and not mob.over then
		mob.stunned, mob.goal = os.clock() + seconds, nil
		mob.bot.botAI:StopMove()
		if mob.fires then
			mob.fires = false
			mob.bot.botAI:SetItemInput(Enum.WeaponInput.PrimaryFire, false)
			if mob.held then
				mob.held[Enum.WeaponInput.PrimaryFire] = false
			end
		end
	end
end

-- Gets a mob that swims for too long to dry ground, on its way to the closest player. Returns whether it
-- is on its way there.
local function ashore(mob): boolean
	local bot, now, swim = mob.bot, os.clock(), mob.swim
	local p, ai = bot.position, bot.botAI
	if bot.isSwimming then
		swim = swim or { since = now }
		swim.seen, mob.swim = now, swim
	elseif not swim then
		return false
	elseif bot.isGrounded and p.z > (Ground.water() or p.z) or now - swim.seen > 2 then
		mob.swim = nil
		if swim.to and ai then
			mob.goal, mob.around, mob.last = nil, nil, nil
			ai:StopMove()
		end
		return false
	end
	if now - swim.since < Tuning.swimSeconds or not ai then
		return false
	end
	if not swim.to then
		local goal, near = p, math.huge
		for _, c in targets() do
			local d = flat(c.position, p)
			if d < near then
				goal, near = c.position, d
			end
		end
		swim.to = Ground.shore(p, goal)
		if not swim.to then
			bringBack(mob)
			return true
		end
		ai:StopMove()
	end
	if now - swim.since > Tuning.swimMost then
		mob.swim = nil
		bot.transform = Transform(swim.to + Vector3(0, 0, 60 * bot.scale), bot.transform.rotation)
		bot.velocity = Vector3(0, 0, 0)
		return true
	end
	steer(mob, swim.to.x, swim.to.y, 0)
	return true
end

-- A place to stand on that is higher than p, toward a player, or nil. It is the one from which the least
-- is left to climb.
local function ledge(p, scale: number, goal): Vector3?
	local ahead = math.atan2(goal.y - p.y, goal.x - p.x)
	local best, least = nil, math.huge
	for _, turn in { 0, 0.45, -0.45, 0.95, -0.95 } do
		for far = 80, 400, 64 do
			local x, y = p.x + math.cos(ahead + turn) * far, p.y + math.sin(ahead + turn) * far
			local z, inside = Ground.at(x, y, p.z + Tuning.climbMost)
			local rise = z and z - p.z or 0
			if not z or inside or rise < Tuning.climbLeast or rise > Tuning.climbMost then
				continue
			end
			local score = math.max(goal.z - z, 0) + 0.3 * far + 60 * math.abs(turn)
			if score < least and not Map.blocker(x, y, 30 * scale) then
				-- flat enough to stay on
				local a, b = Ground.at(x + 20, y, z), Ground.at(x, y + 20, z)
				if a and b and math.abs(a - z) < 25 and math.abs(b - z) < 25 then
					best, least = Vector3(x, y, z), score
				end
			end
		end
	end
	return best
end

-- Gets a mob up to a player that it can't walk to, as from the bottom of a valley, ledge by ledge.
-- Returns whether it is in the air.
local function climb(mob): boolean
	local bot, now, hop = mob.bot, os.clock(), mob.hop
	local p = bot.position
	if hop then
		if now - hop.at < 3 and not Natives.landed(bot, now - hop.at) then
			-- the wall takes its speed on the way up
			steer(mob, hop.to.x, hop.to.y, 0)
			return true
		end
		mob.hop, mob.goal, mob.last, mob.around, mob.climb = nil, nil, nil, nil, nil
		bot.botAI:StopMove()
		return false
	elseif mob.air or mob.plan or mob.fuse or mob.loot or not bot.isGrounded then
		return false
	end
	local goal, near = nil, 14 * Tuning.tileUnits
	for _, c in targets() do
		local d = c.position:Dist(p)
		if d < near then
			goal, near = c, d
		end
	end
	local was = mob.climb
	if not goal or goal.position.z - p.z < 70 then
		mob.climb = nil
		return false
	elseif not was or near < was.near - Tuning.climbGain then
		mob.climb = { near = near, at = now }
		return false
	elseif now - was.at < Tuning.climbSeconds then
		return false
	end
	mob.climb = nil
	-- one with a gun stays where it can shoot from
	if (mob.arms or mob.squad) and sees(bot, goal) then
		return false
	end
	local to = ledge(p, bot.scale, goal.position)
	if not to then
		return false
	end
	-- high enough to come down on the ledge
	local over = to.z - (p.z - 45 * bot.scale) + 70
	local up = math.sqrt(2 * GRAVITY * over)
	local time = up / GRAVITY + math.sqrt(2 * 70 / GRAVITY)
	bot.botAI:StopMove()
	bot:Launch(Vector3((to.x - p.x) / time, (to.y - p.y) / time, up))
	mob.hop = { to = to, at = now }
	return true
end

-- Gives a mob the tile under it when the one it came from fell away behind the train. A boss with none
-- under it comes back to the route.
local function moveOn(mob)
	if not mob.tile.gone or not mob.bot or not mob.bot.alive or mob.bot.dead then
		return
	end
	local tile = Map.under(mob.bot.position)
	if tile then
		mob.tile = tile
	elseif Mobs.KINDS[mob.kind].boss then
		free(mob)
	end
end

-- The game aims for a bandit that isn't in a squad, and can't be told to leave somebody alone. So this makes
-- a raider of it, which this mod aims.
local function enlist(mob)
	local ai = mob.bot:SetBotAI(AI)
	if ai then
		mob.kind = "raider"
		mob.arms = mob.arms and { damage = mob.arms.damage * Tuning.squadHarm }
		mob.speed *= Mobs.KINDS.raider.speed
		ai.runSpeed = mob.speed
	end
end

function Mobs.think()
	-- in case the last time ended early
	crew, marks = nil, nil
	local one = table.remove(coming, 1)
	if one then
		one.come()
	end
	crew, marks = hooks.players(), hooks.targets()
	local sparing = hooks.sparing()
	Squads.step(marks, Track.firstNode(), os.clock())
	for i = #mobs, 1, -1 do
		local mob = mobs[i]
		if mob.dead then
			continue
		end
		moveOn(mob)
		local rail = mob.bot
			and mob.bot.alive
			and not mob.bot.dead
			and not Mobs.KINDS[mob.kind].still
			and wedged(mob)
		if not mob.bot then
			if os.clock() - mob.born > 5 then
				Mobs.remove(mob)
			end
		elseif not mob.bot.alive or mob.tile.gone or mob.bot.position.z < mob.tile.top - 2500 then
			Mobs.remove(mob)
		elseif mob.bot.dead then
			died(mob)
		elseif left(mob) then
			bringBack(mob)
		elseif rail then
			putBeside(mob, rail)
		elseif mob.over and mob.bot.botAI and descend(mob) then
			continue
		elseif not Mobs.KINDS[mob.kind].still and ashore(mob) then
			continue
		elseif not Mobs.KINDS[mob.kind].still and mob.bot.botAI and climb(mob) then
			continue
		elseif fell(mob) or not Mobs.KINDS[mob.kind].still and trapped(mob) then
			free(mob)
		elseif os.clock() < (mob.stunned or 0) then
			continue
		elseif mob.rushed and os.clock() > mob.rushed and mob.bot.botAI then
			mob.rushed = nil
			mob.bot.botAI.runSpeed = mob.speed
		elseif sparing and mob.kind == "bandit" then
			enlist(mob)
		elseif Mobs.KINDS[mob.kind].think then
			local k = Mobs.KINDS[mob.kind]
			local busy = k.boss or k.still or k.squad or mob.fuse or mob.loot or mob.air or mob.plan
			if busy or not mob.bot.botAI or not lured(mob) then
				k.think(mob)
			end
		end
	end
	crew, marks = nil, nil
end

-- Whether a place is far enough from the train and all players for an enemy to appear.
local function unseen(x: number, y: number, z: number): boolean
	local far = Tuning.spawnTiles * Tuning.tileUnits
	local _, train = Train.nearest(Vector3(x, y, z))
	if train and train < far then
		return false
	end
	for _, c in players() do
		if flat(c.position, { x = x, y = y }) < far then
			return false
		end
	end
	return true
end

-- Whether no player can see somebody who stands at a point.
local function hidden(p: Vector3): boolean
	local at = p + Vector3(0, 0, 50)
	for _, c in players() do
		local way = at - (c.position + Vector3(0, 0, 25))
		local far = way:Len()
		if not Game.Raycast(at - way, way / far, far, nil, Enum.TraceTarget.WorldStatic) then
			return false
		end
	end
	return true
end

local function apart(p: Vector3): boolean
	return unseen(p.x, p.y, p.z)
end

-- Adds a mob at the edge of the canyon around route tile n. side is 1 for north and -1 for
-- south.
local function spawnAbove(n: number, kind: string, side: number, weak: boolean?)
	local node = Map.node(n)
	local tile = node and Map.tile(node.ix, node.iy)
	local edge = tile and Map.ledge(n, side, apart, hidden)
	return edge and Mobs.spawn(kind, tile, edge, weak)
end

-- The part of the route where a random player is, or nil when none is near it.
local function whereOneIs(): number?
	local all = targets()
	local p = #all > 0 and all[hooks.rng:int(1, #all)].position
	return if p and Map.under(p) then Map.nodeAt(p.x, p.y, Track.firstNode()) else nil
end

-- How many more bandits can come: with too many shots in the air, players' games lag.
function Mobs.banditRoom(): number
	local n = Mobs.count("bandit") + Mobs.count("raider")
	for _, one in coming do
		n += if one.gun then 1 else 0
	end
	return math.max(Tuning.mostBandits - n, 0)
end

-- What a swarm around route tile n is made of: one of the light kinds that come there.
local function swarmKind(n: number): string
	local list = {}
	for _, one in Mobs.packKinds(n, State.level()) do
		if Mobs.KINDS[one.kind].light then
			table.insert(list, one.kind)
		end
	end
	return hooks.rng:pick(list)
end

-- Adds a pack around route tile n or a player. They walk over the edge of the canyon where there is one,
-- and some have guns farther on. Now and then it is a swarm: more of them, all of one kind, and as weak as
-- at the start of a run. With stay it keeps to n. They come one at a time, so that they don't all have to
-- be made at once. Returns how many.
function Mobs.pack(n: number, stay: boolean?, swarm: boolean?): number
	local rng = hooks.rng
	local room = State.mostMobs() - Mobs.load()
	if swarm == nil then
		swarm = State.level() >= Tuning.swarmLevel and rng:next() < Tuning.swarmShare
	end
	-- never past the most that can be around
	local size = State.packSize(rng:next())
	size = math.min(if swarm then math.round(size * Tuning.swarmSize) else size, room)
	local prey = if not stay and rng:next() < Tuning.packHunts then whereOneIs() else nil
	local guns = math.min(math.round(size * State.packGuns()), Mobs.banditRoom())
	if swarm then
		guns = 0
	elseif Squads.on() or Mobs.share(n, "bandit") == 0 then
		-- they come in squads instead, or not at all
		size, guns = math.max(size - guns, 1), 0
	end
	local all = if swarm then swarmKind(n) else nil
	local side = if rng:next() < 0.5 then 1 else -1
	local from = if prey then prey + rng:int(-2, 2) else n + rng:int(-1, 6)
	local i, left = 0, size
	while left > 0 do
		i += 1
		local at = from + i // 2 * (if i % 2 == 0 then 1 else -1)
		local big = not swarm and i > guns and left >= HEAVY and rng:next() < State.heavyShare()
		local heavy = if big then Mobs.heavyKind(at) else nil
		left -= if heavy then HEAVY else 1
		local kind = all or heavy or Mobs.packKind(at)
		local armed = i <= guns
		table.insert(coming, {
			heavy = heavy ~= nil,
			gun = armed,
			come = function()
				-- the game moves those with guns, and they don't find the way down
				if armed then
					Mobs.spawnNear(prey or n, "bandit")
				elseif
					not (spawnAbove(at, kind, side, swarm) or spawnAbove(at, kind, -side, swarm))
				then
					Mobs.spawnNear(prey or n, kind, swarm)
				end
			end,
		})
	end
	return i
end

-- Adds a squad around route tile n or a player, one at a time and next to each other. Returns how many
-- are in it.
function Mobs.squad(n: number): number
	local rng = hooks.rng
	local size = math.min(Squads.size(), Mobs.banditRoom(), State.mostMobs() - Mobs.load())
	if size < 2 then
		return 0
	end
	local prey = if rng:next() < Tuning.packHunts then whereOneIs() else nil
	local side = if rng:next() < 0.5 then 1 else -1
	local from = (prey or n) + rng:int(-2, 6)
	local healers = if State.level() >= Mobs.KINDS.healer.level then 1 else 0
	local squad = Squads.new(size + healers)
	local way = if rng:next() < 0.5 then 1 else -1
	-- whether they come over the edge: all of them do, or none
	local above = true
	for i = 1, size + healers do
		local kind = if i > size then "healer" else "raider"
		local at = from + i // 2 * (if i % 2 == 0 then 1 else -1)
		table.insert(coming, {
			heavy = false,
			gun = kind == "raider",
			come = function()
				local mob = above and spawnAbove(at, kind, side)
				if not mob and above and #squad.members == 0 then
					side = -side
					mob = spawnAbove(at, kind, side)
					above = mob ~= nil and mob ~= false
				end
				mob = mob or Mobs.spawnNear(from, kind, false, way)
				squad.coming -= 1
				if mob then
					Squads.join(squad, mob)
				end
			end,
		})
	end
	return size + healers
end

-- Adds a mob on the rim of the canyon around route tile n that stays there, with a clear view of the
-- route. Returns it, or nil when there is no place for one.
function Mobs.perch(n: number, kind: string)
	local rng = hooks.rng
	for _ = 1, 24 do
		local at, side = n + rng:int(-3, 12), if rng:next() < 0.5 then 1 else -1
		local node = Map.node(at)
		local tile = node and Map.tile(node.ix, node.iy)
		local edge = tile and Map.rim(at, side)
		if not edge then
			continue
		end
		local x, y = Map.center(tile.ix, tile.iy)
		-- from the eyes of one there to somebody on the route
		local eye, goal = edge + Vector3(0, 0, 75), Vector3(x, y, tile.top + 60)
		local way = goal - eye
		local far = way:Len()
		local reach = Tuning.rocketTiles * Tuning.tileUnits * 0.9
		if
			far < reach
			and not Game.Raycast(eye, way / far, far, nil, Enum.TraceTarget.WorldStatic)
		then
			local mob = Mobs.spawn(kind, tile, edge)
			if mob then
				mob.over = nil
				return mob
			end
		end
	end
	return nil
end

-- How many are on the rim.
function Mobs.perched(): number
	local n = 0
	for _, mob in mobs do
		n += if Mobs.KINDS[mob.kind].perches then 1 else 0
	end
	return n
end

-- The first route tile from n on, ahead with way 1 and back with -1, where one can appear in the open.
local function unseenFrom(n: number, way: number): number?
	for i = n, n + way * 40, way do
		local node = Map.node(i)
		if node then
			local x, y = Map.center(node.ix, node.iy)
			if unseen(x, y, node.top) then
				return i
			end
		end
	end
	return nil
end

-- Adds an enemy that comes to route tile n: a random one that this level allows, or the kind given. It
-- comes over the edge of the canyon if it can, or else over open ground from way ahead, or from behind with
-- way -1.
function Mobs.spawnNear(n: number, kind: string?, weak: boolean?, way: number?)
	local rng = hooks.rng
	if not kind then
		local names, total = {}, 0
		for name, k in Mobs.KINDS do
			if
				State.level() >= k.level
				and Mobs.weight(name, n) > 0
				and (name ~= "bandit" or not Squads.on() and Mobs.banditRoom() > 0)
			then
				table.insert(names, name)
				total += Mobs.weight(name, n)
			end
		end
		-- a land can have none of them yet
		kind = Mobs.packKind(n)
		table.sort(names)
		local roll = rng:next() * total
		for _, name in names do
			roll -= Mobs.weight(name, n)
			kind = name
			if roll <= 0 then
				break
			end
		end
	end
	-- only those this mod walks find the way down
	if Mobs.KINDS[kind].think and not Mobs.KINDS[kind].boss then
		local side = if rng:next() < 0.5 then 1 else -1
		-- some places have no ledge, or no solid ground yet
		for _ = 1, Tuning.ledgeTries do
			local at = n + rng:int(-1, 8)
			local mob = spawnAbove(at, kind, side, weak) or spawnAbove(at, kind, -side, weak)
			if mob then
				return mob
			end
		end
	end
	way = way or if rng:next() < 0.5 then 1 else -1
	local from = unseenFrom(n, way :: number) or unseenFrom(n, -(way :: number))
	for _ = 1, if from then 30 else 0 do
		local node = Map.node((from :: number) + rng:int(-2, 2))
		local tile = node and Map.tile(node.ix + rng:int(-5, 5), node.iy + rng:int(-5, 5))
		if tile and tile.kind == "open" then
			local x, y = Map.center(tile.ix, tile.iy)
			local mob = unseen(x, y, tile.top) and Mobs.spawn(kind, tile, nil, weak)
			if mob then
				return mob
			end
		end
	end
	return nil
end

-- Adds one enemy between packs, mostly of the horde: around a random player, or around route tile n.
function Mobs.trickle(n: number)
	local rng = hooks.rng
	local prey = if rng:next() < Tuning.packHunts then whereOneIs() else nil
	return Mobs.spawnNear(
		prey or n,
		if rng:next() < State.heavyShare()
			then Mobs.heavyKind(prey or n) or Mobs.packKind(prey or n)
			elseif rng:next() < 0.65 then Mobs.packKind(prey or n)
			else nil
	)
end

-- How many still come.
function Mobs.coming(): number
	return #coming
end

-- Sends some enemies for one player, who is around route tile n, and calls came for each that found room.
function Mobs.hunt(prey, n: number, size: number, came: () -> ())
	for i = 1, size do
		local big = i == 1
			and State.level() >= Mobs.KINDS.brute.level
			and hooks.rng:next() < Tuning.huntHeavy
		local strong = if big then Mobs.heavyKind(n) else nil
		table.insert(coming, {
			heavy = strong ~= nil,
			come = function()
				local mob = Mobs.spawnNear(n, strong or Mobs.packKind(n))
				if mob then
					mob.hunts = prey
					came()
				end
			end,
		})
	end
end

-- Adds one that stays in its place beside route tile n, where it sees the route but isn't in the way, and
-- with nobody close: a gunner in a nest or a sniper on a stand. Returns it, or nil when there is no place
-- for one.
function Mobs.nest(n: number, kind: string)
	local rng = hooks.rng
	local lift = Mobs.KINDS[kind].lift
	-- how many tiles from the route
	local least, most = if lift then 5 else 2, if lift then 12 else 5
	for _ = 1, 16 do
		local node = Map.node(n + rng:int(1, 10))
		local dx, dy = rng:int(-most, most), rng:int(-most, most)
		local tile = node
			and math.max(math.abs(dx), math.abs(dy)) >= least
			and Map.tile(node.ix + dx, node.iy + dy)
		if not tile or tile.kind ~= "open" then
			continue
		end
		local x, y = Map.center(tile.ix, tile.iy)
		local clear = true
		for i = n - 4, n + 16 do
			local other = Map.node(i)
			if
				other
				and math.max(math.abs(other.ix - tile.ix), math.abs(other.iy - tile.iy)) < 2
			then
				clear = false
			end
		end
		for _, c in players() do
			clear = clear and flat(c.position, { x = x, y = y }) > 7 * Tuning.tileUnits
		end
		local route = Map.tile(node.ix, node.iy)
		if clear and route then
			local rx, ry = Map.center(node.ix, node.iy)
			local floor = Vector3(x, y, Map.height(tile, x, y) + (lift or 0))
			local eye = floor + Vector3(0, 0, 80)
			local to = Vector3(rx, ry, Map.height(route, rx, ry) + 60) - eye
			local far = to:Len()
			if not Game.Raycast(eye, to / far, far, nil, Enum.TraceTarget.WorldStatic) then
				local mob = Mobs.spawn(kind, tile, if lift then floor else nil)
				if mob then
					mob.over = nil
				end
				return mob
			end
		end
	end
	return nil
end

function Mobs.clear()
	lures, coming, crew = {}, {}, nil
	aimed, hurtAt = {}, {}
	Squads.clear()
	for i = #mobs, 1, -1 do
		Mobs.remove(mobs[i])
	end
end

function Mobs.start()
	BotAI.Attached:Observe(function(e)
		if e.spawner and e.character then
			adopt(e.character, tostring(e.spawner))
		end
	end)
	-- the way down into the canyon doesn't hurt, and neither do their own jumps and dashes
	Character.Damage:Intercept(function(e)
		for _, mob in mobs do
			local moves = mob.over or mob.air or mob.plan
			if mob.bot == e.entity and moves and not mob.hurting and not e.attackerPlayer then
				e:Cancel()
			end
		end
	end)
	Projectile.Stopped:Where({ projectileType = Assets.rocket }):Observe(function(e)
		Ground.scorch(e.location, 90)
		Mobs.explode(e.location, Tuning.rocketUnits, Tuning.rocketDamage, 450)
	end)
	-- The mode sets how much shots do.
	Weapon.Hit:Intercept(function(e)
		local target = e.hitEntity
		if not target or #mobs == 0 then
			return
		end
		local hit, shooter = nil, nil
		for _, mob in mobs do
			if mob.bot == target then
				hit = mob
			elseif mob.bot == e.attacker then
				shooter = mob
			end
		end
		local amount = e.damage
		if hit then
			local power = hooks.power(e.weaponType, e.attacker)
			local own = not shooter and not hit.dead and fighter(e.attackerPlayer)
			-- the game does the damage itself, so that it counts as the player's hit
			-- a little is left of a hit that doesn't count, so that the game still shows it
			e.damage = if own then math.max(counts(hit, amount * power, e.attacker), 0.1) else 0
			if own and os.clock() - (hit.heardAt or 0) > Tuning.soundGapSeconds then
				hit.heardAt = os.clock()
				local at = target.position
				task.defer(function()
					Assets.sound("chop", at, 0.8, 0.7)
				end)
			elseif not own and not shooter and not hit.dead then
				task.defer(function()
					if hit.bot.alive and not hit.dead then
						Mobs.hurt(hit, amount * power)
					end
				end)
			end
		elseif shooter then
			e.damage = 0
			if shooter.arms and table.find(players(), target) then
				local n, kind = shooter.arms.damage * State.harm(), e.damageType
				task.defer(function()
					if target.alive and not target.dead then
						Mobs.harm(shooter, target, n, kind)
					end
				end)
			end
		end
	end)
	Character.Died:Observe(function(e)
		for _, mob in mobs do
			if mob.bot == e.character then
				return died(mob)
			end
		end
	end)
end

return Mobs
