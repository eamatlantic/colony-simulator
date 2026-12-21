--!strict
-- WorldGenerationService: turns validated StartingConditions into a world.
-- 1. generate(): runs the pure generator (ReplicatedStorage.Shared.WorldGen) for World data.
-- 2. build(): writes terrain and spawns trees, stone and iron deposits and deer herds as views
--    of that data under workspace.World.
-- The conditions are stored on workspace.World as JSON, so a server can regenerate the same data
-- from the seed without rebuilding the visuals (saves later store seed + conditions + deltas).

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Scale = require(Shared:WaitForChild("Config"):WaitForChild("Scale"))
local StartingConditions = require(Shared:WaitForChild("Config"):WaitForChild("StartingConditions"))
local WorldGen = require(Shared:WaitForChild("WorldGen"))
local Rng = require(Shared:WaitForChild("WorldGen"):WaitForChild("Rng"))
local TerrainWriter = require(script.Parent.Parent:WaitForChild("World"):WaitForChild("TerrainWriter"))

type World = WorldGen.World

local WorldGenerationService = {}

local TREE_VARIANTS = 8 -- distinct models per species; each tree is a scaled, turned clone
local MESH_ALLOWANCE_S = 6 -- seconds to let terrain finish drawing before the loading cover lifts
local REGION_M = 64 -- trees are grouped into 64 m region models (for streaming and culling later)

local current: World? = nil

-- Validates, resolves the seed and generates World data. Pure data, no Instances.
function WorldGenerationService.generate(input: StartingConditions.StartingConditions): (World, StartingConditions.StartingConditions)
	local conditions = StartingConditions.validate(input)
	conditions = StartingConditions.resolveSeed(conditions, Random.new():NextInteger(1, 2 ^ 31 - 2))
	local world = WorldGen.generate(conditions)
	current = world
	return world, conditions
end

function WorldGenerationService.current(): World?
	return current
end

local function assetFactory(): any
	local tools = ServerStorage:FindFirstChild("Tools")
	local module = tools and tools:FindFirstChild("AssetFactory")
	assert(module and module:IsA("ModuleScript"), "ServerStorage.Tools.AssetFactory is missing")
	return (require :: any)(module)
end

local function folder(parent: Instance, name: string, className: string?): Instance
	local f = Instance.new(className or "Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Stone and iron deposits, from number `from` in the world's list on. Returns how many parts they took.
local function spawnDeposits(world: World, parent: Instance, from: number): number
	local AssetFactory = assetFactory()
	local M = Scale.STUDS_PER_METRE
	local parts = 0
	for idx = from, #world.Deposits do
		local d = world.Deposits[idx]
		local model = AssetFactory.prop(d.kind .. "Deposit", CFrame.new(d.x * M, WorldGen.heightAt(world, d.x, d.z) * M - 0.3, d.z * M) * CFrame.Angles(0, d.yaw, 0), d.seed)
		model:SetAttribute("DepositIndex", idx)
		model:SetAttribute("Starter", d.starter)
		model.Parent = parent
		parts += (model:GetAttribute("PartCount") :: number?) or 0
	end
	return parts
end

-- Builds the world's visuals. Replaces any existing workspace.World. Returns stats.
function WorldGenerationService.build(world: World, conditions: StartingConditions.StartingConditions): { [string]: number }
	local AssetFactory = assetFactory()
	local M = Scale.STUDS_PER_METRE
	local stats: { [string]: number } = {}
	local t0 = os.clock()

	-- Clients cover the view until the world is ready (LoadingController).
	workspace:SetAttribute("WorldReady", false)
	local old = workspace:FindFirstChild("World")
	if old then
		old:Destroy()
	end
	local root = folder(workspace, "World")

	stats.Voxels = TerrainWriter.write(world)
	stats.Time_Terrain = os.clock() - t0
	t0 = os.clock()

	local function groundY(x: number, z: number): number
		return WorldGen.heightAt(world, x, z) * M
	end

	-- Trees: a few variants per species, cloned, turned and scaled.
	local templates: { [string]: { Model } } = {}
	for _, species in { "Oak", "Pine", "Birch" } do
		templates[species] = {}
		for v = 1, TREE_VARIANTS do
			local tree = AssetFactory.tree(species, CFrame.identity, world.Seed % 100000 + v * 7 + #species)
			AssetFactory.merge(tree)
			templates[species][v] = tree
		end
	end
	local treesRoot = folder(root, "Trees")
	local regions: { [string]: Instance } = {}
	local parts = 0
	for idx, t in world.Trees do
		local key = `{math.floor(t.x / REGION_M)}_{math.floor(t.z / REGION_M)}`
		local region = regions[key]
		if not region then
			region = folder(treesRoot, "Region_" .. key, "Model")
			regions[key] = region
		end
		local variant = templates[t.species][t.seed % TREE_VARIANTS + 1]
		local tree = variant:Clone()
		tree:ScaleTo(t.scale)
		-- Sink slightly so the root flare meets sloped ground (as on the test map).
		tree:PivotTo(CFrame.new(t.x * M, groundY(t.x, t.z) - 0.6, t.z * M) * CFrame.Angles(0, t.yaw, 0))
		tree:SetAttribute("TreeIndex", idx)
		tree.Parent = region
		parts += (variant:GetAttribute("PartCount") :: number?) or 0
	end
	for _, list in templates do
		for _, m in list do
			m:Destroy()
		end
	end
	stats.TreeParts = parts
	stats.Time_Trees = os.clock() - t0
	t0 = os.clock()

	parts += spawnDeposits(world, folder(root, "Deposits"), 1)

	-- Deer herds: animals scattered round each herd centre, the first one a stag.
	local wildlife = folder(root, "Wildlife")
	local animals = 0
	for idx, h in world.Herds do
		local herd = folder(wildlife, `Herd_{idx}`, "Model")
		herd:SetAttribute("Species", h.species)
		herd:SetAttribute("RoamRadiusM", h.radiusM)
		local rng = Rng.new(h.seed)
		for k = 1, h.count do
			local a, r = rng:range(0, math.pi * 2), rng:range(0, h.radiusM * 0.6)
			local x, z = h.x + math.cos(a) * r, h.z + math.sin(a) * r
			local animal = AssetFactory.animal(h.species, CFrame.new(x * M, groundY(x, z), z * M) * CFrame.Angles(0, rng:range(0, math.pi * 2), 0), h.seed + k, { stag = k == 1 })
			animal.Parent = herd
			animals += 1
			parts += (animal:GetAttribute("PartCount") :: number?) or 0
		end
	end
	stats.Animals = animals
	stats.Parts = parts
	stats.Time_Props = os.clock() - t0

	-- Facts the client and other services read.
	local site = world.StartSite
	root:SetAttribute("Seed", world.Seed)
	root:SetAttribute("GeneratorVersion", WorldGen.VERSION)
	root:SetAttribute("StartingConditions", HttpService:JSONEncode(conditions))
	workspace:SetAttribute("MapSizeM", world.SizeM)
	workspace:SetAttribute("StartSite", Vector3.new(site.x * M, site.heightM * M, site.z * M))
	-- Roblox draws new terrain a few seconds after it is written and offers no signal for it, so
	-- the cover stays up for a short, measured-by-eye allowance (see KNOWN_ISSUES).
	task.delay(MESH_ALLOWANCE_S, function()
		workspace:SetAttribute("WorldReady", true)
	end)
	return stats
end

-- Server start. Keeps a world that was generated in Studio (rebuilding only its data from the
-- stored conditions), leaves the art review map alone, otherwise generates the default world.
function WorldGenerationService.start()
	local existing = workspace:FindFirstChild("World")
	local stored = existing and existing:GetAttribute("StartingConditions")
	if type(stored) == "string" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, stored)
		if ok then
			local world = WorldGen.generate(StartingConditions.validate(decoded))
			current = world
			-- A world built before the generator learned to add deposits gets the ones it lacks.
			local deposits = (existing :: Instance):WaitForChild("Deposits")
			spawnDeposits(world, deposits, #deposits:GetChildren() + 1)
			print(`[ColonySim] World data regenerated from seed {world.Seed}.`)
			workspace:SetAttribute("WorldReady", true)
			return
		end
	end
	if workspace:FindFirstChild("ArtTestMap") then
		print("[ColonySim] Art test map present; world generation skipped.")
		workspace:SetAttribute("WorldReady", true)
		return
	end
	local world, conditions = WorldGenerationService.generate(StartingConditions.DEFAULT)
	local stats = WorldGenerationService.build(world, conditions)
	print(`[ColonySim] World generated: seed {world.Seed}, {#world.Trees} trees, {stats.Parts} parts.`)
end

return WorldGenerationService
