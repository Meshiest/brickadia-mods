--!nonstrict
-- Squads: bandits that come and move as a group, some with a healer. A squad gathers, picks a player,
-- takes up a line at some distance from it, and moves around it every few seconds. It aims and fires
-- together, so there is time between its shots to hit back. The healer stands behind the line.

local Tuning = require("./tuning")
local Assets = require("./assets")
local Map = require("./map")
local State = require("./state")

local Squads = {}

-- each is { members, coming = how many are still to come, prey, station, facing, and when it does what }
local squads = {}
local rng = nil

-- how far apart they stand, how far behind every other one is, and how far behind the healer is
local GAP, BACK, HEALER = 85, 50, 190
-- how far around its prey a squad moves, in degrees, and what else it tries when it sees nothing there
local FLANK = { 25, 60 }
local TRIES = { 0, 30, -30, 60, -60 }
local EYES = Vector3(0, 0, 70)

local function flat(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

function Squads.handlers(h)
	rng = h.rng
end

function Squads.all()
	return squads
end

function Squads.count(): number
	return #squads
end

function Squads.clear()
	squads = {}
end

-- Whether bandits come in squads by now.
function Squads.on(): boolean
	return State.level() >= Tuning.squadLevel
end

-- How many bandits are in a squad for this crew.
function Squads.size(): number
	local least, most = Tuning.squadSize[1], Tuning.squadSize[2]
	return math.round(least + (most - least) * (State.crew() - 1) / (Tuning.maxCrew - 1))
end

-- How many squads there can be.
function Squads.most(): number
	return math.clamp(1 + (State.level() - Tuning.squadLevel) // 3, 0, Tuning.squadsMost)
end

-- Makes a squad that this many are on their way to.
function Squads.new(coming: number)
	local squad = {
		members = {},
		coming = coming,
		-- until when those who are there wait for the others
		waitTill = if coming > 0 then os.clock() + Tuning.squadWaitSeconds else 0,
		moveAt = 0,
		preyAt = 0,
		flankAt = 0,
		restTill = 0,
		firesFrom = 0,
		firesTill = 0,
	}
	table.insert(squads, squad)
	return squad
end

function Squads.join(squad, mob)
	mob.squad = squad
	table.insert(squad.members, mob)
end

-- Puts one without a squad into the closest one that still shoots, or into its own.
function Squads.adopt(mob)
	local best, bestD = nil, Tuning.squadJoinUnits
	for _, squad in squads do
		if squad ~= mob.squad and squad.center and squad.guns > 0 then
			local d = flat(squad.center, mob.bot.position)
			if d < bestD then
				best, bestD = squad, d
			end
		end
	end
	local old = mob.squad
	if old and not best then
		return
	elseif old then
		table.remove(old.members, table.find(old.members, mob) or #old.members + 1)
	end
	Squads.join(best or Squads.new(0), mob)
end

-- Where the ith of n in a line stands, as { along, back }: along is to the side, and back away from who
-- they face.
function Squads.slot(i: number, n: number): { number }
	return { (i - (n + 1) / 2) * GAP, if i % 2 == 0 then BACK else 0 }
end

-- Whether the squad fires now, or only gets ready to or rests.
function Squads.fires(squad, now: number): boolean
	return now >= squad.firesFrom and now < squad.firesTill
end

-- Notes that one of a squad has a player in its sights. The squad then takes aim, which is heard, and
-- fires.
function Squads.spot(squad, now: number)
	if squad.waiting then
		local prey = squad.prey
		if not prey or flat(prey.position, squad.center) > Tuning.squadUnits then
			return
		end
	end
	if now >= squad.restTill and now >= squad.firesTill then
		squad.firesFrom = now + Tuning.squadAimSeconds
		squad.firesTill = squad.firesFrom + Tuning.squadFireSeconds
		squad.restTill = squad.firesTill + Tuning.squadRestSeconds
		Assets.sound("bell", squad.center, 1, 0.8)
	end
end

local function isOpen(x: number, y: number): boolean
	local tile = Map.under({ x = x, y = y })
	return tile ~= nil and tile.kind == "open" and not Map.blocker(x, y, 25)
end

local function ground(x: number, y: number, z: number): Vector3
	local tile = Map.under({ x = x, y = y })
	return Vector3(x, y, if tile then Map.height(tile, x, y) else z)
end

local function clear(from: Vector3, to: Vector3): boolean
	local way = to - from
	local far = way:Len()
	return far < 1 or not Game.Raycast(from, way / far, far, nil, Enum.TraceTarget.WorldStatic)
end

-- A place on open ground at an angle around a player that a squad can shoot from, or nil.
local function lookout(prey, angle: number): Vector3?
	local p = prey.position
	for _, turn in TRIES do
		local a = angle + math.rad(turn)
		for far = Tuning.squadUnits, Tuning.squadUnits / 2, -Tuning.squadUnits / 4 do
			local x, y = p.x + math.cos(a) * far, p.y + math.sin(a) * far
			if isOpen(x, y) then
				local at = ground(x, y, p.z)
				if clear(at + EYES, prey.eyePosition) then
					return at
				end
			end
		end
	end
	return nil
end

-- The next place on the way to a player far away: along the route, so that no wall is in between.
local function march(squad, prey, first: number): Vector3
	local c, p = squad.center, prey.position
	local from, to = Map.nodeAt(c.x, c.y, first), Map.nodeAt(p.x, p.y, first)
	local node = math.abs(to - from) > 2 and Map.node(from + (if to > from then 3 else -3))
	if node then
		local x, y = Map.center(node.ix, node.iy)
		return ground(x, y, c.z)
	end
	local far = math.max(flat(c, p), 1)
	local step = math.min(far, Tuning.squadUnits) / far
	local x, y = c.x + (p.x - c.x) * step, c.y + (p.y - c.y) * step
	return ground(x, y, c.z)
end

local function move(squad, first: number, now: number)
	local c, prey = squad.center, squad.prey
	local p = prey.position
	local far = flat(c, p)
	local goal = nil
	if far < Tuning.squadUnits * 1.6 then
		local angle = math.atan2(c.y - p.y, c.x - p.x)
		if now > squad.flankAt then
			-- the first time it only takes up its line
			local side = if squad.flankAt == 0 then 0 elseif rng:next() < 0.5 then 1 else -1
			squad.flankAt = now + Tuning.squadFlankSeconds * (0.7 + rng:next() * 0.6)
			angle += side * math.rad(FLANK[1] + rng:next() * (FLANK[2] - FLANK[1]))
			squad.angle = angle
		end
		goal = lookout(prey, squad.angle or angle)
	else
		squad.flankAt = 0
	end
	goal = goal or march(squad, prey, first)
	if not squad.station or flat(squad.station, goal) > 110 then
		squad.station = goal
	end
	local way = Vector3(p.x - squad.station.x, p.y - squad.station.y, 0)
	squad.facing = if way:Len() > 1 then way:Normalized() else Vector3(1, 0, 0)
end

-- Runs from the closest player when nobody is left to stand behind.
local function flee(squad, prey)
	local c, p = squad.center, prey.position
	local far = math.max(flat(c, p), 1)
	local away = Vector3((c.x - p.x) / far, (c.y - p.y) / far, 0)
	local x, y = c.x + away.x * 300, c.y + away.y * 300
	squad.station = if far < Tuning.squadUnits and isOpen(x, y) then ground(x, y, c.z) else c
	squad.facing = away * -1
end

local function line(squad)
	local at, f = squad.station, squad.facing
	local side, i = Vector3(-f.y, f.x, 0), 0
	for _, mob in squad.members do
		local along, back = 0, HEALER
		if mob.kind ~= "healer" then
			i += 1
			local slot = Squads.slot(i, squad.guns)
			along, back = slot[1], slot[2]
		elseif squad.guns == 0 then
			back = 0
		end
		local off = side * along - f * back
		if not isOpen(at.x + off.x, at.y + off.y) then
			-- closer together where there is no room
			off *= 0.4
		end
		mob.slot = { x = at.x + off.x, y = at.y + off.y }
	end
end

-- Moves the squads. all are the characters they can go for, and first is the first route tile that is
-- still there. Call it before their members think.
function Squads.step(all: { any }, first: number, now: number)
	for i = #squads, 1, -1 do
		local squad = squads[i]
		local sum, n, guns = Vector3(0, 0, 0), 0, 0
		for j = #squad.members, 1, -1 do
			local mob = squad.members[j]
			if mob.dead or mob.removed then
				table.remove(squad.members, j)
				continue
			end
			guns += if mob.kind == "healer" then 0 else 1
			-- those who still climb down don't count yet
			if mob.bot and mob.bot.alive and not mob.over then
				sum += mob.bot.position
				n += 1
			end
		end
		squad.guns = guns
		if #squad.members == 0 and squad.coming <= 0 then
			table.remove(squads, i)
			continue
		elseif n == 0 then
			continue
		end
		squad.center = sum / n
		local prey = squad.prey
		if not prey or not table.find(all, prey) or now > squad.preyAt then
			local bestD = math.huge
			prey = nil
			for _, c in all do
				local d = flat(c.position, squad.center)
				if d < bestD then
					prey, bestD = c, d
				end
			end
			squad.prey, squad.preyAt = prey, now + Tuning.squadPreySeconds
		end
		squad.waiting = now < squad.waitTill and (squad.coming > 0 or n < #squad.members)
		if squad.waiting and prey then
			-- where the first one of them came down
			squad.station = squad.station or squad.center
			local way =
				Vector3(prey.position.x - squad.station.x, prey.position.y - squad.station.y, 0)
			squad.facing = if way:Len() > 1 then way:Normalized() else Vector3(1, 0, 0)
		elseif prey and now > squad.moveAt then
			squad.moveAt = now + 1
			if guns > 0 then
				move(squad, first, now)
			else
				flee(squad, prey)
			end
		end
		if squad.station then
			line(squad)
		end
	end
end

-- The one of a squad that needs healing most within reach of a point, or nil.
function Squads.patient(squad, p: Vector3, reach: number)
	local best, least = nil, 0.97
	for _, mob in squad.members do
		local bot = mob.bot
		if mob.kind ~= "healer" and bot and bot.alive and not mob.dead and not bot.dead then
			local left = bot.health / math.max(bot.maxHealth, 1)
			if left < least and bot.position:Dist(p) < reach then
				best, least = mob, left
			end
		end
	end
	return best
end

return Squads
