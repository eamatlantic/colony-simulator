--!strict
-- Blueprint: Stone Mining Hut (workplace). A pithead: a board shed open at the front, over a timbered
-- shaft with a ladder and a windlass, cut stone stacked at both sides. 5 x 4 m, open side +Z.

return table.freeze({
	Id = "StoneMine",
	DisplayName = "Stone Mining Hut",
	Width = 5, -- X, metres
	Depth = 4, -- Z
	Foundation = 0.1,
	WallHeight = 2.3,
	Roof = table.freeze({ Pitch = 34, EaveOverhang = 0.4, GableOverhang = 0.35, Thickness = 0.28, Covering = "RoofShingle" }),
	-- { prop, x, z, yaw, y? } in metres
	Goods = {
		{ "StoneStack", 3.2, 0.7, 90 },
		{ "StoneStack", -3.2, -0.3, 84 },
	},
})
