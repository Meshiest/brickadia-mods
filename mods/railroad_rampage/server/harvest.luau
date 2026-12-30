--!nonstrict
-- Swinging tools: finds the tree, rock, or enemy a swing hits.

local Tuning = require("./tuning")
local Assets = require("./assets")
local State = require("./state")
local Map = require("./map")
local Pocket = require("./pocket")
local Ground = require("./ground")
local Loot = require("./loot")
local Mobs = require("./mobs")
local Use = require("./use")

local Helpers = require("@lib_helpers/server/api")

local Harvest = {}

local log = Helpers.logger("railroad_rampage")

-- n and hits are names in the tuning
local WORK = {
	tree = {
		tool = "axe",
		gives = "wood",
		n = "treeWood",
		hits = "treeHits",
	},
	rock = {
		tool = "pickaxe",
		gives = "ore",
		n = "rockOre",
		hits = "rockHits",
	},
}
local tell = nil
-- hits on the land's own trees: { x, y, n }
local chops = {}

-- What a tree or rock with n in it leaves. One that a swing only took along leaves less.
function Harvest.leaves(n: number, along: boolean?): number
	return if along then math.max(math.round(n * Tuning.spreadShare), 1) else n
end

-- Brings one of the land's own trees down, with its wood a bit off its foot: away is that far. The
-- biggest give twice as much. along is for one that a swing only took along.
local function bringDown(foot, wide: number, away, along: boolean?)
	local n = Harvest.leaves(Tuning.wildWood * (if wide > Tuning.bigTreeUnits then 2 else 1), along)
	Loot.drop("wood", n, foot.x + away.x, foot.y + away.y, foot.z + 90, "hop")
	Ground.fellTree(foot, wide, function(gone)
		if not gone then
			log(`a tree {math.floor(wide)} units wide still stands at {foot}`)
		end
		local tile = Map.under(foot)
		if tile then
			Map.refresh(tile)
		end
	end)
end

-- how big the dust of a hit is, and that of the last one
local DUST, LAST_DUST = 1, 2.5

local function dust(at: Vector3, normal: Vector3?, last: boolean)
	Explosion.Spawn(Assets.chip, at, normal, nil, if last then LAST_DUST else DUST, 0)
end

-- The hits on the tree with a foot. Seen from another side, the middle of a wide one moves a bit.
local function chopsOf(foot, wide: number)
	local reach = math.max(60, wide / 2)
	for i, c in chops do
		if (c.x - foot.x) ^ 2 + (c.y - foot.y) ^ 2 < reach ^ 2 then
			return c, i
		end
	end
	local c = { x = foot.x, y = foot.y, n = 0 }
	table.insert(chops, c)
	return c, #chops
end

-- Hits one of the land's own trees by its foot. blow is where the tool hit it, if it did itself. Returns
-- whether the tree came down.
local function chop(foot, wide: number, character, blow: any?, along: boolean?): boolean
	local c, i = chopsOf(foot, wide)
	c.n += 1
	local need = State.hits(Tuning.wildHits)
	Assets.sound("wood", foot, 1, 0.8 + 0.4 * math.min(c.n / need, 1))
	dust(
		if blow then blow.position else foot + Vector3(0, 0, 60),
		if blow then blow.normal else nil,
		c.n >= need
	)
	if c.n < need then
		return false
	end
	table.remove(chops, i)
	Assets.sound("wood_break", foot)
	-- on the player's side of the hole it leaves
	local p = character.position
	local away = Vector3(p.x - foot.x, p.y - foot.y, 0):Normalized() * (wide / 2 + 40)
	bringDown(foot, wide, away, along)
	return true
end

-- Takes a tree or rock away, and leaves what it has in it.
local function giveWay(tile, x: number, y: number, along: boolean?)
	local work, golden = WORK[tile.kind], tile.golden
	Map.clearTile(tile)
	local n = Harvest.leaves(Tuning[work.n] + (tile.extra or 0), along)
	Loot.drop(work.gives, n, x, y, nil, "hop")
	if golden then
		Loot.drop("gold", State.coins(Tuning.goldenGold), x, y, nil, "hop")
	end
end

-- Hits a tree or rock tile once with a tool. blow is where the tool hit it, if it did itself, and along is
-- for one that a swing only took along. Returns whether it gave way.
function Harvest.hit(tile, tool: string, character, blow: any?, along: boolean?): boolean
	local work = WORK[tile.kind]
	if not work or tool ~= work.tool then
		return false
	end
	local x, y = Map.center(tile.ix, tile.iy)
	tile.hits = (tile.hits or 0) + 1
	local at = Vector3(x, y, Map.top(tile) + 40)
	local need = State.hits(Tuning[work.hits])
	Assets.sound(work.gives, at, 1, 0.9 + 0.4 * math.min(tile.hits / need, 1))
	dust(if blow then blow.position else at, if blow then blow.normal else nil, tile.hits >= need)
	if tile.hits < need then
		-- it gets lower from the top as it nears its end, but always stays easy to see
		local bricks = {}
		for _, b in tile.placed and tile.placed.bricks or {} do
			if b.alive then
				table.insert(bricks, b)
			end
		end
		tile.pieces = tile.pieces or #bricks
		local keep = math.max(math.ceil(tile.pieces * (1 - Tuning.chopShare * tile.hits / need)), 1)
		table.sort(bricks, function(a, b)
			return a.position.z > b.position.z
		end)
		-- on a slope its lowest pieces can be in the ground: what is left has to stand out of it
		local seen = Map.top(tile) + Tuning.chopSeen
		for k = 1, #bricks - keep do
			if bricks[k + 1].position.z < seen then
				break
			end
			bricks[k]:Delete()
		end
		return false
	end
	Assets.sound(work.gives .. "_break", at)
	giveWay(tile, x, y, along)
	return true
end

-- The land's own trees within reach of a point, as { foot, wide }: where straight lines from it meet
-- a trunk.
local function treesNear(p, reach: number)
	local out = {}
	for i = 1, 32 do
		local a = i / 32 * math.pi * 2
		local d, at = Vector3(math.cos(a), math.sin(a), 0), p + Vector3(0, 0, 50)
		local left = reach
		-- a few in a row
		for _ = 1, 3 do
			local hit = left > 0 and Game.Raycast(at, d, left, nil, Enum.TraceTarget.WorldStatic)
			local foot, wide = nil, nil
			if hit and hit.terrain then
				foot, wide = Ground.trunk(hit.position, d)
			end
			if not foot then
				break
			end
			local new = true
			for _, other in out do
				local f, apart = other.foot, math.max(80, other.wide / 2)
				new = new and (f.x - foot.x) ^ 2 + (f.y - foot.y) ^ 2 > apart ^ 2
			end
			if new then
				table.insert(out, { foot = foot, wide = wide })
			end
			left -= hit.distance + 70
			at = hit.position + d * 70
		end
	end
	return out
end

-- With sharper tools, a swing also hits the closest other things of the same kind. p is what it hit,
-- and tile the tile of that unless it is one of the land's own trees.
local function spread(tool: string, character, p: Vector3, tile)
	local n, reach = State.spread()
	if n == 0 then
		return
	end
	local near = {}
	for _, other in Map.within(p, reach) do
		local work = WORK[other.kind]
		if other ~= tile and work and work.tool == tool then
			local x, y = Map.center(other.ix, other.iy)
			table.insert(near, { tile = other, d = (x - p.x) ^ 2 + (y - p.y) ^ 2 })
		end
	end
	table.sort(near, function(a, b)
		return a.d < b.d
	end)
	for i = 1, math.min(#near, n) do
		Harvest.hit(near[i].tile, tool, character, nil, true)
	end
	n -= #near
	if n <= 0 or tool ~= "axe" then
		return
	end
	for _, tree in treesNear(p, reach) do
		local foot = tree.foot
		-- not the one that was hit
		if (foot.x - p.x) ^ 2 + (foot.y - p.y) ^ 2 > math.max(80, tree.wide / 2) ^ 2 then
			chop(foot, tree.wide, character, nil, true)
			n -= 1
			if n == 0 then
				return
			end
		end
	end
end

-- Breaks every tree and rock that a blast reaches, and boulders too when it is strong enough. They
-- leave what they always do.
function Harvest.blast(p, reach: number, boulders: boolean)
	local heard = {}
	local function sound(kind: string, at)
		if not heard[kind] then
			heard[kind] = true
			Assets.sound(kind .. "_break", at)
		end
	end
	local trees = treesNear(p, reach)
	for _, tile in Map.within(p, reach) do
		local work = WORK[tile.kind]
		if work then
			local x, y = Map.center(tile.ix, tile.iy)
			sound(work.gives, Vector3(x, y, Map.top(tile)))
			giveWay(tile, x, y)
		elseif tile.kind == "boulder" and boulders then
			Map.clearTile(tile)
		end
	end
	for _, tree in trees do
		local foot = tree.foot
		sound("wood", foot)
		local away = Vector3(p.x - foot.x, p.y - foot.y, 0)
		bringDown(
			foot,
			tree.wide,
			if away.x == 0 and away.y == 0 then away else away:Normalized() * (tree.wide / 2 + 40)
		)
	end
end

-- The entry of the other tool on a Crafter's rack that a swing goes for, from as far away as it can be
-- used, or nil.
local function otherTool(tool: string, origin: Vector3, direction: Vector3)
	local hit = Game.Raycast(origin, direction, Tuning.useUnits, nil, Enum.TraceTarget.Brick)
	local entry = hit and Use.of(hit.brick)
	local name = entry and entry.part and string.lower(entry.part)
	if not name or name == tool or not Assets.tools[name] then
		return nil
	end
	local land = Game.Raycast(origin, direction, hit.distance, nil, Enum.TraceTarget.WorldStatic)
	return if land then nil else entry
end

function Harvest.swing(tool: string, character, origin: Vector3, direction: Vector3)
	Pocket.busy(character)
	if Mobs.swing(character, origin, direction) then
		return
	end
	local other = otherTool(tool, origin, direction)
	if other then
		-- once the swing is over, since the tool in hand goes away
		task.defer(function()
			if character.alive and not character.dead then
				other.use(character)
			end
		end)
		return
	end
	local hit = Game.Raycast(origin, direction, Tuning.swingReachUnits)
	if hit and hit.terrain then
		local foot, wide = Ground.trunk(hit.position, direction)
		if foot and tool == "axe" then
			chop(foot, wide, character, hit)
			spread(tool, character, foot, nil)
		end
		return
	end
	hit = Game.Sweep(origin, direction, 6, Tuning.swingReachUnits, nil, Enum.TraceTarget.Brick)
	local brick = hit and hit.brick
	if brick and Loot.owns(brick) then
		-- what lies in front of a tree or rock doesn't shield it
		local past = hit.distance + 40
		hit = Game.Sweep(
			origin + direction * past,
			direction,
			6,
			math.max(Tuning.swingReachUnits - past, 1),
			nil,
			Enum.TraceTarget.Brick
		)
		brick = hit and hit.brick
	end
	if not brick or brick.grid ~= Game.globalGrid then
		return
	end
	local tile = Map.under(brick.position)
	if not tile then
		return
	elseif tile.kind == "boulder" or tile.kind == "wall" then
		tell(character, "That can't be broken")
	end
	local work = WORK[tile.kind]
	Harvest.hit(tile, tool, character, hit)
	if work and work.tool == tool then
		local x, y = Map.center(tile.ix, tile.iy)
		spread(tool, character, Vector3(x, y, Map.top(tile)), tile)
	end
end

function Harvest.clear()
	chops = {}
end

function Harvest.start(tellFn)
	tell = tellFn
	Weapon.Triggered:Where({ event = "Swing" }):Observe(function(e)
		local tool = Assets.toolName(e.weaponType)
		if tool and e.character and e.character.alive then
			Harvest.swing(tool, e.character, e.aimOrigin, e.aimDirection)
		end
	end)
end

return Harvest
