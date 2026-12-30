--!strict
-- Where the canyons of assets/terrain/world.luau run: starts runs on their floor, and leads
-- the route along them and over their rivers. The numbers here are the same as there: change both.

local Tuning = require("./tuning")

local Canyon = {}

local ROW = 16000
local FLOOR = 1800
local RIVER = 6000
local BED_HALF = 100
local BANK = 700
local LEAN = 0.7
-- The branches beside each canyon, north (1) and south (-1) of it: how far they go away from it, and how
-- long and where the waves are along which they leave it and come back.
local BRANCH, FULL = 2800, 0.85
local BRANCHES = {
	-- one comes back about where the other leaves
	[1] = { wave = 2700, turn = 1.3, at = 0 },
	[-1] = { wave = 2700, turn = 1.3, at = 2.6 },
}
-- how far a branch is from another where both have a floor of their own, and where a wall stands between
local APART, WALLED = 900, 1900

-- How high the water stands: under the floors, so only rivers and deep holes have any.
Canyon.WATER = 1470

-- A biome that every world with canyons has.
Canyon.MARK = "ForestCanyon"

-- The number of the canyon that y belongs to.
function Canyon.row(y: number): number
	return math.floor(y / ROW + 0.5)
end

-- The middle of a canyon at x.
function Canyon.middle(x: number, row: number): number
	return row * ROW + 1400 * math.sin(x / 2600 + 2.1 * row) + 600 * math.sin(x / 1150 + 4.7 * row)
end

-- How far a branch is from the middle at x, below 0 for the south one. 0 where it is one with the
-- canyon, and for side 0, the canyon itself.
function Canyon.arm(x: number, row: number, side: number): number
	local b = BRANCHES[side]
	if not b then
		return 0
	end
	local s = math.clamp(math.sin(x / b.wave + b.turn * row + b.at) / FULL, 0, 1)
	return side * BRANCH * s * s * (3 - 2 * s)
end

-- The middle of a branch's floor at x.
function Canyon.line(x: number, row: number, side: number): number
	return Canyon.middle(x, row) + Canyon.arm(x, row, side)
end

-- The branch whose floor is closest to a point: 0 for the canyon itself.
function Canyon.branch(x: number, y: number, row: number): number
	local best, side = math.huge, 0
	for _, s in { 0, 1, -1 } do
		local off = math.abs(y - Canyon.line(x, row, s))
		if off < best then
			best, side = off, s
		end
	end
	return side
end

-- The next place past x where a branch leaves a canyon: x there, the side of the branch, and full,
-- where it is all the way out.
function Canyon.fork(x: number, row: number): { x: number, side: number, full: number }
	local best = nil
	for side, b in BRANCHES do
		-- the part of a wave after which a branch is APART
		local out, turn = math.asin(0.377 * FULL), 2 * math.pi
		local shift = b.turn * row + b.at
		local k = math.floor((x / b.wave + shift - out) / turn) + 1
		local at = (k * turn + out - shift) * b.wave
		if not best or at < best.x then
			best = { x = at, side = side, full = (k * turn + math.asin(FULL) - shift) * b.wave }
		end
	end
	return best :: any
end

-- Whether a branch has a floor of its own at x.
function Canyon.apart(x: number, row: number, side: number): boolean
	return math.abs(Canyon.arm(x, row, side)) >= APART
end

-- How far from east the track can turn, in degrees. All canyons and branches lead east, and turn up to 70
-- from it. Going back along one takes 110 or more, and there is nothing left to harvest that way.
local BACK = 105

-- Whether track that turns from one heading to another leads back the way the canyon came. Track that
-- already does can still turn out of it.
function Canyon.back(from: number, to: number): boolean
	return math.abs(to) > BACK and math.abs(to) >= math.abs(from)
end

-- Half the floor's width across the canyon.
function Canyon.half(x: number, row: number): number
	return 610 + 220 * math.sin(x / 1700 + 3.1 * row)
end

-- Where the top of the wall beside a branch starts at x: side is 1 for north, -1 for south. Between two
-- branches it is the middle of the rock that parts them.
function Canyon.rim(x: number, row: number, side: number, branch: number): number
	local at = branch
	while at ~= side do
		local here, there = Canyon.line(x, row, at), Canyon.line(x, row, at + side)
		if math.abs(there - here) >= WALLED then
			return (here + there) / 2
		end
		at += side
	end
	local line = Canyon.line(x, row, at)
	local slope = (Canyon.line(x + 20, row, at) - line) / 20
	return line + side * (Canyon.half(x, row) + 990) * math.sqrt(1 + slope * slope)
end

-- The height of a canyon's floor at x, as if no river crossed it there.
function Canyon.floor(x: number, row: number): number
	return FLOOR + 130 * math.sin(x / 1500 + row)
end

-- How far a point is from the middle of the river at x, which runs square across a branch.
local function across(x: number, y: number, at: number, row: number, side: number): number
	local climb = (Canyon.line(at + 10, row, side) - Canyon.line(at - 10, row, side)) / 20
	local lean = math.clamp(climb, -LEAN, LEAN)
	return math.abs(x - at + lean * (y - Canyon.line(at, row, side))) / math.sqrt(1 + lean * lean)
end

-- How far a point is down a river's bank: 0 away from rivers, and 1 on a river's bed.
function Canyon.river(x: number, y: number): number
	local row, at = Canyon.row(y), (math.floor(x / RIVER) + 0.5) * RIVER
	local off = across(x, y, at, row, 0)
	local over = y - Canyon.middle(at, row)
	local side = if over > 0 then 1 else -1
	local arm = Canyon.arm(at, row, side)
	if arm ~= 0 then
		local s = math.clamp((over / arm - 0.38) / 0.24, 0, 1)
		off += (across(x, y, at, row, side) - off) * s * s * (3 - 2 * s)
	end
	return math.clamp(1 - (off - BED_HALF) / BANK, 0, 1)
end

-- how far a canyon can lead to the side along the first track, and how far from its walls the rest of the
-- start stays, which goes straight on too
local STRAIGHT, WALL = 250, 200

-- A random point on the floor of any canyon, in any of the lands, where the first track can go straight on
-- toward +X.
function Canyon.start(rng): Vector3
	local best, bestX, bestRow = math.huge, 0, 0
	local track = Tuning.startPieces * Tuning.pieceUnits
	for _ = 1, 400 do
		-- past one river, with room to get going before the next
		local row, x = rng:int(-20, 20), rng:int(-20, 20) * RIVER + 4100 + rng:int(0, 7) * 160
		local from, off = Canyon.middle(x, row), 0
		for ahead = -480, Tuning.startTiles * Tuning.tileUnits, 160 do
			local most = if ahead <= track then STRAIGHT else Canyon.half(x + ahead, row) - WALL
			off = math.max(off, math.abs(Canyon.middle(x + ahead, row) - from) / most)
		end
		if off < best then
			best, bestX, bestRow = off, x, row
		end
		if best <= 1 then
			break
		end
	end
	return Vector3(bestX, Canyon.middle(bestX, bestRow), Canyon.floor(bestX, bestRow))
end

return Canyon
