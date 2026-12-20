--!strict

local RateLimit = assert(Content.Component.Get("rate_limit_gate:rate_limit"))

-- How many tries a key has, as of `at` (Game.uptime). A key with no bucket
-- has all Burst tries, so a full bucket can be forgotten.
type Bucket = { tries: number, at: number }

type GateState = {
	buckets: { [string]: Bucket },
	count: number,
	-- forget full buckets once there are more than this many
	sweepAbove: number,
}

local SWEEP_MIN = 256

-- per gate; weak, so a removed gate's buckets go with it
local gates: { [any]: GateState } = setmetatable({}, { __mode = "k" }) :: any

local function stateOf(gate: any): GateState
	local state = gates[gate]
	if not state then
		state = { buckets = {}, count = 0, sweepAbove = SWEEP_MIN }
		gates[gate] = state
	end
	return state
end

-- integer fields read as integers, which math won't take
local function num(value: any): number
	return if typeof(value) == "integer" then integer.tonumber(value) else value
end

-- Tries per second the gate refills at.
local function rateOf(gate: any): number
	return math.max(0, num(gate.refillAmount)) / math.max(0.01, num(gate.refillInterval))
end

local function triesNow(bucket: Bucket?, burst: number, rate: number, now: number): number
	if not bucket then
		return burst
	end
	return math.min(burst, bucket.tries + (now - bucket.at) * rate)
end

local function sweep(state: GateState, burst: number, rate: number, now: number)
	for key, bucket in state.buckets do
		if triesNow(bucket, burst, rate, now) >= burst then
			state.buckets[key] = nil
			state.count -= 1
		end
	end
	state.sweepAbove = math.max(SWEEP_MIN, state.count * 2)
end

local function store(state: GateState, key: string, tries: number, burst: number, now: number)
	local had = state.buckets[key] ~= nil
	if tries >= burst then
		if had then
			state.buckets[key] = nil
			state.count -= 1
		end
		return
	end
	state.buckets[key] = { tries = tries, at = now }
	if not had then
		state.count += 1
	end
end

local function show(gate: any, tries: number, cost: number, rate: number)
	gate.TriesLeft = integer.create(math.floor(tries / cost))
	gate.RetryAfter = if tries >= cost then 0 elseif rate <= 0 then -1 else (cost - tries) / rate
end

RateLimit.Execute:Intercept(function(ev)
	local gate: any = ev.component
	if not gate.exec and not gate.reset and not gate.ResetAll then
		return
	end

	local now = Game.uptime
	local state = stateOf(gate)
	local burst = math.max(1, num(gate.burst))
	local cost = math.max(1, num(gate.cost))
	local rate = rateOf(gate)
	local key: string = gate.key

	-- resets come first, so an Exec in the same pulse spends from full
	if gate.ResetAll then
		state.buckets = {}
		state.count = 0
		state.sweepAbove = SWEEP_MIN
	end
	local tries = if gate.reset then burst else triesNow(state.buckets[key], burst, rate, now)
	if gate.exec then
		local blocked = tries < cost
		if not blocked then
			tries -= cost
		end
		gate.bBlocked = blocked
		if blocked then
			gate.Fail = true
		else
			gate.Pass = true
		end
		gate.ExecOut = true
	end
	store(state, key, tries, burst, now)
	if state.count > state.sweepAbove then
		sweep(state, burst, rate, now)
	end

	show(gate, tries, cost, rate)
end)

-- Tries Left for the current key before any Exec, and after Burst, Cost or
-- Key changes, instead of the field's default
local function refresh(gate: any)
	local burst = math.max(1, num(gate.burst))
	local cost = math.max(1, num(gate.cost))
	local rate = rateOf(gate)
	show(gate, triesNow(stateOf(gate).buckets[gate.key], burst, rate, Game.uptime), cost, rate)
end

RateLimit.Attached:Observe(function(ev)
	refresh(ev.component)
end)

for _, field in { "burst", "cost", "key", "refillAmount", "refillInterval" } do
	RateLimit.Changed:Where({ field = field }):Observe(function(ev)
		refresh(ev.component)
	end)
end
