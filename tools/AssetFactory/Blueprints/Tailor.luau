--!strict
-- Blueprint: Tailor (workplace). A small timber-framed workshop with plaster infill under dark
-- shingle, dyed cloth drying on a line beside it and a cutting table in front. 4 × 5 m, door +Z.

return table.freeze({
	Id = "Tailor",
	DisplayName = "Tailor",
	Width = 4, -- X, metres
	Depth = 5, -- Z
	Foundation = 0.25,
	WallHeight = 2.3,
	Roof = table.freeze({
		Pitch = 45,
		EaveOverhang = 0.45,
		GableOverhang = 0.3,
		Thickness = 0.3,
		Covering = "RoofShingle",
	}),
	Walls = table.freeze({
		Front = { { kind = "Door", at = -0.7, width = 1.0, height = 1.9, sill = 0 } },
		Back = {},
		Left = { { kind = "Window", at = 0.6, width = 0.7, height = 0.8, sill = 1.0 } },
		Right = { { kind = "Window", at = 0, width = 0.7, height = 0.8, sill = 1.0 } },
	}),
	Work = { 1.3, 4.2 }, -- x, z: at the cutting table
	-- { prop, x, z, yaw, y? } in metres
	Goods = {
		{ "ClothLine", 3.1, 0, 90 },
		{ "ClothTable", 1.3, 3.4, 8 },
		{ "Crate", -1.75, 3.1, 12 },
	},
})
