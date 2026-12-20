--!strict

local ChatCommand = assert(Content.Component.Get("chat_command_gate:chat_command"))

-- Every Chat Command gate in the world. Attached is replayed for the gates a
-- world already has when this script loads; a detached gate is falsy, and is
-- dropped the next time chat looks.
local gates: { any } = {}

ChatCommand.Attached:Observe(function(ev)
	local gate: any = ev.component
	if not table.find(gates, gate) then
		table.insert(gates, gate)
	end
end)

-- A prefix starts with an ASCII symbol other than / (the game's own commands
-- never reach chat) and has no spaces.
local function validPrefix(prefix: string): boolean
	local first = string.sub(prefix, 1, 1)
	return first ~= "/" and string.match(first, "^%p$") ~= nil and string.find(prefix, "%s") == nil
end

local function warnIfInvalid(gate: any)
	if not validPrefix(gate.prefix) then
		print(`[chat_command_gate] the prefix "{gate.prefix}" doesn't start with a symbol other than /, so that gate never fires`)
	end
end

ChatCommand.Attached:Observe(function(ev)
	warnIfInvalid(ev.component)
end)

ChatCommand.Changed:Where({ field = "prefix" }):Observe(function(ev)
	warnIfInvalid(ev.component)
end)

-- The message after the prefix, trimmed, or nil when the message doesn't
-- start with it. A prefix ending in a letter or digit is a whole word: !hi
-- matches "!hi there" but not "!hit".
local function argumentsFor(gate: any, message: string): string?
	local prefix: string = gate.prefix
	if not validPrefix(prefix) then
		return nil
	end
	local head = string.sub(message, 1, #prefix)
	if gate.caseSensitive then
		if head ~= prefix then
			return nil
		end
	elseif string.lower(head) ~= string.lower(prefix) then
		return nil
	end
	local rest = string.sub(message, #prefix + 1)
	if string.match(string.sub(prefix, -1), "%w") and rest ~= "" and not string.match(rest, "^%s") then
		return nil
	end
	return string.match(rest, "^%s*(.-)%s*$") or ""
end

type Hit = { gate: any, arguments: string }

local function fire(hits: { Hit }, player: Player, message: string)
	for _, hit in hits do
		local gate = hit.gate
		if gate and gate.alive then
			gate.PlayerState = player
			gate.Message = message
			gate.Arguments = hit.arguments
			gate.Exec = true
		end
	end
end

Player.Chat:Intercept(function(ev)
	local hits: { Hit } = {}
	local hide = false
	for i = #gates, 1, -1 do
		local gate = gates[i]
		if not gate or not gate.alive then
			table.remove(gates, i)
			continue
		end
		local arguments = argumentsFor(gate, ev.message)
		if arguments then
			table.insert(hits, { gate = gate, arguments = arguments })
			hide = hide or gate.hideMessage
		end
	end
	if #hits == 0 then
		return
	end
	-- the event is only valid while this handler runs, so keep what fire needs
	task.defer(fire, hits, ev.player, ev.message)
	if hide then
		ev:Cancel()
	end
end)
