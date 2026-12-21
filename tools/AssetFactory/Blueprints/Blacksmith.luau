--!strict
-- Blueprint: Blacksmith (workplace). A squat stone smithy under dark shingle with a tall chimney at
-- the back; the open forge stands against the side wall and the anvil in front. 5 × 5 m, door +Z.

return table.freeze({
	Id = "Blacksmith",
	DisplayName = "Blacksmith",
	Width = 5, -- X, metres
	Depth = 5, -- Z
	Foundation = 0.2,
	WallHeight = 2.3,
	WallThickness = 0.4,
	Roof = table.freeze({
		Pitch = 38,
		EaveOverhang = 0.45,
		GableOverhang = 0.3,
		Thickness = 0.3,
		Covering = "RoofShingle",
	}),
	Walls = table.freeze({
		Front = { { kind = "Door", at = -0.8, width = 1.2, height = 1.95, sill = 0 } },
		Back = {},
		Left = { { kind = "Window", at = 0, width = 0.6, height = 0.5, sill = 1.2 } },
		Right = {},
	}),
	ChimneyAboveRidge = 1.2,
	Work = { 1.7, 4.4 }, -- x, z: at the anvil
	-- { prop, x, z, yaw, y? } in metres
	Goods = {
		{ "Forge", 3.05, 0.6, 90 },
		{ "Anvil", 1.7, 3.6, 20 },
		{ "Barrel", 2.9, 2.2, 0 },
		{ "OreCrate", -2.0, 3.1, -8 },
	},
})
