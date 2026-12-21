--!strict
-- Where a building with a pier (Fisherman's Hut) can stand: its door end on dry ground, its pier over
-- the water. Shared by the server, which decides, and the build preview, which lines the building up
-- with the bank. Metres. In the building's own frame the door faces +Z and the last `pierM` metres
-- towards -Z are pier.

export type Height = (x: number, z: number) -> number -- ground height above the water level; below 0 is water
type Def = { widthM: number, depthM: number, pierM: number? }

local Waterside = {}

local SUNK_M = 0.35 -- how far the ground may rise above the building's base: its floor stands 0.6 m up
local MAX_BASE_M = 2.1 -- higher banks than this would hang the pier too far above the water
local SHORE_M = 0.3 -- the preview puts the water's edge this far beyond the hut's wall
local REACH_M = 10 -- how far from the mouse the preview looks for a bank

-- A point in the building's frame, on the map.
local function onMap(x: number, z: number, yaw: number, dx: number, dz: number): (number, number)
	local c, s = math.cos(yaw), math.sin(yaw)
	return x + c * dx + s * dz, z - s * dx + c * dz
end

-- What is wrong with a spot, if anything, and the height the building's base would stand at.
function Waterside.check(height: Height, def: Def, x: number, z: number, yaw: number): (string?, number)
	local hw, hd, pier = def.widthM / 2, def.depthM / 2, def.pierM :: number
	local wet, dry = false, false
	local lowest, highest = math.huge, -math.huge
	for _, dz in { hd + 1, hd, (hd + (pier - hd)) / 2, pier - hd } do
		for _, side in { -1, 0, 1 } do
			local h = height(onMap(x, z, yaw, side * hw, dz))
			if dz >= hd then
				wet = wet or h < 0.1
				lowest = math.min(lowest, h)
			end
			highest = math.max(highest, h)
		end
	end
	for _, side in { -1, 0, 1 } do
		dry = dry or height(onMap(x, z, yaw, side * (hw - 0.2), 0.2 - hd)) > -0.1
	end
	local base = math.max(highest - SUNK_M, 0.1)
	if wet and dry then
		return "Turn it with R: the door goes on land and the pier over the water.", base
	elseif wet then
		return "Too far out. The door end must stand on dry land.", base
	elseif dry then
		return "The pier must reach out over a river or pond.", base
	elseif highest - lowest > 1 then
		return "The bank is too steep here.", base
	elseif base > MAX_BASE_M then
		return "The bank is too high above the water here.", base
	end
	return nil, base
end

-- Lines a building up with the bank nearest (x, z): the door to the land, the pier out over the water.
-- Returns its centre and yaw, or nil when no bank is close.
function Waterside.fit(height: Height, def: Def, x: number, z: number): (number?, number, number)
	local yaw = 0
	for pass = 1, 3 do
		-- Which way is the water? Every wet point of the rings round here pulls that way.
		local dx, dz = 0, 0
		for _, ring in if pass == 1 then { 2, 4, 7, REACH_M } else { 1.5, 3, 5 } do
			for i = 0, 15 do
				local a = i * math.pi / 8
				if height(x + math.sin(a) * ring, z + math.cos(a) * ring) < 0 then
					dx += math.sin(a) / ring
					dz += math.cos(a) / ring
				end
			end
		end
		local length = math.sqrt(dx * dx + dz * dz)
		if length < 0.05 then
			return nil, 0, 0
		end
		dx, dz = dx / length, dz / length
		-- The nearest place along that line where land meets water.
		local best = math.huge
		local before = height(x - dx * REACH_M, z - dz * REACH_M)
		for t = -REACH_M + 0.5, REACH_M, 0.5 do
			local h = height(x + dx * t, z + dz * t)
			if before >= 0 and h < 0 and math.abs(t) < math.abs(best) then
				best = t
			end
			before = h
		end
		if best == math.huge then
			return nil, 0, 0
		end
		local back = def.depthM / 2 - (def.pierM :: number) + SHORE_M
		yaw = math.atan2(-dx, -dz)
		if pass == 3 then
			x, z = x + dx * (best - back), z + dz * (best - back)
		else
			x, z = x + dx * best, z + dz * best -- look again from the water's edge itself
		end
	end
	return x, z, yaw
end

return Waterside
