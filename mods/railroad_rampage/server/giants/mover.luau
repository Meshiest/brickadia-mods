--!nonstrict
-- How the Boiler Baron moves: two legs with knees that bend forward, a claw, and a piece of track that he swings
-- like a hammer. The fight says what he does with them.
local Model = require("./model")
local sound = require("./common").sound
local Feet = Model.Feet

local UP = Vector3(0, 0, 1)

local function flat(v: Vector3): Vector3
	return Vector3(v.x, v.y, 0)
end

local function ease(dt: number, quick: number): number
	return 1 - math.exp(-dt * quick)
end

-- turns an angle toward another by at most so much
local function turnTo(from: number, to: number, most: number): number
	local d = (to - from + math.pi) % (2 * math.pi) - math.pi
	return from + math.clamp(d, -most, most)
end

-- Goes toward a goal on the ground, and speeds up and slows down gently.
local function go(self, dt: number, goal: Vector3)
	local d = flat(goal - self.at)
	local want = if d:Len() > 30
		then d:Normalized() * math.min(self.speed, d:Len())
		else Vector3(0, 0, 0)
	local more = want - self.going
	local most = self.haste * dt
	self.going += if more:Len() > most then more:Normalized() * most else more
	self.at += self.going * dt
	local ground = Model.ground(self.at, 500)
	if ground then
		self.at = Vector3(self.at.x, self.at.y, ground.z)
	end
end

local Mover = {}
Mover.__index = Mover

local HIPS, THIGH, SHIN, ANKLE = 400, 215, 200, 60
local ARM, HAND = 215, 235
-- a blow: up, held there, down, and on the ground
local BLOW = { up = 0.9, hold = 0.7, down = 0.22, rest = 0.8 }

-- Makes him at a place on the ground, or returns nil when that isn't possible.
function Mover.new(at: Vector3)
	local model = Model.new("baron", at)
	if not model then
		return nil
	end
	local self = {
		model = model,
		at = at,
		going = Vector3(0, 0, 0),
		speed = 120,
		haste = 110,
		heading = 0,
		high = at.z,
	}
	self.feet = Feet.new(
		{ Vector3(0, 160, 0), Vector3(0, -160, 0) },
		{ 1, 2 },
		{ seconds = 0.62, off = 70, lift = 95, ahead = 1.35, above = 300 }
	)
	self.side, self.drop, self.sunk, self.blowAt, self.swing = 0, 0, 0, 0, 0
	-- how quickly he swings his hammer, whether he stands still, how far he bends over and kneels, the way he
	-- faces, and where his claw goes
	self.quick = 1
	self.still, self.bend, self.kneel, self.face, self.reach = false, 0, 0, nil, nil
	self.bent, self.knelt, self.held, self.reached = 0, 0, 0, at
	self.hissed = {}
	self.pelvis, self.turn = at + UP * HIPS, Quat.identity
	self.body = at
	return setmetatable(self, Mover)
end

-- Swings the hammer down where he faces.
function Mover:strike(now: number)
	self.blowAt, self.struck = now, nil
end

-- Puts him somewhere else at once.
function Mover:jump(at: Vector3)
	self.at, self.high, self.going = at, at.z, Vector3(0, 0, 0)
	self.feet.list, self.stomp = {}, nil
end

-- Where a point of his body is, by where it was built.
function Mover:on(p: Vector3): Vector3
	return self.pelvis + self.turn:Rotate(p - UP * HIPS)
end

-- Lifts a foot high up, and slams it down.
local function stomp(self, now: number)
	local s = self.stomp
	local foot, t = self.feet.list[s.i], now - s.began
	s.from = s.from or foot.now
	self.feet.landed = {}
	if t < s.warn then
		local k = math.min(t / (s.warn * 0.6), 1)
		k = k * k * (3 - 2 * k)
		foot.now = s.from:Lerp(s.to, k * 0.8) + UP * (150 * k)
	elseif t < s.warn + 0.14 then
		local k = (t - s.warn) / 0.14
		foot.now = s.from:Lerp(s.to, 0.8 + 0.2 * k) + UP * (150 * (1 - k * k))
	else
		foot.at, foot.now, foot.began = s.to, s.to, nil
		self.stomp, self.drop = nil, 1.6
		s.hit()
	end
end

function Mover:tick(now: number, dt: number, goal: Vector3)
	local blow = if self.blowAt == 0 then -1 else (now - self.blowAt) * self.quick
	local striking = blow > 0
	-- it stands still for a blow
	go(self, dt, if striking or self.still then self.at else goal)
	if self.face and not striking then
		self.heading = turnTo(self.heading, self.face, dt * 1.1)
	end
	local turn = Model.yaw(self.heading)
	if self.stomp then
		stomp(self, now)
	else
		self.feet:tick(now, self.at, turn, self.going)
	end
	if #self.feet.landed > 0 then
		self.drop = 1
		sound("BOSA_Materials_Deep_Metal_Impact_Randomized", self.at, 1.2, 0.45)
	end
	self.drop *= math.exp(-dt * 5)
	self.sunk += (self.drop - self.sunk) * ease(dt, 18)
	-- over the foot that stands while the other one is up
	local right, left = self.feet.list[1], self.feet.list[2]
	local lifted = self.stomp and self.stomp.i
	local lean = if right.began or lifted == 1 then -1 elseif left.began or lifted == 2 then 1 else 0
	self.side += (lean - self.side) * ease(dt, 5)
	local high = math.min(right.at.z, left.at.z) + math.abs(right.at.z - left.at.z) * 0.3
	self.high += (high - self.high) * ease(dt, 4)
	-- how far a blow is: -1 is all the way up, and 1 on the ground
	local arm = 0
	if striking then
		local t = blow
		if t < BLOW.up then
			local s = t / BLOW.up
			arm = -s * s * (3 - 2 * s)
		elseif t < BLOW.up + BLOW.hold then
			arm = -1
		elseif t < BLOW.up + BLOW.hold + BLOW.down then
			local s = (t - BLOW.up - BLOW.hold) / BLOW.down
			arm = -1 + 2 * s * s
		else
			arm = 1
			if not self.struck then
				self.struck = true
				self.onHit(self.hits or self.at)
				self.drop = 1.4
			end
			if t > BLOW.up + BLOW.hold + BLOW.down + BLOW.rest then
				self.blowAt, self.struck = 0, nil
			end
		end
		self.swing += (arm - self.swing) * ease(dt, 40)
	else
		self.swing += (0 - self.swing) * ease(dt, 2.5)
	end
	local swing = self.swing
	self.bent += (self.bend - self.bent) * ease(dt, 5)
	self.knelt += (self.kneel - self.knelt) * ease(dt, 6)
	-- the pelvis goes up and down with the steps, and comes along with a blow
	local pelvis = Vector3(self.at.x, self.at.y, self.high)
		+ turn:Rotate(Vector3(math.max(swing, 0) * 35, self.side * 45, 0))
		+ UP
			* (HIPS - 25 - 22 * self.sunk - math.max(swing, 0) * 40 - 130 * self.bent - 170 * self.knelt + 4 * math.sin(
				now * 2
			))
	local nod = 0.05
		+ 0.3 * math.max(swing, 0)
		+ 0.14 * math.min(swing, 0)
		+ 0.5 * self.bent
		+ 0.18 * self.knelt
	local body = turn
		* Quat.FromAxisAngle(Vector3(0, 1, 0), nod)
		* Quat.FromAxisAngle(Vector3(1, 0, 0), self.side * 0.06)
	self.pelvis, self.turn = pelvis, body
	local function on(p: Vector3): Vector3
		return pelvis + body:Rotate(p - UP * HIPS)
	end
	self.model:put("body", on(Vector3(0, 0, 0)), body)
	local ahead = turn:Rotate(Vector3(1, 0, 0))
	-- the searchlight on its brim goes after whoever it watches
	local lamp = on(Vector3(98, 0, 842))
	local want = if self.watch
		then (self.watch - lamp):Normalized()
		else body:Rotate(Vector3(0.94, 0, -0.34))
	self.beam = (self.beam or want):Lerp(want, ease(dt, 6)):Normalized()
	self.model:put("lamp", lamp, Model.look(self.beam))
	for i, name in { "right", "left" } do
		local s = if i == 1 then 1 else -1
		local foot = self.feet.list[i]
		-- its pistons let air out: a short hiss when it lifts the leg, and a deep one when it puts it down
		local up = foot.began ~= nil or lifted == i
		if up ~= (self.hissed[i] or false) then
			self.hissed[i] = up
			sound("OBA_Air_Brake", foot.now, if up then 0.8 else 1.1, if up then 1.5 else 0.8)
		end
		-- the toes hang while it is in the air
		local t = if foot.began then math.clamp((now - foot.began) / 0.62, 0, 1) else 0
		local toes = 0.35 * math.sin(math.pi * t) * (1 - t * 1.5)
		local ankle = foot.now + UP * ANKLE
		local way = (ahead + turn:Rotate(Vector3(0, s * 0.35, 0))):Normalized()
		self.model:limb(
			name .. " thigh",
			name .. " shin",
			on(Vector3(0, s * 90, HIPS)),
			ankle,
			THIGH,
			SHIN,
			way
		)
		self.model:put(name .. " foot", ankle, turn * Quat.FromAxisAngle(Vector3(0, 1, 0), toes))
	end
	-- the claw reaches out, and opens its arm with the steps
	local wave = math.sin(now * 1.1)
	local right2 = on(Vector3(0, 205, 690))
	local claw = on(
		Vector3(300 + 45 * wave + 30 * self.side, 250 - 40 * wave, 500 + 50 * math.sin(now * 0.8))
	)
	self.held += ((if self.reach then 1 else 0) - self.held) * ease(dt, 7)
	self.reached = self.reach or self.reached
	claw = claw:Lerp(self.reached, self.held)
	self.model:limb(
		"right arm",
		"right hand",
		right2,
		claw,
		ARM,
		HAND,
		body:Rotate(Vector3(-0.2, 1, 0.3))
	)
	self.model:spin("claw", self.turning or if wave > 0 then 12 else 0)
	-- the hammer: beside its head, behind it, and down in front
	local rest, up, down = Vector3(90, -350, 900), Vector3(-90, -330, 1010), Vector3(370, -250, 500)
	local restWay, upWay, downWay =
		Vector3(0.45, 0.12, 0.88), Vector3(-0.75, 0.1, 0.6), Vector3(0.86, 0.1, -0.62)
	local hand, points
	if swing < 0 then
		hand, points = rest:Lerp(up, -swing), restWay:Lerp(upWay, -swing)
	else
		-- over the top, and not through its body
		local s = swing
		hand = rest:Lerp(down, s) + Vector3(80, 0, 120) * (4 * s * (1 - s))
		points = restWay:Lerp(downWay, s)
	end
	local grip = on(hand)
	points = body:Rotate(points)
	if swing > 0 then
		-- its far end comes down right on the ground
		local under = Model.ground(grip + ahead * 480, 400) or self.at
		local deep = math.clamp(grip.z - under.z - 12, 0, 600)
		self.hits = Vector3(grip.x, grip.y, under.z) + ahead * math.sqrt(650 * 650 - deep * deep)
		points = points:Lerp((self.hits + UP * 12 - grip):Normalized(), swing)
	end
	self.model:limb(
		"left arm",
		"left hand",
		on(Vector3(0, -205, 690)),
		grip,
		ARM,
		HAND,
		body:Rotate(Vector3(-0.3, -1, 0.1))
	)
	self.model:put("track", grip, Model.look(points, body:Rotate(Vector3(-1, 0, 0.3))))
	self.body = pelvis + UP * 250
end

return Mover
