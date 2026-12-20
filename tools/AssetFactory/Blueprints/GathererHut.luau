--!strict
-- Blueprint: Gatherer's Hut (workplace). A low wattle hut under a steep thatch hood, baskets of
-- berries and sacks at the door. 4 × 4 m. Entrance faces +Z.

return table.freeze({
	Id = "GathererHut",
	DisplayName = "Gatherer's Hut",
	Width = 4, -- X, metres
	Depth = 4, -- Z
	WallHeight = 1.8,
	FloorRaise = 0.08,
	Roof = table.freeze({
		Pitch = 52,
		Overhang = 0.5,
		Thickness = 0.45,
		Covering = "RoofThatch",
	}),
	Walls = table.freeze({
		Front = { { kind = "Door", at = -0.6, width = 0.9, height = 1.7, sill = 0 } },
		Back = {},
		Left = {},
		Right = { { kind = "Window", at = 0, width = 0.45, height = 0.4, sill = 1.0 } },
	}),
	-- { prop, x, z, yaw, y? } in metres
	Goods = {
		{ "Basket", 0.7, 2.55, 0 },
		{ "Basket", 1.3, 2.7, 40 },
		{ "Basket", 1.0, 3.2, -20 },
		{ "Sack", 1.75, 2.35, 10 },
	},
})
