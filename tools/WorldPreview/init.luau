--!strict
-- World preview (Studio, Edit mode): generates a world from a seed and settings so it can be
-- reviewed and screenshotted. The art test map is moved to ServerStorage.ArtTestMapArchive, not
-- deleted; restoreTestMap() brings it back and rebuilds its terrain.
--
--   local clone = game.ServerStorage.Tools:Clone()
--   local stats = require(clone.WorldPreview).generate(12345, "Rolling", { RiverCount = 2 })
--   clone:Destroy()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local StartingConditions = require(ReplicatedStorage.Shared.Config.StartingConditions)
local Scale = require(ReplicatedStorage.Shared.Config.Scale)
local TestMap = require(script.Parent.TestMap)

local WorldPreview = {}

local function service(): any
	return (require :: any)(ServerScriptService.Server.Services.WorldGenerationService)
end

-- Generates and builds a world. Returns generator and build stats merged into one table.
function WorldPreview.generate(seed: number?, terrain: string?, world: { [string]: any }?, mapSizeM: number?): { [string]: number }
	local art = workspace:FindFirstChild("ArtTestMap")
	if art then
		local old = ServerStorage:FindFirstChild("ArtTestMapArchive")
		if old then
			old:Destroy()
		end
		art.Name = "ArtTestMapArchive"
		art.Parent = ServerStorage
	end
	local input = table.clone(StartingConditions.DEFAULT) :: any
	input.Seed = seed
	input.Terrain = terrain or input.Terrain
	input.World = world
	input.MapSizeCells = mapSizeM or input.MapSizeCells

	local Service = service()
	local t = os.clock()
	local data, conditions = Service.generate(input)
	local genTime = os.clock() - t
	TestMap.lighting()
	local stats = Service.build(data, conditions)
	stats.Time_Generate = genTime
	for k, v in data.Stats do
		stats["Gen_" .. k] = v
	end
	stats.Seed = data.Seed

	-- Point the Studio camera at the starting site.
	local M = Scale.STUDS_PER_METRE
	local site = Vector3.new(data.StartSite.x * M, data.StartSite.heightM * M, data.StartSite.z * M)
	workspace.CurrentCamera.CFrame = CFrame.lookAt(site + Vector3.new(60, 45, 60) * M, site)
	return stats
end

-- Removes the generated world and brings the art test map back.
function WorldPreview.restoreTestMap()
	local w = workspace:FindFirstChild("World")
	if w then
		w:Destroy()
	end
	workspace:SetAttribute("MapSizeM", nil)
	workspace:SetAttribute("StartSite", nil)
	local art = ServerStorage:FindFirstChild("ArtTestMapArchive")
	if art then
		art.Name = "ArtTestMap"
		art.Parent = workspace
	end
	TestMap.environment()
end

return WorldPreview
