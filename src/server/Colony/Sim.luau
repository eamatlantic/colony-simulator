--!strict
-- Game clock and movers shared by villagers and wildlife.
--
-- The clock runs in game seconds (real seconds × speed). A Mover walks a model along
-- a route of straight lines. The server never moves the parts: it publishes each walk as attributes
-- (Route, the points in studs as "x,z;x,z"; LegStart and LegDur in real server time; LegFace, the way
-- to face on arrival) and clients animate the model (Controllers/AgentController). A third number on a
-- point is how much faster the way there is walked (roads). When the speed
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

-- Set by ColonyService: how many times faster people walk at a point (metres). Animals don't use it.
Sim.speedAt = nil :: ((number, number) -> number)?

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
	along: { number }, -- metres walked on reaching each point, less where the going is faster
	boost: { number }, -- how many times faster the way to each point is walked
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
		local p, boost = self.route[i], self.boost[i]
		table.insert(points, if boost > 1 then string.format("%.2f,%.2f,%.2f", p.X * M, p.Z * M, boost) else string.format("%.2f,%.2f", p.X * M, p.Z * M))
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
	local route, along, boosts = { at }, { 0 }, { 1 }
	local total = 0
	local speedAt = if self.model:GetAttribute("Kind") == "Villager" then Sim.speedAt else nil
	local function step(to: Vector3, boost: number)
		total += (to - route[#route]).Magnitude / boost
		table.insert(route, to)
		table.insert(along, total)
		table.insert(boosts, boost)
	end
	for _, p in points do
		local flat = Vector3.new(p.X, 0, p.Z)
		local long = (flat - at).Magnitude
		if long > 0.01 then
			if speedAt then
				-- Split the leg wherever a road begins or ends.
				local pieces = math.ceil(long / 0.5)
				local now: number? = nil
				for i = 1, pieces do
					local q = at:Lerp(flat, (i - 0.5) / pieces)
					local boost = speedAt(q.X, q.Z)
					if now and boost ~= now then
						step(at:Lerp(flat, (i - 1) / pieces), now)
					end
					now = boost
				end
				step(flat, now or 1)
			else
				step(flat, 1)
			end
			at = flat
		end
	end
	self.route, self.along, self.boost, self.pace, self.face = route, along, boosts, metresPerSecond, face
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

-- Hands a model to the clients to animate. They wait until they have as many parts and bones as
-- this says before they take hold of it: a model can reach a client piece by piece.
function Sim.showAgent(model: Model)
	local pieces = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Bone") then
			pieces += 1
		end
	end
	model:SetAttribute("Pieces", pieces)
	CollectionService:AddTag(model, "Agent")
end

function Sim.mover(model: Model, posM: Vector3): Mover
	local flat = Vector3.new(posM.X, 0, posM.Z)
	local self = setmetatable({
		model = model,
		route = { flat },
		along = { 0 },
		boost = { 1 },
		pace = 1,
		face = nil,
		departAt = 0,
		arriveAt = 0,
	}, MoverClass) :: any
	movers[self] = true
	Sim.showAgent(model)
	self:publish()
	return self
end

return Sim
