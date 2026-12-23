--!nonstrict
-- Train stops: every so many tracks the train waits for a while, and the wagons that make things rest.
-- Players can still load them. More than half of the players can vote to go on sooner.

local State = require("./state")

local Stops = {}

-- the distance of the last stop, until when the train waits, if it does, and who voted to go on
local last, untilTime, by = 0, nil, {}

function Stops.reset()
	last, untilTime, by = 0, nil, {}
end

-- The distance of the next stop in tracks, or nil when there are none.
function Stops.next(): number?
	local every = State.rule().stopEvery
	return if every > 0 then last + every else nil
end

-- Whether the train waits at a stop.
function Stops.on(): boolean
	return untilTime ~= nil
end

function Stops.left(now: number): number
	return if untilTime then math.max(untilTime - now, 0) else 0
end

-- Starts a stop at a distance. Returns how long it is.
function Stops.begin(now: number, tiles: number): number
	local rule = State.rule()
	-- stops that lie behind already, because a host just set them closer together, are left out
	last = math.max(last + rule.stopEvery, tiles - tiles % math.max(rule.stopEvery, 1))
	untilTime, by = now + rule.stopSeconds, {}
	return rule.stopSeconds
end

function Stops.finish()
	untilTime, by = nil, {}
end

-- Votes to go on. Returns whether that is new.
function Stops.vote(who: string): boolean
	if not untilTime or by[who] then
		return false
	end
	by[who] = true
	return true
end

function Stops.voted(who: string): boolean
	return by[who] == true
end

-- How many of these players voted to go on, and how many of them it takes.
function Stops.count(players: { string }): (number, number)
	local n = 0
	for _, who in players do
		n += if by[who] then 1 else 0
	end
	return n, #players // 2 + 1
end

return Stops
