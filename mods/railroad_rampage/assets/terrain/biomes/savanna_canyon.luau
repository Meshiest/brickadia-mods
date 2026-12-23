--!strict

local World = require("../world")
local cover = Terrain.cover

Terrain.registerBiome({
	name = "SavannaCanyon",
	label = "Savanna Canyon",
	color = Color({ 0xC8A048 }),
	prefabs = {
		{ prefab = "base:prefabs/foliage/acacia/acacia_0", kind = "Acacia" },
		{ prefab = "base:prefabs/foliage/acacia/acacia_1", kind = "Acacia" },
		{ prefab = "base:prefabs/foliage/acacia/acacia_2", kind = "Acacia" },
		{ prefab = "base:prefabs/foliage/acacia/acacia_3", kind = "Acacia" },
		{ prefab = "base:prefabs/foliage/acacia/acacia_4", kind = "Acacia" },
		{ prefab = "base:prefabs/foliage/baobab/baobab_0", kind = "Baobab" },
		{ prefab = "base:prefabs/foliage/baobab/baobab_1", kind = "Baobab" },
		{ prefab = "base:prefabs/foliage/baobab/baobab_2", kind = "Baobab" },
		{ prefab = "base:prefabs/foliage/termite_mound/termite_mound_0", kind = "TermiteMound" },
		{ prefab = "base:prefabs/foliage/termite_mound/termite_mound_1", kind = "TermiteMound" },
		{ prefab = "base:prefabs/foliage/termite_mound/termite_mound_2", kind = "TermiteMound" },
		{ prefab = "base:prefabs/foliage/dry_bush/dry_bush_0", kind = "DryBush" },
		{ prefab = "base:prefabs/foliage/dry_grass/dry_grass_0", kind = "DryGrass" },
		{ prefab = "base:prefabs/foliage/red_rocks/red_rocks_0", kind = "RedRocks" },
		{ prefab = "base:prefabs/foliage/red_rocks/red_rocks_1", kind = "RedRocks" },
	},
	unresolved = { { 1500, 450 }, { 190, 500 }, { 70, 120 } },
	foliage = {
		Terrain.grow({
			kind = "Acacia",
			on = "floor",
			density = 0.35,
			spacing = 480,
			grove = 0.3,
			groveSize = 2400,
			maxSlope = 24,
		}),
		Terrain.grow({
			kind = "Acacia",
			on = "rim|ledge",
			density = 0.6,
			spacing = 420,
			grove = 0.4,
			groveSize = 2800,
			maxSlope = 24,
		}),
		Terrain.grow({
			kind = "Baobab",
			on = "rim",
			density = 0.3,
			spacing = 800,
			grove = 0.2,
			groveSize = 3000,
			maxSlope = 16,
		}),
		Terrain.grow({
			kind = "TermiteMound",
			on = "floor|edge|rim",
			density = 0.4,
			spacing = 340,
			grove = 0.4,
			groveSize = 2000,
			maxSlope = 20,
		}),
		Terrain.strew({
			kind = "DryBush",
			on = "edge|ledge|rim",
			density = 0.9,
			spacing = 200,
			grove = 0.4,
			groveSize = 1600,
		}),
		Terrain.clumped(
			Terrain.strew({
				kind = "DryGrass",
				on = "floor|edge|rim",
				density = 2.6,
				spacing = 90,
				grove = 0.5,
				groveSize = 1300,
			}),
			4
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
			floor = if patches > 0.4
				then Terrain.coverOnly(cover.Clay)
				elseif Terrain.tufted(p.xy) then Terrain.tuft(cover.Straw)
				else Terrain.coverOnly(cover.Straw),
			top = Terrain.coverOnly(if patches > 0.35 then cover.Clay else cover.Straw),
			beds = {
				cover.Clay,
				cover.Dirt,
				cover.Clay,
				cover.Strata0,
				cover.Dirt,
				cover.Clay,
			},
			crag = 60,
		})
	end,
})
