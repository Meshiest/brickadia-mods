--!nonstrict

local Helpers = require("@lib_helpers/server/api")
local Specs = require("../define/gate_specs")

local MOD = "invisible_player_gate"
local Rule = assert(Content.GameRule.Get(MOD .. ":player_visibility"))

local RECHECK_SECONDS = 1

-- The character wired to gate c: the Character itself, or a Player's character.
local function characterOf(c)
	local v = c.Character
	if v == nil then
		return nil, "Character must be wired to a player or a character"
	end
	if typeof(v) == "Player" then
		v = v.character
		if v == nil then
			return nil, "The player has no character"
		end
	end
	return v
end

local RUN = {}

function RUN.set_player_visible(c)
	local ch, err = characterOf(c)
	if not ch then
		return false, err
	end
	ch.visible = c.Visible ~= false
	return nil
end

function RUN.get_player_visible(c)
	local ch, err = characterOf(c)
	if not ch then
		return false, err
	end
	return { Visible = ch.visible == true }
end

Helpers.gates({
	mod = MOD,
	name = "Invisible Player Gate",
	specs = Specs,
	run = RUN,
	exec = true,
}):start()

-- The rule's value each character was last given. The rule only sets a character when
-- that value changes, so a gate's change lasts until the rule changes or a respawn.
local applied: { [any]: boolean } = setmetatable({}, { __mode = "k" })

local function applyRule(ch)
	local rule = ch:EffectiveRule(Rule)
	local want = if rule then rule.playersVisible ~= false else nil
	local was = applied[ch]
	if want == nil then
		-- no rule now (removed, no team, or builder mode): show a character it hid
		if was == false then
			ch.visible = true
		end
		applied[ch] = nil
	elseif was ~= want then
		ch.visible = want
		applied[ch] = want
	end
end

local function applyAll()
	for _, p in Game.Players() do
		local ch = p.character
		if ch then
			pcall(applyRule, ch)
		end
	end
end

Character.Spawned:Observe(function(ev)
	if ev.player then
		pcall(applyRule, ev.character)
	end
end)
GameRule.Added:Observe(applyAll)
GameRule.Removed:Observe(applyAll)

task.spawn(function()
	while true do
		task.wait(RECHECK_SECONDS)
		applyAll()
	end
end)
