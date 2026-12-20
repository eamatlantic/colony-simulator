--!strict
-- Seeded 2D gradient (Perlin) noise and fractal sums. Pure Luau so results do not depend on
-- Roblox's math.noise implementation and can be tested offline.

local Rng = require(script.Parent.Rng)

export type Noise2 = (x: number, y: number) -> number

local Noise = {}

local GX = { 1, -1, 1, -1, 1, -1, 0, 0 }
local GY = { 1, 1, -1, -1, 0, 0, 1, -1 }

-- Returns a noise function with output roughly in [-1, 1] and features about 1 unit apart.
function Noise.perlin(seed: number): Noise2
	local rng = Rng.new(seed)
	local perm = table.create(512, 0)
	for i = 1, 256 do
		perm[i] = i - 1
	end
	for i = 256, 2, -1 do
		local j = rng:int(1, i)
		perm[i], perm[j] = perm[j], perm[i]
	end
	for i = 257, 512 do
		perm[i] = perm[i - 256]
	end
	local floor = math.floor

	return function(x: number, y: number): number
		local xi, yi = floor(x), floor(y)
		local xf, yf = x - xi, y - yi
		xi %= 256
		yi %= 256
		local u = xf * xf * xf * (xf * (xf * 6 - 15) + 10)
		local v = yf * yf * yf * (yf * (yf * 6 - 15) + 10)
		local a, b = perm[xi + 1], perm[xi + 2]
		local aa, ab = perm[a + yi + 1] % 8 + 1, perm[a + yi + 2] % 8 + 1
		local ba, bb = perm[b + yi + 1] % 8 + 1, perm[b + yi + 2] % 8 + 1
		local n00 = GX[aa] * xf + GY[aa] * yf
		local n10 = GX[ba] * (xf - 1) + GY[ba] * yf
		local n01 = GX[ab] * xf + GY[ab] * (yf - 1)
		local n11 = GX[bb] * (xf - 1) + GY[bb] * (yf - 1)
		local nx0 = n00 + (n10 - n00) * u
		local nx1 = n01 + (n11 - n01) * u
		return (nx0 + (nx1 - nx0) * v) * 1.41
	end
end

-- Fractal Brownian motion: octaves of noise, each `lacunarity` times finer and `gain` times weaker.
-- Normalised so the output stays roughly in [-1, 1].
function Noise.fbm(n: Noise2, x: number, y: number, octaves: number, gain: number): number
	local sum, amp, norm, f = 0, 1, 0, 1
	for o = 1, octaves do
		sum += n(x * f + o * 17.31, y * f - o * 9.17) * amp
		norm += amp
		amp *= gain
		f *= 2.03
	end
	return sum / norm
end

-- Ridged noise: sharp crests where the base noise crosses zero, for mountain ranges. Output in [0, 1].
function Noise.ridged(n: Noise2, x: number, y: number, octaves: number, gain: number): number
	local sum, amp, norm, f, weight = 0, 1, 0, 1, 1
	for o = 1, octaves do
		local r = 1 - math.abs(n(x * f + o * 31.7, y * f + o * 11.3))
		r *= r
		sum += r * amp * weight
		norm += amp
		weight = math.clamp(r * 1.5, 0, 1) -- detail concentrates on the ridges
		amp *= gain
		f *= 2.1
	end
	return sum / norm
end

return table.freeze(Noise)
