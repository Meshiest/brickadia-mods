--!strict

local function text(key: string, source: string)
	return NSLOCTEXT("flat_biomes", key, source)
end

Content.TerrainWorldScript.Define("flat_biomes:terrain/world", {
	file = "assets/terrain/world.luau",
	displayName = text("world", "Flat"),
})

-- Each biome is a set of its own, so all of a world has the same ground. Worlds pick one under
-- "Set From Mod" in Terrain Settings.
local function define(name: string, label: string, description: string)
	Content.TerrainBiome.Define(`flat_biomes:terrain/{name}`, {
		file = `assets/terrain/biomes/{name}.luau`,
		displayName = text(name, label),
	})
	Content.TerrainWorldgenSet.Define(`flat_biomes:terrain/{name}_set`, {
		displayName = text(name, label),
		description = text(`{name}_summary`, description),
		worldScript = "flat_biomes:terrain/world",
		biomes = { `flat_biomes:terrain/{name}` },
	})
end

define("flat_tiles", "Flat Tiles", "Flat terrain like Plate but with tiles.")
define("flat_studs", "Flat Studs", "Flat terrain like Plate.")
