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
AssetFactory.VERSION = "1.13.0"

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
	FishermanHut = "LeanTo",
	Woodcutter = "LeanTo",
	Blacksmith = "StoneCottage",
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
