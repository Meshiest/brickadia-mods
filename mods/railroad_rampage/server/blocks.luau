--!strict
-- Compacted wood and ore. A block has many in it and takes the room of one, on the train and in a pack.
-- Whoever holds blocks counts all that is in them as its own, and a lot keeps how many blocks that is.
-- What is loose is used first, and then the blocks come open one after another.

local Blocks = {}

-- n blocks with has in them
export type Lot = { n: number, has: number }

function Blocks.new(): { [string]: Lot }
	return { wood = { n = 0, has = 0 }, ore = { n = 0, has = 0 } }
end

-- Opens as many blocks as it takes when only total is left of what they had. Returns the lot.
function Blocks.open(lot: Lot, total: number): Lot
	if total < lot.has then
		lot.n = if total > 0 then math.ceil(lot.n * total / lot.has) else 0
		lot.has = math.max(total, 0)
	end
	return lot
end

-- How much less room the blocks of a holder with total of a kind take than what is in them.
function Blocks.saved(lots: { [string]: Lot }?, kind: string, total: number): number
	local lot = lots and lots[kind]
	if not lot then
		return 0
	end
	Blocks.open(lot, total)
	return math.max(lot.has - lot.n, 0)
end

-- Takes up to n blocks out of a lot. Returns how many, and what is in them.
function Blocks.take(lot: Lot, n: number): (number, number)
	local got = math.clamp(n, 0, lot.n)
	local has = if got == lot.n then lot.has else lot.has * got // math.max(lot.n, 1)
	lot.n -= got
	lot.has -= has
	return got, has
end

function Blocks.add(lot: Lot, n: number, has: number)
	lot.n += n
	lot.has += has
end

return Blocks
