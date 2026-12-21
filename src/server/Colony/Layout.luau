--!strict
-- How villagers use each kind of building: where its entrance is, where its craftsman stands and
-- which goods in its yard are in the way. Read from the building's own model, so a new blueprint
-- needs nothing here: the AssetFactory marks the entrance (Entrance_1, Inside_1, Work_1) and piles
-- its goods in a "Goods" group. Metres in the building's own frame: ground centre, front towards +Z.

export type Box = { x: number, z: number, halfW: number, halfD: number }

export type Layout = {
	x: number, -- middle of the entrance
	width: number,
	out: number, -- Z of the spot in front of the entrance
	inside: number, -- Z of the spot just past it
	work: { x: number, z: number }?,
	solids: { Box }, -- goods standing outside the walls
	yard: Box, -- walls, goods and the ground in front that must stay clear
}

local Layout = {}

local M = 4
local OVERHEAD_M = 1.7 -- things above this are walked under
local LOW_M = 0.25 -- and things below this are stepped over

function Layout.of(template: Model, width: number, depth: number): Layout
	local base = template:GetPivot()
	local hull = template:FindFirstChild("CollisionHull") :: BasePart
	local function marker(name: string): Vector3?
		local att = hull:FindFirstChild(name)
		return if att and att:IsA("Attachment") then base:PointToObjectSpace(att.WorldPosition) / M else nil
	end
	local entrance = marker("Entrance_1") :: Vector3
	local inside = marker("Inside_1") :: Vector3
	local work = marker("Work_1")

	local solids: { Box } = {}
	local x0, x1, z0, z1 = -width / 2, width / 2, -depth / 2, entrance.Z + 0.4
	local goods = template:FindFirstChild("Goods")
	for _, p in if goods then goods:GetDescendants() else {} do
		if not p:IsA("BasePart") then
			continue
		end
		local cf = base:ToObjectSpace(p.CFrame)
		local half = p.Size / 2
		local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
		local function reach(axis: string): number
			return ((math.abs((r :: any)[axis]) * half.X) + math.abs((u :: any)[axis]) * half.Y + math.abs((l :: any)[axis]) * half.Z) / M
		end
		local x, y, z = cf.X / M, cf.Y / M, cf.Z / M
		local hx, hy, hz = reach("X"), reach("Y"), reach("Z")
		if y - hy > OVERHEAD_M or y + hy < LOW_M then
			continue
		end
		if math.abs(x) + hx <= width / 2 and math.abs(z) + hz <= depth / 2 then
			continue -- indoors
		end
		table.insert(solids, { x = x, z = z, halfW = hx, halfD = hz })
		x0, x1 = math.min(x0, x - hx), math.max(x1, x + hx)
		z0, z1 = math.min(z0, z - hz), math.max(z1, z + hz)
	end
	return {
		x = entrance.X,
		width = hull:FindFirstChild("Entrance_1"):GetAttribute("Width") :: number,
		out = entrance.Z,
		inside = inside.Z,
		work = if work then { x = work.X, z = work.Z } else nil,
		solids = solids,
		yard = { x = (x0 + x1) / 2, z = (z0 + z1) / 2, halfW = (x1 - x0) / 2, halfD = (z1 - z0) / 2 },
	}
end

return Layout
