--!strict
-- Blueprint: Thatch House (tier 1 starter home). Low wattle-and-daub walls between log posts
-- under a big hipped thatch roof. No chimney: smoke escapes through the thatch.
-- Upgrades to the timber-framed WoodenHouse (tier 2). Entrance faces +Z.

return table.freeze({
	Id = "ThatchHouse",
	DisplayName = "Thatch House",
	Tier = 1,
	Width = 5, -- X, metres
	Depth = 6, -- Z
	WallHeight = 2.3,
	FloorRaise = 0.08, -- packed earth floor
	Roof = table.freeze({
		Pitch = 45,
		Overhang = 0.45,
		Thickness = 0.45,
		Covering = "RoofThatch",
	}),
	Walls = table.freeze({
		Front = { { kind = "Door", at = 0.4, width = 0.9, height = 1.85, sill = 0 } },
		Back = {},
		Left = { { kind = "Window", at = 0.8, width = 0.45, height = 0.45, sill = 1.15 } },
		Right = {},
	}),
})
