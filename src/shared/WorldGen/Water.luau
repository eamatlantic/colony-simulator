--!strict
-- Rivers and lakes: layout from the seed, then a signed distance field (metres to the nearest
-- water edge, negative under water) that the height stage uses to carve channels and valleys.
-- All water sits at one level (y = 0); rivers do not slope, like Banished.

local Rng = require(script.Parent.Rng)
local Noise = require(script.Parent.Noise)
local Types = require(script.Parent.Types)

type Point = Types.Point
type River = Types.River
type Lake = Types.Lake
type Settings = Types.Settings

local Water = {}

Water.FAR = 1e9 -- distance value meaning "no water anywhere near"
local EXACT_MARGIN = 10 -- metres beyond a water edge measured exactly; further out is propagated

local function chaikin(pts: { Point }, iterations: number): { Point }
	for _ = 1, iterations do
		local out = { pts[1] }
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			table.insert(out, { x = a.x * 0.75 + b.x * 0.25, z = a.z * 0.75 + b.z * 0.25 })
			table.insert(out, { x = a.x * 0.25 + b.x * 0.75, z = a.z * 0.25 + b.z * 0.75 })
		end
		table.insert(out, pts[#pts])
		pts = out
	end
	return pts
end

-- Point on a map side: 0 = west (-x), 1 = east (+x), 2 = north (-z), 3 = south (+z). t in [0, 1].
local function edgePoint(side: number, t: number, half: number): Point
	local along = -half + 2 * half * t
	if side == 0 then
		return { x = -half, z = along }
	elseif side == 1 then
		return { x = half, z = along }
	elseif side == 2 then
		return { x = along, z = -half }
	end
	return { x = along, z = half }
end

-- A winding path from a to b. Offsets taper to zero at both ends so the river meets its endpoints.
local function windingPath(noise: Noise.Noise2, a: Point, b: Point, meander: number, lane: number): { Point }
	local dx, dz = b.x - a.x, b.z - a.z
	local len = math.sqrt(dx * dx + dz * dz)
	local px, pz = -dz / len, dx / len
	local n = math.max(6, math.floor(len / 36))
	local pts = { a }
	for i = 1, n - 1 do
		local t = i / n
		local off = Noise.fbm(noise, t * n * 0.42, lane * 13.7, 2, 0.5) * meander * len * 0.22 * math.sin(math.pi * t) ^ 0.6
		table.insert(pts, { x = a.x + dx * t + px * off, z = a.z + dz * t + pz * off })
	end
	table.insert(pts, b)
	return chaikin(pts, 3)
end

local function extendEnds(pts: { Point }, by: number, startOnly: boolean)
	local function push(i: number, j: number)
		local a, b = pts[i], pts[j]
		local dx, dz = a.x - b.x, a.z - b.z
		local l = math.max(1e-6, math.sqrt(dx * dx + dz * dz))
		pts[i] = { x = a.x + dx / l * by, z = a.z + dz / l * by }
	end
	push(1, 2)
	if not startOnly then
		push(#pts, #pts - 1)
	end
end

local function distToPath(p: Point, pts: { Point }): number
	local best = math.huge
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local abx, abz = b.x - a.x, b.z - a.z
		local t = math.clamp(((p.x - a.x) * abx + (p.z - a.z) * abz) / (abx * abx + abz * abz), 0, 1)
		local ex, ez = p.x - (a.x + abx * t), p.z - (a.z + abz * t)
		best = math.min(best, math.sqrt(ex * ex + ez * ez))
	end
	return best
end

-- Lake radius at angle theta: a lumpy circle so lakes are not perfect discs.
function Water.lakeRadius(lake: Lake, theta: number): number
	local wobble = math.sin(theta * 2 + lake.phase) * 0.16 + math.sin(theta * 3 + lake.phase * 1.7) * 0.1
	return lake.radiusM * (1 + wobble)
end

-- mountainAt(x, z) returns the mountain mask (0..1); lakes are only placed where it is low.
function Water.layout(seed: number, sizeM: number, s: Settings, mountainAt: (number, number) -> number): ({ River }, { Lake })
	local rng = Rng.new(Rng.derive(seed, 21))
	local noise = Noise.perlin(Rng.derive(seed, 22))
	local half = sizeM / 2
	local rivers: { River } = {}

	for k = 1, s.RiverCount do
		local main = if #rivers > 0 then rivers[rng:int(1, #rivers)] else nil
		local width = s.RiverWidthM * (0.9 + rng:next() * 0.2)
		if main then
			-- Every river after the first is a tributary: from a side edge to a point on an earlier
			-- river, so rivers branch instead of crossing.
			local horizontal = math.abs(main.points[#main.points].x - main.points[1].x) > math.abs(main.points[#main.points].z - main.points[1].z)
			local side = if horizontal then rng:int(2, 3) else rng:int(0, 1)
			local a = edgePoint(side, rng:range(0.2, 0.8), half)
			local b = main.points[math.floor(#main.points * rng:range(0.3, 0.7))]
			local pts = windingPath(noise, a, b, s.RiverMeander, k)
			extendEnds(pts, 24, true)
			table.insert(rivers, { points = pts, widthM = width * 0.65, tributary = true })
		else
			local horizontal = rng:next() < 0.5
			local sa = if horizontal then 0 else 2
			local a = edgePoint(sa, rng:range(0.25, 0.75), half)
			local b = edgePoint(sa + 1, rng:range(0.25, 0.75), half)
			if rng:next() < 0.5 then
				a, b = b, a
			end
			local pts = windingPath(noise, a, b, s.RiverMeander, k)
			extendEnds(pts, 24, false)
			table.insert(rivers, { points = pts, widthM = width, tributary = false })
		end
	end

	local lakes: { Lake } = {}
	for _ = 1, s.LakeCount do
		for _ = 1, 60 do
			local r = s.LakeRadiusM * rng:range(0.75, 1.25)
			local c = { x = rng:range(-half * 0.68, half * 0.68), z = rng:range(-half * 0.68, half * 0.68) }
			local ok = mountainAt(c.x, c.z) < 0.05
			for k = 0, 7 do
				local a = k / 8 * math.pi * 2
				if mountainAt(c.x + math.cos(a) * r * 1.6, c.z + math.sin(a) * r * 1.6) > 0.05 then
					ok = false
				end
			end
			for _, river in rivers do
				if distToPath(c, river.points) < r * 1.3 + river.widthM / 2 + 24 then
					ok = false
					break
				end
			end
			for _, other in lakes do
				if ok and math.sqrt((c.x - other.x) ^ 2 + (c.z - other.z) ^ 2) < (r + other.radiusM) * 1.3 + 30 then
					ok = false
				end
			end
			if ok then
				table.insert(lakes, { x = c.x, z = c.z, radiusM = r, phase = rng:range(0, math.pi * 2) })
				break
			end
		end
	end
	return rivers, lakes
end

-- Signed distance (m) from every cell centre to the nearest water edge. Exact within EXACT_MARGIN
-- of the water, then spread outward with a two-pass chamfer transform (within about 8 %).
function Water.distanceField(n: number, cellM: number, sizeM: number, rivers: { River }, lakes: { Lake }): { number }
	local half = sizeM / 2
	local field = table.create(n * n, Water.FAR)
	local function cellRange(lo: number, hi: number): (number, number)
		return math.max(0, math.floor((lo + half) / cellM)), math.min(n - 1, math.ceil((hi + half) / cellM))
	end

	for _, river in rivers do
		local hw = river.widthM / 2
		local reach = hw + EXACT_MARGIN
		local pts = river.points
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local abx, abz = b.x - a.x, b.z - a.z
			local ab2 = abx * abx + abz * abz
			local x0, x1 = cellRange(math.min(a.x, b.x) - reach, math.max(a.x, b.x) + reach)
			local z0, z1 = cellRange(math.min(a.z, b.z) - reach, math.max(a.z, b.z) + reach)
			for iz = z0, z1 do
				local z = -half + (iz + 0.5) * cellM
				local row = iz * n + 1
				for ix = x0, x1 do
					local x = -half + (ix + 0.5) * cellM
					local t = math.clamp(((x - a.x) * abx + (z - a.z) * abz) / ab2, 0, 1)
					local ex, ez = x - (a.x + abx * t), z - (a.z + abz * t)
					local d = math.sqrt(ex * ex + ez * ez) - hw
					local idx = row + ix
					if d < field[idx] then
						field[idx] = d
					end
				end
			end
		end
	end

	for _, lake in lakes do
		local reach = lake.radiusM * 1.3 + EXACT_MARGIN
		local x0, x1 = cellRange(lake.x - reach, lake.x + reach)
		local z0, z1 = cellRange(lake.z - reach, lake.z + reach)
		for iz = z0, z1 do
			local z = -half + (iz + 0.5) * cellM
			for ix = x0, x1 do
				local x = -half + (ix + 0.5) * cellM
				local dx, dz = x - lake.x, z - lake.z
				local d = math.sqrt(dx * dx + dz * dz) - Water.lakeRadius(lake, math.atan2(dz, dx))
				local idx = iz * n + ix + 1
				if d < EXACT_MARGIN and d < field[idx] then
					field[idx] = d
				end
			end
		end
	end

	-- Only exact values near the water seed the propagation.
	for i = 1, n * n do
		if field[i] > EXACT_MARGIN then
			field[i] = Water.FAR
		end
	end
	local diag = cellM * math.sqrt(2)
	for iz = 0, n - 1 do -- forward pass
		for ix = 0, n - 1 do
			local i = iz * n + ix + 1
			local v = field[i]
			if ix > 0 then
				v = math.min(v, field[i - 1] + cellM)
			end
			if iz > 0 then
				v = math.min(v, field[i - n] + cellM)
				if ix > 0 then
					v = math.min(v, field[i - n - 1] + diag)
				end
				if ix < n - 1 then
					v = math.min(v, field[i - n + 1] + diag)
				end
			end
			field[i] = v
		end
	end
	for iz = n - 1, 0, -1 do -- backward pass
		for ix = n - 1, 0, -1 do
			local i = iz * n + ix + 1
			local v = field[i]
			if ix < n - 1 then
				v = math.min(v, field[i + 1] + cellM)
			end
			if iz < n - 1 then
				v = math.min(v, field[i + n] + cellM)
				if ix < n - 1 then
					v = math.min(v, field[i + n + 1] + diag)
				end
				if ix > 0 then
					v = math.min(v, field[i + n - 1] + diag)
				end
			end
			field[i] = v
		end
	end
	return field
end

return table.freeze(Water)
