--!strict

local function text(key: string, source: string)
	return NSLOCTEXT("chat_command_gate", key, source)
end

Content.Component.Define("chat_command_gate:chat_command", {
	displayName = text("chat_command", "Chat Command"),
	summary = text(
		"chat_command_summary",
		"Pulses when a chat message starts with Prefix, like !hello, and outputs the sender, the message and the text after the prefix. Prefix must start with a symbol other than /."
	),
	category = text("category", "Events"),
	searchTags = text("search_tags", "chat command prefix message player say"),
	icon = "Component_Gate",
	-- made for its gate brick, so not in the component list
	playerSpawnable = false,
	fields = {
		{
			name = "prefix",
			type = "string",
			default = "!hello",
			maxBytes = 64,
			displayName = text("prefix", "Prefix"),
		},
		{
			name = "caseSensitive",
			type = "boolean",
			default = false,
			displayName = text("case_sensitive", "Case Sensitive"),
		},
		{
			name = "hideMessage",
			type = "boolean",
			default = false,
			displayName = text("hide_message", "Hide Message"),
		},
		{
			name = "Exec",
			type = "exec",
			wire = "output",
			displayName = text("exec", "Exec"),
		},
		{
			name = "PlayerState",
			type = "Player",
			wire = "output",
			saved = false,
			displayName = text("player_state", "Player (Persistent)"),
		},
		{
			name = "Message",
			type = "string",
			default = "",
			wire = "output",
			saved = false,
			displayName = text("message", "Message"),
		},
		{
			name = "Arguments",
			type = "string",
			default = "",
			wire = "output",
			saved = false,
			displayName = text("arguments", "Arguments"),
		},
	},
})

Content.BrickAsset.Define("chat_command_gate:chat_command_gate", {
	gate = true,
	components = { "chat_command_gate:chat_command" },
	icon = "base:brick_icons/comment",
})
