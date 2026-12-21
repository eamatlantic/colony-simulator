--!strict
-- Christmas decorations on every finished building, until MenuArt.DECOR_UNTIL (the player's own
-- midnight). Fir garlands with red bows run along roof ridges, hips and gable edges, and a wreath
-- hangs on each door, inside the door's model so it swings open with it. Only the client draws them:
-- nothing is saved, they cost nothing to build, and clicks pass through them.

local MenuArt = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("MenuArt"))

local DecorController = {}

local M = 4 -- studs per metre
local FIR = Color3.fromRGB(44, 82, 46)
local FIR_DARK = Color3.fromRGB(30, 60, 34)
local RED = Color3.fromRGB(158, 30, 38)
local BOW_EVERY = 1.7 * M -- studs between bows along a garland
local GARLAND = 0.16 * M -- thickness

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local folders: { [Folder]: true } = setmetatable({}, { __mode = "k" }) :: any -- gone with their buildings

local function piece(parent: Instance, kind: "Part" | "Ball" | "Cylinder", size: Vector3, cf: CFrame, colour: Color3, material: Enum.Material)
	local p = Instance.new("Part")
	p.Name = "Decor"
	p.Shape = if kind == "Ball" then Enum.PartType.Ball elseif kind == "Cylinder" then Enum.PartType.Cylinder else Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Color = colour
	p.Material = material
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Parent = parent
	return p
end

-- A red bow facing `out`, its loops spread along `along`.
local function bow(parent: Instance, at: Vector3, out: Vector3, along: Vector3, scale: number)
	local up = out:Cross(along).Unit
	local frame = CFrame.fromMatrix(at, along.Unit, up, out.Unit)
	local s = 0.12 * M * scale
	piece(parent, "Part", Vector3.new(s, s, s * 0.8), frame, RED, Enum.Material.Fabric)
	for _, side in { -1, 1 } do
		piece(parent, "Part", Vector3.new(s * 1.7, s * 1.1, s * 0.5), frame * CFrame.new(side * s * 1.2, s * 0.25, 0) * CFrame.Angles(0, 0, side * 0.35), RED, Enum.Material.Fabric)
		piece(parent, "Part", Vector3.new(s * 0.5, s * 1.8, s * 0.4), frame * CFrame.new(side * s * 0.55, -s * 1.2, 0) * CFrame.Angles(0, 0, side * 0.3), RED, Enum.Material.Fabric)
	end
end

-- A garland from a to b (studs), lying on a roof whose outside is `out`, with bows along it.
local function garland(parent: Instance, a: Vector3, b: Vector3, out: Vector3)
	local length = (b - a).Magnitude
	if length < 0.5 * M then
		return
	end
	local mid = (a + b) / 2
	piece(parent, "Cylinder", Vector3.new(length, GARLAND, GARLAND), CFrame.lookAt(mid, b) * CFrame.Angles(0, math.pi / 2, 0), FIR, Enum.Material.Grass)
	-- A second, darker twist round it, so it reads as boughs rather than a pipe.
	piece(parent, "Cylinder", Vector3.new(length * 0.98, GARLAND * 0.8, GARLAND * 0.8), CFrame.lookAt(mid + out.Unit * GARLAND * 0.25, b) * CFrame.Angles(0, math.pi / 2, 0), FIR_DARK, Enum.Material.Grass)
	local count = math.max(1, math.floor(length / BOW_EVERY))
	for i = 0, count do
		local p = a:Lerp(b, i / count)
		bow(parent, p + out.Unit * GARLAND * 0.6, out, b - a, 0.8)
	end
end

-- A wreath on a door leaf: a ring of fir with a bow at the bottom.
local function wreath(holder: Instance, door: Model, leaf: BasePart)
	local out = door.WorldPivot.ZVector -- out of the building (Components.hung)
	local thick = math.min(leaf.Size.X, leaf.Size.Y, leaf.Size.Z)
	local up = Vector3.yAxis
	local centre = leaf.Position + out * (thick / 2 + 0.05 * M) + up * (leaf.Size.Y * 0.14)
	local across = up:Cross(out).Unit
	local radius = 0.26 * M
	local n = 10
	for i = 1, n do
		local a = (i / n) * math.pi * 2
		local p = centre + (across * math.cos(a) + up * math.sin(a)) * radius
		local tangent = across * -math.sin(a) + up * math.cos(a)
		local cf = CFrame.fromMatrix(p, tangent, out:Cross(tangent).Unit, out)
		piece(holder, "Part", Vector3.new(radius * 0.75, 0.13 * M, 0.11 * M), cf, if i % 2 == 0 then FIR else FIR_DARK, Enum.Material.Grass)
	end
	for _, a in { 0.6, 2.3, 3.6, 5.3 } do -- berries
		local p = centre + (across * math.cos(a) + up * math.sin(a)) * radius + out * 0.06 * M
		piece(holder, "Ball", Vector3.one * 0.07 * M, CFrame.new(p), RED, Enum.Material.SmoothPlastic)
	end
	bow(holder, centre - up * radius + out * 0.06 * M, out, across, 0.9)
end

-- Returns false when the building's roof and doors haven't reached this client yet.
local function decorate(building: Instance): boolean
	if not building:IsA("Model") or building:GetAttribute("Kind") ~= "Building" or building:FindFirstChild("Holiday") then
		return true
	end
	local folder = Instance.new("Folder")
	folder.Name = "Holiday"
	local doors: { Model } = {}
	for _, d in building:GetDescendants() do
		if d:IsA("Model") and d.Name == "Door" then
			table.insert(doors, d)
		elseif d:IsA("BasePart") and d.Parent and d.Parent.Name ~= "Door" then
			local cf, size = d.CFrame, d.Size
			if (d.Name == "RidgeCap" or d.Name == "RidgeRoll" or d.Name == "HipRoll") and d.Shape == Enum.PartType.Cylinder then
				-- A rolled cap: along its X axis. The garland rides on whatever is on top of it (some
				-- roofs lay a thicker thatch roll over the cap).
				local top = size.Y / 2
				params.FilterDescendantsInstances = { building }
				local hit = workspace:Raycast(cf.Position + Vector3.yAxis * 6 * M, Vector3.yAxis * -8 * M, params)
				if hit and hit.Instance.Name ~= "Decor" then
					top = math.max(top, hit.Position.Y - cf.Position.Y)
				end
				local lift = Vector3.yAxis * (top + GARLAND * 0.2)
				garland(folder, cf:PointToWorldSpace(Vector3.new(-size.X / 2, 0, 0)) + lift, cf:PointToWorldSpace(Vector3.new(size.X / 2, 0, 0)) + lift, Vector3.yAxis)
			elseif d.Name == "RoofSlope" and d:IsA("Part") and d.Shape == Enum.PartType.Block then
				-- A flat slope: X down the slope, Y out of the roof, Z along the ridge. Its gable edges.
				for _, z in { -size.Z / 2, size.Z / 2 } do
					local a = cf:PointToWorldSpace(Vector3.new(-size.X / 2, size.Y / 2, z))
					local b = cf:PointToWorldSpace(Vector3.new(size.X / 2, size.Y / 2, z))
					garland(folder, a, b, cf.UpVector)
				end
			end
		end
	end
	-- One wreath for each door: on a pair of leaves, only on the leaf that opens to the right.
	for _, door in doors do
		local leaf = door:FindFirstChild("DoorLeaf")
		if leaf and leaf:IsA("BasePart") and (not door:GetAttribute("Pair") or door:GetAttribute("Side") == 1) then
			local holder = Instance.new("Folder")
			holder.Name = "Holiday"
			holder.Parent = door
			wreath(holder, door, leaf)
			folders[holder] = true
		end
	end
	if #folder:GetChildren() == 0 and #doors == 0 then
		folder:Destroy()
		return false
	end
	folder.Parent = building
	folders[folder] = true
	return true
end

-- A big building can arrive a few parts at a time: try again until its roof is here.
local function decorateSoon(building: Instance)
	task.spawn(function()
		local count = -1
		for _ = 1, 20 do
			task.wait(0.5)
			local now = #building:GetDescendants()
			if not building.Parent then
				return
			end
			if now == count and decorate(building) then -- no more parts arriving
				return
			end
			count = now
		end
	end)
end

local function season(): boolean
	local untilDate = MenuArt.DECOR_UNTIL
	if not untilDate then
		return false
	end
	local ends = DateTime.fromLocalTime(untilDate.year, untilDate.month, untilDate.day, 0, 0, 0)
	return DateTime.now().UnixTimestamp < ends.UnixTimestamp
end

function DecorController.start()
	if not season() then
		return
	end
	local buildings = workspace:WaitForChild("Colony"):WaitForChild("Buildings")
	local watch = buildings.ChildAdded:Connect(decorateSoon)
	for _, child in buildings:GetChildren() do
		decorateSoon(child)
	end
	-- The holidays end while someone is playing: take everything down.
	task.spawn(function()
		while season() do
			task.wait(60)
		end
		watch:Disconnect()
		for f in folders do
			f:Destroy()
		end
		table.clear(folders)
	end)
end

return DecorController
