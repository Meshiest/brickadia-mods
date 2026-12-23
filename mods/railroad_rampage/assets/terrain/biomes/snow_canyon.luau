--!strict

local World = require("../world")
local cover = Terrain.cover

Terrain.registerBiome({
	name = "SnowCanyon",
	label = "Snow Canyon",
	color = Color({ 0xB4D8EC }),
	prefabs = {
		{ prefab = "base:prefabs/foliage/snow_spruce/snow_spruce_0", kind = "SnowSpruce" },
		{ prefab = "base:prefabs/foliage/snow_spruce/snow_spruce_1", kind = "SnowSpruce" },
		{ prefab = "base:prefabs/foliage/snow_spruce/snow_spruce_2", kind = "SnowSpruce" },
		{ prefab = "base:prefabs/foliage/snow_spruce/snow_spruce_3", kind = "SnowSpruce" },
		{ prefab = "base:prefabs/foliage/snow_pine/snow_pine_0", kind = "SnowPine" },
		{ prefab = "base:prefabs/foliage/snow_pine/snow_pine_1", kind = "SnowPine" },
		{ prefab = "base:prefabs/foliage/snow_pine/snow_pine_2", kind = "SnowPine" },
		{ prefab = "base:prefabs/foliage/snow_bush/snow_bush_0", kind = "SnowBush" },
		{ prefab = "base:prefabs/foliage/boulder/boulder_0", kind = "Boulder" },
		{ prefab = "base:prefabs/foliage/boulder/boulder_1", kind = "Boulder" },
	},
	unresolved = { { 1500, 450 }, { 190, 500 }, { 70, 120 } },
	foliage = {
		Terrain.grow({
			kind = "SnowSpruce",
			on = "floor",
			density = 0.4,
			spacing = 380,
			grove = 0.5,
			groveSize = 2200,
			maxSlope = 20,
		}),
		Terrain.grow({
			kind = "SnowPine",
			on = "floor|rim|ledge",
			density = 0.6,
			spacing = 360,
			grove = 0.5,
			groveSize = 2600,
			maxSlope = 26,
		}),
		Terrain.strew({
			kind = "SnowBush",
			on = "floor|edge|ledge|rim",
			density = 1.2,
			spacing = 180,
			grove = 0.4,
			groveSize = 1500,
		}),
		Terrain.grow({
			kind = "Boulder",
			on = "edge",
			density = 0.9,
			spacing = 300,
			grove = 0,
			groveSize = 2000,
			maxSlope = 35,
		}),
	},
	biome = function(p: TerrainVec3): TerrainBiomeOutput
		local patches = Terrain.noise(1300):at(p.xy) + 0.3 * Terrain.noise(400):at(p.xy)
		return World.ground(p, {
			floor = if patches > 0.42
				then Terrain.bricks({ cover = cover.Ice, tiles = true, ramps = false })
				else Terrain.coverOnly(cover.Snow),
			top = Terrain.coverOnly(cover.Snow),
			beds = { cover.Slate, cover.Ice, cover.Slate, cover.Stone, cover.Slate, cover.Rock },
			crag = 70,
		})
	end,
})
