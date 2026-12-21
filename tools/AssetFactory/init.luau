--!strict
-- Medieval Asset Factory v1. Builds production models from blueprints (layer 3) using
-- Components (layer 2) and Primitives (layer 1). Run in Studio edit mode.
-- Usage: AssetFactory.build("WoodenHouse", CFrame.new(0, 0, 0), 1).Parent = workspace

local Primitives = require(script.Primitives)
local Components = require(script.Components)
local Props = require(script.Props)
local Trees = require(script.Trees)
local Characters = require(script.Characters)
local Scale = require(game:GetService("ReplicatedStorage").Shared.Config.Scale)
local TreeHeights = Scale.Reference.Trees
local Blueprints = script.Blueprints

local GeometryService = game:GetService("GeometryService")

local AssetFactory = {}
AssetFactory.VERSION = "1.16.0"

local builders: { [string]: (ctx: Primitives.Ctx, bp: any) -> () } = {}

-- Builder for timber-framed gable houses (WoodenHouse, tier 3).
builders.TimberHouse = function(ctx, bp)
	local W, D, F, H = bp.Width, bp.Depth, bp.Foundation, bp.WallHeight
	local eaveY = F + H

	Primitives.stage(ctx, "Foundation")
	Components.foundation(ctx, W, D, F)
	Components.doorStep(ctx, 0, D / 2 + 0.45)

	Primitives.stage(ctx, "Frame")
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Components.cornerPost(ctx, sx * W / 2, sz * D / 2, F, H)
		end
	end

	Primitives.stage(ctx, "Walls")
	local walls: { Components.WallSpec } = {
		{ name = "Front", centre = Vector3.new(0, F, D / 2), outward = Vector3.zAxis, length = W, height = H },
		{ name = "Back", centre = Vector3.new(0, F, -D / 2), outward = -Vector3.zAxis, length = W, height = H },
		{ name = "Left", centre = Vector3.new(-W / 2, F, 0), outward = -Vector3.xAxis, length = D, height = H },
		{ name = "Right", centre = Vector3.new(W / 2, F, 0), outward = Vector3.xAxis, length = D, height = H },
	}
	local halfSpan = W / 2 + 0.12
	local rise = halfSpan * math.tan(math.rad(bp.Roof.Pitch))
	for _, spec in walls do
		spec.openings = bp.Walls[spec.name]
		Components.timberFrameWall(ctx, spec)
		if spec.name == "Front" or spec.name == "Back" then
			Components.gable(ctx, Components.wallFrame(spec) * CFrame.new(0, H, 0), halfSpan, rise)
		end
	end

	Primitives.stage(ctx, "Roof")
	local r = bp.Roof
	local ridgeY = Components.gableRoof(ctx, {
		eaveY = eaveY,
		halfSpan = halfSpan,
		depth = D,
		pitch = r.Pitch,
		eaveOverhang = r.EaveOverhang,
		gableOverhang = r.GableOverhang,
		thickness = r.Thickness,
		covering = r.Covering,
	})
	local c = bp.Chimney
	if c then
		local roofAt = ridgeY - math.abs(c.X) * math.tan(math.rad(r.Pitch)) + r.Thickness / math.cos(math.rad(r.Pitch))
		Components.chimney(ctx, c.X, c.Z, roofAt + c.AboveRoof)
	end
end

-- Builder for rustic homes (ThatchHouse, tier 1): earth floor, stone skirt, log posts, wattle-and-daub, hipped thatch.
builders.RusticHut = function(ctx, bp)
	local W, D, H = bp.Width, bp.Depth, bp.WallHeight
	local F = bp.FloorRaise
	local rng = Random.new(ctx.seed)

	Primitives.stage(ctx, "Foundation")
	Primitives.box(ctx, "EarthFloor", Vector3.new(W + 0.2, F, D + 0.2), CFrame.new(0, F / 2, 0), "PackedDirt")
	Components.stoneSkirt(ctx, W / 2 + 0.05, D / 2 + 0.05, rng)

	Primitives.stage(ctx, "Frame")
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Components.logPost(ctx, sx * W / 2, sz * D / 2, 0, F + H + 0.05)
		end
	end

	Primitives.stage(ctx, "Walls")
	local walls: { Components.WallSpec } = {
		{ name = "Front", centre = Vector3.new(0, F, D / 2), outward = Vector3.zAxis, length = W, height = H },
		{ name = "Back", centre = Vector3.new(0, F, -D / 2), outward = -Vector3.zAxis, length = W, height = H },
		{ name = "Left", centre = Vector3.new(-W / 2, F, 0), outward = -Vector3.xAxis, length = D, height = H },
		{ name = "Right", centre = Vector3.new(W / 2, F, 0), outward = Vector3.xAxis, length = D, height = H },
	}
	for _, spec in walls do
		spec.openings = bp.Walls[spec.name]
		Components.wattleWall(ctx, spec)
	end
	Components.doorStep(ctx, bp.Walls.Front[1].at, D / 2 + 0.4)

	Primitives.stage(ctx, "Roof")
	local r = bp.Roof
	Components.hipRoof(ctx, {
		wallTop = F + H + 0.1,
		halfX = W / 2 + 0.12,
		halfZ = D / 2 + 0.12,
		pitch = r.Pitch,
		overhang = r.Overhang,
		thickness = r.Thickness,
		covering = r.Covering,
	})
end

-- Builder for stone cottages (StoneHouse, tier 2): solid walls, quoins, stone gables, thatch.
builders.StoneCottage = function(ctx, bp)
	local W, D, F, H, t = bp.Width, bp.Depth, bp.Foundation, bp.WallHeight, bp.WallThickness

	Primitives.stage(ctx, "Foundation")
	Components.foundation(ctx, W, D, F)
	Components.doorStep(ctx, bp.Walls.Front[1].at, D / 2 + 0.45)

	Primitives.stage(ctx, "Walls")
	local walls: { Components.WallSpec } = {
		{ name = "Front", centre = Vector3.new(0, F, D / 2 - t / 2), outward = Vector3.zAxis, length = W, height = H },
		{ name = "Back", centre = Vector3.new(0, F, -D / 2 + t / 2), outward = -Vector3.zAxis, length = W, height = H },
		{ name = "Left", centre = Vector3.new(-W / 2 + t / 2, F, 0), outward = -Vector3.xAxis, length = D - 2 * t, height = H },
		{ name = "Right", centre = Vector3.new(W / 2 - t / 2, F, 0), outward = Vector3.xAxis, length = D - 2 * t, height = H },
	}
	local halfSpan = W / 2
	local rise = halfSpan * math.tan(math.rad(bp.Roof.Pitch))
	for _, spec in walls do
		spec.openings = bp.Walls[spec.name]
		Components.stoneWall(ctx, spec, t)
		if spec.name == "Front" or spec.name == "Back" then
			Components.gable(ctx, Components.wallFrame(spec) * CFrame.new(0, H, 0), halfSpan, rise, "StoneMasonry", t)
		end
	end
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Components.quoins(ctx, sx * W / 2, sz * D / 2, sx, sz, F, H)
		end
	end

	Primitives.stage(ctx, "Roof")
	local r = bp.Roof
	local ridgeY = Components.gableRoof(ctx, {
		eaveY = F + H,
		halfSpan = halfSpan,
		depth = D,
		pitch = r.Pitch,
		eaveOverhang = r.EaveOverhang,
		gableOverhang = r.GableOverhang,
		thickness = r.Thickness,
		covering = r.Covering,
	})
	if bp.ChimneyAboveRidge then
		Components.chimney(ctx, 0, -D / 2 + 0.4, ridgeY + r.Thickness + bp.ChimneyAboveRidge)
	end
end

-- Builder for timber-framed, board-clad barns (StorageBarn).
builders.Barn = function(ctx, bp)
	local W, D, F, H = bp.Width, bp.Depth, bp.Foundation, bp.WallHeight

	Primitives.stage(ctx, "Foundation")
	Primitives.box(ctx, "Plinth", Vector3.new(W + 0.3, F, D + 0.3), CFrame.new(0, F / 2, 0), "RoughStone")
	Primitives.box(ctx, "Floor", Vector3.new(W - 0.1, 0.05, D - 0.1), CFrame.new(0, F + 0.025, 0), "PackedDirt")
	-- Earth ramp up to the cart doors.
	Primitives.wedge(ctx, "Ramp", Vector3.new(3.2, F, 1.0), CFrame.new(0, F / 2, D / 2 + 0.65) * CFrame.Angles(0, math.pi, 0), "PackedDirt")

	Primitives.stage(ctx, "Frame")
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Primitives.box(ctx, "CornerPost", Vector3.new(0.32, H, 0.32), CFrame.new(sx * W / 2, F + H / 2, sz * D / 2), "WeatheredTimber")
		end
	end

	Primitives.stage(ctx, "Walls")
	local walls: { Components.WallSpec } = {
		{ name = "Front", centre = Vector3.new(0, F, D / 2), outward = Vector3.zAxis, length = W, height = H },
		{ name = "Back", centre = Vector3.new(0, F, -D / 2), outward = -Vector3.zAxis, length = W, height = H },
		{ name = "Left", centre = Vector3.new(-W / 2, F, 0), outward = -Vector3.xAxis, length = D, height = H },
		{ name = "Right", centre = Vector3.new(W / 2, F, 0), outward = Vector3.xAxis, length = D, height = H },
	}
	local halfSpan = W / 2 + 0.1
	local rise = halfSpan * math.tan(math.rad(bp.Roof.Pitch))
	for _, spec in walls do
		spec.openings = bp.Walls[spec.name]
		Components.boardWall(ctx, spec)
		if spec.name == "Front" or spec.name == "Back" then
			Components.gable(ctx, Components.wallFrame(spec) * CFrame.new(0, H, 0), halfSpan, rise)
		end
	end

	Primitives.stage(ctx, "Roof")
	local r = bp.Roof
	Components.gableRoof(ctx, {
		eaveY = F + H,
		halfSpan = halfSpan,
		depth = D,
		pitch = r.Pitch,
		eaveOverhang = r.EaveOverhang,
		gableOverhang = r.GableOverhang,
		thickness = r.Thickness,
		covering = r.Covering,
	})
end

-- Builder for open log shelters (StorageShelter): four rough posts, log beams, a mono-pitch thatch
-- roof rising toward the open +Z side, on a packed-earth pad. No walls.
builders.LeanTo = function(ctx, bp)
	local W, D = bp.Width, bp.Depth
	local Hf, Hb = bp.FrontHeight, bp.BackHeight
	local r = bp.Roof

	Primitives.stage(ctx, "Foundation")
	Primitives.box(ctx, "EarthPad", Vector3.new(W + 0.4, 0.06, D + 0.4), CFrame.new(0, 0.03, 0), "PackedDirt")

	Primitives.stage(ctx, "Frame")
	for _, sx in { -1, 1 } do
		Components.logPost(ctx, sx * W / 2, D / 2, 0, Hf + 0.1)
		Components.logPost(ctx, sx * W / 2, -D / 2, 0, Hb + 0.1)
		-- Side beam from back post to front post carries the roof.
		Primitives.cylinder(ctx, "SideBeam", math.sqrt(D * D + (Hf - Hb) ^ 2) + 0.3, 0.16,
			CFrame.lookAt(Vector3.new(sx * W / 2, (Hf + Hb) / 2, 0), Vector3.new(sx * W / 2, Hf, D / 2)) * CFrame.Angles(0, math.pi / 2, 0), "WeatheredTimber")
	end
	for _, edge in { { D / 2, Hf }, { -D / 2, Hb } } do
		Primitives.cylinder(ctx, "CrossBeam", W + 0.4, 0.18, CFrame.new(0, edge[2], edge[1]), "WeatheredTimber")
	end

	Primitives.stage(ctx, "Roof")
	local a, b = Vector3.new(0, Hb + 0.1, -D / 2), Vector3.new(0, Hf + 0.1, D / 2)
	local dir = (b - a).Unit
	local normal = Vector3.new(0, dir.Z, -dir.Y)
	local centre = (a + b) / 2 + normal * (r.Thickness / 2)
	Primitives.box(ctx, "RoofSlope", Vector3.new(W + 2 * r.Overhang, r.Thickness, (b - a).Magnitude + 2 * r.Overhang),
		CFrame.fromMatrix(centre, Vector3.xAxis, normal), r.Covering)
end

-- Builder for a board hut on the bank with a pier behind it (FishermanHut). The door and its steps are
-- on the land side (+Z); the other side is open and leads onto the pier, which stands on posts in the
-- water. Everything under the floor runs deep, so a sloping bank or river bed never shows a gap.
builders.PierHut = function(ctx, bp)
	local W, D, F, H, P = bp.Width, bp.Depth, bp.Foundation, bp.WallHeight, bp.Pier
	local hutW, hutD = bp.HutWidth, D - P
	local hx, hz = hutW / 2, hutD / 2
	local edge = -D / 2 + P -- where the hut ends and the pier begins
	local base = ctx.origin
	local hut = Primitives.toWorld(ctx, CFrame.new(0, 0, D / 2 - hutD / 2))
	local function box(name: string, sx: number, sy: number, sz: number, x: number, y: number, z: number, mat: string)
		Primitives.box(ctx, name, Vector3.new(sx, sy, sz), CFrame.new(x, y, z), mat)
	end
	local function bolt(x: number, y: number, z: number)
		Primitives.cylinder(ctx, "Bolt", 0.05, 0.09, CFrame.new(x, y, z) * CFrame.Angles(0, math.pi / 2, 0), "DarkIron")
	end

	Primitives.stage(ctx, "Foundation")
	-- Pier: planks from the hut out over the water, on posts that turn green at the waterline.
	local planks = 8
	for i = 1, planks do
		local w = W / planks
		box("Floor", w - 0.02, 0.1, P, -W / 2 + (i - 0.5) * w, F - 0.05, -D / 2 + P / 2, "WoodenPlanks")
	end
	-- One slab under the planks: whoever walks the pier must never find a gap between two of them.
	box("Floor", W - 0.1, 0.06, P + 0.1, 0, F - 0.05, -D / 2 + P / 2 + 0.05, "WoodenPlanks")
	box("DeckBeam", W + 0.06, 0.2, 0.14, 0, F - 0.17, -D / 2 + 0.05, "LightTimber")
	for _, sx in { -1, 1 } do
		box("DeckBeam", 0.14, 0.2, P, sx * (W / 2 - 0.05), F - 0.17, -D / 2 + P / 2, "LightTimber")
	end
	local gap = bp.PierGap / 2 -- the open middle of the pier's end, where the fishermen stand
	local rail = F + 0.72
	for _, sx in { -1, 1 } do
		for _, x in { sx * (W / 2 - 0.08), sx * gap } do
			box("PierPost", 0.24, rail + 0.1 + 4, 0.24, x, (rail + 0.1 - 4) / 2, -D / 2 + 0.05, "LightTimber")
			box("PostFoot", 0.27, 3.3, 0.27, x, -2.4, -D / 2 + 0.05, "MossyTimber") -- banks stand about a metre above the water
			bolt(x, F - 0.17, -D / 2 - 0.09)
			bolt(x, rail - 0.05, -D / 2 - 0.09)
		end
		local outer = sx * (W / 2 - 0.08)
		box("Rail", math.abs(outer - sx * gap), 0.12, 0.12, (outer + sx * gap) / 2, rail - 0.05, -D / 2 + 0.05, "LightTimber")
		box("Baluster", 0.08, 0.66, 0.08, (outer + sx * gap) / 2, F + 0.33, -D / 2 + 0.05, "LightTimber")
		box("Rail", 0.12, 0.12, P - 0.1, outer, rail - 0.05, -D / 2 + P / 2 + 0.05, "LightTimber")
		for i = 1, 3 do
			box("Baluster", 0.08, 0.66, 0.08, outer, F + 0.33, -D / 2 + P * i / 4 + 0.05, "LightTimber")
		end
		Primitives.beam(ctx, "PierBrace", Vector3.new(outer, F - 0.75, -D / 2 + 0.1), Vector3.new(outer, F - 0.22, -D / 2 + 0.65), 0.1, 0.1, "LightTimber")
	end

	-- Hut floor on a weathered skirt, and steps down to the bank. Built about the middle of the hut.
	ctx.origin = hut
	box("Floor", hutW - 0.1, 0.1, hutD + 0.12, 0, F - 0.05, 0.06, "WoodenPlanks") -- out as far as the top step
	for _, s in { -1, 1 } do
		box("Skirt", 0.1, F + 2.5, hutD - 0.1, s * (hx - 0.02), (F - 2.5) / 2 - 0.05, 0, "RoofShingle")
		box("Skirt", hutW - 0.1, F + 2.5, 0.1, 0, (F - 2.5) / 2 - 0.05, s * (hz - 0.02), "RoofShingle")
		box("BaseBeam", 0.2, 0.22, hutD - 0.1, s * (hx + 0.01), F - 0.12, 0, "RoofShingle")
		box("BaseBeam", hutW - 0.1, 0.22, 0.2, 0, F - 0.12, s * (hz + 0.01), "RoofShingle")
	end
	for i = 1, 3 do
		local top = F - F / 4 * i
		box("DoorStep", 1.3, top + 0.6, 0.28, bp.Walls.Front[1].at, (top - 0.6) / 2, hz + 0.1 + 0.27 * (i - 0.5), "LightTimber")
	end

	Primitives.stage(ctx, "Frame")
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			box("CornerPost", 0.28, F + H + 2.8, 0.28, sx * hx, (F + H - 2.8) / 2, sz * hz, "WeatheredTimber")
			bolt(sx * hx, F - 0.12, sz * (hz + 0.14))
			bolt(sx * hx, F + H - 0.14, sz * (hz + 0.14))
		end
		box("PostFoot", 0.31, 2.1, 0.31, sx * hx, -1.8, -hz, "MossyTimber")
		-- Knee braces under the header of the open side.
		Primitives.beam(ctx, "KneeBrace", Vector3.new(sx * hx, F + H - 0.85, -hz), Vector3.new(sx * (hx - 0.65), F + H - 0.2, -hz), 0.14, 0.14, "WeatheredTimber")
	end
	box("Header", hutW, 0.24, 0.24, 0, F + H - 0.12, -hz, "WeatheredTimber")

	Primitives.stage(ctx, "Walls")
	local halfSpan = hx + 0.1
	local rise = halfSpan * math.tan(math.rad(bp.Roof.Pitch))
	local walls: { Components.WallSpec } = {
		{ name = "Front", centre = Vector3.new(0, F, hz), outward = Vector3.zAxis, length = hutW, height = H },
		{ name = "Back", centre = Vector3.new(0, F, -hz), outward = -Vector3.zAxis, length = hutW, height = H },
		{ name = "Left", centre = Vector3.new(-hx, F, 0), outward = -Vector3.xAxis, length = hutD, height = H },
		{ name = "Right", centre = Vector3.new(hx, F, 0), outward = Vector3.xAxis, length = hutD, height = H },
	}
	for _, spec in walls do
		spec.openings = bp.Walls[spec.name]
		if spec.name ~= "Back" then
			Components.boardWall(ctx, spec)
		end
		if spec.name == "Front" or spec.name == "Back" then
			Components.gable(ctx, Components.wallFrame(spec) * CFrame.new(0, H, 0), halfSpan, rise)
		end
	end

	Primitives.stage(ctx, "Roof")
	local r = bp.Roof
	local ridgeY = Components.gableRoof(ctx, {
		eaveY = F + H,
		halfSpan = halfSpan,
		depth = hutD,
		pitch = r.Pitch,
		eaveOverhang = r.EaveOverhang,
		gableOverhang = r.GableOverhang,
		thickness = r.Thickness,
		covering = r.Covering,
	})
	-- Layered courses of straw, each lapping over the one below, and rope round the ridge roll.
	local p = math.rad(r.Pitch)
	local slope = halfSpan / math.cos(p) + r.EaveOverhang
	local length = hutD + r.GableOverhang * 2
	for _, side in { -1, 1 } do
		local dir = Vector3.new(side * math.cos(p), -math.sin(p), 0)
		local normal = Vector3.new(side * math.sin(p), math.cos(p), 0)
		for i = 1, 3 do
			local mid = Vector3.new(0, ridgeY, 0) + dir * (slope * (i - 0.5) / 3) + normal * (r.Thickness + 0.03)
			Primitives.box(ctx, "ThatchCourse", Vector3.new(slope / 3 + 0.1, 0.1, length + 0.06), CFrame.fromMatrix(mid, dir, normal) * CFrame.Angles(0, 0, math.rad(6)), r.Covering)
		end
	end
	for i = 0, 5 do
		Primitives.cylinder(ctx, "RidgeRope", 0.07, 0.5, CFrame.new(0, ridgeY + r.Thickness / math.cos(p) - 0.12, (i / 5 - 0.5) * (length - 0.15)) * CFrame.Angles(0, math.pi / 2, 0), "Burlap")
	end

	-- Seen from the water: the fish sign on the header, and a net hung from the left post to dry.
	Primitives.stage(ctx, "Details")
	ctx.origin = base
	local signY, signZ = F + H + 0.16, edge - 0.2
	box("SignFrame", 1.34, 0.72, 0.05, 0, signY, signZ + 0.02, "WeatheredTimber")
	box("Sign", 1.24, 0.62, 0.07, 0, signY, signZ, "SignBoard")
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			bolt(sx * 0.54, signY + sy * 0.23, signZ - 0.04)
		end
	end
	local face = signZ - 0.035
	local function dot(x: number, y: number): Vector3
		return Vector3.new(x, signY + y, face)
	end
	local top = { { -0.42, 0 }, { -0.28, 0.1 }, { -0.05, 0.14 }, { 0.2, 0.05 } } -- nose to tail along the back
	for i = 1, #top - 1 do
		local a, b = top[i], top[i + 1]
		for _, sy in { -1, 1 } do
			Primitives.triangle(ctx, "PaintedFish", dot(a[1], 0), dot(a[1] + 0.001, sy * a[2] + 0.002 * sy), dot(b[1], sy * b[2]), 0.015, -Vector3.zAxis, "SignPaint")
			Primitives.triangle(ctx, "PaintedFish", dot(a[1], 0), dot(b[1], 0), dot(b[1], sy * b[2]), 0.015, -Vector3.zAxis, "SignPaint")
		end
	end
	Primitives.triangle(ctx, "PaintedFish", dot(0.16, 0), dot(0.42, 0.16), dot(0.42, -0.16), 0.015, -Vector3.zAxis, "SignPaint")
	Primitives.triangle(ctx, "PaintedFish", dot(-0.12, 0.1), dot(0.05, 0.22), dot(0.08, 0.08), 0.015, -Vector3.zAxis, "SignPaint")
	Primitives.cylinder(ctx, "PaintedEye", 0.02, 0.04, CFrame.new(-0.29, signY + 0.025, face - 0.02) * CFrame.Angles(0, math.pi / 2, 0), "SignBoard")

	local a, b = Vector3.new(hx, F + 1.75, edge - 0.18), Vector3.new(hx - 0.35, F + 1.8, edge - 0.18)
	local c, d = Vector3.new(hx - 0.05, F + 0.12, edge - 0.42), Vector3.new(hx - 0.95, F + 0.12, edge - 0.32)
	local function net(u: number, v: number): Vector3
		return a:Lerp(b, u):Lerp(c:Lerp(d, u), v) - Vector3.new(0, 0.12 * math.sin(math.pi * u) * v, 0.1 * math.sin(math.pi * v))
	end
	local function cord(p0: Vector3, p1: Vector3, w: number)
		Primitives.beam(ctx, "Net", p0, p1, w, w, "WovenLinen")
	end
	local across, down = 4, 6
	for i = 0, across - 1 do
		for k = 0, down - 1 do
			local u0, u1, v0, v1 = i / across, (i + 1) / across, k / down, (k + 1) / down
			if (i + k) % 2 == 0 then
				cord(net(u0, v0), net(u1, v1), 0.025)
			else
				cord(net(u1, v0), net(u0, v1), 0.025)
			end
		end
	end
	for _, u in { 0, 1 } do
		cord(net(u, 0), net(u, 0.5), 0.045)
		cord(net(u, 0.5), net(u, 1), 0.045)
	end
	for _, v in { 0, 1 } do
		cord(net(0, v), net(0.5, v), 0.045)
		cord(net(0.5, v), net(1, v), 0.045)
	end
end

-- Builder for a mine's pithead (StoneMine, IronMine): board walls on three sides, open front, over a shaft
-- with a timber collar, a ladder and a windlass. Miners stand between the shaft and the front.
builders.Pithead = function(ctx, bp)
	local W, D, F, H = bp.Width, bp.Depth, bp.Foundation, bp.WallHeight
	local hx, hz = W / 2, D / 2
	local function box(name: string, sx: number, sy: number, sz: number, x: number, y: number, z: number, mat: string)
		Primitives.box(ctx, name, Vector3.new(sx, sy, sz), CFrame.new(x, y, z), mat)
	end

	Primitives.stage(ctx, "Foundation")
	box("EarthPad", W + 0.5, F, D + 0.7, 0, F / 2, 0.1, "PackedDirt")
	for _, sx in { -1, 1 } do
		box("Kerb", 0.4, 0.9, D + 0.1, sx * hx, -0.08, 0, "StoneMasonry") -- deep, so sloping ground shows no gap
	end
	box("Kerb", W, 0.9, 0.4, 0, -0.08, -hz, "StoneMasonry")

	Primitives.stage(ctx, "Shaft")
	local z0, sw, sd = -0.45, 2.3, 1.5 -- its middle, width and depth
	box("Pit", sw, 0.04, sd, 0, F + 0.01, z0, "Charcoal")
	for _, s in { -1, 1 } do
		box("Collar", sw + 0.5, 0.26, 0.24, 0, F + 0.12, z0 + s * (sd / 2 + 0.08), "WeatheredTimber")
		box("Collar", 0.24, 0.22, sd, s * (sw / 2 + 0.1), F + 0.1, z0, "LightTimber")
		box("WindlassPost", 0.16, 1.3, 0.16, s * (sw / 2 + 0.1), F + 0.75, z0, "WeatheredTimber")
	end
	Primitives.cylinder(ctx, "Drum", sw + 0.5, 0.2, CFrame.new(0, F + 1.3, z0), "LightTimber")
	for _, x in { -0.14, 0, 0.14 } do
		Primitives.cylinder(ctx, "RopeCoil", 0.12, 0.27, CFrame.new(x, F + 1.3, z0), "Burlap")
	end
	box("Crank", 0.06, 0.4, 0.06, sw / 2 + 0.32, F + 1.14, z0, "DarkIron")
	Primitives.cylinder(ctx, "CrankGrip", 0.26, 0.07, CFrame.new(sw / 2 + 0.44, F + 0.96, z0), "LightTimber")
	box("Rope", 0.045, 0.75, 0.045, 0, F + 0.9, z0 + 0.12, "Burlap")
	Primitives.cylinder(ctx, "Bucket", 0.36, 0.4, CFrame.new(0, F + 0.4, z0 + 0.12) * CFrame.Angles(0, 0, math.pi / 2), "WoodenPlanks")
	Primitives.cylinder(ctx, "BucketHoop", 0.06, 0.43, CFrame.new(0, F + 0.46, z0 + 0.12) * CFrame.Angles(0, 0, math.pi / 2), "DarkIron")
	for _, s in { -1, 1 } do
		Primitives.beam(ctx, "LadderRail", Vector3.new(-0.8 + s * 0.2, F, z0 - 0.45), Vector3.new(-0.8 + s * 0.2, F + 1.25, z0 - 0.75), 0.07, 0.07, "LightTimber")
	end
	for i = 1, 4 do
		box("Rung", 0.4, 0.05, 0.05, -0.8, F + 0.28 * i, z0 - 0.45 - 0.067 * i, "LightTimber")
	end

	Primitives.stage(ctx, "Frame")
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			box("CornerPost", 0.3, F + H + 0.5, 0.3, sx * hx, (F + H - 0.5) / 2, sz * hz, "WeatheredTimber")
		end
		Primitives.beam(ctx, "KneeBrace", Vector3.new(sx * hx, F + H - 0.9, hz), Vector3.new(sx * (hx - 0.75), F + H - 0.2, hz), 0.16, 0.16, "WeatheredTimber")
	end
	box("Header", W, 0.28, 0.28, 0, F + H - 0.12, hz, "WeatheredTimber")

	Primitives.stage(ctx, "Walls")
	local halfSpan = hx + 0.1
	local rise = halfSpan * math.tan(math.rad(bp.Roof.Pitch))
	local walls: { Components.WallSpec } = {
		{ name = "Front", centre = Vector3.new(0, F, hz), outward = Vector3.zAxis, length = W, height = H },
		{ name = "Back", centre = Vector3.new(0, F, -hz), outward = -Vector3.zAxis, length = W, height = H },
		{ name = "Left", centre = Vector3.new(-hx, F, 0), outward = -Vector3.xAxis, length = D, height = H },
		{ name = "Right", centre = Vector3.new(hx, F, 0), outward = Vector3.xAxis, length = D, height = H },
	}
	for _, spec in walls do
		if spec.name ~= "Front" then
			Components.boardWall(ctx, spec)
		end
		if spec.name == "Front" or spec.name == "Back" then
			Components.gable(ctx, Components.wallFrame(spec) * CFrame.new(0, H, 0), halfSpan, rise)
		end
	end

	Primitives.stage(ctx, "Roof")
	local r = bp.Roof
	Components.gableRoof(ctx, {
		eaveY = F + H,
		halfSpan = halfSpan,
		depth = D,
		pitch = r.Pitch,
		eaveOverhang = r.EaveOverhang,
		gableOverhang = r.GableOverhang,
		thickness = r.Thickness,
		covering = r.Covering,
	})

	-- Crossed picks over the entrance.
	Primitives.stage(ctx, "Details")
	for _, s in { -1, 1 } do
		local cf = CFrame.new(0, F + H + 0.62, hz + 0.2 + s * 0.03) * CFrame.Angles(0, 0, s * 0.75)
		Primitives.box(ctx, "PickHaft", Vector3.new(0.07, 1.15, 0.05), cf, "LightTimber")
		for _, e in { -1, 1 } do
			Primitives.box(ctx, "PickHead", Vector3.new(0.34, 0.09, 0.07), cf * CFrame.new(e * 0.15, 0.48, 0) * CFrame.Angles(0, 0, -e * 0.3), "DarkIron")
		end
	end
end

local BUILDER_FOR = table.freeze({
	StorageShelter = "LeanTo",
	StorageHut = "RusticHut",
	Storehouse = "StoneCottage",
	StorageBarn = "Barn",
	StoneHouse = "StoneCottage",
	ThatchHouse = "RusticHut",
	WoodenHouse = "TimberHouse",
	GathererHut = "RusticHut",
	HunterCabin = "Barn",
	FishermanHut = "PierHut",
	Woodcutter = "LeanTo",
	Blacksmith = "StoneCottage",
	StoneMine = "Pithead",
	IronMine = "Pithead",
	Tailor = "TimberHouse",
})

local function blueprintBuilder(id: string): string
	local b = BUILDER_FOR[id]
	if not b then
		error(`No builder registered for blueprint '{id}'`)
	end
	return b
end

-- The set entrance, as invisible markers on the hull: villagers walk to Entrance_1 in front of the
-- door, then straight in to Inside_1. Width is how much of the front they can pass through. It is the
-- blueprint's front door, or for a shed with no walls the open front; `Entrance = { x, width }` picks
-- a stretch of the front that is clear of goods. `Work = { x, z }` adds Work_1, where a craftsman stands.
local function markEntrance(ctx: Primitives.Ctx, bp: any, hull: BasePart)
	local x, width, open = 0, bp.Width - 0.6, true
	for _, o in if bp.Walls then bp.Walls.Front else {} do
		if o.kind == "Door" then
			x, width, open = o.at, o.width, false
		end
	end
	if bp.Entrance then
		x, width = bp.Entrance[1], bp.Entrance[2]
	end
	local front = bp.Depth / 2
	Primitives.attachment(ctx, "Entrance_1", Vector3.new(x, 0, front + 1), hull):SetAttribute("Width", width)
	Primitives.attachment(ctx, "Inside_1", Vector3.new(x, 0, front - (if open then 0.7 else 1.2)), hull)
	if bp.Work then
		Primitives.attachment(ctx, "Work_1", Vector3.new(bp.Work[1], 0, bp.Work[2]), hull)
	end
end

-- Builds a blueprint into a Model at `origin` (ground centre). seed drives colour variation.
function AssetFactory.build(id: string, origin: CFrame, seed: number): Model
	local module = Blueprints:FindFirstChild(id)
	assert(module and module:IsA("ModuleScript"), `Unknown blueprint '{id}'`)
	local bp = (require :: any)(module)
	local ctx = Primitives.newCtx(id, origin, seed)
	builders[blueprintBuilder(id)](ctx, bp)

	-- Storage markers: hoist beam over the door and goods piled outside (see Components.hoist, Props).
	if bp.Hoist then
		Primitives.stage(ctx, "Hoist")
		Components.hoist(ctx, bp.Depth / 2, bp.Hoist.Height, bp.Hoist.Reach)
	end
	if bp.Goods then
		Primitives.stage(ctx, "Goods")
		local base = ctx.origin
		for i, g in bp.Goods do
			ctx.origin = base
			ctx.origin = Primitives.toWorld(ctx, CFrame.new(g[2], g[5] or 0, g[3]) * CFrame.Angles(0, math.rad(g[4]), 0))
			local builder = (Props :: any)[g[1]]
			assert(builder, `Unknown prop '{g[1]}' in {id}`)
			builder(ctx, Random.new(seed + i))
		end
		ctx.origin = base
	end

	-- One simplified collision hull for pathfinding and placement; detail parts never collide.
	ctx.group = ctx.model
	local height = (bp.Foundation or bp.FloorRaise or 0) + bp.WallHeight
	local hull = Primitives.box(ctx, "CollisionHull", Vector3.new(bp.Width, height, bp.Depth), CFrame.new(0, height / 2, 0), "WeatheredTimber")
	hull.Transparency = 1
	hull.CanCollide = true
	hull.CastShadow = false
	ctx.count -= 1 -- the hull is not a visible part
	ctx.model.PrimaryPart = hull
	markEntrance(ctx, bp, hull)

	ctx.model:SetAttribute("AssetId", id)
	ctx.model:SetAttribute("FactoryVersion", AssetFactory.VERSION)
	ctx.model:SetAttribute("Seed", seed)
	if bp.Tier then
		ctx.model:SetAttribute("Tier", bp.Tier)
	end
	ctx.model:SetAttribute("PartCount", ctx.count)
	return ctx.model
end

-- Builds a yard prop (see Props.luau) at `origin`. Props have no collision hull: villagers walk round them
-- using their footprint attribute instead.
function AssetFactory.prop(id: string, origin: CFrame, seed: number, ...: any): Model
	local builder = (Props :: any)[id]
	assert(builder, `Unknown prop '{id}'`)
	local ctx = Primitives.newCtx(id, origin, seed)
	builder(ctx, Random.new(seed), ...)
	ctx.model:SetAttribute("AssetId", id)
	ctx.model:SetAttribute("FactoryVersion", AssetFactory.VERSION)
	ctx.model:SetAttribute("Seed", seed)
	ctx.model:SetAttribute("PartCount", ctx.count)
	return ctx.model
end

-- Builds a tree ("Oak", "Pine" or "Birch") at `origin`. Same seed, same tree.
function AssetFactory.tree(species: string, origin: CFrame, seed: number): Model
	local builder = (Trees :: any)[species]
	assert(builder, `Unknown tree '{species}'`)
	local ctx = Primitives.newCtx(species, origin, seed)
	builder(ctx, Random.new(seed), TreeHeights[species])
	ctx.model:SetAttribute("AssetId", species)
	ctx.model:SetAttribute("FactoryVersion", AssetFactory.VERSION)
	ctx.model:SetAttribute("Seed", seed)
	ctx.model:SetAttribute("PartCount", ctx.count)
	return ctx.model
end

-- Fuses a model's parts into one solid per material, keeping every part's colour. For models that
-- are cloned in large numbers (trees): far fewer instances, and clones of one solid are drawn
-- together, so removing one no longer makes the client rebuild its whole neighbourhood. Scenery
-- only: the result has no collision and is not hit by rays. Yields. If the solid modelling
-- service fails, the model is left as it was.
function AssetFactory.merge(model: Model)
	local pivot = model:GetPivot()
	local groups: { [string]: { BasePart } } = {}
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			local key = p.Material.Name .. "|" .. p.MaterialVariant
			groups[key] = groups[key] or {}
			table.insert(groups[key], p)
		end
	end
	local count = 0
	for _, list in groups do
		local first = list[1]
		if #list > 1 then
			local ok, solids = pcall(function()
				return GeometryService:UnionAsync(first, table.move(list, 2, #list, 1, {}), {
					SplitApart = false,
					-- Not Box: sky light is blocked by the collision shape, and a box darkens the ground.
					CollisionFidelity = Enum.CollisionFidelity.Default,
					RenderFidelity = Enum.RenderFidelity.Automatic,
				})
			end)
			if ok and solids[1] then
				local solid = solids[1] :: PartOperation
				solid.Name = first.Name
				solid.Material = first.Material
				solid.MaterialVariant = first.MaterialVariant
				solid.UsePartColor = false
				solid.SmoothingAngle = 50 -- round crowns stay smooth, flat needles stay flat
				solid.Anchored = true
				solid.CanCollide, solid.CanQuery, solid.CanTouch = false, false, false
				solid.Parent = model
				for _, p in list do
					p:Destroy()
				end
				count += 1
				continue
			end
			warn(`[AssetFactory] could not merge {model.Name}: {solids}`)
		end
		count += #list
	end
	model.WorldPivot = pivot
	model:SetAttribute("PartCount", count)
end

-- Builds a static villager stand-in at `origin` (feet). opts.profession = "Farmer" adds a straw hat.
function AssetFactory.villager(origin: CFrame, seed: number, opts: Characters.VillagerOptions?): Model
	local ctx = Primitives.newCtx("Villager", origin, seed)
	Characters.Villager(ctx, Random.new(seed), opts)
	ctx.model:SetAttribute("AssetId", "Villager")
	ctx.model:SetAttribute("FactoryVersion", AssetFactory.VERSION)
	ctx.model:SetAttribute("Seed", seed)
	ctx.model:SetAttribute("PartCount", ctx.count)
	return ctx.model
end

-- Builds a placeholder animal ("Deer") at `origin` (feet), facing +Z. opts.stag adds antlers.
function AssetFactory.animal(species: string, origin: CFrame, seed: number, opts: Characters.AnimalOptions?): Model
	local builder = (Characters :: any)[species]
	assert(builder and species ~= "Villager", `Unknown animal '{species}'`)
	local ref = Scale.Reference.Animals :: any
	local ctx = Primitives.newCtx(species, origin, seed)
	builder(ctx, Random.new(seed), ref[species .. "Withers"], ref[species .. "Length"], opts)
	ctx.model:SetAttribute("AssetId", species)
	ctx.model:SetAttribute("FactoryVersion", AssetFactory.VERSION)
	ctx.model:SetAttribute("Seed", seed)
	ctx.model:SetAttribute("PartCount", ctx.count)
	return ctx.model
end

return table.freeze(AssetFactory)
