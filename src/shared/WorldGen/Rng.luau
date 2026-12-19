--!strict
-- Deterministic pseudo-random numbers for world generation (Park-Miller minimal standard LCG).
-- Pure Luau with no Roblox API, so the same seed gives the same world in Studio, on live servers
-- and in offline tests. Each generation stage derives its own stream with `Rng.derive`, so adding
-- a stage or changing one stage's draws does not reshuffle the others.

export type Rng = {
	state: number,
	next: (self: Rng) -> number,
	range: (self: Rng, lo: number, hi: number) -> number,
	int: (self: Rng, lo: number, hi: number) -> number,
}

local MOD = 2147483647 -- 2^31 - 1
local MUL = 48271 -- MUL * MOD < 2^53, so every step is exact in a double

local Rng = {}
local methods = {}
methods.__index = methods

-- Uniform number in [0, 1).
function methods.next(self: Rng): number
	self.state = (self.state * MUL) % MOD
	return (self.state - 1) / (MOD - 1)
end

function methods.range(self: Rng, lo: number, hi: number): number
	return lo + (hi - lo) * self:next()
end

-- Uniform integer in [lo, hi].
function methods.int(self: Rng, lo: number, hi: number): number
	return lo + math.floor(self:next() * (hi - lo + 1))
end

function Rng.new(seed: number): Rng
	local s = math.floor(math.abs(seed)) % (MOD - 1) + 1
	local self = setmetatable({ state = s }, methods) :: any
	-- Warm up: Park-Miller's first outputs track the seed closely.
	for _ = 1, 4 do
		self:next()
	end
	return self
end

-- A new seed for a named stage, derived from the world seed.
function Rng.derive(seed: number, salt: number): number
	local s = (math.floor(math.abs(seed)) % (MOD - 1) + 1 + salt * 7919) % (MOD - 1) + 1
	for _ = 1, 3 do
		s = (s * MUL) % MOD
	end
	return s
end

return table.freeze(Rng)
