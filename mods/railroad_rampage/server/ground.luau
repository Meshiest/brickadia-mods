--!nonstrict
-- The voxel terrain: how high it is, what grows on it, and marks and holes in it.

local State = require("./state")

local Ground = {}

local DOWN, UP = Vector3(0, 0, -1), Vector3(0, 0, 1)
-- the terrain and not the players on it, or bricks
local LAND = Enum.TraceTarget.WorldStatic
local MODE = Enum.TerrainEditorMode
-- below this there is only the plane under the terrain, or ground that hasn't loaded
local LOWEST = 62

local BLOOD = ByteColor(122, 8, 10, 255)
local SOOT = ByteColor(20, 17, 17, 255)

-- The ground's height at (x, y) when it is within 100 units above near or 800 below, and
-- whether something stands there. The ground is only solid near players: nil elsewhere.
function Ground.at(x: number, y: number, near: number): (number?, boolean?)
	local hit = Game.Raycast(Vector3(x, y, near + 100), DOWN, 900, nil, LAND)
	if not hit or not hit.terrain or hit.position.z < LOWEST then
		return nil
	end
	return hit.position.z, hit.distance < 2
end

-- The ground's height at (x, y), looking down from a height as far as depth.
function Ground.below(x: number, y: number, from: number, depth: number): number?
	local hit = Game.Raycast(Vector3(x, y, from), DOWN, depth, nil, LAND)
	return if hit and hit.terrain and hit.distance > 2 then hit.position.z else nil
end

-- Whether a tree stands at a point: tall, and with air around it. Rocks at the foot of a wall
-- are lower, and a hill goes on around the point.
function Ground.tree(x: number, y: number, z: number): boolean
	local top = Game.Raycast(Vector3(x, y, z + 160), DOWN, 5, nil, LAND)
	if not top then
		return false
	end
	local open = 0
	for _, s in { { 75, 0 }, { -75, 0 }, { 0, 75 }, { 0, -75 } } do
		if not Game.Raycast(Vector3(x + s[1], y + s[2], z + 100), DOWN, 5, nil, LAND) then
			open += 1
		end
	end
	return open >= 3
end

local SAMPLES = { { 0, 0 }, { 50, 50 }, { 50, -50 }, { -50, 50 }, { -50, -50 } }

-- Whether one of the land's own trees stands on a square around (x, y), with ground at height z.
function Ground.wooded(x: number, y: number, z: number): boolean
	for _, s in SAMPLES do
		local _, inside = Ground.at(x + s[1], y + s[2], z)
		if inside and Ground.tree(x + s[1], y + s[2], z) then
			return true
		end
	end
	return false
end

-- The ground of a square around (x, y): its middle height, its lowest, and whether a tree or
-- something else tall stands on it. nil where the ground isn't solid.
function Ground.square(x: number, y: number, near: number): (number?, number?, boolean?)
	local heights, tall = {}, false
	for _, s in SAMPLES do
		local z, inside = Ground.at(x + s[1], y + s[2], near)
		if inside then
			tall = true
		elseif z then
			table.insert(heights, z)
		end
	end
	if #heights < 2 then
		return nil
	end
	table.sort(heights)
	local mid = heights[(#heights + 1) // 2]
	return mid, heights[1], tall or heights[#heights] - mid > 50
end

-- Where the ground was changed, in cubes this big: the box around what has to be put back in each.
local CUBE = 1000
local changed: { [string]: { lo: Vector3, hi: Vector3 } } = {}
-- a change goes farther than the radius of its brush: this many times as far, and this much on top
local PAST, EDGE = 1.6, 100

-- Keeps in mind that the ground within a radius of a point changed, or may have.
function Ground.changed(at: Vector3, radius: number)
	local k = `{at.x // CUBE} {at.y // CUBE} {at.z // CUBE}`
	local c, r = changed[k], radius * PAST + EDGE
	local lo, hi = at - Vector3(r, r, r), at + Vector3(r, r, r)
	if c then
		lo = Vector3(math.min(lo.x, c.lo.x), math.min(lo.y, c.lo.y), math.min(lo.z, c.lo.z))
		hi = Vector3(math.max(hi.x, c.hi.x), math.max(hi.y, c.hi.y), math.max(hi.z, c.hi.z))
	end
	changed[k] = { lo = lo, hi = hi }
end

local function stroke(mode, at: Vector3, radius: number, set: any, normal: Vector3?): boolean
	local world = Terrain.world
	if not world then
		return false
	end
	local e = TerrainEditor()
	e.mode = mode
	-- the brush only takes whole numbers
	e.radius = math.round(radius)
	for key, value in set or {} do
		e[key] = value
	end
	Ground.changed(at, radius)
	return e:Apply(at, normal or UP, world)
end

-- Puts one changed place back to how the land was made, trees too. It leaves places alone where
-- busy(point, radius) is true. Returns whether there was one to put back.
function Ground.mend(busy: (Vector3, number) -> boolean): boolean
	local world = Terrain.world
	for k, c in changed do
		local at, radius = (c.lo + c.hi) / 2, c.lo:Dist(c.hi) / 2
		if world and not busy(at, radius) then
			changed[k] = nil
			local e = TerrainEditor()
			e.mode = MODE.Wipe
			e.radius = math.ceil(radius)
			e:Apply(at, UP, world)
			return true
		end
	end
	return false
end

-- How many places are changed and not put back yet.
function Ground.changes(): number
	local n = 0
	for _ in changed do
		n += 1
	end
	return n
end

local function paint(p, radius: number, color)
	local z = Ground.at(p.x, p.y, p.z)
	-- nothing to paint for someone high in the air or on the train
	if z and p.z - z < 120 then
		stroke(MODE.Paint, Vector3(p.x, p.y, z), radius, { paintColor = color, surfaceOnly = true })
	end
end

local onMark = nil

-- fn(p, radius, what) is told where "blood" falls and "soot" is left, for what isn't ground.
function Ground.onMark(fn)
	onMark = fn
end

-- whether fights leave marks: a bomb can still be in the air when a run ends
local marks = false

function Ground.allowMarks()
	marks = true
end

function Ground.blood(p, radius: number)
	if not marks or not State.rule().blood then
		return
	end
	if onMark then
		onMark(p, radius, "blood")
	end
	local a = math.random() * math.pi * 2
	local off = radius * 0.6 * math.random()
	paint({ x = p.x + math.cos(a) * off, y = p.y + math.sin(a) * off, z = p.z }, radius, BLOOD)
end

-- A burnt hole, wider than it is deep.
function Ground.crater(p, radius: number, depth: number)
	if not marks then
		return
	end
	local z = Ground.at(p.x, p.y, p.z)
	if z and p.z - z <= radius then
		stroke(MODE.Dig, Vector3(p.x, p.y, z + radius - depth), radius)
	end
	Ground.scorch(p, radius * 1.4, z)
end

-- Blackens the ground and the track around a point. z is the ground's height there, if known.
function Ground.scorch(p, radius: number, z: number?)
	if not marks then
		return
	end
	if onMark then
		onMark(p, radius, "soot")
	end
	z = z or Ground.at(p.x, p.y, p.z)
	if z and p.z - z <= radius then
		stroke(MODE.Paint, Vector3(p.x, p.y, z), radius, { paintColor = SOOT })
	end
end

-- How deep a point is under the ground, or nil when it isn't: there is ground above and nothing
-- below.
function Ground.buried(p): number?
	local up = Game.Raycast(p, UP, 900, nil, LAND)
	if not up or not up.terrain or Game.Raycast(p, DOWN, 900, nil, LAND) then
		return nil
	end
	return up.distance
end

-- Whether a point is inside of the ground: a wall or a hill goes on above it.
function Ground.inside(p): boolean
	local up = Game.Raycast(p, UP, 4000, nil, LAND)
	return up ~= nil and up.terrain and not Game.Raycast(p, DOWN, 900, nil, LAND)
end

-- how much of the ground's bumps a stretch of a bridge evens out
local BUMP = 20

-- Whether all of the ground around a point is lower than a slope through it, but for bumps. rise is
-- how much the slope climbs along x and y for each unit.
function Ground.under(p, rise: Vector2, radius: number): boolean
	if Ground.inside(p + Vector3(0, 0, BUMP)) then
		return false
	end
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		for _, share in { 0.5, 0.9 } do
			local dx, dy = math.cos(a) * radius * share, math.sin(a) * radius * share
			if Ground.inside(p + Vector3(dx, dy, dx * rise.x + dy * rise.y + BUMP)) then
				return false
			end
		end
	end
	return true
end

-- Takes a big piece out of the ground.
function Ground.collapse(x: number, y: number, z: number, radius: number)
	stroke(MODE.Dig, Vector3(x, y, z), radius)
end

-- Evens the ground out at height z. normal is the way up from it, straight up when left out.
function Ground.flatten(x: number, y: number, z: number, radius: number, normal: Vector3?)
	local at = Vector3(x, y, z)
	stroke(MODE.Flatten, at, radius, { target = at }, normal)
end

-- the last stretches of bridge: where their middles are, and how much each climbs
local stretches: { { at: Vector3, rise: Vector2 } } = {}
-- how many of them count, how far from its middle one reaches, and how far off its height the ground can be
local STRETCHES, STRETCH, OFF = 80, 330, 40

-- Whether the ground at (x, y), at height z, is a bridge.
function Ground.bridged(x: number, y: number, z: number): boolean
	for _, s in stretches do
		local dx, dy = x - s.at.x, y - s.at.y
		if
			dx * dx + dy * dy < STRETCH * STRETCH
			and math.abs(s.at.z + dx * s.rise.x + dy * s.rise.y - z) < OFF
		then
			return true
		end
	end
	return false
end

local EARTH = { wood = ByteColor(122, 88, 58, 255), ore = ByteColor(120, 116, 112, 255) }

-- how much smaller a stroke gets beside higher ground, until it doesn't reach it
local SMALLER = { 1, 0.7, 0.45, 0.3 }

-- Fills in a stretch of a bridge around a point: a flat top at height z that arches over what
-- is below. rise is how much it climbs along x and y for each unit, and ahead is the way it goes, 1 long.
-- from is what it is made of. One stroke is only flat in its middle, so several go side by side, but
-- none where keep(point) is true. It never cuts into higher ground. Returns whether there was anything
-- to fill.
function Ground.bridge(
	at: Vector3,
	rise: Vector2,
	ahead: Vector2,
	radius: number,
	from: string,
	keep: any
): boolean
	local normal, spots = Vector3(-rise.x, -rise.y, 1):Normalized(), {}
	-- finds all of the places before the ground changes
	for i = -1, 1 do
		for j = -1, 1 do
			local along, aside = i * radius / 2, j * radius / 2
			local dx = ahead.x * along - ahead.y * aside
			local dy = ahead.y * along + ahead.x * aside
			local p = at + Vector3(dx, dy, dx * rise.x + dy * rise.y)
			if keep(p) then
				continue
			end
			for _, share in SMALLER do
				if Ground.under(p, rise, radius * share) then
					table.insert(spots, { p = p, radius = radius * share })
					break
				end
			end
		end
	end
	for _, s in spots do
		Ground.flatten(s.p.x, s.p.y, s.p.z, s.radius, normal)
		stroke(MODE.Paint, s.p, s.radius, { paintColor = EARTH[from] })
	end
	if #spots > 0 then
		table.insert(stretches, { at = at, rise = rise })
		if #stretches > STRETCHES then
			table.remove(stretches, 1)
		end
	end
	return #spots > 0
end

-- The height of the water, or nil in a world without any.
function Ground.water(): number?
	local water = Environment.water
	return water and water.waterHeight
end

-- how far to look for dry ground, how far apart, and how high above the water it has to be
local SHORE, SHORE_STEP, DRY = 1600, 80, 25

-- The dry ground that is the least of a detour for a swimmer at p on its way to a goal, or nil.
function Ground.shore(p, goal): Vector3?
	local water = Ground.water()
	if not water then
		return nil
	end
	local best, least = nil, math.huge
	for i = 0, 15 do
		local a = i * math.pi / 8
		for far = SHORE_STEP, SHORE, SHORE_STEP do
			local x, y = p.x + math.cos(a) * far, p.y + math.sin(a) * far
			local z, inside = Ground.at(x, y, water + 60)
			if not z or inside then
				-- a wall, or ground that isn't there yet
				break
			elseif z > water + DRY then
				local way = far + math.sqrt((x - goal.x) ^ 2 + (y - goal.y) ^ 2)
				if way < least then
					best, least = Vector3(x, y, z), way
				end
				break
			end
		end
	end
	return best
end

function Ground.setWater(z: number)
	local water = Environment.water
	if water then
		water.waterHeight = z
	end
end

local GRAVEL = { ByteColor(112, 112, 114, 255), ByteColor(134, 133, 131, 255) }

-- Covers the ground around a point with gravel. n picks one of its grays.
function Ground.gravel(x: number, y: number, z: number, radius: number, n: number)
	stroke(
		MODE.Paint,
		Vector3(x, y, z),
		radius,
		{ paintColor = GRAVEL[n % #GRAVEL + 1], surfaceOnly = true }
	)
end

-- Digs a tree up by its foot.
function Ground.fell(x: number, y: number, z: number)
	stroke(MODE.Dig, Vector3(x, y, z - 20), 64)
end

-- Digs that take a tree along: how big each is, and how high above the foot. The middle of a big tree
-- can be far from that of its trunk, so each reaches farther than the one before, but none is deep.
local FELLS = { { 64, -20 }, { 150, 100 }, { 200, 150 }, { 260, 205 } }

-- Whether a trunk still stands on a foot.
local function stands(foot: Vector3, wide: number): boolean
	if wide < 110 then
		-- a thin one leans or has gaps: look at a few heights
		local high = 0
		for _, up in { 90, 130, 170, 210 } do
			local at, reach = foot + Vector3(0, 0, up), wide / 2 + 50
			if
				Game.Raycast(at - Vector3(reach, 0, 0), Vector3(1, 0, 0), 2 * reach, nil, LAND)
				or Game.Raycast(at - Vector3(0, reach, 0), Vector3(0, 1, 0), 2 * reach, nil, LAND)
			then
				high += 1
			end
		end
		return high >= 2
	end
	local n, r = 0, wide / 2 + 80
	for _, s in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local d = Vector3(s[1], s[2], 0)
		local from = Vector3(foot.x, foot.y, foot.z + 130) - d * r
		if Game.Raycast(from, d, r - 5, nil, LAND) then
			n += 1
		end
	end
	return n >= 3
end

-- how many times the ground was put back: digging that was still going on then ends
local resets = 0

-- Takes a tree away, over a moment for a big one, and then calls done with whether it's gone.
function Ground.fellTree(foot: Vector3, wide: number, done: (boolean) -> ())
	local began = resets
	task.spawn(function()
		for _, f in FELLS do
			if resets ~= began then
				return
			end
			stroke(MODE.Dig, foot + Vector3(0, 0, f[2]), f[1])
			task.wait(0.5)
			if not stands(foot, wide) then
				done(true)
				return
			end
		end
		done(false)
	end)
end

-- how wide trunks can be at the foot: the oldest trees flare out a lot
local WIDTHS = { 60, 110, 170, 240, 330, 440, 560 }
-- from this width on, it has to be tall too, or a knoll would count
local WIDE = 240

-- The far side of what stands at p, seen along d: how far it is, or nil when it goes on.
local function farSide(p: Vector3, d: Vector3): number?
	for _, w in WIDTHS do
		local back = Game.Raycast(p + d * w, -d, w - 2, nil, LAND)
		if back and back.terrain and back.distance > 3 then
			return w - back.distance
		end
	end
	return nil
end

-- The foot of the tree that a swing or shot hit at a point, and how wide it is there, or nil when it
-- hit the ground. A trunk has air behind it.
function Ground.trunk(p, direction): (Vector3?, number?)
	local len = math.max(math.sqrt(direction.x ^ 2 + direction.y ^ 2), 0.01)
	local d = Vector3(direction.x / len, direction.y / len, 0)
	local deep = farSide(p, d)
	if not deep then
		return nil
	end
	local mid = p + d * (deep / 2)
	if deep > WIDE / 2 then
		-- a swing at its edge meets only part of a wide one: go by its sides too
		local side = Vector3(-d.y, d.x, 0)
		local a, b = farSide(mid, side), farSide(mid, -side)
		if not a or not b then
			return nil
		end
		mid += side * ((a - b) / 2)
		deep = math.max(deep, a + b)
	end
	if deep > WIDE then
		for _, up in { 200, 330 } do
			local from = Vector3(mid.x, mid.y, p.z + up) - d * deep
			if not Game.Raycast(from, d, 2 * deep, nil, LAND) then
				return nil
			end
		end
	end
	-- in front of its roots
	for _, off in { 25, 70, 130, 200 } do
		if off > 25 and off > deep then
			break
		end
		local z = Ground.at(p.x - d.x * off, p.y - d.y * off, p.z - 60)
		if z and p.z - z > 20 then
			return Vector3(mid.x, mid.y, z), deep
		end
	end
	return nil
end

-- Puts back all of the ground that was dug and painted, and the trees.
function Ground.reset()
	resets += 1
	marks = false
	changed, stretches = {}, {}
	local world = Terrain.world
	if world and world.hasEdits then
		world:ClearEdits()
	end
end

return Ground
