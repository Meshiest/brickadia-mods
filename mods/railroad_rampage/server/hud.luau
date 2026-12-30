--!nonstrict
-- What each player sees on screen. The text is sent only when it changes.

local Tuning = require("./tuning")
local State = require("./state")
local Assets = require("./assets")
local Carry = require("./carry")
local Train = require("./train")
local Text = require("./text")
local hi = Text.hi

local Hud = {}

local PREFIX = "railroad_rampage:"
-- by tostring(player): { id = { text, at } }, with when it was sent
local sent = {}

local function style(ax, ay, px, py, x, y, size, justify, background)
	local s = DisplayText()
	s.anchor = Vector2(ax, ay)
	s.pivot = Vector2(px, py)
	s.position = Vector2(x, y)
	s.fontSize = size
	s.color = ByteColor(255, 255, 255, 255)
	s.outlineSize = 2
	s.outlineColor = ByteColor(0, 0, 0, 255)
	s.lifetime = 0
	s.justification = justify
	s.zOrder = 5
	if background then
		-- not every game version has text backgrounds; the outline does without
		pcall(function()
			s.background = true
			s.backgroundColor = ByteColor(12, 14, 18, 170)
			s.backgroundPadding = Vector2(12, 8)
			s.backgroundCornerRadius = 8
		end)
	end
	return s
end

local J = Enum.DisplayTextJustification
local STYLES = {
	-- until there is a run to show
	travel = style(0.985, 0.28, 1, 0, 0, 0, 20, J.Right, true),
	hint = style(0.5, 0.62, 0.5, 0, 0, 0, 16, J.Center, false),
	card = style(0.5, 0.56, 0.5, 0, 0, 0, 16, J.Center, true),
	-- votes and train stops, below two lines of a toast
	vote = style(0.5, 0.24, 0.5, 0, 0, 72, 17, J.Center, true),
	toast = style(0.5, 0.24, 0.5, 0, 0, 0, 20, J.Center, false),
	tip = style(0.5, 0.8, 0.5, 1, 0, 0, 18, J.Center, true),
	tool = style(0.985, 0.7, 1, 1, 0, 0, 15, J.Right, true),
	big = style(0.5, 0.36, 0.5, 0.5, 0, 0, 36, J.Center, true),
}

-- A box behind other texts, by its middle and half its size. The background of a text only fits that
-- text, so this is a tiny clear one with wide sides.
local function box(ay: number, x: number, y: number, w: number, h: number)
	local s = style(0.985, ay, 0.5, 0.5, x, y, 1, J.Center, true)
	s.color = ByteColor(0, 0, 0, 0)
	s.outlineSize = 0
	s.zOrder = 4
	pcall(function()
		s.backgroundPadding = Vector2(w, h)
	end)
	return s
end

-- The panel down the right side, below the kill feed: names on its left, and what they are on its right.
-- Each part is a text for each side, by its top edge and size, and most have a column of icons, so that the
-- names line up. Lines part them.
local PANEL_TOP, PANEL_WIDE, PANEL_HIGH, PANEL_EDGE = 0.28, 340, 388, 16
local PARTS = {
	clock = { y = 10, size = 20 },
	danger = { y = 48, size = 16 },
	route = { y = 97, size = 16 },
	head = { y = 203, size = 16 },
	store = { y = 232, size = 16 },
}
for id, part in PARTS do
	local left = PANEL_EDGE - PANEL_WIDE
	local icons = if id == "danger" or id == "head" then 0 else 34
	STYLES[id] = style(0.985, PANEL_TOP, 0, 0, left + icons, part.y, part.size, J.Left, false)
	STYLES[id .. "_icon"] =
		style(0.985, PANEL_TOP, 0.5, 0, left + 12, part.y, part.size, J.Center, false)
	STYLES[id .. "_right"] =
		style(0.985, PANEL_TOP, 1, 0, -PANEL_EDGE, part.y, part.size, J.Right, false)
end
STYLES.panel = box(PANEL_TOP, -PANEL_WIDE // 2, PANEL_HIGH // 2, PANEL_WIDE // 2, PANEL_HIGH // 2)
for i, y in { 87, 193 } do
	local s = box(PANEL_TOP, -PANEL_WIDE // 2, y, PANEL_WIDE // 2 - PANEL_EDGE, 1)
	pcall(function()
		s.backgroundColor = ByteColor(255, 255, 255, 50)
		s.backgroundCornerRadius = 0
	end)
	STYLES["panel_line" .. i] = s
end
-- black skulls need a light edge to show
local DARK_SKULLS = style(
	0.985,
	PANEL_TOP,
	0,
	0,
	PANEL_EDGE - PANEL_WIDE,
	PARTS.danger.y,
	PARTS.danger.size,
	J.Left,
	false
)
DARK_SKULLS.outlineColor = ByteColor(200, 206, 214, 255)

local function icon(name: string, color: string): string
	return `<color="{color}"><style="Solid"><icon>{name}</></></>`
end
Hud.icon = icon

-- cache tells texts apart that differ only in where they are; it is the text when left out.
local function put(player, id: string, text: string, options, cache: string?)
	local k = tostring(player)
	local mine = sent[k]
	if not mine then
		mine = {}
		sent[k] = mine
	end
	if text == "" then
		if mine[id] then
			mine[id] = nil
			player:RemoveDisplayText(PREFIX .. id)
		end
		return
	end
	cache = cache or text
	-- one that a player's game missed, for example while joining, comes back with the next one
	local last, now = mine[id], os.clock()
	if not last or last.text ~= cache or now - last.at > Tuning.hudSeconds then
		-- the first ones at different times, so that they don't all come back in the same moment
		mine[id] = {
			text = cache,
			at = if last then now else now - math.random() * Tuning.hudSeconds,
		}
		player:DisplayText(PREFIX .. id, text, options or STYLES[id])
	end
end

function Hud.forget(player)
	sent[tostring(player)] = nil
end

-- Takes everything off a player's screen.
function Hud.wipe(player)
	for id in sent[tostring(player)] or {} do
		player:RemoveDisplayText(PREFIX .. id)
	end
	Hud.forget(player)
end

function Hud.clock(seconds: number): string
	local s = math.max(math.ceil(seconds), 0)
	return string.format("%d:%02d", s // 60, s % 60)
end

-- A card for something to buy: its name, how much of it there is, its price, and what it does.
local function card(sign: string, name: string, amount: string, cost: string, detail: string)
	return {
		card = `<size="24">{icon(sign, "#ECEFF1")} {name}</>\n{amount}\n{cost}\n{detail}`,
	}
end

local function price(sign: string, n: number, enough: boolean): string
	return `<size="22">{sign} <color="{if enough then "#76FF03" else "#FF5252"}">{n}</></>`
end

-- A gold circle for each level that was bought, and gray ones for the rest.
local function pips(level: number, most: number): string
	return `<size="9">{string.rep(icon("circle", "#FFB300") .. " ", level)}{string.rep(
		icon("circle", "#5A6068") .. " ",
		most - level
	)}</>`
end

-- What something costs, whose gold pays for it, "Train" or "Personal", and how much of that there is.
local function goldPrice(cost: number?, gold: number, payer: string): string
	return if cost
		then `{price(icon("coins", "#FFB300"), cost, gold >= cost)}\n{payer} gold: {hi(gold)}`
		else "Highest level"
end

function Hud.card(id: string, who: string)
	local u, level, cost = State.UPGRADES[id], State.has(id, who), State.price(id, who)
	local gold = if u.own then State.wallet(who) else State.now().gold
	return card(
		u.icon,
		u.label,
		pips(level, #u.prices),
		goldPrice(cost, gold, if u.own then "Personal" else "Train"),
		if id == "Gun" and cost
			then `{State.gunName(State.gunOf(who))} -> {State.gunName(State.gunOf(who), level + 2)}`
			else if cost
				then (string.gsub(State.detail(id, level + 1), "^%l", string.upper))
				else "Nothing more to buy here"
	)
end

-- The card of a hatch on a wagon.
function Hud.wagonCard(w, part: string)
	local u, level = Train.hatch(w, part)
	local cost = Train.price(w, part)
	return card(
		u.icon,
		u.label,
		pips(level, #u.prices),
		goldPrice(cost, State.now().gold, "Train"),
		if cost then u.detail(level) else "Nothing more to buy here"
	)
end

-- What a wagon has of its own supply, green when that is enough for one more.
local function supply(w, sign: string, need: number): string
	local have = w.load.supply
	return `<size="22">{sign} <color="{if have >= need then "#76FF03" else "#FF5252"}">{have}</>/{Train.supplyMost(
		w
	)}</>`
end

local SIGNS = {
	engine = "train",
	storage = "boxes-stacked",
	turret = "crosshairs",
	magnet = "magnet",
	minigun = "gun",
	converter = "right-left",
	passenger = "crown",
	dj = "music",
}

-- The card of a wagon that loads what the whole train shares: how much of everything there is.
function Hud.loadCard(w, pack)
	local store = Train.store()
	local function has(sign: string, color: string, kind: string): string
		return `{icon(sign, color)} {math.ceil(store[kind])}/{Train.capacity(kind)}`
	end
	local full = store.wood >= Train.capacity("wood") and store.ore >= Train.capacity("ore")
	return card(
		SIGNS[w.kind] or "train",
		Train.NAMES[w.kind],
		`{has("tree", "#C08A55", "wood")}   {has("gem", "#D67E40", "ore")}`,
		`{has("road", "#CFD8DC", "track")}   {has("crosshairs", "#FF5252", "ammo")}   {has(
			"pills",
			"#66BB6A",
			"meds"
		)}`,
		if full
			then "Train is full of wood and ore"
			elseif pack.wood + pack.ore > 0 then "Load your wood and ore"
			else "Bring wood and ore to load the train"
	)
end

-- The card of a bomb wagon: how many bombs are ready, and what using it does now for a player with a
-- pack.
function Hud.bombCard(w, pack, room: number)
	local ready, most = w.load.bombs, Tuning.bombsMost
	return card(
		"bomb",
		"Pipe Bombs",
		`{ready}/{most} ready`,
		supply(w, icon("gem", "#D67E40"), 1),
		if ready > 0 and room == 0
			then "You can't carry more"
			elseif ready > 0 then `Take {hi(1)} pipe bomb. Right click throws it as a decoy`
			elseif pack.ore > 0 then "Load your ore"
			elseif w.load.supply < 1 then "Bring ore to make some"
			else `Makes {hi(1)} from {hi(1)} ore every {hi(Tuning.bombSeconds)} seconds`
	)
end

-- The card of a medicine wagon. room is how much first aid the player can take.
function Hud.medicCard(w, pack, room: number)
	local n, seconds = Tuning.kitWood, Tuning.kitSeconds[w.load.level + 1]
	local ready = w.load.kits
	return card(
		"kit-medical",
		"First Aid",
		`{ready}/{Tuning.kitsMost} ready`,
		supply(w, icon("tree", "#C08A55"), n),
		if ready > 0 and room == 0
			then "You can't carry more"
			elseif ready > 0 then `Take {hi(1)}, and click with it to heal`
			elseif pack.wood > 0 then "Load your wood"
			elseif w.load.supply < n then "Bring wood to make some"
			else `Makes {hi(1)} from {hi(n)} wood every {hi(seconds)} seconds`
	)
end

-- The card of a Tesla wagon.
function Hud.teslaCard(w, pack)
	return card(
		"bolt",
		"Tesla Coil",
		`{hi(Tuning.teslaTargets[w.load.level + 1])} at once`,
		supply(w, icon("gem", "#D67E40"), 1),
		if pack.ore > 0
			then "Load your ore"
			elseif w.load.supply < 1 and (w.load.zaps or 0) < 1 then "Bring ore to make lightning"
			else `Zaps enemies near it. {hi(1)} ore is good for {hi(Tuning.teslaZaps)} zaps`
	)
end

-- The card of a Mint wagon.
function Hud.mintCard(w, pack)
	local need = Tuning.mintTrack[w.load.level + 1]
	return card(
		"coins",
		"Mint",
		`{hi(1)} gold`,
		supply(w, icon("road", "#CFD8DC"), need),
		if pack.track > 0
			then "Load your track"
			else `Turns {hi(need)} track into {hi(Tuning.mintGold)} gold`
	)
end

-- The card of a button of the DJ wagon. about is what Jukebox.about returns.
function Hud.songCard(part: string, about)
	local songs = `{hi(about.songs)} of {about.all} songs`
	if part == "BuySong" then
		return card(
			"circle-up",
			"New Song",
			songs,
			goldPrice(about.price, State.now().gold, "Train"),
			if about.price then `Get {hi(about.after)}` else "You have every song"
		)
	end
	return card(
		"music",
		if about.on then about.name else "Jukebox",
		songs,
		if about.on then "Playing" else "Off",
		if part == "Power"
			then if about.on then "Turn the music off" else "Turn the music on"
			elseif part == "Song" then "Play the next song"
			else "Use the buttons to play music"
	)
end

-- The card of a Brake wagon. wait is how long until it is ready, in seconds.
function Hud.brakeCard(w, wait: number)
	local store, cost = Train.store(), Tuning.brakeCost
	local wood = price(icon("tree", "#C08A55"), cost, store.wood >= cost)
	local ore = price(icon("gem", "#D67E40"), cost, store.ore >= cost)
	return card(
		"hand",
		"Brake",
		if wait > 0 then `Ready in {hi(math.ceil(wait))}` else "Ready",
		`{wood}  {ore}`,
		`Pull it to slow the train for {hi(Tuning.brakeSeconds[w.load.level + 1])} seconds`
	)
end

-- The card of a side of a Converter wagon, which turns take of the other kind into give of this one.
function Hud.tradeCard(w, to: string, take: number, give: number)
	local ore = to == "ore"
	local from = if ore then "wood" else "ore"
	local have = Train.store()[from]
	return card(
		if ore then "gem" else "tree",
		if ore then "Wood to Ore" else "Ore to Wood",
		`{hi(give)} {to}`,
		price(if ore then icon("tree", "#C08A55") else icon("gem", "#D67E40"), take, have >= take),
		`Turns {hi(take)} {from} from the train into {hi(give)} {to}`
	)
end

-- The card of a Compactor wagon: what waits to be pressed.
function Hud.compactCard(w, pack)
	local need = Tuning.compacts[w.load.level + 1]
	local loose = w.load.loose
	return card(
		"compress",
		"Compactor",
		`{hi(need)} into {hi(1)}`,
		`{icon("tree", "#C08A55")} {loose.wood}/{Tuning.compactHolds}   {icon("gem", "#D67E40")} {loose.ore}/{Tuning.compactHolds}`,
		if pack.wood + pack.ore > 0
			then "Load your wood and ore"
			elseif loose.wood < need and loose.ore < need then "Bring wood or ore to press"
			else `Each block has {hi(need)} in it and takes the room of {hi(1)}`
	)
end

-- The card of the side of a Compactor wagon that has the blocks of a kind.
function Hud.blockCard(w, kind: string, room: number)
	local lot = w.load.blocks[kind]
	return card(
		if kind == "ore" then "gem" else "tree",
		if kind == "ore" then "Compacted Ore" else "Compacted Wood",
		`{lot.n}/{Tuning.compactMost} ready`,
		`{hi(lot.has)} {kind}`,
		if lot.n == 0
			then `Load {kind} into the wagon to make some`
			elseif room == 0 then "You can't carry more"
			else "Take them, and load them into the train"
	)
end

-- The card of the seat of a minigun wagon. shots is how many the train's ammo is good for.
function Hud.seatCard(w, shots: number, busy: boolean)
	local ammo = Train.store().ammo
	return card(
		"gun",
		"Minigun",
		if busy then "Taken" else `{hi(shots)} shots`,
		price(icon("crosshairs", "#FF5252"), math.ceil(ammo), shots > 0),
		if shots > 0 then "Sit down to fire the train's ammo" else "The train is out of ammo"
	)
end

-- The card of the gun rack: the gun a player has, and the one that using it gives.
function Hud.gunCard(who: string)
	local kind, level = State.gunOf(who)
	local after = State.nextGun(who)
	return card(
		"gun",
		"Pick Your Gun",
		`{hi(State.gunCount())} unlocked`,
		State.gunName(kind, level),
		if after == kind
			then "Chests and bosses have blueprints for more"
			else `Switch to the {State.gunName(after, State.gunLevel(who, after))}`
	)
end

-- The card of the ammo box. ore is what there is to pay with.
function Hud.ammoCard(ore: number)
	local have, most = Train.store().ammo, Train.capacity("ammo")
	return card(
		"crosshairs",
		"Ammo Box",
		`{math.ceil(have)}/{most}`,
		if math.ceil(have) >= most then "Full" else price(icon("gem", "#D67E40"), 1, ore >= 1),
		`Stock {hi(Train.refill("ammo"))} ammo in train`
	)
end

-- The card of the meds box. wood is what there is to pay with.
function Hud.medsCard(wood: number)
	local have, most = Train.store().meds, Train.capacity("meds")
	return card(
		"pills",
		"Meds",
		`{math.ceil(have)}/{most}`,
		if math.ceil(have) >= most then "Full" else price(icon("tree", "#C08A55"), 1, wood >= 1),
		`Stock {hi(Train.refill("meds"))} meds in train`
	)
end

-- The card of a crafter wagon: what track is made of, how much is ready, and what using it does
-- now for a player with a pack. room is how much track that player can take, for the part that only
-- gives track.
function Hud.trackCard(pack, room: number?)
	local store = Train.store()
	local cost = State.trackCost()
	local wood = price(icon("tree", "#C08A55"), cost, pack.wood + store.wood >= cost)
	local ore = price(icon("gem", "#D67E40"), cost, pack.ore + store.ore >= cost)
	return card(
		"road",
		"Track",
		`{store.track}/{Train.capacity("track")} ready`,
		`{wood}  {ore}`,
		if room == 0 and store.track > 0
			then "You can't carry more"
			elseif room and store.track > 0 then `Take {hi(math.min(room, store.track))} track`
			elseif not room and pack.wood + pack.ore > 0 then "Load your wood and ore"
			elseif store.track > 0 then `Take {hi(store.track)} track`
			else `Makes {hi(1)} track every {hi(string.format("%.2g", State.craftSeconds()))} seconds`
	)
end

-- What the clock counts down to for a view of the run, after its icon, and the time.
local function clockText(v): (string, string, string)
	if v.state == "over" then
		return icon("flag-checkered", "#FFB300"), "New run in", Hud.clock(v.restartIn)
	elseif v.state == "ready" then
		return icon("train", "#FFEE58"), "Train leaves in", Hud.clock(v.departIn)
	elseif v.stop and v.stop.on then
		return icon("hand", "#FFEE58"), "Train goes on in", Hud.clock(v.stop.left)
	end
	local color = if v.runsOutIn < Tuning.alarmSeconds
		then "#FF5252"
		elseif v.runsOutIn < Tuning.warnSeconds then "#FFEE58"
		else "#76FF03"
	return icon("train", color), "Track runs out in", `<color="{color}">{Hud.clock(v.runsOutIn)}</>`
end

-- The skulls' color is how tough the enemies are, and their count is how many are around.
local DANGER = { "#FFFFFF", "#FFEE58", "#FF9800", "#FF3B30", "#A23BE0", "#000000" }
local MOST_SKULLS = 6

-- One part of the panel: its icons, its names, and what is on its right.
local function drawPart(player, id: string, icons: string, names: string, right: string)
	put(player, id .. "_icon", icons)
	put(player, id, names)
	put(player, id .. "_right", right)
end

local STORE = {
	{ kind = "wood", name = "Wood", icon = "tree", color = "#C08A55" },
	{ kind = "ore", name = "Ore", icon = "gem", color = "#D67E40" },
	{ kind = "track", name = "Track", icon = "road", color = "#ECEFF1" },
	{ kind = "ammo", name = "Ammo", icon = "crosshairs", color = "#FF5252", warns = true },
	{ kind = "meds", name = "Meds", icon = "pills", color = "#66BB6A", warns = true },
}

local function drawPanel(player, v)
	put(player, "panel", ".")
	put(player, "panel_line1", ".")
	put(player, "panel_line2", ".")
	drawPart(player, "clock", clockText(v))

	local level = State.level() + 1
	local color = DANGER[math.min(level, #DANGER)]
	local skulls = string.rep(icon("skull", color) .. " ", math.clamp(1 + v.threat, 1, MOST_SKULLS))
	put(player, "danger", skulls, if color == DANGER[#DANGER] then DARK_SKULLS else nil)
	put(player, "danger_right", `Level {level}`)

	local coins = icon("coins", "#FFB300")
	-- they are all canyons
	local land = string.gsub(v.biome or "", " Canyon$", "")
	drawPart(
		player,
		"route",
		`{icon("route", "#4FC3F7")}\n{coins}\n{coins}`,
		`{v.distance} tracks\nTrain gold\nPersonal gold`,
		`{land}\n{State.now().gold}\n{State.wallet(tostring(player))}`
	)

	put(player, "head", '<color="#B0BEC5">On the train</>')
	local store = Train.store()
	local icons, names, counts = {}, {}, {}
	for _, item in STORE do
		local n = math.ceil(store[item.kind])
		local out = if item.warns and n <= 0
			then " " .. icon("triangle-exclamation", "#FFEE58")
			else ""
		table.insert(icons, icon(item.icon, item.color))
		table.insert(names, item.name .. out)
		table.insert(counts, `{n}/{Train.capacity(item.kind)}`)
	end
	drawPart(
		player,
		"store",
		table.concat(icons, "\n"),
		table.concat(names, "\n"),
		table.concat(counts, "\n")
	)
end

-- What a player carries and which tool they have, as a row of icons above the hotbar and the
-- ammo, with the numbers below them.
local PACK = {
	{ id = "track", icon = "road", color = "#ECEFF1" },
	{ id = "ore", icon = "gem", color = "#D67E40" },
	{ id = "wood", icon = "tree", color = "#C08A55" },
	{ id = "hand", icon = "hand", color = "#9E9E9E" },
}
-- the tool a player has: its picture, and a name short enough for the square
local TOOLS = { axe = "\u{1FA93}\nAxe", pickaxe = "\u{26CF}\nPick" }
local BOTH = "\u{1FA93}\u{26CF}\nBoth"
for i, item in PACK do
	local x, y = 53 - i * 98, -235
	STYLES["square_" .. item.id] = box(0.975, x, y, 44, 44)
	STYLES["pack_" .. item.id] = style(0.985, 0.975, 0.5, 0.5, x, y, 19, J.Center, false)
end

local function drawPack(player, character)
	local p = character and character.alive and Carry.of(character)
	local most = if p then State.carryLimit(State.who(character)) else 0
	for _, item in PACK do
		local text = ""
		if p and item.id == "hand" then
			text = if p.both then BOTH else TOOLS[p.tool] or `{icon(item.icon, item.color)}\nNone`
		elseif p then
			text = `{icon(item.icon, item.color)}\n{Carry.stack(character, item.id)}/{most}`
		end
		put(player, "square_" .. item.id, if text == "" then "" else ".")
		put(player, "pack_" .. item.id, text)
	end
	local held = p and character.heldItem and character.heldItem.type
	local holdsTrack = held and Assets.spearKind(held) == "track"
	put(
		player,
		"tool",
		if not p
			then ""
			elseif
				p.crate
			then `Carrying: {Assets.LABELS["crate_" .. p.crate]}. Click a wagon to add it, right click to set it down`
			elseif holdsTrack then "Aim where the track should go, and click to lay it"
			elseif p.track > 0 then "Pick the track in your hotbar to place it"
			else ""
	)
end

-- A bar at the top middle of the screen for each boss, up to BARS of them, with its name above it.
local BARS, BAR_WIDE, BAR_HIGH, BAR_TOP = 3, 260, 9, 0.07

local function bar(x: number, y: number, half: number, z: number, color, high: number?)
	local s = box(0.02, x, y, half, high or BAR_HIGH)
	s.anchor = Vector2(0.5, BAR_TOP)
	s.zOrder = z
	pcall(function()
		s.backgroundColor = color
		s.backgroundCornerRadius = 4
	end)
	return s
end

for i = 1, BARS do
	local y = 12 + (i - 1) * 62
	STYLES["boss_name" .. i] = style(0.5, BAR_TOP, 0.5, 0.5, 0, y, 20, J.Center, false)
	STYLES["boss_back" .. i] = bar(0, y + 28, BAR_WIDE + 3, 4, ByteColor(12, 14, 18, 210))
end

-- The smaller bar of the big enemy that a player fights, below those of the bosses.
local MINI_WIDE, MINI_HIGH = 130, 6
local minis = {}

local function drawTarget(player, target, bosses: number)
	local left = if target then math.clamp(target.left, 0, 1) else 0
	local y = 12 + math.min(bosses, BARS) * 62
	local mini = minis[y]
	if not mini then
		mini = {
			name = style(0.5, BAR_TOP, 0.5, 0.5, 0, y, 15, J.Center, false),
			back = bar(0, y + 22, MINI_WIDE + 2, 4, ByteColor(12, 14, 18, 210), MINI_HIGH),
		}
		minis[y] = mini
	end
	local name = if target then target.name else ""
	put(player, "mini_name", name, mini.name, name .. y)
	put(player, "mini_back", if target then "." else "", mini.back, tostring(y))
	local half = math.round(MINI_WIDE * left)
	put(
		player,
		"mini_left",
		if half > 0 then "." else "",
		if half > 0
			then bar(half - MINI_WIDE, y + 22, half, 5, ByteColor(240, 140, 40, 255), MINI_HIGH)
			else nil,
		`{half} {y}`
	)
end

local function drawBosses(player, bosses)
	for i = 1, BARS do
		local boss = bosses[i]
		local left = if boss then math.clamp(boss.left, 0, 1) else 0
		put(player, "boss_name" .. i, if boss then `{icon("skull", "#FF5252")} {boss.name}` else "")
		put(player, "boss_back" .. i, if boss then "." else "")
		local half = math.round(BAR_WIDE * left)
		put(
			player,
			"boss_left" .. i,
			if half > 0 then "." else "",
			if half > 0
				then bar(half - BAR_WIDE, 40 + (i - 1) * 62, half, 5, ByteColor(214, 48, 49, 255))
				else nil,
			tostring(half)
		)
	end
end

local function voteText(vote): string
	if not vote then
		return ""
	end
	local options = {}
	for i, o in vote.options do
		options[i] = `{icon(o.icon, "#ECEFF1")} {o.name} {hi(o.votes)}`
	end
	return `Vote for a new wagon with the purple potion in your hotbar: {hi(Hud.clock(vote.left))}\n{table.concat(
		options,
		"     "
	)}`
end

-- The train stop that is on or comes soon: { on, left, seconds, votes, needed }.
local function stopText(stop): string
	if not stop then
		return ""
	elseif not stop.on then
		return `{icon("hand", "#FFEE58")} Train stop in {hi(Hud.clock(stop.left))}. Get ready to upgrade!`
	end
	return `{icon("hand", "#FFEE58")} Train stop: {hi(Hud.clock(stop.left))}. Get your upgrades!\nSkip it with the green potion in your hotbar: {hi(
		stop.votes
	)} of {hi(stop.needed)} votes`
end

-- The card of the wagon that a player with the potion looks at. about is what the shop says about it.
function Hud.shopCard(about)
	local votes = about.votes
	return card(
		about.icon,
		about.name,
		if votes then `{hi(votes)} {if votes == 1 then "vote" else "votes"}` else about.at,
		if votes then about.at else goldPrice(about.price, State.now().gold, "Train"),
		`{about.detail}\n{Text.CLICK} Next one   {if about.mine
			then "You voted for this one"
			elseif votes then `{Text.RIGHT_CLICK} Vote for this one`
			else `{Text.RIGHT_CLICK} Start a vote for this one`}`
	)
end

-- Draws everything for one player. v is run.luau's view of the run, and hint is what using
-- or clicking would do now: a line of text, or a card. tip is a longer text for the bottom.
function Hud.draw(player, character, v, hint: any, tip: string)
	if v.state == "travel" then
		return put(player, "travel", `{icon("route", "#4FC3F7")} On the way to the train`)
	end
	put(player, "travel", "")
	drawPanel(player, v)
	drawPack(player, character)
	local vote, stop = voteText(v.vote), stopText(v.stop)
	put(player, "vote", stop .. (if stop ~= "" and vote ~= "" then "\n" else "") .. vote)
	local bosses = if v.state == "over" then {} else v.bosses or {}
	drawBosses(player, bosses)
	drawTarget(
		player,
		if v.state == "over" or not character then nil else v.target(character),
		#bosses
	)
	local card = type(hint) == "table" and hint.card
	put(player, "card", card or "")
	put(player, "hint", if card then "" else hint or "")
	put(player, "tip", tip)
	put(player, "big", if v.state == "over" then v.summary else "")
end

function Hud.toast(player, text: string, seconds: number?)
	local s = STYLES.toast
	s.lifetime = seconds or 3
	player:DisplayText(PREFIX .. "toast", text, s)
end

return Hud
