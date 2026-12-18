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
		Covering = "RoofThatch",
	}),
	Walls = table.freeze({
		Front = { { kind = "Door", at = 0, width = 1.4, height = 2.0, sill = 0 } },
		Back = {},
		Left = { { kind = "Window", at = 0, width = 0.4, height = 0.4, sill = 1.6 } },
		Right = { { kind = "Window", at = 0, width = 0.4, height = 0.4, sill = 1.6 } },
	}),
})
