--!nonstrict
-- What the fights share: sounds, blasts, the signs that show where something will hit, and breaking bricks.
local Assets = require("../assets")
local Ground = require("../ground")
local Map = require("../map")

local UP = Vector3(0, 0, 1)
local BOOM = "base:explosions/pipe_bomb"
-- how long players' games have to learn that bricks can break before the blast that breaks them
local FUSE = 0.15

local function sound(name: string, at: Vector3, volume: number, pitch: number)
	local s = Content.OneShotAudio.Get(name)
	if not s then
		return
	end
	for _, player in Game.Players() do
		local c = player.character
		local near = if c then 1 - c.position:Dist(at) / 5000 else 0
		if near > 0 then
			s.sound:PlayForPlayer(player, volume * near, pitch)
		end
	end
end

local function boom(id: string, at: Vector3, scale: number)
	Explosion.Spawn(assert(Content.Explosion.Get(id)), at, nil, nil, scale, 0)
	if id == BOOM then
		Ground.scorch(at, 60 + 80 * scale)
	end
end

local function flat(a: Vector3, b: Vector3): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

-- A sign on the ground that stays until something hits there: one of the prefabs that show where.
local function mark(b, name: string, at: Vector3, yaw: number, seconds: number)
	local turn = Quat.FromAxisAngle(UP, yaw)
	local s = Assets.prefab(name):Spawn(Transform(at, turn))
	local grid = s and s.entities[1]
	if grid then
		grid.frozen = true
		table.insert(b.rings, { grid = grid, ends = os.clock() + seconds })
	end
end

local function ring(b, at: Vector3, big: boolean, seconds: number)
	mark(b, if big then "zone_leap" else "zone_step", at + UP * 4, 0, seconds)
end

-- Everyone near where something heavy comes down. Those high above it are safe.
local function pound(b, at: Vector3, reach: number, harm: number)
	boom(BOOM, at, reach / 150)
	Map.smash(at, reach)
	sound("BOSA_Destruction_Sub_Hit", at, 1.6, 0.5)
	sound("BOSA_Destruction_Burst", at, 1, 0.6)
	for _, c in b.hooks.players() do
		local d = flat(c.position, at)
		if d < reach and math.abs(c.position.z - at.z) < 160 then
			local way = Vector3(c.position.x - at.x, c.position.y - at.y, 0)
			way = if way:Len() > 1 then way:Normalized() else Vector3(1, 0, 0)
			b.hooks.hurt(c, harm * (1 - 0.5 * d / reach), way * 600 + UP * 420)
		end
	end
end

-- Breaks bricks of it. Players' games have to know first that these can break.
local function shatter(bricks, at: Vector3, scale: number)
	for _, brick in bricks do
		if brick.alive and not brick.dead then
			brick.indestructible = false
		end
	end
	task.delay(FUSE, function()
		boom(BOOM, at, scale)
	end)
end

-- Blows whole parts of it to pieces.
local function wreck(grids)
	for _, grid in grids do
		if grid.alive then
			local t = grid.transform
			local far = grid.localBounds.max.x
			shatter(grid:Bricks(), t:TransformPos(Vector3(far * 0.3, 0, 0)), 1.6)
			task.delay(FUSE + 0.12, function()
				boom(BOOM, t:TransformPos(Vector3(far * 0.8, 0, 0)), 1.6)
			end)
			-- what is left of it
			task.delay(FUSE + 1.2, function()
				if grid.alive then
					grid:Delete()
				end
			end)
		end
	end
end

-- Breaks the brick out of a list that is the nearest to a point, and takes it off the list.
local function chip(bricks, at: Vector3, scale: number)
	local best, least, spot = nil, math.huge, at
	for i = #bricks, 1, -1 do
		local brick = bricks[i]
		if not brick.alive or brick.dead then
			table.remove(bricks, i)
			-- the ones after it moved up by one
			best = if best then best - 1 else nil
			continue
		end
		local p = brick.position
		local place = brick.grid.transform:TransformPos(Vector3(p.x, p.y, p.z))
		local d = place:Dist(at)
		if d < least then
			best, least, spot = i, d, place
		end
	end
	if best then
		shatter({ table.remove(bricks, best) }, spot, scale)
	end
end

local Common = {
	BOOM = BOOM,
	sound = sound,
	boom = boom,
	flat = flat,
	mark = mark,
	ring = ring,
	chip = chip,
	pound = pound,
	shatter = shatter,
	wreck = wreck,
}

-- Takes away the signs of a fight whose time is over.
function Common.rings(b, now: number)
	for i = #b.rings, 1, -1 do
		local r = b.rings[i]
		if now >= r.ends or b.over then
			if r.grid.alive then
				r.grid:Delete()
			end
			table.remove(b.rings, i)
		end
	end
end

return Common
