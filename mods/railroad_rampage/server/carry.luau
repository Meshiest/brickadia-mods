--!nonstrict
-- What each player carries: a gun and bridge claws, always, an axe or a pickaxe from the crafter
-- wagon, and wood, ore, track, and pipe bombs, up to a limit for each, or one wagon. The count of each
-- material is here, and the spears to throw it with follow it. Pipe bombs and first aid are in the pack too.

local Tuning = require("./tuning")
local Assets = require("./assets")
local State = require("./state")
local Blocks = require("./blocks")

local Carry = {}

-- All that is counted.
Carry.KINDS = { "wood", "ore", "track", "bomb", "kit" }

local packs = {}
local SPEARS = {}
for _, items in Assets.spears do
	for _, spear in items do
		table.insert(SPEARS, spear)
	end
end

function Carry.of(character)
	local k = tostring(character)
	local pack = packs[k]
	if not pack then
		pack = { wood = 0, ore = 0, track = 0, bomb = 0, kit = 0, bombLevel = 1 }
		pack.blocks = Blocks.new()
		packs[k] = pack
	end
	return pack
end

-- How many of a kind a character carries, where a block counts as one.
function Carry.stack(character, kind: string): number
	local pack = Carry.of(character)
	return pack[kind] - Blocks.saved(pack.blocks, kind, pack[kind])
end

-- How many more of a kind a character can carry. Each kind has a limit of its own.
function Carry.room(character, kind: string): number
	if Carry.of(character).crate then
		return 0
	end
	local most = if kind == "kit"
		then Tuning.kitsCarried
		else State.carryLimit(State.who(character))
	return math.max(most - Carry.stack(character, kind), 0)
end

-- The hotbar: the gun, the tool or both tools, a spear for each thing carried, and on the far right first aid,
-- the potions for votes, the pipe bombs, and the claws.
local GUN_SLOT, TOOL_SLOT, KIT_SLOT = 0, 1, 5
local SKIP_SLOT, VOTE_SLOT, BOMB_SLOT, LAST_SLOT = 6, 7, 8, 9
local KINDS = { "wood", "ore", "track" }
-- the most spears of a kind in one slot
local STACK = 99

-- The names of the tools that a pack has, in the order of the hotbar.
local function toolsOf(pack): { string }
	return if pack.both then { "axe", "pickaxe" } elseif pack.tool then { pack.tool } else {}
end

-- The slot of a pack's tool.
local function toolSlot(pack): number
	return TOOL_SLOT + (table.find(toolsOf(pack), pack.tool) or 1) - 1
end

local function has(character, itemType): boolean
	for _, item in character:Items() do
		if item.type == itemType then
			return true
		end
	end
	return false
end

-- Takes the spears away, for the next sync to deal again.
local function clearSpears(character)
	local pack = Carry.of(character)
	for _, kind in KINDS do
		if (pack.spears[kind] or 0) > 0 then
			character:RemoveItem(Assets.spears[kind][pack.arm], pack.spears[kind])
		end
	end
	pack.spears = {}
end

-- Gives n of an item in a slot on the right. Items go in the first free one, so others fill those
-- before it for a moment.
local function giveAt(character, slot: number, itemType, n: number)
	local pack = Carry.of(character)
	local free = slot - 1 - #toolsOf(pack)
	for _, kind in KINDS do
		free -= if (pack.spears[kind] or 0) > 0 then 1 else 0
	end
	free -= if pack.mounted then 1 else 0
	free -= if pack.holds then 1 else 0
	free -= if slot > KIT_SLOT and (pack.kits or 0) > 0 then 1 else 0
	free -= if slot > SKIP_SLOT and pack.skips then 1 else 0
	free -= if slot > VOTE_SLOT and pack.votes then 1 else 0
	if slot > BOMB_SLOT and (pack.bombs or 0) > 0 then
		free -= 1
	end
	-- a tool of another level, which nobody has
	local filler = Assets.tools.axe[if State.has("Tools") == 0 then 2 else 1]
	if free > 0 then
		character:GiveItem(filler, free)
	end
	character:GiveItem(itemType, n)
	if free > 0 then
		character:RemoveItem(filler, free)
	end
end

-- Makes the pipe bombs in the hotbar match the pack. Returns whether the ones in hand are gone, and
-- whether others took their place.
local function syncBombs(character, held): (boolean, boolean)
	local pack = Carry.of(character)
	local have, want = pack.bombs or 0, if pack.crate then 0 else pack.bomb
	local old = Assets.bombs[pack.bombsAs or pack.bombLevel].item
	local new = Assets.bombs[pack.bombLevel].item
	local swapped = false
	if have > 0 and old ~= new then
		character:RemoveItem(old, have)
		swapped = held == old
		have, pack.bombs = 0, 0
	end
	if have == 0 and want > 0 then
		giveAt(character, BOMB_SLOT, new, want)
	elseif want > have then
		character:GiveItem(new, want - have)
	elseif want < have then
		character:RemoveItem(new, have - want)
	end
	pack.bombs, pack.bombsAs = want, pack.bombLevel
	return want == 0 and (held == old or held == new), swapped
end

-- How much first aid to have in the hotbar: none while everything else fills it.
local function kitsShown(character): number
	local pack = Carry.of(character)
	if pack.crate then
		return 0
	end
	local cost = Tuning.bridgeCost
	local used = GUN_SLOT + 1 + #toolsOf(pack)
	for _, on in
		{
			pack.wood > 0,
			pack.ore > 0,
			pack.track > 0,
			pack.bomb > 0,
			pack.wood >= cost or pack.ore >= cost,
			pack.skipping == true,
			pack.voting == true,
			pack.mounted ~= nil,
		}
	do
		used += if on then 1 else 0
	end
	return if used > LAST_SLOT then 0 else pack.kit
end

-- Puts the wagon that a character carries in its hands.
function Carry.hold(character)
	local pack = Carry.of(character)
	if
		pack.crate
		and pack.holds
		and not pack.mounted
		and character.alive
		and not character.dead
	then
		character:EquipSlot(TOOL_SLOT + #toolsOf(pack))
	end
end

-- Makes the spears match what a character carries, and the claws how many stretches of bridge that
-- makes. While it carries a wagon, only the gun, the tools, and the wagon are in the hotbar.
local function syncSpears(character)
	local pack = Carry.of(character)
	if not pack.spears or not character.alive or character.dead then
		return
	end
	local held = character.heldItem and character.heldItem.type
	local slot, gone, swapped = character.equippedSlot, false, false
	local arm = State.has("Arm", State.who(character)) + 1
	local holds = pack.crate ~= nil
	if pack.holds and not holds then
		-- first, since the rest goes in the first free slots
		character:RemoveItem(Assets.hold)
		pack.holds = nil
		gone = held == Assets.hold
	end
	for _, kind in KINDS do
		local n = pack.spears[kind] or 0
		if n > 0 and pack.arm ~= arm then
			-- one kind at a time, so each goes back where it was
			character:RemoveItem(Assets.spears[kind][pack.arm], n)
			character:GiveItem(Assets.spears[kind][arm], n)
			swapped = swapped or held == Assets.spears[kind][pack.arm]
		end
	end
	pack.arm = arm
	-- it makes room before the rest comes
	local kits, hadKits = kitsShown(character), pack.kits or 0
	if kits < hadKits then
		character:RemoveItem(Assets.kit, hadKits - kits)
		gone = gone or (kits == 0 and held == Assets.kit)
		pack.kits = kits
	end
	for _, kind in KINDS do
		local spear, have, want =
			Assets.spears[kind][arm],
			pack.spears[kind] or 0,
			if holds then 0 else math.min(pack[kind], STACK)
		if want > have then
			character:GiveItem(spear, want - have)
		elseif want < have then
			character:RemoveItem(spear, have - want)
			gone = gone or (want == 0 and held == spear)
		end
		pack.spears[kind] = want
	end
	local skipping = pack.skipping == true and not holds
	if skipping and not pack.skips then
		giveAt(character, SKIP_SLOT, Assets.skip, 1)
	elseif pack.skips and not skipping then
		character:RemoveItem(Assets.skip)
		gone = gone or held == Assets.skip
	end
	pack.skips = skipping
	local voting = pack.voting == true and not holds
	if voting and not pack.votes then
		giveAt(character, VOTE_SLOT, Assets.vote, 1)
	elseif pack.votes and not voting then
		character:RemoveItem(Assets.vote)
		gone = gone or held == Assets.vote
	end
	pack.votes = voting
	local thrown, changedBombs = syncBombs(character, held)
	gone, swapped = gone or thrown, swapped or changedBombs
	local cost = Tuning.bridgeCost
	local have, want = pack.claws or 0, math.min(pack.wood // cost + pack.ore // cost, STACK)
	want = if holds then 0 else want
	if have == 0 and want > 0 then
		giveAt(character, LAST_SLOT, Assets.claws, want)
	elseif want > have then
		character:GiveItem(Assets.claws, want - have)
	elseif want < have then
		character:RemoveItem(Assets.claws, have - want)
		gone = gone or (want == 0 and held == Assets.claws)
	end
	pack.claws = want
	-- only now everything that goes is gone, and the game drops what has no room
	if hadKits == 0 and kits > 0 then
		giveAt(character, KIT_SLOT, Assets.kit, kits)
	elseif kits > hadKits then
		character:GiveItem(Assets.kit, kits - hadKits)
	end
	pack.kits = kits
	-- the first free slot is the one after the tools now
	if holds and not pack.holds then
		character:GiveItem(Assets.hold)
		pack.holds = true
		Carry.hold(character)
		return
	end
	if gone then
		character:EquipSlot(if pack.tool then toolSlot(pack) else GUN_SLOT)
	elseif swapped then
		character:EquipSlot(slot)
	end
end

-- Spears change a moment later, and after a throw only once the arm is down.
local function changed(character, after: number?)
	local pack = Carry.of(character)
	if not pack.spears then
		return
	end
	pack.syncAt = math.max(pack.syncAt or 0, os.clock() + (after or 0))
	if pack.changing then
		return
	end
	pack.changing = true
	task.spawn(function()
		repeat
			task.wait(math.max(pack.syncAt - os.clock(), 0))
		until os.clock() >= pack.syncAt
		pack.changing = nil
		if packs[tostring(character)] == pack then
			syncSpears(character)
		end
	end)
end

-- Gives up to n of a material. Returns how many were given.
function Carry.give(character, kind: string, n: number): number
	local got = math.min(n, Carry.room(character, kind))
	if got > 0 then
		Carry.of(character)[kind] += got
		changed(character)
	end
	return got
end

-- Gives n blocks of a kind with has in them. There has to be room for them.
function Carry.giveBlocks(character, kind: string, n: number, has: number)
	local pack = Carry.of(character)
	Blocks.add(Blocks.open(pack.blocks[kind], pack[kind]), n, has)
	pack[kind] += has
	changed(character)
end

-- Takes up to n blocks of a kind. Returns how many, and what is in them.
function Carry.takeBlocks(character, kind: string, n: number): (number, number)
	local pack = Carry.of(character)
	local got, has = Blocks.take(Blocks.open(pack.blocks[kind], pack[kind]), n)
	pack[kind] -= has
	changed(character)
	return got, has
end

-- How much of a kind a character has that isn't in blocks.
function Carry.loose(character, kind: string): number
	local pack = Carry.of(character)
	local lot = pack.blocks[kind]
	return pack[kind] - (if lot then Blocks.open(lot, pack[kind]).has else 0)
end

-- Gives up to n pipe bombs of a level. All that a character has become as good as the best of them.
-- Returns how many were given.
function Carry.giveBombs(character, n: number, level: number): number
	local pack = Carry.of(character)
	local got = math.min(n, Carry.room(character, "bomb"))
	if got > 0 then
		pack.bombLevel = if pack.bomb > 0 then math.max(pack.bombLevel, level) else level
		pack.bomb += got
		changed(character)
	end
	return got
end

-- Gives a character the potion to vote with, or takes it away.
function Carry.setVoting(character, on: boolean)
	local pack = Carry.of(character)
	if (pack.voting == true) ~= on then
		pack.voting = on
		changed(character)
	end
end

-- Gives a character the potion to end a train stop with, or takes it away.
function Carry.setSkipping(character, on: boolean)
	local pack = Carry.of(character)
	if (pack.skipping == true) ~= on then
		pack.skipping = on
		changed(character)
	end
end

-- Takes up to n of a material. Returns how many. after is the time until its spears go.
function Carry.take(character, kind: string, n: number, after: number?): number
	local pack = Carry.of(character)
	local got = math.min(n, pack[kind])
	pack[kind] -= got
	changed(character, after)
	return got
end

-- A wagon takes both arms: the rest stays in the pack until it is put down. load is what the wagon keeps.
function Carry.giveCrate(character, kind: string, load: any?): boolean
	local pack = Carry.of(character)
	if pack.crate then
		return false
	end
	pack.crate, pack.crateLoad = kind, load
	changed(character)
	return true
end

-- Takes the wagon that a character carries. Returns its kind, or nil without one, and what it keeps.
function Carry.takeCrate(character): (string?, any)
	local pack = Carry.of(character)
	local kind, load = pack.crate, pack.crateLoad
	pack.crate, pack.crateLoad = nil, nil
	changed(character)
	return kind, load
end

-- Makes sure a character has the team's gun with real ammo, the claws, its tools, a spear for each
-- thing it carries, and nothing else.
function Carry.equip(character)
	local pack = Carry.of(character)
	local kind, level = State.gunOf(State.who(character))
	local gun = Assets.guns[kind][level]
	local tools = {}
	for _, name in toolsOf(pack) do
		table.insert(tools, Assets.tools[name][State.has("Tools") + 1])
	end
	pack.spears = pack.spears or {}
	local bombs = Assets.bombs[pack.bombsAs or pack.bombLevel].item
	local lost, lostTool = nil, nil
	for _, item in character:Items() do
		local t = item.type
		if
			t ~= gun
			and not table.find(tools, t)
			and t ~= Assets.claws
			and not table.find(SPEARS, t)
			and t ~= bombs
			and t ~= pack.mounted
			and t ~= Assets.hold
			and t ~= Assets.kit
			and t ~= Assets.vote
			and t ~= Assets.skip
		then
			lost = if character.heldItem == item
				then (if Assets.toolName(t) then "tool" else "gun")
				else lost
			if lost == "tool" then
				lostTool = lostTool or Assets.toolName(t)
			end
			character:RemoveItem(t)
		end
	end
	if not has(character, Assets.claws) then
		pack.claws = 0
	end
	if not has(character, bombs) then
		pack.bombs = 0
	end
	if not has(character, Assets.kit) then
		pack.kits = 0
	end
	if not has(character, Assets.vote) then
		pack.votes = false
	end
	if not has(character, Assets.skip) then
		pack.skips = false
	end
	if not has(character, Assets.hold) then
		pack.holds = nil
	end
	local missing = false
	for _, tool in tools do
		missing = missing or not has(character, tool)
	end
	if missing or pack.dealt ~= #tools then
		-- the tools go before the spears, and in their order
		local held = character.heldItem and character.heldItem.type
		clearSpears(character)
		for _, tool in tools do
			if has(character, tool) then
				lost = if held == tool then "tool" else lost
				lostTool = if held == tool then Assets.toolName(tool) else lostTool
				character:RemoveItem(tool)
			end
		end
	end
	pack.dealt = #tools
	if not has(character, gun) then
		character:GiveItem(gun)
	end
	for _, tool in tools do
		if not has(character, tool) then
			character:GiveItem(tool)
		end
	end
	for _, item in character:Items() do
		if item.type == gun then
			item.infiniteAmmo = false
		end
	end
	syncSpears(character)
	-- what was in hand was swapped: hold what replaced it
	if lost then
		local kept = lost == "tool" and table.find(toolsOf(pack), lostTool)
		character:EquipSlot(
			if lost == "gun" then GUN_SLOT elseif kept then TOOL_SLOT + kept - 1 else toolSlot(pack)
		)
	end
end

-- Puts the gun of a wagon in a character's hands, or takes it away again with nil.
function Carry.mount(character, itemType)
	local pack = Carry.of(character)
	if not pack.spears then
		return
	end
	if pack.mounted then
		character:RemoveItem(pack.mounted)
	end
	pack.mounted = itemType
	if itemType then
		-- it goes before the spears, so that its slot is known
		clearSpears(character)
		character:GiveItem(itemType)
		syncSpears(character)
		character:EquipSlot(TOOL_SLOT + #toolsOf(pack))
	else
		character:EquipSlot(GUN_SLOT)
	end
end

-- Gives a character a share of the most spare ammo its gun can have. Returns the share that it
-- took, and whether it was out.
function Carry.addAmmo(character, share: number): (number, boolean)
	local kind, level = State.gunOf(State.who(character))
	local ammo = Assets.gunAmmo[kind][level]
	local most, left = character:GetResourceMax(ammo), character:GetResource(ammo)
	if left >= most or not has(character, Assets.guns[kind][level]) then
		return 0, false
	end
	local n = math.min(math.max(math.round(most * share), 1), most - left)
	character:AddResource(ammo, n)
	return n / most, left == 0
end

local function gunItem(character, gun)
	for _, item in character:Items() do
		if item.type == gun then
			return item
		end
	end
	return nil
end

-- Gives a character all of its health, and all the ammo that any gun can have.
function Carry.refill(character)
	character:Heal(character.maxHealth)
	for _, levels in Assets.gunAmmo do
		for _, ammo in levels do
			character:SetResource(ammo, character:GetResourceMax(ammo))
		end
	end
	local kind, level = State.gunOf(State.who(character))
	local ammo, item = Assets.gunAmmo[kind][level], gunItem(character, Assets.guns[kind][level])
	if item then
		item:AddResource(ammo, item:GetResourceMax(ammo) - item:GetResource(ammo))
	end
end

-- Remembers how much ammo a character has for the gun it uses.
function Carry.noteAmmo(character)
	local pack = Carry.of(character)
	local kind, level = State.gunOf(State.who(character))
	local ammo, item = Assets.gunAmmo[kind][level], gunItem(character, Assets.guns[kind][level])
	if item then
		pack.ammo = pack.ammo or {}
		pack.ammo[kind] = {
			level = level,
			spare = character:GetResource(ammo),
			loaded = item:GetResource(ammo),
		}
	end
end

-- Gives a character that came back the ammo it had when it died, for the gun it has.
function Carry.sameAmmo(character, had: { any })
	local kind, level = State.gunOf(State.who(character))
	local was, item = had[kind], gunItem(character, Assets.guns[kind][level])
	Carry.of(character).ammo = had
	if was and was.level == level and item then
		local ammo = Assets.gunAmmo[kind][level]
		character:SetResource(ammo, was.spare)
		item:AddResource(ammo, was.loaded - item:GetResource(ammo))
	end
end

-- Gives a character the next gun that is unlocked, and puts it in its hands.
function Carry.nextGun(character)
	local who = State.who(character)
	State.pickGun(who, State.nextGun(who))
	Carry.equip(character)
	character:EquipSlot(GUN_SLOT)
end

-- The tool that one of the two on a wagon gives to somebody: the other one than its own, whichever was
-- clicked. One that has none or both gets the one it clicked.
function Carry.offered(pack, clicked: string): string
	if pack.both or not pack.tool then
		return clicked
	end
	return if pack.tool == "axe" then "pickaxe" else "axe"
end

function Carry.setTool(character, name: string)
	local pack = Carry.of(character)
	pack.tool = name
	Carry.equip(character)
	character:EquipSlot(toolSlot(pack))
end

-- Puts a character's tool in its hands. One without a tool gets the one that fewer of the others have, so
-- that axes and pickaxes take turns.
function Carry.handTool(character, others)
	local own = Carry.of(character).tool
	if own then
		Carry.setTool(character, own)
		return
	end
	local n = { axe = 0, pickaxe = 0 }
	for _, c in others do
		local pack = Carry.of(c)
		if c ~= character and pack.tool then
			-- one with both keeps the one in hand when somebody else joins
			local held = pack.both and c.heldItem and Assets.toolName(c.heldItem.type)
			n[held or pack.tool] += 1
		end
	end
	Carry.setTool(character, if n.pickaxe < n.axe then "pickaxe" else "axe")
end

-- Gives a character both tools, or takes the one away again that it didn't take last. Returns whether it
-- took one away.
function Carry.setBoth(character, on: boolean): boolean
	local pack = Carry.of(character)
	if (pack.both == true) == on then
		return false
	end
	local held = character.heldItem and Assets.toolName(character.heldItem.type)
	pack.both = on
	-- the one in hand is the one to keep
	pack.tool = held or pack.tool or "axe"
	Carry.equip(character)
	return not on
end

-- Forgets what a character carries and gives it back as a list of { kind, n, load }.
function Carry.empty(character)
	local pack = Carry.of(character)
	local out = {}
	for _, kind in Carry.KINDS do
		if pack[kind] > 0 then
			table.insert(out, {
				kind = if kind == "kit" then "health" else kind,
				n = pack[kind],
				load = if kind == "bomb"
					then { level = pack.bombLevel - 1 }
					elseif kind == "kit" then { carried = true }
					else nil,
			})
			pack[kind] = 0
		end
	end
	if pack.crate then
		table.insert(out, { kind = "crate_" .. pack.crate, n = 1, load = pack.crateLoad })
		pack.crate, pack.crateLoad = nil, nil
	end
	changed(character)
	return out
end

-- Moves the tools of a player's last character to its new one.
function Carry.inherit(from: string?, character)
	local old = from and packs[from]
	local pack = Carry.of(character)
	pack.tool, pack.both = old and old.tool or nil, old and old.both or nil
	if from and from ~= tostring(character) then
		packs[from] = nil
	end
end

function Carry.clear()
	packs = {}
end

return Carry
