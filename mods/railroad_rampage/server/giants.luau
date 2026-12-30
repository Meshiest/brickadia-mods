--!nonstrict
-- The giants, which come now and then instead of a Railbreaker: the Boiler Baron and the Rim Crawler, in turns.
-- One is there at a time. This ties their fights to the run: where the track goes, the players, their guns, and
-- what a giant leaves.

local Tuning = require("./tuning")
local Assets = require("./assets")
local Baron = require("./giants/baron")
local Boss = require("./boss")
local Canyon = require("./canyon")
local Common = require("./giants/common")
local Crawler = require("./giants/crawler")
local Loot = require("./loot")
local Map = require("./map")
local Mobs = require("./mobs")
local State = require("./state")
local Surface = require("@lib_ik/server/surface")
local Track = require("./track")
local Train = require("./train")

local Giants = {}

local UP = Vector3(0, 0, 1)
local KINDS = {
	baron = {
		name = "Boiler Baron",
		comes = "The Boiler Baron is coming!",
	},
	crawler = {
		name = "Rim Crawler",
		comes = "A Rim Crawler is up on the edge of the canyon!",
	},
}

-- players, say, blueprint, rng, firepower, share, and power: see Mobs.handlers
local hooks = {}
-- the giant that is there: { kind, b, shares, each, many, held }, where each is what the guns of one player do in
-- a second
local fight = nil
-- the kind that came last in this run
local last = nil

function Giants.handlers(h)
	hooks = h
end

-- The place on the line so far ahead of the engine: on the track, and past its end in the middle of the canyon.
local function floor(ahead: number, aside: number): Vector3
	if ahead == 0 and aside == 0 then
		return Train.position()
	end
	local s = Train.at() + ahead / 10
	local on = math.clamp(s, Track.first(), Track.length())
	local x, y, z = Track.at(on)
	local canyon = Map.canyon()
	if canyon and math.abs(s - on) > 1 then
		local side = Canyon.branch(x, y, canyon)
		x += (s - on) * 10
		y, z = Canyon.line(x, canyon, side), Canyon.floor(x, canyon) + 60
	end
	return Vector3(x, y + aside, z)
end

local function edge(at: Vector3, canyon: number, side: number): number
	return Canyon.rim(at.x, canyon, side, Canyon.branch(at.x, at.y, canyon))
end

-- Which side of the canyon has its edge close by all along the way that it walks up there: 1 for north, -1 for south,
-- and nil for neither. Where a branch leaves or comes back, the edge is far away on the other side of that.
local function closeSide(): number?
	local canyon = Map.canyon() or 0
	local best, least = nil, Tuning.rimUnits
	for _, side in { 1, -1 } do
		local far = 0
		for ahead = -800, 1000, 200 do
			local at = floor(ahead, 0)
			far = math.max(far, math.abs(edge(at, canyon, side) - at.y))
		end
		if far < least then
			best, least = side, far
		end
	end
	return best
end

local function rim(f, back: number, ahead: number): Vector3
	local canyon = Map.canyon() or 0
	local at = floor(ahead, 0)
	return Vector3(
		at.x,
		edge(at, canyon, f.side) + back * f.side,
		Canyon.floor(at.x, canyon) + 1700
	)
end

-- What a giant leaves on the ground.
local function reward(name: string, at: Vector3)
	local ground = Surface.cast(floor(200, 0) + UP * 200, -UP, 900)
	local hit = Surface.cast(at + UP * 200, -UP, 1500)
	-- one that hung on a wall, or stood on top of it, leaves it beside the track
	local low = hit and hit.normal.z > 0.7 and (not ground or hit.at.z - ground.at.z < 400)
	local p = if hit and low then hit.at elseif ground then ground.at else at
	Loot.drop("gold", State.coins(Tuning.giantGold), p.x, p.y, p.z, "hop")
	Loot.drop(hooks.rng:pick(Assets.CRATES), 1, p.x, p.y, p.z, true)
	hooks.say(`The {name} is down! It dropped a wagon`)
	hooks.blueprint()
end

local function handlers(f)
	return {
		players = hooks.players,
		targets = hooks.targets,
		many = function()
			return math.max(State.playing(), 1)
		end,
		health = function(many: number)
			return Boss.giant(f.each, many)
		end,
		-- How much of a player's hit counts, before where it lands.
		counts = function(e): number
			local player, c = e.attackerPlayer, e.attacker
			local team = player and player.team
			if not player or not c or (team and team.isBuilder) then
				return 0
			end
			local who = State.who(c)
			local amount = e.damage * hooks.power(e.weaponType, c)
			return Boss.allow(f.shares, who, hooks.share(c), amount, os.clock())
		end,
		hurt = function(c, amount: number, push: Vector3)
			Mobs.harm({}, c, amount * State.tough())
			if push:Len() > 1 and c.alive and not c.dead then
				c:Launch(push)
			end
		end,
		floor = floor,
		rim = function(back: number, ahead: number)
			return rim(f, back, ahead)
		end,
		wide = function(at: Vector3)
			return Canyon.half(at.x, Map.canyon() or 0) > 640
		end,
		middle = function(at: Vector3)
			local canyon = Map.canyon() or 0
			local side = Canyon.branch(at.x, at.y, canyon)
			return Vector3(at.x, Canyon.line(at.x, canyon, side), at.z)
		end,
		hold = function(on: boolean)
			f.held = on
		end,
		-- beaten is false when it is only gone
		died = function(at: Vector3, beaten: boolean)
			if fight == f then
				fight = nil
				if beaten then
					reward(KINDS[f.kind].name, at)
				end
			end
		end,
	}
end

-- Brings the next giant, or the one of a kind. Returns false when it can't come now.
function Giants.come(kind: string?): boolean
	if fight or not Map.canyon() or #hooks.players() == 0 then
		return false
	end
	kind = kind or (if last == "baron" then "crawler" else "baron")
	local side = closeSide()
	if kind == "crawler" and not side then
		-- there is no edge that it could look over
		kind = "baron"
	end
	local all, playing = hooks.firepower()
	local f = { kind = kind, shares = {}, each = all / math.max(playing, 1), side = side }
	local world = handlers(f)
	-- the Baron walks up from ahead, and the crawler waits behind the edge
	local from = if kind == "baron" then floor(1700, 0) else rim(f, 450, 250) + UP * 600
	local ground = Surface.cast(from + UP * 300, -UP, 2600)
	if not ground then
		-- the land there isn't loaded yet
		return false
	end
	local ok, b = pcall((if kind == "baron" then Baron else Crawler).new, ground.at, world)
	if not ok or not b then
		print(`[railroad_rampage] no {kind}: {b}`)
		return false
	end
	f.b, fight = b, f
	last = kind
	Assets.sound("over", nil, 1, 0.6)
	hooks.say(KINDS[kind].comes)
	return true
end

-- Whether this world has room for them: only canyons do.
function Giants.fit(): boolean
	return Map.canyon() ~= nil
end

function Giants.on(): boolean
	return fight ~= nil
end

-- The share of its speed that the train goes at: none while a giant holds on to it.
function Giants.pace(): number
	return if fight and fight.held then 0 else 1
end

-- For the bar at the top of the screen, as Mobs.bosses.
function Giants.bars()
	if not fight then
		return {}
	end
	local b = fight.b
	return { { name = KINDS[fight.kind].name, left = math.max(b.health, 0) / b.full } }
end

local function middle(f): Vector3
	return if f.kind == "baron" then f.b.m.body else f.b.w.at
end

-- Where the middle of the giant is when it is within reach of a point, or nil.
function Giants.near(p: Vector3, reach: number): Vector3?
	if not fight or fight.b.phase == "die" then
		return nil
	end
	local at = middle(fight)
	return if Common.flat(p, at) < reach and math.abs(at.z - p.z) < reach + 500 then at else nil
end

local function wound(amount: number, at: Vector3)
	local f = fight
	local share = f.each * math.max(State.playing(), 1) * Tuning.bossTrain
	amount = Boss.allow(f.shares, "train", share, amount, os.clock())
	if f.kind == "baron" then
		Baron.wound(f.b, "body", amount, at)
	else
		Crawler.hurt(f.b, "hull", amount, nil, at)
	end
end

-- Hurts the giant with something of the train's, such as a turret.
function Giants.hurt(amount: number, at: Vector3)
	if fight and fight.b.phase ~= "die" then
		wound(amount, at)
	end
end

-- Hurts the giant when a blast reaches it: half as much at the edge as in the middle.
function Giants.blast(p: Vector3, reach: number, amount: number)
	if not fight or fight.b.phase == "die" then
		return
	end
	local d = math.max(Common.flat(p, middle(fight)) - 150, 0)
	if d < reach then
		wound(amount * (1 - d / reach / 2), p)
	end
end

-- Takes the giant away.
function Giants.clear()
	last = nil
	local f = fight
	fight = nil
	if f then
		(if f.kind == "baron" then Baron else Crawler).delete(f.b)
	end
end

-- The fight that is on, in a list, for tests.
function Giants.fights()
	return { fight and fight.b }
end

function Giants.start()
	Baron.start()
	Crawler.start()
end

return Giants
