--!nonstrict
-- The bridge claws: they fill in the ground over water and drops in front of the player that holds them,
-- for wood or ore. A stretch goes straight on from the player's feet, or up or down as a ramp when the
-- player looks that way.

local Tuning = require("./tuning")
local Assets = require("./assets")
local Carry = require("./carry")
local Ground = require("./ground")
local Loot = require("./loot")
local Map = require("./map")
local Track = require("./track")
local Train = require("./train")
local hi = require("./text").hi

local Bridge = {}

-- how far in front of a player the middle of a stretch is
local AHEAD = 240
-- A player looks straight ahead between these angles. Past them, a stretch climbs or drops this much
-- more for each degree, up to the most.
local LOOK_DOWN, LOOK_UP, PER_DEGREE, CLIMB = -20, 10, 3, 120
-- How close to the end of the track a bridge takes the height of the rails instead of the player's
-- feet, and how far apart the two can be. It goes from one height to the other over the last part of
-- each.
local RAILS, STEP = 700, 90
local RAILS_EASE, STEP_EASE = 250, 40
-- how close to the train the ground stays as it is
local TRAIN = 125
-- how close to the rails nothing is built that lies higher than they do
local CLEAR = 170
-- how close to its middle a stretch can't have trees, rocks, or chests under it, and how much lower than
-- the stretch the ground is where they would be buried
local KEPT, BURIED = 270, 20
-- how far the bottom of what shows a stretch is below the top
local DEPTH = 170
-- how high above the water a ramp ends
local ABOVE_WATER = 30
-- ground this much lower than a stretch is solid enough to stay as it is
local LEVEL = 30
local READY, BLOCKED = ByteColor(60, 255, 90, 255), ByteColor(255, 36, 36, 255)

-- by tostring(character): the stretch shown to it
local ghosts = {}
local builtAt = {}
-- the stretches whose ground isn't solid yet: { at, rise, untilTime, on = { character }, items = { item } }
local settling = {}
-- how far from the middle of a stretch its ground reaches, how high above it players stand and items lie,
-- and how far below it an item is that it covers
local REACH, STAND, LIE, COVERED = 330, 60, 25, 400
-- how far to each side of its middle the new ground comes all the way up. Past it, the ground slopes off.
local FULL = 200
-- Someone whose middle is lower than this above a stretch is in it: it is 25 when they stand on top.
local IN = 10

local SOLID = "The ground is solid there"

-- How much a stretch climbs from a player's feet to its middle, for the way the player looks.
function Bridge.climb(direction: Vector3): number
	local flat = math.sqrt(direction.x ^ 2 + direction.y ^ 2)
	local angle = math.deg(math.atan2(direction.z, flat))
	local past = math.max(angle - LOOK_UP, 0) + math.min(angle - LOOK_DOWN, 0)
	return math.clamp(past * PER_DEGREE, -CLIMB, CLIMB)
end

-- The height a stretch starts from: a player's feet, or the rails when they end nearby.
function Bridge.base(feet: number, tip: Vector3?, x: number, y: number): number
	if not tip then
		return feet
	end
	local away = math.sqrt((tip.x - x) ^ 2 + (tip.y - y) ^ 2)
	local near = math.clamp((RAILS - away) / RAILS_EASE, 0, 1)
	local close = math.clamp((STEP - math.abs(tip.z - feet)) / STEP_EASE, 0, 1)
	return feet + (tip.z - feet) * near * close
end

-- How high a stretch is at a point.
local function heightAt(at: Vector3, rise: Vector2, p: any): number
	return at.z + (p.x - at.x) * rise.x + (p.y - at.y) * rise.y
end

-- The first thing that a stretch would bury, or nil: a tree, a rock, or a chest.
local function under(at: Vector3, rise: Vector2)
	for _, tile in Map.within(at, KEPT, true) do
		local x, y = Map.center(tile.ix, tile.iy)
		x, y = x + (tile.sx or 0), y + (tile.sy or 0)
		local ground = (tile.top + (tile.low or tile.top)) / 2
		if
			tile.kind ~= "boulder"
			and (x - at.x) ^ 2 + (y - at.y) ^ 2 < KEPT ^ 2
			and heightAt(at, rise, { x = x, y = y }) - ground > BURIED
			and (tile.kind ~= "wild" or Ground.wooded(x, y, tile.top))
		then
			return tile
		end
	end
	return nil
end

-- Where a character points a bridge, why it can't be there, how much it climbs along x and y for each
-- unit, and the way it goes. The place is nil when there is nothing to show.
function Bridge.aim(character): (Vector3?, string?, Vector2?, Vector2?)
	local p, d = character.position, character.aimDirection
	local feet = Ground.at(p.x, p.y, p.z)
	local water = Ground.water() or -math.huge
	if not feet or feet < water or p.z - feet > 150 then
		return nil, "Stand on solid ground to build a bridge"
	end
	local flat = math.max(math.sqrt(d.x ^ 2 + d.y ^ 2), 0.01)
	local dx, dy = d.x / flat, d.y / flat
	local x, y = p.x + dx * AHEAD, p.y + dy * AHEAD
	local base, climb = Bridge.base(feet, Track.last(), x, y), Bridge.climb(d)
	-- never down into the water
	climb = if climb < 0 then math.min(math.max(climb, water + ABOVE_WATER - base), 0) else climb
	local level, ahead = base + climb, Vector2(dx, dy)
	local rise = ahead * (climb / AHEAD)
	local at = Vector3(x, y, level)
	local ceiling = Map.ceiling(x, y)
	if ceiling and level > ceiling then
		return at,
			`Too high. Bridges reach {hi(Tuning.bridgeHighest // 10)} studs above the canyon floor`,
			rise,
			ahead
	end
	local ground, inside = Ground.at(x, y, math.max(feet, level))
	if
		inside
		or (ground and ground >= water and level - ground < LEVEL)
		or Ground.inside(at + Vector3(0, 0, 5))
	then
		return at, SOLID, rise, ahead
	end
	local tile = Map.under(at)
	local _, train = Train.nearest(at)
	if Map.blocker(x, y, 60, true) or (tile and tile.kind == "rail") or train < TRAIN then
		return at, "Something is in the way", rise, ahead
	elseif Track.covered(at, CLEAR) then
		return at, "That would cover the track", rise, ahead
	end
	local kept = under(at, rise)
	if kept then
		return at, Track.reason(kept.kind, kept.node), rise, ahead
	end
	return at, nil, rise, ahead
end

-- Puts a character on top of the ground at a height.
local function lift(character, z: number)
	local p = character.position
	character.transform = Transform(Vector3(p.x, p.y, z + STAND), character.transform.rotation)
	character.velocity = Vector3(0, 0, 0)
end

-- Whether a stretch comes up right where a point is, and not just near it. ahead is the way it goes.
function Bridge.covers(at: Vector3, ahead: Vector2, p: Vector3): boolean
	local dx, dy = p.x - at.x, p.y - at.y
	return math.abs(dx * ahead.x + dy * ahead.y) < FULL
		and math.abs(dy * ahead.x - dx * ahead.y) < FULL
end

-- Puts something that was dropped on top of the ground at a height.
local function raise(item, z: number)
	local p = item.grid.position
	item.grid.transform = Transform(Vector3(p.x, p.y, z + LIE), item.grid.transform.rotation)
	item.grid.velocity = Vector3(0, 0, 0)
end

-- The ground of a new stretch comes up around the players in it, and they can sink into it until it
-- is solid. This keeps them on top, and what lies there. Those beside it stay where they are, unless they do sink.
local function carryUp(at: Vector3, rise: Vector2, ahead: Vector2, characters)
	local on = {}
	for _, c in characters do
		local p = c.position
		local z = heightAt(at, rise, p)
		if
			not c.isFlying
			and (p.x - at.x) ^ 2 + (p.y - at.y) ^ 2 < REACH ^ 2
			and p.z > z - 150
			and p.z < z + 200
		then
			table.insert(on, c)
			if p.z < z + IN and Bridge.covers(at, ahead, p) then
				lift(c, z)
			end
		end
	end
	local items = {}
	for _, item in Loot.all() do
		local p = item.grid.alive and item.grid.position
		if p and (p.x - at.x) ^ 2 + (p.y - at.y) ^ 2 < REACH ^ 2 then
			local z = heightAt(at, rise, p)
			if p.z < z + LIE and p.z > z - COVERED then
				table.insert(items, item)
				if p.z < z and Bridge.covers(at, ahead, p) then
					raise(item, z)
				end
			end
		end
	end
	table.insert(settling, {
		at = at,
		rise = rise,
		untilTime = os.clock() + Tuning.bridgeSettleSeconds,
		on = on,
		items = items,
	})
end

-- Brings players and dropped things back up that sank into the ground. characters are those on foot. Call it a few times a
-- second.
function Bridge.hold(characters)
	local now = os.clock()
	for i = #settling, 1, -1 do
		local s = settling[i]
		for _, c in s.on do
			local p = c.alive and not c.dead and c.position
			if
				p
				and not c.isFlying
				and (p.x - s.at.x) ^ 2 + (p.y - s.at.y) ^ 2 < REACH ^ 2
				and p.z < heightAt(s.at, s.rise, p)
				and Ground.buried(p)
			then
				lift(c, heightAt(s.at, s.rise, p))
			end
		end
		for _, item in s.items do
			local p = item.grid.alive and item.grid.position
			if
				p
				and (p.x - s.at.x) ^ 2 + (p.y - s.at.y) ^ 2 < REACH ^ 2
				and p.z < heightAt(s.at, s.rise, p)
				and Ground.buried(p)
			then
				raise(item, heightAt(s.at, s.rise, p))
			end
		end
		if now > s.untilTime then
			table.remove(settling, i)
		end
	end
	for _, c in characters do
		local deep = Ground.buried(c.position)
		if deep then
			lift(c, c.position.z + deep)
		end
	end
end

-- Builds the stretch a character points at. characters are all that play. Returns false and the
-- reason when it can't.
function Bridge.build(character, characters): (boolean, string?)
	local at, why, rise, ahead = Bridge.aim(character)
	if why then
		return false, why
	end
	local k, pack, cost = tostring(character), Carry.of(character), Tuning.bridgeCost
	if os.clock() - (builtAt[k] or 0) < Tuning.bridgeSeconds then
		return false, "The last stretch is still being built"
	end
	for _, kind in { "wood", "ore" } do
		if pack[kind] >= cost then
			local filled = Ground.bridge(
				at - Vector3(0, 0, 2),
				rise,
				ahead,
				Tuning.bridgeRadius,
				kind,
				function(p)
					local _, train = Train.nearest(p)
					return train < TRAIN or Track.covered(p, CLEAR)
				end
			)
			if not filled then
				return false, SOLID
			end
			builtAt[k] = os.clock()
			Carry.take(character, kind, cost)
			Track.unbury(at, REACH)
			carryUp(at, rise, ahead, characters)
			return true
		end
	end
	return false, `A stretch of bridge takes {hi(cost)} wood or {hi(cost)} ore`
end

local function hide(k: string)
	local g = ghosts[k]
	if g then
		ghosts[k] = nil
		if g.grid and g.grid.alive then
			g.grid:Delete()
		end
	end
end

-- Shows a stretch in g: all of what it would fill in, turned the way it goes.
local function draw(g, at: Vector3, rise: Vector2, ahead: Vector2, color)
	local up = Vector3(-rise.x, -rise.y, 1):Normalized()
	local turn = Quat.FromAxisAngle(Vector3(0, 0, 1), math.atan2(ahead.y, ahead.x))
	local where = Transform(at - up * DEPTH, Quat.FromTo(Vector3(0, 0, 1), up) * turn)
	if not g.grid or not g.grid.alive then
		local made = Assets.prefab("stretch"):Spawn(where)
		if not made then
			return
		end
		g.grid, g.color = made.grid, nil
		g.grid.frozen = true
	else
		g.grid.transform = where
	end
	if g.color ~= color then
		g.color = color
		for _, b in g.grid:Bricks() do
			b.color = color
		end
	end
end

-- Shows every character that holds the claws where its bridge would go. Call it often, so it follows
-- where they look.
function Bridge.show(characters)
	local seen = {}
	for _, c in characters do
		local held = c.heldItem
		local at, why, rise, ahead
		if held and held.type == Assets.claws then
			at, why, rise, ahead = Bridge.aim(c)
		end
		if at then
			local k = tostring(c)
			seen[k] = true
			local g = ghosts[k] or {}
			ghosts[k] = g
			local where = `{at} {rise} {ahead} {why}`
			if g.where ~= where or not g.grid or not g.grid.alive then
				g.where = where
				draw(g, at, rise, ahead, if why then BLOCKED else READY)
			end
		end
	end
	for k in table.clone(ghosts) do
		if not seen[k] then
			hide(k)
		end
	end
end

function Bridge.clear()
	for k in table.clone(ghosts) do
		hide(k)
	end
	builtAt, settling = {}, {}
end

return Bridge
