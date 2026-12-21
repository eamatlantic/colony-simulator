--!strict
-- Starting site, surface classes, resource deposits, trees and wildlife herds.
-- Each stage draws from its own derived random stream (see Rng.derive).

local Types = require(script.Parent.Types)
local Rng = require(script.Parent.Rng)
local Grid = require(script.Parent.Grid)

type World = Types.World
type Settings = Types.Settings
type Tree = Types.Tree
type Deposit = Types.Deposit
type Herd = Types.Herd
type StartSite = Types.StartSite

local Placement = {}

-- Surface ids stored in World.Surface. The terrain writer maps them to terrain materials.
Placement.Surface = table.freeze({
	Grass = 1,
	Forest = 2, -- forest floor
	Rock = 3,
	Mud = 4, -- river and lake banks
	Shore = 5, -- bare earth just above the banks
	Bed = 6, -- under water
})
local S = Placement.Surface

local ROCK_SLOPE = 0.85 -- rise per metre (about 40 degrees) above which ground is bare rock
local TAU = math.pi * 2

local function smoothstep(e0: number, e1: number, x: number): number
	local t = math.clamp((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function inMap(world: World, x: number, z: number, margin: number): boolean
	local h = world.SizeM / 2 - margin
	return x >= -h and x <= h and z >= -h and z <= h
end

-- Picks the starting site: flat, dry ground a short walk from water and woods, away from
-- mountains and map edges, preferring the middle of the map.
function Placement.chooseStart(world: World, slope: { number }, forest: { number }, s: Settings): StartSite
	local r = s.StartClearingM
	local half = world.SizeM / 2
	local hasWater = #world.Rivers + #world.Lakes > 0
	local best, bestScore = nil :: StartSite?, -math.huge
	local fallback, fallbackScore = nil :: StartSite?, -math.huge
	local step = 8
	for z = -half * 0.6, half * 0.6, step do
		for x = -half * 0.6, half * 0.6, step do
			local c = Grid.cellAt(world, x, z)
			local wd = world.WaterDist[c]
			if wd >= r + 6 and slope[c] < 0.3 and world.Mountain[c] < 0.15 then
				local hc = world.Height[c]
				local maxDev, dry = 0, true
				for k = 0, 15 do
					local a = k / 16 * TAU
					local rr = if k % 2 == 0 then r else r * 0.5
					local px, pz = x + math.cos(a) * rr, z + math.sin(a) * rr
					local pc = Grid.cellAt(world, px, pz)
					if world.WaterDist[pc] < 4 then
						dry = false
						break
					end
					maxDev = math.max(maxDev, math.abs(world.Height[pc] - hc))
				end
				if dry then
					local woods = 0
					for k = 0, 23 do
						local a = k / 24 * TAU
						local rr = r + 15 + (k % 3) * 20
						if forest[Grid.cellAt(world, x + math.cos(a) * rr, z + math.sin(a) * rr)] > 0 then
							woods += 1
						end
					end
					local centre = math.sqrt(x * x + z * z) / half
					local score = -maxDev * 1.5 + woods / 24 * 3 - centre * 1.5
					local site = { x = x, z = z, radiusM = r, heightM = hc }
					if score > fallbackScore then
						fallback, fallbackScore = site, score
					end
					if hasWater then
						score -= math.abs(wd - (r + 18)) * 0.04
						if wd > r + 90 then
							score -= 4 -- too far to carry water or fish
						end
					end
					if score > bestScore then
						best, bestScore = site, score
					end
				end
			end
		end
	end
	return best or fallback or { x = 0, z = 0, radiusM = r, heightM = Grid.heightAt(world, 0, 0) }
end

-- Levels the starting clearing to its average height, easing out to twice the radius. Never
-- touches water or banks.
function Placement.flattenStart(world: World)
	local site = world.StartSite
	local r = site.radiusM
	local n, c, half = world.N, world.CellM, world.SizeM / 2
	local sum, count = 0, 0
	for z = site.z - r, site.z + r, c do
		for x = site.x - r, site.x + r, c do
			if (x - site.x) ^ 2 + (z - site.z) ^ 2 <= r * r then
				sum += world.Height[Grid.cellAt(world, x, z)]
				count += 1
			end
		end
	end
	local target = math.max(0.6, if count > 0 then sum / count else site.heightM)
	site.heightM = target
	local reach = r * 2
	local x0 = math.max(0, math.floor((site.x - reach + half) / c))
	local x1 = math.min(n - 1, math.ceil((site.x + reach + half) / c))
	local z0 = math.max(0, math.floor((site.z - reach + half) / c))
	local z1 = math.min(n - 1, math.ceil((site.z + reach + half) / c))
	for iz = z0, z1 do
		local z = -half + (iz + 0.5) * c
		for ix = x0, x1 do
			local x = -half + (ix + 0.5) * c
			local i = iz * n + ix + 1
			local d = math.sqrt((x - site.x) ^ 2 + (z - site.z) ^ 2)
			local w = (1 - smoothstep(r * 0.9, reach, d)) * smoothstep(3, 10, world.WaterDist[i])
			if w > 0 then
				world.Height[i] += (target - world.Height[i]) * w
			end
		end
	end
end

function Placement.surfaces(world: World, slope: { number }, forest: { number }, s: Settings): { number }
	local out = table.create(world.N * world.N, S.Grass)
	local rockHeight = s.MountainHeightM * 0.55
	for i = 1, world.N * world.N do
		local wd = world.WaterDist[i]
		if wd < 0 then
			out[i] = S.Bed
		elseif wd < 1.5 then
			out[i] = S.Mud
		elseif wd < 3.5 then
			out[i] = S.Shore
		elseif slope[i] > ROCK_SLOPE or (world.Mountain[i] > 0.5 and (world.Height[i] > rockHeight or slope[i] > 0.6)) then
			out[i] = S.Rock
		elseif forest[i] > 0 then
			out[i] = S.Forest
		end
	end
	-- The starting clearing is open grass.
	local site = world.StartSite
	for z = site.z - site.radiusM, site.z + site.radiusM, world.CellM do
		for x = site.x - site.radiusM, site.x + site.radiusM, world.CellM do
			if (x - site.x) ^ 2 + (z - site.z) ^ 2 <= site.radiusM ^ 2 then
				local i = Grid.cellAt(world, x, z)
				if out[i] == S.Forest then
					out[i] = S.Grass
				end
			end
		end
	end
	return out
end

local function farFrom(list: { { x: number, z: number } }, x: number, z: number, minDist: number): boolean
	local d2 = minDist * minDist
	for _, p in list do
		if (p.x - x) ^ 2 + (p.z - z) ^ 2 < d2 then
			return false
		end
	end
	return true
end

local function distToStart(world: World, x: number, z: number): number
	return math.sqrt((x - world.StartSite.x) ^ 2 + (z - world.StartSite.z) ^ 2)
end

-- Stone and iron deposits (quarry and mine sites). Stone favours hillsides and mountain feet;
-- iron sits mostly near the mountains.
function Placement.deposits(world: World, slope: { number }, s: Settings): { Deposit }
	local rng = Rng.new(Rng.derive(world.Seed, 31))
	local out: { Deposit } = {}
	local half = world.SizeM / 2
	local r = world.StartSite.radiusM
	local SPACING = 14

	local function usable(x: number, z: number): (boolean, number)
		local i = Grid.cellAt(world, x, z)
		local ok = inMap(world, x, z, 10)
			and world.WaterDist[i] >= 5
			and slope[i] < 0.7
			and world.Surface[i] ~= S.Rock
			and farFrom(out, x, z, SPACING)
		return ok, i
	end

	local function add(kind: string, x: number, z: number, starter: boolean)
		table.insert(out, { x = x, z = z, kind = kind, seed = rng:int(1, 999999), yaw = rng:range(0, TAU), starter = starter })
	end

	if s.GuaranteeStartResources then
		for _, kind in { "Stone", "Stone", "Iron" } do
			for _ = 1, 80 do
				local a = rng:range(0, TAU)
				local d = rng:range(r + 10, r + 55)
				local x, z = world.StartSite.x + math.cos(a) * d, world.StartSite.z + math.sin(a) * d
				if usable(x, z) then
					add(kind, x, z, true)
					break
				end
			end
		end
	end

	for _, spec in { { "Stone", s.StoneDeposits }, { "Iron", s.IronDeposits } } do
		local kind, want = spec[1] :: string, spec[2] :: number
		local placed = 0
		for _ = 1, want * 60 do
			if placed >= want then
				break
			end
			local x, z = rng:range(-half, half), rng:range(-half, half)
			local ok, i = usable(x, z)
			if ok and distToStart(world, x, z) > r + 8 then
				local m = world.Mountain[i]
				local p = if kind == "Stone"
					then 0.2 + 0.8 * math.clamp(slope[i] * 2 + m * 1.5, 0, 1)
					else 0.05 + 0.95 * math.clamp(m * 2.5 + (if world.Height[i] > 10 then 0.3 else 0), 0, 1)
				if rng:next() < p then
					add(kind, x, z, false)
					placed += 1
				end
			end
		end
	end
	return out
end

-- More deposits, added to the list after everything else is placed, so the trees and the numbering of
-- the first ones stay as they were and towns saved before these existed still fit their map. They lie
-- in gaps between the trees, on any walkable ground, and two in five within an easy walk of the start.
local MORE = { { "Stone", 1.5 }, { "Iron", 2 } } -- as many again, times the setting
function Placement.moreDeposits(world: World, slope: { number }, s: Settings)
	local rng = Rng.new(Rng.derive(world.Seed, 61))
	local half = world.SizeM / 2
	local site = world.StartSite
	for _, spec in MORE do
		local kind = spec[1] :: string
		local want = math.ceil((if kind == "Stone" then s.StoneDeposits else s.IronDeposits) * (spec[2] :: number))
		local near = math.ceil(want * 0.4)
		local placed = 0
		for _ = 1, want * 150 do
			if placed >= want then
				break
			end
			local x, z
			if placed < near then
				local a, d = rng:range(0, TAU), rng:range(site.radiusM + 14, site.radiusM + 90)
				x, z = site.x + math.cos(a) * d, site.z + math.sin(a) * d
			else
				x, z = rng:range(-half, half), rng:range(-half, half)
			end
			if inMap(world, x, z, 12) then
				local i = Grid.cellAt(world, x, z)
				if
					world.WaterDist[i] >= 6
					and slope[i] < 0.5
					and world.Surface[i] ~= S.Rock
					and distToStart(world, x, z) > site.radiusM + 12
					and farFrom(world.Deposits, x, z, 24)
					and farFrom(world.Trees, x, z, 2.8)
				then
					table.insert(world.Deposits, { x = x, z = z, kind = kind, seed = rng:int(1, 999999), yaw = rng:range(0, TAU), starter = false })
					placed += 1
				end
			end
		end
	end
end

-- Trees on a jittered grid inside forests, thinning at forest edges, plus lone meadow trees.
-- Birch near water, pine on high ground and near mountains, oak in the lowlands.
function Placement.trees(world: World, slope: { number }, forest: { number }, s: Settings): { Tree }
	local rng = Rng.new(Rng.derive(world.Seed, 41))
	local out: { Tree } = {}
	local half = world.SizeM / 2
	local sp = s.TreeSpacingM
	local clear = world.StartSite.radiusM
	for z = -half + sp / 2, half - sp / 2, sp do
		for x = -half + sp / 2, half - sp / 2, sp do
			local tx = x + rng:range(-0.45, 0.45) * sp
			local tz = z + rng:range(-0.45, 0.45) * sp
			local roll = rng:next()
			local i = Grid.cellAt(world, tx, tz)
			local f = forest[i]
			local chance = if f > -math.huge and f > -0.02 then smoothstep(-0.02, 0.06, f) else s.LoneTreeChance
			if
				roll < chance
				and inMap(world, tx, tz, 2)
				and world.WaterDist[i] >= 3
				and slope[i] < 0.8
				and world.Surface[i] ~= S.Rock
				and distToStart(world, tx, tz) > clear
				and farFrom(world.Deposits, tx, tz, 3.5)
			then
				local h, wd, m = world.Height[i], world.WaterDist[i], world.Mountain[i]
				local pick = rng:next()
				local species
				if wd < 25 and pick < 0.5 then
					species = "Birch"
				elseif m > 0.25 or h > 12 + rng:next() * 8 then
					species = if pick < 0.85 then "Pine" else "Birch"
				else
					species = if pick < 0.55 then "Oak" elseif pick < 0.85 then "Pine" else "Birch"
				end
				table.insert(out, {
					x = tx,
					z = tz,
					species = species,
					seed = rng:int(1, 999999),
					scale = rng:range(0.85, 1.15),
					yaw = rng:range(0, TAU),
				})
			end
		end
	end
	return out
end

-- Deer herds on open ground beside woods, well away from the starting site.
function Placement.herds(world: World, slope: { number }, forest: { number }, s: Settings): { Herd }
	local rng = Rng.new(Rng.derive(world.Seed, 51))
	local out: { Herd } = {}
	local half = world.SizeM / 2
	local minStart = math.max(90, world.StartSite.radiusM * 3)
	for _ = 1, s.DeerHerds * 80 do
		if #out >= s.DeerHerds then
			break
		end
		local x, z = rng:range(-half, half), rng:range(-half, half)
		local i = Grid.cellAt(world, x, z)
		if
			inMap(world, x, z, 25)
			and world.WaterDist[i] >= 8
			and slope[i] < 0.5
			and forest[i] < 0.04
			and world.Surface[i] ~= S.Rock
			and distToStart(world, x, z) > minStart
			and farFrom(out, x, z, 70)
		then
			local nearWoods = false
			for k = 0, 5 do
				local a = k / 6 * TAU
				if forest[Grid.cellAt(world, x + math.cos(a) * 20, z + math.sin(a) * 20)] > 0 then
					nearWoods = true
					break
				end
			end
			if nearWoods then
				table.insert(out, {
					x = x,
					z = z,
					species = "Deer",
					count = rng:int(s.HerdSizeMin, s.HerdSizeMax),
					radiusM = 12,
					seed = rng:int(1, 999999),
				})
			end
		end
	end
	return out
end

return table.freeze(Placement)
