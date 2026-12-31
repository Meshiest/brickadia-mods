--!strict
-- Flat ground with one biome, the one that comes with the set.

local World = {}

-- A plate is 4 high, so the ground moves by whole plates.
World.height = Terrain.setting("Height", {
	default = 3000,
	min = -2000,
	max = 10000,
	step = 4,
	unit = "centimeters",
	label = "Height",
	tooltip = "How far above sea level the ground is",
	group = "Ground",
})

-- The color of the grass. It starts as the green of Plate.
local function channel(label: string, default: number): number
	return Terrain.setting(label, {
		default = default,
		min = 0,
		max = 255,
		step = 1,
		whole = true,
		label = label,
		group = "Ground",
	})
end

local RED = channel("Red", 58)
local GREEN = channel("Green", 127)
local BLUE = channel("Blue", 58)

-- Grass, then dirt, then stone. The game mixes smooth and studded tops unless uniformTops is set.
function World.bricks(p: TerrainVec3, tiles: boolean): TerrainBricks
	local cover = Terrain.cover
	local function made(id: number): TerrainBricks
		return Terrain.bricks({ cover = id, tiles = tiles, uniformTops = true })
	end
	local depth = Terrain.surface(World.height) - p.z
	return if depth < 56 then made(cover.Grass) elseif depth < 200 then made(cover.Dirt) else made(cover.Stone)
end

Terrain.registerWorld({
	biomes = function(found: { read [number]: TerrainBiomeMeta }): { string }
		local names = {}
		for _, biome in found do
			table.insert(names, biome.name)
		end
		return names
	end,
	regionSize = 100000,
	covers = {
		Grass = { Color({ RED * 65536 + GREEN * 256 + BLUE }) },
		Dirt = { Color({ 0x6B4A2F }) },
		Stone = { Color({ 0x7A7A7A }) },
	},
	layout = function(p: TerrainVec3)
		return { { biome = 0, weight = 1, region = p.xy } }
	end,
})

return World
