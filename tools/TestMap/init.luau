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

local MAP_M = 256 -- metres per side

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
-- ===== Landscape =====
-- Heights in METRES. The village sits on a flat plain at y = 0; low hills rise around it, a river
-- winds down the east side and a dirt road runs from the houses to a ford.

local RIVER_WATER_M = -0.5
local ROAD = { Vector2.new(-10, 5), Vector2.new(0, 9), Vector2.new(14, 15), Vector2.new(32, 21), Vector2.new(50, 24), Vector2.new(72, 26) }
local YARD_PATH = { Vector2.new(0, -11), Vector2.new(0, 4) }
local FIELD = { centre = Vector2.new(-28, 9), size = Vector2.new(10, 16) } -- wheat field, metres
local OUTCROP = { centre = Vector2.new(29, -36), radius = 10 } -- rocky knoll holding the stone and iron deposits

local function smoothstep(e0: number, e1: number, x: number): number
	local t = math.clamp((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function distToPolyline(p: Vector2, pts: { Vector2 }): number
	local best = math.huge
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local ab = b - a
		local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
		best = math.min(best, (p - (a + ab * t)).Magnitude)
	end
	return best
end

function TestMap.riverX(z: number): number
	return 66 + 9 * math.sin(z / 28) + 4 * math.sin(z / 11 + 1.3)
end

-- Returns ground height (m) and surface material at a point (m).
function TestMap.ground(x: number, z: number): (number, Enum.Material)
	local p = Vector2.new(x, z)
	-- Flat village plain: an ellipse round the buildings, eased into the hills.
	local ex, ez = (x + 8) / 62, (z + 10) / 40
	local plain = 1 - smoothstep(0.85, 1.35, math.sqrt(ex * ex + ez * ez))
	local roadD = distToPolyline(p, ROAD)
	local yardD = distToPolyline(p, YARD_PATH)
	local riverD = math.abs(x - TestMap.riverX(z))
	-- Valley floor flattens near the river and the road.
	local calm = math.max(plain, 1 - smoothstep(8, 26, riverD), (1 - smoothstep(4, 14, roadD)) * 0.8)
	local hills = math.noise(x / 70, z / 70, 3.1) * 22 + math.noise(x / 23, z / 23, 7.7) * 4 + 6
	local h = math.max(hills, 0.3) * (1 - calm)
	local mat = Enum.Material.Grass

	if riverD < 7 then
		-- Channel: 1.8 m deep in the middle, shallow muddy banks.
		local bed = -1.8 + 1.8 * (riverD / 7) ^ 2
		if bed < h then
			h = bed
			mat = if riverD < 5 then Enum.Material.Mud else Enum.Material.Ground
		end
	end
	local od = (p - OUTCROP.centre).Magnitude / OUTCROP.radius
	if od < 1 then
		h += 1.4 * (1 - od) ^ 2
		if od < 0.75 then
			mat = Enum.Material.Rock
		end
	end
	local fd = Vector2.new(math.abs(x - FIELD.centre.X), math.abs(z - FIELD.centre.Y)) - FIELD.size / 2
	if fd.X < 1 and fd.Y < 1 then
		h = 0 -- the field is levelled; its furrows and wheat are parts (Props.WheatField)
		mat = Enum.Material.Ground
	end
	if roadD < 1.6 or yardD < 1.0 then
		mat = Enum.Material.Sand -- tinted as the dirt-road colour in environment()
		h -= 0.08
	end
	return h, mat
end

-- Writes the landscape with WriteVoxels, one 64-column chunk at a time.
function TestMap.landscape(sizeStuds: number)
	local terrain = workspace.Terrain
	local M = Scale.STUDS_PER_METRE
	local RES = 4
	local half = sizeStuds / 2
	local yMin, yMax = -12, 64 -- studs
	local ny = (yMax - yMin) / RES
	local water = RIVER_WATER_M * M
	local CH = 64
	for cx = -half, half - 1, CH * RES do
		for cz = -half, half - 1, CH * RES do
			local region = Region3.new(Vector3.new(cx, yMin, cz), Vector3.new(cx + CH * RES, yMax, cz + CH * RES))
			local mats, occ = {}, {}
			for ix = 1, CH do
				mats[ix], occ[ix] = {}, {}
				for iy = 1, ny do
					mats[ix][iy], occ[ix][iy] = {}, {}
				end
				for iz = 1, CH do
					local wx, wz = cx + (ix - 0.5) * RES, cz + (iz - 0.5) * RES
					local hm, mat = TestMap.ground(wx / M, wz / M)
					local hs = hm * M
					local steep = math.abs(TestMap.ground((wx + RES) / M, wz / M) - hm) + math.abs(TestMap.ground(wx / M, (wz + RES) / M) - hm)
					if steep > 1.3 and mat == Enum.Material.Grass then
						mat = Enum.Material.Rock
					end
					for iy = 1, ny do
						local y0 = yMin + (iy - 1) * RES
						-- Voxel surfaces render half a voxel above their fill level, hence the -2.
						local o = math.clamp((hs - 2 - y0) / RES, 0, 1)
						-- A voxel holds one material, so a thin sliver of riverbed under the water line becomes water.
						if o > 0 and not (o < 0.5 and y0 < water and hs < water) then
							mats[ix][iy][iz] = if y0 + RES < hs - 6 then Enum.Material.Ground else mat
							occ[ix][iy][iz] = o
						elseif y0 < water then
							mats[ix][iy][iz] = Enum.Material.Water
							occ[ix][iy][iz] = math.clamp((water - y0) / RES, 0, 1) -- water has no half-voxel offset
						else
							mats[ix][iy][iz] = Enum.Material.Air
							occ[ix][iy][iz] = 0
						end
					end
				end
			end
			terrain:WriteVoxels(region, RES, mats, occ)
			task.wait()
		end
	end
end

-- Ground height in studs under a point given in metres, for placing trees and props on the hills.
function TestMap.groundY(xm: number, zm: number): number
	return (TestMap.ground(xm, zm)) * Scale.STUDS_PER_METRE
end

-- Warm, soft late-morning light, atmosphere and colour grade (shared with the world preview).
function TestMap.lighting()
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

	-- Only one Atmosphere may act: archive any other (the place had a stray default one).
	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") and child.Name ~= "CS_Atmosphere" then
			local archive = ServerStorage:FindFirstChild("TemplateArchive") or Instance.new("Folder")
			archive.Name = "TemplateArchive"
			archive.Parent = ServerStorage
			child.Parent = archive
		end
	end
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
	TestMap.landscape(size)
	terrain:SetMaterialColor(Enum.Material.Grass, Palette.Vegetation.Grass)
	terrain:SetMaterialColor(Enum.Material.LeafyGrass, Palette.Vegetation.Forest)
	terrain:SetMaterialColor(Enum.Material.Ground, Palette.Terrain.Earth)
	terrain:SetMaterialColor(Enum.Material.Rock, Palette.Terrain.Stone)
	terrain:SetMaterialColor(Enum.Material.Sand, Palette.Terrain.Road)
	terrain.WaterColor = Palette.Terrain.Water
	terrain.Decoration = false -- animated grass blades read as knee-high at this scale; revisit with a shorter grass look

	TestMap.lighting()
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
		-- Sink slightly so the root flare meets sloped ground.
		AssetFactory.tree(species, CFrame.new(M(x), TestMap.groundY(x, z) - 0.6, M(z)) * CFrame.Angles(0, seed, 0), seed).Parent = folder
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
	-- Forest edge on the northern hills: mostly pine, oaks and birch toward the open ground.
	local placed = 0
	while placed < 70 do
		local x = -115 + rng:NextNumber() * 160
		local z = -118 + rng:NextNumber() * 62
		if math.abs(x - TestMap.riverX(z)) > 12 and z < -50 - math.noise(x / 30, 1.7) * 10 then
			placed += 1
			local depth = (-z - 50) / 68
			local species = if rng:NextNumber() < 0.35 + depth * 0.6 then "Pine" elseif rng:NextNumber() < 0.6 then "Oak" else "Birch"
			tree(species, x, z, 1000 + placed)
		end
	end
end

-- Wheat field, a rocky outcrop with stone and iron deposits, and undergrowth at the forest edge.
function TestMap.nature(root: Instance)
	local M = Scale.m
	local folder = Instance.new("Model")
	folder.Name = "Nature"
	folder.Parent = root
	local function place(id: string, x: number, z: number, yaw: number, seed: number, ...: any)
		AssetFactory.prop(id, CFrame.new(M(x), TestMap.groundY(x, z) - 0.3, M(z)) * CFrame.Angles(0, math.rad(yaw), 0), seed, ...).Parent = folder
	end
	place("WheatField", FIELD.centre.X, FIELD.centre.Y, 0, 30, FIELD.size.X, FIELD.size.Y)
	-- Rocky knoll east of the barn (OUTCROP).
	place("StoneDeposit", 25, -33, 10, 31)
	place("StoneDeposit", 27, -40, 70, 32)
	place("IronDeposit", 33, -33, 30, 33)
	place("IronDeposit", 34, -40, 120, 34)
	local rng = Random.new(77)
	for n = 1, 24 do
		local x = -100 + rng:NextNumber() * 140
		local z = -50 - rng:NextNumber() * 14
		if math.abs(x - TestMap.riverX(z)) > 10 then
			place("Bush", x, z, rng:NextNumber() * 360, 100 + n)
		end
	end
	place("FallenLog", -60, -58, 35, 40)
	place("FallenLog", -20, -62, -20, 41)
	place("FallenLog", 10, -57, 80, 42)
end

-- Bakes the models the HUD renders as resource icons into ReplicatedStorage.UIIcons, so
-- icons are the same Asset Factory models the world uses.
function TestMap.icons()
	local folder = replace(game:GetService("ReplicatedStorage"), "UIIcons", "Folder")
	local function add(name: string, model: Model)
		model.Name = name
		model.Parent = folder
	end
	add("Population", AssetFactory.villager(CFrame.identity, 5))
	add("Food", AssetFactory.prop("Sack", CFrame.identity, 3))
	add("Firewood", AssetFactory.prop("FirewoodStack", CFrame.identity, 2))
	add("Logs", AssetFactory.prop("LogPile", CFrame.identity, 4))
	add("Stone", AssetFactory.prop("StoneDeposit", CFrame.identity, 6))
	add("Iron", AssetFactory.prop("IronDeposit", CFrame.identity, 7))
end

function TestMap.build(): Model
	TestMap.environment()
	local root = replace(workspace, "ArtTestMap", "Model") :: Model

	-- Housing row, left to right: Thatch House (tier 1), Stone House (tier 2), Wooden House (tier 3).
	AssetFactory.build("ThatchHouse", CFrame.new(Scale.m(-10), 0, 0), 2).Parent = root
	AssetFactory.build("StoneHouse", CFrame.new(0, 0, 0), 4).Parent = root
	AssetFactory.build("WoodenHouse", CFrame.new(Scale.m(10), 0, 0), 1).Parent = root
	-- Representative villager (a farmer) at true scale beside the Thatch House door.
	AssetFactory.villager(CFrame.new(Scale.m(-10 + 1.3), 0, Scale.m(3.9)) * CFrame.Angles(0, math.rad(20), 0), 9, { profession = "Farmer" }).Parent = root
	TestMap.scaleFigure(CFrame.new(Scale.m(10 + 1.3), 0, Scale.m(4.9))).Parent = root
	TestMap.yard(root)
	TestMap.trees(root)
	TestMap.nature(root)
	TestMap.icons()
	return root
end

return TestMap
