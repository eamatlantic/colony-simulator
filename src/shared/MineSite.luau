--!strict
-- Where a mining hut can stand: close beside a deposit, but clear of it. Shared by the server, which
-- decides, and the build preview, which slides the hut up to the rock. Metres.

export type Box = { x: number, z: number, halfW: number, halfD: number } -- in the building's own frame

local MineSite = {}

-- How far (px, pz) is from a box of a building that stands at (x, z). 0 inside it.
function MineSite.gap(x: number, z: number, yaw: number, box: Box, px: number, pz: number): number
	local p = (CFrame.new(x, 0, z) * CFrame.Angles(0, yaw, 0)):PointToObjectSpace(Vector3.new(px, 0, pz))
	local dx = math.max(math.abs(p.X - box.x) - box.halfW, 0)
	local dz = math.max(math.abs(p.Z - box.z) - box.halfD, 0)
	return math.sqrt(dx * dx + dz * dz)
end

-- The spot nearest the mouse (mx, mz), on its side of the rock at (rx, rz), where a building's yard is `clear` of the rock.
function MineSite.fit(rx: number, rz: number, mx: number, mz: number, yaw: number, yard: Box, clear: number): (number, number)
	local dx, dz = mx - rx, mz - rz
	local d = math.sqrt(dx * dx + dz * dz)
	if d < 0.1 then
		dx, dz, d = 0, -1, 1 -- right on it: the hut goes behind
	end
	dx, dz = dx / d, dz / d
	while d < 20 and MineSite.gap(rx + dx * d, rz + dz * d, yaw, yard, rx, rz) < clear do
		d += 0.1
	end
	return rx + dx * d, rz + dz * d
end

return MineSite
