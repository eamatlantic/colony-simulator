--!strict
-- Game clock and movers shared by villagers and wildlife.
--
-- The clock runs in game seconds (real seconds × speed). A Mover walks a model in straight legs.
-- The server never moves the parts: it publishes each leg as attributes (LegFrom, LegTo, LegStart,
-- LegDur in real server time) and clients animate the model (Controllers/AgentController). When the
-- speed changes every mover republishes its current leg so clients stay in step.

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
	pos: Vector3, -- metres, y unused (clients follow the terrain)
	from: Vector3,
	to: Vector3,
	departAt: number,
	arriveAt: number,
	publish: (Mover) -> (),
	position: (Mover) -> Vector3,
	walkTo: (Mover, Vector3, number) -> (),
	stop: (Mover) -> (),
	destroy: (Mover) -> (),
}

local MoverClass = {}
MoverClass.__index = MoverClass

-- Current position in metres (XZ), interpolated along the active leg.
function MoverClass.position(self: Mover): Vector3
	if clock >= self.arriveAt or self.arriveAt <= self.departAt then
		return self.to
	end
	local t = (clock - self.departAt) / (self.arriveAt - self.departAt)
	return self.from:Lerp(self.to, math.clamp(t, 0, 1))
end

-- Publishes the remainder of the current leg for clients, in studs and real server seconds.
function MoverClass.publish(self: Mover)
	local here = self:position()
	local M = 4
	local remaining = math.max(0, self.arriveAt - clock)
	local m = self.model
	m:SetAttribute("LegFrom", Vector3.new(here.X * M, 0, here.Z * M))
	m:SetAttribute("LegTo", Vector3.new(self.to.X * M, 0, self.to.Z * M))
	m:SetAttribute("LegStart", workspace:GetServerTimeNow())
	m:SetAttribute("LegDur", if speed > 0 then remaining / speed else -1) -- -1 = paused mid-leg
end

-- Walks in a straight line to `target` (metres) at `metresPerSecond`; yields until arrival.
function MoverClass.walkTo(self: Mover, target: Vector3, metresPerSecond: number)
	local here = self:position()
	local flat = Vector3.new(target.X, 0, target.Z)
	local dist = (flat - Vector3.new(here.X, 0, here.Z)).Magnitude
	self.from = Vector3.new(here.X, 0, here.Z)
	self.to = flat
	self.departAt = clock
	self.arriveAt = clock + dist / metresPerSecond
	self:publish()
	while clock < self.arriveAt do
		task.wait()
		if not self.model.Parent then
			return
		end
	end
	self.pos = flat
end

function MoverClass.stop(self: Mover)
	local here = self:position()
	self.from, self.to, self.departAt, self.arriveAt = here, here, clock, clock
	self:publish()
end

function MoverClass.destroy(self: Mover)
	movers[self] = nil
end

function Sim.mover(model: Model, posM: Vector3): Mover
	local flat = Vector3.new(posM.X, 0, posM.Z)
	local self = setmetatable({
		model = model,
		pos = flat,
		from = flat,
		to = flat,
		departAt = 0,
		arriveAt = 0,
	}, MoverClass) :: any
	movers[self] = true
	CollectionService:AddTag(model, "Agent")
	self:publish()
	return self
end

return Sim
