--!strict
-- Blueprint: Woodcutter (workplace). An open log shed under a shingle lean-to roof, stacked full of
-- split firewood, with a chopping block in front and logs waiting beside it. 5 × 3 m, open side +Z.

return table.freeze({
	Id = "Woodcutter",
	DisplayName = "Woodcutter",
	Width = 5, -- X, metres (the open long side)
	Depth = 3, -- Z
	FrontHeight = 2.4,
	BackHeight = 1.8,
	Foundation = 0, -- collision hull height: no foundation
	WallHeight = 1.8,
	Roof = table.freeze({
		Overhang = 0.35,
		Thickness = 0.3,
		Covering = "RoofShingle",
	}),
	Entrance = { -1.6, 1.2 }, -- x, width: beside the chopping block
	Work = { 0.2, 3.1 }, -- x, z: at the chopping block
	-- { prop, x, z, yaw, y? } in metres
	Goods = {
		{ "FirewoodStack", -1.2, -0.7, 0 },
		{ "FirewoodStack", 0.6, -0.7, 0 },
		{ "ChoppingBlock", 0.2, 2.2, 0 },
		{ "LogPile", -3.3, 0.6, 90 },
	},
})
