--!strict
-- Deer herds that graze, wander round their herd centre and now and then migrate. They keep at
-- least 20 studs (5 m) from the edge of any housing and flee a spot that becomes settled.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldGen = require(Shared:WaitForChild("WorldGen"))
local Sim = require(script.Parent:WaitForChild("Sim"))

local Wildlife = {}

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
		local deer = {}
		local cx, cz = 0, 0
		for _, animal in herdModel:GetChildren() do
			if animal:IsA("Model") then
				local p = animal:GetPivot().Position / 4
				table.insert(deer, Sim.mover(animal, p))
				cx += p.X
				cz += p.Z
			end
		end
		if #deer == 0 then
			continue
		end
		local centre = { x = cx / #deer, z = cz / #deer }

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

		for _, mover in deer do
			task.spawn(function()
				Sim.wait(rng:NextNumber(0, 8))
				while mover.model.Parent do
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
					mover.model:SetAttribute("Working", false)
				end
			end)
		end
	end
end

return Wildlife
