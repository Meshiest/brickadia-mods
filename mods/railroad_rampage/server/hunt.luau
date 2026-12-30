--!nonstrict
-- Squads that come for one player: one that stands still for too long, or that no enemy has hurt in a
-- while, so nobody can sit a run out.

local Tuning = require("./tuning")
local State = require("./state")
local Carry = require("./carry")
local Map = require("./map")
local Mobs = require("./mobs")
local Track = require("./track")

local Hunt = {}

-- by tostring(character): { at, since, calm }: where it stands since when, and when something last came
-- for it
local seen = {}
local nextAt = 0

-- Which of some players to go for, or nil: the one that stood still the longest past the limit, or else
-- the one that was left alone the longest. players are { still, calm }, in seconds.
function Hunt.pick(players: { any }): number?
	local best, most = nil, 0
	for i, p in players do
		local still = p.still - Tuning.huntStillSeconds
		-- standing still counts for more than any time without a fight
		local score = if still > 0 then 100000 + still else p.calm - Tuning.huntCalmSeconds
		if score > most then
			best, most = i, score
		end
	end
	return best
end

-- Of all characters, the ones that enemies go for: not those who ride in a Passenger Princess wagon, unless
-- that is more than half of them. riding is Train.riders().
function Hunt.prey(all: { any }, riding: { [string]: boolean }): { any }
	if next(riding) == nil then
		return all
	end
	local out = {}
	for _, c in all do
		if not riding[tostring(c)] then
			table.insert(out, c)
		end
	end
	return if #out * 2 >= #all then out else all
end

-- Whether a character has stood still for so long that it counts as away.
function Hunt.away(character): boolean
	local s = seen[tostring(character)]
	return s ~= nil and os.clock() - s.since > Tuning.huntStillSeconds
end

-- Keeps track of who moves and who gets hurt, and sends a squad when it is time. Call it a few times a
-- second while enemies come.
function Hunt.step(characters: { any }, now: number)
	local list, current = {}, {}
	for i, c in characters do
		local k, p = tostring(c), c.position
		local s = seen[k] or { at = p, since = now, calm = now }
		-- one in a seat has a gun to work with
		if s.at:Dist(p) > Tuning.huntStillUnits or Carry.of(c).mounted then
			s.at, s.since = p, now
		end
		s.calm = math.max(s.calm, Mobs.hurtTime(c) or 0)
		current[k] = s
		list[i] = { still = now - s.since, calm = now - s.calm }
	end
	seen = current
	if now < nextAt then
		return
	end
	nextAt = now + Tuning.huntSeconds / State.crowd()
	local i = Hunt.pick(list)
	if not i then
		return
	end
	local prey = characters[i]
	local p = prey.position
	-- squads still come when the other enemies are at their limit
	local room = State.mostMobs() + Tuning.huntMost - Mobs.count() - Mobs.coming()
	local size = math.min(2 + State.level() // 3, Tuning.huntMost, room)
	Mobs.hunt(prey, Map.nodeAt(p.x, p.y, Track.firstNode()), size, function()
		local s = seen[tostring(prey)]
		if s then
			s.calm = os.clock()
		end
	end)
end

function Hunt.clear()
	seen, nextAt = {}, 0
end

return Hunt
