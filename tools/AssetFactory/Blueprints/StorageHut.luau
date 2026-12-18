--!strict
-- Blueprint: Storage Hut (storage tier 2). Wattle-and-daub walls between log posts under a
-- pyramid thatch roof, a closed store for goods that must stay dry. 4 × 4 m. Upgrades to the Storehouse.

return table.freeze({
	Id = "StorageHut",
	DisplayName = "Storage Hut",
	Tier = 2,
	Width = 4, -- X, metres
	Depth = 4, -- Z
	WallHeight = 2.0,
	FloorRaise = 0.08,
	Roof = table.freeze({
		Pitch = 45,
		Overhang = 0.4,
		Thickness = 0.4,
		Covering = "RoofShingle",
	}),
	Walls = table.freeze({
		Front = { { kind = "Door", at = 0, width = 1.1, height = 1.8, sill = 0 } },
		Back = {},
		Left = {},
		Right = {},
	}),
	Goods = {
		{ "Sack", 1.3, 2.6, 0 },
		{ "Sack", 1.75, 2.75, 25 },
		{ "Barrel", -1.4, 2.7, 0 },
	},
})
