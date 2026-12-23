--!strict
-- The accent color of the axe and the pickaxe at each level of Sharper Tools, from the first.
-- They start with the colors of the gun rarities, and end with those of the tools that hit all around.

local Guns = require("./guns")

local colors: { string } = {}
for i, rarity in Guns.RARITIES do
	colors[i] = rarity.color
end
for _, color in { "FF5FD2", "3DF5FF", "141414" } do
	table.insert(colors, color)
end

return colors
