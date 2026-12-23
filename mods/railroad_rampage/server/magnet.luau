--!nonstrict
-- The magnet wagon: pulls what lies around loose to the train, and puts it where it belongs.

local Tuning = require("./tuning")
local Assets = require("./assets")
local Loot = require("./loot")
local Map = require("./map")
local Train = require("./train")

local Magnet = {}

-- how close to the wagon something goes on the train, and where first aid waits for a player
local LOAD, WAIT = 60, 130
-- how high things float on the way, and how hard they jump when something holds them up
local FLOAT, JUMP = 30, 280

local STORED = { wood = true, ore = true, track = true }

-- How far the magnets of the train pull, in units. 0 without one.
function Magnet.reach(): number
	local best, n = 0, 0
	for _, w in Train.wagons() do
		if w.kind == "magnet" and not w.coming then
			best = math.max(best, Tuning.magnetUnits[w.load.level + 1])
			n += 1
		end
	end
	return best * (1 + Tuning.magnetMore * math.max(n - 1, 0))
end

-- Which of some piles to pull: the closest ones that fit on the train as a whole, and nothing once it is
-- full. piles are { kind, n, d }, and room is what the train still has room for by kind. First aid always
-- comes, and gold never does: players pick that up.
function Magnet.pick(piles: { any }, room: { [string]: number }): { any }
	table.sort(piles, function(a, b)
		return a.d < b.d
	end)
	local out, left = {}, table.clone(room)
	for _, pile in piles do
		if not STORED[pile.kind] then
			if pile.kind == "health" then
				table.insert(out, pile)
			end
		elseif pile.n <= left[pile.kind] then
			left[pile.kind] -= pile.n
			table.insert(out, pile)
		end
	end
	return out
end

-- Puts a pile that arrived where it belongs. What has no room stays.
local function collect(item, at)
	local got = Train.stow(item.kind, item.n)
	Assets.takeSound(item.kind, at)
	Loot.use(item, got)
end

-- Pulls everything in reach. Call it a few times a second.
function Magnet.pull()
	local reach = Magnet.reach()
	if reach == 0 then
		return
	end
	local now, piles, room = os.clock(), {}, {}
	for kind in STORED do
		room[kind] = Train.capacity(kind) - Train.store()[kind]
	end
	for _, item in Loot.all() do
		if item.grid.alive and now - item.at >= Tuning.pickupSeconds then
			local p = item.grid.position
			local _, d, side = Train.nearest(p, "magnet")
			if d <= reach then
				table.insert(
					piles,
					{ kind = item.kind, n = item.n, d = d, item = item, p = p, side = side }
				)
			else
				item.pulledFrom = nil
			end
		end
	end
	local picked = Magnet.pick(piles, room)
	for _, pile in piles do
		if not table.find(picked, pile) then
			pile.item.pulledFrom = nil
		end
	end
	for _, pile in picked do
		local item, p, d, side = pile.item, pile.p, pile.d, pile.side
		if item.kind == "health" and d < WAIT then
			item.pulledFrom = nil
		elseif d < LOAD then
			collect(item, p)
		else
			local dx, dy = side.x - p.x, side.y - p.y
			local far = math.max(math.sqrt(dx * dx + dy * dy), 1)
			local stuck = item.pulledFrom and item.pulledFrom:Dist(p) < 15
			local up = if stuck then JUMP else math.clamp((side.z + FLOAT - p.z) * 2, -200, 200)
			local v = Tuning.magnetSpeed
			item.grid.velocity = Vector3(dx / far * v, dy / far * v, up)
			item.pulledFrom = p
			-- it isn't lost with the ground that it came from
			item.tile = Map.under(p) or item.tile
		end
	end
end

return Magnet
