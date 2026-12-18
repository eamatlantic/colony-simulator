--!strict
-- Asset Factory: yard props. Each builder fills a ctx in METRES around a ground-centre origin.
-- Sizes follow Scale.Reference.Props.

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

return table.freeze(Props)
