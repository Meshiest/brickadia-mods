--!nonstrict
-- The Boiler Baron's fight. He walks ahead of the train and hits hard: a piece of track for a hammer, a claw, his
-- feet, and coal from his chimneys. Each attack shows where it goes first. All of them build up steam, and when
-- the pressure is too high he has to let it off with his firebox open, which is when to shoot at that.
local Common = require("./common")
local Model = require("./model")
local Mover = require("./mover")
local Ground = require("../ground")
local Map = require("../map")
local Assets = require("../assets")
local Surface = require("@lib_ik/server/surface")

local Baron = {}

local sound, boom, flat = Common.sound, Common.boom, Common.flat
local UP = Vector3(0, 0, 1)
local SPARK = "railroad_rampage:explosions/flash"

-- how much a hit counts by where it lands
local HITS = { body = 0.6, firebox = 1.2, open = 2, limb = 1, chimney = 1.5 }
-- how much each leg, arm, and chimney can take, as a share of his health
local LIMB, CHIMNEY = 0.13, 0.05
-- which limb each part belongs to
local LIMBS = {
	["right thigh"] = "right leg",
	["right shin"] = "right leg",
	["right foot"] = "right leg",
	["left thigh"] = "left leg",
	["left shin"] = "left leg",
	["left foot"] = "left leg",
	["right arm"] = "claw",
	["right hand"] = "claw",
	["claw"] = "claw",
	["left arm"] = "hammer",
	["left hand"] = "hammer",
	["track"] = "hammer",
}
-- how many pieces break off a limb before it gives way
local CHIPS = 6

-- The attacks. steam is how much pressure each one adds, and warn how long it shows where it goes.
-- side is how far the hammer is beside him, and it reaches from near to far ahead of him.
local HAMMER = { steam = 0.27, harm = 65, near = 330, far = 1050, half = 95, side = 250 }
local SWEEP =
	{ steam = 0.22, harm = 40, warn = 1.3, takes = 0.5, ahead = 520, aside = 500, wide = 75 }
local STOMP = { steam = 0.18, harm = 50, warn = 1.35, reach = 240 }
local COAL = { steam = 0.28, harm = 35, flies = 1.6, reach = 130, most = 5, boiling = 8 }
-- far is how far away the claw can come down, and reach how far around that it hurts
local GRAB = { steam = 0.22, harm = 45, warn = 1.2, falls = 0.16, far = 470, reach = 130 }
local VENT, DOWN = 5, 3.5
-- the pause between two attacks, and in the last third of his health
local PAUSE, BOILING = 1.3, 0.6
-- how much longer that is for somebody alone, who gets all of his attacks
local ALONE = 1.2
-- and after the same attack as before, when nothing else gets to them
local SAME = 2
-- how close somebody has to be for a stomp
local NEAR = 430
-- how high above his feet somebody is safe from all but his coal
local HIGH = 220

local fights = {}
-- what went wrong last
local failed = nil

local function living(c): boolean
	return c and c.alive and not c.dead
end

local function boiling(b): boolean
	return b.health < b.full / 3
end

local function wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function note(b, what: string)
	table.insert(b.log, { at = os.clock(), what = what, health = b.health })
end

-- The ground below a place, which may be a brick that somebody stands on.
local function groundAt(at: Vector3): Vector3?
	local hit = Surface.cast(at + UP * 60, -UP, 900)
	return hit and hit.at
end

-- Puts a sign on the ground that shows where an attack will land.
local function mark(b, name: string, at: Vector3, yaw: number, seconds: number)
	local ground = groundAt(at) or at
	Common.mark(b, name, ground + UP * 4, yaw, seconds)
	return ground
end

function Baron.new(at: Vector3, hooks)
	local many = hooks.many()
	local health = hooks.health(many)
	local m = Mover.new(at)
	if not m then
		return nil
	end
	local b = {
		m = m,
		hooks = hooks,
		health = health,
		full = health,
		many = many,
		phase = "come",
		since = os.clock(),
		steam = 0,
		attack = nil :: any,
		last = "",
		restUntil = 0,
		mark = nil :: any,
		markUntil = 0,
		angry = nil :: any,
		rings = {},
		flying = {},
		puffs = {},
		puffAt = 0,
		log = {},
		partOf = {},
		limbs = {},
		chimneys = {},
		bars = {},
		hat = {},
		plates = {},
		voices = {},
	}
	for _, name in { "right leg", "left leg", "claw", "hammer" } do
		b.limbs[name] = { left = health * LIMB, armor = {}, chips = 0 }
	end
	for i = 1, 2 do
		b.chimneys[i] = { left = health * CHIMNEY, bricks = {} }
	end
	for name, grid in m.model.parts do
		b.partOf[tostring(grid)] = name
		local limb = b.limbs[LIMBS[name]]
		if limb and name ~= "track" and name ~= "claw" then
			for _, brick in grid:Bricks() do
				local p = brick.position
				-- all but the beam in the middle can break off
				if
					brick.visible
					and #brick.components == 0
					and (math.abs(p.y) > 5 or math.abs(p.z) > 5)
				then
					table.insert(limb.armor, brick)
				end
			end
		end
	end
	for _, brick in m.model.parts.body:Bricks() do
		local voice = Component.AudioEmitter:Get(brick)
		if voice then
			table.insert(b.voices, voice)
		elseif brick.visible then
			local p = m.model:built(brick)
			local where, i = Baron.spot(p)
			if where == "chimney" then
				table.insert(b.chimneys[i].bricks, brick)
			elseif p.x > 149 and p.x < 157 and p.z > 470 and p.z < 520 and math.abs(p.y) < 45 then
				table.insert(b.bars, brick)
			elseif p.z > 818 and math.abs(p.x) < 90 then
				table.insert(b.hat, brick)
			elseif where == "body" and (math.abs(p.x) > 100 or math.abs(p.y) > 100) then
				table.insert(b.plates, brick)
			end
		end
	end
	table.insert(fights, b)
	return b
end

-- What a place on his body counts as, and which chimney it is.
function Baron.spot(p: Vector3): (string, number?)
	if p.x > 138 and p.z > 440 and p.z < 540 and math.abs(p.y) < 75 then
		return "firebox"
	elseif p.x < -148 and p.z > 598 then
		return "chimney", if p.y > 0 then 1 else 2
	end
	return "body"
end

local function whistle(b, seconds: number)
	for _, voice in b.voices do
		voice.enabled = true
	end
	task.delay(seconds, function()
		if b.m.model:alive() then
			for _, voice in b.voices do
				voice.enabled = false
			end
		end
	end)
end

local function to(b, phase: string, now: number)
	b.phase, b.since, b.did = phase, now, nil
	note(b, phase)
end

-- Ends an attack. With some steam it also adds that much pressure.
local function finish(b, now: number, steam: number?, rest: number?)
	local a, m = b.attack, b.m
	b.attack = nil
	local foot = m.stomp and m.feet.list[m.stomp.i]
	if foot then
		-- a stomp that was cut short
		foot.now = foot.at
	end
	m.still, m.bend, m.reach, m.turning, m.stomp = false, 0, nil, nil, nil
	b.steam += steam or 0
	b.restUntil = now
		+ (
			rest
			or (if boiling(b) then BOILING else PAUSE)
				* (if b.hooks.many() < 2 then ALONE else 1)
				* (if a and a.same then SAME else 1)
				* (0.7 + math.random() * 0.6)
		)
end

-- Down on his knees for a moment.
local function kneel(b, now: number)
	finish(b, now)
	b.m.blowAt, b.m.struck = 0, nil
	to(b, "down", now)
	sound("BOSA_Materials_Metal_Screech_Randomized", b.m.at, 1.6, 0.35)
	sound("BOSA_Destruction_Burst", b.m.at, 1.3, 0.5)
end

-- Who he goes for: often whoever hurt him last, and otherwise anyone in reach.
local function target(b, now: number)
	local all = b.hooks.targets()
	if living(b.mark) and now < b.markUntil and table.find(all, b.mark) then
		return b.mark
	end
	local list = {}
	for _, c in all do
		if c.position:Dist(b.m.at) < 3200 then
			table.insert(list, c)
		end
	end
	b.mark = nil
	if #list > 0 then
		local angry = b.angry
		b.mark = if living(angry)
				and table.find(list, angry)
				and math.random() < 0.4
			then angry
			else list[math.random(#list)]
		b.markUntil = now + 7
	end
	return b.mark
end

local function angleTo(b, at: Vector3): number
	return math.atan2(at.y - b.m.at.y, at.x - b.m.at.x)
end

-- Whether both of his feet are on the ground.
local function settled(b): boolean
	for _, foot in b.m.feet.list do
		if foot.began then
			return false
		end
	end
	return b.m.going:Len() < 15
end

local ATTACKS = {}

function ATTACKS.hammer(b, a, now: number, dt: number)
	local m = b.m
	m.still = true
	if not a.blow then
		if not living(a.prey) then
			return finish(b, now, 0, 0.3)
		end
		local d = math.max(flat(a.prey.position, m.at), HAMMER.side + 20)
		local face = angleTo(b, a.prey.position) + math.asin(HAMMER.side / d)
		m.face = face
		local off = math.abs(wrap(face - m.heading))
		if (off < 0.05 and settled(b)) or now - a.began > 2.5 then
			a.blow = true
			m.face = m.heading
			m.quick = if boiling(b) then 1.2 else 1
			local way = Model.yaw(m.heading)
			local mid = m.at + way:Rotate(Vector3((HAMMER.near + HAMMER.far) / 2, -HAMMER.side, 0))
			mark(b, "zone_hammer", mid, m.heading, 1.82 / m.quick)
			sound("BOSA_Materials_Metal_Slide_Randomized", m.body, 1.5, 0.5)
			local at, heading = m.at, m.heading
			m.onHit = function(hit: Vector3)
				for i = 0, 2 do
					local p = at + way:Rotate(Vector3(HAMMER.near + 180 + i * 220, -HAMMER.side, 0))
					boom(Common.BOOM, Model.ground(p, 300) or p, 1.3)
				end
				Ground.scorch(hit, 190)
				sound("BOSA_Destruction_Sub_Hit", hit, 2, 0.6)
				for _, c in b.hooks.players() do
					local p = Model.yaw(-heading):Rotate(c.position - at)
					if
						p.x > HAMMER.near
						and p.x < HAMMER.far
						and math.abs(p.y + HAMMER.side) < HAMMER.half
						and math.abs(p.z) < HIGH
					then
						local side = if p.y > -HAMMER.side then 1 else -1
						local push = way:Rotate(Vector3(0, side * 500, 0)) + UP * 480
						b.hooks.hurt(c, HAMMER.harm, push)
					end
				end
			end
			m:strike(now)
		end
	elseif m.blowAt == 0 then
		-- two in a row once he boils over
		if boiling(b) and not a.again and living(a.prey) then
			a.again, a.blow, a.began = true, nil, now
		else
			finish(b, now, HAMMER.steam)
		end
	end
end

function ATTACKS.sweep(b, a, now: number, dt: number)
	local m = b.m
	m.still = true
	local wide = math.rad(SWEEP.wide)
	if not a.marked then
		if living(a.prey) then
			m.face = angleTo(b, a.prey.position)
		end
		if math.abs(wrap(m.face - m.heading)) < 0.25 or now - a.began > 1.5 then
			a.marked, m.face = now, m.heading
			local mid = m.at + Model.yaw(m.heading):Rotate(Vector3(SWEEP.ahead / 2, 0, 0))
			mark(b, "zone_sweep", mid, m.heading, SWEEP.warn + SWEEP.takes)
			sound("OBA_ToolAir_Drill", m.body, 1.4, 0.5)
		end
		return
	end
	m.bend, m.turning = 1, 60
	local spent = now - a.marked - SWEEP.warn
	local s = math.clamp(spent / SWEEP.takes, 0, 1)
	local angle = wide - 2 * wide * s * s * (3 - 2 * s)
	local way = m.heading + angle
	m.reach = m.at + Vector3(math.cos(way) * 390, math.sin(way) * 390, 130)
	if spent < 0 then
		return
	elseif not a.swung then
		a.swung = true
		sound("BOSA_Materials_Metal_Slide_Randomized", m.body, 1.8, 0.8)
	end
	for _, c in b.hooks.players() do
		local p = Model.yaw(-m.heading):Rotate(c.position - m.at)
		-- the claw comes past all of the zone
		local at = math.clamp(math.atan2(p.y, p.x), -wide, wide)
		if
			not a.hit[c]
			and p.x > 0
			and p.x < SWEEP.ahead
			and math.abs(p.y) < SWEEP.aside
			and at >= angle - 0.12
			and at <= (a.before or wide) + 0.12
			and math.abs(p.z) < HIGH
		then
			a.hit[c] = true
			local push = Vector3(math.sin(way), -math.cos(way), 0) * 750 + UP * 380
			b.hooks.hurt(c, SWEEP.harm, push)
			sound("BOSA_Destruction_Sub_Hit", c.position, 1.3, 0.9)
		end
	end
	a.before = angle
	if spent > SWEEP.takes + 0.35 then
		finish(b, now, SWEEP.steam)
	end
end

function ATTACKS.stomp(b, a, now: number, dt: number)
	local m = b.m
	m.still = true
	if not a.up then
		if now - a.began > 2 or not living(a.prey) then
			return finish(b, now, 0, 0.3)
		elseif settled(b) then
			a.up = true
			m.face = m.heading
			local own = Model.yaw(-m.heading):Rotate(a.prey.position - m.at)
			local i = if own.y > 0 then 1 else 2
			local hip = Vector3(0, if i == 1 then 90 else -90, 0)
			local out = Vector3(own.x, own.y, 0) - hip
			if out:Len() > 200 then
				out = out:Normalized() * 200
			end
			-- not onto his other foot
			local y = if i == 1 then math.max(hip.y + out.y, 60) else math.min(hip.y + out.y, -60)
			local spot = m.at + Model.yaw(m.heading):Rotate(Vector3(out.x, y, 0))
			local warn = STOMP.warn / (if boiling(b) then 1.2 else 1)
			local ground = mark(b, "zone_stomp", spot, 0, warn + 0.14)
			sound("OBA_Air_Brake", m.at, 1.4, 1.2)
			m.stomp = {
				i = i,
				to = ground,
				began = now,
				warn = warn,
				hit = function()
					Common.pound(b, ground, STOMP.reach, STOMP.harm)
				end,
			}
		end
	elseif not m.stomp then
		finish(b, now, STOMP.steam)
	end
end

-- Where a piece of coal goes: at somebody, then where they are going, and then all around them.
local function coalSpot(c, n: number, many: number): Vector3
	local at = c.position
	if n < many then
		return at
	end
	local lead = Vector3(c.velocity.x, c.velocity.y, 0) * 1.2
	if n < 2 * many and lead:Len() > 60 then
		return at + lead
	end
	for _ = 1, 5 do
		local way, far = math.random() * 2 * math.pi, 130 + math.random() * 200
		local spot = at + Vector3(math.cos(way) * far, math.sin(way) * far, 0)
		local ground = groundAt(spot)
		-- not up a wall or down a cliff, where it is no danger
		if ground and math.abs(ground.z - at.z) < 160 then
			return spot
		end
	end
	return at
end

function ATTACKS.coal(b, a, now: number, dt: number)
	local m = b.m
	if not a.count then
		local pipes = 0
		for _, chimney in b.chimneys do
			pipes += if chimney.gone then 0 else 1
		end
		local most = if boiling(b)
			then math.min(4 + b.hooks.many(), COAL.boiling)
			else math.min(2 + b.hooks.many(), COAL.most)
		a.count = math.max(math.round(most * (0.3 + 0.35 * pipes)), 2)
		a.thrown = 0
		sound("OBA_Air_Brake", m.body, 1.6, 0.6)
	end
	if living(a.prey) then
		m.face = angleTo(b, a.prey.position)
	end
	if a.thrown < a.count and now > a.began + 0.4 + a.thrown * 0.13 then
		local n = a.thrown
		a.thrown += 1
		local list = b.hooks.targets()
		local c = if n == 0 and living(a.prey) then a.prey else list[n % math.max(#list, 1) + 1]
		if c then
			local ground = mark(b, "zone_coal", coalSpot(c, n, #list), 0, COAL.flies)
			local from = m:on(Vector3(-175, if n % 2 == 0 then 60 else -60, 810))
			local s = Assets.prefab("giant_coal"):Spawn(Transform(from, Quat.identity))
			local grid = s and s.entities[1]
			if grid then
				grid.frozen = true
				table.insert(b.flying, { grid = grid, from = from, to = ground, began = now })
				boom(SPARK, from, 1)
				sound("OSA_GrenadeLauncher_Fire", from, 1.2, 0.6)
			end
		end
	elseif a.thrown >= a.count and now > a.began + 0.9 + a.count * 0.13 then
		finish(b, now, COAL.steam)
	end
end

-- Snaps his claw shut around somebody and flings them away.
function ATTACKS.grab(b, a, now: number, dt: number)
	local m = b.m
	m.still = true
	if not a.spot then
		if not living(a.prey) then
			return finish(b, now, 0, 0.3)
		end
		m.face = angleTo(b, a.prey.position)
		if math.abs(wrap(m.face - m.heading)) < 0.2 or now - a.began > 1.5 then
			local way = a.prey.position - m.at
			way = Vector3(way.x, way.y, 0)
			if way:Len() > GRAB.far then
				way = way:Normalized() * GRAB.far
			end
			a.marked, m.face = now, m.heading
			local at = Vector3(m.at.x + way.x, m.at.y + way.y, a.prey.position.z)
			a.spot = mark(b, "zone_coal", at, 0, GRAB.warn + GRAB.falls)
			-- where his wrist goes: the claw is longer than that
			a.wrist = a.spot - way:Normalized() * math.min(90, way:Len())
			sound("OBA_ToolAir_Drill", m.body, 1.4, 0.8)
		end
		return
	end
	local spent = now - a.marked - GRAB.warn
	local fall = math.clamp(spent / GRAB.falls, 0, 1)
	m.bend = if spent > -0.35 then 1 else 0.35
	m.turning = if spent < 0 then 45 else 0
	m.reach = a.wrist + UP * (150 + 330 * (1 - fall * fall))
	if fall < 1 then
		return
	elseif not a.shut then
		a.shut = true
		boom(SPARK, a.spot + UP * 20, 1.5)
		sound("BOSA_Materials_Deep_Metal_Impact_Randomized", a.spot, 1.6, 0.9)
		for _, c in b.hooks.players() do
			local d = c.position - a.spot
			if flat(c.position, a.spot) < GRAB.reach and math.abs(d.z) < HIGH then
				local way = Model.yaw(m.heading):Rotate(Vector3(550, 0, 0))
				b.hooks.hurt(c, GRAB.harm, way + UP * 750)
			end
		end
	elseif spent > GRAB.falls + 0.6 then
		finish(b, now, GRAB.steam)
	end
end

-- Starts an attack on somebody.
function Baron.begin(b, name: string, prey)
	b.attack = { name = name, began = os.clock(), prey = prey, hit = {}, same = name == b.last }
	b.last, b.closing = name, nil
	note(b, name)
end

local function choose(b, now: number)
	local m, prey = b.m, target(b, now)
	if not prey then
		return
	end
	local d = flat(prey.position, m.at)
	local low = prey.position.z - m.at.z < HIGH
	local options, sum = {}, 0
	local function add(name: string, weight: number)
		if name ~= b.last then
			table.insert(options, { name = name, weight = weight })
			sum += weight
		end
	end
	local claw, hammer = not b.limbs.claw.gone, not b.limbs.hammer.gone
	if low and d < NEAR then
		add("stomp", 3)
	end
	if low and claw and d < 480 then
		add("sweep", 3)
	end
	if low and hammer and d > 420 and d < 1000 then
		add("hammer", 4)
	end
	if d > 300 or not low then
		add("coal", 1.5)
	end
	if low and claw and d > 180 and d < GRAB.far + 100 then
		add("grab", 3)
	end
	local pick = if low and d < NEAR then "stomp" else "coal"
	if #options == 0 and pick == "coal" and low then
		-- he goes closer before he throws coal again
		b.closing = b.closing or now + 4
		if now < b.closing then
			return
		end
	end
	local r = math.random() * sum
	for _, option in options do
		r -= option.weight
		if r <= 0 then
			pick = option.name
			break
		end
	end
	Baron.begin(b, pick, prey)
end

-- Takes a limb off, all but its upper piece.
local function tearOff(b, name: string)
	local model = b.m.model
	local parts = if name == "claw" then { "right hand" } else { "track", "left hand" }
	for _, part in parts do
		Common.wreck(model:lose(part))
	end
end

local function giveWay(b, name: string, now: number)
	local limb = b.limbs[name]
	limb.gone = true
	note(b, name .. " gone")
	sound("BOSA_Destruction_Burst", b.m.body, 1.5, 0.6)
	if name == "claw" or name == "hammer" then
		local a = b.attack
		if a and (a.name == "hammer" or a.name == "sweep" or a.name == "grab") then
			b.m.blowAt, b.m.struck = 0, nil
			finish(b, now, 0)
		end
		tearOff(b, name)
	elseif b.phase == "fight" then
		kneel(b, now)
	end
end

local function open(b, on: boolean)
	for _, bar in b.bars do
		if bar.alive and not bar.dead then
			bar.visible = not on
		end
	end
end

-- Steam from his chimneys, or out of his firebox: more and quicker the higher the pressure is.
local function steam(b, now: number)
	local venting = b.phase == "vent" or b.phase == "die"
	if now > b.puffAt then
		b.puffAt = now + (if venting then 0.11 else 1.3 - 1 * math.min(b.steam, 1))
		local puff
		for _, p in b.puffs do
			if not p.began then
				puff = p
				break
			end
		end
		if not puff and #b.puffs < 9 then
			local s = Assets.prefab("giant_puff")
				:Spawn(Transform(b.m.at - UP * 3000, Quat.identity))
			local grid = s and s.entities[1]
			if grid then
				grid.frozen = true
				puff = { grid = grid }
				table.insert(b.puffs, puff)
			end
		end
		if puff then
			b.turnOf = ((b.turnOf or 0) + 1) % 3
			local fire = venting and b.turnOf == 2
			puff.began = now
			puff.from = b.m:on(
				if fire
					then Vector3(185, math.random(-50, 50), 500)
					else Vector3(-175, if b.turnOf == 0 then 60 else -60, 800)
			)
			puff.way = if fire
				then Model.yaw(b.m.heading):Rotate(Vector3(230, 0, 60))
				else Vector3(-20, 15, 210)
			puff.turn = math.random() * 6
		end
	end
	for _, p in b.puffs do
		if p.began and p.grid.alive then
			local t = now - p.began
			if t > 0.9 then
				p.began = nil
				p.grid.transform = Transform(b.m.at - UP * 3000, Quat.identity)
			else
				p.grid.transform =
					Transform(p.from + p.way * (t - 0.3 * t * t), Model.yaw(p.turn + t))
			end
		end
	end
end

local function fly(b, now: number)
	for i = #b.flying, 1, -1 do
		local f = b.flying[i]
		local s = (now - f.began) / COAL.flies
		if s >= 1 then
			table.remove(b.flying, i)
			if f.grid.alive then
				f.grid:Delete()
			end
			Common.pound(b, f.to, COAL.reach, COAL.harm)
		elseif f.grid.alive then
			f.grid.transform = Transform(
				f.from:Lerp(f.to, s) + UP * (1500 * s * (1 - s)),
				Quat.FromAxisAngle(Vector3(0.6, 0.8, 0), now * 7)
			)
		end
	end
end

function Baron.delete(b)
	b.over = true
	b.m.model:delete()
	for _, list in { b.puffs, b.flying, b.rings } do
		for _, p in list do
			if p.grid.alive then
				p.grid:Delete()
			end
		end
	end
	b.puffs, b.flying, b.rings = {}, {}, {}
end

-- On his knees, with blasts all over him, and then a big one that he is gone in. Nothing of him breaks,
-- since pieces that big would lie on the track and on the players.
local function die(b, now: number)
	local m = b.m
	m.still, m.kneel, m.bend = true, 1, 0.35
	if not b.did then
		b.did = 0
		open(b, true)
		whistle(b, 4)
	end
	if now > (b.nextBoom or 0) then
		b.nextBoom = now + 0.28
		local brick = b.plates[math.random(#b.plates)]
		if brick.alive then
			boom(Common.BOOM, m:on(m.model:built(brick)), 0.8)
		end
		sound("BOSA_Destruction_Burst", m.body, 1, 0.7 + math.random() * 0.5)
	end
	if now - b.since > 3 then
		local mid = m:on(Vector3(0, 0, 560))
		for i = 1, 5 do
			boom(Common.BOOM, mid + UP * (i * 90 - 270), 2.8)
		end
		sound("BOSA_Destruction_Sub_Hit", mid, 2, 0.4)
		sound("BOSA_Destruction_Metal_Break", mid, 2, 0.5)
		Ground.scorch(m.at, 300)
		Baron.delete(b)
		b.hooks.died(m.at, true)
	end
end

-- Players came or went: he keeps the same share of his health.
local function rescale(b)
	local many = b.hooks.many()
	if many == b.many then
		return
	end
	local full = b.hooks.health(many)
	local share = full / b.full
	b.many = many
	b.full, b.health = full, b.health * share
	for _, list in { b.limbs, b.chimneys } do
		for _, part in list do
			part.left *= share
		end
	end
end

function Baron.tick(b, now: number, dt: number)
	Common.rings(b, now)
	fly(b, now)
	if b.over then
		return
	end
	local m = b.m
	if not m.model:alive() then
		Baron.delete(b)
		return b.hooks.died(m.at, false)
	end
	rescale(b)
	local engine = b.hooks.floor(0, 0)
	-- the train went back to the start
	if math.abs(m.at.x - engine.x) > 3200 then
		finish(b, now, 0)
		m:jump(b.hooks.floor(1100, 0))
	end
	local prey = target(b, now)
	-- without his hammer he comes close enough to stomp, but not onto the train
	local close = b.limbs.hammer.gone or b.closing
	local off = if close then 100 else 650
	local ahead = if prey then prey.position.x - engine.x + off else 800
	b.goal = b.hooks.floor(math.clamp(ahead, if close then 440 else 560, 1150), 0)
	m.kneel = 0
	m.speed = if boiling(b) then 175 else 145
	if b.phase == "die" then
		die(b, now)
	elseif b.phase == "come" then
		m.speed = 190
		m.face = angleTo(b, engine)
		if not b.did then
			b.did = true
			whistle(b, 1.6)
		end
		if flat(m.at, b.goal) < 220 or now - b.since > 14 then
			b.restUntil = now + 0.8
			to(b, "fight", now)
		end
	elseif b.phase == "vent" then
		m.still, m.bend = true, 0.3
		if now - b.since > VENT then
			b.steam, m.still, m.bend = 0, false, 0
			open(b, false)
			to(b, "fight", now)
			b.restUntil = now + 0.6
		end
	elseif b.phase == "down" then
		m.still, m.kneel = true, 1
		if now - b.since > DOWN then
			m.still = false
			to(b, "fight", now)
			b.restUntil = now + 0.6
		end
	elseif b.attack then
		ATTACKS[b.attack.name](b, b.attack, now, dt)
	elseif b.steam >= 1 then
		to(b, "vent", now)
		open(b, true)
		whistle(b, 1.2)
		sound("OBA_Air_Brake", m.body, 2, 0.5)
	else
		m.face = angleTo(b, if prey then prey.position else engine)
		-- out of the way of the train first
		if not b.calm and now > b.restUntil and flat(m.at, engine) > 400 then
			choose(b, now)
		end
	end
	if b.over then
		return
	end
	steam(b, now)
	local aimed = if b.attack and living(b.attack.prey) then b.attack.prey else prey
	m.watch = if aimed and b.phase ~= "die" then aimed.position else nil
	m:tick(now, dt, b.goal)
	for _, i in m.feet.landed do
		Map.smash(m.feet.list[i].at, 130)
	end
end

-- Hurts him where a shot hit a brick.
function Baron.hurt(b, brick, amount: number, at: Vector3, by: any?)
	local part = b.partOf[tostring(brick.grid)]
	local where, which = "limb", nil
	if part == "body" then
		where, which = Baron.spot(b.m.model:built(brick))
		if where == "firebox" and b.phase == "vent" then
			where = "open"
		end
	end
	Baron.wound(b, where, amount, at, by, part, which)
end

-- Hurts him at a kind of place: one of HITS. part is the piece of him that it hit, and which the chimney.
function Baron.wound(
	b,
	where: string,
	amount: number,
	at: Vector3,
	by: any?,
	part: string?,
	which: number?
)
	if b.over or b.phase == "die" then
		return
	end
	local now, harm = os.clock(), amount * HITS[where]
	b.health -= harm
	b.angry = by or b.angry
	if now > (b.sparkAt or 0) then
		b.sparkAt = now + 0.08
		boom(SPARK, at, if where == "body" then 0.2 else 0.5)
		sound(
			"BOSA_Materials_Metal_Impact_Randomized",
			at,
			0.7,
			if where == "body" then 0.8 elseif where == "open" then 2 else 1.6
		)
	end
	local chimney = where == "chimney" and b.chimneys[which]
	if chimney and not chimney.gone then
		chimney.left -= harm
		if chimney.left <= 0 then
			chimney.gone = true
			note(b, "chimney gone")
			Common.shatter(chimney.bricks, at, 1.4)
			sound("BOSA_Destruction_Burst", at, 1.2, 1.1)
		end
	end
	local name = LIMBS[part]
	local limb = name and b.limbs[name]
	if limb and not limb.gone then
		limb.left -= harm
		local chips = math.floor((1 - limb.left / (b.full * LIMB)) * (CHIPS + 1))
		while limb.chips < math.min(chips, CHIPS) do
			limb.chips += 1
			Common.chip(limb.armor, at, 0.4)
		end
		if limb.left <= 0 then
			giveWay(b, name, now)
		end
	end
	if boiling(b) and not b.boiled then
		b.boiled = true
		note(b, "boils over")
		Common.shatter(b.hat, b.m:on(Vector3(0, 0, 880)), 1.8)
		whistle(b, 0.8)
	end
	if b.health <= 0 then
		b.health = 0
		finish(b, now, 0)
		b.m.blowAt, b.m.struck = 0, nil
		to(b, "die", now)
	end
end

function Baron.all()
	return table.clone(fights)
end

function Baron.failed()
	return failed
end

function Baron.start()
	Weapon.Hit:Intercept(function(e)
		local key = e.hitBrick and tostring(e.hitBrick.grid)
		for _, b in fights do
			if key and b.partOf[key] and not b.over then
				local amount, brick, at, by =
					b.hooks.counts(e), e.hitBrick, e.location, e.attackerPlayer
				e.damage = 0
				if amount > 0 then
					task.defer(function()
						if brick.alive then
							Baron.hurt(b, brick, amount, at, by.character)
						end
					end)
				end
				return
			end
		end
	end)
	local last = os.clock()
	task.every(0, function()
		local now = os.clock()
		local dt = math.min(now - last, 0.1)
		last = now
		for i = #fights, 1, -1 do
			local b = fights[i]
			local ok, e = pcall(Baron.tick, b, now, dt)
			if not ok then
				-- it would fail again every tick
				failed = e
				print(e)
				Baron.delete(b)
				b.hooks.died(b.m.at, false)
			end
			if b.over then
				table.remove(fights, i)
			end
		end
	end)
end

return Baron
