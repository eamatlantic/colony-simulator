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
		Covering = "RoofThatch",
	}),
})
