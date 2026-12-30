--!strict

local World = require("../world")
local cover = Terrain.cover

Terrain.registerBiome({
	name = "SwampCanyon",
	label = "Swamp Canyon",
	color = Color({ 0x4E623E }),
	prefabs = {
		{ prefab = "base:prefabs/foliage/willow/willow_0", kind = "Willow" },
		{ prefab = "base:prefabs/foliage/willow/willow_1", kind = "Willow" },
		{ prefab = "base:prefabs/foliage/willow/willow_2", kind = "Willow" },
		{ prefab = "base:prefabs/foliage/willow/willow_3", kind = "Willow" },
		{ prefab = "base:prefabs/foliage/mangrove/mangrove_0", kind = "Mangrove" },
		{ prefab = "base:prefabs/foliage/mangrove/mangrove_1", kind = "Mangrove" },
		{ prefab = "base:prefabs/foliage/mangrove/mangrove_2", kind = "Mangrove" },
		{ prefab = "base:prefabs/foliage/mangrove/mangrove_3", kind = "Mangrove" },
		{ prefab = "base:prefabs/foliage/reeds/reeds_0", kind = "Reeds" },
		{ prefab = "base:prefabs/foliage/reeds/reeds_1", kind = "Reeds" },
		{ prefab = "base:prefabs/foliage/reeds/reeds_2", kind = "Reeds" },
		{ prefab = "base:prefabs/foliage/fern/fern_0", kind = "Fern" },
		{ prefab = "base:prefabs/foliage/fern/fern_1", kind = "Fern" },
		{ prefab = "base:prefabs/foliage/log/log_0", kind = "Log" },
		{ prefab = "base:prefabs/foliage/log/log_1", kind = "Log" },
		{ prefab = "base:prefabs/foliage/log/log_2", kind = "Log" },
		{ prefab = "base:prefabs/foliage/mossy_boulder/mossy_boulder_0", kind = "MossyBoulder" },
		{ prefab = "base:prefabs/foliage/mossy_boulder/mossy_boulder_1", kind = "MossyBoulder" },
		{ prefab = "base:prefabs/foliage/mossy_boulder/mossy_boulder_2", kind = "MossyBoulder" },
	},
	unresolved = { { 1500, 450 }, { 190, 500 }, { 70, 120 } },
	foliage = {
		Terrain.grow({
			kind = "Willow",
			on = "floor",
			density = 0.4,
			spacing = 440,
			grove = 0.5,
			groveSize = 2400,
			maxSlope = 24,
		}),
		Terrain.grow({
			kind = "Willow",
			on = "rim|ledge",
			density = 0.9,
			spacing = 380,
			grove = 0.3,
			groveSize = 2600,
			maxSlope = 28,
		}),
		Terrain.grow({
			kind = "Mangrove",
			on = "floor|edge",
			density = 0.5,
			spacing = 360,
			grove = 0.6,
			groveSize = 1800,
			maxSlope = 24,
		}),
		Terrain.grow({
			kind = "Log",
			on = "floor|rim",
			density = 0.3,
			spacing = 420,
			grove = 0,
			groveSize = 2400,
			maxSlope = 16,
		}),
		Terrain.clumped(
			Terrain.strew({
				kind = "Reeds",
				on = "floor|edge",
				density = 3,
				spacing = 90,
				grove = 0.6,
				groveSize = 1000,
			}),
			4
		),
		Terrain.clumped(
			Terrain.strew({
				kind = "Fern",
				on = "floor|edge|rim",
				density = 1.8,
				spacing = 110,
				grove = 0.5,
				groveSize = 1300,
			}),
			3
		),
		Terrain.grow({
			kind = "MossyBoulder",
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
			floor = if patches > 0.1
				then Terrain.coverOnly(cover.Mud)
				elseif Terrain.tufted(p.xy) then Terrain.tuft(cover.Peat)
				else Terrain.coverOnly(cover.Peat),
			top = Terrain.coverOnly(if patches > 0.2 then cover.Peat else cover.Moss),
			beds = {
				cover.Slate,
				cover.Mud,
				cover.Rock,
				cover.Moss,
				cover.Slate,
				cover.Peat,
			},
			crag = 60,
		})
	end,
})
