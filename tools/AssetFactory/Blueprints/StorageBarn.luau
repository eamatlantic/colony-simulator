--!strict
-- Blueprint: Storage Barn (storage tier 4, best). Heavy timber frame clad in vertical boards on a low stone plinth,
-- thatched gable roof, wide double doors on the gable end for carts. Entrance faces +Z.

return table.freeze({
	Id = "StorageBarn",
	DisplayName = "Storage Barn",
	Tier = 4,
	Width = 10, -- X, metres (Scale.Reference.Buildings.StorageBarn)
	Depth = 14, -- Z
	Foundation = 0.25,
	WallHeight = 3.4,
	Roof = table.freeze({
		Pitch = 40,
		EaveOverhang = 0.5,
		GableOverhang = 0.35,
		Thickness = 0.4,
		Covering = "RoofShingle",
	}),
	Walls = table.freeze({
		Front = { { kind = "Door", at = 0, width = 3.0, height = 2.9, sill = 0 } },
		Back = {},
		Left = {},
		Right = { { kind = "Door", at = 3.5, width = 1.2, height = 2.1, sill = 0 } },
	}),
	Hoist = { Height = 4.5, Reach = 1.1 },
	Goods = {
		{ "Sack", 2.6, 7.7, 0 },
		{ "Sack", 3.1, 7.85, 30 },
		{ "Sack", 2.85, 8.3, -20 },
	},
})
