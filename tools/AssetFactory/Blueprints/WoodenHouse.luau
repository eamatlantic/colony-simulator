--!strict
-- Blueprint: Wooden House (tier 3, the best home): timber frame, plaster infill, chimney.
-- Upgrades from the Stone House (tier 2). Data only; geometry comes from Components.
-- Local frame: origin at ground centre, entrance faces +Z, ridge runs along Z (the long axis).

return table.freeze({
	Id = "WoodenHouse",
	DisplayName = "Wooden House",
	Tier = 3,
	Width = 6, -- X, metres (Scale.Reference.Buildings.WoodenHouse)
	Depth = 8, -- Z
	Foundation = 0.3,
	WallHeight = 2.6,
	Roof = table.freeze({
		Pitch = 45,
		EaveOverhang = 0.55,
		GableOverhang = 0.35,
		Thickness = 0.35,
		Covering = "RoofThatch",
	}),
	-- Openings per wall, `at` measured along the wall from its centre (wall's own +x).
	Walls = table.freeze({
		Front = { { kind = "Door", at = 0, width = 1.0, height = 2.0, sill = 0 } },
		Back = { { kind = "Window", at = 0, width = 0.6, height = 0.8, sill = 1.0 } },
		Left = {
			{ kind = "Window", at = -1.6, width = 0.6, height = 0.8, sill = 1.0 },
			{ kind = "Window", at = 1.8, width = 0.6, height = 0.8, sill = 1.0 },
		},
		Right = { { kind = "Window", at = 0.6, width = 0.6, height = 0.8, sill = 1.0 } },
	}),
	Chimney = table.freeze({ X = -1.9, Z = -2.4, AboveRoof = 1.1 }),
})
