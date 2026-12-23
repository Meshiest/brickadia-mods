--!nonstrict
-- What happens when a player uses a brick: placed pieces register a handler for their
-- bricks, with a hint that says what using it does.

local Use = {}

local byBrick = {}

-- entry: { use = function(character), hint = function(character): string?, ... }
function Use.register(bricks, entry)
	for _, b in bricks do
		byBrick[tostring(b)] = entry
	end
	entry.keys = entry.keys or {}
	for _, b in bricks do
		table.insert(entry.keys, tostring(b))
	end
	return entry
end

function Use.forget(entry)
	if entry and entry.keys then
		for _, k in entry.keys do
			if byBrick[k] == entry then
				byBrick[k] = nil
			end
		end
		entry.keys = {}
	end
end

function Use.of(brick)
	return if brick then byBrick[tostring(brick)] else nil
end

function Use.clear()
	byBrick = {}
end

return Use
