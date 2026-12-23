--!strict

local World = require("../world")
local cover = Terrain.cover

Terrain.registerBiome({
	name = "JungleCanyon",
	label = "Jungle Canyon",
	color = Color({ 0x2F7A3A }),
	prefabs = {
		{ prefab = "base:prefabs/foliage/jungle_tree/jungle_tree_0", kind = "JungleTree" },
		{ prefab = "base:prefabs/foliage/jungle_tree/jungle_tree_1", kind = "JungleTree" },
		{ prefab = "base:prefabs/foliage/jungle_tree/jungle_tree_2", kind = "JungleTree" },
		{ prefab = "base:prefabs/foliage/jungle_tree/jungle_tree_3", kind = "JungleTree" },
		{ prefab = "base:prefabs/foliage/kapok/kapok_0", kind = "Kapok" },
		{ prefab = "base:prefabs/foliage/kapok/kapok_1", kind = "Kapok" },
		{ prefab = "base:prefabs/foliage/bamboo/bamboo_0", kind = "Bamboo" },
		{ prefab = "base:prefabs/foliage/bamboo/bamboo_1", kind = "Bamboo" },
		{ prefab = "base:prefabs/foliage/bamboo/bamboo_2", kind = "Bamboo" },
		{ prefab = "base:prefabs/foliage/jungle_bush/jungle_bush_0", kind = "JungleBush" },
		{ prefab = "base:prefabs/foliage/fern/fern_0", kind = "Fern" },
		{ prefab = "base:prefabs/foliage/fern/fern_1", kind = "Fern" },
		{ prefab = "base:prefabs/foliage/mossy_boulder/mossy_boulder_0", kind = "MossyBoulder" },
		{ prefab = "base:prefabs/foliage/mossy_boulder/mossy_boulder_1", kind = "MossyBoulder" },
		{ prefab = "base:prefabs/foliage/mossy_boulder/mossy_boulder_2", kind = "MossyBoulder" },
	},
	unresolved = { { 1500, 450 }, { 190, 500 }, { 70, 120 } },
	foliage = {
		Terrain.grow({
			kind = "JungleTree",
			on = "floor",
			density = 0.35,
			spacing = 420,
			grove = 0.5,
			groveSize = 2400,
			maxSlope = 24,
		}),
		Terrain.grow({
			kind = "JungleTree",
			on = "rim|ledge",
			density = 1.1,
			spacing = 320,
			grove = 0.3,
			groveSize = 2600,
			maxSlope = 28,
		}),
		Terrain.grow({
			kind = "Kapok",
			on = "rim",
			density = 0.35,
			spacing = 700,
			grove = 0.2,
			groveSize = 3000,
			maxSlope = 20,
		}),
		Terrain.grow({
			kind = "Bamboo",
			on = "floor|edge",
			density = 0.7,
			spacing = 240,
			grove = 0.7,
			groveSize = 1500,
			maxSlope = 24,
		}),
		Terrain.strew({
			kind = "JungleBush",
			on = "floor|edge|ledge|rim",
			density = 1.8,
			spacing = 170,
			grove = 0.4,
			groveSize = 1500,
		}),
		Terrain.clumped(
			Terrain.strew({
				kind = "Fern",
				on = "floor|edge|rim",
				density = 2.4,
				spacing = 100,
				grove = 0.5,
				groveSize = 1300,
			}),
			4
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
			floor = if patches > 0.3
				then Terrain.coverOnly(cover.Mud)
				elseif Terrain.tufted(p.xy) then Terrain.tuft(cover.Jungle)
				else Terrain.coverOnly(cover.Jungle),
			top = Terrain.coverOnly(if patches > 0.3 then cover.Moss else cover.Jungle),
			beds = {
				cover.Rock,
				cover.Moss,
				cover.Slate,
				cover.Jungle,
				cover.Rock,
				cover.Moss,
			},
			crag = 70,
		})
	end,
})
