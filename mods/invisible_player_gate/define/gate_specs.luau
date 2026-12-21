--!strict
-- The two gates, read by define.luau and server/server.luau. Both are exec gates with a
-- Character input first, like the game's own character gates (see define.luau), and no
-- Failed output.

local Spec = require("@lib_helpers/define/spec")
local In, Out = Spec.In, Spec.Out

return {
	{
		id = "set_player_visible",
		name = "Set Player Visible",
		icon = "eye",
		failed = false,
		summary = "Set a player's visibility for this life",
		tags = "player character visible visibility hide hidden show invisible",
		ports = {
			In.bool("Visible", true, "Show the character when on, hide it when off"),
		},
	},
	{
		id = "get_player_visible",
		name = "Get Player Visible",
		icon = "eye",
		failed = false,
		summary = "Whether a player's character is currently visible.",
		tags = "player character visible visibility hide hidden show invisible",
		ports = {
			Out.bool("Visible", false, "True while the character is visible"),
		},
	},
}
