--!strict
-- The Canyons: gorges that wind east side by side. Branches leave them on both sides and come back.
-- All biomes share one shape, so the land changes its look along the way but never breaks.
-- Rivers cross the floors: what is dug below the water level fills up by itself.
-- server/canyon.luau has the same middle lines, branches, and rivers, to lead runs: change both.

local cover = Terrain.cover

local ROW = 16000
local BAND = 22000
local BLEND = 1500
local FLOOR = 1800
local WALL = 1500
-- a river crosses the canyons every this far, with half a bed this wide and this high, and
-- banks this wide
local RIVER = 6000
local BED_HALF = 100
local BED = 1350
local BANK = 700
local LEAN = 0.7
-- how far the branches north and south of a canyon go away from it, and the waves along which they do
local BRANCH, FULL = 2800, 0.85
local TURN = 2 * math.pi
local NORTH = { side = 1, wave = 2700, turn = 1.3, at = 0, biome = 3 }
local SOUTH = { side = -1, wave = 2700, turn = 1.3, at = 2.6, biome = 5 }

local WALLS = Terrain.setting("WallHeight", {
	default = WALL,
	min = 600,
	max = 3000,
	step = 50,
	unit = "centimeters",
	group = "World",
	label = "Wall Height",
	tooltip = "How high the canyon walls rise above the floor",
})
local WIDTH = Terrain.setting("FloorWidth", {
	default = 1,
	min = 1,
	max = 2.5,
	step = 0.05,
	unit = "multiplier",
	group = "World",
	label = "Floor Width",
	tooltip = "How wide the canyon floors are",
})

local World = {}

-- The middle of a canyon at x, and how steeply it runs north there.
local function middle(x: number, row: number): (number, number)
	local a, b = x / 2600 + 2.1 * row, x / 1150 + 4.7 * row
	return row * ROW + 1400 * math.sin(a) + 600 * math.sin(b),
		1400 / 2600 * math.cos(a) + 600 / 1150 * math.cos(b)
end

type Branch = typeof(NORTH)

-- How far a branch is from the middle of its canyon at x, and how steeply it leaves it there.
local function arm(x: number, row: number, b: Branch): (number, number)
	local a = x / b.wave + b.turn * row + b.at
	local s = math.clamp(math.sin(a) / FULL, 0, 1)
	return b.side * BRANCH * s * s * (3 - 2 * s),
		b.side * BRANCH * 6 * s * (1 - s) * math.cos(a) / (FULL * b.wave)
end

-- Where the branch that is beside x, or that was the last one, left its canyon.
local function leaves(x: number, row: number, b: Branch): number
	local shift = b.turn * row + b.at
	return (math.floor((x / b.wave + shift) / TURN) * TURN - shift) * b.wave
end

-- The same as arm for the branch on one side: up is 1 for north and 0 for south.
local function armAt(x: number, row: number, up: number): (number, number)
	local north, rise = arm(x, row, NORTH)
	local south, fall = arm(x, row, SOUTH)
	return south + (north - south) * up, fall + (rise - fall) * up
end

-- How far a point is from the edge of a canyon's floor: below 0 on the floor.
local function outside(at: TerrainVec2, row: number): number
	local line, climb = middle(at.x, row)
	local north, rise = arm(at.x, row, NORTH)
	local south, fall = arm(at.x, row, SOUTH)
	local off = at.y - line
	local near = math.min(
		math.abs(off) / math.sqrt(1 + climb * climb),
		math.abs(off - north) / math.sqrt(1 + (climb + rise) * (climb + rise)),
		math.abs(off - south) / math.sqrt(1 + (climb + fall) * (climb + fall))
	)
	local half = WIDTH * (610 + 220 * math.sin(at.x / 1700 + 3.1 * row))
	local rough = 90 * Terrain.noise(900):at(at) + 40 * Terrain.noise(300):at(at)
	return near - half + rough
end

-- The canyon whose floor is closest to a point, and how far the point is from the edge of it.
local function closest(at: TerrainVec2): (number, number)
	-- a canyon can wind close to the area of the next one
	local row = math.floor(at.y / ROW + 0.5)
	local other = if at.y > row * ROW then row + 1 else row - 1
	local here, there = outside(at, row), outside(at, other)
	return if there < here then other else row, math.min(here, there)
end

-- How far a point is from the middle of the river at x, which runs square across a floor: line and climb
-- are the floor's middle there, and how steeply it runs north.
local function beside(at: TerrainVec2, x: number, line: number, climb: number): number
	local lean = math.clamp(climb, -LEAN, LEAN)
	return math.abs(at.x - x + lean * (at.y - line)) / math.sqrt(1 + lean * lean)
end

-- How far a point is down a river's bank: 0 away from rivers, and 1 on a river's bed.
local function river(at: TerrainVec2, out: number, row: number): number
	local x = (math.floor(at.x / RIVER) + 0.5) * RIVER
	local line, climb = middle(x, row)
	local off = beside(at, x, line, climb)
	local far, rise = armAt(x, row, if at.y > line then 1 else 0)
	local other = beside(at, x, line + far, climb + rise)
	local share = math.abs(at.y - line) / math.max(math.abs(far), 1)
	off += (other - off) * Terrain.smoothstep(0.38, 0.62, share)
	off += 60 * Terrain.noise(700):at(at) - BED_HALF
	-- it goes underground at the walls
	return math.clamp(1 - off / BANK, 0, 1) * (1 - Terrain.smoothstep(100, 330, out))
end

-- The ground's height without rock details, how far the point is outside a floor, and how far
-- it is down a river's bank.
function World.canyon(at: TerrainVec2): (number, number, number)
	local row, out = closest(at)
	-- each canyon's floor goes up and down in its own way, which has to end before the next one's area
	local sway = 130 * math.sin(at.x / 1500 + row) * (1 - Terrain.smoothstep(900, 1400, out))
	local floor = FLOOR + sway + 24 * Terrain.noise(900):at(at)
	local tall = WALLS * (1 + 0.3 * Terrain.noise(5000):at(at))
	local scree = 70 * Terrain.smoothstep(-160, 0, out)
	local first = Terrain.smoothstep(0, 130, out)
	local second = Terrain.smoothstep(330, 450, out)
	local third = Terrain.smoothstep(800, 920, out)
	local top = 60 * Terrain.noise(1600):at(at) * Terrain.smoothstep(900, 1400, out)
	local height = floor + scree + tall * (0.5 * first + 0.3 * second + 0.2 * third) + top
	local wet = river(at, out, row)
	return height + (BED - height) * wet, out, wet
end

export type Look = {
	-- on the floor, on top of the walls, and the layers of the walls
	floor: TerrainBricks,
	top: TerrainBricks,
	beds: { number },
	crag: number,
}

-- What a biome returns, from how it looks.
function World.ground(p: TerrainVec3, look: Look): TerrainBiomeOutput
	local at = p.xy
	local height, out, wet = World.canyon(at)
	local dry = wet < 0.04
	local crag = look.crag
	local depth = Terrain.surface(height) - p.z
	local onTop = not Terrain.bare() and depth < 56
	local wander = Terrain.perlin(Terrain.vec2(at.x / 900, at.y / 900))
	local face = Terrain.bricks({
		cover = look.beds[Terrain.bed(p.z, wander, 170, 31, #look.beds) + 1],
		rough = 2,
		grain = 1,
		block = 1,
	})
	return {
		height = height,
		low = height - crag,
		high = height + crag,
		distance = Terrain.crags(p, height, crag),
		bricks = if onTop
			then (if wet > 0.3
				then Terrain.coverOnly(cover.Sand)
				elseif out < 0 then look.floor
				else look.top)
			else face,
		masks = {
			floor = if dry and out < -90 then 1 else 0,
			edge = if dry and out > -170 and out < 0 then 1 else 0,
			rim = if out > 1000 then 1 else 0,
			ledge = if out > 150 and out < 320 then 1 else 0,
		},
	}
end

local ORDER = {
	"ForestCanyon",
	"DesertCanyon",
	"JungleCanyon",
	"SnowCanyon",
	"SavannaCanyon",
	"BlossomCanyon",
	"AshCanyon",
	"SwampCanyon",
	"AutumnCanyon",
	"OasisCanyon",
	"CrystalCanyon",
}

Terrain.registerWorld({
	biomes = ORDER,
	regionSize = BAND,
	covers = {
		Snow = {
			Color({ 0xECF0F4 }),
			Color({ 0xECF0F4 }),
			Color({ 0xF6F8FA }),
			Color({ 0xE0E6EE }),
		},
		Ice = { Color({ 0xA0CDE8 }), Color({ 0x8CBEE0 }), Color({ 0xB4D8EC }) },
		Slate = {
			Color({ 0x5C6474 }),
			Color({ 0x525A6A }),
			Color({ 0x68707E }),
			Color({ 0x4A5060 }),
		},
		Rock = {
			Color({ 0x706C68 }),
			Color({ 0x62605E }),
			Color({ 0x7E7A74 }),
			Color({ 0x686468 }),
		},
		Stone = {
			Color({ 0xB2B0B4 }),
			Color({ 0xA6A4AA }),
			Color({ 0xBEBCC0 }),
			Color({ 0x9A98A0 }),
		},
		Grass = {
			Color({ 0x6EAA50 }),
			Color({ 0x609E48 }),
			Color({ 0x7CB45A }),
			Color({ 0x569242 }),
		},
		Moss = { Color({ 0x3C8C64 }), Color({ 0x32805C }), Color({ 0x48966C }) },
		Dirt = { Color({ 0x805C40 }), Color({ 0x74523A }), Color({ 0x8C6648 }) },
		Sand = { Color({ 0xE2C4A0 }), Color({ 0xDAB892 }), Color({ 0xE8CEB0 }) },
		DryGrass = { Color({ 0xC4B460 }), Color({ 0xB6A654 }), Color({ 0xD0C270 }) },
		Strata0 = { Color({ 0xE8D6BC }), Color({ 0xE0CAAC }) },
		Strata1 = { Color({ 0xD6A068 }), Color({ 0xCC925C }), Color({ 0xDEAC76 }) },
		Strata2 = { Color({ 0xBA6848 }), Color({ 0xAE5C40 }), Color({ 0xC47452 }) },
		RedEarth = { Color({ 0xA04632 }), Color({ 0x923E2E }), Color({ 0xAC523A }) },
		Ash = { Color({ 0x4A444A }), Color({ 0x423C42 }), Color({ 0x544C52 }) },
		Obsidian = { Color({ 0x221830 }), Color({ 0x1A1226 }), Color({ 0x2E223E }) },
		Ember = { Color({ 0xD0521E }), Color({ 0xE8762A }), Color({ 0xA83A18 }) },
		Jungle = { Color({ 0x3E8A3C }), Color({ 0x347C36 }), Color({ 0x4A9844 }) },
		Mud = { Color({ 0x5E4630 }), Color({ 0x543E2A }), Color({ 0x6A5038 }) },
		Leaves = {
			Color({ 0xC8641E }),
			Color({ 0xD98A2B }),
			Color({ 0xB44A1C }),
			Color({ 0xE0A83C }),
		},
		Straw = { Color({ 0xD2AE58 }), Color({ 0xC6A04C }), Color({ 0xDCBC6C }) },
		Clay = { Color({ 0xB8683C }), Color({ 0xAC5E36 }), Color({ 0xC47646 }) },
		Peat = { Color({ 0x343E28 }), Color({ 0x2C3624 }), Color({ 0x3E462C }) },
		Petals = { Color({ 0xE8A8C0 }), Color({ 0xDE98B4 }), Color({ 0xF0BACC }) },
		Violet = { Color({ 0x4E4468 }), Color({ 0x463C5E }), Color({ 0x584E74 }) },
		Amethyst = { Color({ 0xA46CE0 }), Color({ 0x9258D0 }), Color({ 0xB886EC }) },
	},
	layout = function(p: TerrainVec3): { read [number]: TerrainLayoutOutput }
		-- bands across the canyons, with a wavy border
		local x = p.x + 700 * Terrain.noise(4000):at(p.xy)
		local band = math.floor(x / BAND)
		local share = Terrain.smoothstep(BAND - BLEND, BAND, x - band * BAND)
		-- each branch has a biome that its canyon doesn't have there: the one 3 or 5 bands on from where
		-- it starts
		local row = math.floor(p.y / ROW + 0.5)
		local off = p.y - middle(p.x, row)
		local up = if off > 0 then 1 else 0
		local out = math.abs((armAt(p.x, row, up)))
		local part = Terrain.smoothstep(700, 1700, out)
			* Terrain.smoothstep(0.38, 0.62, math.abs(off) / math.max(out, 1))
			* (1 - Terrain.smoothstep(2000, 2600, math.abs(off) - out))
		local own = SOUTH.biome
			+ math.floor(leaves(p.x, row, SOUTH) / BAND) * (1 - up)
			+ (NORTH.biome - SOUTH.biome + math.floor(leaves(p.x, row, NORTH) / BAND)) * up
		local region = Terrain.vec2((band + 0.5) * BAND, 0)
		return {
			{ biome = band % #ORDER, weight = (1 - share) * (1 - part), region = region },
			{
				biome = (band + 1) % #ORDER,
				weight = share * (1 - part),
				region = region + Terrain.vec2(BAND, 0),
			},
			{ biome = own % #ORDER, weight = part, region = Terrain.vec2((own + 0.5) * BAND, 0) },
		}
	end,
})

return World
