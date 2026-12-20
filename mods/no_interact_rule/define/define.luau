--!strict

local function text(key: string, source: string)
	return NSLOCTEXT("no_interact_rule", key, source)
end

Content.GameRule.Define("no_interact_rule:no_interaction", {
	displayName = text("no_interaction", "No Interaction"),
	summary = text(
		"no_interaction_summary",
		"Stops players from interacting with bricks or sitting in seats. Each can be allowed separately."
	),
	tab = text("tab", "Players"),
	category = text("category", "Permissions"),
	searchTags = text("search_tags", "interact interaction use press button brick block seat sit vehicle drive disable"),
	icon = "hand",
	fields = {
		{
			name = "allowInteractions",
			type = "boolean",
			default = true,
			displayName = text("allow_interactions", "Allow Interactions"),
		},
		{
			name = "allowSeats",
			type = "boolean",
			default = true,
			displayName = text("allow_seats", "Allow Seats"),
		},
	},
})
