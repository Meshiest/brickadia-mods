--!nonstrict
--[[
Railroad Rampage

MIT License

Copyright (c) 2026 Meshiest

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]]

local Helpers = require("@lib_helpers/server/api")
local Run = require("./run")

Run.hook()

local HELP =
	"/rampage start begins a new run, /rampage go sends the train off now, and /rampage stop ends the run and clears the map."

Content.ChatCommand.Get("railroad_rampage:commands/rampage").Called:Observe(function(e)
	local what = string.lower(e.rawArgs)
	local function reply(text: string)
		if e.player then
			e.player:Message(text)
		else
			print(text)
		end
	end
	if what == "go" then
		return Run.go()
	end
	if what ~= "start" and what ~= "stop" then
		return reply(HELP)
	end
	-- anyone may start the first run; only those who may edit the game mode can cut one short
	local staff = not e.player
		or e.player.isHost
		or e.player:HasPermission("BR.Permission.EditGameMode")
	if Run.get().state ~= "idle" and not staff then
		return reply("A run is already on.")
	end
	if what == "start" then
		Run.start()
	else
		Run.stop()
	end
end)

Helpers.addTests("railroad_rampage", function()
	return require("./tests")
end)
