--!strict

local World = require("../world")
local cover = Terrain.cover

Terrain.registerBiome({
	name = "OasisCanyon",
	label = "Oasis Canyon",
	color = Color({ 0x58B04C }),
	prefabs = {
		{ prefab = "base:prefabs/foliage/palm/palm_0", kind = "Palm" },
		{ prefab = "base:prefabs/foliage/palm/palm_1", kind = "Palm" },
		{ prefab = "base:prefabs/foliage/palm/palm_2", kind = "Palm" },
		{ prefab = "base:prefabs/foliage/palm/palm_3", kind = "Palm" },
		{ prefab = "base:prefabs/foliage/palm/palm_4", kind = "Palm" },
		{ prefab = "base:prefabs/foliage/palm/palm_5", kind = "Palm" },
		{ prefab = "base:prefabs/foliage/palm/palm_6", kind = "Palm" },
		{ prefab = "base:prefabs/foliage/palm/palm_7", kind = "Palm" },
		{ prefab = "base:prefabs/foliage/flower_bush/flower_bush_0", kind = "FlowerBush" },
		{ prefab = "base:prefabs/foliage/reeds/reeds_0", kind = "Reeds" },
		{ prefab = "base:prefabs/foliage/reeds/reeds_1", kind = "Reeds" },
		{ prefab = "base:prefabs/foliage/reeds/reeds_2", kind = "Reeds" },
		{ prefab = "base:prefabs/foliage/jungle_bush/jungle_bush_0", kind = "JungleBush" },
		{ prefab = "base:prefabs/foliage/tall_grass/tall_grass_0", kind = "TallGrass" },
		{ prefab = "base:prefabs/foliage/tall_grass/tall_grass_1", kind = "TallGrass" },
		{ prefab = "base:prefabs/foliage/red_rocks/red_rocks_0", kind = "RedRocks" },
		{ prefab = "base:prefabs/foliage/red_rocks/red_rocks_1", kind = "RedRocks" },
		{ prefab = "base:prefabs/foliage/red_rocks/red_rocks_2", kind = "RedRocks" },
	},
	unresolved = { { 1500, 450 }, { 190, 500 }, { 70, 120 } },
	foliage = {
		Terrain.grow({
			kind = "Palm",
			on = "floor",
			density = 0.45,
			spacing = 400,
			grove = 0.6,
			groveSize = 2200,
			maxSlope = 22,
		}),
		Terrain.grow({
			kind = "Palm",
			on = "rim|ledge",
			density = 0.7,
			spacing = 380,
			grove = 0.5,
			groveSize = 2600,
			maxSlope = 26,
		}),
		Terrain.strew({
			kind = "JungleBush",
			on = "floor|edge",
			density = 1,
			spacing = 190,
			grove = 0.5,
			groveSize = 1500,
		}),
		Terrain.strew({
			kind = "FlowerBush",
			on = "edge|ledge|rim",
			density = 0.8,
			spacing = 200,
			grove = 0.4,
			groveSize = 1500,
		}),
		Terrain.clumped(
			Terrain.strew({
				kind = "Reeds",
				on = "floor",
				density = 1.6,
				spacing = 110,
				grove = 0.7,
				groveSize = 1000,
			}),
			4
		),
		Terrain.clumped(
			Terrain.strew({
				kind = "TallGrass",
				on = "floor|edge|rim",
				density = 1.6,
				spacing = 110,
				grove = 0.5,
				groveSize = 1300,
			}),
			3
		),
		Terrain.grow({
			kind = "RedRocks",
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
			floor = if patches > 0.05
				then Terrain.coverOnly(cover.Sand)
				elseif Terrain.tufted(p.xy) then Terrain.tuft(cover.Jungle)
				else Terrain.coverOnly(cover.Jungle),
			top = Terrain.coverOnly(if patches > 0.1 then cover.Jungle else cover.Sand),
			beds = {
				cover.Strata0,
				cover.Sand,
				cover.Strata1,
				cover.Strata0,
				cover.Clay,
				cover.Strata0,
			},
			crag = 60,
		})
	end,
})
