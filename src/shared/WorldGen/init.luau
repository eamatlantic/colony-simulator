--!strict
-- World generator: StartingConditions in, World data out. Pure Luau (no Instances, no Roblox
-- random or noise), deterministic: same seed + same conditions = same world.
-- Pipeline: water layout -> water distance field -> heights (hills, mountains, valleys, channels)
-- -> forest mask -> starting site + clearing -> surfaces -> deposits -> trees -> wildlife.
-- Writing terrain and spawning models is the server's job (WorldGenerationService).

local Types = require(script.Types)
local Rng = require(script.Rng)
local Noise = require(script.Noise)
local Water = require(script.Water)
local Grid = require(script.Grid)
local Placement = require(script.Placement)

export type World = Types.World
export type Settings = Types.Settings

local WorldGen = {}

WorldGen.VERSION = "0.1.0"
WorldGen.Surface = Placement.Surface

local function smoothstep(e0: number, e1: number, x: number): number
	local t = math.clamp((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Value at quantile q (0..1) of the numbers in `values` (sampled every `stride` for speed).
local function quantile(values: { number }, q: number, stride: number): number
	local sample = {}
	for i = 1, #values, stride do
		table.insert(sample, values[i])
	end
	if #sample == 0 then
		return 0
	end
	table.sort(sample)
	return sample[math.clamp(math.floor(q * #sample) + 1, 1, #sample)]
end

-- Rise per metre at every cell (central differences).
function WorldGen.slopes(height: { number }, n: number, cellM: number): { number }
	local out = table.create(n * n, 0)
	for iz = 0, n - 1 do
		for ix = 0, n - 1 do
			local i = iz * n + ix + 1
			local l = if ix > 0 then height[i - 1] else height[i]
			local r = if ix < n - 1 then height[i + 1] else height[i]
			local u = if iz > 0 then height[i - n] else height[i]
			local d = if iz < n - 1 then height[i + n] else height[i]
			local gx = (r - l) / (2 * cellM)
			local gz = (d - u) / (2 * cellM)
			out[i] = math.sqrt(gx * gx + gz * gz)
		end
	end
	return out
end

export type Options = {
	CellM: number?, -- heightmap cell size in metres (default 2)
}

-- conditions must already be validated and have a Seed (StartingConditions.validate / resolveSeed).
function WorldGen.generate(conditions: any, options: Options?): World
	local seed = conditions.Seed
	assert(type(seed) == "number", "WorldGen.generate needs a resolved Seed")
	local s: Settings = conditions.World
	assert(type(s) == "table", "WorldGen.generate needs validated World settings")
	local opts = options or {}
	local cellM = opts.CellM or 2
	local sizeM = conditions.MapSizeCells -- grid cells are 1 m, so cells = metres
	local n = math.floor(sizeM / cellM)
	local half = sizeM / 2
	local stats: { [string]: number } = {}
	local t0 = os.clock()
	local function lap(name: string)
		local t = os.clock()
		stats["Time_" .. name] = t - t0
		t0 = t
	end

	-- Mountain mask: a band round the map edge plus interior ranges. Interior ranges take the
	-- highest values of a low-frequency noise so their share of the map follows MountainCoverage.
	local maskN = Noise.perlin(Rng.derive(seed, 11))
	local interiorRaw = table.create(n * n, 0)
	for iz = 0, n - 1 do
		local z = -half + (iz + 0.5) * cellM
		for ix = 0, n - 1 do
			local x = -half + (ix + 0.5) * cellM
			interiorRaw[iz * n + ix + 1] = Noise.fbm(maskN, x / 230, z / 230, 3, 0.5)
		end
	end
	local interiorShare = s.MountainCoverage * (if s.BorderMountains then 0.45 else 1)
	local interiorThr = quantile(interiorRaw, 1 - interiorShare, 7)
	local band = 0.03 + 0.12 * s.MountainCoverage -- border band width as a share of the map
	local mountain = table.create(n * n, 0)
	for iz = 0, n - 1 do
		local z = -half + (iz + 0.5) * cellM
		for ix = 0, n - 1 do
			local x = -half + (ix + 0.5) * cellM
			local i = iz * n + ix + 1
			local m = 0
			if interiorShare > 0 then
				m = smoothstep(interiorThr, interiorThr + 0.12, interiorRaw[i])
			end
			if s.BorderMountains and s.MountainCoverage > 0 then
				local edge = (half - math.max(math.abs(x), math.abs(z))) / sizeM
				local warp = Noise.fbm(maskN, x / 90 + 50, z / 90 - 20, 3, 0.55) * band * 0.9
				m = math.max(m, 1 - smoothstep(0, band, edge + warp))
			end
			mountain[i] = m
		end
	end
	lap("Mountains")

	-- Water next: the land is shaped around it.
	-- Lakes stay out of the mountains.
	local function mountainAt(x: number, z: number): number
		local ix = math.clamp(math.floor((x + half) / cellM), 0, n - 1)
		local iz = math.clamp(math.floor((z + half) / cellM), 0, n - 1)
		return mountain[iz * n + ix + 1]
	end
	local rivers, lakes = Water.layout(seed, sizeM, s, mountainAt)
	local waterDist = Water.distanceField(n, cellM, sizeM, rivers, lakes)
	lap("Water")

	-- Heights.
	local hillN = Noise.perlin(Rng.derive(seed, 12))
	local ridgeN = Noise.perlin(Rng.derive(seed, 13))
	local detailN = Noise.perlin(Rng.derive(seed, 14))
	local height = table.create(n * n, 0)
	local hillAmp = 16 * s.Relief
	for iz = 0, n - 1 do
		local z = -half + (iz + 0.5) * cellM
		for ix = 0, n - 1 do
			local x = -half + (ix + 0.5) * cellM
			local i = iz * n + ix + 1
			local h01 = math.clamp(Noise.fbm(hillN, x / s.HillScaleM, z / s.HillScaleM, 5, s.Roughness) * 0.75 + 0.5, 0, 1)
			local h = h01 ^ 1.6 * hillAmp + 0.8
			local m = mountain[i]
			if m > 0 then
				local ridge = Noise.ridged(ridgeN, x / 140, z / 140, 5, 0.5)
				h += s.MountainHeightM * m ^ 1.3 * (0.3 + 0.7 * ridge)
			end
			h += detailN(x / 9, z / 9) * 0.25

			-- River and lake valleys: the ground eases down to a low floor near water. Taller ground
			-- gets a wider valley so the sides stay walkable.
			local wd = waterDist[i]
			if wd < 400 then
				local reach = 14 + h * 1.1
				local v = 1 - smoothstep(1, reach, wd)
				local floor = 0.7 + detailN(x / 31, z / 31) * 0.25
				h += (floor - h) * v
			end
			if wd < 0 then
				h = -math.min(2.4, 0.5 + -wd * 0.6) -- channel or lake bed below the water line (0)
			else
				h = math.max(h, 0.4) -- dry land never dips below the water line
			end
			height[i] = h
		end
	end
	lap("Heights")

	-- Forest mask (before the starting site so the site can prefer nearby woods).
	local slope = WorldGen.slopes(height, n, cellM)
	local forestN = Noise.perlin(Rng.derive(seed, 15))
	local forestRaw = table.create(n * n, -math.huge)
	local eligible = {}
	for iz = 0, n - 1 do
		local z = -half + (iz + 0.5) * cellM
		for ix = 0, n - 1 do
			local x = -half + (ix + 0.5) * cellM
			local i = iz * n + ix + 1
			if waterDist[i] >= 3 and slope[i] < 0.85 and mountain[i] < 0.7 then
				local f = Noise.fbm(forestN, x / 110, z / 110, 4, 0.5)
					+ 0.25 * (1 - smoothstep(4, 60, waterDist[i])) -- woods thicken near water
					- 0.6 * math.max(0, slope[i] - 0.4)
					- 0.5 * mountain[i]
				forestRaw[i] = f
				table.insert(eligible, f)
			end
		end
	end
	local forestThr = if s.ForestCoverage > 0 then quantile(eligible, 1 - s.ForestCoverage, 3) else math.huge
	local forest = table.create(n * n, -math.huge) -- margin above the forest threshold (> 0 = forest)
	for i = 1, n * n do
		forest[i] = forestRaw[i] - forestThr
	end
	lap("Forest")

	local world: World = {
		Seed = seed,
		SizeM = sizeM,
		CellM = cellM,
		N = n,
		WaterLevelM = 0,
		Height = height,
		Surface = {},
		WaterDist = waterDist,
		Mountain = mountain,
		Rivers = rivers,
		Lakes = lakes,
		Trees = {},
		Deposits = {},
		Herds = {},
		StartSite = { x = 0, z = 0, radiusM = s.StartClearingM, heightM = 0 },
		Stats = stats,
	}

	world.StartSite = Placement.chooseStart(world, slope, forest, s)
	Placement.flattenStart(world)
	slope = WorldGen.slopes(height, n, cellM)
	lap("StartSite")

	world.Surface = Placement.surfaces(world, slope, forest, s)
	world.Deposits = Placement.deposits(world, slope, s)
	world.Trees = Placement.trees(world, slope, forest, s)
	world.Herds = Placement.herds(world, slope, forest, s)
	lap("Placement")

	-- Summary numbers for tests and tuning.
	local water, rock, forested, maxH = 0, 0, 0, 0
	for i = 1, n * n do
		local surf = world.Surface[i]
		if waterDist[i] < 0 then
			water += 1
		elseif surf == WorldGen.Surface.Rock then
			rock += 1
		elseif surf == WorldGen.Surface.Forest then
			forested += 1
		end
		maxH = math.max(maxH, height[i])
	end
	stats.WaterShare = water / (n * n)
	stats.RockShare = rock / (n * n)
	stats.ForestFloorShare = forested / (n * n)
	stats.MaxHeightM = maxH
	stats.Trees = #world.Trees
	stats.Deposits = #world.Deposits
	stats.Herds = #world.Herds
	return world
end

-- Ground height (m) at any point, bilinear between cell centres.
WorldGen.heightAt = Grid.heightAt
-- Index of the cell containing a point.
WorldGen.cellAt = Grid.cellAt

return table.freeze(WorldGen)
