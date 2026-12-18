--!strict
-- Blueprint: Storage Shelter (storage tier 1). Cheapest store: rough logs and thatch only.
-- Open-fronted lean-to, 2 × 4 m, long side open to +Z. Upgrades to the Storage Hut.

return table.freeze({
	Id = "StorageShelter",
	DisplayName = "Storage Shelter",
	Tier = 1,
	Width = 4, -- X, metres (the open long side)
	Depth = 2, -- Z
	FrontHeight = 2.3,
	BackHeight = 1.6,
	-- Collision hull height for the shelter; it has no foundation.
	Foundation = 0,
	WallHeight = 1.6,
	Roof = table.freeze({
		Overhang = 0.35,
		Thickness = 0.32,
		Covering = "RoofShingle",
	}),
	-- Goods kept under the roof: { prop, x, z, yaw, y? } in metres.
	Goods = {
		{ "Sack", -1.3, 0.3, 0 },
		{ "Sack", -0.8, 0.45, 20 },
		{ "Sack", -1.1, -0.3, -15 },
		{ "Crate", 0.6, -0.1, 5 },
		{ "Barrel", 1.4, 0.3, 0 },
	},
})
