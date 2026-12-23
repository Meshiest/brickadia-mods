--!strict

local World = require("../world")
local cover = Terrain.cover

Terrain.registerBiome({
	name = "AshCanyon",
	label = "Ash Canyon",
	color = Color({ 0x4A444A }),
	prefabs = {
		{ prefab = "base:prefabs/foliage/dead_tree/dead_tree_0", kind = "DeadTree" },
		{ prefab = "base:prefabs/foliage/dead_tree/dead_tree_1", kind = "DeadTree" },
		{ prefab = "base:prefabs/foliage/dead_tree/dead_tree_2", kind = "DeadTree" },
		{ prefab = "base:prefabs/foliage/stump/stump_0", kind = "Stump" },
		{ prefab = "base:prefabs/foliage/stump/stump_1", kind = "Stump" },
		{ prefab = "base:prefabs/foliage/log/log_0", kind = "Log" },
		{ prefab = "base:prefabs/foliage/log/log_1", kind = "Log" },
		{ prefab = "base:prefabs/foliage/dry_bush/dry_bush_0", kind = "DryBush" },
		{ prefab = "base:prefabs/foliage/boulder/boulder_0", kind = "Boulder" },
		{ prefab = "base:prefabs/foliage/boulder/boulder_1", kind = "Boulder" },
	},
	unresolved = { { 1500, 450 }, { 190, 500 }, { 80, 120 } },
	foliage = {
		Terrain.grow({
			kind = "DeadTree",
			on = "floor|rim|ledge",
			density = 0.7,
			spacing = 340,
			grove = 0.3,
			groveSize = 2400,
			maxSlope = 24,
		}),
		Terrain.grow({
			kind = "Stump",
			on = "floor|rim",
			density = 0.3,
			spacing = 400,
			grove = 0,
			groveSize = 2400,
			maxSlope = 20,
		}),
		Terrain.strew({
			kind = "DryBush",
			on = "edge|ledge|rim",
			density = 1,
			spacing = 200,
			grove = 0.4,
			groveSize = 1600,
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
			floor = if math.abs(patches) < 0.035
				then Terrain.sunk(cover.Ember)
				else Terrain.bricks({ cover = cover.Ash, rough = 1 }),
			top = Terrain.bricks({ cover = cover.Ash, rough = 2, grain = 1 }),
			beds = {
				cover.Obsidian,
				cover.Ash,
				cover.Obsidian,
				cover.Rock,
				cover.Ash,
				cover.Obsidian,
			},
			crag = 80,
		})
	end,
})
