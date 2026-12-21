--!strict
-- Asset Factory: yard props. Each builder fills a ctx in METRES around a ground-centre origin.
-- Sizes follow Scale.Reference.Props.

local ServerStorage = game:GetService("ServerStorage")

local Primitives = require(script.Parent.Primitives)

type Ctx = Primitives.Ctx

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- turns a cylinder's X axis to vertical

local Props = {}

-- Barrel 0.6 × 0.9 m with two iron hoops and a lid.
function Props.Barrel(ctx: Ctx)
	local h, d = 0.9, 0.6
	Primitives.cylinder(ctx, "Staves", h, d, CFrame.new(0, h / 2, 0) * UPRIGHT, "WoodenPlanks")
	Primitives.cylinder(ctx, "Bulge", h * 0.5, d + 0.04, CFrame.new(0, h / 2, 0) * UPRIGHT, "WoodenPlanks")
	for _, y in { 0.14, h - 0.14 } do
		Primitives.cylinder(ctx, "Hoop", 0.05, d + 0.03, CFrame.new(0, y, 0) * UPRIGHT, "ForgedIron")
	end
	Primitives.cylinder(ctx, "Lid", 0.02, d - 0.06, CFrame.new(0, h + 0.005, 0) * UPRIGHT, "WeatheredTimber")
end

-- Crate 0.8 m cube with framed edges.
function Props.Crate(ctx: Ctx)
	local s = 0.8
	Primitives.box(ctx, "Body", Vector3.new(s - 0.04, s - 0.04, s - 0.04), CFrame.new(0, s / 2, 0), "LightTimber")
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			Primitives.box(ctx, "Corner", Vector3.new(0.07, s, 0.07), CFrame.new(x * (s / 2 - 0.035), s / 2, z * (s / 2 - 0.035)), "WeatheredTimber")
		end
	end
	for _, y in { 0.035, s - 0.035 } do
		for _, z in { -1, 1 } do
			Primitives.box(ctx, "Band", Vector3.new(s, 0.07, 0.07), CFrame.new(0, y, z * (s / 2 - 0.035)), "WeatheredTimber")
		end
		for _, x in { -1, 1 } do
			Primitives.box(ctx, "Band", Vector3.new(0.07, 0.07, s), CFrame.new(x * (s / 2 - 0.035), y, 0), "WeatheredTimber")
		end
	end
end

-- Firewood stack about 1.6 × 1.2 × 0.6 m: staggered split logs between two stakes.
function Props.FirewoodStack(ctx: Ctx, rng: Random)
	local W, H, L = 1.6, 1.2, 0.6
	local d = 0.22
	local rows = math.floor(H / (d * 0.88))
	for r = 0, rows - 1 do
		local offset = if r % 2 == 0 then 0 else d / 2
		local count = math.floor((W - offset) / d)
		for c = 0, count - 1 do
			local x = -W / 2 + offset + d / 2 + c * d
			local y = d / 2 + r * d * 0.86
			local dd = d * (0.88 + rng:NextNumber() * 0.12)
			Primitives.cylinder(ctx, "Log", L, dd, CFrame.new(x, y, (rng:NextNumber() - 0.5) * 0.06) * CFrame.Angles(0, math.pi / 2, 0), "LightTimber")
		end
	end
	for _, x in { -1, 1 } do
		Primitives.box(ctx, "Stake", Vector3.new(0.08, H + 0.15, 0.08), CFrame.new(x * (W / 2 + 0.05), (H + 0.15) / 2, 0), "WeatheredTimber")
	end
end

-- Two-wheeled handcart, about 2.2 m long including handles, resting level on a prop leg.
function Props.Handcart(ctx: Ctx)
	local bedL, bedW, bedY = 1.2, 0.9, 0.55
	Primitives.box(ctx, "Bed", Vector3.new(bedW, 0.06, bedL), CFrame.new(0, bedY, 0), "WoodenPlanks")
	for _, x in { -1, 1 } do
		Primitives.box(ctx, "Side", Vector3.new(0.05, 0.3, bedL), CFrame.new(x * (bedW / 2 - 0.025), bedY + 0.18, 0), "WoodenPlanks")
		-- Shafts run under the bed and out the front as handles.
		Primitives.box(ctx, "Shaft", Vector3.new(0.07, 0.07, 2.2), CFrame.new(x * 0.32, bedY - 0.06, 0.5), "WeatheredTimber")
		Primitives.cylinder(ctx, "Wheel", 0.08, 0.9, CFrame.new(x * (bedW / 2 + 0.08), 0.45, -0.15), "WeatheredTimber")
		Primitives.cylinder(ctx, "Hub", 0.14, 0.14, CFrame.new(x * (bedW / 2 + 0.08), 0.45, -0.15), "ForgedIron")
	end
	for _, z in { -bedL / 2 + 0.025, bedL / 2 - 0.025 } do
		Primitives.box(ctx, "End", Vector3.new(bedW, 0.3, 0.05), CFrame.new(0, bedY + 0.18, z), "WoodenPlanks")
	end
	Primitives.cylinder(ctx, "Axle", bedW + 0.2, 0.06, CFrame.new(0, 0.45, -0.15), "ForgedIron")
	Primitives.box(ctx, "Leg", Vector3.new(0.06, bedY - 0.06, 0.06), CFrame.new(0, (bedY - 0.06) / 2, 0.5), "WeatheredTimber")
end

-- Grain sack about 0.5 × 0.65 m, tied at the neck.
function Props.Sack(ctx: Ctx)
	Primitives.cylinder(ctx, "Sack", 0.5, 0.5, CFrame.new(0, 0.25, 0) * UPRIGHT, "Burlap")
	Primitives.cylinder(ctx, "Shoulder", 0.12, 0.38, CFrame.new(0, 0.54, 0) * UPRIGHT, "Burlap")
	Primitives.cylinder(ctx, "Tie", 0.05, 0.14, CFrame.new(0, 0.62, 0) * UPRIGHT, "WeatheredLeather")
	Primitives.cylinder(ctx, "Neck", 0.08, 0.18, CFrame.new(0, 0.68, 0) * UPRIGHT, "Burlap")
end

-- Field gate, 1.2 m wide, hung between two posts; height matches the fence.
function Props.Gate(ctx: Ctx)
	local w, h = 1.2, 1.1
	for _, x in { -1, 1 } do
		Primitives.box(ctx, "GatePost", Vector3.new(0.16, h + 0.15, 0.16), CFrame.new(x * (w / 2 + 0.08), (h + 0.15) / 2, 0), "WeatheredTimber")
	end
	for _, y in { 0.25, 0.65, h - 0.05 } do
		Primitives.box(ctx, "GateRail", Vector3.new(w - 0.04, 0.09, 0.05), CFrame.new(0, y, 0), "LightTimber")
	end
	for _, x in { -1, 1 } do
		Primitives.box(ctx, "GateStile", Vector3.new(0.08, h - 0.15, 0.06), CFrame.new(x * (w / 2 - 0.06), h / 2 + 0.1, 0), "LightTimber")
	end
	Primitives.beam(ctx, "GateBrace", Vector3.new(-w / 2 + 0.1, 0.25, 0), Vector3.new(w / 2 - 0.1, h - 0.05, 0), 0.05, 0.08, "LightTimber")
end

-- ===== Workplace props =====

-- Wicker gathering basket about 0.5 m across, heaped with berries.
function Props.Basket(ctx: Ctx, rng: Random)
	Primitives.cylinder(ctx, "Basket", 0.36, 0.5, CFrame.new(0, 0.18, 0) * UPRIGHT, "Wicker")
	Primitives.cylinder(ctx, "Rim", 0.05, 0.54, CFrame.new(0, 0.36, 0) * UPRIGHT, "WeatheredTimber")
	for _ = 1, 6 do
		local a, r = rng:NextNumber() * math.pi * 2, rng:NextNumber() * 0.15
		Primitives.ball(ctx, "Berry", 0.13, Vector3.new(math.cos(a) * r, 0.37, math.sin(a) * r), "Berry")
	end
end

-- Hide rack: a 1.6 m pole frame with a stretched deer hide laced inside it.
function Props.HideRack(ctx: Ctx)
	local w, h = 1.4, 1.6
	for _, x in { -1, 1 } do
		Primitives.box(ctx, "Pole", Vector3.new(0.08, h, 0.08), CFrame.new(x * w / 2, h / 2, 0) * CFrame.Angles(0.08, 0, 0), "WeatheredTimber")
	end
	for _, y in { 0.25, h - 0.08 } do
		Primitives.cylinder(ctx, "Bar", w + 0.15, 0.07, CFrame.new(0, y, 0), "WeatheredTimber")
	end
	Primitives.box(ctx, "Hide", Vector3.new(w - 0.25, h - 0.55, 0.03), CFrame.new(0, (h + 0.17) / 2, 0.02) * CFrame.Angles(0.08, 0, 0), "Rawhide")
end

-- Pair of antlers mounted on a small board, hung over a hunter's door.
function Props.Antlers(ctx: Ctx)
	Primitives.box(ctx, "Plaque", Vector3.new(0.3, 0.26, 0.05), CFrame.new(0, 0.13, 0), "WeatheredTimber")
	for _, x in { -1, 1 } do
		Primitives.beam(ctx, "Antler", Vector3.new(x * 0.08, 0.18, 0.05), Vector3.new(x * 0.42, 0.62, 0.1), 0.05, 0.05, "Antler")
		Primitives.beam(ctx, "Tine", Vector3.new(x * 0.22, 0.36, 0.07), Vector3.new(x * 0.18, 0.6, 0.12), 0.04, 0.04, "Antler")
		Primitives.beam(ctx, "Tine", Vector3.new(x * 0.34, 0.5, 0.08), Vector3.new(x * 0.48, 0.72, 0.1), 0.04, 0.04, "Antler")
	end
end

-- Fish drying rack: two trestles carrying a pole hung with gutted fish, about 1.8 m long.
function Props.FishRack(ctx: Ctx, rng: Random)
	local L, h = 1.8, 1.3
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			Primitives.beam(ctx, "Leg", Vector3.new(x * L / 2, 0, z * 0.35), Vector3.new(x * L / 2, h, 0), 0.07, 0.07, "WeatheredTimber")
		end
	end
	Primitives.cylinder(ctx, "Pole", L + 0.2, 0.07, CFrame.new(0, h, 0), "LightTimber")
	for i = 1, 6 do
		local x = -L / 2 + 0.2 + (i - 1) * (L - 0.4) / 5
		local len = 0.34 + rng:NextNumber() * 0.1
		Primitives.box(ctx, "Line", Vector3.new(0.015, 0.12, 0.015), CFrame.new(x, h - 0.08, 0), "WovenLinen")
		Primitives.box(ctx, "Fish", Vector3.new(0.07, len, 0.13), CFrame.new(x, h - 0.14 - len / 2, 0), "Fish")
		Primitives.wedge(ctx, "Tail", Vector3.new(0.04, 0.1, 0.16), CFrame.new(x, h - 0.16 - len - 0.03, 0) * CFrame.Angles(math.pi, 0, 0), "Fish")
	end
end

-- Small flat-bottomed rowing boat, about 3 m long, pulled up on the bank with its oars inside.
function Props.Rowboat(ctx: Ctx)
	local L, W = 2.8, 1.0
	Primitives.box(ctx, "Bottom", Vector3.new(W - 0.2, 0.06, L - 0.5), CFrame.new(0, 0.12, 0), "WoodenPlanks")
	for _, x in { -1, 1 } do
		Primitives.box(ctx, "Side", Vector3.new(0.06, 0.32, L - 0.4), CFrame.new(x * (W / 2 - 0.08), 0.3, 0) * CFrame.Angles(0, 0, x * 0.25), "WoodenPlanks")
	end
	for _, z in { -1, 1 } do
		Primitives.wedge(ctx, "Bow", Vector3.new(W - 0.1, 0.34, 0.45), CFrame.new(0, 0.3, z * (L / 2 - 0.2)) * CFrame.Angles(0, if z > 0 then 0 else math.pi, 0) * CFrame.Angles(0, 0, 0), "WoodenPlanks")
	end
	Primitives.box(ctx, "Thwart", Vector3.new(W - 0.15, 0.05, 0.22), CFrame.new(0, 0.36, 0), "LightTimber")
	for _, x in { -0.18, 0.18 } do
		Primitives.box(ctx, "Oar", Vector3.new(0.06, 0.04, 2.0), CFrame.new(x, 0.42, -0.2) * CFrame.Angles(0, x * 0.3, 0), "LightTimber")
	end
end

-- Chopping block: a broad stump with an axe bitten into it and split wood round its foot.
function Props.ChoppingBlock(ctx: Ctx, rng: Random)
	Primitives.cylinder(ctx, "Stump", 0.55, 0.65, CFrame.new(0, 0.275, 0) * UPRIGHT, "OakBark")
	Primitives.cylinder(ctx, "Top", 0.02, 0.6, CFrame.new(0, 0.555, 0) * UPRIGHT, "LightTimber")
	Primitives.box(ctx, "AxeHaft", Vector3.new(0.05, 0.05, 0.75), CFrame.new(0.05, 0.72, 0.2) * CFrame.Angles(-0.7, 0, 0), "LightTimber")
	Primitives.box(ctx, "AxeHead", Vector3.new(0.04, 0.16, 0.2), CFrame.new(0.05, 0.58, -0.05) * CFrame.Angles(-0.7, 0, 0), "ForgedIron")
	for i = 1, 5 do
		local a = i / 5 * math.pi * 2 + rng:NextNumber()
		Primitives.box(ctx, "Split", Vector3.new(0.12, 0.1, 0.42), CFrame.new(math.cos(a) * 0.6, 0.05, math.sin(a) * 0.6) * CFrame.Angles(0, a, rng:NextNumber() * 0.4), "LightTimber")
	end
end

-- Smith's forge about 1.5 × 1.4 × 0.9 m: a stone hearth of glowing coals under a stone hood.
function Props.Forge(ctx: Ctx, rng: Random)
	Primitives.box(ctx, "Hearth", Vector3.new(1.5, 0.75, 0.9), CFrame.new(0, 0.375, 0), "StoneMasonry")
	Primitives.box(ctx, "Lip", Vector3.new(1.6, 0.1, 1.0), CFrame.new(0, 0.78, 0), "RoughStone")
	Primitives.box(ctx, "Ash", Vector3.new(1.1, 0.06, 0.6), CFrame.new(0, 0.84, 0.05), "Charcoal")
	for _ = 1, 7 do
		Primitives.ball(ctx, "Coal", 0.12 + rng:NextNumber() * 0.08, Vector3.new((rng:NextNumber() - 0.5) * 0.7, 0.88, 0.05 + (rng:NextNumber() - 0.5) * 0.3), if rng:NextNumber() < 0.6 then "Ember" else "Charcoal")
	end
	Primitives.box(ctx, "HoodBack", Vector3.new(1.5, 1.0, 0.2), CFrame.new(0, 1.3, -0.4), "StoneMasonry")
	for _, x in { -1, 1 } do
		Primitives.box(ctx, "HoodSide", Vector3.new(0.18, 0.7, 0.7), CFrame.new(x * 0.7, 1.18, -0.08), "StoneMasonry")
	end
	Primitives.box(ctx, "Hood", Vector3.new(1.6, 0.16, 0.95), CFrame.new(0, 1.62, 0), "RoughStone")
	Primitives.beam(ctx, "Tongs", Vector3.new(0.45, 0.88, 0.2), Vector3.new(0.6, 0.92, 0.75), 0.04, 0.04, "DarkIron")
end

-- Anvil on an oak stump, about 0.85 m high, with a hammer resting on it.
function Props.Anvil(ctx: Ctx)
	Primitives.cylinder(ctx, "Stump", 0.45, 0.6, CFrame.new(0, 0.225, 0) * UPRIGHT, "OakBark")
	Primitives.box(ctx, "Foot", Vector3.new(0.4, 0.1, 0.28), CFrame.new(0, 0.5, 0), "DarkIron")
	Primitives.box(ctx, "Waist", Vector3.new(0.24, 0.14, 0.16), CFrame.new(0, 0.62, 0), "DarkIron")
	Primitives.box(ctx, "Face", Vector3.new(0.55, 0.16, 0.22), CFrame.new(0.04, 0.77, 0), "DarkIron")
	Primitives.wedge(ctx, "Horn", Vector3.new(0.2, 0.14, 0.3), CFrame.new(-0.38, 0.77, 0) * CFrame.Angles(0, math.pi / 2, math.pi), "DarkIron")
	Primitives.box(ctx, "Haft", Vector3.new(0.04, 0.04, 0.45), CFrame.new(0.12, 0.88, 0.1) * CFrame.Angles(0, 0.5, 0), "LightTimber")
	Primitives.box(ctx, "HammerHead", Vector3.new(0.2, 0.09, 0.09), CFrame.new(0.01, 0.9, -0.1) * CFrame.Angles(0, 0.5, 0), "DarkIron")
end

-- Low open crate of iron ore, about 0.9 × 0.6 m.
function Props.OreCrate(ctx: Ctx, rng: Random)
	Primitives.box(ctx, "Base", Vector3.new(0.9, 0.06, 0.6), CFrame.new(0, 0.05, 0), "WoodenPlanks")
	for _, s in { -1, 1 } do
		Primitives.box(ctx, "Side", Vector3.new(0.9, 0.36, 0.05), CFrame.new(0, 0.2, s * 0.28), "WoodenPlanks")
		Primitives.box(ctx, "End", Vector3.new(0.05, 0.36, 0.6), CFrame.new(s * 0.43, 0.2, 0), "WoodenPlanks")
	end
	for _ = 1, 9 do
		local d = 0.2 + rng:NextNumber() * 0.1
		Primitives.box(ctx, "Ore", Vector3.new(d, d * 0.8, d), CFrame.new((rng:NextNumber() - 0.5) * 0.62, 0.36, (rng:NextNumber() - 0.5) * 0.34) * CFrame.Angles(rng:NextNumber() * 3, rng:NextNumber() * 3, 0), "IronOre")
	end
end

-- Stack of roughly squared stone, about 1.5 x 0.8 m and 0.7 m high.
function Props.StoneStack(ctx: Ctx, rng: Random)
	for course = 0, 2 do
		local n = 4 - course
		for i = 1, n do
			for _, z in if course == 2 then { 0 } else { -0.2, 0.2 } do
				local size = Vector3.new(0.34 + rng:NextNumber() * 0.05, 0.23, 0.36 + rng:NextNumber() * 0.05)
				Primitives.box(ctx, "Block", size, CFrame.new((i - (n + 1) / 2) * 0.39, 0.115 + course * 0.23, z) * CFrame.Angles(0, (rng:NextNumber() - 0.5) * 0.2, 0), if rng:NextNumber() < 0.5 then "RoughStone" else "StoneMasonry")
			end
		end
	end
end

-- Drying line about 3 m long between two poles, hung with dyed cloth.
function Props.ClothLine(ctx: Ctx)
	local L, h = 3.0, 1.9
	for _, x in { -1, 1 } do
		Primitives.box(ctx, "Pole", Vector3.new(0.09, h, 0.09), CFrame.new(x * L / 2, h / 2, 0), "WeatheredTimber")
	end
	Primitives.box(ctx, "Line", Vector3.new(L, 0.025, 0.025), CFrame.new(0, h - 0.08, 0), "WovenLinen")
	for i, mat in { "ClothIndigo", "ClothLinen", "ClothBurgundy" } do
		local drop = 1.0 + (i % 2) * 0.2
		local x = (i - 2) * 0.92
		Primitives.box(ctx, "Cloth", Vector3.new(0.78, drop, 0.03), CFrame.new(x, h - 0.08 - drop / 2, 0.03) * CFrame.Angles(0.04, 0, 0), mat)
		Primitives.box(ctx, "Fold", Vector3.new(0.78, 0.22, 0.03), CFrame.new(x, h - 0.19, -0.03), mat)
	end
end

-- Cutting table about 1.4 m wide with rolled cloth and a hide laid out on it.
function Props.ClothTable(ctx: Ctx)
	local w, d, h = 1.4, 0.7, 0.8
	Primitives.box(ctx, "Top", Vector3.new(w, 0.07, d), CFrame.new(0, h, 0), "WoodenPlanks")
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			Primitives.box(ctx, "Leg", Vector3.new(0.08, h, 0.08), CFrame.new(x * (w / 2 - 0.08), h / 2, z * (d / 2 - 0.08)), "WeatheredTimber")
		end
	end
	Primitives.box(ctx, "Hide", Vector3.new(0.7, 0.02, 0.55), CFrame.new(-0.3, h + 0.045, 0) * CFrame.Angles(0, 0.2, 0), "Rawhide")
	for i, mat in { "ClothOlive", "ClothIndigo", "ClothBurgundy" } do
		local pos = if i == 3 then Vector3.new(0.4, h + 0.25, 0) else Vector3.new(0.3 + (i - 1) * 0.2, h + 0.12, 0)
		Primitives.cylinder(ctx, "Bolt", 0.6, 0.18, CFrame.new(pos) * CFrame.Angles(0, math.pi / 2, 0), mat)
	end
end

-- ===== Nature props =====

-- Rough boulder cluster about 3 × 3 m. Iron deposits mix rust-red ore chunks into the rock.
local function rockCluster(ctx: Ctx, rng: Random, oreKey: string?)
	Primitives.box(ctx, "Bed", Vector3.new(3.2, 0.3, 2.8), CFrame.new(0, 0.05, 0) * CFrame.Angles(0, rng:NextNumber() * 3, 0), "RoughStone")
	for i = 1, 8 do
		local a = rng:NextNumber() * math.pi * 2
		local r = (i == 1) and 0 or 0.4 + rng:NextNumber() * 0.9
		local s = (i == 1) and 1.5 or 0.5 + rng:NextNumber() * 0.7
		local size = Vector3.new(s * (0.9 + rng:NextNumber() * 0.5), s * (0.6 + rng:NextNumber() * 0.5), s)
		local cf = CFrame.new(math.cos(a) * r, size.Y * 0.35, math.sin(a) * r)
			* CFrame.Angles(rng:NextNumber() * 0.6, rng:NextNumber() * 3, rng:NextNumber() * 0.6)
		local ore = oreKey ~= nil and i % 2 == 0
		Primitives.box(ctx, if ore then "Ore" else "Rock", size, cf, if ore then oreKey :: string else "RoughStone")
	end
end

function Props.StoneDeposit(ctx: Ctx, rng: Random)
	rockCluster(ctx, rng, nil)
end

function Props.IronDeposit(ctx: Ctx, rng: Random)
	rockCluster(ctx, rng, "IronOre")
end

-- Low shrub, 0.8 to 1.4 m tall.
function Props.Bush(ctx: Ctx, rng: Random)
	local n = rng:NextInteger(2, 4)
	for i = 1, n do
		local a = i / n * math.pi * 2 + rng:NextNumber()
		local d = 0.8 + rng:NextNumber() * 0.6
		Primitives.ball(ctx, "Leaves", d, Vector3.new(math.cos(a) * 0.35, d * 0.38, math.sin(a) * 0.35), "Underbrush")
	end
end

-- Forage: a berry bush about 1.2 m high. The "Berry" parts hide while it regrows.
function Props.BerryBush(ctx: Ctx, rng: Random)
	local n = rng:NextInteger(3, 4)
	for i = 1, n do
		local a = i / n * math.pi * 2 + rng:NextNumber()
		local d = 0.9 + rng:NextNumber() * 0.4
		Primitives.ball(ctx, "Leaves", d, Vector3.new(math.cos(a) * 0.4, d * 0.4, math.sin(a) * 0.4), "OakLeaves")
	end
	for _ = 1, 9 do
		local a, h = rng:NextNumber() * math.pi * 2, 0.35 + rng:NextNumber() * 0.6
		Primitives.ball(ctx, "Berry", 0.16, Vector3.new(math.cos(a) * 0.72, h, math.sin(a) * 0.72), "Berry")
	end
end

-- Forage: a patch of four to six mushrooms. The caps ("Berry" parts, so regrowth treats them alike) hide while it regrows.
function Props.Mushrooms(ctx: Ctx, rng: Random)
	for _ = 1, rng:NextInteger(4, 6) do
		local a, r = rng:NextNumber() * math.pi * 2, rng:NextNumber() * 0.6
		local x, z, h = math.cos(a) * r, math.sin(a) * r, 0.12 + rng:NextNumber() * 0.1
		Primitives.cylinder(ctx, "Stem", h, 0.06, CFrame.new(x, h / 2, z) * CFrame.Angles(0, 0, math.pi / 2), "MushroomStem")
		Primitives.cylinder(ctx, "Berry", 0.07, 0.2 + rng:NextNumber() * 0.08, CFrame.new(x, h, z) * CFrame.Angles(0, 0, math.pi / 2), "MushroomCap")
	end
	Primitives.box(ctx, "Moss", Vector3.new(1.3, 0.04, 1.1), CFrame.new(0, 0.02, 0), "Underbrush")
end

-- Fallen trunk about 5 m long with a snapped stub and a moss patch.
function Props.FallenLog(ctx: Ctx, rng: Random)
	local len = 4.2 + rng:NextNumber() * 1.6
	local d = 0.5 + rng:NextNumber() * 0.15
	Primitives.cylinder(ctx, "Log", len, d, CFrame.new(0, d * 0.42, 0) * CFrame.Angles(0, 0, rng:NextNumber() * 0.05), "OakBark")
	Primitives.cylinder(ctx, "Branch", 1.2, 0.14, CFrame.new(len * 0.2, d * 0.6, 0.45) * CFrame.Angles(0, -0.9, 0.3), "OakBark")
	Primitives.box(ctx, "Moss", Vector3.new(len * 0.35, 0.06, d * 0.7), CFrame.new(-len * 0.15, d * 0.88, 0), "Underbrush")
	Primitives.cylinder(ctx, "Stub", 0.5, d * 1.05, CFrame.new(len / 2 + 0.9, 0.25, 0.2) * CFrame.Angles(0, 0, math.pi / 2), "OakBark")
end

-- Pile of three felled logs, about 3 m long: the stock a lumber camp leaves for carriers.
function Props.LogPile(ctx: Ctx, rng: Random)
	local d = 0.42
	local spots = { Vector2.new(-d / 2 - 0.02, d / 2), Vector2.new(d / 2 + 0.02, d / 2), Vector2.new(0, d * 1.35) }
	for i, s in spots do
		local len = 2.8 + rng:NextNumber() * 0.4
		Primitives.cylinder(ctx, "Log", len, d, CFrame.new(0, s.Y, s.X) * CFrame.Angles(0, (rng:NextNumber() - 0.5) * 0.08, 0), "OakBark")
		Primitives.cylinder(ctx, "EndGrain", 0.03, d * 0.86, CFrame.new(len / 2 + 0.005, s.Y, s.X), "LightTimber")
	end
end

-- Wheat field: tilled furrows with ripe wheat in rows. Width runs along X, rows along Z.
-- Uses the WheatClump mesh when it is in ServerStorage; otherwise falls back to block rows.
function Props.WheatField(ctx: Ctx, rng: Random, width: number?, depth: number?)
	local W, D = width or 10, depth or 16
	if ServerStorage:FindFirstChild("Assets") and (ServerStorage.Assets :: any):FindFirstChild("Meshes")
		and (ServerStorage.Assets :: any).Meshes:FindFirstChild("WheatClump") then
		local rowGap, step = 0.8, 0.72
		local rows = math.floor(W / rowGap)
		for r = 0, rows - 1 do
			local x = -W / 2 + rowGap / 2 + r * rowGap
			Primitives.box(ctx, "Furrow", Vector3.new(rowGap * 0.6, 0.12, D), CFrame.new(x, 0.06, 0), "PackedDirt")
			local z = -D / 2 + step / 2
			while z < D / 2 do
				local h = 1.0 + rng:NextNumber() * 0.25
				local jitter = Vector3.new((rng:NextNumber() - 0.5) * 0.18, 0.05, (rng:NextNumber() - 0.5) * 0.18)
				Primitives.mesh(ctx, "Wheat", "WheatClump", h, CFrame.new(Vector3.new(x, 0, z) + jitter)
					* CFrame.Angles((rng:NextNumber() - 0.5) * 0.12, rng:NextNumber() * math.pi * 2, (rng:NextNumber() - 0.5) * 0.12), "WheatMesh")
				z += step
			end
		end
		return
	end
	local spacing = 0.7
	local rows = math.floor(W / spacing)
	local seg = 2
	for r = 0, rows - 1 do
		local x = -W / 2 + spacing / 2 + r * spacing
		Primitives.box(ctx, "Furrow", Vector3.new(spacing * 0.55, 0.12, D), CFrame.new(x, 0.06, 0), "PackedDirt")
		local z = -D / 2
		while z < D / 2 - 0.2 do
			local l = math.min(seg * (0.8 + rng:NextNumber() * 0.4), D / 2 - z)
			local h = 0.85 + rng:NextNumber() * 0.25
			Primitives.box(ctx, "Wheat", Vector3.new(spacing * 0.5, h, l - 0.05), CFrame.new(x + (rng:NextNumber() - 0.5) * 0.06, 0.1 + h / 2, z + l / 2), "WheatStalks")
			z += l
		end
	end
end

return table.freeze(Props)
