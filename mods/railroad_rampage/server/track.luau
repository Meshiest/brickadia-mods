--!nonstrict
-- The line of track: rail mounts joined in order. The end of the line is a point with a
-- heading, and each piece goes on from there, straight or in a bend. The line follows the
-- ground as far as rails can climb: it digs itself into rises and stands on posts over dips.
-- The train rides a hidden rail in the middle; the two players see lie beside it.
-- Lengths are studs from the start of the line, and turns are degrees, right above 0.

local Tuning = require("./tuning")
local Assets = require("./assets")
local Map = require("./map")
local Ground = require("./ground")
local Curve = require("./curve")

local Track = {}

local T = Tuning.tileUnits
local PIECE = Tuning.pieceUnits
local CLIMB = Tuning.slopeUnits * PIECE / T
local LAND = Enum.TraceTarget.WorldStatic
-- how close to the next piece someone has to look to lay it
local AIMED = 80
local MOUNT_UP = 16
-- the rails players see: how far they lie from the middle, and how high
local GAUGE, RAIL_UP = 34, 5
-- how high the sleepers lie
local SLEEPER_UP = -4
-- how far a wagon's origin sits above the ground
local WAGON_UP = 4
-- half the width the train needs
local TRAIN = 45
-- how far from the rails the ground is evened out
local BED = 105
-- how far from the middle the gravel reaches
local GRAVEL = 66
local RM = Component.RailMount
local WOOD = ByteColor(146, 108, 74, 255)
local STEEL = ByteColor(150, 156, 164, 255)
local MARKS = { blood = ByteColor(112, 10, 12, 255), soot = ByteColor(20, 17, 17, 255) }
local READY, BLOCKED = ByteColor(60, 255, 90, 255), ByteColor(255, 36, 36, 255)

local pieces, last, post
local onPost, onGhost = nil, nil
-- the piece that would be laid next: { turn, why, gap, bricks, pad, rails, color, up }
local ghost
-- pieces that are gone, and those of them whose ground waits to fall in
local trimmed, falling = 0, {}

local function delete(bricks)
	for _, b in bricks or {} do
		if b.alive then
			b:Delete()
		end
	end
end

-- A point across the line from one with a heading: side is units to the right.
local function across(x: number, y: number, yaw: number, side: number): (number, number)
	local a = math.rad(yaw)
	return x - math.sin(a) * side, y + math.cos(a) * side
end

-- The quarter turns of a rail mount's brick for a heading, and the angle of its rail for the rest.
local function facing(yaw: number, pitch: number?): (number, any)
	local quarter = math.round(yaw / 90)
	return quarter % 4 + 1, Rotator(pitch or 0, yaw - quarter * 90, 0)
end

-- A rail mount turned to any heading.
local function mountAt(asset, x: number, y: number, z: number, yaw: number, color, hidden, pitch)
	local d, angle = facing(yaw, pitch)
	local b = Assets.brick(asset, x, y, z, d, nil, color, hidden)
	local m = b and RM:Get(b)
	if m then
		m.railAngle = angle
		m.detectionRange = 0
	end
	return m
end

-- The two rails players see, at the end of a piece. They take their color and material from there.
local function railsAt(at, up: number, color)
	local out = {}
	for i, side in { -GAUGE, GAUGE } do
		local x, y = across(at.x, at.y, at.yaw, side)
		out[i] = mountAt("B_RailMount", x, y, at.z + RAIL_UP + up, at.yaw, color, false, at.pitch)
	end
	for _, rail in out do
		rail.brick.material = Enum.BrickMaterial.Metal
	end
	return out
end

local function joinRails(rails, before)
	for i = 1, 2 do
		if rails[i] and before[i] and rails[i].brick.alive and before[i].brick.alive then
			rails[i]:Connect(RM.back, before[i], RM.front)
		end
	end
end

-- the name shown above the preview: { brick, name, at }
local sign

local function clearSign()
	if sign then
		delete({ sign.brick })
		sign = nil
	end
end

local function clearGhost()
	if ghost then
		delete(ghost.bricks)
		ghost = nil
	end
end

local function removePost()
	clearGhost()
	clearSign()
	if post then
		post:Delete()
		post = nil
	end
end

-- Where the flag can stand: how far to the side of the last piece's end, and how far back.
local POSTS = { { 75, 0 }, { -75, 0 }, { 75, 70 }, { -75, 70 }, { 75, 140 }, { -75, 140 } }

-- A place for the flag beside the rail, out of the way of the next piece, where players can reach it.
-- Where the ground covers all of them, it digs one free.
local function postSpot(): (number, number)
	local a = math.rad(last.yaw)
	for _, spot in POSTS do
		local x, y = across(last.x, last.y, last.yaw, spot[1])
		x, y = x - math.cos(a) * spot[2], y - math.sin(a) * spot[2]
		-- from above the flag's middle, so a wall counts and a slope below it doesn't
		local ground, inside = Ground.at(x, y, last.z - 40)
		if not inside and (not ground or ground < last.z + 15) and not Map.blocker(x, y, 15) then
			return x, y
		end
	end
	local x, y = across(last.x, last.y, last.yaw, POSTS[1][1])
	Ground.flatten(x, y, last.z - 2, BED)
	return x, y
end

local function movePost()
	removePost()
	if last then
		local x, y = postSpot()
		post = Assets.place("end_post", x, y, last.z)
		if post and onPost then
			onPost(post)
		end
	end
end

local function removePiece(p)
	delete(p.bricks)
	for _, tile in p.tiles or {} do
		if tile.kind == "rail" and tile.piece == p then
			tile.kind, tile.piece = "open", nil
		end
	end
end

function Track.clear()
	for _, p in pieces or {} do
		removePiece(p)
	end
	removePost()
	pieces, last = {}, nil
	trimmed, falling = 0, {}
end

-- Starts a new line on the west edge of a tile, heading east.
function Track.start(tile)
	Track.clear()
	local x, y = Map.center(tile.ix, tile.iy)
	local z = math.round(tile.top / 4) * 4
	last = { x = x - T / 2, y = y, z = z, yaw = 0, pitch = 0, stop = 0, start = 0, turn = 0 }
	last.mount =
		assert(mountAt("B_RailMount", last.x, y, z + MOUNT_UP, 0, STEEL, true), "no first mount")
	last.rails = railsAt(last, 0, STEEL)
	last.bricks = { last.mount.brick }
	for i = 1, 2 do
		if last.rails[i] then
			table.insert(last.bricks, last.rails[i].brick)
		end
	end
	pieces[1] = last
	movePost()
end

-- Called with the post that marks the end of the line, each time it moves.
function Track.onPost(fn)
	onPost = fn
end

-- Called with the bricks of the next piece's preview that can be used, each time it changes.
function Track.onGhost(fn)
	onGhost = fn
end

function Track.length(): number
	return if last then last.stop else 0
end

function Track.last()
	return last
end

-- The tile the line continues on.
function Track.nextTile()
	if not last then
		return nil
	end
	local a = math.rad(last.yaw)
	return Map.under({ x = last.x + math.cos(a) * T / 2, y = last.y + math.sin(a) * T / 2 })
end

-- The place of the end of the track where the world isn't made yet, so that the route can go on from
-- there, or nil when there is no solid ground.
function Track.beyond()
	local z = last and Ground.at(last.x, last.y, last.z)
	if not z then
		return nil
	end
	local ix, iy = Map.tileAt(last.x, last.y)
	local top = Map.grade(last.x, last.y, z)
	return { ix = ix, iy = iy, top = top, wet = top > z }
end

-- A turn the track can make: in steps, and no sharper than the train can take.
function Track.snap(turn: number): number
	local step = Tuning.turnStep
	return math.clamp(math.round(turn / step) * step, -Tuning.turnMost, Tuning.turnMost)
end

-- The turn that leads the line toward a point, or nil for one behind its end. The turn held now
-- stays until another fits clearly better.
function Track.toward(x: number, y: number, held: number?): number?
	local rel = math.deg(math.atan2(y - last.y, x - last.x)) - last.yaw
	local turn = 2 * ((rel + 540) % 360 - 180)
	if math.abs(turn) > 200 then
		return nil
	elseif held and math.abs(turn - held) < Tuning.turnStep * 0.85 then
		return held
	end
	return Track.snap(turn)
end

-- How high the line would be at a point one piece on from height z, and the ground's height
-- there if it is solid.
local function height(x: number, y: number, z: number): (number, number?)
	local ground = Ground.square(x, y, z)
	local aim = Map.grade(x, y, ground) or z
	return math.round(math.clamp(aim, z - CLIMB, z + CLIMB) / 4) * 4, ground
end

-- Where a piece that starts at a point would end after a turn, and the ground's height there if it is solid.
local function planned(turn: number, from: any)
	local a = math.rad(from.yaw + turn / 2)
	local x, y = math.round(from.x + math.cos(a) * PIECE), math.round(from.y + math.sin(a) * PIECE)
	local z, ground = height(x, y, from.z)
	local yaw = (from.yaw + turn + 540) % 360 - 180
	-- it leans halfway between the slope of this piece and that of the next one
	local b = math.rad(yaw)
	local ahead = height(x + math.cos(b) * PIECE, y + math.sin(b) * PIECE, z)
	local pitch = math.deg(math.atan2((ahead - from.z) / 2, PIECE))
	return { x = x, y = y, z = z, yaw = yaw, pitch = pitch }, ground
end

local REASONS = {
	tree = "A tree is in the way. Chop it down",
	wild = "A tree is in the way. Chop it down",
	rock = "A rock is in the way. Break it",
	boulder = "Boulders can't be broken. Go around",
	wall = "That cliff can't be broken. Go around",
	chest = "A chest is in the way. Open it first",
	water = "Water is in the way",
	drop = "The ground is too far down",
}

-- Whether the line comes close to itself at a point.
local function crosses(x: number, y: number): boolean
	-- the last piece always is, where the next one starts
	for i = 2, #pieces - 1 do
		for _, spot in pieces[i].spots do
			if (spot.x - x) ^ 2 + (spot.y - y) ^ 2 < (2 * TRAIN) ^ 2 then
				return true
			end
		end
	end
	return false
end

-- how far to each side of the line to look: at the ground the train needs, and for the land's own
-- trees in all of what gets evened out
local SIDES = { 0, -22, 22, 5 - TRAIN, TRAIN - 5, -70, 70 }

-- What the ground does to a line at height z: "steep", "tree", "water", "drop", or nil when it
-- can lie there.
local function land(x: number, y: number, z: number, yaw: number): string?
	local water = Ground.water() or -math.huge
	for _, side in SIDES do
		local px, py = across(x, y, yaw, side)
		local ground, inside = Ground.at(px, py, z)
		if inside or (ground and ground - z > Tuning.cutUnits) then
			if Ground.tree(px, py, z) then
				return "tree"
			elseif math.abs(side) < TRAIN then
				return "steep"
			end
		elseif side == 0 and ground and z > water and ground < water then
			return "water"
		elseif side == 0 and ground and z - ground > Tuning.bridgeUnits then
			return "drop"
		end
	end
	return nil
end

-- the turns that are tried to see whether the line can go on from somewhere
local WAYS = { 0, -45, 45, -22.5, 22.5 }

-- Whether a piece that ends at a point leaves no way on: cliffs, boulders, or track block every turn.
-- What players can clear or bridge doesn't count.
local function deadEnd(from: any): boolean
	for _, turn in WAYS do
		local curve, free = Curve.new(from, (planned(turn, from))), true
		-- the piece itself evens out the ground around its end
		for f = 0.4, 1, 0.15 do
			local x, y, z, yaw = Curve.at(curve, f)
			local kind = Map.blocker(x, y, TRAIN, true)
			if (kind and kind ~= "chest") or crosses(x, y) or land(x, y, z, yaw) == "steep" then
				free = false
				break
			end
		end
		if free then
			return false
		end
	end
	return true
end

-- Why something of a kind at the end of the line is in the way.
local function reason(kind: string): string
	local word = Map.biome(last.node or 1).kit.tree
	if word and (kind == "tree" or kind == "wild") then
		return `A {word} is in the way. Chop it down`
	end
	return REASONS[kind] or "Something is in the way"
end

-- Why a piece can't be laid with a turn, or nil if it can, where it would end, and whether a
-- bridge is all it needs.
local function check(turn: number): (string?, any, boolean?)
	local to, ground = planned(turn, last)
	if not ground and not Map.under(to) then
		return "There is no ground there", to
	end
	local curve, gap = Curve.new(last, to), nil
	for f = 0.08, 1, 0.115 do
		local x, y, z, yaw = Curve.at(curve, f)
		local kind = Map.blocker(x, y, TRAIN)
		if kind then
			return reason(kind), to
		elseif crosses(x, y) then
			return "There is already track there", to
		end
		local bad = land(x, y, z, yaw)
		if bad == "steep" then
			return "The ground there is too steep to dig through", to
		elseif bad == "water" or bad == "drop" then
			gap = gap or REASONS[bad]
		elseif bad then
			return reason(bad), to
		end
	end
	if deadEnd(to) then
		return "The track can't go on from there. Turn away from the wall", to
	end
	return gap, to, gap ~= nil
end

-- Paints the rails and sleepers that blood falls on or an explosion burns. A rail has one color per
-- piece.
function Track.stain(p, radius: number, what: string)
	local color = MARKS[what]
	-- each new color is sent to every player, so what has it already is left alone
	for _, piece in pieces or {} do
		local least = math.huge
		for _, spot in piece.spots or {} do
			least = math.min(least, (spot.x - p.x) ^ 2 + (spot.y - p.y) ^ 2)
		end
		if least > (radius + 2 * TRAIN) ^ 2 then
			continue
		end
		local hit = least < (radius + GAUGE) ^ 2
		for _, rail in hit and piece.rails or {} do
			if rail.brick.alive and rail.brick.color ~= color then
				rail.brick.color = color
			end
		end
		for _, sleeper in piece.sleepers or {} do
			local at = sleeper.grid.alive and sleeper.grid.position
			if at and (at.x - p.x) ^ 2 + (at.y - p.y) ^ 2 < (radius + GAUGE) ^ 2 then
				for _, b in sleeper.grid:Bricks() do
					if b.color ~= color then
						b.color = color
					end
				end
			end
		end
	end
end

function Track.refusal(turn: number): string?
	if not last then
		return "There is no line to extend"
	end
	return (check(turn))
end

-- Moves the piece shown to another end, up units above it, so that it doesn't flicker. Returns false
-- when a brick can't get there.
local function moveGhost(to, up: number): boolean
	local g = ghost
	if not g or #g.pad == 0 or not g.rails[1] or not g.rails[2] then
		return false
	end
	local d, angle = facing(to.yaw, to.pitch)
	local left = {}
	for _, p in g.pad do
		local at = Vector3i(to.x + p.x, to.y + p.y, to.z + up + p.z)
		table.insert(
			left,
			{ brick = p.brick, at = at, turn = p.brick.alive and p.brick.orientation }
		)
	end
	for i, side in { -GAUGE, GAUGE } do
		local x, y = across(to.x, to.y, to.yaw, side)
		local at = Vector3i(math.round(x), math.round(y), math.round(to.z + RAIL_UP + up))
		table.insert(left, { brick = g.rails[i].brick, at = at, turn = Assets.orientation(d) })
	end
	for _, m in left do
		if not m.brick.alive then
			return false
		end
	end
	-- one can be in the way of another until that has moved
	for _ = 1, #left do
		for i = #left, 1, -1 do
			local m = left[i]
			if m.brick:TryMoveAndReorient(m.at, m.turn) then
				table.remove(left, i)
			end
		end
		if #left == 0 then
			break
		end
	end
	for _, rail in g.rails do
		rail.railAngle = angle
	end
	g.up = up
	return #left == 0
end

-- Makes the piece shown anew, over whatever is in the way, as low as both rails fit.
local function makeGhost(to, color)
	clearGhost()
	ghost = { bricks = {}, pad = {}, rails = {}, color = color }
	for _, up in { 0, 70, 140, 260 } do
		local pad = Assets.place("ghost", to.x, to.y, to.z + MOUNT_UP + up)
		local rails = railsAt(to, up, color)
		local bricks = pad and pad.bricks or {}
		local parts = {}
		for _, b in bricks do
			local p = b.position
			table.insert(parts, { brick = b, x = p.x - to.x, y = p.y - to.y, z = p.z - to.z - up })
		end
		for i = 1, 2 do
			if rails[i] then
				table.insert(bricks, rails[i].brick)
			end
		end
		if (pad and rails[1] and rails[2]) or up == 260 then
			for _, b in bricks do
				b.color = color
				-- players, shots, and the train go through it, but it can still be used
				b.collision = Enum.BrickCollision.Interaction
			end
			for i = 1, 2 do
				if rails[i] then
					rails[i].brick.material = Enum.BrickMaterial.Hologram
					rails[i].brick.materialAlpha = 10
				end
			end
			joinRails(rails, last.rails)
			ghost.bricks, ghost.pad, ghost.rails, ghost.up = bricks, parts, rails, up
			if onGhost then
				onGhost(bricks)
			end
			return
		end
		delete(bricks)
	end
end

-- Shows the piece that a turn would lay: green when it can be, and red when something is in
-- the way.
function Track.preview(turn: number)
	if not last then
		return
	end
	-- looking at the ground takes a while, and laying does it again
	local now = os.clock()
	if ghost and ghost.turn == turn and ghost.from == last and now - ghost.at < 0.6 then
		return
	end
	local why, to, gap = check(turn)
	if ghost and ghost.turn == turn and ghost.why == why and ghost.from == last then
		ghost.at = now
		return
	end
	local color = if why then BLOCKED else READY
	-- one that had to go higher tries to get down again
	local before = ghost and ghost.up or 0
	if not moveGhost(to, 0) and not (before > 0 and moveGhost(to, before)) then
		makeGhost(to, color)
	end
	if ghost.color ~= color then
		ghost.color = color
		for _, b in ghost.bricks do
			b.color = color
		end
	end
	ghost.turn, ghost.why, ghost.gap, ghost.to = turn, why, gap, to
	ghost.from, ghost.at = last, now
end

-- How far a point is from the line between two others, seen from above.
local function apart(p, a, b): number
	local dx, dy = b.x - a.x, b.y - a.y
	local t = ((p.x - a.x) * dx + (p.y - a.y) * dy) / math.max(dx * dx + dy * dy, 1)
	t = math.clamp(t, 0, 1)
	return math.sqrt((p.x - a.x - dx * t) ^ 2 + (p.y - a.y - dy * t) ^ 2)
end

-- Whether someone looks at the piece shown or the end of the track, from up to reach away.
function Track.aimed(eye: Vector3, aim: Vector3, reach: number): boolean
	if not ghost or not ghost.to or not last then
		return false
	end
	local to, hit = ghost.to, nil
	for _, target in { LAND, Enum.TraceTarget.Brick } do
		local h = Game.Raycast(eye, aim, reach, nil, target)
		if h and (not hit or h.distance < hit.distance) then
			hit = h
		end
	end
	if hit and apart(hit.position, last, to) < AIMED then
		return true
	end
	-- past it, when it hangs in the air
	local off = Vector3(to.x, to.y, to.z) - eye
	local along = off.x * aim.x + off.y * aim.y + off.z * aim.z
	return along > 0
		and along < math.min(reach, if hit then hit.distance else reach)
		and (eye + aim * along):Dist(Vector3(to.x, to.y, to.z)) < AIMED
end

function Track.hidePreview()
	clearGhost()
	clearSign()
end

-- Shows whose track the preview is: a name above it.
function Track.sign(name: string)
	if not ghost or not ghost.to then
		clearSign()
		return
	end
	local to = ghost.to
	local at = Vector3i(math.round(to.x), math.round(to.y), math.round(to.z + ghost.up + 100))
	if sign and sign.name == name and sign.at == at and sign.brick.alive then
		return
	end
	if not sign or not sign.brick.alive or (sign.at ~= at and not sign.brick:TryMove(at)) then
		clearSign()
		-- over whatever is in the way
		for up = 0, 120, 40 do
			local placed = Assets.place("placer", at.x, at.y, at.z + up)
			if placed and placed.bricks[1] then
				sign = { brick = placed.bricks[1] }
				break
			end
		end
	end
	if sign then
		sign.at = at
		if sign.name ~= name then
			sign.name = name
			Component.TextDisplay:Get(sign.brick).text = name
		end
	end
end

-- The turn and the refusal of the piece shown, and whether a bridge is all it needs, or nil
-- when none is.
function Track.shown(): (number?, string?, boolean?)
	if ghost then
		return ghost.turn, ghost.why, ghost.gap
	end
	return nil
end

-- Sleepers under the rails, and posts under those where the ground is lower. A sleeper is a grid
-- of its own that stands still, because a brick can't lie at an angle.
local function support(piece)
	for i = 0, 5 do
		local x, y, z, yaw, pitch = Curve.at(piece.curve, (i + 0.5) / 6)
		local turned = Quat.FromAxisAngle(Vector3(0, 0, 1), math.rad(yaw))
			* Quat.FromAxisAngle(Vector3(0, 1, 0), math.rad(-pitch))
		local sleeper = Assets.prefab("sleeper")
			:Spawn(Transform(Vector3(x, y, z + SLEEPER_UP), turned))
		if sleeper then
			sleeper.grid.frozen = true
			table.insert(piece.bricks, sleeper)
			table.insert(piece.sleepers, sleeper)
		end
		local px, py, pz = math.round(x), math.round(y), math.round(z)
		local ground = Ground.at(px, py, pz - 95)
		local half = if ground then (pz - ground) // 2 else 0
		if i % 2 == 1 and half >= 12 then
			local size = Vector3i(8, 8, half + 4)
			local leg = Assets.brick("PB_DefaultMicroBrick", px, py, pz - half - 11, 1, size, WOOD)
			if leg then
				table.insert(piece.bricks, leg)
			end
		end
	end
end

-- Lays one piece. Returns false and the reason when it can't.
function Track.lay(turn: number): (boolean, string?)
	if not last then
		return false, "There is no line to extend"
	end
	local why, to = check(turn)
	if why then
		return false, why
	end
	removePost()
	local mount = mountAt("B_RailMount", to.x, to.y, to.z + MOUNT_UP, to.yaw, STEEL, true, to.pitch)
	if not mount or not last.mount:Connect(RM.front, mount, RM.back) then
		if mount then
			mount.brick:Delete()
		end
		movePost()
		return false, "Something is in the way"
	end
	local curve = Curve.new(last, to)
	local piece = {
		x = to.x,
		y = to.y,
		z = to.z,
		yaw = to.yaw,
		pitch = to.pitch,
		turn = turn,
		curve = curve,
		mount = mount,
		rails = railsAt(to, 0, STEEL),
		bricks = { mount.brick },
		sleepers = {},
		tiles = {},
		spots = {},
		start = last.stop,
		stop = last.stop + curve.length,
	}
	joinRails(piece.rails, last.rails)
	for i = 1, 2 do
		if piece.rails[i] then
			table.insert(piece.bricks, piece.rails[i].brick)
		end
	end
	for f = 0.1, 0.9, 0.2 do
		local x, y = Curve.at(curve, f)
		table.insert(piece.spots, { x = x, y = y })
		local tile = Map.under({ x = x, y = y })
		if tile and (tile.kind == "open" or tile.kind == "wild") then
			tile.kind, tile.piece = "rail", piece
			table.insert(piece.tiles, tile)
		end
	end
	piece.node = Map.nodeAt(piece.spots[1].x, piece.spots[1].y, last.node or 1)
	table.insert(pieces, piece)
	last = piece
	-- a bed for the rails, where they aren't high enough for a bridge
	for _, f in { 0, 0.5, 1 } do
		local x, y, z = Curve.at(curve, f)
		local ground = Ground.at(x, y, z)
		if ground and ground - z > -40 then
			Ground.flatten(x, y, z - 2, BED)
		end
	end
	for i = 0, 4 do
		local x, y, z = Curve.at(curve, 0.1 + i * 0.2)
		Ground.gravel(x, y, z, GRAVEL, #pieces + i)
	end
	support(piece)
	movePost()
	return true
end

-- Why the last piece can't be taken back, or nil if it can: the train, at trainAt, needs a piece of
-- track ahead of it.
function Track.held(trainAt: number): string?
	if #pieces < 2 or trainAt + Tuning.noseStuds > last.start - PIECE / 10 then
		return "The train is too close to take track back"
	end
	return nil
end

-- Takes the last piece back. Returns false and the reason when it can't.
function Track.takeBack(trainAt: number): (boolean, string?)
	local why = Track.held(trainAt)
	if why then
		return false, why
	end
	removePiece(table.remove(pieces))
	last = pieces[#pieces]
	movePost()
	return true
end

local function pieceAt(s: number)
	local lo, hi = 1, #pieces
	while lo < hi do
		local mid = (lo + hi) // 2
		if pieces[mid].stop < s then
			lo = mid + 1
		else
			hi = mid
		end
	end
	return pieces[lo]
end

-- Points along the rails within reach of a point, seen from above.
function Track.points(p, reach: number): { Vector3 }
	local out = {}
	for _, piece in pieces do
		if piece.curve and (piece.x - p.x) ^ 2 + (piece.y - p.y) ^ 2 < (reach + PIECE) ^ 2 then
			for f = 0.25, 1, 0.25 do
				local x, y, z = Curve.at(piece.curve, f)
				if (x - p.x) ^ 2 + (y - p.y) ^ 2 < reach ^ 2 then
					table.insert(out, Vector3(x, y, z))
				end
			end
		end
	end
	return out
end

-- Whether ground at a point would lie over rails within reach of it.
function Track.covered(p, reach: number): boolean
	for _, at in Track.points(p, reach) do
		if p.z > at.z + 20 then
			return true
		end
	end
	return false
end

-- Clears the ground off the rails within reach of a point.
function Track.unbury(p, reach: number)
	for i, at in Track.points(p, reach) do
		local ground, inside = Ground.at(at.x, at.y, at.z)
		if inside or (ground and ground > at.z + 2) then
			Ground.flatten(at.x, at.y, at.z - 2, BED)
			Ground.gravel(at.x, at.y, at.z, GRAVEL, i)
		end
	end
end

-- The world position and heading in degrees at length s along the line, for a wagon.
function Track.at(s: number): (number, number, number, number)
	local p = pieceAt(s)
	if not p.curve then
		return p.x, p.y, p.z + WAGON_UP, p.yaw
	end
	local x, y, z, yaw = Curve.at(p.curve, (s - p.start) / (p.stop - p.start))
	return x, y, z + WAGON_UP, yaw
end

-- The tile of the route that the line is on at length s.
function Track.node(s: number): number
	local p = pieceAt(s)
	return p and p.node or 1
end

-- The length along the line of something seen at (x, y) that should be near s.
function Track.locate(x: number, y: number, s: number): number
	local px, py, _, yaw = Track.at(s)
	local a = math.rad(yaw)
	return s + ((x - px) * math.cos(a) + (y - py) * math.sin(a)) / 10
end

-- Removes the pieces that end before length s, and lets the ground under them fall in where no
-- other track is close.
function Track.trim(s: number)
	while #pieces > 2 and pieces[2].stop < s do
		local gone = table.remove(pieces, 1)
		removePiece(gone)
		pieces[1].curve = nil
		trimmed += 1
		if trimmed % 2 == 0 then
			table.insert(falling, gone)
		end
	end
	for i = #falling, 1, -1 do
		local g, clear = falling[i], true
		for _, p in pieces do
			if (p.x - g.x) ^ 2 + (p.y - g.y) ^ 2 < (Tuning.collapseUnits + PIECE) ^ 2 then
				clear = false
				break
			end
		end
		if clear then
			table.remove(falling, i)
			Ground.collapse(g.x, g.y, g.z, Tuning.collapseUnits)
		end
	end
end

-- The length at which the line starts, after what was trimmed.
function Track.first(): number
	return if pieces[1] then pieces[1].stop else 0
end

-- The first route tile whose ground the line still needs.
function Track.firstNode(): number
	local n = math.huge
	for _, p in pieces do
		n = math.min(n, p.node or math.huge)
	end
	return if n == math.huge then 1 else n
end

return Track
