--!nonstrict
-- A giant made of pieces that a script puts in place, and the feet that it walks on.
local Assets = require("../assets")
local Models = require("./models")

local Model = {}
Model.__index = Model

local X, UP = Vector3(1, 0, 0), Vector3(0, 0, 1)
local LAND = Enum.TraceTarget.WorldStatic

-- The turn whose x axis goes along f, with z as near to up as it can be.
function Model.look(f: Vector3, up: Vector3?): Quat
	local way = f:Normalized()
	local turn = if way.x < -0.9999 then Quat.FromAxisAngle(UP, math.pi) else Quat.FromTo(X, way)
	local want = up or UP
	want -= way * want:Dot(way)
	if want:Len() < 0.02 then
		return turn
	end
	want = want:Normalized()
	local z = turn:Rotate(UP)
	return Quat.FromAxisAngle(way, math.atan2(way:Dot(z:Cross(want)), z:Dot(want))) * turn
end

function Model.yaw(angle: number): Quat
	return Quat.FromAxisAngle(UP, angle)
end

-- The land at or below a point, looked for from a bit above it.
function Model.ground(p: Vector3, above: number): Vector3?
	local hit = Game.Raycast(p + UP * above, -UP, above + 1500, nil, LAND)
	return hit and hit.position
end

-- Where the joint in the middle of a limb is, when it bends toward a way.
function Model.bend(from: Vector3, to: Vector3, a: number, b: number, way: Vector3): Vector3
	local d = to - from
	local far = math.clamp(d:Len(), math.abs(a - b) + 1, a + b - 1)
	local along = d:Normalized()
	local out = way - along * way:Dot(along)
	out = if out:Len() > 0.01 then out:Normalized() else UP
	local x = (a * a + far * far - b * b) / (2 * far)
	return from + along * x + out * math.sqrt(math.max(a * a - x * x, 0))
end

local function fit(name: string, at: Vector3, spawned)
	local self = setmetatable(
		{ name = name, spawned = spawned, parts = {}, carried = {}, motors = {} },
		Model
	)
	local grids = {}
	for _, e in spawned.entities do
		e.frozen = true
		table.insert(grids, e)
	end
	local made = Models[name]
	assert(#made.parts == #grids, `{name} has {#grids} grids, and {#made.parts} are expected`)
	for i, entry in made.parts do
		-- in another order its parts would be on the wrong limbs
		assert(#grids[i]:Bricks() == entry.bricks, `grid {i} of {name} isn't its {entry.name}`)
		self.parts[entry.name] = grids[i]
	end
	self.first = grids[1]
	-- the first one can be off, and the others are all where they were built
	self.off = grids[1].position - grids[2].position
	for _, spin in made.spins do
		self:join(spin.on, spin.part, spin.at)
	end
	return self
end

function Model.new(name: string, at: Vector3)
	local spawned = Assets.prefab(`giant_{name}`):Spawn(Transform(at + UP * 3000, Quat.identity))
	if not spawned then
		return nil
	end
	local ok, model = pcall(fit, name, at, spawned)
	if not ok then
		-- or its pieces would stay behind
		spawned:Delete()
		error(model, 0)
	end
	return model
end

-- Hangs a part from the motor on another one, and that from its carrier.
function Model:join(on: string, part: string, at: Vector3)
	local host, turning, carrier = self.parts[on], self.parts[part], self.parts[on .. " carrier"]
	local function hang(from: Grid, grid: Grid): Brick
		for _, brick in from:Bricks() do
			local joint = brick.jointTransform
			if joint then
				assert(
					brick:ConnectJoint(grid, grid.transform:RelativeTo(joint)),
					`{part} doesn't join`
				)
				return brick
			end
		end
		error(`{on} has no joint`)
	end
	local t = host.transform
	turning.transform = Transform(t:TransformPos(at), t.rotation)
	-- held right at the motor, or what hangs from it would swing around
	carrier.transform = Transform(t:TransformPos(at), Quat.FromAxisAngle(UP, 0))
	self.motors[part] = { motor = assert(Component.JointMotor:Get(hang(host, turning))), speed = 0 }
	local neck = assert(Component.JointBallRigid:Get(hang(carrier, host)))
	carrier.angularDamping = 1000
	-- a light part on a heavy one stays on its axle
	carrier.massScale, host.massScale, turning.massScale = 500, 500, 0.1
	self.carried[on] =
		{ neck = neck, carrier = carrier, turning = turning, hangs = at, at = nil, since = 0 }
end

-- How many times a minute a part turns on its motor.
function Model:spin(part: string, speed: number)
	local m = self.motors[part]
	if m and m.speed ~= speed then
		m.speed = speed
		-- a motor turns its part backward
		m.motor.speed = -speed
	end
end

-- Physics carries a part with a motor, since the motor stops when anything on it gets a new position.
local function carry(self, name: string, at: Vector3, turn: Quat)
	local c = self.carried[name]
	local now = os.clock()
	local base = at
	at += turn:Rotate(c.hangs)
	if not c.at or c.carrier.position:Dist(at) > 300 then
		c.carrier.transform = Transform(at, Quat.FromAxisAngle(UP, 0))
		self.parts[name].transform = Transform(base, turn)
		c.turning.transform = Transform(at, turn)
		for _, grid in { c.carrier, self.parts[name], c.turning } do
			grid.frozen = false
		end
		c.at = at
	end
	local go = (at - c.at) / math.max(now - c.since, 1 / 120) + UP * 4
	c.carrier.velocity = go + (at - c.carrier.position) * 12
	c.turning.velocity = go + (at - c.turning.position) * 12
	c.neck.targetRotation = (c.carrier.transform.rotation:Inverse() * turn):Rotator()
	c.at, c.since = at, now
end

-- Puts a part somewhere.
function Model:put(name: string, at: Vector3, turn: Quat)
	local grid = self.parts[name]
	if not grid or not grid.alive then
		return
	elseif self.carried[name] then
		carry(self, name, at, turn)
	else
		grid.transform =
			Transform(if grid == self.first then at + turn:Rotate(self.off) else at, turn)
	end
end

-- Puts a limb of two pieces from a point to another, and returns its joint and how its end is turned.
function Model:limb(
	upper: string,
	lower: string,
	from: Vector3,
	to: Vector3,
	a: number,
	b: number,
	way: Vector3
)
	local mid = Model.bend(from, to, a, b, way)
	local turn = Model.look(to - mid, way)
	self:put(upper, from, Model.look(mid - from, way))
	self:put(lower, mid, turn)
	return mid, turn
end

-- Takes a part off for good, with what turns on it, and returns its grids. They are loose from then on.
function Model:lose(name: string): { Grid }
	local grids = { self.parts[name] }
	local c = self.carried[name]
	if c then
		table.insert(grids, c.carrier)
		table.insert(grids, c.turning)
	end
	self.carried[name] = nil
	for key, grid in self.parts do
		if table.find(grids, grid) then
			self.parts[key], self.motors[key] = nil, nil
		end
	end
	for _, grid in grids do
		grid.frozen = false
	end
	return grids
end

-- Where a brick of the first part was built.
function Model:built(brick): Vector3
	local p = brick.position
	return self.off + Vector3(p.x, p.y, p.z)
end

function Model:alive(): boolean
	return self.first.alive
end

function Model:delete()
	self.spawned:Delete()
end

-- Feet that stay where they stand until the body is too far off, and then step ahead of it.
local Feet = {}
Feet.__index = Feet

-- rests are where they stand below a body at the origin that faces along x. groups says which of them may
-- not be in the air together: only one group at a time is.
function Feet.new(rests: { Vector3 }, groups: { number }, gait)
	return setmetatable({
		rests = rests,
		groups = groups,
		-- seconds a step takes, how far off a foot is before it takes one, how high it goes, and how far
		-- above the body's ground it still finds something to stand on
		gait = gait,
		list = {},
		landed = {},
	}, Feet)
end

function Feet:spot(i: number, at: Vector3, turn: Quat): Vector3
	local rest = self.rests[i]
	for _, share in { 1, 0.8, 0.6 } do
		local p = at + turn:Rotate(Vector3(rest.x, rest.y * share, 0))
		local g = Model.ground(p, self.gait.above)
		if g and math.abs(g.z - at.z) < self.gait.above * 0.8 then
			return g
		end
	end
	local p = at + turn:Rotate(Vector3(rest.x, rest.y * 0.6, 0))
	return Model.ground(p, self.gait.above) or p
end

-- at is the ground below the body, and moving how fast that goes.
function Feet:tick(now: number, at: Vector3, turn: Quat, moving: Vector3)
	local gait = self.gait
	self.landed = {}
	local air = nil
	for i in self.rests do
		local foot = self.list[i]
		if not foot then
			local p = self:spot(i, at, turn)
			foot = { at = p, now = p }
			self.list[i] = foot
		end
		if foot.began then
			local t = (now - foot.began) / gait.seconds
			if t >= 1 then
				foot.at, foot.now, foot.began = foot.to, foot.to, nil
				table.insert(self.landed, i)
			else
				-- quick in the middle, and it comes down harder than it goes up
				local s = t * t * (3 - 2 * t)
				foot.now = foot.at
					+ (foot.to - foot.at) * s
					+ UP * (gait.lift * math.sin(math.pi * t ^ 1.3))
				air = self.groups[i]
			end
		end
	end
	if air then
		return
	end
	local most, pick = gait.off, nil
	for i, rest in self.rests do
		local off = self.list[i].at - (at + turn:Rotate(rest))
		local far = Vector3(off.x, off.y, 0):Len()
		-- not the same ones again when others are just as far off
		if self.groups[i] == self.last then
			far *= 0.7
		end
		if far > most then
			most, pick = far, self.groups[i]
		end
	end
	if pick then
		self.last = pick
		for i in self.rests do
			if self.groups[i] == pick then
				local foot = self.list[i]
				foot.to = self:spot(i, at + moving * (gait.seconds * gait.ahead), turn)
				foot.began = now
			end
		end
	end
end

-- How high the ground is that they stand on, and where their middle is.
function Feet:middle(): Vector3
	local sum = Vector3(0, 0, 0)
	for _, foot in self.list do
		sum += foot.at
	end
	return sum / #self.list
end

Model.Feet = Feet
return Model
