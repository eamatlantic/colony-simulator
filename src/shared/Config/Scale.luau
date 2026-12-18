--!strict
-- Universal asset scale. 1 m = 4 studs approved by Cody 2026-12-18. Reference dimensions are drafts until the test map review.
-- Convention: 1 metre = 4 studs (1 stud = 0.25 m). A terrain voxel (4 studs) is exactly 1 m,
-- and the internal planning grid cell is 1 m, so roads, fields and footprints line up with terrain.
-- Author every dimension in metres and convert with Scale.m(); never type raw stud numbers in assets.

local Scale = {}

Scale.STUDS_PER_METRE = 4
Scale.GRID_CELL_STUDS = 4 -- internal spatial grid (navigation, collision, footprints)

function Scale.m(metres: number): number
	return metres * Scale.STUDS_PER_METRE
end

function Scale.v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z) * Scale.STUDS_PER_METRE
end

-- Player-facing grid snapping increments (studs). Default index 3 = 1 m.
Scale.SNAP_INCREMENTS = table.freeze({ 1, 2, 4, 8 }) -- 0.25 m, 0.5 m, 1 m, 2 m
Scale.DEFAULT_SNAP_INDEX = 3
Scale.ROTATE_STEP_COARSE = 90
Scale.ROTATE_STEP_FINE = 15

-- Reference dimensions in METRES (convert with Scale.m). Medieval proportions, slightly
-- enlarged buildings for readability from the strategy camera (documented in GAME_ART_BIBLE.md).
Scale.Reference = table.freeze({
	Citizen = table.freeze({
		AdultMaleHeight = 1.70,
		AdultFemaleHeight = 1.60,
		ElderHeight = 1.58,
		ChildHeight = 1.15, -- roughly age 8
		ShoulderWidth = 0.44,
	}),
	Door = table.freeze({ Width = 1.0, Height = 2.0 }),
	Window = table.freeze({ Width = 0.6, Height = 0.8, SillHeight = 1.0 }),
	Storey = table.freeze({ WallHeight = 2.6, FoundationHeight = 0.3 }),
	Buildings = table.freeze({ -- footprint X (width) x Z (depth), metres
		ThatchHouse = Vector2.new(5, 6), -- tier 1 home
		StoneHouse = Vector2.new(6, 7), -- tier 2 home (draft size)
		WoodenHouse = Vector2.new(6, 8), -- tier 3 home, timber frame
		StorageShelter = Vector2.new(4, 2), -- storage tier 1 (2 × 4 m, long side open to +Z)
		StorageHut = Vector2.new(4, 4), -- storage tier 2
		Storehouse = Vector2.new(4, 8), -- storage tier 3
		StorageBarn = Vector2.new(10, 14), -- storage tier 4
		Woodcutter = Vector2.new(6, 6),
		Stockpile = Vector2.new(8, 8), -- default, player-resizable
	}),
	Roads = table.freeze({ DirtWidth = 3.0, StoneWidth = 3.5 }),
	Fence = table.freeze({ Height = 1.1, PostSpacing = 2.0 }),
	Trees = table.freeze({ -- mature heights, stylised down from real life for readability
		Pine = NumberRange.new(9, 13),
		Oak = NumberRange.new(8, 11),
		Birch = NumberRange.new(8, 12),
	}),
	Animals = table.freeze({
		CowWithers = 1.35, CowLength = 2.3,
		SheepWithers = 0.75, SheepLength = 1.2,
		DeerWithers = 1.0, DeerLength = 1.7,
		ChickenHeight = 0.4,
	}),
	Props = table.freeze({
		Barrel = Vector3.new(0.6, 0.9, 0.6),
		Crate = Vector3.new(0.8, 0.8, 0.8),
		FirewoodStack = Vector3.new(1.6, 1.2, 0.6),
		HandcartLength = 2.2,
	}),
})

return table.freeze(Scale)
