--!strict
-- Blueprint: Stone House (tier 2). Thick rubble-stone walls with dressed corner quoins,
-- stone gables, a thatched gable roof and a gable-end chimney. Warmer than the Thatch House;
-- upgrades to the Wooden House (tier 3). Entrance faces +Z.

return table.freeze({
	Id = "StoneHouse",
	DisplayName = "Stone House",
	Tier = 2,
	Width = 6, -- X, metres (Scale.Reference.Buildings.StoneHouse, draft size)
	Depth = 7, -- Z
	Foundation = 0.2,
	WallHeight = 2.4,
	WallThickness = 0.45,
	Roof = table.freeze({
		Pitch = 48,
		EaveOverhang = 0.4,
		GableOverhang = 0.25,
		Thickness = 0.4,
		Covering = "RoofThatch",
	}),
	Walls = table.freeze({
		Front = {
			{ kind = "Door", at = -0.9, width = 1.0, height = 1.95, sill = 0 },
			{ kind = "Window", at = 1.4, width = 0.6, height = 0.7, sill = 1.05 },
		},
		Back = {},
		Left = { { kind = "Window", at = 0, width = 0.6, height = 0.7, sill = 1.05 } },
		Right = { { kind = "Window", at = 0.5, width = 0.6, height = 0.7, sill = 1.05 } },
	}),
	ChimneyAboveRidge = 0.7,
})
