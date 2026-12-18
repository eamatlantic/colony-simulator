--!strict
-- Asset Factory layer 1: primitives. Every dimension here is in METRES, local to the model
-- being built (origin = ground centre, +Z = entrance side). Conversion to studs happens only here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Scale = require(Config:WaitForChild("Scale"))
local Materials = require(Config:WaitForChild("Materials"))

export type Ctx = {
	model: Model,
	origin: CFrame, -- world placement of the model's ground centre
	seed: number,
	count: number,
	group: Instance, -- current construction-stage group parts are parented to
	stages: { [string]: Model },
}

local Primitives = {}

local S = Scale.STUDS_PER_METRE

-- Convert a model-local CFrame in metres to a world CFrame in studs.
local function toWorld(ctx: Ctx, cf: CFrame): CFrame
	return ctx.origin * (CFrame.new(cf.Position * S) * cf.Rotation)
end

function Primitives.newCtx(name: string, origin: CFrame, seed: number): Ctx
	local model = Instance.new("Model")
	model.Name = name
	model.WorldPivot = origin
	local ctx: Ctx = {
		model = model,
		origin = origin,
		seed = seed,
		count = 0,
		group = model,
		stages = {},
	}
	return ctx
end

-- Construction stages (Foundation, Frame, Walls, Roof, Details) are child Models so the
-- construction system can reveal them in order.
function Primitives.stage(ctx: Ctx, name: string)
	local g = ctx.stages[name]
	if not g then
		g = Instance.new("Model")
		g.Name = name
		g.Parent = ctx.model
		ctx.stages[name] = g
	end
	ctx.group = g
end

local function finish(ctx: Ctx, p: BasePart, name: string, sizeM: Vector3, cf: CFrame, mat: string)
	ctx.count += 1
	p.Name = name
	p.Anchored = true
	p.CanCollide = false -- the model carries one simplified CollisionHull instead
	p.CanTouch = false
	p.Size = sizeM * S
	p.CFrame = toWorld(ctx, cf)
	Materials.apply(p, mat, ctx.seed * 7919 + ctx.count) -- deterministic per-part colour variation
	p.Parent = ctx.group
end

-- Box. size and cf in metres (cf is model-local).
function Primitives.box(ctx: Ctx, name: string, size: Vector3, cf: CFrame, mat: string): Part
	local p = Instance.new("Part")
	finish(ctx, p, name, size, cf, mat)
	return p
end

-- Wedge: vertical face at local +Z, slope falls toward local -Z.
function Primitives.wedge(ctx: Ctx, name: string, size: Vector3, cf: CFrame, mat: string): WedgePart
	local p = Instance.new("WedgePart")
	finish(ctx, p, name, size, cf, mat)
	return p
end

-- Cylinder whose axis runs along local X. length, diameter in metres.
function Primitives.cylinder(ctx: Ctx, name: string, length: number, diameter: number, cf: CFrame, mat: string): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	finish(ctx, p, name, Vector3.new(length, diameter, diameter), cf, mat)
	return p
end

-- Sphere of `diameter` metres centred at model-local `pos`.
function Primitives.ball(ctx: Ctx, name: string, diameter: number, pos: Vector3, mat: string): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	finish(ctx, p, name, Vector3.one * diameter, CFrame.new(pos), mat)
	return p
end

-- Rectangular beam between two model-local points (metres). width = horizontal section,
-- depth = the other section side. Works for vertical beams too.
function Primitives.beam(ctx: Ctx, name: string, a: Vector3, b: Vector3, width: number, depth: number, mat: string): Part
	local dir = b - a
	local len = dir.Magnitude
	local up = if math.abs(dir.Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local cf = CFrame.lookAt((a + b) / 2, b, up)
	return Primitives.box(ctx, name, Vector3.new(width, depth, len), cf, mat)
end

-- Solid triangle through three model-local points (metres), built from two wedges and
-- extruded by `thickness` toward `outward` (any vector on the side the slab should grow to).
function Primitives.triangle(ctx: Ctx, name: string, a: Vector3, b: Vector3, c: Vector3, thickness: number, outward: Vector3, mat: string)
	-- Reorder so bc is the longest edge; a is the apex opposite it.
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	local shift = (if right:Dot(outward) >= 0 then right else -right) * (thickness / 2)
	Primitives.wedge(ctx, name, Vector3.new(thickness, height, math.abs(ab:Dot(back))), CFrame.fromMatrix((a + b) / 2 + shift, right, up, back), mat)
	Primitives.wedge(ctx, name, Vector3.new(thickness, height, math.abs(ac:Dot(back))), CFrame.fromMatrix((a + c) / 2 + shift, -right, up, -back), mat)
end

function Primitives.attachment(ctx: Ctx, name: string, pos: Vector3, host: BasePart): Attachment
	local att = Instance.new("Attachment")
	att.Name = name
	att.WorldCFrame = toWorld(ctx, CFrame.new(pos))
	att.Parent = host
	return att
end

-- Mesh asset. Clones a MeshPart template from ServerStorage.Assets.Meshes (see
-- src/shared/Config/MeshAssets.luau for each template's ids and origin), scaled uniformly to
-- heightM and stood with its base at cf. Returns nil if the template is missing, so callers can
-- fall back to primitives. With mat, the generated texture is dropped and the mesh takes the
-- material library's colour and material, so it matches the palette like every other part.
function Primitives.mesh(ctx: Ctx, name: string, template: string, heightM: number, cf: CFrame, mat: string?): MeshPart?
	local folder = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local meshes = folder and folder:FindFirstChild("Meshes")
	local source = meshes and meshes:FindFirstChild(template)
	if not source or not source:IsA("MeshPart") then
		return nil
	end
	local p = source:Clone()
	ctx.count += 1
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false -- dense crops: shadows cost more than they add from the strategy camera
	local k = heightM * S / source.Size.Y
	p.Size = source.Size * k
	p.CFrame = toWorld(ctx, cf) * CFrame.new(0, p.Size.Y / 2, 0)
	if mat then
		p.TextureID = ""
		Materials.apply(p, mat, ctx.seed * 7919 + ctx.count)
	end
	p.Parent = ctx.group
	return p
end

Primitives.toWorld = toWorld

return table.freeze(Primitives)
