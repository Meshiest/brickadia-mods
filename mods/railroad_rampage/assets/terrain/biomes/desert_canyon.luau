--!strict

local World = require("../world")
local cover = Terrain.cover

Terrain.registerBiome({
	name = "DesertCanyon",
	label = "Desert Canyon",
	color = Color({ 0xC47042 }),
	prefabs = {
		{ prefab = "base:prefabs/foliage/saguaro/saguaro_0", kind = "Saguaro" },
		{ prefab = "base:prefabs/foliage/saguaro/saguaro_1", kind = "Saguaro" },
		{ prefab = "base:prefabs/foliage/saguaro/saguaro_2", kind = "Saguaro" },
		{ prefab = "base:prefabs/foliage/saguaro/saguaro_3", kind = "Saguaro" },
		{ prefab = "base:prefabs/foliage/barrel_cactus/barrel_cactus_0", kind = "BarrelCactus" },
		{ prefab = "base:prefabs/foliage/barrel_cactus/barrel_cactus_1", kind = "BarrelCactus" },
		{ prefab = "base:prefabs/foliage/barrel_cactus/barrel_cactus_2", kind = "BarrelCactus" },
		{ prefab = "base:prefabs/foliage/joshua/joshua_0", kind = "Joshua" },
		{ prefab = "base:prefabs/foliage/joshua/joshua_1", kind = "Joshua" },
		{ prefab = "base:prefabs/foliage/joshua/joshua_2", kind = "Joshua" },
		{ prefab = "base:prefabs/foliage/dry_bush/dry_bush_0", kind = "DryBush" },
		{ prefab = "base:prefabs/foliage/dry_grass/dry_grass_0", kind = "DryGrass" },
		{ prefab = "base:prefabs/foliage/red_rocks/red_rocks_0", kind = "RedRocks" },
		{ prefab = "base:prefabs/foliage/red_rocks/red_rocks_1", kind = "RedRocks" },
	},
	unresolved = { { 1500, 450 }, { 190, 500 }, { 60, 120 } },
	foliage = {
		Terrain.grow({
			kind = "Saguaro",
			on = "floor",
			density = 0.4,
			spacing = 380,
			grove = 0.4,
			groveSize = 2400,
			maxSlope = 20,
		}),
		Terrain.grow({
			kind = "Joshua",
			on = "floor|rim",
			density = 0.3,
			spacing = 420,
			grove = 0.4,
			groveSize = 2800,
			maxSlope = 20,
		}),
		Terrain.grow({
			kind = "BarrelCactus",
			on = "edge|ledge|rim",
			density = 1,
			spacing = 200,
			grove = 0.4,
			groveSize = 1800,
			maxSlope = 28,
		}),
		Terrain.strew({
			kind = "DryBush",
			on = "floor|edge|ledge|rim",
			density = 1.2,
			spacing = 180,
			grove = 0.4,
			groveSize = 1600,
		}),
		Terrain.clumped(
			Terrain.strew({
				kind = "DryGrass",
				on = "floor|edge|rim",
				density = 1.8,
				spacing = 110,
				grove = 0.5,
				groveSize = 1300,
			}),
			3
		),
		Terrain.grow({
			kind = "RedRocks",
			on = "edge",
			density = 1,
			spacing = 280,
			grove = 0,
			groveSize = 2000,
			maxSlope = 35,
		}),
	},
	biome = function(p: TerrainVec3): TerrainBiomeOutput
		local patches = Terrain.noise(1300):at(p.xy) + 0.3 * Terrain.noise(400):at(p.xy)
		return World.ground(p, {
			floor = if patches > 0.3
				then Terrain.coverOnly(cover.Strata1)
				elseif Terrain.tufted(p.xy) then Terrain.tuft(cover.DryGrass)
				else Terrain.coverOnly(cover.Sand),
			top = Terrain.coverOnly(if patches > 0.1 then cover.RedEarth else cover.Strata2),
			beds = {
				cover.Strata2,
				cover.RedEarth,
				cover.Strata1,
				cover.Strata2,
				cover.Strata0,
				cover.RedEarth,
			},
			crag = 60,
		})
	end,
})
