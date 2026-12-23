--!strict

local World = require("../world")
local cover = Terrain.cover

Terrain.registerBiome({
	name = "CrystalCanyon",
	label = "Crystal Canyon",
	color = Color({ 0x8E62C8 }),
	prefabs = {
		{ prefab = "base:prefabs/foliage/crystal_spire/crystal_spire_0", kind = "CrystalSpire" },
		{ prefab = "base:prefabs/foliage/crystal_spire/crystal_spire_1", kind = "CrystalSpire" },
		{ prefab = "base:prefabs/foliage/crystal_spire/crystal_spire_2", kind = "CrystalSpire" },
		{ prefab = "base:prefabs/foliage/crystal_spire/crystal_spire_3", kind = "CrystalSpire" },
		{ prefab = "base:prefabs/foliage/crystals/crystals_0", kind = "Crystals" },
		{ prefab = "base:prefabs/foliage/crystals/crystals_1", kind = "Crystals" },
		{ prefab = "base:prefabs/foliage/crystals/crystals_2", kind = "Crystals" },
		{ prefab = "base:prefabs/foliage/crystals/crystals_3", kind = "Crystals" },
		{ prefab = "base:prefabs/foliage/crystals/crystals_4", kind = "Crystals" },
		{
			prefab = "base:prefabs/foliage/huge_crystal_spire/huge_crystal_spire_0",
			kind = "HugeCrystalSpire",
		},
		{
			prefab = "base:prefabs/foliage/huge_crystal_spire/huge_crystal_spire_1",
			kind = "HugeCrystalSpire",
		},
		{ prefab = "base:prefabs/foliage/pebbles/pebbles_0", kind = "Pebbles" },
		{ prefab = "base:prefabs/foliage/pebbles/pebbles_1", kind = "Pebbles" },
		{ prefab = "base:prefabs/foliage/pebbles/pebbles_2", kind = "Pebbles" },
		{ prefab = "base:prefabs/foliage/dead_tree/dead_tree_0", kind = "DeadTree" },
		{ prefab = "base:prefabs/foliage/dead_tree/dead_tree_1", kind = "DeadTree" },
	},
	unresolved = { { 1500, 450 }, { 190, 500 }, { 70, 120 } },
	foliage = {
		Terrain.grow({
			kind = "CrystalSpire",
			on = "edge|ledge|rim",
			density = 0.8,
			spacing = 340,
			grove = 0.4,
			groveSize = 2200,
			maxSlope = 28,
		}),
		Terrain.grow({
			kind = "HugeCrystalSpire",
			on = "rim",
			density = 0.2,
			spacing = 1100,
			grove = 0.2,
			groveSize = 3000,
			maxSlope = 16,
		}),
		Terrain.grow({
			kind = "DeadTree",
			on = "floor|rim",
			density = 0.4,
			spacing = 400,
			grove = 0.3,
			groveSize = 2400,
			maxSlope = 22,
		}),
		Terrain.strew({
			kind = "Crystals",
			on = "floor|edge|ledge|rim",
			density = 1.2,
			spacing = 200,
			grove = 0.5,
			groveSize = 1600,
		}),
		Terrain.strew({
			kind = "Pebbles",
			on = "floor|edge",
			density = 1,
			spacing = 180,
			grove = 0.3,
			groveSize = 1500,
		}),
	},
	biome = function(p: TerrainVec3): TerrainBiomeOutput
		local patches = Terrain.noise(1300):at(p.xy) + 0.3 * Terrain.noise(400):at(p.xy)
		return World.ground(p, {
			floor = if math.abs(patches) < 0.04
				then Terrain.sunk(cover.Amethyst)
				else Terrain.bricks({ cover = cover.Violet, rough = 1 }),
			top = Terrain.bricks({ cover = cover.Violet, rough = 2, grain = 1 }),
			beds = {
				cover.Slate,
				cover.Violet,
				cover.Amethyst,
				cover.Slate,
				cover.Violet,
				cover.Slate,
			},
			crag = 80,
		})
	end,
})
