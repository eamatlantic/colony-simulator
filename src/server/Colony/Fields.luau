--!strict
-- Crop fields: plot layout and how each plot looks. ColonyService owns the farmers and decides when
-- a plot is tilled, planted or harvested; this module keeps the plots and redraws the ones whose
-- look has changed (tilled soil is painted into the terrain, crops are native parts that grow).
-- Distances are metres unless named Studs. Fields are axis-aligned boxes; their rows run along the
-- longer side, which is the way the player dragged them out.

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colony = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Colony"))

local M = 4

export type Plot = {
	x: number, -- world centre, metres
	z: number,
	y: number, -- ground height, metres
	state: "Bare" | "Tilled" | "Planted",
	crop: string?,
	plantedAt: number, -- month the crop went in
	claimedBy: any?,
	model: Model?,
	shown: string, -- key of what is drawn now
}

export type Field = {
	crop: string,
	plots: { Plot },
	model: Model,
	plotsFolder: Folder,
	cx: number,
	cz: number,
	w: number,
	d: number,
	alongX: boolean, -- rows run along X (the field is wider than deep)
	clearing: { any }, -- Nodes.Node: trees and forage that must be gone before farming starts
	removed: boolean,
}

local Fields = {}

local GREEN = Color3.fromRGB(104, 132, 62)
local DEEP_GREEN = Color3.fromRGB(78, 104, 52)
local WHEAT = Color3.fromRGB(195, 173, 105)
local CABBAGE = Color3.fromRGB(150, 172, 98)
local STAKE = Color3.fromRGB(118, 92, 62)
local POD = Color3.fromRGB(132, 150, 84)

local function part(parent: Instance, name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, colour: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = colour
	p.Material = material
	p.Anchored, p.CanCollide, p.CanTouch, p.CastShadow = true, false, false, false
	p.CanQuery = false
	p.Parent = parent
	return p
end

-- 0 just planted, 1 ripe.
function Fields.growth(plot: Plot, month: number): number
	if plot.state ~= "Planted" or not plot.crop then
		return 0
	end
	return math.clamp((month - plot.plantedAt) / Colony.CROPS[plot.crop :: string].growMonths, 0, 1)
end

function Fields.ripe(plot: Plot, month: number): boolean
	return plot.state == "Planted" and Fields.growth(plot, month) >= 1
end

-- Tilled soil: the terrain under the plot turns to dark worked earth.
local function paint(plot: Plot)
	local c = Vector3.new(plot.x * M, plot.y * M, plot.z * M)
	local half = Vector3.new(Colony.FIELD.plotM * M / 2 - 0.5, 6, Colony.FIELD.plotM * M / 2 - 0.5)
	local region = Region3.new(c - half, c + half):ExpandToGrid(4)
	for _, from in { Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Ground } do
		workspace.Terrain:ReplaceMaterial(region, 4, from, Enum.Material.Mud)
	end
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local wheatMesh: MeshPart? = nil
local function wheatTemplate(): MeshPart?
	if wheatMesh == nil then
		local assets = ServerStorage:FindFirstChild("Assets")
		local meshes = assets and assets:FindFirstChild("Meshes")
		local m = meshes and meshes:FindFirstChild("WheatClump")
		if m and m:IsA("MeshPart") then
			wheatMesh = m
		end
	end
	return wheatMesh
end

-- Draws one plot's crop at growth g (0..1). The plot model's origin is its ground centre.
local function drawCrop(model: Model, origin: CFrame, crop: string, g: number, seed: number)
	local rng = Random.new(seed)
	local ripe = g >= 1
	if crop == "Wheat" then
		local template = wheatTemplate()
		local colour = if g < 0.6 then GREEN else GREEN:Lerp(WHEAT, (g - 0.6) / 0.4)
		local h = lerp(0.18, 1.1, g) * M -- studs
		for row = -1, 1, 2 do
			for i = -1, 1 do
				local at = origin * CFrame.new(row * 0.45 * M + (rng:NextNumber() - 0.5) * 0.4, 0, i * 0.62 * M + (rng:NextNumber() - 0.5) * 0.4)
				local spin = CFrame.Angles((rng:NextNumber() - 0.5) * 0.12, rng:NextNumber() * math.pi * 2, (rng:NextNumber() - 0.5) * 0.12)
				if template then
					local clump = template:Clone()
					clump.TextureID = ""
					clump.Material = Enum.Material.Fabric
					clump.Color = colour
					local s = h / template.Size.Y
					clump.Size = template.Size * Vector3.new(s * 0.85, s, s * 0.85)
					clump.Anchored, clump.CanCollide, clump.CanTouch, clump.CastShadow, clump.CanQuery = true, false, false, false, false
					clump.CFrame = at * spin * CFrame.new(0, clump.Size.Y / 2, 0)
					clump.Parent = model
				else
					part(model, "Wheat", Enum.PartType.Block, Vector3.new(0.5 * M, h, 0.5 * M), at * CFrame.new(0, h / 2, 0), colour, Enum.Material.Grass)
				end
			end
		end
	elseif crop == "Cabbage" then
		for ix = -1, 1, 2 do
			for iz = -1, 1, 2 do
				local at = origin * CFrame.new(ix * 0.5 * M, 0, iz * 0.5 * M) * CFrame.Angles(0, rng:NextNumber() * 6.28, 0)
				local d = lerp(0.12, 0.55, g) * M
				part(model, "Leaves", Enum.PartType.Ball, Vector3.new(d * 1.7, d * 0.45, d * 1.7), at * CFrame.new(0, d * 0.18, 0), DEEP_GREEN, Enum.Material.Grass)
				if g > 0.3 then
					local hd = d * lerp(0.5, 0.95, (g - 0.3) / 0.7)
					part(model, "Head", Enum.PartType.Ball, Vector3.new(hd, hd * 0.9, hd), at * CFrame.new(0, d * 0.25 + hd * 0.4, 0), if ripe then CABBAGE else GREEN, Enum.Material.SmoothPlastic)
				end
			end
		end
	elseif crop == "Beans" then
		for ix = -1, 1, 2 do
			for iz = -1, 1, 2 do
				local at = origin * CFrame.new(ix * 0.5 * M, 0, iz * 0.5 * M)
				local stakeH = 1.7 * M
				part(model, "Stake", Enum.PartType.Cylinder, Vector3.new(stakeH, 0.12 * M, 0.12 * M), at * CFrame.new(0, stakeH / 2, 0) * CFrame.Angles(0, 0, math.pi / 2), STAKE, Enum.Material.Wood)
				local vineH = lerp(0.15, 1.55, g) * M
				part(model, "Vine", Enum.PartType.Block, Vector3.new(0.34 * M, vineH, 0.34 * M), at * CFrame.new(0, vineH / 2, 0) * CFrame.Angles(0, rng:NextNumber() * 6.28, 0), if ripe then DEEP_GREEN else GREEN, Enum.Material.Grass)
				if ripe then
					for k = 1, 3 do
						part(model, "Pod", Enum.PartType.Cylinder, Vector3.new(0.28 * M, 0.06 * M, 0.06 * M),
							at * CFrame.Angles(0, k * 2.1, 0) * CFrame.new(0.2 * M, (0.5 + k * 0.3) * M, 0) * CFrame.Angles(0, 0, math.pi / 2), POD, Enum.Material.SmoothPlastic)
					end
				end
			end
		end
	end
end

local function key(plot: Plot, month: number): string
	if plot.state == "Planted" then
		return `{plot.crop}{math.floor(Fields.growth(plot, month) * 10)}`
	end
	return plot.state
end

-- Redraws the plots whose look has changed. Cheap to call often.
function Fields.refresh(field: Field, month: number)
	if field.removed then
		return
	end
	for i, plot in field.plots do
		local k = key(plot, month)
		if k == plot.shown then
			continue
		end
		if plot.state ~= "Bare" and plot.shown == "Bare" then
			paint(plot)
		end
		plot.shown = k
		if plot.model then
			plot.model:Destroy()
			plot.model = nil
		end
		local model = Instance.new("Model")
		model.Name = `Plot{i}`
		local origin = CFrame.new(plot.x * M, plot.y * M, plot.z * M) * (if field.alongX then CFrame.Angles(0, math.pi / 2, 0) else CFrame.identity)
		if plot.state == "Tilled" then
			-- Two furrows of turned earth.
			for row = -1, 1, 2 do
				part(model, "Furrow", Enum.PartType.Block, Vector3.new(0.4 * M, 0.6, 1.8 * M), origin * CFrame.new(row * 0.45 * M, -0.15, 0), Color3.fromRGB(74, 56, 40), Enum.Material.Mud)
			end
		elseif plot.state == "Planted" and plot.crop then
			drawCrop(model, origin, plot.crop :: string, math.floor(Fields.growth(plot, month) * 10) / 10, i * 7919)
		end
		model.Parent = field.plotsFolder
		plot.model = model
	end
end

-- Lays out a new field centred on (cx, cz), w x d metres. heightAt gives ground height in metres.
function Fields.create(id: number, cx: number, cz: number, w: number, d: number, heightAt: (number, number) -> number): Field
	local f = Colony.FIELD
	local model = Instance.new("Model")
	-- An invisible slab over the field so it can be clicked like a building.
	local y = heightAt(cx, cz)
	local hit = Instance.new("Part")
	hit.Name = "FieldArea"
	hit.Anchored, hit.CanCollide, hit.CanTouch, hit.CastShadow = true, false, false, false
	hit.Transparency = 1
	hit.Size = Vector3.new(w * M, 1, d * M)
	hit.CFrame = CFrame.new(cx * M, y * M + 0.6, cz * M)
	hit.Parent = model
	model.PrimaryPart = hit
	-- Corner stakes mark the field's edge.
	for _, c in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		local px, pz = cx + c[1] * (w / 2), cz + c[2] * (d / 2)
		local py = heightAt(px, pz)
		part(model, "Stake", Enum.PartType.Block, Vector3.new(0.5, 3, 0.5), CFrame.new(px * M, py * M + 1.2, pz * M), STAKE, Enum.Material.Wood)
	end
	-- A rope between the stakes, so the field can be seen before it is tilled.
	for i = 0, 3 do
		local function corner(k: number): Vector3
			local c = ({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } })[k % 4 + 1]
			local px, pz = cx + c[1] * (w / 2), cz + c[2] * (d / 2)
			return Vector3.new(px * M, heightAt(px, pz) * M + 2.2, pz * M)
		end
		local a, b = corner(i), corner(i + 1)
		part(model, "Rope", Enum.PartType.Block, Vector3.new(0.25, 0.25, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), Color3.fromRGB(196, 178, 134), Enum.Material.Fabric)
	end
	local plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "Plots"
	plotsFolder.Parent = model
	local plots: { Plot } = {}
	for ix = 0, w / f.plotM - 1 do
		for iz = 0, d / f.plotM - 1 do
			local px = cx - w / 2 + (ix + 0.5) * f.plotM
			local pz = cz - d / 2 + (iz + 0.5) * f.plotM
			table.insert(plots, {
				x = px,
				z = pz,
				y = heightAt(px, pz),
				state = "Bare",
				crop = nil,
				plantedAt = 0,
				claimedBy = nil,
				model = nil,
				shown = "Bare",
			})
		end
	end
	model.Name = `CropField_{id}`
	return {
		crop = "Wheat",
		plots = plots,
		model = model,
		plotsFolder = plotsFolder,
		cx = cx,
		cz = cz,
		w = w,
		d = d,
		alongX = w > d,
		clearing = {},
		removed = false,
	}
end

-- Takes a field off the map: frees its plots, removes its model and turns the worked soil back to
-- grass so the land is as it was. Callers handle the field's workers and its clearing orders.
function Fields.remove(field: Field)
	field.removed = true
	for _, plot in field.plots do
		plot.claimedBy = nil
	end
	field.model:Destroy()
	local lo, hi = math.huge, -math.huge
	for _, plot in field.plots do
		lo, hi = math.min(lo, plot.y), math.max(hi, plot.y)
	end
	local a = Vector3.new((field.cx - field.w / 2) * M, (lo - 3) * M, (field.cz - field.d / 2) * M)
	local b = Vector3.new((field.cx + field.w / 2) * M, (hi + 3) * M, (field.cz + field.d / 2) * M)
	workspace.Terrain:ReplaceMaterial(Region3.new(a, b):ExpandToGrid(4), 4, Enum.Material.Mud, Enum.Material.Grass)
end

-- Nearest unclaimed plot that passes the test, from pos (metres).
function Fields.nearest(field: Field, pos: Vector3, test: (Plot) -> boolean): Plot?
	local best, bestD = nil, math.huge
	for _, plot in field.plots do
		if plot.claimedBy == nil and test(plot) then
			local dd = (Vector3.new(plot.x, 0, plot.z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude
			if dd < bestD then
				best, bestD = plot, dd
			end
		end
	end
	return best
end

-- Counts for the field's status line.
function Fields.counts(field: Field, month: number): (number, number, number, number)
	local bare, tilled, growing, ripe = 0, 0, 0, 0
	for _, plot in field.plots do
		if plot.state == "Bare" then
			bare += 1
		elseif plot.state == "Tilled" then
			tilled += 1
		elseif Fields.ripe(plot, month) then
			ripe += 1
		else
			growing += 1
		end
	end
	return bare, tilled, growing, ripe
end

-- The frost: every crop still in the ground dies. Returns how many plots were lost.
function Fields.frost(field: Field): number
	local lost = 0
	for _, plot in field.plots do
		if plot.state == "Planted" then
			plot.state = "Tilled"
			plot.crop = nil
			lost += 1
		end
	end
	return lost
end

return Fields
