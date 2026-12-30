--!nonstrict
-- How long a Railbreaker lasts: about as long in every part of a run, for any number of players, and with
-- any guns. Its health follows the guns that the players have, and nobody hurts it faster than their
-- share.

local Tuning = require("./tuning")

local Boss = {}

-- how many seconds' worth of their share somebody can do at once
local BURST = 2

-- The health of one that comes for players whose guns do this much in a second together.
function Boss.health(perSecond: number): number
	return perSecond * Tuning.bossAim * Tuning.bossFiring * Tuning.bossSeconds
end

-- The health of a big enemy, for this many players whose guns do this much in a second together: enough
-- for several of them, and less when there are fewer. A health of 10 is a normal one.
function Boss.together(perSecond: number, players: number, health: number): number
	local each = perSecond / math.max(players, 1) * Tuning.bossAim
	return each * math.clamp(players, 1, Tuning.heavyPlayers) * Tuning.heavySeconds * health / 10
end

-- The health of a giant, for this many players whose guns do this much in a second each. Each further one adds
-- less than the first, so that it never takes a crew longer than somebody alone.
function Boss.giant(each: number, players: number): number
	local most = each * Tuning.bossAim * Tuning.giantSeconds
	return most * (1 + Tuning.giantMore * (math.max(players, 1) - 1))
end

-- The most health of a small enemy, so that one player can always bring it down.
function Boss.alone(perSecond: number, players: number, health: number): number
	return perSecond / math.max(players, 1) * Tuning.bossAim * Tuning.smallSeconds * health
end

-- The least health of a small enemy, so that the best guns don't go through them like paper.
function Boss.least(perSecond: number, players: number, health: number): number
	return perSecond / math.max(players, 1) * Tuning.bossAim * Tuning.smallLeastSeconds * health
end

-- How much of a hit counts. shares has what everyone has left to do, by who, and perSecond is what the
-- guns of this one do in a second.
function Boss.allow(shares, who: string, perSecond: number, amount: number, now: number): number
	local rate = perSecond * Tuning.bossAim
	local s = shares[who] or { left = rate * BURST, at = now }
	shares[who] = s
	s.left = math.min(s.left + rate * (now - s.at), rate * BURST)
	s.at = now
	local got = math.min(amount, s.left)
	s.left -= got
	return got
end

return Boss
