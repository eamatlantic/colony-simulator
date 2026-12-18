--!strict
-- Art Direction Test Map builder (Phase 1). Rebuilds the review scene reproducibly.
-- Step 1 (this version): environment, lighting, and a scale probe beside the wooden house.

local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")

local Tools = script.Parent
local AssetFactory = require(Tools.AssetFactory)
local Primitives = require(Tools.AssetFactory.Primitives)
local Components = require(Tools.AssetFactory.Components)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Palette = require(Config:WaitForChild("Palette"))
local Scale = require(Config:WaitForChild("Scale"))

local TestMap = {}

local MAP_M = 128 -- metres per side

local function replace(parent: Instance, name: string, className: string): Instance
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = parent
	return inst
end

-- Terrain ground, terrain colours from the palette, and a warm, soft late-morning light.
function TestMap.environment()
	-- Keep the template baseplate out of the way without deleting it.
	for _, name in { "Baseplate", "SpawnLocation" } do
		local inst = workspace:FindFirstChild(name)
		if inst then
			local archive = ServerStorage:FindFirstChild("TemplateArchive") or Instance.new("Folder")
			archive.Name = "TemplateArchive"
			archive.Parent = ServerStorage
			inst.Parent = archive
		end
	end

	local terrain = workspace.Terrain
	local size = Scale.m(MAP_M)
	terrain:Clear()
	-- A filled block renders its surface half a voxel (2 studs) above its top, so sink it by 2 studs
	-- to put the grass surface exactly at y = 0, where every asset's ground origin sits.
	terrain:FillBlock(CFrame.new(0, -Scale.m(4) - 2, 0), Vector3.new(size, Scale.m(8), size), Enum.Material.Grass)
	terrain:SetMaterialColor(Enum.Material.Grass, Palette.Vegetation.Grass)
	terrain:SetMaterialColor(Enum.Material.LeafyGrass, Palette.Vegetation.Forest)
	terrain:SetMaterialColor(Enum.Material.Ground, Palette.Terrain.Earth)
	terrain:SetMaterialColor(Enum.Material.Rock, Palette.Terrain.Stone)
	terrain.WaterColor = Palette.Terrain.Water
	terrain.Decoration = false -- animated grass blades read as knee-high at this scale; revisit with a shorter grass look

	Lighting.ClockTime = 10.5
	Lighting.GeographicLatitude = 48
	Lighting.Brightness = 2
	Lighting.ExposureCompensation = -0.35
	Lighting.Ambient = Color3.fromRGB(70, 64, 56)
	Lighting.OutdoorAmbient = Color3.fromRGB(128, 122, 110)
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.3
	Lighting.ShadowSoftness = 0.25
	Lighting.GlobalShadows = true

	local atmosphere = replace(Lighting, "CS_Atmosphere", "Atmosphere") :: Atmosphere
	atmosphere.Density = 0.38
	atmosphere.Offset = 0.1
	atmosphere.Color = Color3.fromRGB(199, 190, 170)
	atmosphere.Decay = Color3.fromRGB(110, 104, 92)
	atmosphere.Glare = 0.1
	atmosphere.Haze = 1.8

	local grade = replace(Lighting, "CS_Grade", "ColorCorrectionEffect") :: ColorCorrectionEffect
	grade.Saturation = -0.12
	grade.Contrast = 0.06
	grade.TintColor = Color3.fromRGB(255, 249, 238)
end

-- A 1.70 m placeholder figure. Not a villager design: it only checks proportions against doors and fences.
function TestMap.scaleFigure(origin: CFrame): Model
	local ctx = Primitives.newCtx("ScaleFigure_170cm", origin, 3)
	local function b(name: string, sx: number, sy: number, sz: number, x: number, y: number, mat: string)
		Primitives.box(ctx, name, Vector3.new(sx, sy, sz), CFrame.new(x, y, 0), mat)
	end
	b("LegL", 0.15, 0.82, 0.16, -0.09, 0.41, "WeatheredLeather")
	b("LegR", 0.15, 0.82, 0.16, 0.09, 0.41, "WeatheredLeather")
	b("Tunic", 0.42, 0.62, 0.24, 0, 0.82 + 0.31, "WovenLinen")
	b("ArmL", 0.11, 0.6, 0.12, -0.27, 1.12, "WovenLinen")
	b("ArmR", 0.11, 0.6, 0.12, 0.27, 1.12, "WovenLinen")
	b("Head", 0.2, 0.24, 0.22, 0, 1.70 - 0.12, "AgedPlaster")
	return ctx.model
end

function TestMap.fence(origin: CFrame, length: number): Model
	local ctx = Primitives.newCtx("FenceRun", origin, 5)
	local ref = Scale.Reference.Fence
	Components.fenceRun(ctx, Vector3.new(-length / 2, 0, 0), Vector3.new(length / 2, 0, 0), ref.Height, ref.PostSpacing)
	return ctx.model
end

-- Storage barn behind the houses, with a fenced yard of props in front of its doors.
function TestMap.yard(root: Instance)
	local M = Scale.m
	-- Storage row, small to large: Shelter (tier 1), Hut (2), Storehouse (3), Barn (4).
	AssetFactory.build("StorageShelter", CFrame.new(M(-23), 0, M(-24)), 21).Parent = root
	AssetFactory.build("StorageHut", CFrame.new(M(-17), 0, M(-24)), 22).Parent = root
	AssetFactory.build("Storehouse", CFrame.new(M(-10.5), 0, M(-24)), 23).Parent = root
	AssetFactory.build("StorageBarn", CFrame.new(0, 0, M(-24)), 7).Parent = root

	local yard = Instance.new("Model")
	yard.Name = "Yard"
	yard.Parent = root
	local function prop(id: string, x: number, z: number, yaw: number, seed: number)
		AssetFactory.prop(id, CFrame.new(M(x), 0, M(z)) * CFrame.Angles(0, math.rad(yaw), 0), seed).Parent = yard
	end
	prop("Barrel", -3.2, -14.5, 0, 11)
	prop("Barrel", -2.5, -14.2, 0, 12)
	prop("Barrel", -2.9, -13.6, 0, 13)
	prop("Crate", -4.4, -14.4, 8, 14)
	prop("Crate", -4.3, -13.5, -5, 15)
	AssetFactory.prop("Crate", CFrame.new(M(-4.35), M(0.8), M(-14.0)) * CFrame.Angles(0, math.rad(20), 0), 16).Parent = yard -- stacked
	prop("FirewoodStack", 4.0, -15.0, 0, 17)
	prop("Handcart", 2.0, -12.5, 25, 18)

	-- Yard fence with a gate on the path to the houses.
	local ref = Scale.Reference.Fence
	local ctx = Primitives.newCtx("YardFence", CFrame.new(0, 0, M(-11)), 19)
	Components.fenceRun(ctx, Vector3.new(-6, 0, 0), Vector3.new(-0.76, 0, 0), ref.Height, ref.PostSpacing)
	Components.fenceRun(ctx, Vector3.new(0.76, 0, 0), Vector3.new(6, 0, 0), ref.Height, ref.PostSpacing)
	ctx.model.Parent = yard
	prop("Gate", 0, -11, 0, 20)
end

-- Builds the current scene into workspace.ArtTestMap.
-- Tree review row (three of each species, different seeds) plus a loose grove west of the village.
function TestMap.trees(root: Instance)
	local M = Scale.m
	local folder = Instance.new("Model")
	folder.Name = "Trees"
	folder.Parent = root
	local function tree(species: string, x: number, z: number, seed: number)
		AssetFactory.tree(species, CFrame.new(M(x), 0, M(z)) * CFrame.Angles(0, seed, 0), seed).Parent = folder
	end
	for i, species in { "Oak", "Pine", "Birch" } do
		for k = 0, 2 do
			tree(species, 20 + k * 7, -6 + (i - 1) * 8, i * 100 + k)
		end
	end
	local rng = Random.new(42)
	local kinds = { "Oak", "Oak", "Pine", "Pine", "Pine", "Birch" }
	for n = 1, 18 do
		local x = -34 - rng:NextNumber() * 18
		local z = -30 + rng:NextNumber() * 40
		tree(kinds[rng:NextInteger(1, #kinds)], x, z, 500 + n)
	end
end

function TestMap.build(): Model
	TestMap.environment()
	local root = replace(workspace, "ArtTestMap", "Model") :: Model

	-- Housing row, left to right: Thatch House (tier 1), Stone House (tier 2), Wooden House (tier 3).
	AssetFactory.build("ThatchHouse", CFrame.new(Scale.m(-10), 0, 0), 2).Parent = root
	AssetFactory.build("StoneHouse", CFrame.new(0, 0, 0), 4).Parent = root
	AssetFactory.build("WoodenHouse", CFrame.new(Scale.m(10), 0, 0), 1).Parent = root
	TestMap.scaleFigure(CFrame.new(Scale.m(-10 + 1.3), 0, Scale.m(3.9))).Parent = root
	TestMap.scaleFigure(CFrame.new(Scale.m(10 + 1.3), 0, Scale.m(4.9))).Parent = root
	TestMap.yard(root)
	TestMap.trees(root)
	return root
end

return TestMap
