--!strict
-- The color of a pipe bomb at each level of the wagon that makes it, from the first. These are the
-- colors of the gun rarities.

local Guns = require("./guns")

local colors: { string } = {}
for i, rarity in Guns.RARITIES do
	colors[i] = rarity.color
end

return colors
