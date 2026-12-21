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

local MAX_SLOPE = 1.7 -- rise per metre (about 60 degrees); steeper ground is cut back

-- In-place two-pass chamfer: every cell becomes min(itself, neighbour + step) (diagonals
-- step * sqrt 2), out-of-map neighbours ignored. Used for distances and slope limits.
function WorldGen.chamfer(field: { number }, n: number, step: number)
	local o, d = step, step * math.sqrt(2)
	for iz = 0, n - 1 do
		for ix = 0, n - 1 do
			local i = iz * n + ix + 1
			local v = field[i]
			if ix > 0 then
				v = math.min(v, field[i - 1] + o)
			end
			if iz > 0 then
				v = math.min(v, field[i - n] + o)
				if ix > 0 then
					v = math.min(v, field[i - n - 1] + d)
				end
				if ix < n - 1 then
					v = math.min(v, field[i - n + 1] + d)
				end
			end
			field[i] = v
		end
	end
	for iz = n - 1, 0, -1 do
		for ix = n - 1, 0, -1 do
			local i = iz * n + ix + 1
			local v = field[i]
			if ix < n - 1 then
				v = math.min(v, field[i + 1] + o)
			end
			if iz < n - 1 then
				v = math.min(v, field[i + n] + o)
				if ix < n - 1 then
					v = math.min(v, field[i + n + 1] + d)
				end
				if ix > 0 then
					v = math.min(v, field[i + n - 1] + d)
				end
			end
			field[i] = v
		end
	end
end

-- In-place separable box blur with the given radius in cells (edges clamp).
function WorldGen.blur(field: { number }, n: number, radius: number)
	local tmp = table.create(n * n, 0)
	local w = 2 * radius + 1
	for pass = 1, 2 do
		local src, dst = if pass == 1 then field else tmp, if pass == 1 then tmp else field
		for a = 0, n - 1 do
			local sum = 0
			local function at(b: number): number
				b = math.clamp(b, 0, n - 1)
				return if pass == 1 then src[a * n + b + 1] else src[b * n + a + 1]
			end
			for b = -radius, radius do
				sum += at(b)
			end
			for b = 0, n - 1 do
				if pass == 1 then
					dst[a * n + b + 1] = sum / w
				else
					dst[b * n + a + 1] = sum / w
				end
				sum += at(b + radius + 1) - at(b - radius)
			end
		end
	end
end

-- Cuts back ground that rises faster than maxSlope (rise per metre) above its neighbours.
-- Only ever lowers ground.
function WorldGen.limitSlope(height: { number }, n: number, cellM: number, maxSlope: number)
	WorldGen.chamfer(height, n, cellM * maxSlope)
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
	-- Mountain cores (interior ranges and the border band), then each cell's distance inside a
	-- core. Height ramps up over `ramp` metres from a core's edge, so slopes stay climbable-looking
	-- however tall the mountains are.
	local mountain = table.create(n * n, 0)
	local hasMountains = s.MountainCoverage > 0 and s.MountainHeightM > 0
	local ramp = math.max(25, s.MountainHeightM * 0.8)
	local band = math.max((0.03 + 0.09 * s.MountainCoverage) * sizeM, ramp * 1.2) -- border band width, metres
	for iz = 0, n - 1 do
		local z = -half + (iz + 0.5) * cellM
		for ix = 0, n - 1 do
			local x = -half + (ix + 0.5) * cellM
			local i = iz * n + ix + 1
			local core = hasMountains and interiorShare > 0 and interiorRaw[i] > interiorThr
			if hasMountains and s.BorderMountains and not core then
				local edge = half - math.max(math.abs(x), math.abs(z))
				core = edge + Noise.fbm(maskN, x / 90 + 50, z / 90 - 20, 3, 0.55) * band * 0.6 < band
			end
			mountain[i] = if core then 1e9 else 0
		end
	end
	WorldGen.chamfer(mountain, n, cellM)
	-- Noise on the distance breaks up the straight, eight-sided contours a chamfer distance gives,
	-- and a blur rounds what is left.
	for iz = 0, n - 1 do
		local z = -half + (iz + 0.5) * cellM
		for ix = 0, n - 1 do
			local x = -half + (ix + 0.5) * cellM
			local i = iz * n + ix + 1
			local wobble = 0.7 + 0.6 * (Noise.fbm(maskN, x / 45 - 30, z / 45 + 70, 2, 0.5) * 0.5 + 0.5)
			mountain[i] = smoothstep(0, ramp, mountain[i] * wobble)
		end
	end
	WorldGen.blur(mountain, n, 4)
	WorldGen.blur(mountain, n, 4)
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
				local ridge = Noise.ridged(ridgeN, x / 180, z / 180, 4, 0.45)
				h += s.MountainHeightM * m * (0.35 + 0.65 * ridge)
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
	WorldGen.limitSlope(height, n, cellM, MAX_SLOPE)
	for i = 1, n * n do
		if waterDist[i] >= 0 and height[i] < 0.4 then
			height[i] = 0.4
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
			if waterDist[i] >= 3 and slope[i] < 0.85 and mountain[i] < 0.5 then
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
		BaseDeposits = 0,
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
	world.BaseDeposits = #world.Deposits
	Placement.moreDeposits(world, slope, s)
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
	local steep = 0
	for i = 1, n * n do
		if slope[i] > 1.2 then
			steep += 1
		end
	end
	stats.SteepShare = steep / (n * n) -- ground steeper than about 50 degrees
	stats.MaxSlope = quantile(slope, 1, 1)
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
