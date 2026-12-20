--!strict

local function text(key: string, source: string)
	return NSLOCTEXT("rate_limit_gate", key, source)
end

-- A token bucket per key, the way web servers limit requests: a key starts
-- with Burst tries, each Exec spends Cost of them, and they come back at
-- Refill Amount per Refill Interval, up to Burst.
Content.Component.Define("rate_limit_gate:rate_limit", {
	displayName = text("rate_limit", "Rate Limit"),
	summary = text(
		"rate_limit_summary",
		"Passes an execution pulse while Key has tries left and fails it otherwise. Each key holds up to Burst tries, spends Cost per pulse and regains Refill Amount every Refill Interval. Retry After is -1 when it never refills."
	),
	category = text("category", "Control Flow"),
	searchTags = text("search_tags", "rate limit throttle cooldown spam burst bucket"),
	icon = "Component_Gate",
	-- made for its gate brick, so not in the component list
	playerSpawnable = false,
	fields = {
		{
			name = "exec",
			type = "exec",
			wire = "input",
			displayName = text("exec", "Exec"),
		},
		{
			name = "key",
			type = "string",
			default = "default",
			wire = "input",
			displayName = text("key", "Key"),
		},
		{
			name = "reset",
			type = "exec",
			wire = "input",
			displayName = text("reset", "Reset"),
		},
		{
			name = "ResetAll",
			type = "exec",
			wire = "input",
			displayName = text("reset_all", "Reset All"),
		},
		{
			name = "burst",
			type = "integer",
			default = 5,
			min = 1,
			max = 1000000,
			displayName = text("burst", "Burst"),
		},
		{
			name = "refillAmount",
			type = "integer",
			default = 1,
			min = 0,
			max = 1000000,
			displayName = text("refill_amount", "Refill Amount"),
		},
		{
			name = "refillInterval",
			type = "number",
			default = 1,
			min = 0.01,
			max = 86400,
			unit = "Seconds",
			displayName = text("refill_interval", "Refill Interval"),
		},
		{
			name = "cost",
			type = "integer",
			default = 1,
			min = 1,
			max = 1000000,
			displayName = text("cost", "Cost"),
		},
		{
			name = "ExecOut",
			type = "exec",
			wire = "output",
			displayName = text("exec_out", "Exec Out"),
		},
		{
			name = "Pass",
			type = "exec",
			wire = "output",
			displayName = text("pass", "Pass"),
		},
		{
			name = "Fail",
			type = "exec",
			wire = "output",
			displayName = text("fail", "Fail"),
		},
		{
			name = "bBlocked",
			type = "boolean",
			default = false,
			wire = "output",
			displayName = text("blocked", "Blocked"),
		},
		{
			name = "TriesLeft",
			type = "integer",
			default = 5,
			wire = "output",
			displayName = text("tries_left", "Tries Left"),
		},
		{
			name = "RetryAfter",
			type = "number",
			default = 0,
			wire = "output",
			unit = "Seconds",
			displayName = text("retry_after", "Retry After"),
		},
	},
})

Content.BrickAsset.Define("rate_limit_gate:rate_limit_gate", {
	gate = true,
	components = { "rate_limit_gate:rate_limit" },
	icon = "base:brick_icons/gauge",
})
