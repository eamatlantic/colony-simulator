--!strict
-- Master colour palette. Single source of truth for every world and UI colour.
-- Values are reference targets, not mandatory flat colours: use Palette.vary()
-- for controlled variation. Do not hardcode Color3 values anywhere else.

local Palette = {}

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

Palette.Architecture = table.freeze({
	Walnut = hex("#49372B"),
	Oak = hex("#806344"),
	Timber = hex("#A58B68"),
	Thatch = hex("#B9A46C"),
	Plaster = hex("#D5C7A9"),
	Daub = hex("#A8946F"), -- wattle-and-daub, Thatch House walls (draft)
	Shingle = hex("#5E5246"), -- weathered board roofs: storage buildings only
	Burlap = hex("#9C8662"), -- grain sacks
})

Palette.Vegetation = table.freeze({
	Pine = hex("#344B35"),
	Forest = hex("#526744"),
	Moss = hex("#788253"),
	Grass = hex("#909B65"),
	Wheat = hex("#C3AD69"),
	BirchLeaf = hex("#8C9A55"),
	Bark = hex("#4A3D31"),
	BirchBark = hex("#D6D0C2"),
	Underbrush = hex("#465A3A"),
})

Palette.Terrain = table.freeze({
	Earth = hex("#75634B"),
	Road = hex("#AA9678"),
	Stone = hex("#85847A"),
	Iron = hex("#535A58"),
	Water = hex("#64858B"),
})

Palette.Clothing = table.freeze({
	Linen = hex("#C9C0A8"),
	Leather = hex("#76513B"),
	Burgundy = hex("#79483F"),
	Indigo = hex("#536477"),
	Olive = hex("#656B48"),
})

Palette.Skin = table.freeze({
	Light = hex("#D9B494"),
	Medium = hex("#B5835E"),
	Deep = hex("#73503A"),
	Hair = hex("#3E2E22"),
})

Palette.UI = table.freeze({
	DarkWalnut = hex("#35271E"),
	WeatheredOak = hex("#795A3D"),
	AgedParchment = hex("#E4D5B4"),
	AntiqueBrass = hex("#AD9057"),
	ForestGreen = hex("#4B5B3D"),
	OxideRed = hex("#8D4136"),
})

-- Placement feedback colours. Always paired with an icon or text (never colour alone).
Palette.Placement = table.freeze({
	Valid = hex("#5E8A4A"),
	NeedsClearing = hex("#C9A23F"),
	Invalid = hex("#A2463A"),
	ValidWater = hex("#4F7C94"),
})

-- Controlled variation: shifts value (brightness) and saturation by a small,
-- deterministic amount so repeated assets do not look copy-pasted.
-- `seed` should be stable per instance (e.g. hash of its id) so saves look identical on reload.
local MAX_VALUE_SHIFT = 0.06
local MAX_SAT_SHIFT = 0.05

function Palette.vary(base: Color3, seed: number, strength: number?): Color3
	local s = math.clamp(strength or 1, 0, 1)
	local rng = Random.new(seed)
	local h, sat, v = base:ToHSV()
	local dv = (rng:NextNumber() * 2 - 1) * MAX_VALUE_SHIFT * s
	local ds = (rng:NextNumber() * 2 - 1) * MAX_SAT_SHIFT * s
	return Color3.fromHSV(h, math.clamp(sat + ds, 0, 1), math.clamp(v + dv, 0, 1))
end

return table.freeze(Palette)
