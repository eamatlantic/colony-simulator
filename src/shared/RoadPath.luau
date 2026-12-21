--!strict
-- The shape of a road: a straight line, or a curve pulled towards a bend point. Shared by the server,
-- which lays roads and judges them, and the client, which previews them and snaps buildings to them.
-- Metres; points have Y = 0.

local Colony = require(script.Parent:WaitForChild("Config"):WaitForChild("Colony"))

-- The two ends of a road, and for a curve the point it bends towards.
export type Line = { ax: number, az: number, bx: number, bz: number, cx: number?, cz: number? }
export type Path = { Vector3 }

local RoadPath = {}

local STEEP = 0.55 -- most rise per metre along a road
local TILT = 0.5 -- and across it

-- Even points along the line, about ROAD.stepM apart, from one end to the other. Also its length.
function RoadPath.points(line: Line): (Path, number)
	local a, b = Vector3.new(line.ax, 0, line.az), Vector3.new(line.bx, 0, line.bz)
	local rough: Path = { a }
	if line.cx and line.cz then
		local c = Vector3.new(line.cx, 0, line.cz)
		for i = 1, 40 do
			local t = i / 40
			table.insert(rough, a:Lerp(c, t):Lerp(c:Lerp(b, t), t))
		end
	else
		table.insert(rough, b)
	end
	local length = 0
	for i = 2, #rough do
		length += (rough[i] - rough[i - 1]).Magnitude
	end
	local count = math.clamp(math.round(length / Colony.ROAD.stepM), 1, 200)
	local points: Path = { a }
	local gone, leg = 0, 2
	for i = 1, count - 1 do
		local want = length * i / count
		while leg < #rough and gone + (rough[leg] - rough[leg - 1]).Magnitude < want do
			gone += (rough[leg] - rough[leg - 1]).Magnitude
			leg += 1
		end
		local step = rough[leg] - rough[leg - 1]
		table.insert(points, rough[leg - 1] + step * ((want - gone) / math.max(step.Magnitude, 1e-6)))
	end
	table.insert(points, b)
	return points, length
end

-- The way across the road (to one side, length 1) at point `i`.
function RoadPath.across(points: Path, i: number): Vector3
	local along = points[math.min(i + 1, #points)] - points[math.max(i - 1, 1)]
	return if along.Magnitude > 1e-6 then Vector3.new(along.Z, 0, -along.X).Unit else Vector3.xAxis
end

-- What is wrong with the lie of the land, if anything. `height` gives metres above the water, below 0 in it.
function RoadPath.check(height: (number, number) -> number, points: Path, length: number, width: number): string?
	if length < Colony.ROAD.minM then
		return "Too short. Draw it a little longer."
	elseif length > Colony.ROAD.maxM + 0.05 then -- ends are rounded to the centimetre
		return `Too long for one piece. Place up to {Colony.ROAD.maxM} m at a time.`
	end
	-- A curve that doubles back on itself has stretches with next to no length, and so no direction.
	for i = 2, #points do
		if (points[i] - points[i - 1]).Magnitude < Colony.ROAD.stepM / 2 then
			return "The bend is too tight. Move its end further away."
		end
	end
	local before: number? = nil
	for i, p in points do
		local side = RoadPath.across(points, i) * (width / 2)
		local mid, left, right = height(p.X, p.Z), height(p.X + side.X, p.Z + side.Z), height(p.X - side.X, p.Z - side.Z)
		if math.min(mid, left, right) < 0.05 then
			return "A road can't cross water."
		end
		if math.abs(left - right) > TILT * width or (before and math.abs(mid - before) > STEEP * length / (#points - 1)) then
			return "The ground is too steep for a road here."
		end
		before = mid
	end
	return nil
end

-- The point of a path nearest (x, z), how far off it is, and the way the road runs there.
function RoadPath.nearest(points: Path, x: number, z: number): (Vector3, number, Vector3)
	local p = Vector3.new(x, 0, z)
	local best, bestD, dir = points[1], math.huge, Vector3.xAxis
	for i = 2, #points do
		local a, step = points[i - 1], points[i] - points[i - 1]
		local long = step.Magnitude
		if long > 1e-6 then
			local q = a + step * math.clamp((p - a):Dot(step) / (long * long), 0, 1)
			local d = (p - q).Magnitude
			if d < bestD then
				best, bestD, dir = q, d, step / long
			end
		end
	end
	return best, bestD, dir
end

-- Does a road of this width reach into a box turned by `yaw`?
function RoadPath.hitsBox(points: Path, width: number, cx: number, cz: number, halfW: number, halfD: number, yaw: number): boolean
	local box = CFrame.new(cx, 0, cz) * CFrame.Angles(0, yaw, 0)
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		local parts = math.max(1, math.ceil((b - a).Magnitude / 0.5))
		for k = 0, parts do
			local q = box:PointToObjectSpace(a:Lerp(b, k / parts))
			local dx, dz = math.max(0, math.abs(q.X) - halfW), math.max(0, math.abs(q.Z) - halfD)
			if dx * dx + dz * dz < width * width / 4 then
				return true
			end
		end
	end
	return false
end

-- To and from the text a road's model carries ("Line").
function RoadPath.write(line: Line): string
	local text = string.format("%.2f,%.2f,%.2f,%.2f", line.ax, line.az, line.bx, line.bz)
	return if line.cx and line.cz then text .. string.format(",%.2f,%.2f", line.cx, line.cz) else text
end

function RoadPath.read(text: string): Line
	local n = {}
	for _, s in string.split(text, ",") do
		table.insert(n, tonumber(s) or 0)
	end
	return { ax = n[1], az = n[2], bx = n[3], bz = n[4], cx = n[5], cz = n[6] }
end

return table.freeze(RoadPath)
