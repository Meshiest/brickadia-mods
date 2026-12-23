--!strict

local World = require("../world")
local cover = Terrain.cover

Terrain.registerBiome({
	name = "AutumnCanyon",
	label = "Autumn Canyon",
	color = Color({ 0xD07A2C }),
	prefabs = {
		{ prefab = "base:prefabs/foliage/maple/maple_0", kind = "Maple" },
		{ prefab = "base:prefabs/foliage/maple/maple_1", kind = "Maple" },
		{ prefab = "base:prefabs/foliage/maple/maple_2", kind = "Maple" },
		{ prefab = "base:prefabs/foliage/maple/maple_3", kind = "Maple" },
		{ prefab = "base:prefabs/foliage/maple/maple_4", kind = "Maple" },
		{ prefab = "base:prefabs/foliage/birch/birch_0", kind = "Birch" },
		{ prefab = "base:prefabs/foliage/birch/birch_1", kind = "Birch" },
		{ prefab = "base:prefabs/foliage/birch/birch_2", kind = "Birch" },
		{ prefab = "base:prefabs/foliage/bush/bush_0", kind = "Bush" },
		{ prefab = "base:prefabs/foliage/bush/bush_1", kind = "Bush" },
		{ prefab = "base:prefabs/foliage/tall_grass/tall_grass_0", kind = "TallGrass" },
		{ prefab = "base:prefabs/foliage/tall_grass/tall_grass_1", kind = "TallGrass" },
		{ prefab = "base:prefabs/foliage/log/log_0", kind = "Log" },
		{ prefab = "base:prefabs/foliage/log/log_1", kind = "Log" },
		{ prefab = "base:prefabs/foliage/boulder/boulder_0", kind = "Boulder" },
		{ prefab = "base:prefabs/foliage/boulder/boulder_1", kind = "Boulder" },
		{ prefab = "base:prefabs/foliage/boulder/boulder_2", kind = "Boulder" },
	},
	unresolved = { { 1500, 450 }, { 190, 500 }, { 70, 120 } },
	foliage = {
		Terrain.grow({
			kind = "Maple",
			on = "floor",
			density = 0.45,
			spacing = 400,
			grove = 0.5,
			groveSize = 2400,
			maxSlope = 24,
		}),
		Terrain.grow({
			kind = "Maple",
			on = "rim|ledge",
			density = 1.1,
			spacing = 320,
			grove = 0.4,
			groveSize = 2600,
			maxSlope = 28,
		}),
		Terrain.grow({
			kind = "Birch",
			on = "floor|rim",
			density = 0.4,
			spacing = 380,
			grove = 0.5,
			groveSize = 2000,
			maxSlope = 22,
		}),
		Terrain.strew({
			kind = "Bush",
			on = "edge|ledge|rim",
			density = 1.1,
			spacing = 190,
			grove = 0.4,
			groveSize = 1500,
		}),
		Terrain.grow({
			kind = "Log",
			on = "floor|rim",
			density = 0.25,
			spacing = 450,
			grove = 0,
			groveSize = 2400,
			maxSlope = 16,
		}),
		Terrain.clumped(
			Terrain.strew({
				kind = "TallGrass",
				on = "floor|edge",
				density = 1.8,
				spacing = 100,
				grove = 0.5,
				groveSize = 1300,
			}),
			3
		),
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
			floor = if patches > 0.15
				then Terrain.coverOnly(cover.Leaves)
				elseif Terrain.tufted(p.xy) then Terrain.tuft(cover.DryGrass)
				else Terrain.coverOnly(cover.DryGrass),
			top = Terrain.coverOnly(if patches > 0 then cover.Leaves else cover.DryGrass),
			beds = {
				cover.Stone,
				cover.Rock,
				cover.Dirt,
				cover.Stone,
				cover.Rock,
				cover.Dirt,
			},
			crag = 70,
		})
	end,
})
