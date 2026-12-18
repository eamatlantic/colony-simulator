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

-- Rectangular beam between two model-local points (metres). width = horizontal section,
-- depth = the other section side. Works for vertical beams too.
function Primitives.beam(ctx: Ctx, name: string, a: Vector3, b: Vector3, width: number, depth: number, mat: string): Part
	local dir = b - a
	local len = dir.Magnitude
	local up = if math.abs(dir.Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local cf = CFrame.lookAt((a + b) / 2, b, up)
	return Primitives.box(ctx, name, Vector3.new(width, depth, len), cf, mat)
end

function Primitives.attachment(ctx: Ctx, name: string, pos: Vector3, host: BasePart): Attachment
	local att = Instance.new("Attachment")
	att.Name = name
	att.WorldCFrame = toWorld(ctx, CFrame.new(pos))
	att.Parent = host
	return att
end

Primitives.toWorld = toWorld

return table.freeze(Primitives)
