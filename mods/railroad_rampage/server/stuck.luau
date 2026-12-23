--!nonstrict
-- Gets players out who are caught in the train: under it, between two wagons, or inside of one.

local Tuning = require("./tuning")
local Carry = require("./carry")
local Ground = require("./ground")
local Train = require("./train")

local Stuck = {}

-- Half the width where the train is above a player, how far along a wagon that goes, and how far from
-- its middle the gap to the next one is. UNDER and TOP are heights above the ground at the rails.
local HALF_WIDTH, BODY, REACH, GAP = 36, 106, 125, 94
local UNDER, TOP = 50, 95
-- how far to the side a player gets out, and how far above the ground
local ASIDE, UP = 95, 60

-- by tostring(character): since when it is caught
local since = {}

-- The wagon that a point is caught in or by, and the point as the wagon sees it, or nil.
function Stuck.caught(p, wagons): (any, Vector3?)
	local gap, at, near = nil, nil, 0
	for _, w in wagons do
		if w.coming or not w.grid.alive then
			continue
		end
		local q = w.grid.transform:InverseTransformPos(p)
		if math.abs(q.x) > REACH or math.abs(q.y) > 60 or q.z < -80 or q.z > 160 then
			continue
		end
		local middle = math.abs(q.y) < HALF_WIDTH
		if middle and math.abs(q.x) < BODY and q.z < UNDER then
			return w, q
		end
		near += 1
		if middle and math.abs(q.x) > GAP and q.z < TOP then
			gap, at = w, q
		end
		for _, hit in Game.OverlapSphere(p, 5, nil, Enum.TraceTarget.Brick) do
			if hit.grid == w.grid then
				return w, q
			end
		end
	end
	if near > 1 then
		return gap, at
	end
	return nil, nil
end

-- Puts a character beside a wagon: on its own side, unless the ground there is a wall or a pit.
local function free(character, w, q: Vector3)
	local t = w.grid.transform
	local side = if q.y < 0 then -1 else 1
	local spot = nil
	for _, s in { side, -side } do
		local p = t:TransformPos(Vector3(math.clamp(q.x, -80, 80), ASIDE * s, 0))
		local z = Ground.at(p.x, p.y, p.z)
		if z and math.abs(z - p.z) < 120 then
			spot = Vector3(p.x, p.y, z + UP)
			break
		end
	end
	-- on the roof when there is no room on either side
	spot = spot or t:TransformPos(Vector3(0, 0, 200))
	character.transform = Transform(spot, character.transform.rotation)
	character.velocity = Vector3(0, 0, 0)
end

-- Frees the characters that have been caught for a moment. Call it a few times a second.
function Stuck.step(characters)
	local now, wagons = os.clock(), Train.wagons()
	for _, c in characters do
		local k = tostring(c)
		local w, q = nil, nil
		-- a player in a seat is part of the wagon
		if not Carry.of(c).mounted then
			w, q = Stuck.caught(c.position, wagons)
		end
		if not w then
			since[k] = nil
		elseif not since[k] then
			since[k] = now
		elseif now - since[k] >= Tuning.stuckSeconds then
			since[k] = nil
			free(c, w, q)
		end
	end
end

function Stuck.clear()
	since = {}
end

return Stuck
