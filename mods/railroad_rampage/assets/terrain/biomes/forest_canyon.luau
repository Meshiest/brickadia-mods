--!strict

local World = require("../world")
local cover = Terrain.cover

Terrain.registerBiome({
	name = "ForestCanyon",
	label = "Forest Canyon",
	color = Color({ 0x609E48 }),
	prefabs = {
		{ prefab = "base:prefabs/foliage/oak/oak_0", kind = "Oak" },
		{ prefab = "base:prefabs/foliage/oak/oak_1", kind = "Oak" },
		{ prefab = "base:prefabs/foliage/oak/oak_2", kind = "Oak" },
		{ prefab = "base:prefabs/foliage/birch/birch_0", kind = "Birch" },
		{ prefab = "base:prefabs/foliage/birch/birch_1", kind = "Birch" },
		{ prefab = "base:prefabs/foliage/birch/birch_2", kind = "Birch" },
		{ prefab = "base:prefabs/foliage/spruce/spruce_1", kind = "Spruce" },
		{ prefab = "base:prefabs/foliage/spruce/spruce_2", kind = "Spruce" },
		{ prefab = "base:prefabs/foliage/spruce/spruce_3", kind = "Spruce" },
		{ prefab = "base:prefabs/foliage/bush/bush_0", kind = "Bush" },
		{ prefab = "base:prefabs/foliage/bush/bush_1", kind = "Bush" },
		{ prefab = "base:prefabs/foliage/fern/fern_0", kind = "Fern" },
		{ prefab = "base:prefabs/foliage/fern/fern_1", kind = "Fern" },
		{ prefab = "base:prefabs/foliage/tall_grass/tall_grass_0", kind = "TallGrass" },
		{ prefab = "base:prefabs/foliage/tall_grass/tall_grass_1", kind = "TallGrass" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_0", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_1", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_2", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/flowers/flowers_3", kind = "Flowers" },
		{ prefab = "base:prefabs/foliage/mossy_boulder/mossy_boulder_0", kind = "MossyBoulder" },
		{ prefab = "base:prefabs/foliage/mossy_boulder/mossy_boulder_1", kind = "MossyBoulder" },
	},
	unresolved = { { 1500, 450 }, { 190, 500 }, { 70, 120 } },
	foliage = {
		Terrain.grow({
			kind = "Oak",
			on = "floor",
			density = 0.35,
			spacing = 420,
			grove = 0.5,
			groveSize = 2400,
			maxSlope = 20,
		}),
		Terrain.grow({
			kind = "Birch",
			on = "floor",
			density = 0.35,
			spacing = 380,
			grove = 0.5,
			groveSize = 2000,
			maxSlope = 20,
		}),
		Terrain.grow({
			kind = "Spruce",
			on = "rim|ledge",
			density = 1,
			spacing = 320,
			grove = 0.4,
			groveSize = 2600,
			maxSlope = 28,
		}),
		Terrain.grow({
			kind = "Oak",
			on = "rim",
			density = 0.8,
			spacing = 340,
			grove = 0.5,
			groveSize = 3000,
			maxSlope = 25,
		}),
		Terrain.strew({
			kind = "Bush",
			on = "floor|edge|ledge",
			density = 1.6,
			spacing = 170,
			grove = 0.5,
			groveSize = 1500,
		}),
		Terrain.strew({
			kind = "Fern",
			on = "edge|ledge",
			density = 3,
			spacing = 110,
			grove = 0.4,
			groveSize = 900,
		}),
		Terrain.clumped(
			Terrain.strew({
				kind = "Flowers",
				on = "floor",
				density = 1.5,
				spacing = 110,
				grove = 0.7,
				groveSize = 1300,
			}),
			4
		),
		Terrain.clumped(
			Terrain.strew({
				kind = "TallGrass",
				on = "floor|edge",
				density = 2.5,
				spacing = 90,
				grove = 0.5,
				groveSize = 900,
			}),
			3
		),
		Terrain.grow({
			kind = "MossyBoulder",
			on = "edge",
			density = 1,
			spacing = 300,
			grove = 0,
			groveSize = 2000,
			maxSlope = 35,
		}),
	},
	biome = function(p: TerrainVec3): TerrainBiomeOutput
		local patches = Terrain.noise(1300):at(p.xy) + 0.3 * Terrain.noise(400):at(p.xy)
		return World.ground(p, {
			floor = if patches > 0.35
				then Terrain.coverOnly(cover.Dirt)
				elseif Terrain.tufted(p.xy) then Terrain.tuft(cover.Grass)
				else Terrain.coverOnly(cover.Grass),
			top = Terrain.coverOnly(if patches > 0.4 then cover.Moss else cover.Grass),
			beds = { cover.Rock, cover.Stone, cover.Rock, cover.Moss, cover.Stone, cover.Rock },
			crag = 70,
		})
	end,
})
