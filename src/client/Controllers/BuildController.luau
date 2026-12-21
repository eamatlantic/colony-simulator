--!strict
-- The player's orders: the build bar at the bottom of the screen, the Gather and Unmark box tools,
-- building placement with a live preview, and the Details window for whatever is clicked
-- (villagers, homes, stores, workplaces and build sites). Workplaces show their work area and take
-- a worker count.
--
-- Placement: pick a building, move the mouse, R rotates 90°, click to place, hold Shift to place
-- several, a right-click (or X) cancels. The server checks the spot (ColonyService.placeSite) and explains refusals.
-- A building with a pier (Fisherman's Hut) slides to the nearest bank and turns its pier to the water by itself.
-- A mining hut slides up beside the deposit nearest the mouse, and the deposits it could work glow.
-- Crop fields are dragged out instead: press, drag to size (snapped to 2 m plots), release. The field
-- grows from where the drag started towards the mouse and its rows run along the longer side.
-- Roads are drawn: click where one begins, click where it ends, and the next piece starts there. V switches
-- to curves, which take a click for the bend in between. With "Snap to roads" on (N), a building held near
-- a road stands beside it with its door to it, and R turns it from there.
--
-- Touch: a tap stands for a click. A tool's preview sits where the last tap was (the middle of the
-- screen at first) and the map can be dragged under it; buttons above the build bar place, turn and put the
-- tool away. Box tools, fields and roads are dragged out with one finger while two move the map: a
-- road starts where the finger lands, follows it, and is laid where it lifts. With Shape: curved, the
-- road bends through the point of the finger's path furthest from the straight line.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme"))
local Widgets = require(UIFolder:WaitForChild("Widgets"))
local Hud = require(script.Parent:WaitForChild("HudController"))
local Camera = require(script.Parent:WaitForChild("CameraController"))
local Colony = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Colony"))
local Waterside = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Waterside"))
local RoadPath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoadPath"))
local MineSite = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MineSite"))

local C, F, S = Theme.Colour, Theme.Font, Theme.Size
local new, label = Widgets.new, Widgets.label
local M = 4

local BuildController = {}

local remote: RemoteEvent
local templates: Folder
local mode: string? = nil -- a GATHER_FILTERS key, "Unmark", or an asset id

-- Gather tools: mode id -> the resource filter the server marks with.
local GATHER_FILTERS: { [string]: string } = {
	GatherAll = "All",
	GatherTrees = "Tree",
	GatherStone = "Stone",
	GatherIron = "Iron",
	GatherForage = "Forage",
}

local function isBoxMode(m: string?): boolean
	return m ~= nil and (m == "Unmark" or GATHER_FILTERS[m] ~= nil)
end

local function isFieldMode(m: string?): boolean
	return m ~= nil and Colony.Buildings[m] ~= nil and Colony.Buildings[m].kind == "Field"
end
local function isRoadMode(m: string?): boolean
	return m ~= nil and Colony.ROADS[m] ~= nil
end
local buttons: { [string]: TextButton } = {}
local ghost: Model? = nil
local ghostOffset = CFrame.identity -- template pivot (collision hull centre) relative to its ground centre
local ghostHighlight: Highlight
local yaw = 0
local turn = 0 -- quarter turns from facing the road, while snapped to one
local snapToRoads, curved = true, false
local roadStart: Vector3?, roadBend: Vector3? = nil, nil -- of the road being drawn, metres
local roadLine: RoadPath.Line? = nil -- what a click would lay now; nil when it can't be laid
local roadHover: Vector3? = nil -- where the next click lands
local roadStrips: { Part } = {}
local roadToggles: { [string]: TextButton } = {}
local site = { x = 0, z = 0, yaw = 0 } -- where the preview stands, metres
local dragStart: Vector3? = nil
local dragBox: Part
local treeSpots: { { model: Model, kind: string, x: number, z: number } }? = nil -- gatherable things, listed afresh for each tool
local selected: Model? = nil
local selectHighlight: Highlight
local areaDisc: Part -- a selected workplace's work area
local pointer: Vector2? = nil -- on a touch screen, where the tool points (GUI space); the mouse otherwise

local function touching(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }

-- Ray under a point on the screen (GUI space, so ScreenPointToRay), or else under the mouse, or on a
-- touch screen under where the tool points.
local function mouseRay(params: RaycastParams, at: Vector2?): RaycastResult?
	local ray
	local point = at or (if touching() then pointer else nil)
	if point then
		ray = workspace.CurrentCamera:ScreenPointToRay(point.X, point.Y)
	else
		local pos = UserInputService:GetMouseLocation()
		ray = workspace.CurrentCamera:ViewportPointToRay(pos.X, pos.Y)
	end
	return workspace:Raycast(ray.Origin, ray.Direction * 3000, params)
end

local function costText(cost: { [string]: number }): string
	local parts = {}
	for _, res in Colony.RESOURCES do
		if cost[res] then
			table.insert(parts, `{cost[res]} {res}`)
		end
	end
	return table.concat(parts, ", ")
end

-- Brass ring showing how far a workplace's workers go. Drawn on top so hills and trees don't hide it.
local function setDiscRadius(disc: Part, radiusM: number)
	local ring = disc:FindFirstChild("Ring") :: CylinderHandleAdornment
	ring.Radius = radiusM * M
	ring.InnerRadius = radiusM * M - 1.2
end

local function makeDisc(radiusM: number): Part
	local disc = Instance.new("Part")
	disc.Name = "WorkArea"
	disc.Anchored, disc.CanCollide, disc.CanQuery, disc.CanTouch, disc.CastShadow = true, false, false, false, false
	disc.Transparency = 1
	disc.Size = Vector3.one
	local ring = Instance.new("CylinderHandleAdornment")
	ring.Name = "Ring"
	ring.Adornee = disc
	ring.AlwaysOnTop = true
	ring.ZIndex = 1
	ring.Height = 0.4
	ring.CFrame = CFrame.Angles(math.pi / 2, 0, 0) -- the adornment's axis runs along Z; stand it upright
	ring.Color3 = Color3.fromRGB(230, 190, 100)
	ring.Transparency = 0.25
	ring.Parent = disc
	setDiscRadius(disc, radiusM)
	return disc
end

local fieldLabel: TextLabel -- what a tool will do here, beside the mouse
local updateTouchBar = function() end -- the touch buttons for the tool in hand; set in start

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	ghostHighlight.Adornee = nil
end

local function setMode(m: string?)
	mode = m
	clearGhost()
	dragStart = nil
	dragBox.Parent = nil
	fieldLabel.Visible = false
	treeSpots = nil
	turn = 0
	roadStart, roadBend, roadLine, roadHover = nil, nil, nil, nil
	for _, p in roadStrips do
		p.Parent = nil
	end
	for id, b in buttons do
		b:SetAttribute("Selected", id == m)
	end
	Camera.oneFingerPans = not (isBoxMode(m) or isFieldMode(m) or isRoadMode(m))
	task.defer(updateTouchBar) -- once the preview exists
	if m and touching() then -- the preview starts in the middle of the screen
		local view = workspace.CurrentCamera.ViewportSize
		pointer = Vector2.new(view.X / 2, view.Y / 2 - GuiService:GetGuiInset().Y)
	end
	if m and Colony.Buildings[m] then
		local template = templates:FindFirstChild(m) :: Model?
		if template then
			local g = template:Clone()
			for _, p in g:GetDescendants() do
				if p:IsA("BasePart") then
					p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
					p.Transparency = if p.Name == "CollisionHull" then 1 else math.max(p.Transparency, 0.35)
				end
			end
			-- Footprint plate: green where the spot looks buildable, red where it does not.
			local def = Colony.Buildings[m]
			local plate = Instance.new("Part")
			plate.Name = "Footprint"
			plate.Anchored, plate.CanCollide, plate.CanQuery, plate.CanTouch, plate.CastShadow = true, false, false, false, false
			plate.Material = Enum.Material.Neon
			plate.Transparency = 0.55
			plate.Size = Vector3.new(def.widthM * M + 2, 0.4, def.depthM * M + 2)
			plate.CFrame = CFrame.new(0, 0.3, 0) -- the template is built with its ground centre at the origin
			if def.pierM then -- the pier's share of it is blue
				yaw = 0 -- it faces the water by itself, whichever way the last building was turned
				local land, pier = (def.depthM - def.pierM) * M, def.pierM * M
				local over = plate:Clone()
				over.Name = "PierFootprint"
				over.Size = Vector3.new(def.widthM * M + 2, 0.4, pier + 1)
				over.CFrame = CFrame.new(0, 0.3, (pier - def.depthM * M) / 2 - 0.5)
				over.Parent = g
				plate.Size = Vector3.new(def.widthM * M + 2, 0.4, land + 1)
				plate.CFrame = CFrame.new(0, 0.3, (def.depthM * M - land) / 2 + 0.5)
			end
			plate.Parent = g
			if (def.radiusM or 0) > 0 then
				local disc = makeDisc(def.radiusM :: number)
				disc.CFrame = CFrame.new(0, 0.5, 0)
				disc.Parent = g
			end
			g.Parent = workspace.CurrentCamera
			ghost = g
			ghostOffset = template:GetPivot()
			ghostHighlight.Adornee = g
		end
	end
end

-- Ground height above the water at a point in metres, as the player sees it: -1 where there is water.
local function shoreHeight(x: number, z: number): number
	local hit = workspace:Raycast(Vector3.new(x * M, 800, z * M), Vector3.new(0, -1600, 0), groundParams)
	return if not hit or hit.Material == Enum.Material.Water then -1 else hit.Position.Y / M
end

-- Every road on the map, finished or not.
type RoadShape = { points: RoadPath.Path, width: number }
local roadShapes: { [Instance]: RoadShape } = {}
local function roads(): { [Instance]: RoadShape }
	local colony = workspace:FindFirstChild("Colony")
	local folder = colony and colony:FindFirstChild("Roads")
	for model in roadShapes do
		if not model.Parent then
			roadShapes[model] = nil
		end
	end
	for _, model in if folder then folder:GetChildren() else {} do
		local line, def = model:GetAttribute("Line"), Colony.ROADS[model:GetAttribute("RoadKind") :: string]
		if not roadShapes[model] and line and def then
			roadShapes[model] = { points = RoadPath.points(RoadPath.read(line :: string)), width = def.widthM }
		end
	end
	return roadShapes
end

local function onRoad(x: number, z: number, halfW: number, halfD: number, facing: number): boolean
	for _, road in roads() do
		if RoadPath.hitsBox(road.points, road.width, x, z, halfW, halfD, facing) then
			return true
		end
	end
	return false
end

-- Stands a building beside the nearest road, if one is close to `p` (studs), on the side the mouse
-- is on. Returns its spot in metres and the way it faces.
local ROAD_REACH = 3 -- metres between the road and the building at which it lets go
local function besideRoad(template: Model, p: Vector3): (number?, number, number)
	local reach = {} -- how far it stands out in front, to its right as built (-X), behind and left
	for i, side in { "FrontM", "LeftM", "BackM", "RightM" } do
		reach[i] = (template:GetAttribute(side) :: number?) or 3
	end
	local out = reach[turn % 4 + 1]
	local x, z = p.X / M, p.Z / M
	local best: RoadShape?, at, dir, bestD = nil, Vector3.zero, Vector3.xAxis, math.huge
	for _, road in roads() do
		local q, d, along = RoadPath.nearest(road.points, x, z)
		if d - road.width / 2 < bestD then
			best, at, dir, bestD = road, q, along, d - road.width / 2
		end
	end
	if not best or bestD > out + ROAD_REACH then
		return nil, 0, 0
	end
	local side = Vector3.new(dir.Z, 0, -dir.X)
	if side:Dot(Vector3.new(x, 0, z) - at) < 0 then
		side = -side
	end
	local facing = (math.atan2(-side.X, -side.Z) + turn * math.pi / 2) % (2 * math.pi)
	local gap = best.width / 2 + out + 0.7 -- room for the eaves
	-- On the inside of a bend its corners would reach the road, so it stands further back.
	local halfW, halfD = (reach[2] + reach[4]) / 2, (reach[1] + reach[3]) / 2
	for back = 0, 4, 0.4 do
		local spot = at + side * (gap + back)
		local mid = (CFrame.new(spot) * CFrame.Angles(0, facing, 0)):PointToWorldSpace(Vector3.new((reach[4] - reach[2]) / 2, 0, (reach[1] - reach[3]) / 2))
		if not RoadPath.hitsBox(best.points, best.width, mid.X, mid.Z, halfW, halfD, facing) then
			return spot.X, spot.Z, facing
		end
	end
	return nil, 0, 0
end

-- Rough client check for the preview colour; the server has the final say.
local function spotLooksValid(centre: Vector3, def: Colony.BuildingDef): boolean
	local cf = CFrame.new(centre) * CFrame.Angles(0, site.yaw, 0)
	local hw, hd = def.widthM / 2 * M, def.depthM / 2 * M
	if onRoad(site.x, site.z, def.widthM / 2 + 0.1, def.depthM / 2 + 0.1, site.yaw) then
		return false
	end
	local lo, hi = math.huge, -math.huge
	for _, off in { Vector3.zero, Vector3.new(-hw, 0, -hd), Vector3.new(hw, 0, -hd), Vector3.new(hw, 0, hd), Vector3.new(-hw, 0, hd) } do
		local p = cf:PointToWorldSpace(off)
		local hit = workspace:Raycast(Vector3.new(p.X, 800, p.Z), Vector3.new(0, -1600, 0), groundParams)
		if not hit or hit.Material == Enum.Material.Water then
			return false
		end
		lo, hi = math.min(lo, hit.Position.Y), math.max(hi, hit.Position.Y)
	end
	return hi - lo <= 2.2 * M
end

local function snapped(p: Vector3): Vector3
	if Players.LocalPlayer:GetAttribute("GridSnap") then
		return Vector3.new(math.round(p.X / M) * M, p.Y, math.round(p.Z / M) * M)
	end
	return p
end

----------------------------------------------------------------------------------------------------
-- Details window

local details: Frame
local detailTitle: TextLabel
local detailLines: TextLabel
local detailWarn: TextLabel -- what is wrong in a home, in red
local residentList: Frame
type ResidentRow = { button: TextButton, name: TextLabel, about: TextLabel, model: Model? }
local residentRows: { ResidentRow } = {}
local detailBar: Frame
local setDetailBar: (number) -> ()
local detailButton: TextButton
local demolishButton: TextButton -- finished buildings: ask for it to be taken down, or call that off
local workerRow: Frame
local workerCount: TextLabel
local cropRow: Frame
local cropButtons: { [string]: TextButton } = {}
local toolRow: Frame -- a smithy's tool menu
local toolHeader: TextButton
local toolList: Frame
local toolButtons: { [string]: { button: TextButton, labels: { TextLabel } } } = {}

local function showDetails(model: Model?)
	if model ~= selected then
		toolList.Visible = false
	end
	selected = model
	selectHighlight.Adornee = model
	details.Visible = model ~= nil
	local radius = if model then model:GetAttribute("RadiusM") :: number? else nil
	if model and radius and radius > 0 and model:GetAttribute("Kind") == "Building" then
		local pivot = model:GetPivot().Position
		setDiscRadius(areaDisc, radius)
		areaDisc.CFrame = CFrame.new(pivot.X, pivot.Y - 1, pivot.Z)
		areaDisc.Parent = workspace.CurrentCamera
	else
		areaDisc.Parent = nil
	end
end

local function unlockedCrops(): { [string]: boolean }
	local set = {}
	local st = ReplicatedStorage:FindFirstChild("ColonyState")
	local text = if st then (st:GetAttribute("UnlockedCrops") :: string?) or "" else ""
	for _, name in string.split(text, ",") do
		set[name] = true
	end
	return set
end

-- Everyone living in the house with this building id, eldest first.
local function residentsOf(id: number): { Model }
	local list = {}
	local colony = workspace:FindFirstChild("Colony")
	local folder = colony and colony:FindFirstChild("Villagers")
	for _, v in if folder then folder:GetChildren() else {} do
		if v:GetAttribute("HomeId") == id then
			table.insert(list, v :: Model)
		end
	end
	table.sort(list, function(a, b)
		local x, y = (a:GetAttribute("Age") :: number?) or 0, (b:GetAttribute("Age") :: number?) or 0
		return if x ~= y then x > y else a.Name < b.Name
	end)
	return list
end

local function homeOf(villager: Model): Model?
	local id = villager:GetAttribute("HomeId")
	local colony = workspace:FindFirstChild("Colony")
	local folder = colony and colony:FindFirstChild("Buildings")
	for _, b in if id and folder then folder:GetChildren() else {} do
		if b:GetAttribute("BuildingId") == id then
			return b :: Model
		end
	end
	return nil
end

-- A house: who lives there and what they do, and whether they are fed and warm.
local function describeHouse(model: Model, lines: { string }, warnings: { string })
	local people = residentsOf(model:GetAttribute("BuildingId") :: number)
	local beds = (model:GetAttribute("Beds") :: number?) or 0
	if #people == 0 then
		table.insert(lines, `Empty, with {beds} beds. A homeless family or a new couple will move in.`)
		return
	end
	local need, unclothed = 0, 0
	for i, v in people do
		local role = (v:GetAttribute("Role") :: string?) or "Labourer"
		need += if role == "Child" then Colony.FOOD_PER_CHILD_MONTH else Colony.FOOD_PER_ADULT_MONTH
		unclothed += if v:GetAttribute("ClothesMonths") == 0 then 1 else 0
		local row = residentRows[i]
		if row then
			row.model = v
			row.name.Text = string.split(v.Name, " ")[1]
			row.about.Text = `{role}, {v:GetAttribute("Age") or 0}`
		end
	end
	for i, row in residentRows do
		row.button.Visible = i <= #people
	end
	residentList.Visible = true
	local firewood = (model:GetAttribute("HomeFirewood") :: number?) or 0
	local burn = Colony.FIREWOOD_PER_HOUSE_WINTER_MONTH + (if unclothed > 0 then Colony.GEAR.noClothesFirewood else 0)
	local state = ReplicatedStorage:FindFirstChild("ColonyState")
	local month = if state then (state:GetAttribute("Month") :: number?) or 0 else 0
	table.insert(lines, `{model:GetAttribute("Status")}. {#people} of {beds} beds taken.`)
	table.insert(lines, `Food: {model:GetAttribute("Pantry") or 0} at home, {need} eaten a month`)
	table.insert(lines, `Firewood: {firewood} at home, {burn} a winter month`)
	if model:GetAttribute("Cold") then
		table.insert(warnings, "Freezing: no firewood at home or in storage.")
	elseif Colony.season(month) == "Winter" then
		table.insert(lines, "Warmth: warm")
	else
		table.insert(lines, `Warmth: {if firewood >= burn * 3 then "ready for winter" else `{burn * 3 - firewood} more firewood lasts the winter`}`)
	end
	if model:GetAttribute("Hungry") then
		table.insert(warnings, "Starving: no food at home or in storage.")
	end
	if unclothed > 0 then
		table.insert(warnings, `{unclothed} without warm clothes.`)
	end
end

local function refreshDetails()
	local model = selected
	if not model then
		return
	end
	if not model.Parent then
		showDetails(nil)
		return
	end
	local kind = model:GetAttribute("Kind")
	local lines: { string } = {}
	local warnings: { string } = {}
	residentList.Visible = false
	detailBar.Visible = false
	detailButton.Visible = false
	demolishButton.Visible = false
	workerRow.Visible = false
	cropRow.Visible = false
	toolRow.Visible = false
	if kind == "Villager" then
		detailTitle.Text = (model:GetAttribute("VillagerName") :: string?) or "Villager"
		local spouse = model:GetAttribute("Spouse")
		table.insert(lines, `Age: {model:GetAttribute("Age") or 0}{if model:GetAttribute("Elder") then ", elder" else ""}{if spouse then `. Married to {spouse}` else ""}`)
		table.insert(lines, `Job: {model:GetAttribute("Role") or "Labourer"}`)
		table.insert(lines, `Doing: {model:GetAttribute("Task") or "Idle"}`)
		local carry = model:GetAttribute("Carry")
		table.insert(lines, `Carrying: {if carry then carry else "nothing"}`)
		local function gear(name: string, without: string): string
			local left = (model:GetAttribute(name) :: number?) or 0
			return if left <= 0 then without else `lasts {left} more {if left == 1 then "month" else "months"}`
		end
		if model:GetAttribute("Role") ~= "Child" then
			local tool = Colony.TOOLS[(model:GetAttribute("ToolKind") :: string?) or Colony.DEFAULT_TOOL]
			table.insert(lines, if (model:GetAttribute("ToolMonths") or 0) == 0 then "Tool: none, works slowly" else `{tool.name}: {gear("ToolMonths", "")}`)
		end
		table.insert(lines, `Clothes: {gear("ClothesMonths", "worn out, cold in winter")}`)
		if homeOf(model) then
			detailButton.Visible = true
			detailButton.Text = "Show home"
		else
			table.insert(warnings, "Has no home.")
		end
	elseif kind == "Road" then
		detailTitle.Text = (model:GetAttribute("Title") :: string?) or "Road"
		table.insert(lines, (model:GetAttribute("Status") :: string?) or "")
		detailButton.Visible = true
		detailButton.Text = "Remove road"
		if not model:GetAttribute("Complete") then
			detailTitle.Text ..= " (site)"
			detailBar.Visible = true
			setDetailBar((model:GetAttribute("Laid") :: number?) or 0)
			detailButton.Text = "Cancel road"
		end
	elseif kind == "Building" or kind == "Site" then
		local title = (model:GetAttribute("Title") :: string?) or "Building"
		detailTitle.Text = if kind == "Site" then title .. " (site)" else title
		if kind == "Building" and model:GetAttribute("Category") == "House" then
			describeHouse(model, lines, warnings)
		else
			table.insert(lines, (model:GetAttribute("Status") :: string?) or "")
		end
		if kind == "Site" then
			detailBar.Visible = true
			setDetailBar((model:GetAttribute("Progress") :: number?) or 0)
			detailButton.Visible = true
			detailButton.Text = "Cancel site"
		elseif model:GetAttribute("Category") == "Storage" then
			detailButton.Visible = true
			detailButton.Text = "Open stores"
		elseif model:GetAttribute("WorkedOut") then
			detailButton.Visible = true
			detailButton.Text = "Take down hut"
		elseif model:GetAttribute("Category") == "Work" or model:GetAttribute("Category") == "Field" then
			local making = model:GetAttribute("ToolKind")
			if making then
				toolRow.Visible = true
				toolHeader.Text = `Tool menu: {Colony.TOOLS[making :: string].from:lower()}  {if toolList.Visible then "-" else "+"}`
				for id, b in toolButtons do
					b.button:SetAttribute("Selected", id == making)
					for _, l in b.labels do
						l.TextColor3 = if id == making then C.Frame else C.TextOnFrame
					end
				end
			end
			workerRow.Visible = true
			workerCount.Text = `Workers: {model:GetAttribute("Workers") or 0} working, {model:GetAttribute("WorkersWanted") or 0} wanted (most {model:GetAttribute("WorkersMax") or 0})`
		end
		if kind == "Building" and model:GetAttribute("Category") ~= "Field" and not model:GetAttribute("WorkedOut") then
			local down = model:GetAttribute("Demolish") :: number?
			demolishButton.Visible = true
			demolishButton.Text = if down then "Stop demolishing" else "Demolish"
			if down then
				table.insert(warnings, "Being taken down by builders and labourers. Half its materials come back.")
				detailBar.Visible = true
				setDetailBar(down)
			end
		end
		if model:GetAttribute("Category") == "Field" then
			table.insert(lines, `Size: {model:GetAttribute("SizeText") or ""}`)
			table.insert(lines, `Plots: {model:GetAttribute("Plots") or ""}`)
			cropRow.Visible = true
			local crop = model:GetAttribute("Crop")
			local have = unlockedCrops()
			for id, b in cropButtons do
				b:SetAttribute("Selected", id == crop)
				b.TextTransparency = if have[id] then 0 else 0.6 -- no seed yet
			end
			detailButton.Visible = true
			detailButton.Text = "Remove field"
		end
	end
	detailLines.Text = table.concat(lines, "\n")
	detailWarn.Text = table.concat(warnings, "\n")
	detailWarn.Visible = #warnings > 0
end

-- Selects a villager or building from a window and brings it into view.
local function goTo(model: Model?)
	if model and model.Parent then
		showDetails(model)
		refreshDetails()
		Camera.lookAt(model:GetPivot().Position)
	end
end

local function buildDetails(root: Frame)
	local window, body = Widgets.window("Details", 300, root)
	window.AnchorPoint = Vector2.new(0, 1)
	window.Position = UDim2.new(0, 12, 1, -100)
	window.Visible = false
	details = window
	detailTitle = label({ FontFace = F.Heading, TextSize = S.Heading, LayoutOrder = 1, Parent = body })
	detailLines = label({ TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 2, Parent = body })
	detailWarn = label({ FontFace = F.Heading, TextColor3 = C.Warn, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 3, Visible = false, Parent = body })
	-- A home's people. Click one to go to them.
	residentList = new("Frame", { Name = "Residents", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Visible = false, Parent = body }, {
		new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local most = 0
	for _, def in Colony.Buildings do
		most = math.max(most, def.residents or 0)
	end
	for i = 1, most do
		local row: ResidentRow
		local button = Widgets.button({ Text = "", Size = UDim2.new(1, 0, 0, 26), LayoutOrder = i, Parent = residentList }, function()
			goTo(row.model)
		end)
		row = {
			button = button,
			name = label({ FontFace = F.Heading, TextColor3 = C.TextOnFrame, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Parent = button }),
			about = label({ TextColor3 = C.TextOnFrame, TextSize = S.Small, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Parent = button }),
			model = nil,
		}
		residentRows[i] = row
	end
	local bar, set = Widgets.bar({ LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 10) })
	bar.Parent = body
	detailBar, setDetailBar = bar, set
	detailButton = Widgets.button({ Text = "", Size = UDim2.fromOffset(130, 28), LayoutOrder = 4, Parent = body }, function()
		local model = selected
		if not model then
			return
		end
		if model:GetAttribute("Kind") == "Villager" then
			goTo(homeOf(model))
		elseif model:GetAttribute("Kind") == "Road" then
			remote:FireServer("RemoveRoad", model:GetAttribute("BuildingId"))
			showDetails(nil)
		elseif model:GetAttribute("Kind") == "Site" then
			remote:FireServer("Cancel", model:GetAttribute("BuildingId"))
			showDetails(nil)
		elseif model:GetAttribute("Category") == "Field" then
			remote:FireServer("RemoveField", model:GetAttribute("BuildingId"))
			showDetails(nil)
		elseif model:GetAttribute("WorkedOut") then
			remote:FireServer("ClearMine", model:GetAttribute("BuildingId"))
			showDetails(nil)
		else
			Hud.toggle("Stores", true)
		end
	end)
	demolishButton = Widgets.button({ Name = "Demolish", Text = "Demolish", Size = UDim2.fromOffset(150, 28), LayoutOrder = 4, Parent = body }, function()
		local model = selected
		if model and model:GetAttribute("Kind") == "Building" then
			remote:FireServer("Demolish", model:GetAttribute("BuildingId"))
		end
	end)
	-- Workplaces: ask for more or fewer workers. They come from the labourers.
	workerRow = new("Frame", { Name = "Workers", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 5, Visible = false, Parent = body }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	workerCount = label({ TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 1, Parent = workerRow })
	local buttonsRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 2, Parent = workerRow }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local function change(d: number)
		local model = selected
		if model and (model:GetAttribute("Category") == "Work" or model:GetAttribute("Category") == "Field") then
			local want = ((model:GetAttribute("WorkersWanted") :: number?) or 0) + d
			remote:FireServer("Workers", model:GetAttribute("BuildingId"), want)
		end
	end
	-- Crop fields: which crop the farmers plant next. Plots already growing keep theirs.
	cropRow = new("Frame", { Name = "Crops", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 6, Visible = false, Parent = body }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	label({ Text = "Crop to plant", TextColor3 = C.InkMuted, TextSize = S.Small, LayoutOrder = 1, Parent = cropRow })
	local cropButtonsRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 2, Parent = cropRow }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	for i, id in Colony.CROP_ORDER do
		local crop = Colony.CROPS[id]
		local b = Widgets.button({ Text = crop.name, Size = UDim2.fromOffset(84, 28), LayoutOrder = i, Parent = cropButtonsRow }, function()
			local model = selected
			if model and model:GetAttribute("Category") == "Field" then
				remote:FireServer("Crop", model:GetAttribute("BuildingId"), id)
			end
		end)
		cropButtons[id] = b;
		(Hud.tooltip :: (GuiObject, string) -> ())(b, `{crop.name}: ripens {crop.growMonths} months after planting. {crop.blurb} Greyed out until the settlement has its seed (starting seed or trade).`)
	end
	-- Smithies: what the blacksmith makes tools from. Folded away until its button is pressed.
	toolRow = new("Frame", { Name = "Tools", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4, Visible = false, Parent = body }, {
		new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	toolList = new("Frame", { Name = "Kinds", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Visible = false, Parent = toolRow }, {
		new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	toolHeader = Widgets.button({ Name = "ToolMenu", Text = "", Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1, Parent = toolRow }, function()
		toolList.Visible = not toolList.Visible
		refreshDetails()
	end)
	for i, id in Colony.TOOL_ORDER do
		local def = Colony.TOOLS[id]
		local b = Widgets.button({ Name = id, Text = "", Size = UDim2.new(1, 0, 0, 46), LayoutOrder = i, Parent = toolList }, function()
			local model = selected
			if model and not def.needs then
				remote:FireServer("ToolKind", model:GetAttribute("BuildingId"), id)
			end
		end)
		local fade = if def.needs then 0.45 else 0
		toolButtons[id] = {
			button = b,
			labels = {
				label({ Text = def.from, FontFace = F.Heading, TextColor3 = C.TextOnFrame, TextTransparency = fade, Position = UDim2.fromOffset(10, 4), Parent = b }),
				label({ Text = if def.needs then `Needs the {def.needs}, in a future update.` else def.blurb, TextSize = S.Small, TextColor3 = C.TextOnFrame, TextTransparency = fade, Position = UDim2.fromOffset(10, 24), Parent = b }),
			},
		}
		local parts = {}
		for _, input in def.recipe.inputs do
			table.insert(parts, `{input[2]} {if input[1] == "Iron" then "iron ore" elseif input[1] == "IronIngots" then "iron ingots" else input[1]:lower()}`)
		end
		(Hud.tooltip :: (GuiObject, string) -> ())(b, `{def.name}: {table.concat(parts, " and ")} make {def.recipe.amount} tools. {def.blurb}{if def.needs then ` Locked until the {def.needs} arrives.` else ""}`)
	end
	local fewer = Widgets.button({ Text = "Fewer", Size = UDim2.fromOffset(80, 28), LayoutOrder = 1, Parent = buttonsRow }, function()
		change(-1)
	end)
	local more = Widgets.button({ Text = "More", Size = UDim2.fromOffset(80, 28), LayoutOrder = 2, Parent = buttonsRow }, function()
		change(1)
	end)
	local tooltip = Hud.tooltip :: (GuiObject, string) -> ()
	tooltip(fewer, "Send a worker back to labouring")
	tooltip(more, "Take a labourer on here")
	window:GetPropertyChangedSignal("Visible"):Connect(function()
		if not window.Visible then
			selected = nil
			selectHighlight.Adornee = nil
			areaDisc.Parent = nil
		end
	end)
end

----------------------------------------------------------------------------------------------------
-- Build bar

local function setCurved(on: boolean)
	curved = on
	roadBend = nil
	local b = roadToggles.Shape
	b.Text = if on then "Shape\nCurved" else "Shape\nStraight"
	b:SetAttribute("Selected", on)
end

local function setSnap(on: boolean)
	snapToRoads = on
	local b = roadToggles.Snap
	b.Text = if on then "Snap to\nroads: on" else "Snap to\nroads: off"
	b:SetAttribute("Selected", on)
end

local function buildBar(root: Frame)
	local tooltip = Hud.tooltip :: (GuiObject, string) -> ()
	local bar = Widgets.walnutPanel({
		Name = "BuildBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 62),
		Parent = root,
	})
	new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = bar })
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = bar })

	-- Two top-level sections fold away behind their header buttons: Gather, and Build. Build opens
	-- into its categories (Housing, Storage, Food, Resources: Colony.BUILD_CATEGORIES), and each
	-- category opens into its buildings, one category at a time so the bar stays short.
	type Section = { open: boolean, header: TextButton, members: { GuiObject }, parent: string? }
	local sections: { [string]: Section } = {}
	local categoryNames: { string } = {}
	local current: string = "Gather"
	local function shown(name: string): boolean
		local sec = sections[name]
		return sec.parent == nil or (sections[sec.parent :: string].open and shown(sec.parent :: string))
	end
	-- The bar must fit the window. Gather and Build are only open together if there is room for both;
	-- `keep` is the one just used. If one alone is still too wide, the bar shrinks.
	local barScale = new("UIScale", { Parent = bar })
	local rootScale = root:FindFirstChildOfClass("UIScale") :: UIScale
	local function width(): number
		local w = 12
		for _, c in bar:GetChildren() do
			if c:IsA("GuiObject") and c.Visible then
				w += c.Size.X.Offset + 8
			end
		end
		return w
	end
	local layout: (string?) -> ()
	function layout(keep: string?)
		for name, sec in sections do
			local visible = shown(name)
			sec.header.Visible = visible
			sec.header.Text = if sec.open then `{name}  -` else `{name}  +` -- the title font has no arrow glyphs
			for _, m in sec.members do
				m.Visible = visible and sec.open
				if not m.Visible and mode == m.Name then
					setMode(nil)
				end
			end
		end
		local room = root.AbsoluteSize.X / rootScale.Scale - 24
		if width() > room and sections.Gather.open and sections.Build.open then
			sections[if keep == "Gather" then "Build" else "Gather"].open = false
			layout(keep)
			return
		end
		barScale.Scale = math.clamp(room / width(), 0.5, 1)
	end
	local function toggle(name: string)
		local sec = sections[name]
		sec.open = not sec.open
		if sec.open and sec.parent then
			for _, other in categoryNames do
				if other ~= name then
					sections[other].open = false
				end
			end
		end
		if sec.open and sec.parent and not sections[sec.parent :: string].open then
			sections[sec.parent :: string].open = true -- a category shortcut opens Build too
		end
		layout(name)
	end
	local function section(name: string, order: number, tip: string, parent: string?)
		local header = Widgets.button({ Name = name .. "Toggle", Text = name, FontFace = F.Title, TextSize = if parent then S.Body else S.Heading, Size = UDim2.fromOffset(if parent then 108 else 92, 46), LayoutOrder = order, Parent = bar }, function()
			toggle(name)
		end)
		tooltip(header, tip)
		sections[name] = { open = false, header = header, members = {}, parent = parent }
		current = name
	end
	local function toolButton(id: string, text: string, order: number, width: number, tip: string)
		local b = Widgets.button({ Name = id, Text = text, TextSize = S.Small, TextWrapped = true, Size = UDim2.fromOffset(width, 46), LayoutOrder = order, Parent = bar }, function()
			local road = Colony.ROADS[id]
			if not (road and road.needs) then
				setMode(if mode == id then nil else id)
			end
		end)
		buttons[id] = b
		tooltip(b, tip)
		table.insert(sections[current].members, b)
	end
	-- A button that switches something on and off instead of picking a tool.
	local function switch(id: string, order: number, width: number, tip: string, press: () -> ())
		local b = Widgets.button({ Name = id .. "Switch", Text = "", TextSize = S.Small, TextWrapped = true, Size = UDim2.fromOffset(width, 46), LayoutOrder = order, Parent = bar }, press)
		roadToggles[id] = b
		tooltip(b, tip)
		table.insert(sections[current].members, b)
	end
	section("Gather", 0, "Show or hide the gathering orders (G)")
	toolButton("GatherAll", "All", 1, 58, "Gather all: drag a box and labourers gather every tree, rock, iron and forage inside it.")
	toolButton("GatherTrees", "Trees", 2, 58, "Drag a box to fell only the trees inside it, for logs.")
	toolButton("GatherStone", "Stone", 3, 58, "Drag a box to quarry only the stone inside it.")
	toolButton("GatherIron", "Iron", 4, 58, "Drag a box to mine only the iron inside it.")
	toolButton("GatherForage", "Forage", 5, 62, "Drag a box to gather only berries and mushrooms inside it, for food.")
	toolButton("Unmark", "Unmark", 6, 66, "Drag a box to cancel gathering orders")
	Hud.divider(bar, 9, false)
	section("Build", 10, "Show or hide everything you can build: homes, stores, workplaces and roads (B)")
	switch("Snap", 11, 84, "Stand buildings beside a road with the door towards it, when you hold them near one (N)", function()
		setSnap(not snapToRoads)
	end)
	setSnap(true)
	local keys: { [Enum.KeyCode]: string } = { [Enum.KeyCode.G] = "Gather", [Enum.KeyCode.B] = "Build" }
	for c, cat in Colony.BUILD_CATEGORIES do
		local base = c * 20
		section(cat.name, base, cat.tip, "Build")
		table.insert(categoryNames, cat.name)
		keys[(Enum.KeyCode :: any)[cat.key]] = cat.name
		if cat.name == "Roads" then
			switch("Shape", base + 1, 84, "Draw roads straight, or curved with one more click for the bend (V)", function()
				setCurved(not curved)
			end)
			setCurved(false)
		end
		for i, id in cat.items do
			local road = Colony.ROADS[id]
			if road and road.needs then
				toolButton(id, `{road.name}\nSpring update`, base + 1 + i, 104, `{road.name}: {road.blurb} Arrives with the {road.needs} in the spring update.`)
				buttons[id].TextTransparency = 0.4
				continue
			elseif road then
				local per = {}
				for _, res in Colony.RESOURCES do
					if road.cost[res] then
						table.insert(per, `{road.cost[res]} {res}`)
					end
				end
				local cost = if #per > 0 then table.concat(per, ", ") .. " a metre" else "Free"
				toolButton(id, `{road.name}\n+{math.round((road.speed - 1) * 100)}% speed`, base + 1 + i, 104, `{road.name}: {road.blurb} People walk {math.round((road.speed - 1) * 100)}% faster on it. {cost}. Click where it begins, then where it ends. Right-click stops.`)
				continue
			end
			local def = Colony.Buildings[id]
			local tip = if def.kind == "Field"
				then `{def.name}: {def.blurb} Free to lay out. Press and drag on the ground, Shift to lay out several, right-click cancels.`
				elseif def.kind == "Work"
				then `{def.name}: {def.blurb} Takes up to {def.workers} {if def.workers == 1 then "worker" else "workers"}. Costs {costText(def.cost)}. R rotates, right-click cancels.`
				else `{def.name}: {def.blurb} Costs {costText(def.cost)}. R rotates, Shift places several, right-click cancels.`
			toolButton(id, `{def.name}\n{if def.kind == "Field" then "Drag to size" else costText(def.cost)}`, base + i, 112, tip)
		end
	end
	layout()
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		layout()
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not root.Visible then
			return
		end
		if input.KeyCode == Enum.KeyCode.V and isRoadMode(mode) then
			setCurved(not curved)
		elseif input.KeyCode == Enum.KeyCode.N then
			setSnap(not snapToRoads)
		end
		local name = keys[input.KeyCode]
		if name then
			toggle(name)
		end
	end)
end

----------------------------------------------------------------------------------------------------

-- Everything gatherable on the map: trees, deposits and forage (the server's Nodes tag them NodeKind).
local function spots(): { { model: Model, kind: string, x: number, z: number } }
	if treeSpots then
		return treeSpots
	end
	local list = {}
	local world, colony = workspace:FindFirstChild("World"), workspace:FindFirstChild("Colony")
	for _, root in { world and world:FindFirstChild("Trees"), world and world:FindFirstChild("Deposits"), colony and colony:FindFirstChild("Forage") } do
		for _, m in (root :: Instance):GetDescendants() do
			local kind = if m:IsA("Model") then m:GetAttribute("NodeKind") else nil
			if kind then
				local p = (m :: Model):GetPivot().Position
				table.insert(list, { model = m :: Model, kind = kind :: string, x = p.X / M, z = p.Z / M })
			end
		end
	end
	treeSpots = list
	return list
end

local function treesIn(cx: number, cz: number, w: number, d: number): number
	local n = 0
	for _, t in spots() do
		if t.kind == "Tree" and t.model.Parent and math.abs(t.x - cx) < w / 2 + 0.8 and math.abs(t.z - cz) < d / 2 + 0.8 then
			n += 1
		end
	end
	return n
end

-- The drag box is drawn on top of everything, so a forest does not hide it: a faint sheet with
-- bright edges.
local boxFill: BoxHandleAdornment
local boxEdges: { BoxHandleAdornment } = {}
local function showBox(cf: CFrame, w: number, d: number, colour: Color3)
	dragBox.Size = Vector3.new(w, 1, d)
	dragBox.CFrame = cf
	boxFill.Size = Vector3.new(w, 0.2, d)
	local t = 0.8
	for i, e in boxEdges do
		local side = if i % 2 == 0 then 1 else -1
		if i <= 2 then
			e.Size, e.CFrame = Vector3.new(w + t, t, t), CFrame.new(0, 0, side * d / 2)
		else
			e.Size, e.CFrame = Vector3.new(t, t, d + t), CFrame.new(side * w / 2, 0, 0)
		end
		e.Color3 = colour
	end
	boxFill.Color3 = colour
	dragBox.Parent = workspace
end

-- Crop field preview: the snapped field, green where it looks farmable, with its size, farmers and
-- how many trees must be cut first.
local function updateFieldBox(a: Vector3, b: Vector3)
	local cx, cz, w, d = Colony.fieldRect(a.X / M, a.Z / M, b.X / M, b.Z / M)
	local lo, hi, ok = math.huge, -math.huge, true
	for _, off in { { 0, 0 }, { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		local px, pz = (cx + off[1] * (w / 2 - 0.5)) * M, (cz + off[2] * (d / 2 - 0.5)) * M
		local hit = workspace:Raycast(Vector3.new(px, 800, pz), Vector3.new(0, -1600, 0), groundParams)
		if not hit or hit.Material == Enum.Material.Water then
			ok = false
		else
			lo, hi = math.min(lo, hit.Position.Y), math.max(hi, hit.Position.Y)
		end
	end
	ok = ok and hi - lo <= 4 * M
	local y = if lo < math.huge then (lo + hi) / 2 else a.Y
	showBox(CFrame.new(cx * M, y + 1, cz * M), w * M, d * M, if ok then Color3.fromRGB(120, 200, 110) else Color3.fromRGB(210, 80, 60))
	local plots = (w / Colony.FIELD.plotM) * (d / Colony.FIELD.plotM)
	local farmers = Colony.fieldFarmers(w, d)
	local trees = treesIn(cx, cz, w, d)
	fieldLabel.Text = `{w} x {d} m, {plots} plots, up to {farmers} {if farmers == 1 then "farmer" else "farmers"}`
		.. (if trees > 0 then `\nNeeds clearing: {trees} {if trees == 1 then "tree" else "trees"} to cut first` else "")
end

-- The gather box is square to the screen, not to the map, so it covers what the player drags over
-- however the camera is turned. This is the angle from the map's X axis to the screen's.
local function viewAngle(): number
	local right = workspace.CurrentCamera.CFrame.RightVector
	return math.atan2(right.Z, right.X)
end

local FILTER_KINDS: { [string]: { [string]: string } } = {
	Tree = { Tree = "tree" },
	Stone = { Stone = "stone deposit" },
	Iron = { Iron = "iron deposit" },
	Forage = { Berries = "berry or mushroom patch", Mushrooms = "berry or mushroom patch" },
	All = { Tree = "thing", Stone = "thing", Iron = "thing", Berries = "thing", Mushrooms = "thing" },
}

local function updateDragBox(a: Vector3, b: Vector3)
	local angle = viewAngle()
	local c, s = math.cos(angle), math.sin(angle)
	local dx, dz = b.X - a.X, b.Z - a.Z
	local w, d = math.abs(dx * c + dz * s), math.abs(-dx * s + dz * c)
	local mid = (a + b) / 2
	local unmark = mode == "Unmark"
	showBox(CFrame.new(mid + Vector3.yAxis * 2) * CFrame.Angles(0, -angle, 0), math.max(w, 1), math.max(d, 1), if unmark then Color3.fromRGB(190, 90, 70) else Color3.fromRGB(214, 170, 82))
	local kinds = FILTER_KINDS[if mode and GATHER_FILTERS[mode] then GATHER_FILTERS[mode] else "All"]
	local count, name = 0, "thing"
	for _, t in spots() do
		local kind = kinds[t.kind]
		if kind and t.model.Parent and not t.model:GetAttribute("Mined") and (t.model:FindFirstChild("MarkRing") ~= nil) == unmark then
			local x, z = t.x * M - mid.X, t.z * M - mid.Z
			if math.abs(x * c + z * s) <= w / 2 and math.abs(-x * s + z * c) <= d / 2 then
				count += 1
				name = kind
			end
		end
	end
	if unmark then
		fieldLabel.Text = `Cancel {count} {if count == 1 then "order" else "orders"}`
	elseif count == 0 then
		fieldLabel.Text = "Nothing new to mark here"
	else
		fieldLabel.Text = `Mark {count} {if count == 1 then name elseif name:sub(-5) == "patch" then name .. "es" else name .. "s"}{if name == "thing" then " to gather" else ""}`
	end
end

-- The deposits a mining hut could work.
local function depositsFor(def: Colony.BuildingDef): { { model: Model, kind: string, x: number, z: number } }
	local list = {}
	for _, t in spots() do
		if t.kind == def.mines and t.model.Parent and not t.model:GetAttribute("Mined") and not t.model:GetAttribute("Claimed") then
			table.insert(list, t)
		end
	end
	return list
end

-- Slides a mining hut up beside the deposit nearest the mouse (studs). Returns its spot in metres, or nil with no deposit close by.
local MINE_PULL = 14 -- metres
local function besideDeposit(def: Colony.BuildingDef, template: Model, p: Vector3): (number?, number)
	local best, bestD = nil, MINE_PULL
	for _, t in depositsFor(def) do
		local d = math.sqrt((t.x - p.X / M) ^ 2 + (t.z - p.Z / M) ^ 2)
		if d < bestD then
			best, bestD = t, d
		end
	end
	if not best then
		return nil, 0
	end
	local function reach(side: string): number
		return (template:GetAttribute(side) :: number?) or 3
	end
	local front, back, left, right = math.max(reach("FrontM"), def.depthM / 2 + 1.4), reach("BackM"), reach("LeftM"), reach("RightM")
	return MineSite.fit(best.x, best.z, p.X / M, p.Z / M, yaw, { x = (right - left) / 2, z = (front - back) / 2, halfW = (left + right) / 2, halfD = (front + back) / 2 }, Colony.MINE.clearM)
end

-- While a gather tool is out, marked things show a ring through the trees above them. While a mining
-- hut is being placed, the deposits nearest it that it could work glow through the trees (a scene
-- shows only so many highlights at once, hence the nearest few).
local markRings: { [Instance]: CylinderHandleAdornment } = {}
local mineGlow: { [Model]: Highlight } = {}
local MINE_GLOWS = 10
local function updateMineRings(def: Colony.BuildingDef?)
	local list = if def and def.mines then depositsFor(def) else {}
	table.sort(list, function(a, b)
		return (a.x - site.x) ^ 2 + (a.z - site.z) ^ 2 < (b.x - site.x) ^ 2 + (b.z - site.z) ^ 2
	end)
	local want: { [Model]: boolean } = {}
	for i = 1, math.min(#list, MINE_GLOWS) do
		local model = list[i].model
		want[model] = true
		if not mineGlow[model] then
			local h = Instance.new("Highlight")
			h.Adornee = model
			h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			h.FillColor = Color3.fromRGB(230, 190, 100)
			h.FillTransparency = 0.55
			h.OutlineColor = Color3.fromRGB(245, 215, 140)
			h.Parent = workspace.CurrentCamera
			mineGlow[model] = h
		end
	end
	for model, h in mineGlow do
		if not want[model] then
			h:Destroy()
			mineGlow[model] = nil
		end
	end
end
local function updateMarks(on: boolean)
	for ring, a in markRings do
		if not on or not ring:IsDescendantOf(workspace) then
			a:Destroy()
			markRings[ring] = nil
		end
	end
	if not on then
		return
	end
	for _, t in spots() do
		local ring = t.model:FindFirstChild("MarkRing")
		if ring and not markRings[ring] then
			local a = Instance.new("CylinderHandleAdornment")
			a.Adornee = ring :: BasePart
			a.AlwaysOnTop = true
			a.ZIndex = 1
			a.Radius, a.InnerRadius, a.Height = 4.4, 3.4, 0.3
			a.CFrame = CFrame.Angles(0, math.pi / 2, 0) -- the ring part's axis is X, the adornment's Z
			a.Color3 = Color3.fromRGB(230, 190, 100)
			a.Transparency = 0.2
			a.Parent = workspace.CurrentCamera
			markRings[ring] = a
		end
	end
end

-- What a workplace would have to work with at `p` (studs), shown over its preview.
local function reachText(def: Colony.BuildingDef, p: Vector3): string?
	local radius = def.radiusM or 0
	if def.trade == "Gatherer" then
		local count = 0
		for _, t in spots() do
			if t.kind == "Tree" and t.model.Parent and (t.x - p.X / M) ^ 2 + (t.z - p.Z / M) ^ 2 < radius * radius then
				count += 1
			end
		end
		return if count < 10 then `Only {count} trees in reach. Build it in the woods.` else `{count} trees in reach`
	end
	return nil
end

-- Drawing a road. Works out what the next click would do from the mouse on the ground (studs), and
-- shows it: the strip of road, green where it can be laid, with its length, cost and speed.
local ROCK_M = { Stone = 1.7, Iron = 1.7 }
local GOOD, BAD = Color3.fromRGB(120, 200, 110), Color3.fromRGB(210, 80, 60)

-- What stands in a road's way, as far as the player's side can tell.
local function roadBlocked(points: RoadPath.Path, width: number): string?
	local colony = workspace:FindFirstChild("Colony")
	local folder = colony and colony:FindFirstChild("Buildings")
	for _, b in if folder then folder:GetChildren() else {} do
		local foot = b:GetAttribute("Foot") :: string?
		if foot then
			local f = string.split(foot, ",")
			if RoadPath.hitsBox(points, width, tonumber(f[1]) :: number, tonumber(f[2]) :: number, tonumber(f[3]) :: number, tonumber(f[4]) :: number, tonumber(f[5]) :: number) then
				return `The {b:GetAttribute("Title") or "building"} is in the way.`
			end
		end
	end
	for _, t in spots() do
		local rock = (ROCK_M :: any)[t.kind]
		if rock and t.model.Parent then
			local _, off = RoadPath.nearest(points, t.x, t.z)
			if off < width / 2 + rock then
				return "A rock deposit is in the way."
			end
		end
	end
	return nil
end

-- A road's end takes hold of a road already there: its end if that is near, or else its middle line.
local function joinRoad(x: number, z: number): Vector3
	local best, bestD = Vector3.new(x, 0, z), 2.2
	for _, road in roads() do
		local q, d = RoadPath.nearest(road.points, x, z)
		if d < bestD then
			best, bestD = q, d
			for _, tip in { road.points[1], road.points[#road.points] } do
				if (tip - Vector3.new(x, 0, z)).Magnitude < 2.2 then
					best = tip
				end
			end
		end
	end
	return best
end

local function strip(i: number, from: Vector3, to: Vector3, width: number, colour: Color3)
	local p = roadStrips[i]
	if not p then
		p = Instance.new("Part")
		p.Name = "RoadPreview"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Transparency = 0.45
		roadStrips[i] = p
	end
	p.Size = Vector3.new(width * M, 0.3, (to - from).Magnitude + 0.2)
	p.CFrame = CFrame.lookAt((from + to) / 2, to) + Vector3.yAxis * 0.5
	p.Color = colour
	p.Parent = workspace.CurrentCamera
end

local function updateRoad(kind: string, mouse: Vector3)
	local def = Colony.ROADS[kind]
	local at = snapped(mouse)
	local hover = joinRoad(at.X / M, at.Z / M)
	roadHover, roadLine = hover, nil
	local start = roadStart
	local used = 0
	local text: string
	if not start then
		local here = shoreHeight(hover.X, hover.Z)
		local y = math.max(here, 0) * M
		used = 1
		strip(1, Vector3.new(hover.X * M, y, hover.Z * M - def.widthM * M / 2), Vector3.new(hover.X * M, y, hover.Z * M + def.widthM * M / 2), def.widthM, if here < 0 then BAD else GOOD)
		text = `Click where the road begins\nV: {if curved then "curved" else "straight"}`
	else
		local line: RoadPath.Line = { ax = start.X, az = start.Z, bx = hover.X, bz = hover.Z }
		local bend = roadBend
		if bend then
			line.cx, line.cz = bend.X, bend.Z
		elseif (hover - start).Magnitude > Colony.ROAD.maxM then -- as far that way as one piece goes
			hover = start + (hover - start).Unit * Colony.ROAD.maxM
			line.bx, line.bz = hover.X, hover.Z
			roadHover = hover
		end
		local points, length = RoadPath.points(line)
		local setting = curved and not bend -- the next click sets the bend
		local wrong = if setting then nil else RoadPath.check(shoreHeight, points, length, def.widthM) or roadBlocked(points, def.widthM)
		local colour = if wrong then BAD elseif setting then Color3.fromRGB(214, 170, 82) else GOOD
		local last: Vector3? = nil
		for _, p in points do
			local top = Vector3.new(p.X * M, math.max(shoreHeight(p.X, p.Z), 0) * M, p.Z * M)
			if last and (top - last).Magnitude > 0.05 then
				used += 1
				strip(used, last, top, if setting then 0.4 else def.widthM, colour)
			end
			last = top
		end
		if setting then
			text = "Click where the road bends\nThen click where it ends"
		else
			local cost = costText(Colony.roadCost(kind, length))
			text = `{math.round(length)} m{if cost ~= "" then `, {cost}` else ", free"}, walk {math.round((def.speed - 1) * 100)}% faster\n{wrong or "Click to place. Right-click stops."}`
			if not wrong then
				roadLine = line
			end
		end
	end
	for i = used + 1, #roadStrips do
		roadStrips[i].Parent = nil
	end
	if touching() then
		-- One drag per road: press where it begins, lift where it ends.
		text = text:gsub("Click to place%. Right%-click stops%.", "Lift to lay it."):gsub("Click where the road begins", "Press where the road begins"):gsub("V: ", "Shape: ")
	end
	fieldLabel.Text = text
	fieldLabel.Visible = true
end

local function clickRoad(kind: string)
	local hover = roadHover
	if not hover then
		return
	end
	local start = roadStart
	if not start then
		if shoreHeight(hover.X, hover.Z) > 0 then
			roadStart = hover
		end
	elseif curved and not roadBend then
		if (hover - start).Magnitude > 1 then
			roadBend = hover
		end
	elseif roadLine then
		local line = roadLine
		remote:FireServer("Road", kind, line.ax, line.az, line.bx, line.bz, line.cx, line.cz)
		roadStart, roadBend, roadLine = hover, nil, nil -- carry on from its end
	end
end

function BuildController.start()
	remote = ReplicatedStorage:WaitForChild("ColonyRemote") :: RemoteEvent
	templates = ReplicatedStorage:WaitForChild("BuildTemplates") :: Folder
	local root = Hud.root :: Frame

	ghostHighlight = Instance.new("Highlight")
	ghostHighlight.FillTransparency = 0.65
	ghostHighlight.OutlineTransparency = 0.2
	ghostHighlight.DepthMode = Enum.HighlightDepthMode.Occluded
	ghostHighlight.Parent = workspace.CurrentCamera
	selectHighlight = Instance.new("Highlight")
	selectHighlight.FillTransparency = 1
	selectHighlight.OutlineColor = Color3.fromRGB(230, 196, 120)
	selectHighlight.Parent = workspace.CurrentCamera
	areaDisc = makeDisc(30)
	dragBox = Instance.new("Part")
	dragBox.Anchored, dragBox.CanCollide, dragBox.CanQuery, dragBox.CanTouch, dragBox.CastShadow = true, false, false, false, false
	dragBox.Transparency = 1
	local function adorn(transparency: number): BoxHandleAdornment
		local a = Instance.new("BoxHandleAdornment")
		a.Adornee = dragBox
		a.AlwaysOnTop = true
		a.ZIndex = 1 -- without it trees still cover the box
		a.Transparency = transparency
		a.Parent = dragBox
		return a
	end
	boxFill = adorn(0.8)
	for i = 1, 4 do
		boxEdges[i] = adorn(0.15)
	end
	local tip = new("ScreenGui", { Name = "ToolLabel", ResetOnSpawn = false, DisplayOrder = 20, Parent = Players.LocalPlayer:WaitForChild("PlayerGui") })
	fieldLabel = label({ BackgroundColor3 = C.Frame, BackgroundTransparency = 0, TextColor3 = C.TextOnFrame, Text = "", Visible = false, Parent = tip })
	new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), Parent = fieldLabel })
	new("UICorner", { CornerRadius = UDim.new(0, S.Corner), Parent = fieldLabel })
	new("UIStroke", { Color = C.Brass, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = fieldLabel })

	buildDetails(root)
	buildBar(root)

	local colonyParams = RaycastParams.new()
	colonyParams.FilterType = Enum.RaycastFilterType.Include

	-- A click (or a tap) on the land with no tool: what is there?
	local function selectAt(at: Vector2)
		local colony = workspace:FindFirstChild("Colony")
		if not colony then
			return
		end
		colonyParams.FilterDescendantsInstances = { colony }
		local hit = mouseRay(colonyParams, at)
		local m: Instance? = hit and hit.Instance
		while m and m ~= colony do
			if m:IsA("Model") and m:GetAttribute("Kind") then
				break
			end
			m = m.Parent
		end
		if m and m ~= colony then
			showDetails(m :: Model)
			refreshDetails()
		else
			showDetails(nil)
		end
	end
	-- A box or field drag ends here.
	local function finishDrag(at: Vector2)
		local start = dragStart
		dragStart = nil
		dragBox.Parent = nil
		fieldLabel.Visible = false
		local hit = mouseRay(groundParams, at)
		if not (start and hit) then
			return
		end
		local a, b = start, hit.Position
		if isFieldMode(mode) then
			remote:FireServer("PlaceField", a.X / M, a.Z / M, b.X / M, b.Z / M)
			if not UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
				setMode(nil)
			end
		elseif isBoxMode(mode) then
			local filter = if mode then GATHER_FILTERS[mode] else nil
			remote:FireServer("Mark", a.X / M, a.Z / M, b.X / M, b.Z / M, filter ~= nil, filter or "All", viewAngle())
		end
	end
	local function placeHere()
		if mode and ghost then
			remote:FireServer("Place", mode, site.x, site.z, site.yaw)
			if not UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
				setMode(nil)
			end
		end
	end
	local function inputAt(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y)
	end

	local rightAt, rightTime = Vector2.zero, 0
	UserInputService.InputBegan:Connect(function(input, processed)
		-- Escape also opens Roblox's own menu, so the key the tips name is a right-click.
		if input.KeyCode == Enum.KeyCode.Escape or (input.KeyCode == Enum.KeyCode.X and not UserInputService:GetFocusedTextBox()) then
			setMode(nil)
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			rightAt, rightTime = UserInputService:GetMouseLocation(), os.clock()
			return
		end
		if processed or not root.Visible then
			return
		end
		if input.KeyCode == Enum.KeyCode.R then
			yaw += math.pi / 2
			turn += 1
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			if isBoxMode(mode) or isFieldMode(mode) then
				local hit = mouseRay(groundParams, inputAt(input))
				dragStart = hit and hit.Position
			elseif mode and isRoadMode(mode) then
				local hit = mouseRay(groundParams, inputAt(input))
				if hit then
					updateRoad(mode, hit.Position)
					clickRoad(mode)
				end
			elseif mode and ghost then
				placeHere()
			else
				selectAt(inputAt(input))
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		-- A right-click cancels the tool; a right-drag turns the camera and keeps it.
		if input.UserInputType == Enum.UserInputType.MouseButton2 and mode then
			if os.clock() - rightTime < 0.4 and (UserInputService:GetMouseLocation() - rightAt).Magnitude < 6 then
				if roadStart then -- the first one ends this road, the next puts the tool away
					roadStart, roadBend, roadLine = nil, nil, nil
				else
					setMode(nil)
				end
			end
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 and dragStart then
			finishDrag(inputAt(input))
		end
	end)

	-- Touch. A finger that lands on the interface is left to it. A short touch that hardly moves is a
	-- tap; one finger drags out a box tool's box; a second finger hands the gesture to the camera.
	type Finger = { from: Vector2, time: number, shared: boolean }
	local fingers: { [InputObject]: Finger } = {}
	local fingerCount = 0
	local boxFinger: InputObject? = nil
	local roadFinger: InputObject? = nil -- drawing a road
	local roadTrail: { Vector3 } = {} -- where that finger has been on the ground, metres
	-- Curved roads on touch: the bend is the point of the finger's path furthest from the straight
	-- line, or the middle of it (a straight road) when the path hardly strays.
	local function trailBend(to: Vector3)
		local start = roadStart
		if not (start and curved) then
			return
		end
		local chord = Vector3.new(to.X - start.X, 0, to.Z - start.Z)
		local best, bestD = (start + to) / 2, 1.5
		if chord.Magnitude > 0.5 then
			local n = chord.Unit
			for _, p in roadTrail do
				local rel = Vector3.new(p.X - start.X, 0, p.Z - start.Z)
				local d = (rel - n * rel:Dot(n)).Magnitude
				if d > bestD then
					best, bestD = p, d
				end
			end
		end
		roadBend = Vector3.new(best.X, 0, best.Z)
	end
	local function followRoad(at: Vector2)
		pointer = at
		local hit = mouseRay(groundParams, at)
		local kind = mode
		if hit and kind and isRoadMode(kind) then
			table.insert(roadTrail, Vector3.new(hit.Position.X / M, 0, hit.Position.Z / M))
			trailBend(Vector3.new(hit.Position.X / M, 0, hit.Position.Z / M))
			updateRoad(kind, hit.Position)
		end
	end
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType ~= Enum.UserInputType.Touch or processed or not root.Visible then
			return
		end
		fingerCount += 1
		for _, f in fingers do
			f.shared = true
		end
		fingers[input] = { from = inputAt(input), time = os.clock(), shared = fingerCount > 1 }
		if fingerCount == 1 and (isBoxMode(mode) or isFieldMode(mode)) then
			pointer = inputAt(input)
			local hit = mouseRay(groundParams, pointer)
			dragStart = hit and hit.Position
			boxFinger = input
		elseif fingerCount == 1 and mode and isRoadMode(mode) then
			pointer = inputAt(input)
			local hit = mouseRay(groundParams, pointer)
			roadStart, roadBend, roadLine = nil, nil, nil
			table.clear(roadTrail)
			if hit then
				updateRoad(mode, hit.Position)
				clickRoad(mode) -- the road begins here
				roadFinger = if roadStart then input else nil
			end
		elseif boxFinger then -- two fingers move the map instead
			boxFinger, dragStart = nil, nil
			dragBox.Parent = nil
			fieldLabel.Visible = false
		elseif roadFinger then
			roadFinger = nil
			roadStart, roadBend, roadLine = nil, nil, nil
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input == boxFinger then
			pointer = inputAt(input)
		elseif input == roadFinger then
			followRoad(inputAt(input))
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local f = fingers[input]
		if not f then
			return
		end
		fingers[input] = nil
		fingerCount -= 1
		local at = inputAt(input)
		if input == boxFinger then
			boxFinger = nil
			finishDrag(at)
			return
		end
		if input == roadFinger then -- lifting the finger lays the road
			roadFinger = nil
			followRoad(at)
			local kind = mode
			if kind and isRoadMode(kind) and roadLine then
				local line = roadLine
				remote:FireServer("Road", kind, line.ax, line.az, line.bx, line.bz, line.cx, line.cz)
			end
			roadStart, roadBend, roadLine = nil, nil, nil
			table.clear(roadTrail)
			local hit = mouseRay(groundParams, at)
			if hit and mode and isRoadMode(mode) then
				updateRoad(mode, hit.Position) -- back to showing where the next road would begin
			end
			updateTouchBar()
			return
		end
		if f.shared or os.clock() - f.time > 0.4 or (at - f.from).Magnitude > 12 then
			return -- the map was moved, zoomed or turned
		end
		if mode and isRoadMode(mode) then
			pointer = at
			updateTouchBar()
		elseif mode and ghost then
			pointer = at -- the preview moves here; the Place button builds it
		elseif not mode then
			selectAt(at)
		end
	end)

	-- Buttons for the tool in hand, in a row above the build bar, shown on touch screens only.
	local touchBar = new("Frame", {
		Name = "TouchTools",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -86),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		Visible = false,
		Parent = root,
	}, {
		new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local touchHint = label({
		TextWrapped = true,
		TextSize = S.Small,
		TextColor3 = C.TextOnFrame,
		BackgroundColor3 = C.Frame,
		BackgroundTransparency = 0.1,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		LayoutOrder = 0,
		Parent = touchBar,
	})
	local touchRow = new("Frame", { Name = "Row", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0), LayoutOrder = 1, Parent = touchBar }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), Parent = touchHint })
	new("UICorner", { CornerRadius = UDim.new(0, S.Corner), Parent = touchHint })
	local touchButtons: { [string]: TextButton } = {}
	local function touchButton(name: string, order: number, fn: () -> ())
		local b = Widgets.button({ Name = name, Text = name, TextSize = S.Heading, Size = UDim2.fromOffset(150, 46), LayoutOrder = order, Parent = touchRow }, function()
			fn()
			updateTouchBar()
		end)
		touchButtons[name] = b
	end
	touchButton("Place", 1, placeHere)
	touchButton("Turn", 2, function()
		yaw += math.pi / 2
		turn += 1
	end)
	touchButton("Snap to roads", 3, function()
		setSnap(not snapToRoads)
	end)
	touchButton("Shape", 4, function()
		setCurved(not curved)
	end)
	touchButton("End road", 5, function()
		roadStart, roadBend, roadLine = nil, nil, nil
	end)
	touchButton("Done", 6, function()
		setMode(nil)
	end)
	updateTouchBar = function()
		local def = if mode then Colony.Buildings[mode] else nil
		local building = ghost ~= nil and def ~= nil
		touchBar.Visible = mode ~= nil and touching() and root.Visible
		touchButtons.Place.Visible = building
		touchButtons.Turn.Visible = building and not (def and def.pierM)
		touchButtons["Snap to roads"].Visible = building and not (def and (def.pierM or def.mines))
		touchButtons["Snap to roads"].Text = if snapToRoads then "Snap: on" else "Snap: off"
		touchButtons.Shape.Visible = isRoadMode(mode)
		touchButtons.Shape.Text = if curved then "Shape: curved" else "Shape: straight"
		touchButtons["End road"].Visible = false -- each drag is one road now
		local hint = if isFieldMode(mode)
			then "Drag the field out with one finger. Two fingers move the map."
			elseif isBoxMode(mode) then "Drag a box over what to mark with one finger. Two fingers move the map."
			elseif isRoadMode(mode) then `Press where the road begins and drag to where it ends. Lift to lay it.{if curved then " Draw an arc to bend it." else ""} Two fingers move the map.`
			elseif building then "Tap where it goes, or drag the map under it. Then Place."
			else nil
		touchHint.Visible = hint ~= nil
		touchHint.Text = hint or ""
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateTouchBar)

	-- The preview of a building with a pier. The bank is only looked up again once the mouse has moved.
	local fitAt, fitTurn, fitMode = Vector3.zero, 0, nil :: string?
	local fitBase, fitError = 0, nil :: string?
	local function fitToBank(def: Colony.BuildingDef, p: Vector3)
		if fitMode == mode and fitTurn == yaw and (p - fitAt).Magnitude < 0.4 then
			return
		end
		fitAt, fitTurn, fitMode = p, yaw, mode
		local x, z, facing = Waterside.fit(shoreHeight, def, p.X / M, p.Z / M)
		if x then
			site.x, site.z, site.yaw = x, z, facing + yaw
			fitError, fitBase = Waterside.check(shoreHeight, def, x, z, site.yaw)
		else
			site.x, site.z, site.yaw = p.X / M, p.Z / M, yaw
			fitError, fitBase = "Needs water: move it to the bank of a river or pond", p.Y / M
		end
	end

	local lastDetails, lastMarks = 0, 0
	RunService.RenderStepped:Connect(function()
		if ghost and mode then
			local hit = mouseRay(groundParams)
			if hit then
				local def = Colony.Buildings[mode]
				local p = snapped(hit.Position)
				local ok: boolean
				if def.pierM then
					fitToBank(def, hit.Position)
					p = Vector3.new(site.x * M, fitBase * M, site.z * M)
					ok = fitError == nil
				else
					site.x, site.z, site.yaw = p.X / M, p.Z / M, yaw
					local template = templates:FindFirstChild(mode) :: Model?
					local mining = false
					if def.mines and template then
						local x, z = besideDeposit(def, template, hit.Position)
						if x then
							mining = true
							site.x, site.z = x, z
							p = Vector3.new(x * M, math.max(shoreHeight(x, z), 0) * M, z * M)
						end
					elseif snapToRoads and template then
						local x, z, facing = besideRoad(template, hit.Position)
						if x then
							site.x, site.z, site.yaw = x, z, facing
							p = Vector3.new(x * M, math.max(shoreHeight(x, z), 0) * M, z * M)
						end
					end
					ok = spotLooksValid(p, def) and (mining or not def.mines)
				end
				ghost:PivotTo(CFrame.new(p) * CFrame.Angles(0, site.yaw, 0) * ghostOffset)
				ghostHighlight.FillColor = if ok then Color3.fromRGB(120, 200, 110) else Color3.fromRGB(210, 80, 60)
				ghostHighlight.OutlineColor = ghostHighlight.FillColor
				local plate = ghost:FindFirstChild("Footprint") :: Part?
				if plate then
					plate.Color = ghostHighlight.FillColor
					local over = ghost:FindFirstChild("PierFootprint") :: Part?
					if over then
						over.Color = if ok then Color3.fromRGB(90, 160, 215) else ghostHighlight.FillColor
					end
					local text = if def.mines
						then (if not ok then `Move it next to a glowing {def.mines:lower()} deposit` else `Digs this deposit, then {(Colony.MINE :: any)[def.mines].under} {def.mines:lower()} below it`)
						elseif not def.pierM then reachText(def, p) elseif ok then "Hut on land, pier over the water" else fitError
					fieldLabel.Visible = text ~= nil
					if text then
						fieldLabel.Text = text
					end
				end
			end
		elseif mode and isRoadMode(mode) then
			local hit = mouseRay(groundParams)
			if hit then
				updateRoad(mode, hit.Position)
			end
		elseif dragStart then
			local hit = mouseRay(groundParams)
			if hit then
				if isFieldMode(mode) then
					fieldLabel.Visible = true
					updateFieldBox(dragStart, hit.Position)
				else
					fieldLabel.Visible = true
					updateDragBox(dragStart, hit.Position)
				end
			end
		end
		if fieldLabel.Visible then
			-- Right of the mouse, or left of it near the right edge of the screen. On a touch screen,
			-- above where the tool points, clear of the finger.
			local screen = (fieldLabel.Parent :: ScreenGui).AbsoluteSize
			local size = fieldLabel.AbsoluteSize
			local p = pointer
			if touching() and p then
				fieldLabel.Position = UDim2.fromOffset(math.clamp(p.X - size.X / 2, 4, math.max(screen.X - size.X - 4, 4)), math.clamp(p.Y - size.Y - 48, 0, math.max(screen.Y - size.Y, 0)))
			else
				local at = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
				fieldLabel.Position = UDim2.fromOffset(if at.X + 22 + size.X > screen.X then at.X - 14 - size.X else at.X + 22, math.clamp(at.Y + 14, 0, math.max(screen.Y - size.Y, 0)))
			end
		end
		if os.clock() - lastMarks > 0.5 then
			lastMarks = os.clock()
			updateMarks(isBoxMode(mode))
			updateMineRings(if mode then Colony.Buildings[mode] else nil)
			updateTouchBar()
		end
		if selected and os.clock() - lastDetails > 0.3 then
			lastDetails = os.clock()
			refreshDetails()
		end
	end)
end

return BuildController
