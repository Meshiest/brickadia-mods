-- What a player sees during a run, with made-up numbers. Look at it with brick-preview:
-- just hud tools/hud_preview.luau hud.png --zones
local Hud = require("../server/hud")
local State = require("../server/state")
local Train = require("../server/train")

local MOST = { wood = 40, ore = 40, track = 25, ammo = 400, meds = 200 }
Train.capacity = function(kind: string)
	return MOST[kind]
end

Player.Joined:Observe(function(e)
	local player = e.player
	State.now().gold = 128
	State.now().tiles = 143
	State.now().earned = 24
	local store = Train.store()
	store.wood, store.ore, store.track = 12, 7, 3
	store.ammo, store.meds = 0, 36
	local view = {
		state = "going",
		distance = 143,
		runsOutIn = 42,
		threat = 3,
		biome = "Savanna Canyon",
		target = function()
			return nil
		end,
	}
	local wagon = { kind = "turret", load = { level = 1 } }
	Hud.draw(player, nil, view, Hud.wagonCard(wagon, "Upgrade"), "")
	-- a second later: a card for personal gold, early in a run, with nothing missing
	task.wait(1)
	State.now().tiles, view.distance, view.biome = 18, 18, "Jungle Canyon"
	view.runsOutIn, view.threat = 14, 1
	store.ammo = 310
	Hud.draw(player, nil, view, Hud.card("Gun", tostring(player)), "")
end)
