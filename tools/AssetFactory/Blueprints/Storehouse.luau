--!strict
-- Blueprint: Storehouse (storage tier 3). Solid rubble-stone walls with quoins and stone gables
-- under thatch: dry, secure and fire-resistant. 4 × 8 m. Upgrades to the Storage Barn.

return table.freeze({
	Id = "Storehouse",
	DisplayName = "Storehouse",
	Tier = 3,
	Width = 4, -- X, metres
	Depth = 8, -- Z
	Foundation = 0.2,
	WallHeight = 2.5,
	WallThickness = 0.45,
	Roof = table.freeze({
		Pitch = 45,
		EaveOverhang = 0.4,
		GableOverhang = 0.25,
		Thickness = 0.4,
		Covering = "RoofShingle",
	}),
	Walls = table.freeze({
		Front = { { kind = "Door", at = 0, width = 1.4, height = 2.0, sill = 0 } },
		Back = {},
		Left = { { kind = "Window", at = 0, width = 0.4, height = 0.4, sill = 1.6 } },
		Right = { { kind = "Window", at = 0, width = 0.4, height = 0.4, sill = 1.6 } },
	}),
	Hoist = { Height = 3.8, Reach = 1.1 },
	Goods = {
		{ "Crate", 1.55, 4.7, 6 },
		{ "Crate", 1.5, 4.65, -10, 0.8 },
		{ "Barrel", -1.4, 4.6, 0 },
		{ "Sack", -1.6, 5.2, 15 },
	},
})
