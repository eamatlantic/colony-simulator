--!strict
-- Blueprint: Fisherman's Hut (workplace, tier 1). From Cody's Fishing Hut reference sheet: a board hut
-- under thatch with its door and steps on the land side, open on the other side onto a railed pier
-- standing in the water. 4 × 6 m, the last 2.4 m of it pier. Door faces +Z, the pier points to -Z.

return table.freeze({
	Id = "FishermanHut",
	DisplayName = "Fisherman's Hut",
	Tier = 1,
	Width = 4, -- X, metres
	Depth = 6, -- Z, hut and pier
	Pier = 2.4, -- how much of the depth is pier (matches pierM in the Colony config)
	PierGap = 1.8, -- opening in the railing at the end of the pier
	HutWidth = 3.5,
	Foundation = 0.6, -- the floor stands this far above the ground at the door
	WallHeight = 2.25,
	Roof = table.freeze({
		Pitch = 43,
		EaveOverhang = 0.45,
		GableOverhang = 0.35,
		Thickness = 0.28,
		Covering = "RoofThatch",
	}),
	Walls = table.freeze({
		Front = { { kind = "Door", at = 0, width = 0.95, height = 1.85, sill = 0, single = true } },
		Back = {}, -- open to the pier
		Left = { { kind = "Window", at = 0, width = 0.55, height = 0.55, sill = 1.05 } },
		Right = { { kind = "Window", at = 0, width = 0.55, height = 0.55, sill = 1.05 } },
	}),
	-- { prop, x, z, yaw, y? } in metres
	Goods = {
		{ "Crate", -1.2, 0.3, 4, 0.6 },
		{ "Crate", -1.45, -1.25, -8, 0.6 },
		{ "Barrel", 1.25, 0.9, 0, 0.6 },
		{ "Barrel", 1.2, 2.2, 0, 0.6 },
	},
})
