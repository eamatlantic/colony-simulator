--!strict
-- Blueprint: Wooden House, the starter home. Low wattle-and-daub walls between log posts
-- under a big hipped thatch roof. No chimney: smoke escapes through the thatch.
-- The Stone House is the step up and shares this footprint. Entrance faces +Z.

return table.freeze({
	Id = "WoodenHouse",
	DisplayName = "Wooden House",
	Width = 5, -- X, metres (Scale.Reference.Buildings.WoodenHouse)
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
