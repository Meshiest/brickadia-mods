--!nonstrict
-- Things to pick up: what trees, rocks, enemies, and chests leave, and what players throw. They are
-- loose, so they fall and roll. Players pick them up by walking over them; a wagon crate is used.

local Tuning = require("./tuning")
local Assets = require("./assets")
local Ground = require("./ground")
local Map = require("./map")
local Use = require("./use")
local hi = require("./text").hi

local Loot = {}

-- how fast loose bricks pick up speed as they fall
local GRAVITY = 448

local all = {}
local take, players = nil, nil

-- fn(character) runs when a player uses something that it has no room for.
local refuse = nil
function Loot.onRefuse(fn)
	refuse = fn
end

-- fn(kind, n, character, load) gives a character what it can use and returns how much it took.
function Loot.onTake(fn)
	take = fn
end

-- fn() lists the characters that play.
function Loot.onPlayers(fn)
	players = fn
end

function Loot.all()
	return all
end

-- Shows how many are in a pile, above it. The blank lines lift the number off the pile whichever way
-- it lies, since the text always faces the player.
local function count(item)
	if not item.grid.alive or (item.n < 2 and not item.count) then
		return
	end
	if not item.count then
		local brick = item.grid:Bricks()[1]
		local text = brick and Component.TextDisplay:Attach(brick)
		if not text then
			return
		end
		text.billboard = Enum.TextFacing.Full
		text.material = Enum.TextMaterial.Unlit
		text.lineHeight = 9
		text.overrideColor = true
		text.color = ByteColor(255, 255, 255, 255)
		text.outlineWidth = 3
		item.count = text
	end
	item.count.enabled = item.n > 1
	item.count.text = `{item.n}x\n \n \n \n `
end

local function remove(item)
	local i = table.find(all, item)
	if i then
		table.remove(all, i)
	end
	Use.forget(item.entry)
	if item.placed then
		item.placed:Delete()
		item.placed = nil
	end
end

-- Takes n off a pile, which goes when nothing is left.
function Loot.use(item, n: number)
	item.n -= n
	if item.n <= 0 then
		remove(item)
	elseif n > 0 then
		count(item)
	end
end

local function try(item, character): number
	local got = if item.placed then take(item.kind, item.n, character, item.load) else 0
	Loot.use(item, got)
	return got
end

-- A point at or above another that no loot is near: things that start inside each other shoot apart.
local function clear(at: Vector3): Vector3
	for _ = 1, 12 do
		local free = true
		for _, item in all do
			if item.grid.alive and item.grid.position:Dist(at) < 42 then
				free = false
				break
			end
		end
		if free then
			break
		end
		at += Vector3(0, 0, 30)
	end
	return at
end

local function spawn(kind: string, n: number, at: Vector3, push: Vector3, load: any?)
	at = clear(at)
	local turn = Quat.FromAxisAngle(Vector3(0, 0, 1), math.random() * math.pi * 2)
	local placed = Assets.prefab(kind):Spawn(Transform(at, turn))
	if not placed then
		return nil
	end
	placed.grid.velocity = push
	local class = if kind == "health"
		then Assets.firstAid
		elseif kind == "bomb" then Assets.bombs[(if load then load.level else 0) + 1].pickup
		else nil
	if class then
		for _, b in placed.grid:Bricks() do
			local model = Component.PickupItem:Get(b)
			if model then
				model.pickupClass = class
			end
		end
	end
	local item = {
		kind = kind,
		n = n,
		load = load,
		placed = placed,
		grid = placed.grid,
		from = at,
		at = os.clock(),
		tile = Map.under(at),
	}
	-- first aid and pipe bombs are only walked over
	if not class then
		item.entry = Use.register(placed.grid:Bricks(), {
			use = function(character)
				if item.placed and try(item, character) == 0 and refuse then
					refuse(character)
				end
			end,
			hint = function()
				local level = if load and table.find(Assets.CRATES, kind)
					then load.level + (load.damage or 0)
					else 0
				return `Take {if item.n > 1 then hi(item.n) .. " " else ""}{Assets.LABELS[kind]}{if level
						> 0
					then `, upgraded {hi(level)} {if level == 1 then "time" else "times"}`
					else ""}`
			end,
		})
	end
	table.insert(all, item)
	count(item)
	return item
end

-- The pile of a kind and level closest to a point, or nil.
local function closest(kind: string, level: number, at: Vector3)
	local best, bestD = nil, math.huge
	for _, item in all do
		if
			item.kind == kind
			and (if item.load then item.load.level or 0 else 0) == level
			and item.grid.alive
			and item.grid.position:Dist(at) < bestD
		then
			best, bestD = item, item.grid.position:Dist(at)
		end
	end
	return best
end

-- The closest player that a drop can hop to, or nil.
local function closestPlayer(at: Vector3)
	local best, bestD = nil, Tuning.hopUnits
	for _, c in players and players() or {} do
		local d = c.position:Dist(at)
		if d < bestD then
			best, bestD = c, d
		end
	end
	return best
end

-- The speed that brings something from one point to another in an arc.
local function hop(from: Vector3, to: Vector3): Vector3
	local rise = to.z - from.z
	local up = math.max(190, math.sqrt(2 * GRAVITY * math.max(rise + 40, 0)))
	local time = (up + math.sqrt(math.max(up * up - 2 * GRAVITY * rise, 0))) / GRAVITY
	return Vector3((to.x - from.x) / time, (to.y - from.y) / time, up)
end

-- Drops n of kind at (x, y), from height z, or from just above the ground without one. how is
-- "hop" to bring it to the feet of the closest player, or "still" to let it fall where it is, in one
-- piece. more can have lost(kind, n), which is told when it falls out of the world, and load, what a
-- wagon keeps or the level of a pipe bomb.
function Loot.drop(
	kind: string,
	n: number,
	x: number,
	y: number,
	z: number?,
	how: string?,
	more: any?
)
	if n <= 0 then
		return
	end
	local tile = Map.under({ x = x, y = y })
	z = z or (if tile then Map.height(tile, x, y) else 0) + 45
	local crate = string.sub(kind, 1, 6) == "crate_"
	local piles = if crate
			or kind == "health"
			or how == "still"
		then 1
		else math.min(n, Tuning.lootPiles)
	local at = Vector3(x, y, z)
	if #all >= Tuning.mostLoot and not crate then
		-- too much lies around: it goes on a pile close by, or on any when there is far too much
		local load = more and more.load
		local pile = closest(kind, if load then load.level or 0 else 0, at)
		if
			pile
			and (#all >= 2 * Tuning.mostLoot or pile.grid.position:Dist(at) < Tuning.pileUnits)
		then
			pile.n += n
			count(pile)
			return
		end
	end
	local player = how == "hop" and not crate and closestPlayer(at)
	local turn = math.random() * math.pi * 2
	for i = 1, piles do
		local a = turn + i / piles * math.pi * 2
		local side = Vector3(math.cos(a), math.sin(a), 0)
		local share = n // piles + (if i <= n % piles then 1 else 0)
		-- apart, so they don't start inside each other
		local off = if piles > 1 then side * 24 else Vector3(0, 0, 0)
		local up = Vector3(0, 0, if crate then 0 else 230)
		local push = side * (if crate then 0 else 70) + up
		if how == "still" then
			push = Vector3(0, 0, 0)
		elseif player then
			-- ends up around the feet, which are lower than the middle of a character
			push = hop(at + off, player.position + side * 22 - Vector3(0, 0, 40))
		end
		local item = spawn(kind, share, at + off, push, more and more.load)
		if item then
			item.lost, item.by = more and more.lost, more and more.by
		end
	end
end

-- how far to the side of a wagon things are put, how high, and how uneven the ground there can be
local ASIDE, HIGH, UNEVEN = 110, 40, 60

-- A place beside a wagon where things can lie: on its other side when there is a wall, a river, or a tree
-- on the first, then beside the wagons closest to it, and else on its roof.
function Loot.beside(wagon, wagons): Vector3
	local at, order = wagon.grid.position, {}
	for _, w in wagons do
		if w.grid.alive and not w.coming then
			table.insert(order, w)
		end
	end
	table.sort(order, function(a, b)
		return a.grid.position:Dist(at) < b.grid.position:Dist(at)
	end)
	for _, w in order do
		for _, side in { ASIDE, -ASIDE } do
			local p = w.grid.transform:TransformPos(Vector3(0, side, HIGH))
			local tile = Map.under(p)
			if tile and tile.kind == "open" then
				local z, inside = Ground.at(p.x, p.y, p.z)
				if z and not inside and math.abs(z + HIGH - p.z) < UNEVEN then
					return p
				end
			end
		end
	end
	return at + Vector3(0, 0, 200)
end

-- Whether a brick is part of something to pick up.
function Loot.owns(brick): boolean
	for _, item in all do
		if item.grid == brick.grid then
			return true
		end
	end
	return false
end

-- Gives characters the loot they walk over, once it had time to fall. Crates wait to be used.
function Loot.touch(characters)
	local reach, now = Tuning.pickupUnits, os.clock()
	for i = #all, 1, -1 do
		local item = all[i]
		if
			string.sub(item.kind, 1, 6) ~= "crate_"
			and item.grid.alive
			and now - item.at > Tuning.pickupSeconds
		then
			local at = item.grid.position
			for _, c in characters do
				local p = c.position
				if c == item.by then
					-- whoever put it down has to step away before they pick it up again
					if (p.x - at.x) ^ 2 + (p.y - at.y) ^ 2 > (reach + 40) ^ 2 then
						item.by = nil
					end
					continue
				end
				if
					math.abs(p.x - at.x) < reach
					and math.abs(p.y - at.y) < reach
					and math.abs(p.z - at.z) < 90
					and try(item, c) > 0
					and item.n <= 0
				then
					break
				end
			end
		end
	end
end

-- Removes the loot on ground that is gone or that fell out of the world, and all of it when
-- everything is true.
function Loot.sweep(everything: boolean?)
	for i = #all, 1, -1 do
		local item = all[i]
		local fell = item.grid.alive and item.grid.position.z < item.from.z - Tuning.fallUnits
		if
			everything
			or fell
			or not item.grid.alive
			or (item.tile and item.tile.gone)
			or (not item.tile and os.clock() - item.at > Tuning.strayLootSeconds)
		then
			remove(item)
			if fell and not everything and item.lost then
				item.lost(item.kind, item.n)
			end
		end
	end
end

return Loot
