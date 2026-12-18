--!strict
-- Server bootstrap. Phase 0: smoke test only. Loads shared config so a broken module
-- fails loudly at startup. Services are registered here in dependency order from Phase 2 on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")

local Palette = require(Config:WaitForChild("Palette"))
local Scale = require(Config:WaitForChild("Scale"))
local Materials = require(Config:WaitForChild("Materials"))
local StartingConditions = require(Config:WaitForChild("StartingConditions"))

local _ = Palette, Materials
local conditions = StartingConditions.validate(StartingConditions.DEFAULT)
print(`[ColonySim] Config loaded. {Scale.STUDS_PER_METRE} studs/m, map {conditions.MapSizeCells} cells.`)
