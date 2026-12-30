--!strict
-- Written by tools/giants/write.mjs: the parts of each giant in the order of their grids, with how many bricks each has, and what turns.
return {
	baron = {
		parts = {
			{ name = "body", bricks = 238 },
			{ name = "lamp", bricks = 5 },
			{ name = "right thigh", bricks = 43 },
			{ name = "right shin", bricks = 43 },
			{ name = "right foot", bricks = 14 },
			{ name = "right arm", bricks = 43 },
			{ name = "right hand", bricks = 40 },
			{ name = "left thigh", bricks = 43 },
			{ name = "left shin", bricks = 43 },
			{ name = "left foot", bricks = 14 },
			{ name = "left arm", bricks = 43 },
			{ name = "left hand", bricks = 39 },
			{ name = "claw", bricks = 112 },
			{ name = "track", bricks = 27 },
			{ name = "right hand carrier", bricks = 2 },
		},
		spins = {
			{ on = "right hand", part = "claw", at = Vector3(235, 0, 0) },
		},
	},
}
