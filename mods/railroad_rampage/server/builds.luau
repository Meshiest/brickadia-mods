--!nonstrict
-- What players build beside the route during a run. It is taken away once the train is far past, or when
-- the run ends. What stood there before stays, and so does what they build elsewhere.

local Tuning = require("./tuning")
local Map = require("./map")

local Builds = {}

-- how far from its place a prefab can reach, since nothing tells its size, and how much farther than
-- its bricks a placement can
local PREFAB, MORE = 1500, 50

-- where players built: { at, radius }
local spots = {}
-- the vehicles and other loose things they put there, which can move away
local loose = {}
-- the bricks and loose things of players that were there before they built in this run, or nil when they
-- haven't yet
local before = nil

-- Everything loose that belongs to a player. The world itself has an owner below 0.
local function owned()
	local list = {}
	for _, e in Game.Entities() do
		if e.ownerId > 0 then
			table.insert(list, e)
		end
	end
	return list
end

-- Keeps in mind that a player is about to build at a point.
function Builds.add(at: Vector3, radius: number)
	if not Map.near(at, Tuning.buildUnits + radius) then
		return
	end
	if not before then
		before = {}
		for _, b in Game.globalGrid:Bricks() do
			if b.ownerId > 0 then
				before[b.id] = true
			end
		end
		for _, e in owned() do
			before[e] = true
		end
	end
	-- it is there a moment later
	local now = before
	task.delay(1, function()
		if before ~= now then
			return
		end
		for _, e in owned() do
			if not now[e] and not table.find(loose, e) and e.position:Dist(at) < radius then
				table.insert(loose, e)
			end
		end
	end)
	-- one who builds a lot does it in the same place
	for _, s in spots do
		if s.at:Dist(at) + radius <= s.radius then
			return
		end
	end
	table.insert(spots, { at = at, radius = radius + 200 })
end

local function remove(spot)
	for _, b in Game.globalGrid:InSphere(spot.at, spot.radius) do
		if b.ownerId > 0 and not before[b.id] then
			b:Delete()
		end
	end
end

-- Takes away what players built in one place where busy(point, radius) is false.
function Builds.sweep(busy: (Vector3, number) -> boolean)
	for i, s in spots do
		if not busy(s.at, s.radius) then
			table.remove(spots, i)
			remove(s)
			break
		end
	end
	for i = #loose, 1, -1 do
		local e = loose[i]
		if not e.alive then
			table.remove(loose, i)
		elseif not busy(e.position, 0) then
			table.remove(loose, i)
			e:Delete()
		end
	end
end

-- Takes away all that players built in this run.
function Builds.clear()
	for _, s in spots do
		remove(s)
	end
	for _, e in loose do
		if e.alive then
			e:Delete()
		end
	end
	spots, loose, before = {}, {}, nil
end

function Builds.hook()
	Player.PlaceBricks:Intercept(function(e)
		local half, n = e.brickType.halfSize, e.volumeSize
		local most = math.max(half.x, half.y, half.z) * 2 * math.max(n.x, n.y, n.z)
		Builds.add(e.location, most + MORE)
	end)
	Player.PlacePrefab:Intercept(function(e)
		Builds.add(Vector3(e.position.x, e.position.y, e.position.z), PREFAB)
	end)
end

return Builds
