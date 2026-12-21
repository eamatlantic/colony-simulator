--!strict
-- Server bootstrap. Loads shared config so a broken module fails loudly at startup, then starts
-- services in dependency order.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")

local Scale = require(Config:WaitForChild("Scale"))
local StartingConditions = require(Config:WaitForChild("StartingConditions"))

local conditions = StartingConditions.validate(StartingConditions.DEFAULT)
print(`[ColonySim] Config loaded. {Scale.STUDS_PER_METRE} studs/m, map {conditions.MapSizeCells} cells.`)

local Services = script:WaitForChild("Services")
require(Services:WaitForChild("FeedbackService")).start()
local WorldGenerationService = require(Services:WaitForChild("WorldGenerationService"))
WorldGenerationService.start()
local world = WorldGenerationService.current()
if world then
	require(Services:WaitForChild("ColonyService")).start(world)
else
	warn("[ColonySim] No generated world (art test map?); colony not started.")
end
