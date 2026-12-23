--!nonstrict
-- The line a rail takes between two mounts. The game draws a cubic curve that leaves and
-- arrives the way the mounts face, with its handles 0.4 of the way between them. Ends are
-- { x, y, z, yaw, pitch }, in units and degrees, with a pitch above 0 uphill; lengths are studs.

local Curve = {}

local HANDLE = 0.4
local STEPS = 12

local function point(c, t: number): (number, number, number)
	local u = 1 - t
	local a, b, d, e = u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t
	return a * c[1] + b * c[4] + d * c[7] + e * c[10],
		a * c[2] + b * c[5] + d * c[8] + e * c[11],
		a * c[3] + b * c[6] + d * c[9] + e * c[12]
end

function Curve.new(from, to)
	local dx, dy, dz = to.x - from.x, to.y - from.y, to.z - from.z
	local handle = HANDLE * math.sqrt(dx * dx + dy * dy + dz * dz)
	local a, b = math.rad(from.yaw), math.rad(to.yaw)
	local up, down = math.rad(from.pitch or 0), math.rad(to.pitch or 0)
	local flatA, flatB = math.cos(up) * handle, math.cos(down) * handle
	local c = {
		from.x,
		from.y,
		from.z,
		from.x + math.cos(a) * flatA,
		from.y + math.sin(a) * flatA,
		from.z + math.sin(up) * handle,
		to.x - math.cos(b) * flatB,
		to.y - math.sin(b) * flatB,
		to.z - math.sin(down) * handle,
		to.x,
		to.y,
		to.z,
	}
	-- the length up to each step, from short chords
	local sums, x, y, z = { 0 }, c[1], c[2], c[3]
	for i = 1, STEPS * 4 do
		local nx, ny, nz = point(c, i / (STEPS * 4))
		local sum = sums[#sums] + math.sqrt((nx - x) ^ 2 + (ny - y) ^ 2 + (nz - z) ^ 2) / 10
		x, y, z = nx, ny, nz
		if i % 4 == 1 then
			table.insert(sums, sum)
		else
			sums[#sums] = sum
		end
	end
	c.sums, c.length = sums, sums[#sums]
	return c
end

-- The point at share f of a curve's length: x, y, z, and the heading and pitch in degrees.
function Curve.at(c, f: number): (number, number, number, number, number)
	local want, i = math.clamp(f, 0, 1) * c.length, 1
	while i < STEPS and c.sums[i + 1] < want do
		i += 1
	end
	local t = (i - 1 + (want - c.sums[i]) / math.max(c.sums[i + 1] - c.sums[i], 1e-6)) / STEPS
	local x, y, z = point(c, t)
	local ax, ay, az = point(c, math.max(t - 0.01, 0))
	local bx, by, bz = point(c, math.min(t + 0.01, 1))
	local flat = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
	return x, y, z, math.deg(math.atan2(by - ay, bx - ax)), math.deg(math.atan2(bz - az, flat))
end

return Curve
