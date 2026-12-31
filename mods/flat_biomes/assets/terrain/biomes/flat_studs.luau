--!strict

local World = require("../world")

Terrain.registerBiome({
	name = "FlatStuds",
	label = "Flat Studs",
	color = Color({ 0x3A7F3A }),
	keepWaterOut = true,
	unresolved = {},
	biome = function(p: TerrainVec3): TerrainBiomeOutput
		return {
			height = World.height,
			distance = Terrain.crags(p, World.height, 0),
			bricks = World.bricks(p, false),
		}
	end,
})
