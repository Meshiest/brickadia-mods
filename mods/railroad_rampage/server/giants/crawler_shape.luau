--!strict
-- How the Rim Crawler is built, and how it moves. The lengths of its legs and the places of its hips are also
-- in tools/giants/crawler.mjs: change both.

local Shape = require("@lib_ik/server/shape")

local HIPS = { Vector3(120, 110, 50), Vector3(35, 110, 50), Vector3(-55, 110, 50) }
local RESTS = { Vector2(320, 300), Vector2(20, 400), Vector2(-300, 320) }

-- on the right from front to rear, and then on the left. The ones that step together are never next to each other
local legs: { Shape.Leg } = {}
for s, side in { 1, -1 } do
	for i, hip in HIPS do
		table.insert(legs, {
			hip = Vector3(hip.x, hip.y * side, hip.z),
			rest = Vector2(RESTS[i].x, RESTS[i].y * side),
			group = (i + s) % 2 + 1,
		})
	end
end

local kind: Shape.Kind = {
	prefab = "railroad_rampage:prefabs/giant_crawler",
	size = 2.8,
	thigh = 290,
	shin = 380,
	legs = legs,
	ride = 170,
	belly = 95,
	nose = 200,
	hold = 245,
	speed = 280,
	turn = 42,
	haste = 380,
	turnHaste = 100,
	lean = 4,
	leanMost = 75,
	stepSeconds = 0.4,
	stepAt = 40,
	lift = 75,
	roam = 2500,
}

return kind
