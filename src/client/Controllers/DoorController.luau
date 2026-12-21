--!strict
-- Swings building doors open for villagers walking through them. The AssetFactory groups each leaf as
-- a "Door" model whose pivot is its hinge (Components.hung). AgentController reports each villager
-- who is walking and in view; a door nobody is using costs nothing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AgentController = require(script.Parent:WaitForChild("AgentController"))

local DoorController = {}

local M = 4
local CELL = 8 -- studs: doors are looked up by the square a villager is in
local REACH = 2.2 * M -- a door opens for someone this close in front of it or behind it
local OPEN_ANGLE = math.rad(86)
local TURN = 7 -- radians per second at normal speed
local LINGER = 0.5 -- seconds a door stays open after the last person

type Door = {
	model: Model,
	hinge: CFrame, -- closed
	side: number,
	width: number, -- studs
	slack: number, -- studs beside the leaf that still count: the other leaf of a pair
	angle: number,
	wantedUntil: number,
}

local byCell: { [Vector3]: { Door } } = {} -- Vector3 keys compare by value; Vector2 keys would not
local known: { [Instance]: { Vector3 } } = {}
local moving: { [Door]: boolean } = {}

local function add(model: Instance)
	if model.Name ~= "Door" or not model:IsA("Model") or known[model] then
		return
	end
	local building = model.Parent and model.Parent.Parent
	if not building or building:GetAttribute("Kind") ~= "Building" then
		return -- a build site shows a ghost of its door
	end
	local width = (model:GetAttribute("Width") :: number) * M
	local door: Door = {
		model = model,
		hinge = model.WorldPivot,
		side = model:GetAttribute("Side") :: number,
		width = width,
		slack = if model:GetAttribute("Pair") then width else 0.3 * M,
		angle = 0,
		wantedUntil = 0,
	}
	local r = REACH + width * 2
	local p = door.hinge.Position
	local cells = {}
	for x = math.floor((p.X - r) / CELL), math.floor((p.X + r) / CELL) do
		for z = math.floor((p.Z - r) / CELL), math.floor((p.Z + r) / CELL) do
			local key = Vector3.new(x, 0, z)
			byCell[key] = byCell[key] or {}
			table.insert(byCell[key], door)
			table.insert(cells, key)
		end
	end
	known[model] = cells
end

local function remove(model: Instance)
	for _, key in known[model] or {} do
		for i, door in byCell[key] do
			if door.model == model then
				moving[door] = nil
				table.remove(byCell[key], i)
				break
			end
		end
	end
	known[model] = nil
end

-- A villager at `pos` (studs) is walking along `dir`: open the door they are going through.
local function passing(pos: Vector3, dir: Vector3)
	local list = byCell[Vector3.new(math.floor(pos.X / CELL), 0, math.floor(pos.Z / CELL))]
	if not list then
		return
	end
	for _, door in list do
		local at = door.hinge:PointToObjectSpace(pos)
		local x = at.X * door.side
		if math.abs(at.Z) < REACH and x > -door.slack and x < door.width + door.slack and math.abs(dir:Dot(door.hinge.LookVector)) > 0.8 then
			door.wantedUntil = os.clock() + LINGER
			moving[door] = true
		end
	end
end

function DoorController.start()
	local buildings = workspace:WaitForChild("Colony"):WaitForChild("Buildings")
	buildings.DescendantAdded:Connect(add)
	buildings.DescendantRemoving:Connect(function(inst)
		if known[inst] then
			remove(inst)
		end
	end)
	for _, d in buildings:GetDescendants() do
		add(d)
	end
	AgentController.hooks.walking = passing
	local state = ReplicatedStorage:WaitForChild("ColonyState")
	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		local step = TURN * math.max(1, (state:GetAttribute("Speed") :: number?) or 1) * dt
		for door in moving do
			local open = now < door.wantedUntil
			local target = if open then OPEN_ANGLE else 0
			if door.angle ~= target then
				door.angle += math.clamp(target - door.angle, -step, step)
				door.model:PivotTo(door.hinge * CFrame.Angles(0, door.angle * door.side, 0))
			elseif not open then
				moving[door] = nil
			end
		end
	end)
end

return DoorController
