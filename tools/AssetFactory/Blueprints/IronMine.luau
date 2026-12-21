--!strict
-- Blueprint: Iron Mining Hut (workplace). The same pithead as the Stone Mining Hut, with crates of rust-red ore
-- waiting at its sides. 5 x 4 m, open side +Z.

return table.freeze({
	Id = "IronMine",
	DisplayName = "Iron Mining Hut",
	Width = 5, -- X, metres
	Depth = 4, -- Z
	Foundation = 0.1,
	WallHeight = 2.3,
	Roof = table.freeze({ Pitch = 34, EaveOverhang = 0.4, GableOverhang = 0.35, Thickness = 0.28, Covering = "RoofShingle" }),
	-- { prop, x, z, yaw, y? } in metres
	Goods = {
		{ "OreCrate", 3.15, 1.1, 88 },
		{ "OreCrate", 3.2, -0.1, 97 },
		{ "OreCrate", -3.15, 0.9, 92 },
		{ "Barrel", -3.1, -0.4, 0 },
	},
})
