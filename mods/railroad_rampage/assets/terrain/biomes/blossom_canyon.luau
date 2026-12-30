--!strict

local World = require("../world")
local cover = Terrain.cover

Terrain.registerBiome({
	name = "BlossomCanyon",
	label = "Blossom Canyon",
	color = Color({ 0xE8A8C0 }),
	prefabs = {
		{ prefab = "base:prefabs/foliage/cherry/cherry_0", kind = "Cherry" },
		{ prefab = "base:prefabs/foliage/cherry/cherry_1", kind = "Cherry" },
		{ prefab = "base:prefabs/foliage/cherry/cherry_2", kind = "Cherry" },
		{ prefab = "base:prefabs/foliage/cherry/cherry_3", kind = "Cherry" },
		{ prefab = "base:prefabs/foliage/cherry/cherry_4", kind = "Cherry" },
		{ prefab = "base:prefabs/foliage/poplar/poplar_0", kind = "Poplar" },
		{ prefab = "base:prefabs/foliage/poplar/poplar_1", kind = "Poplar" },
		{ prefab = "base:prefabs/foliage/poplar/poplar_2", kind = "Poplar" },
		{ prefab = "base:prefabs/foliage/poplar/poplar_3", kind = "Poplar" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_0", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_1", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_2", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_3", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_4", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_5", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_6", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_7", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_8", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_9", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flower_bush/flower_bush_0", kind = "FlowerBush" },
		{ prefab = "base:prefabs/foliage/tall_grass/tall_grass_0", kind = "TallGrass" },
		{ prefab = "base:prefabs/foliage/tall_grass/tall_grass_1", kind = "TallGrass" },
		{ prefab = "base:prefabs/foliage/boulder/boulder_0", kind = "Boulder" },
		{ prefab = "base:prefabs/foliage/boulder/boulder_1", kind = "Boulder" },
		{ prefab = "base:prefabs/foliage/boulder/boulder_2", kind = "Boulder" },
	},
	unresolved = { { 1500, 450 }, { 190, 500 }, { 70, 120 } },
	foliage = {
		Terrain.grow({
			kind = "Cherry",
			on = "floor",
			density = 0.4,
			spacing = 420,
			grove = 0.5,
			groveSize = 2400,
			maxSlope = 24,
		}),
		Terrain.grow({
			kind = "Cherry",
			on = "rim|ledge",
			density = 1,
			spacing = 340,
			grove = 0.4,
			groveSize = 2600,
			maxSlope = 28,
		}),
		Terrain.grow({
			kind = "Poplar",
			on = "rim|edge",
			density = 0.4,
			spacing = 360,
			grove = 0.6,
			groveSize = 2200,
			maxSlope = 24,
		}),
		Terrain.strew({
			kind = "FlowerBush",
			on = "edge|ledge|rim",
			density = 1,
			spacing = 190,
			grove = 0.4,
			groveSize = 1500,
		}),
		Terrain.clumped(
			Terrain.strew({
				kind = "Flowers",
				on = "floor|edge|rim",
				density = 2.6,
				spacing = 90,
				grove = 0.5,
				groveSize = 1200,
			}),
			4
		),
		Terrain.clumped(
			Terrain.strew({
				kind = "TallGrass",
				on = "floor|edge",
				density = 1.2,
				spacing = 120,
				grove = 0.5,
				groveSize = 1300,
			}),
			3
		),
		Terrain.grow({
			kind = "Boulder",
			on = "edge",
			density = 0.8,
			spacing = 300,
			grove = 0,
			groveSize = 2000,
			maxSlope = 35,
		}),
	},
	biome = function(p: TerrainVec3): TerrainBiomeOutput
		local patches = Terrain.noise(1300):at(p.xy) + 0.3 * Terrain.noise(400):at(p.xy)
		return World.ground(p, {
			floor = if patches > 0.08
				then Terrain.coverOnly(cover.Petals)
				elseif Terrain.tufted(p.xy) then Terrain.tuft(cover.Grass)
				else Terrain.coverOnly(cover.Grass),
			top = Terrain.coverOnly(if patches > 0 then cover.Petals else cover.Grass),
			beds = {
				cover.Stone,
				cover.Rock,
				cover.Stone,
				cover.Slate,
				cover.Stone,
				cover.Rock,
			},
			crag = 55,
		})
	end,
})
