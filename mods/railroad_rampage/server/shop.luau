--!nonstrict
-- New wagons for the train's gold. While the train can pay for one, every player has a potion that shows
-- three of them, one at a time. The first player to pick one pays and starts a vote, everyone can pick
-- until it ends, and the wagon with the most votes joins the end of the train. Each one costs more
-- than the last.

local Helpers = require("@lib_helpers/server/api")
local Tuning = require("./tuning")
local Assets = require("./assets")
local State = require("./state")
local Tips = require("./tips")
local Train = require("./train")
local Text = require("./text")
local hi = Text.hi

local Shop = {}

local OFFERS = 3

-- What there is to buy: its picture, and what it does.
Shop.WAGONS = {
	storage = { icon = "boxes-stacked", detail = "Room for more wood and ore" },
	crafter = {
		icon = "road",
		detail = "Makes track faster, and holds more of it",
	},
	turret = { icon = "crosshairs", detail = "Shoots enemies near it" },
	bomb = { icon = "bomb", detail = "Makes pipe bombs from ore" },
	magnet = { icon = "magnet", detail = "Attracts nearby resources" },
	medic = { icon = "kit-medical", detail = "Makes first aid from wood" },
	tesla = { icon = "bolt", detail = "Zaps the enemies near it, and needs ore" },
	brake = { icon = "hand", detail = "Slows the train down for a moment" },
	mint = { icon = "coins", detail = "Turns 20 track into 3 gold" },
	converter = { icon = "right-left", detail = "Turns wood into ore, and ore into wood" },
	compactor = { icon = "compress", detail = "Presses 5 wood or ore into 1 block" },
	passenger = { icon = "crown", detail = "Has 12 comfy seats, and does nothing else" },
	dj = { icon = "music", detail = "A jukebox with a dance floor. Buy more songs for it" },
	minigun = {
		icon = "gun",
		detail = "Has a seat with a minigun that fires the train's ammo",
	},
}
-- the ones that are only for fun. At most one of them is in a vote.
local FUN = { passenger = true, dj = true }
-- the ones that a train needs only one of. They aren't in a vote while it has one.
local ONE = { mint = true, dj = true, magnet = true }
local KINDS = {
	"storage",
	"crafter",
	"turret",
	"bomb",
	"magnet",
	"medic",
	"minigun",
	"tesla",
	"brake",
	"converter",
	"mint",
	"compactor",
	"passenger",
	"dj",
}

-- voters(), who can vote, rng, say(text), tell(character, text), chat(text), drop(kind), which sets a wagon down by the train
local hooks = {}
-- the kinds on offer, how many wagons were bought, and the vote that is on, if any:
-- { untilTime, paid, by = { who = 1 to OFFERS } }
local offer, bought, vote = {}, 0, nil
-- by player: which offer they look at
local looks = {}

-- What the nth wagon to be bought costs.
function Shop.priceOf(n: number): number
	local prices = Tuning.wagonPrices
	return prices[n] or prices[#prices] + (n - #prices) * Tuning.wagonPriceMore
end

function Shop.price(): number
	return Shop.priceOf(bought + 1)
end

-- How many votes each offer has.
function Shop.count(by: { [string]: number }): { number }
	local votes = table.create(OFFERS, 0)
	for _, i in by do
		votes[i] += 1
	end
	return votes
end

-- The offer with the most votes. roll, from 0 to 1, picks between equal ones.
function Shop.winner(votes: { number }, roll: number): number
	local best, most = {}, -1
	for i, n in votes do
		if n > most then
			best, most = { i }, n
		elseif n == most then
			table.insert(best, i)
		end
	end
	return best[math.min(math.floor(roll * #best) + 1, #best)]
end

-- The kinds for a new vote, all different. has is what the train already has, by kind.
function Shop.deal(rng, has: { [string]: boolean }): { string }
	local left, dealt = {}, {}
	for _, kind in KINDS do
		if not (ONE[kind] and has[kind]) then
			table.insert(left, kind)
		end
	end
	for i = 1, OFFERS do
		local kind = table.remove(left, rng:int(1, #left))
		dealt[i] = kind
		for j = if FUN[kind] then #left else 0, 1, -1 do
			if FUN[left[j]] then
				table.remove(left, j)
			end
		end
	end
	return dealt
end

local function owned(): { [string]: boolean }
	local has = {}
	for _, w in Train.wagons() do
		has[w.kind] = true
	end
	return has
end

local function newOffer()
	offer = Shop.deal(hooks.rng, owned())
end

-- Deals again when the train got one of the offers in another way, and needs no second one.
local function checkOffer()
	local has = owned()
	for _, kind in offer do
		if ONE[kind] and has[kind] then
			newOffer()
			break
		end
	end
end

function Shop.handlers(h)
	hooks = h
end

-- Starts over, for a new run.
function Shop.reset()
	bought, vote, looks = 0, nil, {}
	newOffer()
end

local function finish()
	local kind = offer[Shop.winner(Shop.count(vote.by), hooks.rng:next())]
	vote = nil
	bought += 1
	local wagons = Train.wagons()
	local name = Train.NAMES[kind]
	if Train.insert(kind, wagons[#wagons]) then
		hooks.say(`The vote has concluded. The {hi(name)} joins the train`)
	else
		hooks.drop(kind)
		hooks.say(`The vote has concluded. The {hi(name)} waits beside the train`)
	end
	hooks.chat(`The next wagon was selected: {Text.bold(name)}`)
	newOffer()
end

-- Whether there is something to vote on: a vote is on, or the train can pay for a wagon.
function Shop.open(): boolean
	if not vote then
		checkOffer()
	end
	return vote ~= nil or (#Train.wagons() < Tuning.maxWagons and State.now().gold >= Shop.price())
end

-- Shows a player the next wagon on offer.
function Shop.turn(character)
	local who = State.who(character)
	looks[who] = (looks[who] or 1) % OFFERS + 1
	Assets.soundFor(character, "place", 0.6, 1.4)
end

-- Votes for the wagon that a player looks at, and starts the vote when none is on.
function Shop.pick(character)
	local who = State.who(character)
	local i = looks[who] or 1
	if not vote then
		local price, why = Shop.price(), nil
		if #Train.wagons() >= Tuning.maxWagons then
			why = "The train is full"
		elseif not State.pay(price) then
			Tips.gold(who)
			why = `A new wagon costs {hi(price)} gold, and the train has {hi(State.now().gold)}`
		end
		if why then
			Assets.soundFor(character, "refuse", 0.7)
			hooks.tell(character, why)
			return
		end
		vote = { untilTime = os.clock() + Tuning.voteSeconds, by = {} }
		if State.crew() > 1 then
			local name = character.player and character.player.displayName
			hooks.chat(
				`{Text.bold(hi(Helpers.escapeMarkup(name or "Someone")))} started a vote for a new wagon. `
					.. "Hold the purple potion in your hotbar to pick one"
			)
		end
	end
	vote.by[who] = i
	Assets.soundFor(character, "pickup")
	local n, all = 0, hooks.voters()
	for _, voter in all do
		n += if vote.by[voter] then 1 else 0
	end
	-- those who are down can vote soon, and those who ride along vote too
	if n >= math.max(State.playing(), #all) then
		finish()
	end
end

-- Ends the vote when its time is up. Call it a few times a second.
function Shop.step(now: number)
	if vote and now > vote.untilTime then
		finish()
	end
end

-- The vote that is on, for the screen: { left, options = { { icon, name, votes } } }, or nil.
function Shop.view()
	if not vote then
		return nil
	end
	local votes, options = Shop.count(vote.by), {}
	for i, kind in offer do
		options[i] = { icon = Shop.WAGONS[kind].icon, name = Train.NAMES[kind], votes = votes[i] }
	end
	return { left = vote.untilTime - os.clock(), options = options }
end

-- What the wagon is that a player looks at, for its card: { icon, name, detail, price, at, votes,
-- mine }. votes is nil without a vote.
function Shop.about(character)
	local who = State.who(character)
	local i = looks[who] or 1
	local w = Shop.WAGONS[offer[i]]
	return {
		icon = w.icon,
		name = Train.NAMES[offer[i]],
		detail = w.detail,
		price = Shop.price(),
		at = `{i} of {OFFERS}`,
		votes = vote and Shop.count(vote.by)[i],
		mine = vote ~= nil and vote.by[who] == i,
	}
end

return Shop
