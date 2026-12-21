--!strict
-- Master Material Library. Every asset references a library key, never an Enum.Material directly.
-- Phase 0: maps to built-in Roblox materials with palette colours. Phase 1 may attach
-- MaterialVariants (prefix "CS_") without changing any asset code: only this table changes.

local Palette = require(script.Parent.Palette)

export type MaterialDef = {
	Material: Enum.Material,
	Color: Color3,
	Variant: string?, -- MaterialVariant name once created and approved
	Reflectance: number?,
}

local A, V, T, C = Palette.Architecture, Palette.Vegetation, Palette.Terrain, Palette.Clothing

local Materials: { [string]: MaterialDef } = {
	WeatheredTimber = { Material = Enum.Material.Wood, Color = A.Walnut },
	WoodenPlanks = { Material = Enum.Material.WoodPlanks, Color = A.Oak },
	LightTimber = { Material = Enum.Material.Wood, Color = A.Timber },
	RoughStone = { Material = Enum.Material.Rock, Color = T.Stone },
	StoneMasonry = { Material = Enum.Material.Cobblestone, Color = T.Stone },
	RoofThatch = { Material = Enum.Material.Grass, Color = A.Thatch }, -- placeholder until CS_Thatch variant
	AgedPlaster = { Material = Enum.Material.Plaster, Color = A.Plaster },
	WattleDaub = { Material = Enum.Material.Plaster, Color = A.Daub }, -- Thatch House walls (draft)
	RoofShingle = { Material = Enum.Material.WoodPlanks, Color = A.Shingle }, -- storage roofs; homes keep thatch so the two read apart
	Burlap = { Material = Enum.Material.Fabric, Color = A.Burlap },
	PackedDirt = { Material = Enum.Material.Ground, Color = T.Earth },
	Gravel = { Material = Enum.Material.Pebble, Color = T.Road },
	NaturalGrass = { Material = Enum.Material.Grass, Color = V.Grass },
	OakBark = { Material = Enum.Material.Wood, Color = V.Bark },
	BirchBark = { Material = Enum.Material.Wood, Color = V.BirchBark },
	OakLeaves = { Material = Enum.Material.Grass, Color = V.Forest },
	PineNeedles = { Material = Enum.Material.Grass, Color = V.Pine },
	BirchLeaves = { Material = Enum.Material.Grass, Color = V.BirchLeaf },
	Underbrush = { Material = Enum.Material.Grass, Color = V.Underbrush },
	WheatStalks = { Material = Enum.Material.Grass, Color = V.Wheat },
	WheatMesh = { Material = Enum.Material.Fabric, Color = V.Wheat }, -- WheatClump mesh; Fabric reads as soft straw
	IronOre = { Material = Enum.Material.Basalt, Color = Color3.fromHex("#5E4A3F") }, -- dark rust-brown; Slate rendered #6E5244 and #8A5638 as orange terracotta in daylight
	WovenLinen = { Material = Enum.Material.Fabric, Color = C.Linen },
	WeatheredLeather = { Material = Enum.Material.Leather, Color = C.Leather },
	ClothLinen = { Material = Enum.Material.Fabric, Color = C.Linen },
	ClothBurgundy = { Material = Enum.Material.Fabric, Color = C.Burgundy },
	ClothIndigo = { Material = Enum.Material.Fabric, Color = C.Indigo },
	ClothOlive = { Material = Enum.Material.Fabric, Color = C.Olive },
	SkinLight = { Material = Enum.Material.SmoothPlastic, Color = Palette.Skin.Light },
	SkinMedium = { Material = Enum.Material.SmoothPlastic, Color = Palette.Skin.Medium },
	SkinDeep = { Material = Enum.Material.SmoothPlastic, Color = Palette.Skin.Deep },
	Hair = { Material = Enum.Material.Fabric, Color = Palette.Skin.Hair },
	Eye = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromHex("#2A221C") },
	ForgedIron = { Material = Enum.Material.CorrodedMetal, Color = T.Iron },
	DarkIron = { Material = Enum.Material.Metal, Color = Color3.fromHex("#4A4C50") }, -- worked iron: anvil and smith's tools (ForgedIron renders rusty)
	Charcoal = { Material = Enum.Material.Slate, Color = Color3.fromHex("#2E2A28") },
	Ember = { Material = Enum.Material.Neon, Color = Color3.fromHex("#B8501F") }, -- live coals in the smith's forge
	Snow = { Material = Enum.Material.Snow, Color = Color3.fromHex("#E6E8E6") },
	Mud = { Material = Enum.Material.Mud, Color = Color3.fromHex("#5E4E3B") },
	DeerHide = { Material = Enum.Material.Fabric, Color = Color3.fromHex("#86654A") }, -- placeholder deer (draft)
	DeerPale = { Material = Enum.Material.Fabric, Color = Color3.fromHex("#C9B79C") }, -- belly, rump and muzzle
	Antler = { Material = Enum.Material.Wood, Color = Color3.fromHex("#B9A889") },
	Berry = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromHex("#8E2F36") }, -- forage berries, muted crimson
	MushroomCap = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromHex("#A8754A") },
	MushroomStem = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromHex("#D9CCB2") },
	Wicker = { Material = Enum.Material.Wood, Color = Color3.fromHex("#A38358") }, -- baskets and creels
	Fish = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromHex("#8A9192") }, -- drying fish, muted silver
	MossyTimber = { Material = Enum.Material.Wood, Color = Color3.fromHex("#59603C") }, -- pier posts at and below the waterline
	SignBoard = { Material = Enum.Material.WoodPlanks, Color = Color3.fromHex("#2C4260") }, -- painted trade sign
	SignPaint = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromHex("#E8DEC4") }, -- the picture painted on it
	RoadBrick = { Material = Enum.Material.Brick, Color = Color3.fromHex("#8A5F4A") },
	RoadPaving = { Material = Enum.Material.Limestone, Color = Color3.fromHex("#A39E92") },
	RoadKerb = { Material = Enum.Material.Rock, Color = Color3.fromHex("#7D7A72") },
	Rawhide = { Material = Enum.Material.Leather, Color = Color3.fromHex("#9C7A58") }, -- stretched hides
}

for _, def in Materials do
	table.freeze(def)
end

local Library = {}
Library.Defs = table.freeze(Materials)

-- Apply a library material to a BasePart. Errors on unknown keys so typos surface immediately.
function Library.apply(part: BasePart, key: string, colorSeed: number?)
	local def = Materials[key]
	assert(def, `Unknown material key '{key}'`)
	part.Material = def.Material
	part.Color = if colorSeed then Palette.vary(def.Color, colorSeed) else def.Color
	if def.Variant then
		part.MaterialVariant = def.Variant
	end
	part.Reflectance = def.Reflectance or 0
end

return table.freeze(Library)
