--!strict
-- Starting conditions for world generation. The free game always uses DEFAULT.
-- World generation must read ONLY from a validated StartingConditions table so that the
-- future Custom Settlement feature can supply different values without rewriting the core.
-- No purchasing or entitlement checks exist here; those are explicitly out of scope.
--
-- Every world generator parameter lives in `World`. The `Terrain` preset fills in defaults and
-- any field set in `World` overrides the preset. `validate` clamps every field to the ranges in
-- WORLD_LIMITS, so a custom settlement screen can expose them as sliders with those ranges.

export type Climate = "Mild" | "Temperate" | "Harsh"
export type Terrain = "Valleys" | "Rolling" | "Mountains"
export type Difficulty = "Easy" | "Standard" | "Hard"

export type WorldSettings = {
	-- Land shape
	Relief: number, -- hill height multiplier (1 = hills up to about 16 m)
	HillScaleM: number, -- typical distance between hilltops, metres
	Roughness: number, -- how much small-scale bumpiness the hills carry
	MountainCoverage: number, -- share of the map given to mountains, 0..1
	MountainHeightM: number, -- peak height of mountain ranges above the plain
	BorderMountains: boolean, -- ring the map edge with mountains (rivers cut gaps through them)
	-- Water (all water sits at one level, y = 0, like Banished)
	RiverCount: number, -- rivers crossing the map; the second and third may join the first
	RiverWidthM: number,
	RiverMeander: number, -- 0 = nearly straight, 1 = strongly winding
	LakeCount: number,
	LakeRadiusM: number,
	-- Vegetation
	ForestCoverage: number, -- share of usable land that is forest, 0..1
	TreeSpacingM: number, -- average distance between trees inside a forest
	LoneTreeChance: number, -- chance of a lone tree at each forest-spacing point in open meadow
	-- Resources
	StoneDeposits: number,
	IronDeposits: number,
	-- Wildlife
	DeerHerds: number,
	HerdSizeMin: number,
	HerdSizeMax: number,
	-- Starting site
	StartClearingM: number, -- radius of the flattened, tree-free starting clearing
	GuaranteeStartResources: boolean, -- place 2 stone and 1 iron deposit near the start
}

export type StartingConditions = {
	Version: number,
	Seed: number?, -- nil = random (resolved on the server by `resolveSeed`)
	MapSizeCells: number, -- square edge length in 1 m grid cells
	Terrain: Terrain,
	Climate: Climate,
	Difficulty: Difficulty,
	StartingFamilies: number,
	StartingResources: { [string]: number },
	StartingSeeds: { string },
	StartingLivestock: { [string]: number },
	DisastersEnabled: boolean,
	DisasterFrequency: number, -- 0..2 multiplier
	World: WorldSettings,
}

local M = {}

M.CURRENT_VERSION = 3

-- The starts a player can choose. `homes`: the house every family already has, or nil for a start
-- with only the storage barn. `extra`: goods on top of StartingResources (housed families have
-- children sooner, so they eat more). Hard is not offered yet.
export type Start = { name: string, homes: string?, extra: { [string]: number }, blurb: string }
M.STARTS = table.freeze({
	Easy = table.freeze({ name = "Easy", homes = "ThatchHouse", extra = table.freeze({ Food = 600, Firewood = 40 }), blurb = "Every family has a thatch house, and the barn holds extra food." }),
	Standard = table.freeze({ name = "Medium", homes = nil, extra = table.freeze({}), blurb = "Only a stocked barn. Build homes before winter, or people will freeze." }),
} :: { [string]: Start })
M.START_ORDER = table.freeze({ "Easy", "Standard" })

-- Per-preset world defaults. "Rolling" is the free default.
local PRESETS: { [string]: WorldSettings } = {
	Rolling = {
		Relief = 1,
		HillScaleM = 140,
		Roughness = 0.45,
		MountainCoverage = 0.22,
		MountainHeightM = 45,
		BorderMountains = true,
		RiverCount = 1,
		RiverWidthM = 10,
		RiverMeander = 0.55,
		LakeCount = 2,
		LakeRadiusM = 18,
		ForestCoverage = 0.45,
		TreeSpacingM = 6,
		LoneTreeChance = 0.03,
		StoneDeposits = 14,
		IronDeposits = 8,
		DeerHerds = 6,
		HerdSizeMin = 3,
		HerdSizeMax = 6,
		StartClearingM = 32,
		GuaranteeStartResources = true,
	},
	Valleys = {
		Relief = 1.5,
		HillScaleM = 110,
		Roughness = 0.5,
		MountainCoverage = 0.32,
		MountainHeightM = 55,
		BorderMountains = true,
		RiverCount = 2,
		RiverWidthM = 9,
		RiverMeander = 0.7,
		LakeCount = 1,
		LakeRadiusM = 16,
		ForestCoverage = 0.5,
		TreeSpacingM = 6,
		LoneTreeChance = 0.02,
		StoneDeposits = 16,
		IronDeposits = 10,
		DeerHerds = 6,
		HerdSizeMin = 3,
		HerdSizeMax = 6,
		StartClearingM = 30,
		GuaranteeStartResources = true,
	},
	Mountains = {
		Relief = 1.7,
		HillScaleM = 120,
		Roughness = 0.55,
		MountainCoverage = 0.5,
		MountainHeightM = 75,
		BorderMountains = true,
		RiverCount = 1,
		RiverWidthM = 8,
		RiverMeander = 0.6,
		LakeCount = 3,
		LakeRadiusM = 14,
		ForestCoverage = 0.4,
		TreeSpacingM = 6,
		LoneTreeChance = 0.02,
		StoneDeposits = 22,
		IronDeposits = 16,
		DeerHerds = 4,
		HerdSizeMin = 2,
		HerdSizeMax = 5,
		StartClearingM = 28,
		GuaranteeStartResources = true,
	},
}
for _, p in PRESETS do
	table.freeze(p)
end
M.PRESETS = table.freeze(PRESETS)

-- Allowed range of every numeric world field: { min, max, integer? }.
M.WORLD_LIMITS = table.freeze({
	Relief = { 0, 2.5 },
	HillScaleM = { 40, 400 },
	Roughness = { 0.2, 0.7 },
	MountainCoverage = { 0, 0.8 },
	MountainHeightM = { 0, 100 },
	RiverCount = { 0, 3, true },
	RiverWidthM = { 4, 24 },
	RiverMeander = { 0, 1 },
	LakeCount = { 0, 8, true },
	LakeRadiusM = { 6, 40 },
	ForestCoverage = { 0, 0.85 },
	TreeSpacingM = { 3, 16 },
	LoneTreeChance = { 0, 0.2 },
	StoneDeposits = { 0, 80, true },
	IronDeposits = { 0, 60, true },
	DeerHerds = { 0, 30, true },
	HerdSizeMin = { 1, 12, true },
	HerdSizeMax = { 1, 16, true },
	StartClearingM = { 16, 60 },
} :: { [string]: { any } })

local DEFAULT: StartingConditions = {
	Version = 3,
	Seed = nil,
	MapSizeCells = 512, -- PROVISIONAL, sized during Phase 2 performance testing
	Terrain = "Rolling",
	Climate = "Temperate",
	Difficulty = "Easy",
	StartingFamilies = 5,
	StartingResources = {
		Food = 600, Logs = 120, Stone = 60, Iron = 20, Firewood = 120, Tools = 20, Clothing = 20,
	},
	StartingSeeds = { "Wheat", "Cabbage" }, -- crops the settlement can plant from the start
	StartingLivestock = {},
	DisastersEnabled = true,
	DisasterFrequency = 1,
	World = PRESETS.Rolling,
}
M.DEFAULT = table.freeze(DEFAULT)

local function validWorld(terrain: string, input: any): WorldSettings
	local preset = PRESETS[terrain] or PRESETS.Rolling
	local out = table.clone(preset) :: any
	if type(input) == "table" then
		for key, value in input do
			local limit = M.WORLD_LIMITS[key]
			if limit and type(value) == "number" and value == value then
				local v = math.clamp(value, limit[1], limit[2])
				out[key] = if limit[3] then math.floor(v + 0.5) else v
			elseif type(preset[key]) == "boolean" and type(value) == "boolean" then
				out[key] = value
			end
		end
	end
	if out.HerdSizeMax < out.HerdSizeMin then
		out.HerdSizeMax = out.HerdSizeMin
	end
	return table.freeze(out)
end

-- Returns a validated copy, clamping out-of-range values. Server must call this on any input.
-- Version 1 tables (no World) are migrated by taking the Terrain preset. Before version 3 nobody
-- started with seed, so an empty StartingSeeds from then gets the default seeds.
function M.validate(input: StartingConditions): StartingConditions
	local d = M.DEFAULT
	local out = table.clone(input) :: any
	local seeds = {}
	if type(input.StartingSeeds) == "table" then
		for _, name in input.StartingSeeds do
			if type(name) == "string" and #seeds < 16 then
				table.insert(seeds, name)
			end
		end
	end
	if #seeds == 0 and (input.Version or 1) < 3 then
		seeds = table.clone(d.StartingSeeds)
	end
	out.StartingSeeds = seeds
	out.Version = M.CURRENT_VERSION
	if PRESETS[out.Terrain] == nil then
		out.Terrain = d.Terrain
	end
	if M.STARTS[out.Difficulty] == nil then
		out.Difficulty = d.Difficulty
	end
	out.MapSizeCells = math.clamp(math.floor(input.MapSizeCells or d.MapSizeCells), 256, 1024)
	out.StartingFamilies = math.clamp(math.floor(input.StartingFamilies or d.StartingFamilies), 1, 20)
	out.DisasterFrequency = math.clamp(input.DisasterFrequency or 1, 0, 2)
	if out.Seed ~= nil then
		out.Seed = math.floor(out.Seed) % 2 ^ 31
	end
	-- An explicit World table overrides the preset; a missing one (version 1) means "preset only".
	-- DEFAULT.World is the Rolling preset itself, so a caller who changes Terrain but keeps
	-- DEFAULT.World still gets the new preset.
	local world = (input :: any).World
	if world == d.World then
		world = nil
	end
	out.World = validWorld(out.Terrain, world)
	return out
end

-- Fills in a random seed when none was chosen. Call on the server only.
function M.resolveSeed(conditions: StartingConditions, randomSeed: number): StartingConditions
	if conditions.Seed ~= nil then
		return conditions
	end
	local out = table.clone(conditions)
	out.Seed = math.floor(randomSeed) % 2 ^ 31
	return out
end

return table.freeze(M)
