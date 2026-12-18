--!strict
-- Asset Factory: trees. Stylised low-part trees in METRES around a ground-centre origin.
-- Heights follow Scale.Reference.Trees; every dimension varies by seed so no two trees match.
-- Only the trunk collides (villagers and carts walk round it).

local Primitives = require(script.Parent.Primitives)

type Ctx = Primitives.Ctx

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local Trees = {}

local function lerp(r: NumberRange, t: number): number
	return r.Min + (r.Max - r.Min) * t
end

-- Tapered trunk from two cylinders; returns the top point.
local function trunk(ctx: Ctx, rng: Random, height: number, base: number, mat: string): Vector3
	local lean = Vector3.new((rng:NextNumber() - 0.5) * 0.3, 0, (rng:NextNumber() - 0.5) * 0.3)
	local mid = Vector3.new(0, height * 0.55, 0) + lean * 0.5
	local top = Vector3.new(0, height, 0) + lean
	local lower = Primitives.cylinder(ctx, "Trunk", height * 0.55 + 0.1, base, CFrame.lookAt(mid / 2, mid) * CFrame.Angles(0, math.pi / 2, 0), mat)
	lower.CanCollide = true
	Primitives.cylinder(ctx, "Trunk", (top - mid).Magnitude + 0.1, base * 0.7, CFrame.lookAt((mid + top) / 2, top) * CFrame.Angles(0, math.pi / 2, 0), mat)
	-- Root flare.
	Primitives.cylinder(ctx, "RootFlare", 0.25, base * 1.45, CFrame.new(0, 0.12, 0) * UPRIGHT, mat)
	return top
end

-- Broad oak: short thick trunk, three limbs, a wide cluster of leaf balls.
function Trees.Oak(ctx: Ctx, rng: Random, h: NumberRange)
	local H = lerp(h, rng:NextNumber())
	local top = trunk(ctx, rng, H * 0.45, 0.55 + rng:NextNumber() * 0.15, "OakBark")
	local crownY = H * 0.68
	local spread = H * 0.32
	for i = 1, 3 do
		local a = (i / 3 + rng:NextNumber() * 0.15) * math.pi * 2
		local tip = Vector3.new(math.cos(a) * spread * 0.6, crownY + rng:NextNumber() * 0.6, math.sin(a) * spread * 0.6)
		Primitives.beam(ctx, "Limb", top - Vector3.new(0, 0.3, 0), tip, 0.22, 0.22, "OakBark")
	end
	Primitives.ball(ctx, "Crown", spread * 1.5, Vector3.new(0, crownY + spread * 0.25, 0), "OakLeaves")
	for i = 1, 6 do
		local a = (i / 6 + rng:NextNumber() * 0.1) * math.pi * 2
		local r = spread * (0.55 + rng:NextNumber() * 0.2)
		local y = crownY + (rng:NextNumber() - 0.35) * spread * 0.6
		Primitives.ball(ctx, "Crown", spread * (0.85 + rng:NextNumber() * 0.3), Vector3.new(math.cos(a) * r, y, math.sin(a) * r), "OakLeaves")
	end
end

-- Pine: straight trunk under stacked four-sided tiers that narrow toward the top.
function Trees.Pine(ctx: Ctx, rng: Random, h: NumberRange)
	local H = lerp(h, rng:NextNumber())
	trunk(ctx, rng, H * 0.9, 0.38 + rng:NextNumber() * 0.1, "OakBark")
	local tiers = 4
	local baseY = H * 0.22
	local tierH = (H - baseY) / tiers * 1.45
	for t = 0, tiers - 1 do
		local k = t / (tiers - 1)
		local y0 = baseY + (H - baseY - tierH) * k
		local r = (H * 0.24) * (1 - k * 0.62) * (0.92 + rng:NextNumber() * 0.16)
		local yaw = rng:NextNumber() * math.pi / 2
		local apex = Vector3.new(0, y0 + tierH, 0)
		local corners = {}
		for c = 0, 3 do
			local a = yaw + c * math.pi / 2
			corners[c + 1] = Vector3.new(math.cos(a) * r, y0, math.sin(a) * r)
		end
		for c = 1, 4 do
			local p, q = corners[c], corners[c % 4 + 1]
			local out = ((p + q) / 2 - Vector3.new(0, y0, 0)).Unit + Vector3.yAxis * 0.5
			Primitives.triangle(ctx, "Needles", p, q, apex, 0.3, out, "PineNeedles")
		end
		Primitives.box(ctx, "TierBase", Vector3.new(r * 1.38, 0.2, r * 1.38), CFrame.new(0, y0 + 0.1, 0) * CFrame.Angles(0, -yaw + math.pi / 4, 0), "PineNeedles")
	end
end

-- Birch: slim pale trunk with dark bark marks, a tall loose crown of small leaf balls.
function Trees.Birch(ctx: Ctx, rng: Random, h: NumberRange)
	local H = lerp(h, rng:NextNumber())
	local top = trunk(ctx, rng, H * 0.8, 0.3 + rng:NextNumber() * 0.06, "BirchBark")
	for i = 1, 4 do
		local y = H * 0.12 + i * H * 0.13 + rng:NextNumber() * 0.3
		local a = rng:NextNumber() * math.pi * 2
		Primitives.box(ctx, "BarkMark", Vector3.new(0.18, 0.06, 0.05), CFrame.new(0, y, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 0.15), "OakBark")
	end
	local crownLow, crownHigh = H * 0.42, H * 0.97
	for i = 1, 9 do
		local t = (i - 1) / 8
		local y = crownLow + (crownHigh - crownLow) * t
		local a = i * 2.4 + rng:NextNumber() * 0.8 -- golden-angle spiral keeps balls from stacking in a column
		local r = (1 - t * 0.55) * H * 0.16 * (0.55 + rng:NextNumber() * 0.45)
		local d = H * (0.21 - t * 0.07) * (0.85 + rng:NextNumber() * 0.3)
		local at = Vector3.new(top.X * t + math.cos(a) * r, y, top.Z * t + math.sin(a) * r)
		-- Twig from the trunk so no leaf ball floats.
		Primitives.beam(ctx, "Twig", Vector3.new(top.X * t, y - d * 0.4, top.Z * t), at, 0.07, 0.07, "BirchBark")
		Primitives.ball(ctx, "Crown", d, at, "BirchLeaves")
	end
end

return table.freeze(Trees)
