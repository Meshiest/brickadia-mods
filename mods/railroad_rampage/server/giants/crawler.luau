--!nonstrict
-- The Rim Crawler's fight. It lurks on top of the canyon, peeks over the rim to be shot at, leaps down, and
-- fights beside the train. Every attack shows where it goes before it does harm: a sight line, a ring on the
-- ground, or open jaws. The world around it comes from the hooks, so that a game mode can use its own.

local Pack = require("@lib_ik/server/pack")
local SHAPE = require("./crawler_shape")
local Common = require("./common")
local Ground = require("../ground")
local Surface = require("@lib_ik/server/surface")

local Crawler = {}

export type Hooks = {
	-- the living characters that it can go for
	players: () -> { any },
	-- hurts a character and throws it
	hurt: (any, number, Vector3) -> (),
	-- a place on the floor in the middle of the canyon, so far ahead of the engine, and how far to the side
	floor: (number, number) -> Vector3,
	-- a place behind the edge of the canyon, so far back, and so far ahead of the engine
	rim: (number, number) -> Vector3,
	-- whether there is room for it beside the train at a place
	wide: (Vector3) -> boolean,
	-- the middle of the canyon beside a place
	middle: (Vector3) -> Vector3,
	-- stops the train while it bites, or lets it go again
	hold: (boolean) -> (),
	-- how much health it has against so many players
	health: (number) -> number,
	many: () -> number,
	-- how much of a hit counts
	counts: (any) -> number,
	-- it is gone, and whether players beat it
	died: (Vector3, boolean) -> (),
}

-- how much a hit counts by where it lands, and how much each lamp and leg can take, as a share of its health
local HITS = { hull = 0.6, leg = 1, lamp = 1.5, furnace = 2.5 }
local LAMP, LEG = 0.03, 0.08
-- it ducks when a look over the edge cost it this share
local FLINCH = 0.08
-- how long it lies there after a leg gave way, or after it let go of the train
local STAGGER = 2.5
-- legs that give way sooner than this after the last time don't stop it
local STEADY = 12
-- The gun: how long it winds up, the last part of it without turning, how long it fires, shots a second, how
-- fast they are, what one does, and how quickly it turns meanwhile, in degrees a second
local GUN = {
	warn = 1.4,
	locked = 0.45,
	fires = 3.2,
	rate = 10,
	speed = 1600,
	harm = 14,
	turns = 16,
	far = 3000,
}
-- The stomps: how many in a row, how long each leg is up, the time from one to the next, and how far they
-- reach and what they do
local STOMP = { count = 3, warn = 1.2, gap = 0.75, reach = 190, harm = 45 }
local LEAP = { reach = 300, harm = 60, from = 500, far = 2000 }
-- the bite: how long the jaws are open first, how long it holds on, and what shot at its furnace ends it
local BITE = { warn = 2.2, holds = 9, every = 1.5, loose = 0.1, open = 62 }
-- the pause between attacks, by how angry it is
-- how fast it paces along the rim, and between which places ahead of the engine
local PACE = { speed = 150, from = -550, to = 450 }
local PAUSE = { 1.1, 0.8, 0.5 }
-- how long it goes for one player before it looks for another
local STARE = 7

-- how many pieces break off a leg before it blows up
local CHIPS = 9

local UP = Vector3(0, 0, 1)
local SHOT = "railroad_rampage:projectiles/crawler_shot"
local BOOM = "base:explosions/pipe_bomb"
local SPARK = "railroad_rampage:explosions/flash"
-- when a bolt left a mark last
local markedAt = 0

local bosses = {}
local sound, boom, ring, pound = Common.sound, Common.boom, Common.ring, Common.pound
local flat, wreck = Common.flat, Common.wreck
local function groundAt(p: Vector3): Vector3?
	local hit = Surface.cast(p + UP * 60, -UP, 900)
	return hit and hit.at
end

-- Puts one at a place on the ground, or returns nil when there is none.
function Crawler.new(at: Vector3, hooks: Hooks)
	local health = hooks.health(hooks.many())
	local w = Pack.add(at, 0, SHAPE)
	if not w then
		return nil
	end
	local b = {
		w = w,
		hooks = hooks,
		health = health,
		full = health,
		phase = "climb",
		since = os.clock(),
		peeks = 0,
		-- what it lost since it began to look over the edge, and what its furnace lost during a bite
		peekHurt = 0,
		biteHurt = 0,
		restUntil = 0,
		-- the player that it goes for, until when, and who hurt it last
		mark = nil :: any,
		markUntil = 0,
		angry = nil :: any,
		attack = nil,
		last = "",
		rings = {},
		-- where the gun points
		way = nil :: Vector3?,
		jaws = 8,
		-- by tostring(grid): which leg it is part of
		legOf = {},
		legs = {},
		lamps = {},
		keys = {},
		log = {},
	}
	for i, leg in w.legs do
		b.legs[i] = { left = health * LEG, armor = {}, chips = 0 }
		b.legOf[tostring(leg.thigh)], b.legOf[tostring(leg.shin)] = i, i
		-- all but the long beam in the middle can break off
		for _, grid in { leg.thigh, leg.shin } do
			for _, brick in grid:Bricks() do
				local own = brick.position
				if
					brick.visible
					and #brick.components == 0
					and (math.abs(own.y) > 5 or math.abs(own.z) > 5)
				then
					table.insert(b.legs[i].armor, brick)
				end
			end
		end
	end
	local trim, gun = w.extras[1].grid, w.extras[2].grid
	b.trimKey, b.hullKey = tostring(trim), tostring(w.body)
	for _, brick in trim:Bricks() do
		if brick.position.x > 260 then
			table.insert(b.lamps, { brick = brick, left = health * LAMP })
		end
	end
	for _, brick in gun:Bricks() do
		if brick.position.x > 1000 then
			b.sight = brick
		end
	end
	for _, g in w.spawned.entities do
		b.keys[tostring(g)] = true
	end
	table.insert(bosses, b)
	return b
end

local function to(b, phase: string, now: number)
	b.phase, b.since, b.there = phase, now, nil
	b.lean = nil
	if phase == "peek" then
		b.peeks += 1
		b.peekHurt = 0
	end
end

local function note(b, what: string)
	table.insert(b.log, { at = os.clock(), what = what, health = b.health })
end

-- Turns the gun toward a point by at most so many degrees. Returns how far off it still is. It keeps its way
-- in the world, whatever the body under it does.
local function aim(b, at: Vector3?, most: number): number
	local gun = b.w.extras[2]
	local body = b.w.body.transform.rotation
	local off = 0
	b.way = b.way or body:Forward()
	if at then
		local want = (at - gun.grid.position - body:Up() * 30):Normalized()
		local turn = Quat.FromTo(b.way, want)
		local angle = math.deg(turn:Angle())
		local share = if angle > most then most / angle else 1
		if angle > 0.01 then
			b.way =
				Quat.FromAxisAngle(turn:Axis(), math.rad(angle * share)):Rotate(b.way):Normalized()
		end
		off = angle * (1 - share)
	end
	local own = body:Unrotate(b.way)
	local pitch = math.deg(math.atan2(own.z, math.sqrt(own.x * own.x + own.y * own.y)))
	gun.joint.targetRotation =
		Rotator(math.clamp(pitch, -75, 60), math.deg(math.atan2(own.y, own.x)), 0)
	return off
end

-- Whether nothing of the land is between two points.
local function open(from: Vector3, at: Vector3): boolean
	local way = at - from
	local far = way:Len()
	return far < 60
		or not Game.Raycast(from, way:Normalized(), far - 40, nil, Enum.TraceTarget.WorldStatic)
end

-- Whether its gun has a clear shot at a character.
local function sees(b, c): boolean
	local gun = b.w.extras[2].grid
	return open(gun.position + b.w.body.transform.rotation:Up() * 30, c.position)
end

-- How far back from the rim it has to stand up there to have a clear shot at somebody: the highest place
-- that does.
local function perch(b, side: number): number
	for back = 0, -1000, -100 do
		local ground = Surface.cast(b.hooks.rim(back, side) + UP * 600, -UP, 2600)
		if ground then
			for _, c in b.hooks.targets() do
				if open(ground.at + UP * 200, c.position) then
					return back
				end
			end
		end
	end
	return -650
end

local function legsLeft(b): number
	return #b.legs - (b.broken or 0)
end

local function living(c): boolean
	return c and c.alive and not c.dead
end

-- How angry it is: 0, then 1 once it lost a third of its health, and 2 for the last third.
local function anger(b): number
	return if b.health < b.full / 3 then 2 elseif b.health < b.full * 2 / 3 then 1 else 0
end

local function finish(b, now: number, rest: number?)
	if b.sight and b.sight.alive then
		b.sight.visible = false
	end
	for i in b.w.legs do
		b.w:reach(i, nil)
	end
	if b.attack and b.attack.name == "bite" then
		b.hooks.hold(false)
	end
	b.attack = nil
	b.restUntil = now + (rest or PAUSE[anger(b) + 1] * (0.7 + math.random() * 0.6))
end

local function stagger(b, now: number)
	finish(b, now, STAGGER + 0.3)
	b.staggerUntil = now + STAGGER
	b.steadyUntil = now + STEADY
	note(b, "stagger")
	sound("BOSA_Materials_Metal_Screech_Randomized", b.w.at, 1.5, 0.4)
	sound("BOSA_Destruction_Burst", b.w.at, 1.2, 0.5)
end

local ATTACKS = {}

function ATTACKS.gun(b, a, now: number, dt: number)
	local spent = now - a.began
	local gun = b.w.extras[2].grid
	if not a.warned then
		a.warned = true
		b.sight.visible = true
		sound("BOSA_Materials_Metal_Slide_Randomized", gun.position, 1.2, 0.6)
	end
	local prey = a.prey
	local there = prey.alive and not prey.dead and prey.position
	local clear = there and sees(b, prey)
	if clear then
		a.seenAt = now
	elseif now - (a.seenAt or a.began) > 1 then
		-- whoever it was after got behind something
		return finish(b, now, 0.5)
	end
	if not a.fireAt then
		-- it winds up until it is on target, and then stops turning for a moment before it fires
		local off = if there then aim(b, there, 110 * dt) else 0
		if not there or spent > 4.5 then
			return finish(b, now, 0.5)
		elseif spent > GUN.warn - GUN.locked and off < 2 and clear then
			a.fireAt = now + GUN.locked
			sound("BOSA_Materials_Metal_Impact_Randomized", gun.position, 1.3, 1.6)
		end
		return
	elseif now < a.fireAt then
		aim(b, nil, 0)
		return
	elseif now > a.fireAt + GUN.fires or not there then
		return finish(b, now)
	end
	b.sight.visible = false
	local blind = true
	for _, lamp in b.lamps do
		blind = blind and lamp.gone
	end
	aim(b, there, (GUN.turns + 4 * anger(b)) * dt * (if blind then 0.5 else 1))
	if clear and now >= (a.nextShot or 0) then
		a.nextShot = now + 1 / GUN.rate
		local t = gun.transform
		local way = t.rotation:Rotate(Vector3(1, 0, 0))
		-- the barrel shakes while it walks, and what it fires doesn't
		if way:Dot(b.way) > 0.95 then
			way = b.way
		end
		local from = t.position + t.rotation:Rotate(Vector3(195, 0, 30))
		-- past its own legs and body, which may be right in front of the gun
		local reach = math.clamp(there:Dist(from) - 150, 0, 700)
		local past = 0
		local own = { b.w.body, b.w.extras[1].grid }
		for _, leg in b.w.legs do
			table.insert(own, leg.thigh)
			table.insert(own, leg.shin)
		end
		for _, grid in own do
			if grid.alive then
				-- looks back from out there, to find where the grid ends
				local place = grid.transform
				local back = place.rotation:Unrotate(way * -1)
				local hit = grid:Raycast(place:InverseTransformPos(from + way * reach), back, reach)
				if hit then
					past = math.max(past, reach - hit.distance + 20)
				end
			end
		end
		from += way * past
		Projectile.Spawn(assert(Content.Projectile.Get(SHOT)), from, way * GUN.speed)
		sound("BOSA_Materials_Deep_Metal_Impact_Randomized", gun.position, 0.6, 1.8)
	end
end

-- Who is near enough for a stomp, each in turn.
local function underfoot(b, turn: number)
	local near = {}
	for _, c in b.hooks.targets() do
		if c.position:Dist(b.w.at) < 700 then
			table.insert(near, c)
		end
	end
	return if #near > 0 then near[(turn - 1) % #near + 1] else nil
end

-- One leg after another comes down where somebody is, each on its own ring.
function ATTACKS.stomp(b, a, now: number)
	local w = b.w
	a.steps = a.steps or {}
	local count = STOMP.count + anger(b)
	if #a.steps < count and now >= (a.nextStep or 0) then
		a.nextStep = now + STOMP.gap - 0.08 * anger(b)
		local who = if #a.steps == 0 then a.prey else underfoot(b, #a.steps)
		local on = living(who) and who.position
		if on and #a.steps > 0 then
			-- a little ahead of somebody who runs
			local v = who.velocity
			on += Vector3(v.x, v.y, 0) * 0.3
		end
		local at = on and groundAt(on)
		local best, pick = math.huge, nil
		for i, leg in w.kind.legs do
			local busy = b.legs[i].broken
			for _, step in a.steps do
				busy = busy or (step.leg == i and not step.done)
			end
			if at and not busy then
				local hip = w.at + w.turned:Rotate(Vector3(leg.rest.x, leg.rest.y, 0) * 0.5)
				local d = math.abs(flat(hip, at) - 330)
				if d < best then
					pick, best = i, d
				end
			end
		end
		if at and pick then
			table.insert(a.steps, { leg = pick, at = at, began = now })
			ring(b, at, false, STOMP.warn)
			sound("BOSA_Materials_Metal_Screech_Randomized", w.at, 1.2, 0.7 + 0.1 * #a.steps)
		elseif #a.steps == 0 then
			return finish(b, now, 0.3)
		else
			table.insert(a.steps, { done = true })
		end
	end
	local all = #a.steps >= count
	for _, step in a.steps do
		if step.done then
			continue
		end
		all = false
		local spent = now - step.began
		if b.legs[step.leg].broken then
			step.done = true
		elseif spent < STOMP.warn - 0.12 then
			w:reach(step.leg, step.at + UP * 430, 9)
		elseif spent < STOMP.warn then
			w:reach(step.leg, step.at, 40)
		elseif not step.hit then
			step.hit = true
			pound(b, step.at, STOMP.reach, STOMP.harm)
		elseif spent > STOMP.warn + 0.3 then
			step.done = true
			w:reach(step.leg, nil)
		end
	end
	if all then
		finish(b, now)
	end
end

-- Jumps on somebody, and once it is angry right on to the next one.
function ATTACKS.leap(b, a, now: number)
	local w = b.w
	if not a.at then
		local at = living(a.prey) and groundAt(a.prey.position)
		if not at or not w:leap(at, 450) then
			return finish(b, now, 0.3)
		end
		a.at = at
		a.jumps = (a.jumps or 0) + 1
		-- about how long it is until it lands: the crouch and the way
		ring(b, at, true, 2.25)
		sound("BOSA_Materials_Metal_Screech_Randomized", w.at, 1.5, 0.5)
	elseif not w.leaping then
		if not a.landed then
			a.landed = now
			pound(b, a.at, LEAP.reach, LEAP.harm)
		elseif a.jumps > anger(b) or legsLeft(b) < 4 then
			finish(b, now)
		elseif now > a.landed + 0.4 then
			local near = {}
			for _, c in b.hooks.targets() do
				if c.position:Dist(w.at) < LEAP.far then
					table.insert(near, c)
				end
			end
			if #near == 0 then
				return finish(b, now)
			end
			a.prey, a.at, a.landed = near[math.random(#near)], nil, nil
		end
	end
end

function ATTACKS.bite(b, a, now: number)
	local w = b.w
	local engine = b.hooks.floor(0, 0)
	-- in front of the engine, which its jaws reach from there
	w.goal, w.face, w.crouch = b.hooks.floor(500, 0), engine, 0
	if not a.ready then
		if
			flat(w.at, w.goal) < 130
			and w.turned:Forward():Dot((engine - w.at):Normalized()) > 0.75
		then
			a.ready = now
			b.biteHurt = 0
			sound("BOSA_Materials_Metal_Screech_Randomized", w.at, 1.8, 0.45)
			note(b, "jaws open")
		elseif now - a.began > 9 then
			finish(b, now, 0.5)
		end
		return
	end
	local spent = now - a.ready
	-- up on its legs, so that its face can be shot at from the train
	w.crouch = -0.4
	if b.biteHurt > b.full * BITE.loose then
		return stagger(b, now)
	elseif spent < BITE.warn then
		b.jawsTo = BITE.open
	elseif spent < BITE.warn + BITE.holds then
		if not a.held then
			a.held = true
			b.hooks.hold(true)
			note(b, "bite")
			sound("BOSA_Materials_Deep_Metal_Impact_Randomized", engine, 1.6, 0.6)
		end
		if now >= (a.nextBite or 0) then
			a.nextBite = now + BITE.every
			-- it only holds the train, and doesn't hurt it
			sound("BOSA_Materials_Metal_Slide_Randomized", engine, 1, 0.5)
		end
		-- it chews
		b.jawsTo = 6 + 8 * math.abs(math.sin(now * 5))
	else
		finish(b, now)
	end
end

-- A character at the right distance: the one that it goes for, or else any other.
local function prey(b, from: number, far: number, seen: boolean?)
	local near = {}
	local mark = b.mark
	if mark and mark.alive and not mark.dead and table.find(b.hooks.targets(), mark) then
		local d = mark.position:Dist(b.w.at)
		if d >= from and d <= far and (not seen or sees(b, mark)) then
			return mark
		end
	end
	for _, c in b.hooks.targets() do
		local d = c.position:Dist(b.w.at)
		if d >= from and d <= far and (not seen or sees(b, c)) then
			table.insert(near, c)
		end
	end
	return if #near > 0 then near[math.random(#near)] else nil
end

-- The player that it goes for and points its body at. It stays with one for a while, and then it is the turn of
-- whoever hurt it last, or of another one near it.
local function target(b, now: number)
	local mark = b.mark
	if
		living(mark)
		and (now < b.markUntil or b.attack)
		and mark.position:Dist(b.w.at) < 3500
		and (b.attack or table.find(b.hooks.targets(), mark))
	then
		return mark
	end
	local angry = b.angry
	b.angry = nil
	if not living(angry) or angry == mark or not table.find(b.hooks.targets(), angry) then
		local others = {}
		for _, c in b.hooks.targets() do
			if c ~= mark and c.position:Dist(b.w.at) < 3000 then
				table.insert(others, c)
			end
		end
		angry = if #others > 0 then others[math.random(#others)] else prey(b, 0, 3000)
	end
	b.mark, b.markUntil = angry, now + STARE
	return angry
end

local function begin(b, name: string, who, now: number)
	if who then
		b.mark, b.markUntil = who, now + STARE
	end
	b.attack = { name = name, began = now, prey = who }
	b.last = name
	note(b, name)
end

-- Picks an attack that somebody is in the right place for, and not the last one again if there is another.
function Crawler.choose(b, now: number)
	local can = {}
	local function add(name: string, from: number, far: number, seen: boolean?)
		local who = prey(b, from, far, seen)
		if who then
			table.insert(can, { name = name, who = who })
		end
	end
	-- one that drags itself can only shoot
	local lame = b.w:lame() > 0.3
	if legsLeft(b) > 2 and not lame then
		add("stomp", 0, 620)
	end
	if legsLeft(b) > 3 and not lame then
		add("leap", LEAP.from, LEAP.far)
	end
	add("gun", 350, GUN.far, true)
	if legsLeft(b) > 2 and not lame and flat(b.w.at, b.hooks.floor(480, 0)) < 900 then
		table.insert(can, { name = "bite" })
	end
	if #can == 0 then
		return
	elseif #can > 1 then
		for i = #can, 1, -1 do
			if can[i].name == b.last then
				table.remove(can, i)
			end
		end
	end
	local pick = can[math.random(#can)]
	begin(b, pick.name, pick.who, now)
end

-- Starts an attack at once, for tests.
function Crawler.force(b, name: string, who)
	finish(b, os.clock(), 0)
	begin(b, name, who, os.clock())
end

local function fight(b, now: number, dt: number)
	local w = b.w
	w.grounded, w.sidle = true, true
	-- where the canyon is narrow it hangs between the walls, above the train
	local lame = w:lame() > 0.3
	-- one that drags itself stays on the ground beside the train
	local wide = lame or b.hooks.wide(w.at)
	if b.staggerUntil then
		w.goal = if wide then w.at else b.hooks.middle(w.at)
		w.crouch, b.jawsTo = 0.4, 30
		if now < b.staggerUntil then
			return
		end
		b.staggerUntil = nil
	end
	w.crouch = if lame or legsLeft(b) < 3 then 0.4 elseif wide then 0 else -0.8
	local near = target(b, now)
	w.face = if near then near.position else b.hooks.floor(0, 0)
	if b.attack then
		if b.attack.name ~= "bite" then
			-- it stays where it began, in the middle where the canyon is narrow
			b.attack.stand = b.attack.stand or if wide then w.at else b.hooks.middle(w.at)
			w.goal = if b.attack.fireAt then w.at else b.attack.stand
			if living(b.attack.prey) then
				w.face = b.attack.prey.position
			end
		end
		ATTACKS[b.attack.name](b, b.attack, now, dt)
	elseif now > b.restUntil and not b.calm then
		Crawler.choose(b, now)
	else
		-- it prowls beside the train, or over it where the canyon is narrow
		local ahead = 150 + 200 * math.sin(now / 4)
		if lame then
			local beside = if w.at.y < b.hooks.middle(w.at).y then -270 else 270
			w.goal, w.crouch = b.hooks.floor(ahead, beside), 0.4
		elseif wide and b.hooks.wide(b.hooks.floor(ahead, 0)) then
			w.goal = b.hooks.floor(ahead, 470)
		else
			w.goal = b.hooks.floor(-250, 0)
			w.crouch = if legsLeft(b) < 3 then 0.4 else -0.8
		end
	end
end

local function lurk(b, now: number, dt: number)
	local w = b.w
	local peek = b.phase == "peek"
	-- it never stops walking up there: sideways along the rim, with its face to the canyon
	w.grounded, w.sidle = false, true
	b.along = b.along or 200
	b.pacing = b.pacing or -1
	local goal = w.goal
	if not goal or flat(w.at, goal) < 420 then
		b.along += b.pacing * PACE.speed * dt
	end
	if b.along < PACE.from then
		b.pacing = 1
	elseif b.along > PACE.to then
		b.pacing = -1
	end
	if now >= (b.perchAt or 0) then
		b.perchAt = now + 0.4
		b.perch = perch(b, b.along)
	end
	local want = if peek
		then math.max(b.perch - (b.lean or 0), -1100)
		else math.min(b.perch + 600, 650)
	b.back = b.back or want
	b.back += math.clamp(want - b.back, -300 * dt, 300 * dt)
	w.goal = b.hooks.rim(b.back, b.along + b.pacing * 250)
	local seen = target(b, now)
	w.face = if seen then seen.position else b.hooks.floor(-200, 0)
	local there = flat(w.at, w.goal) < 480 and math.abs(want - b.back) < 60
	b.there = if there then b.there or now else b.there
	w.crouch = if there and b.phase == "hide" then 0.4 else 0
	local spent = if b.there then now - b.there else 0
	local late = now - b.since > (if b.phase == "climb" then 45 else 16)
	if peek then
		-- one burst from up there
		if b.attack then
			ATTACKS.gun(b, b.attack, now, dt)
		elseif spent > 1 and not b.shotAt[b.peeks] then
			local who = prey(b, 0, GUN.far, true)
			if not who then
				-- it leans out further until it has somebody in sight
				b.lean = (b.lean or 0) + 160 * dt
			elseif spent > 1.5 then
				b.shotAt[b.peeks] = true
				begin(b, "gun", who, now)
			end
		end
		-- it doesn't duck before it had its burst
		local flinched = b.shotAt[b.peeks] and not b.attack and b.peekHurt > b.full * FLINCH
		if flinched then
			note(b, "flinch")
			sound("BOSA_Materials_Metal_Screech_Randomized", w.at, 1.4, 0.9)
		end
		if
			flinched
			or (spent > (if b.shotAt[b.peeks] then 6.5 else 9) and not b.attack)
			or late
		then
			finish(b, now, 0)
			-- after two looks it comes down
			to(b, if b.peeks >= 2 then "leap" else "hide", now)
		end
	elseif b.phase == "hide" then
		if spent > 2 or late then
			to(b, "peek", now)
		end
	elseif there or late then
		to(b, "hide", now)
	end
end

local function enter(b, now: number)
	local w = b.w
	if not b.entered then
		local at = groundAt(
			b.hooks.floor(330, if b.hooks.wide(b.hooks.floor(330, 0)) then 470 else 0) + UP * 100
		)
		if at and w:leap(at, 250) then
			b.entered = at
			ring(b, at, true, 2.85)
			note(b, "leaps in")
			sound("BOSA_Materials_Metal_Screech_Randomized", w.at, 2, 0.4)
		end
	elseif not w.leaping then
		pound(b, b.entered, LEAP.reach, LEAP.harm)
		b.restUntil = now + 2
		to(b, "fight", now)
	end
end

-- The end: blasts all over it, and then a big one that it is gone in. Nothing of it breaks, since pieces
-- that big would lie on the track and on the players.
local function die(b, now: number)
	local w = b.w
	w.goal, w.face, w.grounded, w.crouch, b.jawsTo = w.at, nil, true, 0.44, 45
	if not b.plates then
		b.plates = {}
		for _, grid in { w.body, w.extras[1].grid, w.extras[2].grid } do
			for _, brick in grid:Bricks() do
				if brick.visible and math.abs(brick.position.y) > 20 then
					table.insert(b.plates, brick)
				end
			end
		end
	end
	if now > (b.nextBoom or 0) then
		b.nextBoom = now + 0.25
		local brick = b.plates[math.random(#b.plates)]
		if brick.alive then
			local p = brick.position
			boom(BOOM, brick.grid.transform:TransformPos(Vector3(p.x, p.y, p.z)), 0.7)
		end
		sound("BOSA_Destruction_Burst", w.at, 1, 0.7 + math.random() * 0.5)
	end
	if now - b.since > 3 then
		local at = w.body.position
		for i = 1, 5 do
			boom(BOOM, at + w.turned:Rotate(Vector3(i * 90 - 290, 0, 40)), 2.6)
		end
		sound("BOSA_Destruction_Sub_Hit", at, 2, 0.4)
		sound("BOSA_Destruction_Metal_Break", at, 2, 0.5)
		Crawler.delete(b)
		b.hooks.died(at, true)
	end
end

-- How far from the engine it may be, and how long it may stay that far before the fight is over.
local FAR, LOST = 3200, 12

-- Whether it is over because the train left it behind, or the ground under it went away. It tries to
-- leap back to the train first.
local function strayed(b, now: number): boolean
	local at, engine = b.w.at, b.hooks.floor(0, 0)
	local off = math.max(math.abs(at.x - engine.x), math.abs(at.y - engine.y))
	if off < FAR and at.z > engine.z - FAR then
		b.lostAt = nil
		return false
	end
	b.lostAt = b.lostAt or now
	if now - b.lostAt > LOST then
		b.hooks.hold(false)
		Crawler.delete(b)
		b.hooks.died(at, false)
		return true
	end
	if b.phase ~= "leap" then
		finish(b, now, 0)
		b.entered = nil
		to(b, "leap", now)
	end
	return false
end

-- Moves one on by one tick.
function Crawler.tick(b, now: number, dt: number)
	Common.rings(b, now)
	if b.over then
		return
	elseif b.w.dropped or not b.w:alive() then
		-- also when an error stopped its legs
		Crawler.delete(b)
		b.hooks.hold(false)
		return b.hooks.died(b.w.at, false)
	elseif b.phase ~= "die" and strayed(b, now) then
		return
	end
	b.shotAt = b.shotAt or {}
	if not b.attack or b.attack.name ~= "gun" then
		aim(b, b.w.at + b.w.turned:Rotate(Vector3(2000, 0, 200)), 90 * dt)
	end
	b.jawsTo = 8
	if b.phase == "die" then
		die(b, now)
	elseif b.phase == "fight" then
		fight(b, now, dt)
	elseif b.phase == "leap" then
		enter(b, now)
	else
		lurk(b, now, dt)
	end
	if b.over then
		return
	end
	b.jaws += (b.jawsTo - b.jaws) * (1 - math.exp(-dt * (if b.jawsTo < b.jaws then 18 else 5)))
	for i, side in { -1, 1 } do
		b.w.extras[2 + i].joint.targetRotation = Rotator(0, side * b.jaws, 0)
	end
	-- a leg that gave way makes it slower
	local kind = b.w.kind
	local pace = SHAPE.speed * (1 - 0.14 * (b.broken or 0))
	if kind.speed ~= pace then
		b.w.kind = table.clone(kind)
		b.w.kind.speed = pace
	end
end

-- Hurts it where a shot landed: "hull", "leg", "lamp", or "furnace". which is the leg or lamp.
function Crawler.hurt(b, where: string, amount: number, which: number?, at: Vector3?, by: any?)
	if b.over or b.phase == "die" then
		return
	end
	local now = os.clock()
	local more = if where == "furnace" and b.staggerUntil then 1.4 else 1
	local harm = amount * HITS[where] * more
	b.health -= harm
	b.angry = by or b.angry
	b.peekHurt += harm
	if where == "furnace" or where == "lamp" then
		b.biteHurt += harm
	end
	local spot = at or b.w.at
	if now > (b.sparkAt or 0) then
		b.sparkAt = now + 0.08
		boom(SPARK, spot, if where == "hull" then 0.2 else 0.5)
		sound(
			"BOSA_Materials_Metal_Impact_Randomized",
			spot,
			0.7,
			if where == "hull" then 0.8 else 1.7
		)
	end
	local lamp = where == "lamp" and which and b.lamps[which]
	if lamp and not lamp.gone then
		lamp.left -= harm
		if lamp.left <= 0 then
			lamp.gone = true
			lamp.brick.visible = false
			note(b, "lamp out")
			sound("BOSA_Destruction_Burst", spot, 0.8, 1.8)
		end
	end
	local leg = where == "leg" and which and b.legs[which]
	if leg and not leg.broken then
		leg.left -= harm
		local chips = math.floor((1 - leg.left / (b.full * LEG)) * (CHIPS + 1))
		while leg.chips < math.min(chips, CHIPS) do
			leg.chips += 1
			Common.chip(leg.armor, spot, 0.35)
		end
		if leg.left <= 0 then
			leg.broken = true
			b.broken = (b.broken or 0) + 1
			note(b, "leg off")
			sound("BOSA_Destruction_Burst", spot, 1.4, 0.7)
			wreck(b.w:lose(which))
			if
				b.phase == "fight"
				and not b.w.leaping
				and b.health > 0
				and now > (b.steadyUntil or 0)
			then
				stagger(b, now)
			end
		end
	end
	if b.health <= 0 then
		b.health = 0
		finish(b, now, 0)
		note(b, "dies")
		to(b, "die", now)
	end
end

-- What a brick of it counts as, and which leg or lamp it is.
function Crawler.part(b, brick): (string, number?)
	local key = tostring(brick.grid)
	if b.legOf[key] then
		return "leg", b.legOf[key]
	elseif key == b.trimKey and brick.position.x > 230 then
		for i, lamp in b.lamps do
			local p, q = lamp.brick.position, brick.position
			if math.abs(p.y - q.y) < 5 and math.abs(p.z - q.z) < 5 then
				return "lamp", i
			end
		end
	elseif key == b.hullKey and brick.position.x > 195 then
		return "furnace"
	end
	return "hull"
end

-- Takes it away.
function Crawler.delete(b)
	b.over = true
	b.w:delete()
end

function Crawler.all()
	return table.clone(bosses)
end

function Crawler.start()
	Weapon.Hit:Intercept(function(e)
		local key = e.hitBrick and tostring(e.hitBrick.grid)
		for _, b in bosses do
			if key and b.keys[key] and not b.over then
				local amount, brick, at = b.hooks.counts(e), e.hitBrick, e.location
				e.damage = 0
				local by = e.attackerPlayer
				if amount > 0 then
					task.defer(function()
						if brick.alive then
							local where, which = Crawler.part(b, brick)
							Crawler.hurt(b, where, amount, which, at, by.character)
						end
					end)
				end
				return
			end
		end
	end)
	Projectile.Stopped:Where({ projectileType = Content.Projectile.Get(SHOT) }):Observe(function(e)
		local c = e.hitEntity
		for _, b in bosses do
			if c and table.find(b.hooks.players(), c) then
				b.hooks.hurt(c, GUN.harm, Vector3(0, 0, 0))
				return
			end
		end
		-- one mark for a few bolts, which land close together
		local now = os.clock()
		if now > markedAt + 0.25 then
			markedAt = now
			Ground.scorch(e.location, 45)
		end
	end)
	local last = os.clock()
	task.every(0, function()
		local now = os.clock()
		local dt = math.min(now - last, 0.1)
		last = now
		for i = #bosses, 1, -1 do
			local b = bosses[i]
			local ok, e = pcall(Crawler.tick, b, now, dt)
			if not ok then
				-- it would fail again every tick
				print(e)
				Crawler.delete(b)
				b.hooks.died(b.w.at, false)
			end
			if b.over and #b.rings == 0 then
				table.remove(bosses, i)
			end
		end
	end)
end

return Crawler
