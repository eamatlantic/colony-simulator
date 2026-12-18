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

-- Plank door set slightly into the opening, with forged-iron strap hinges.
function Components.door(ctx: Ctx, wallCF: CFrame, o: Opening)
	local leafT = 0.06
	local z = -0.03
	Primitives.box(ctx, "DoorLeaf", Vector3.new(o.width - 0.03, o.height - 0.02, leafT), wallCF * CFrame.new(o.at, o.height / 2, z), "WoodenPlanks")
	for _, y in { 0.35, o.height - 0.35 } do
		Primitives.box(ctx, "Hinge", Vector3.new(o.width * 0.7, 0.06, 0.02), wallCF * CFrame.new(o.at - o.width * 0.12, y, z + leafT / 2 + 0.01), "ForgedIron")
	end
	Primitives.box(ctx, "Latch", Vector3.new(0.05, 0.12, 0.05), wallCF * CFrame.new(o.at + o.width * 0.35, 1.0, z + leafT / 2 + 0.03), "ForgedIron")
end

-- Window opening with a pair of open plank shutters on the outer face.
function Components.window(ctx: Ctx, wallCF: CFrame, o: Opening)
	local leafW = o.width / 2
	local z = TD / 2 + 0.03
	for _, side in { -1, 1 } do
		local x = o.at + side * (o.width / 2 + T + leafW / 2 + 0.01)
		Primitives.box(ctx, "Shutter", Vector3.new(leafW, o.height, 0.05), wallCF * CFrame.new(x, o.sill + o.height / 2, z), "WoodenPlanks")
	end
end

-- Triangular gable infill above a wall's top plate. frame is the wall frame raised to the top plate.
function Components.gable(ctx: Ctx, frame: CFrame, halfWidth: number, rise: number)
	-- Wedge: vertical face at local +Z, slope toward local -Z. Map local Z to "toward the centre line".
	for _, side in { 1, -1 } do
		local rot = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 0, side), Vector3.yAxis, Vector3.new(-side, 0, 0))
		Primitives.wedge(
			ctx,
			"GableBoards",
			Vector3.new(PLASTER, rise, halfWidth),
			frame * CFrame.new(side * halfWidth / 2, rise / 2, 0) * rot,
			"WoodenPlanks"
		)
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

return table.freeze(Components)
