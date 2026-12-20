--!strict
-- Blueprint: Fisherman's Hut (workplace). An open-fronted log and thatch shed on the bank with fish
-- drying on racks and a rowing boat pulled up beside it. 4 × 3 m, open side faces +Z.

return table.freeze({
	Id = "FishermanHut",
	DisplayName = "Fisherman's Hut",
	Width = 4, -- X, metres (the open long side)
	Depth = 3, -- Z
	FrontHeight = 2.4,
	BackHeight = 1.7,
	Foundation = 0, -- collision hull height: no foundation
	WallHeight = 1.7,
	Roof = table.freeze({
		Overhang = 0.4,
		Thickness = 0.4,
		Covering = "RoofThatch",
	}),
	-- { prop, x, z, yaw, y? } in metres
	Goods = {
		{ "FishRack", 0, -0.4, 0 },
		{ "Barrel", 1.45, 0.7, 0 },
		{ "Basket", -1.5, 0.8, 0 },
		{ "Rowboat", 3.05, 0.2, 8 },
	},
})
