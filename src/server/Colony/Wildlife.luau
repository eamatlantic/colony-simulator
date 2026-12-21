--!strict
-- Deer herds that graze, wander round their herd centre and now and then migrate. They keep at
-- least 20 studs (5 m) from the edge of any housing and flee a spot that becomes settled.
-- Hunters claim and kill deer (claimNearest, kill); each herd slowly breeds back to its first size.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldGen = require(Shared:WaitForChild("WorldGen"))
local Sim = require(script.Parent:WaitForChild("Sim"))

local Wildlife = {}

export type Deer = { mover: Sim.Mover, herd: Herd, alive: boolean, claimedBy: any? }
export type Herd = { model: Instance, deer: { Deer }, size: number, centre: { x: number, z: number }, template: Model, lastBirth: number, run: (Deer) -> () }

local herds: { Herd } = {}

local BUFFER_M = 5 -- 20 studs from the edge of a home (playtest notes)
local WALK_M = 1.3
local MIGRATE_SECONDS = { 200, 420 }

-- `homes()` returns { {x, z, r} } in metres: centre and footprint radius of every house and house site.
function Wildlife.start(world: any, wildlifeRoot: Instance, homes: () -> { { number } })
	local rng = Random.new(world.Seed + 5)
	local half = world.SizeM / 2 - 12

	local function settled(x: number, z: number): boolean
		for _, h in homes() do
			if (x - h[1]) ^ 2 + (z - h[2]) ^ 2 < (h[3] + BUFFER_M) ^ 2 then
				return true
			end
		end
		return false
	end
	local function good(x: number, z: number): boolean
		if math.abs(x) > half or math.abs(z) > half then
			return false
		end
		return world.WaterDist[WorldGen.cellAt(world, x, z)] > 2 and world.Mountain[WorldGen.cellAt(world, x, z)] < 0.5 and not settled(x, z)
	end
	local function pickNear(cx: number, cz: number, radius: number): (number?, number?)
		for _ = 1, 12 do
			local a, r = rng:NextNumber() * math.pi * 2, rng:NextNumber() * radius
			local x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
			if good(x, z) then
				return x, z
			end
		end
		return nil, nil
	end

	for _, herdModel in wildlifeRoot:GetChildren() do
		local radius = (herdModel:GetAttribute("RoamRadiusM") :: number?) or 20
		local movers = {}
		local cx, cz = 0, 0
		for _, animal in herdModel:GetChildren() do
			if animal:IsA("Model") then
				local p = animal:GetPivot().Position / 4
				table.insert(movers, Sim.mover(animal, p))
				cx += p.X
				cz += p.Z
			end
		end
		if #movers == 0 then
			continue
		end
		local centre = { x = cx / #movers, z = cz / #movers }
		local herd: Herd = { model = herdModel, deer = {}, size = #movers, centre = centre, template = movers[1].model:Clone(), lastBirth = 0, run = nil :: any }
		table.insert(herds, herd)

		-- Herd brain: every few minutes of game time the herd moves to new grazing ground.
		task.spawn(function()
			while herdModel.Parent do
				Sim.wait(rng:NextNumber(MIGRATE_SECONDS[1], MIGRATE_SECONDS[2]))
				local x, z = pickNear(centre.x, centre.z, 70)
				if x and z then
					centre.x, centre.z = x, z
				end
			end
		end)

		local function run(d: Deer)
			local mover = d.mover
			task.spawn(function()
				Sim.wait(rng:NextNumber(0, 8))
				while d.alive and mover.model.Parent do
					local here = mover:position()
					local speed = WALK_M
					if settled(here.X, here.Z) then
						speed = WALK_M * 3 -- startled: trot away from the houses
					end
					local far = (here.X - centre.x) ^ 2 + (here.Z - centre.z) ^ 2 > (radius * 1.5) ^ 2
					local x, z = pickNear(if far then centre.x else here.X, if far then centre.z else here.Z, if far then radius * 0.6 else 9)
					if x and z then
						mover:walkTo(Vector3.new(x, 0, z), if far then WALK_M * 1.8 else speed)
					end
					mover.model:SetAttribute("Working", true) -- grazing pose
					Sim.wait(rng:NextNumber(4, 14))
					if mover.model.Parent then
						mover.model:SetAttribute("Working", false)
					end
				end
			end)
		end
		herd.run = run
		for _, mover in movers do
			local d: Deer = { mover = mover, herd = herd, alive = true, claimedBy = nil }
			table.insert(herd.deer, d)
			run(d)
		end
	end

	-- Births: a herd below its first size gains a fawn-grown deer every few months.
	Wildlife.breed = function(month: number, everyMonths: number)
		for _, herd in herds do
			if #herd.deer < herd.size and herd.model.Parent and month - herd.lastBirth >= everyMonths then
				herd.lastBirth = month
				local x, z = pickNear(herd.centre.x, herd.centre.z, 10)
				if x and z then
					local model = herd.template:Clone()
					local y = WorldGen.heightAt(world, x, z) * 4
					model:PivotTo(CFrame.new(x * 4, y, z * 4) * CFrame.Angles(0, rng:NextNumber() * 6.28, 0))
					model.Parent = herd.model
					local d: Deer = { mover = Sim.mover(model, Vector3.new(x, 0, z)), herd = herd, alive = true, claimedBy = nil }
					table.insert(herd.deer, d)
					herd.run(d)
				end
			end
		end
	end
end

-- Set by start(): adds deer back to thinned herds. Call once a month.
Wildlife.breed = function(_month: number, _everyMonths: number) end

-- Claims the deer nearest `pos` that is within `radius` metres of (cx, cz), for a hunter.
function Wildlife.claimNearest(pos: Vector3, cx: number, cz: number, radius: number, who: any, reachable: (Vector3) -> boolean): Deer?
	local best, bestD = nil, math.huge
	for _, herd in herds do
		for _, d in herd.deer do
			if d.alive and d.claimedBy == nil then
				local p = d.mover:position()
				if (p.X - cx) ^ 2 + (p.Z - cz) ^ 2 < radius * radius then
					local dist = (p - pos).Magnitude
					if dist < bestD and reachable(p) then
						best, bestD = d, dist
					end
				end
			end
		end
	end
	if best then
		best.claimedBy = who
	end
	return best
end

function Wildlife.release(d: Deer)
	d.claimedBy = nil
end

function Wildlife.position(d: Deer): Vector3
	return d.mover:position()
end

-- Kills a deer: it drops where it stands and is removed. Returns where it fell (metres).
function Wildlife.kill(d: Deer): Vector3
	local p = d.mover:position()
	d.alive = false
	d.mover:destroy()
	d.mover.model:Destroy()
	local i = table.find(d.herd.deer, d)
	if i then
		table.remove(d.herd.deer, i)
	end
	return p
end

-- How many deer each herd has, for the save.
function Wildlife.snapshot(): { any }
	local out = {}
	for _, herd in herds do
		table.insert(out, { name = herd.model.Name, deer = #herd.deer, lastBirth = herd.lastBirth })
	end
	return out
end

-- Thins the herds back to their saved numbers. Call after start().
function Wildlife.restore(saved: { any })
	for _, s in saved do
		for _, herd in herds do
			if herd.model.Name == s.name then
				herd.lastBirth = s.lastBirth
				while #herd.deer > s.deer do
					Wildlife.kill(herd.deer[#herd.deer])
				end
			end
		end
	end
end

function Wildlife.count(): number
	local n = 0
	for _, herd in herds do
		n += #herd.deer
	end
	return n
end

return Wildlife
