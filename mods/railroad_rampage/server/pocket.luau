--!nonstrict
-- Gets players out who are caught in the land: in the middle of the ground, or in a hollow under it.

local Tuning = require("./tuning")
local Carry = require("./carry")

local Pocket = {}

local LAND = Enum.TraceTarget.WorldStatic
local UP, DOWN = Vector3(0, 0, 1), Vector3(0, 0, -1)
-- a player this close to the ground with its middle is inside of it, not beside it
local INSIDE = 9
local SIDES = { UP, DOWN, Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0) }
-- how far above the ground a player is set down
local STAND = 40

-- the ways out that a hollow could have
local WAYS = {}
for i = 0, 7 do
	local a = i / 8 * math.pi * 2
	for _, rise in { 0, 0.5, 1.3 } do
		table.insert(WAYS, Vector3(math.cos(a), math.sin(a), rise):Normalized())
	end
end

-- how often to look at each player
local EVERY = 0.5

-- by tostring(character): { at, since, inside, freed, times, look }
local seen = {}

local function land(p, way, far: number)
	local hit = Game.Raycast(p, way, far, nil, LAND)
	return if hit and hit.terrain then hit else nil
end

-- Whether a point is in the middle of the ground.
function Pocket.inside(p): boolean
	for _, way in SIDES do
		if land(p, way, INSIDE) then
			return true
		end
	end
	return false
end

-- Whether a point has ground on every side but for a few gaps.
function Pocket.closed(p): boolean
	local open = 0
	for _, way in WAYS do
		if not land(p, way, Tuning.pocketUnits) then
			open += 1
			if open > Tuning.pocketGaps then
				return false
			end
		end
	end
	return true
end

-- The closest place in the open where a player can stand, or nil. Places on the same height count
-- as closer.
function Pocket.exit(p): Vector3?
	local best, least = nil, math.huge
	for ring = 0, 6 do
		for i = 0, if ring == 0 then 0 else 7 do
			local a, r = i / 8 * math.pi * 2, ring * 100
			local x, y = p.x + math.cos(a) * r, p.y + math.sin(a) * r
			local hit = land(Vector3(x, y, p.z + 900), DOWN, 1500)
			if not hit or hit.distance < 2 or hit.normal.z < 0.75 then
				continue
			end
			local cost = r + 2 * math.abs(hit.position.z - p.z)
			if cost < least then
				best, least = Vector3(x, y, hit.position.z + STAND), cost
			end
		end
	end
	return best
end

-- Notes that a player is at work where it stands.
function Pocket.busy(character)
	local s = seen[tostring(character)]
	if s then
		s.since = os.clock()
	end
end

-- Frees the characters that have been caught for a while. home(character) takes one back to the
-- train, for when there is no way out close by, or it is caught again and again.
function Pocket.step(characters, home: (any) -> ())
	local now = os.clock()
	for _, c in characters do
		local k, p = tostring(c), c.position
		local s = seen[k]
		if not s then
			-- not everyone in the same moment
			s = { at = p, since = now, times = 0, freed = 0, look = now + math.random() * EVERY }
			seen[k] = s
		end
		if now < s.look then
			continue
		end
		s.look = now + EVERY
		local inside = Pocket.inside(p)
		if Carry.of(c).mounted or not (inside or land(p, UP, 900)) then
			s.at, s.since, s.inside = p, now, nil
			continue
		end
		s.inside = if inside then s.inside or now else nil
		if s.at:Dist(p) > Tuning.pocketUnits then
			s.at, s.since = p, now
		end
		-- one that walks around under a ledge isn't caught, unless it is closed off
		local still = s.at:Dist(p) < Tuning.pocketStillUnits
		local waited = now - s.since
		local caught = (s.inside and now - s.inside >= Tuning.pocketInsideSeconds)
			or (still and waited >= Tuning.pocketStillSeconds)
			or (waited >= Tuning.pocketSeconds and Pocket.closed(p))
		if not caught then
			continue
		end
		s.times = if now - s.freed < 60 then s.times + 1 else 1
		s.freed, s.since, s.inside = now, now, nil
		local out = if s.times <= 2 then Pocket.exit(p) else nil
		if out then
			c.transform = Transform(out, c.transform.rotation)
			c.velocity = Vector3(0, 0, 0)
			s.at = out
		else
			home(c)
		end
	end
end

-- Forgets where a player was, for one that goes through the ground on purpose.
function Pocket.forget(character)
	seen[tostring(character)] = nil
end

function Pocket.clear()
	seen = {}
end

return Pocket
