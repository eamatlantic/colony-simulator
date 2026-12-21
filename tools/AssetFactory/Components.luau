--!strict
-- Asset Factory layer 2: reusable architectural components built from Primitives.
-- All inputs in METRES, model-local. Walls are built in their own frame:
-- x runs along the wall, y is up from the wall base, z points outward.

local Primitives = require(script.Parent.Primitives)

type Ctx = Primitives.Ctx

export type Opening = {
	kind: string, -- "Door" | "Window"
	at: number, -- centre along the wall, metres from the wall centre
	width: number,
	height: number,
	sill: number, -- bottom of the opening above the wall base (0 for doors)
	single: boolean?, -- board walls: one plank door instead of a pair of barn doors
}

export type WallSpec = {
	name: string,
	centre: Vector3, -- base centre of the wall, model-local
	outward: Vector3, -- horizontal unit vector
	length: number,
	height: number,
	openings: { Opening }?,
}

local Components = {}

-- Timber and infill sections (metres). Timbers are deeper than the plaster so they stand proud on both faces.
local T = 0.18 -- timber face width
local TD = 0.24 -- timber depth through the wall
local PLASTER = 0.14
local CORNER = 0.28
local RAIL_Y = 1.0
local MAX_BAY = 1.5

local function wallFrame(spec: WallSpec): CFrame
	local outward = spec.outward.Unit
	local right = Vector3.yAxis:Cross(outward)
	return CFrame.fromMatrix(spec.centre, right, Vector3.yAxis, outward)
end
Components.wallFrame = wallFrame

function Components.foundation(ctx: Ctx, width: number, depth: number, height: number)
	Primitives.box(ctx, "Plinth", Vector3.new(width + 0.3, height, depth + 0.3), CFrame.new(0, height / 2, 0), "StoneMasonry")
	Primitives.box(ctx, "Floor", Vector3.new(width - 0.1, 0.05, depth - 0.1), CFrame.new(0, height + 0.025, 0), "WoodenPlanks")
end

function Components.cornerPost(ctx: Ctx, x: number, z: number, baseY: number, height: number)
	Primitives.box(ctx, "CornerPost", Vector3.new(CORNER, height, CORNER), CFrame.new(x, baseY + height / 2, z), "WeatheredTimber")
end

-- Timber-frame wall with plaster infill, door and window openings, studs, rails and braces.
function Components.timberFrameWall(ctx: Ctx, spec: WallSpec)
	local cf = wallFrame(spec)
	local L, H = spec.length, spec.height
	local openings = table.clone(spec.openings or {})
	table.sort(openings, function(a, b)
		return a.at < b.at
	end)

	local function wbox(name: string, sx: number, sy: number, sz: number, x: number, y: number, z: number, mat: string)
		return Primitives.box(ctx, name, Vector3.new(sx, sy, sz), cf * CFrame.new(x, y, z), mat)
	end
	local function post(x: number, y0: number, y1: number)
		if y1 - y0 > 0.05 then
			wbox("Stud", T, y1 - y0, TD, x, (y0 + y1) / 2, 0, "WeatheredTimber")
		end
	end
	local function hbeam(name: string, x0: number, x1: number, y: number)
		if x1 - x0 > 0.05 then
			wbox(name, x1 - x0, T, TD, (x0 + x1) / 2, y, 0, "WeatheredTimber")
		end
	end
	local function brace(x0: number, y0: number, x1: number, y1: number)
		local a = cf:PointToWorldSpace(Vector3.new(x0, y0, 0))
		local b = cf:PointToWorldSpace(Vector3.new(x1, y1, 0))
		Primitives.beam(ctx, "Brace", a, b, TD * 0.95, T * 0.85, "WeatheredTimber")
	end

	-- Sill beam and top plate run the full length.
	hbeam("SillBeam", -L / 2, L / 2, T / 2)
	hbeam("TopPlate", -L / 2, L / 2, H - T / 2)

	-- Solid intervals between openings (inside the corner posts).
	local solids: { { number } } = {}
	local cursor = -L / 2 + CORNER / 2
	for _, o in openings do
		local left = o.at - o.width / 2 - T
		table.insert(solids, { cursor, left })
		cursor = o.at + o.width / 2 + T
	end
	table.insert(solids, { cursor, L / 2 - CORNER / 2 })

	for i, s in solids do
		local a, b = s[1], s[2]
		local w = b - a
		if w > 0.05 then
			wbox("Infill", w, H, PLASTER, (a + b) / 2, H / 2, 0, "AgedPlaster")
			hbeam("Rail", a, b, RAIL_Y)
			local n = math.max(1, math.ceil(w / MAX_BAY))
			local bay = w / n
			for k = 1, n - 1 do
				post(a + bay * k, T, H - T)
			end
			-- Braces in the outermost bays form the chevron pattern that reads from the camera.
			if bay > 0.6 then
				if i == 1 then
					brace(a + 0.05, T, a + bay - 0.05, RAIL_Y - T / 2)
					brace(a + 0.05, H - T, a + bay - 0.05, RAIL_Y + T / 2)
				end
				if i == #solids then
					brace(b - 0.05, T, b - bay + 0.05, RAIL_Y - T / 2)
					brace(b - 0.05, H - T, b - bay + 0.05, RAIL_Y + T / 2)
				end
			end
		end
	end

	for _, o in openings do
		local x0, x1 = o.at - o.width / 2, o.at + o.width / 2
		local top = o.sill + o.height
		post(x0 - T / 2, T, H - T)
		post(x1 + T / 2, T, H - T)
		hbeam("Lintel", x0, x1, top + T / 2)
		if H - T - (top + T) > 0.02 then
			wbox("Infill", o.width, H - T - (top + T), PLASTER, o.at, (top + T + H - T) / 2, 0, "AgedPlaster")
		end
		if o.kind == "Door" then
			Components.door(ctx, cf, o)
		else
			hbeam("WindowSill", x0 - T, x1 + T, o.sill - T / 2)
			if o.sill - T > 0.02 then
				wbox("Infill", o.width, o.sill - T, PLASTER, o.at, o.sill / 2, 0, "AgedPlaster")
			end
			Components.window(ctx, cf, o)
		end
	end
end

-- Groups the parts `build` makes as one door leaf the client can swing inwards (DoorController). The
-- group's pivot is the hinge: X along the wall, +Z out of the building. The leaf spans `width` metres
-- from it, towards +X when `side` is 1 and towards -X when it is -1.
function Components.hung(ctx: Ctx, hinge: CFrame, width: number, side: number, pair: boolean, build: () -> ())
	local leaf = Instance.new("Model")
	leaf.Name = "Door"
	leaf.WorldPivot = Primitives.toWorld(ctx, hinge)
	leaf:SetAttribute("Width", width)
	leaf:SetAttribute("Side", side)
	leaf:SetAttribute("Pair", pair)
	local group = ctx.group
	leaf.Parent = group
	ctx.group = leaf
	build()
	ctx.group = group
end

-- Plank door set slightly into the opening, with forged-iron strap hinges.
function Components.door(ctx: Ctx, wallCF: CFrame, o: Opening)
	Components.hung(ctx, wallCF * CFrame.new(o.at - o.width / 2, 0, -0.03), o.width, 1, false, function()
		Components.doorLeaf(ctx, wallCF, o)
	end)
end

function Components.doorLeaf(ctx: Ctx, wallCF: CFrame, o: Opening)
	local leafT = 0.06
	local z = -0.03
	Primitives.box(ctx, "DoorLeaf", Vector3.new(o.width - 0.03, o.height - 0.02, leafT), wallCF * CFrame.new(o.at, o.height / 2, z), "WoodenPlanks")
	for _, y in { 0.35, o.height - 0.35 } do
		Primitives.box(ctx, "Hinge", Vector3.new(o.width * 0.7, 0.06, 0.02), wallCF * CFrame.new(o.at - o.width * 0.12, y, z + leafT / 2 + 0.01), "ForgedIron")
	end
	Primitives.box(ctx, "Latch", Vector3.new(0.05, 0.12, 0.05), wallCF * CFrame.new(o.at + o.width * 0.35, 1.0, z + leafT / 2 + 0.03), "ForgedIron")
end

-- Fills a window opening: a dark pane set back in the wall, so the hollow building behind never shows,
-- and crossed wooden bars in front of it. `faceZ` is the wall's outer face.
function Components.windowBars(ctx: Ctx, wallCF: CFrame, o: Opening, faceZ: number)
	local at = wallCF * CFrame.new(o.at, o.sill + o.height / 2, 0)
	Primitives.box(ctx, "WindowDark", Vector3.new(o.width + 0.02, o.height + 0.02, 0.03), at * CFrame.new(0, 0, 0.06 - faceZ), "Charcoal")
	Primitives.box(ctx, "WindowBar", Vector3.new(0.05, o.height + 0.02, 0.04), at * CFrame.new(0, 0, faceZ - 0.09), "LightTimber")
	Primitives.box(ctx, "WindowBar", Vector3.new(o.width + 0.02, 0.05, 0.035), at * CFrame.new(0, 0, faceZ - 0.09), "LightTimber")
end

-- Window opening with a pair of open plank shutters on the outer face.
function Components.window(ctx: Ctx, wallCF: CFrame, o: Opening, faceZ: number?)
	local leafW = o.width / 2
	local z = (faceZ or TD / 2) + 0.03
	Components.windowBars(ctx, wallCF, o, faceZ or TD / 2)
	for _, side in { -1, 1 } do
		local x = o.at + side * (o.width / 2 + T + leafW / 2 + 0.01)
		Primitives.box(ctx, "Shutter", Vector3.new(leafW, o.height, 0.05), wallCF * CFrame.new(x, o.sill + o.height / 2, z), "WoodenPlanks")
	end
end

-- Triangular gable infill above a wall's top plate. frame is the wall frame raised to the top plate.
function Components.gable(ctx: Ctx, frame: CFrame, halfWidth: number, rise: number, mat: string?, thickness: number?)
	-- Wedge: vertical face at local +Z, slope toward local -Z. Map local Z to "toward the centre line".
	for _, side in { 1, -1 } do
		local rot = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 0, side), Vector3.yAxis, Vector3.new(-side, 0, 0))
		Primitives.wedge(
			ctx,
			"GableBoards",
			Vector3.new(thickness or PLASTER, rise, halfWidth),
			frame * CFrame.new(side * halfWidth / 2, rise / 2, 0) * rot,
			mat or "WoodenPlanks"
		)
	end
	if mat then
		return -- solid (e.g. stone) gables carry no exposed timbers
	end
	-- King post and two struts.
	Primitives.box(ctx, "KingPost", Vector3.new(T, rise - 0.2, TD), frame * CFrame.new(0, (rise - 0.2) / 2, 0), "WeatheredTimber")
	for _, side in { 1, -1 } do
		local a = frame:PointToWorldSpace(Vector3.new(0, rise * 0.45, 0))
		local b = frame:PointToWorldSpace(Vector3.new(side * halfWidth * 0.62, 0.05, 0))
		Primitives.beam(ctx, "Strut", a, b, TD * 0.95, T * 0.85, "WeatheredTimber")
	end
end

export type RoofSpec = {
	eaveY: number, -- height of the wall top
	halfSpan: number, -- from ridge line to the outer face of the eave wall
	depth: number, -- along the ridge (Z), without overhang
	pitch: number, -- degrees
	eaveOverhang: number,
	gableOverhang: number,
	thickness: number,
	covering: string, -- material key
}

-- Gable roof, ridge along Z. Returns the ridge height.
function Components.gableRoof(ctx: Ctx, r: RoofSpec): number
	local p = math.rad(r.pitch)
	local rise = r.halfSpan * math.tan(p)
	local ridgeY = r.eaveY + rise
	local slope = r.halfSpan / math.cos(p) + r.eaveOverhang
	local length = r.depth + r.gableOverhang * 2
	for _, side in { 1, -1 } do
		local dir = Vector3.new(side * math.cos(p), -math.sin(p), 0)
		local normal = Vector3.new(side * math.sin(p), math.cos(p), 0)
		local centre = Vector3.new(0, ridgeY, 0) + dir * (slope / 2) + normal * (r.thickness / 2)
		local cf = CFrame.fromMatrix(centre, dir, normal)
		Primitives.box(ctx, "RoofSlope", Vector3.new(slope, r.thickness, length), cf, r.covering)
		-- Eave beam: a darker timber line under the thatch edge sharpens the silhouette.
		local eaveEnd = Vector3.new(0, ridgeY, 0) + dir * slope
		Primitives.box(ctx, "EaveBoard", Vector3.new(0.08, r.thickness * 0.9, length), CFrame.fromMatrix(eaveEnd + normal * (r.thickness / 2), dir, normal), "WeatheredTimber")
	end
	local capY = ridgeY + r.thickness / math.cos(p) - 0.16
	Primitives.cylinder(ctx, "RidgeCap", length + 0.1, 0.42, CFrame.new(0, capY, 0) * CFrame.Angles(0, math.pi / 2, 0), r.covering)
	return ridgeY
end

function Components.chimney(ctx: Ctx, x: number, z: number, topY: number)
	local w = 0.8
	Primitives.box(ctx, "ChimneyStack", Vector3.new(w, topY, w), CFrame.new(x, topY / 2, z), "StoneMasonry")
	Primitives.box(ctx, "ChimneyCap", Vector3.new(w + 0.16, 0.14, w + 0.16), CFrame.new(x, topY + 0.07, z), "RoughStone")
end

function Components.doorStep(ctx: Ctx, x: number, z: number)
	Primitives.box(ctx, "DoorStep", Vector3.new(1.4, 0.18, 0.6), CFrame.new(x, 0.09, z), "RoughStone")
end

-- Simple fence run between two ground points (metres): posts every `spacing`, two rails.
function Components.fenceRun(ctx: Ctx, a: Vector3, b: Vector3, height: number, spacing: number)
	local n = math.max(1, math.round((b - a).Magnitude / spacing))
	for i = 0, n do
		local p = a:Lerp(b, i / n)
		Primitives.box(ctx, "FencePost", Vector3.new(0.14, height, 0.14), CFrame.new(p + Vector3.new(0, height / 2, 0)), "WeatheredTimber")
	end
	for _, y in { height * 0.45, height * 0.88 } do
		Primitives.beam(ctx, "FenceRail", a + Vector3.new(0, y, 0), b + Vector3.new(0, y, 0), 0.06, 0.1, "LightTimber")
	end
end

-- ===== Rustic components (Thatch House): log posts, wattle-and-daub walls, hipped thatch =====

local LOG = 0.22 -- log post diameter
local DAUB = 0.18 -- wattle-and-daub panel thickness

-- Vertical log post from y0 to y1 at model-local (x, z).
function Components.logPost(ctx: Ctx, x: number, z: number, y0: number, y1: number, diameter: number?)
	Primitives.cylinder(ctx, "LogPost", y1 - y0, diameter or LOG, CFrame.new(x, (y0 + y1) / 2, z) * CFrame.Angles(0, 0, math.pi / 2), "WeatheredTimber")
end

-- Low wattle-and-daub wall between log posts, topped by a log wall plate. Same frame as timberFrameWall.
function Components.wattleWall(ctx: Ctx, spec: WallSpec)
	local cf = wallFrame(spec)
	local L, H = spec.length, spec.height
	local openings = table.clone(spec.openings or {})
	table.sort(openings, function(a, b)
		return a.at < b.at
	end)
	local function panel(x0: number, x1: number, y0: number, y1: number)
		if x1 - x0 > 0.03 and y1 - y0 > 0.03 then
			Primitives.box(ctx, "Daub", Vector3.new(x1 - x0, y1 - y0, DAUB), cf * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, 0), "WattleDaub")
		end
	end
	local function post(x: number)
		local p = cf:PointToWorldSpace(Vector3.new(x, 0, 0))
		Components.logPost(ctx, p.X, p.Z, spec.centre.Y, spec.centre.Y + H, LOG * 0.85)
	end
	local function log(name: string, x0: number, x1: number, y: number, d: number)
		Primitives.cylinder(ctx, name, x1 - x0, d, cf * CFrame.new((x0 + x1) / 2, y, 0.02), "WeatheredTimber")
	end

	local cursor = -L / 2
	for _, o in openings do
		local x0, x1 = o.at - o.width / 2, o.at + o.width / 2
		local top = o.sill + o.height
		panel(cursor, x0, 0, H)
		panel(x0, x1, top + 0.12, H) -- above the opening
		panel(x0, x1, 0, o.sill) -- below a window
		log("Lintel", x0 - 0.12, x1 + 0.12, top + 0.06, 0.14)
		post(x0 - 0.06)
		post(x1 + 0.06)
		if o.kind == "Door" then
			Components.rusticDoor(ctx, cf, o)
		else
			log("WindowSill", x0 - 0.08, x1 + 0.08, o.sill - 0.04, 0.1)
			Components.rusticShutter(ctx, cf, o)
		end
		cursor = x1
	end
	panel(cursor, L / 2, 0, H)
	-- Wall plate log; the roof rests on it.
	log("WallPlate", -L / 2 - 0.1, L / 2 + 0.1, H - 0.08, 0.2)
end

-- Battened plank door, no ironwork.
function Components.rusticDoor(ctx: Ctx, wallCF: CFrame, o: Opening)
	Components.hung(ctx, wallCF * CFrame.new(o.at - o.width / 2, 0, -0.02), o.width, 1, false, function()
		Primitives.box(ctx, "DoorLeaf", Vector3.new(o.width - 0.04, o.height - 0.03, 0.06), wallCF * CFrame.new(o.at, o.height / 2, -0.02), "LightTimber")
		for _, y in { 0.3, o.height - 0.35 } do
			Primitives.box(ctx, "DoorBatten", Vector3.new(o.width - 0.12, 0.1, 0.04), wallCF * CFrame.new(o.at, y, 0.03), "WoodenPlanks")
		end
	end)
end

-- Single crude shutter, propped open beside a small window hole.
function Components.rusticShutter(ctx: Ctx, wallCF: CFrame, o: Opening)
	local x = o.at + o.width / 2 + 0.06 + o.width / 2
	Components.windowBars(ctx, wallCF, o, DAUB / 2)
	Primitives.box(ctx, "Shutter", Vector3.new(o.width, o.height, 0.05), wallCF * CFrame.new(x, o.sill + o.height / 2, DAUB / 2 + 0.04), "LightTimber")
end

export type HipRoofSpec = {
	wallTop: number, -- height where the roof underside crosses the outer wall face
	halfX: number, -- outer wall face half-width
	halfZ: number, -- outer wall face half-depth (halfZ >= halfX: ridge runs along Z)
	pitch: number, -- degrees, same on all four sides
	overhang: number,
	thickness: number,
	covering: string,
}

-- Hipped roof: four slopes meeting at a short ridge (or a point), with rolled thatch caps
-- along the ridge and hips. Returns the ridge height of the underside.
function Components.hipRoof(ctx: Ctx, r: HipRoofSpec): number
	local tanP = math.tan(math.rad(r.pitch))
	local hx, hz = r.halfX + r.overhang, r.halfZ + r.overhang
	local eaveY = r.wallTop - r.overhang * tanP
	local ridgeY = eaveY + hx * tanP
	local rz = math.max(hz - hx, 0)
	local t = r.thickness
	local up = Vector3.yAxis

	local E = {
		Vector3.new(hx, eaveY, -hz),
		Vector3.new(hx, eaveY, hz),
		Vector3.new(-hx, eaveY, hz),
		Vector3.new(-hx, eaveY, -hz),
	}
	local R1, R2 = Vector3.new(0, ridgeY, -rz), Vector3.new(0, ridgeY, rz)
	-- Long sides (trapezoids, split into two triangles each).
	Primitives.triangle(ctx, "RoofSlope", E[1], E[2], R2, t, Vector3.xAxis + up, r.covering)
	Primitives.triangle(ctx, "RoofSlope", E[3], E[4], R1, t, -Vector3.xAxis + up, r.covering)
	if rz > 0.01 then
		Primitives.triangle(ctx, "RoofSlope", E[1], R2, R1, t, Vector3.xAxis + up, r.covering)
		Primitives.triangle(ctx, "RoofSlope", E[3], R1, R2, t, -Vector3.xAxis + up, r.covering)
	end
	-- Hip ends.
	Primitives.triangle(ctx, "RoofHip", E[2], E[3], R2, t, Vector3.zAxis + up, r.covering)
	Primitives.triangle(ctx, "RoofHip", E[4], E[1], R1, t, -Vector3.zAxis + up, r.covering)

	-- Rolled caps sit on the outer surface along ridge and hips (hides the seams).
	local lift = t / math.cos(math.rad(r.pitch)) - 0.1
	local function roll(name: string, a: Vector3, b: Vector3, d: number)
		local la, lb = a + up * lift, b + up * lift
		Primitives.cylinder(ctx, name, (lb - la).Magnitude - 0.05, d, CFrame.lookAt((la + lb) / 2, lb) * CFrame.Angles(0, math.pi / 2, 0), r.covering)
	end
	if rz > 0.01 then
		roll("RidgeRoll", R1, R2, 0.5)
	end
	roll("HipRoll", R2, E[2], 0.32)
	roll("HipRoll", R2, E[3], 0.32)
	roll("HipRoll", R1, E[1], 0.32)
	roll("HipRoll", R1, E[4], 0.32)
	return ridgeY
end

-- Rough fieldstone ring round the base of a hut (keeps daub off the wet ground).
function Components.stoneSkirt(ctx: Ctx, halfX: number, halfZ: number, rng: Random)
	local function run(a: Vector3, b: Vector3)
		local n = math.max(2, math.round((b - a).Magnitude / 0.45))
		for i = 0, n - 1 do
			local p = a:Lerp(b, (i + 0.5) / n)
			local s = 0.28 + rng:NextNumber() * 0.14
			Primitives.box(ctx, "FieldStone", Vector3.new(s, 0.18 + rng:NextNumber() * 0.08, s * 0.8), CFrame.new(p + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, rng:NextNumber() * 0.6 - 0.3, 0), "RoughStone")
		end
	end
	run(Vector3.new(-halfX, 0, halfZ), Vector3.new(halfX, 0, halfZ))
	run(Vector3.new(halfX, 0, -halfZ), Vector3.new(-halfX, 0, -halfZ))
	run(Vector3.new(halfX, 0, halfZ), Vector3.new(halfX, 0, -halfZ))
	run(Vector3.new(-halfX, 0, -halfZ), Vector3.new(-halfX, 0, halfZ))
end

-- ===== Stone components (Stone House) =====

-- Solid rubble-stone wall with timber lintels, stone sills and corner quoins.
-- Same frame convention as timberFrameWall; thickness is the full wall depth.
function Components.stoneWall(ctx: Ctx, spec: WallSpec, thickness: number)
	local cf = wallFrame(spec)
	local L, H = spec.length, spec.height
	local openings = table.clone(spec.openings or {})
	table.sort(openings, function(a, b)
		return a.at < b.at
	end)
	local function block(name: string, x0: number, x1: number, y0: number, y1: number, mat: string)
		if x1 - x0 > 0.03 and y1 - y0 > 0.03 then
			Primitives.box(ctx, name, Vector3.new(x1 - x0, y1 - y0, thickness), cf * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, 0), mat)
		end
	end
	local cursor = -L / 2
	for _, o in openings do
		local x0, x1 = o.at - o.width / 2, o.at + o.width / 2
		local top = o.sill + o.height
		block("Masonry", cursor, x0, 0, H, "StoneMasonry")
		block("Masonry", x0, x1, top + 0.2, H, "StoneMasonry")
		-- Oak lintel, slightly proud of the outer face.
		Primitives.box(ctx, "Lintel", Vector3.new(o.width + 0.4, 0.2, thickness + 0.04), cf * CFrame.new(o.at, top + 0.1, 0), "WeatheredTimber")
		if o.kind == "Door" then
			Components.door(ctx, cf, o)
		else
			block("Masonry", x0, x1, 0, o.sill - 0.08, "StoneMasonry")
			Primitives.box(ctx, "Sill", Vector3.new(o.width + 0.16, 0.08, thickness + 0.08), cf * CFrame.new(o.at, o.sill - 0.04, 0.02), "RoughStone")
			Components.window(ctx, cf, o, thickness / 2)
		end
		cursor = x1
	end
	block("Masonry", cursor, L / 2, 0, H, "StoneMasonry")
end

-- Alternating dressed corner stones up a corner at model-local (x, z); sx, sz give the outward directions.
function Components.quoins(ctx: Ctx, x: number, z: number, sx: number, sz: number, y0: number, height: number)
	local course = 0.3
	local n = math.floor(height / course)
	for i = 0, n - 1 do
		local long = 0.55
		local short = 0.3
		local alongX = i % 2 == 0
		local size = if alongX then Vector3.new(long, course - 0.02, short) else Vector3.new(short, course - 0.02, long)
		local cx = x - sx * (size.X / 2) + sx * 0.03
		local cz = z - sz * (size.Z / 2) + sz * 0.03
		Primitives.box(ctx, "Quoin", size, CFrame.new(cx, y0 + course * i + course / 2, cz), "RoughStone")
	end
end

-- ===== Storage markers =====

-- Hoist beam jutting from a gable above the door at local z, with a pulley block and rope.
-- Only storage buildings get one, so stores read differently from homes at a glance.
function Components.hoist(ctx: Ctx, z: number, y: number, reach: number)
	Primitives.box(ctx, "HoistBeam", Vector3.new(0.22, 0.22, reach + 0.6), CFrame.new(0, y, z + (reach - 0.6) / 2), "WeatheredTimber")
	local tip = z + reach - 0.15
	Primitives.box(ctx, "PulleyBlock", Vector3.new(0.16, 0.28, 0.2), CFrame.new(0, y - 0.25, tip), "LightTimber")
	Primitives.cylinder(ctx, "Sheave", 0.06, 0.2, CFrame.new(0, y - 0.22, tip), "ForgedIron")
	Primitives.box(ctx, "Rope", Vector3.new(0.04, 0.9, 0.04), CFrame.new(0, y - 0.84, tip), "WeatheredLeather")
	Primitives.box(ctx, "Hook", Vector3.new(0.05, 0.12, 0.1), CFrame.new(0, y - 1.34, tip), "ForgedIron")
end

-- ===== Barn components (Storage Barn) =====

local BOARD = 0.1 -- cladding thickness

-- Vertical-board clad wall on a heavy timber frame: posts every <= 3.5 m, sill, girt and top plate.
-- Door openings get a pair of braced ledged doors, windows a pair of shutters.
function Components.boardWall(ctx: Ctx, spec: WallSpec)
	local cf = wallFrame(spec)
	local L, H = spec.length, spec.height
	local openings = table.clone(spec.openings or {})
	table.sort(openings, function(a, b)
		return a.at < b.at
	end)
	local function clad(x0: number, x1: number, y0: number, y1: number)
		if x1 - x0 > 0.03 and y1 - y0 > 0.03 then
			Primitives.box(ctx, "Cladding", Vector3.new(x1 - x0, y1 - y0, BOARD), cf * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, 0), "WoodenPlanks")
		end
	end
	local function post(x: number)
		Primitives.box(ctx, "Post", Vector3.new(0.26, H, 0.26), cf * CFrame.new(x, H / 2, 0.06), "WeatheredTimber")
	end
	local function rail(name: string, x0: number, x1: number, y: number)
		if x1 - x0 > 0.05 then
			Primitives.box(ctx, name, Vector3.new(x1 - x0, 0.2, 0.2), cf * CFrame.new((x0 + x1) / 2, y, 0.07), "WeatheredTimber")
		end
	end

	-- Bays between posts, skipping across door openings.
	local cursor = -L / 2
	local function solid(a: number, b: number)
		clad(a, b, 0, H)
		rail("Girt", a, b, H * 0.45)
		local n = math.max(1, math.ceil((b - a) / 3.5))
		for k = 1, n - 1 do
			post(a + (b - a) * k / n)
		end
	end
	for _, o in openings do
		local x0, x1 = o.at - o.width / 2, o.at + o.width / 2
		solid(cursor, x0)
		if o.kind == "Window" then
			local top = o.sill + o.height
			clad(x0, x1, 0, o.sill)
			clad(x0, x1, top, H)
			rail("Lintel", x0 - 0.1, x1 + 0.1, top + 0.1)
			rail("WindowSill", x0 - 0.1, x1 + 0.1, o.sill - 0.1)
			Components.window(ctx, cf, o, 0.12)
		else
			clad(x0, x1, o.height + 0.25, H)
			rail("DoorHead", x0 - 0.13, x1 + 0.13, o.height + 0.12)
			post(x0 - 0.13)
			post(x1 + 0.13)
			if o.single then
				Components.rusticDoor(ctx, cf, o)
			else
				Components.barnDoors(ctx, cf, o)
			end
		end
		cursor = x1
	end
	solid(cursor, L / 2)
	rail("SillBeam", -L / 2, L / 2, 0.1)
	rail("TopPlate", -L / 2, L / 2, H - 0.1)
end

-- Pair of ledged and braced plank doors closing an opening.
function Components.barnDoors(ctx: Ctx, wallCF: CFrame, o: Opening)
	local leafW = o.width / 2
	local function leaf(side: number)
		local cx = o.at + side * leafW / 2
		Primitives.box(ctx, "DoorLeaf", Vector3.new(leafW - 0.03, o.height - 0.03, 0.08), wallCF * CFrame.new(cx, o.height / 2, 0), "WoodenPlanks")
		for _, y in { 0.35, o.height / 2, o.height - 0.35 } do
			Primitives.box(ctx, "Ledge", Vector3.new(leafW - 0.15, 0.14, 0.05), wallCF * CFrame.new(cx, y, 0.065), "LightTimber")
		end
		for _, seg in { { 0.35, o.height / 2 }, { o.height / 2, o.height - 0.35 } } do
			local a = wallCF:PointToWorldSpace(Vector3.new(cx - side * (leafW / 2 - 0.12), seg[1], 0.065))
			local b = wallCF:PointToWorldSpace(Vector3.new(cx + side * (leafW / 2 - 0.12), seg[2], 0.065))
			Primitives.beam(ctx, "DoorBrace", a, b, 0.05, 0.12, "LightTimber")
		end
	end
	for _, side in { -1, 1 } do
		Components.hung(ctx, wallCF * CFrame.new(o.at + side * leafW, 0, 0), leafW, -side, true, function()
			leaf(side)
		end)
	end
end

return table.freeze(Components)
