--!strict
-- The Railroad Rampage game rule: what a host can change in Edit Game.

return {
	name = "Railroad Rampage",
	summary = "Settings of the Railroad Rampage mode: how much players carry, how fast the train is, and what starts a run.",
	tags = "railroad rampage train track carry backpack speed enemies",
	icon = "train",
	fields = {
		{
			name = "carryLimit",
			type = "integer",
			default = 6,
			min = 1,
			max = 100,
			displayName = "Carry Limit",
			tooltip = "How many of each one player carries before upgrades: wood, ore, track, and pipe bombs.",
		},
		{
			name = "speedPercent",
			type = "integer",
			default = 100,
			min = 10,
			max = 500,
			displayName = "Train Speed",
			tooltip = "The train's speed, in percent of its normal speed.",
		},
		{
			name = "mobs",
			type = "boolean",
			default = true,
			displayName = "Enemies",
			tooltip = "Whether thieves, bandits, brutes, and bosses attack.",
		},
		{
			name = "blood",
			type = "boolean",
			default = true,
			displayName = "Blood",
			tooltip = "Whether hurt players and enemies leave blood on the ground and the track. Turn it off if the game lags.",
		},
		{
			name = "stopEvery",
			type = "integer",
			default = 100,
			min = 0,
			max = 1000,
			displayName = "Train Stop Every",
			tooltip = "The train stops each time it has gone this many tracks. 0 is never.",
		},
		{
			name = "stopSeconds",
			type = "integer",
			default = 30,
			min = 5,
			max = 600,
			displayName = "Train Stop Seconds",
			tooltip = "How long the train waits at a stop, unless more than half of the players vote to go on.",
		},
		{
			name = "autoStart",
			type = "boolean",
			default = true,
			displayName = "Start by Itself",
			tooltip = "Starts a run as soon as someone is there to play. Otherwise a run starts with /rampage start.",
		},
	},
}
