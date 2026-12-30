--!nonstrict
-- The wagons that do something by themselves or at the pull of a lever: the turret, the Tesla coil, the
-- brake, the converter, and the mint.

local Tuning = require("./tuning")
local Assets = require("./assets")
local State = require("./state")
local Train = require("./train")
local hi = require("./text").hi
local Mobs = require("./mobs")
local Giants = require("./giants")

local Works = {}

-- where the turret turns, how high its gun is, and how far out it ends
local PIVOT, GUN, MUZZLE = Vector3(-5, 0, 70), 12, 108
-- where the lightning comes from
local COIL = Vector3(32, 0, 138)

local function living(mob): boolean
	return mob ~= nil and mob.bot ~= nil and mob.bot.alive and not mob.dead
end

-- The angle closest to one a bearing is at that points the same way as another, in degrees.
function Works.turn(from: number, to: number): number
	return from + (to - from + 180) % 360 - 180
end

-- Turns the turret of a wagon to a point. Returns whether it points there.
local function aim(w, at: Vector3): boolean
	local bearing = w.bearing
	if not bearing then
		return true
	end
	local q = w.grid.transform:InverseTransformPos(at) - PIVOT
	-- a bearing turns the other way than a yaw
	w.turned = Works.turn(w.turned or 0, -math.deg(math.atan2(q.y, q.x)))
	bearing.targetAngle = w.turned
	return math.abs(Works.turn(0, bearing.currentAngle - w.turned)) < Tuning.turretAim
end

-- Aims and fires the turrets. Call it a few times a second.
function Works.turrets(now: number)
	for _, w in Train.wagons() do
		if w.kind ~= "turret" or w.coming or not w.grid.alive then
			continue
		end
		local far = Tuning.turretTiles * Tuning.tileUnits
		local mob = Mobs.nearest(w.grid.position, far)
		mob = if living(mob) then mob else nil
		local at = if mob then mob.bot.position else Giants.near(w.grid.position, far)
		if not at then
			w.prey = nil
			continue
		elseif w.prey ~= (mob or "giant") then
			w.prey, w.preyAt = mob or "giant", now
		end
		local ready = aim(w, at) or now - w.preyAt > Tuning.turretAimSeconds
		if ready and now > (w.fireAt or 0) then
			w.fireAt = now + Tuning.turretSeconds
			local pivot = w.grid.transform:TransformPos(PIVOT + Vector3(0, 0, GUN))
			local flat = Vector3(at.x - pivot.x, at.y - pivot.y, 0)
			local muzzle = pivot + (if flat:Len() > 1 then flat:Normalized() else flat) * MUZZLE
			Explosion.Spawn(Assets.flash, muzzle, nil, nil, 0.35, 0)
			local way = at - muzzle
			if flat:Len() > MUZZLE + 40 then
				Projectile.Spawn(Assets.shell, muzzle, way:Normalized() * 6000)
			end
			local power = Tuning.turretPower[w.load.level + 1]
			local amount = Tuning.turretDamage * power * (1 + 0.15 * State.level())
			if mob then
				Mobs.hurt(mob, amount)
			else
				Giants.hurt(amount, at)
			end
		end
	end
end

-- Zaps the enemies around the Tesla wagons. Call it a few times a second.
function Works.tesla(now: number)
	for _, w in Train.wagons() do
		local load = w.load
		if w.kind ~= "tesla" or w.coming or not w.grid.alive or now < (w.zapAt or 0) then
			continue
		end
		local coil = w.grid.transform:TransformPos(COIL)
		local close = {}
		for _, mob in Mobs.all() do
			if living(mob) and mob.bot.position:Dist(coil) < Tuning.teslaUnits then
				table.insert(close, { mob = mob, d = mob.bot.position:Dist(coil) })
			end
		end
		if #close == 0 then
			continue
		elseif (load.zaps or 0) < 1 then
			if load.supply < 1 then
				continue
			end
			load.supply -= 1
			load.zaps = Tuning.teslaZaps
		end
		w.zapAt = now + Tuning.teslaSeconds
		table.sort(close, function(a, b)
			return a.d < b.d
		end)
		for i = 1, math.min(Tuning.teslaTargets[load.level + 1], #close) do
			if load.zaps < 1 then
				break
			end
			load.zaps -= 1
			local at = close[i].mob.bot.position
			-- a row of flashes from the coil to the enemy
			for step = 1, 4 do
				Explosion.Spawn(
					Assets.zap,
					coil + (at - coil) * (step / 4),
					nil,
					nil,
					if step == 4 then 0.8 else 0.35,
					0
				)
			end
			Mobs.stun(
				close[i].mob,
				Tuning.teslaDamage * (1 + 0.15 * State.level()),
				Tuning.teslaStunSeconds
			)
		end
	end
end

-- How long until the brake of a wagon is ready, in seconds.
function Works.brakeWait(w): number
	return math.max((w.load.brakeAt or 0) - os.clock(), 0)
end

-- Pulls the brake of a wagon, which takes some of the train's wood and ore. Returns how long it slows the
-- train, or nil and the reason when it can't.
function Works.brake(w): (number?, string?)
	local store, cost = Train.store(), Tuning.brakeCost
	if Works.brakeWait(w) > 0 then
		return nil, `The brake is ready in {hi(math.ceil(Works.brakeWait(w)))} seconds`
	elseif store.wood < cost or store.ore < cost then
		return nil, `The brake takes {hi(cost)} wood and {hi(cost)} ore from the train`
	end
	store.wood -= cost
	store.ore -= cost
	local seconds = Tuning.brakeSeconds[w.load.level + 1]
	w.load.slowUntil = os.clock() + seconds
	w.load.brakeAt = w.load.slowUntil + Tuning.brakeReadySeconds
	return seconds
end

-- How much longer a brake slows the train, in seconds.
local function slowed(): number
	local ends = 0
	for _, w in Train.wagons() do
		if w.kind == "brake" and not w.coming then
			ends = math.max(ends, w.load.slowUntil or 0)
		end
	end
	return math.max(ends - os.clock(), 0)
end

-- The share of its speed that the train goes at.
function Works.pace(): number
	return if slowed() > 0 then Tuning.brakeShare else 1
end

-- How many seconds the train takes for so many studs when it goes on after a wait, with its brakes.
function Works.secondsFor(studs: number, wait: number): number
	local seconds, slow = State.secondsFor(math.max(studs, 0)), math.max(slowed() - wait, 0)
	local share = Tuning.brakeShare
	-- slow * share is what it gets done of that while the brake is on
	return wait + if seconds < slow * share then seconds / share else seconds + slow * (1 - share)
end

-- What the converter of a wagon takes and gives.
function Works.trade(w): (number, number)
	local trade = Tuning.converts[w.load.level + 1]
	return trade[1], trade[2]
end

-- Turns some of the train's wood into ore, or the other way around. Returns false and the reason when it
-- can't.
function Works.convert(w, to: string): (boolean, string?)
	local store, from = Train.store(), if to == "ore" then "wood" else "ore"
	local take, give = Works.trade(w)
	if store[from] < take then
		return false, `That takes {take} {from}, and the train has {math.floor(store[from])}`
	elseif store[to] + give > Train.capacity(to) then
		return false, `Train is full of {to}`
	end
	store[from] -= take
	store[to] += give
	return true
end

-- Makes gold from the track in the Mint wagons for dt seconds. Returns how much.
function Works.mint(dt: number): number
	local made = 0
	for _, w in Train.wagons() do
		local need = Tuning.mintTrack[w.load.level + 1]
		if w.kind ~= "mint" or w.coming then
			continue
		elseif w.load.supply < need then
			w.making = 0
			continue
		end
		w.making = (w.making or 0) + dt / Tuning.mintSeconds
		if w.making >= 1 then
			w.making = 0
			w.load.supply -= need
			made += Tuning.mintGold
			State.earn(Tuning.mintGold)
			if w.grid.alive then
				Assets.sound("bell", w.grid.position, 0.8, 1.3)
			end
		end
	end
	return made
end

return Works
