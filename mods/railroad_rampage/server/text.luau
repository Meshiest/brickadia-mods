--!strict
-- Text on players' screens.

local Text = {}

-- Makes a number or a name stand out.
function Text.hi(value: any): string
	return `<color="ff0">{value}</>`
end

-- The same in light green, for how well a run went.
function Text.good(value: any): string
	return `<color="9CFF8A">{value}</>`
end

-- The keys that a player has for a click and a right click, shown as pictures.
Text.CLICK, Text.RIGHT_CLICK = "<inputAction>Fire</>", "<inputAction>AltFire</>"

function Text.bold(value: any): string
	return `<b>{value}</>`
end

local ESCAPES = { ["<"] = "&lt;", [">"] = "&gt;", ["_"] = "&und;" }

-- A player's name for a message, so that nothing in it changes how the message looks.
function Text.name(value: string): string
	return (string.gsub(value, "[<>_]", ESCAPES))
end

return Text
