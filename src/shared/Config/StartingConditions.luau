--!strict
-- Starting conditions for world generation. The free game always uses DEFAULT.
-- World generation must read ONLY from a validated StartingConditions table so that the
-- future Custom Settlement feature can supply different values without rewriting the core.
-- No purchasing or entitlement checks exist here; those are explicitly out of scope.

export type Climate = "Mild" | "Temperate" | "Harsh"
export type Terrain = "Valleys" | "Rolling" | "Mountains"
export type Difficulty = "Easy" | "Standard" | "Hard"

export type StartingConditions = {
	Version: number,
	Seed: number?, -- nil = random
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
}

local M = {}

M.CURRENT_VERSION = 1

local DEFAULT: StartingConditions = {
	Version = 1,
	Seed = nil,
	MapSizeCells = 512, -- PROVISIONAL, sized during Phase 2 performance testing
	Terrain = "Rolling",
	Climate = "Temperate",
	Difficulty = "Standard",
	StartingFamilies = 5,
	StartingResources = {
		Food = 600, Logs = 120, Stone = 60, Iron = 20, Firewood = 120, Tools = 20, Clothing = 20,
	},
	StartingSeeds = {},
	StartingLivestock = {},
	DisastersEnabled = true,
	DisasterFrequency = 1,
}
M.DEFAULT = table.freeze(DEFAULT)

-- Returns a validated copy, clamping out-of-range values. Server must call this on any input.
function M.validate(input: StartingConditions): StartingConditions
	local d = M.DEFAULT
	local out = table.clone(input) :: any
	out.Version = M.CURRENT_VERSION
	out.MapSizeCells = math.clamp(math.floor(input.MapSizeCells or d.MapSizeCells), 256, 1024)
	out.StartingFamilies = math.clamp(math.floor(input.StartingFamilies or d.StartingFamilies), 1, 20)
	out.DisasterFrequency = math.clamp(input.DisasterFrequency or 1, 0, 2)
	if out.Seed ~= nil then
		out.Seed = math.floor(out.Seed) % 2 ^ 31
	end
	return out
end

return table.freeze(M)
