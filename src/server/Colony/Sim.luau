--!strict
-- Game clock and movers shared by villagers and wildlife.
--
-- The clock runs in game seconds (real seconds × speed). A Mover walks a model along
-- a route of straight lines. The server never moves the parts: it publishes each walk as attributes
-- (Route, the points in studs as "x,z;x,z"; LegStart and LegDur in real server time; LegFace, the way
-- to face on arrival) and clients animate the model (Controllers/AgentController). When the speed
-- changes every mover republishes the rest of its walk so clients stay in step.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Sim = {}

local clock = 0
local speed = 1
local movers: { [any]: boolean } = {}
local speedChanged = Instance.new("BindableEvent")

Sim.SpeedChanged = speedChanged.Event

function Sim.now(): number
	return clock
end

-- Sets the clock, for a loaded settlement. Call before anything waits or walks.
function Sim.setNow(seconds: number)
	clock = seconds
end

function Sim.speed(): number
	return speed
end

function Sim.setSpeed(s: number)
	if s == speed then
		return
	end
	speed = s
	for mover in movers do
		mover:publish()
	end
	speedChanged:Fire(s)
end

-- Yields until `seconds` of game time have passed. Returns early with false if `cancelled()` turns true.
function Sim.wait(seconds: number, cancelled: (() -> boolean)?): boolean
	local target = clock + seconds
	while clock < target do
		task.wait()
		if cancelled and cancelled() then
			return false
		end
	end
	return true
end

RunService.Heartbeat:Connect(function(dt)
	clock += math.min(dt, 0.25) * speed
end)

export type Mover = {
	model: Model,
	route: { Vector3 }, -- metres, y unused (clients follow the ground), from where the walk began
	along: { number }, -- metres walked on reaching each point
	pace: number, -- metres per second
	face: number?, -- yaw to turn to on arrival
	departAt: number,
	arriveAt: number,
	publish: (Mover) -> (),
	position: (Mover) -> Vector3,
	follow: (Mover, { Vector3 }, number, number?) -> (),
	destroy: (Mover) -> (),
}

local MoverClass = {}
MoverClass.__index = MoverClass

-- Where on the route a mover is now, in metres, and the index of the next point it will reach.
local function whereabouts(self: Mover): (Vector3, number)
	local route, along = self.route, self.along
	if clock >= self.arriveAt then
		return route[#route], #route + 1
	end
	local walked = math.max(0, clock - self.departAt) * self.pace
	for i = 2, #route do
		if along[i] > walked then
			return route[i - 1]:Lerp(route[i], (walked - along[i - 1]) / (along[i] - along[i - 1])), i
		end
	end
	return route[#route], #route + 1
end

-- Current position in metres (XZ).
function MoverClass.position(self: Mover): Vector3
	return (whereabouts(self))
end

-- Publishes the rest of the current walk for clients, in studs and real server seconds.
function MoverClass.publish(self: Mover)
	local here, nextPoint = whereabouts(self)
	local M = 4
	local points = { string.format("%.2f,%.2f", here.X * M, here.Z * M) }
	for i = nextPoint, #self.route do
		local p = self.route[i]
		table.insert(points, string.format("%.2f,%.2f", p.X * M, p.Z * M))
	end
	local remaining = math.max(0, self.arriveAt - clock)
	local m = self.model
	m:SetAttribute("Route", table.concat(points, ";"))
	m:SetAttribute("LegFace", self.face)
	m:SetAttribute("LegStart", workspace:GetServerTimeNow())
	m:SetAttribute("LegDur", if speed > 0 then remaining / speed else -1) -- -1 = paused mid-leg
end

-- Walks through `points` (metres) at `metresPerSecond` and turns to `face` at the end; yields until
-- arrival.
function MoverClass.follow(self: Mover, points: { Vector3 }, metresPerSecond: number, face: number?)
	local at = self:position()
	local route, along = { at }, { 0 }
	local total = 0
	for _, p in points do
		local flat = Vector3.new(p.X, 0, p.Z)
		local step = (flat - at).Magnitude
		if step > 0.01 then
			total += step
			at = flat
			table.insert(route, flat)
			table.insert(along, total)
		end
	end
	self.route, self.along, self.pace, self.face = route, along, metresPerSecond, face
	self.departAt = clock
	self.arriveAt = clock + total / metresPerSecond
	self:publish()
	while clock < self.arriveAt do
		task.wait()
		if not self.model.Parent then
			return
		end
	end
end

function MoverClass.destroy(self: Mover)
	movers[self] = nil
end

function Sim.mover(model: Model, posM: Vector3): Mover
	local flat = Vector3.new(posM.X, 0, posM.Z)
	local self = setmetatable({
		model = model,
		route = { flat },
		along = { 0 },
		pace = 1,
		face = nil,
		departAt = 0,
		arriveAt = 0,
	}, MoverClass) :: any
	movers[self] = true
	CollectionService:AddTag(model, "Agent")
	self:publish()
	return self
end

return Sim
