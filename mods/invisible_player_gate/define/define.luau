--!strict

local Gates = require("@lib_helpers/define/gates")

local MOD = "invisible_player_gate"

local function text(key: string, source: string)
	return NSLOCTEXT(MOD, key, source)
end

Gates.define(MOD, require("./gate_specs"), {
	category = "Character",
	exec = true,
	leading = {
		{
			name = "Character",
			type = "Character",
			wire = "input",
			displayName = text("gate_character", "Character"),
			tooltip = text("gate_character_tip", "The character to make invisible"),
		},
	},
})

-- hiding players is for admins: Set Player Visible counts as an admin gate
local setGate = assert(Content.BrickAsset.Get(MOD .. ":set_player_visible_gate"))
setGate.isAdminGate = true

-- a team rule, for teams only (not the whole game mode)
Content.TeamRule.Define(MOD .. ":player_visibility", {
	displayName = text("player_visibility", "Player Visibility"),
	summary = text("player_visibility_summary", "Set the visibility of this team's players."),
	tab = text("tab", "Players"),
	category = text("category", "Attributes"),
	searchTags = text(
		"search_tags",
		"player character visible visibility hide hidden show invisible"
	),
	icon = "eye",
	teamOnly = true,
	fields = {
		{
			name = "playersVisible",
			type = "boolean",
			default = true,
			displayName = text("players_visible", "Players Visible"),
			tooltip = text(
				"players_visible_tip",
				"Show the team's players when on, hide them when off. Hidden players are hidden to all other players"
			),
		},
	},
})
