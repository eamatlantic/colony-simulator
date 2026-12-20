--!strict
-- Blueprint: Hunter's Cabin (workplace). A small board-clad cabin on a stone plinth under a shingle
-- gable, antlers over the door and a hide stretched on a rack beside it. 4 × 5 m. Entrance faces +Z.

return table.freeze({
	Id = "HunterCabin",
	DisplayName = "Hunter's Cabin",
	Width = 4, -- X, metres
	Depth = 5, -- Z
	Foundation = 0.2,
	WallHeight = 2.3,
	Roof = table.freeze({
		Pitch = 42,
		EaveOverhang = 0.4,
		GableOverhang = 0.3,
		Thickness = 0.3,
		Covering = "RoofShingle",
	}),
	Walls = table.freeze({
		Front = { { kind = "Door", at = 0, width = 1.0, height = 1.9, sill = 0 } },
		Back = {},
		Left = { { kind = "Window", at = 0.5, width = 0.5, height = 0.45, sill = 1.15 } },
		Right = {},
	}),
	-- { prop, x, z, yaw, y? } in metres
	Goods = {
		{ "Antlers", 0, 2.56, 0, 2.15 },
		{ "HideRack", 2.75, 1.2, 90 },
		{ "Barrel", -1.55, 3.05, 0 },
	},
})
