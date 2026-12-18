--!strict
-- Medieval HUD for the Art Direction Test Map: resource bar, date and season with speed buttons,
-- and one floating parchment window (a Storehouse). Values are placeholders (UI/SampleColony);
-- the speed buttons drive a local calendar only until the server simulation owns time.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme"))
local Widgets = require(UIFolder:WaitForChild("Widgets"))
local Sample = require(UIFolder:WaitForChild("SampleColony"))

local C, F, S = Theme.Colour, Theme.Font, Theme.Size
local new, label = Widgets.new, Widgets.label

local SEASONS = { "Spring", "Summer", "Autumn", "Winter" }
local PARTS = { "Early", "Mid", "Late" }
local SECONDS_PER_MONTH = 30 -- at 1× speed; placeholder until the simulation sets the pace
local SPEEDS = { { text = "II", value = 0 }, { text = "1×", value = 1 }, { text = "2×", value = 2 }, { text = "5×", value = 5 } }

local HudController = {}

local function formatCount(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function divider(parent: Instance, order: number, onParchment: boolean)
	new("Frame", {
		Name = "Divider",
		Size = if onParchment then UDim2.new(1, 0, 0, 1) else UDim2.new(0, 1, 0, 26),
		BackgroundColor3 = if onParchment then C.FrameLight else C.Brass,
		BackgroundTransparency = if onParchment then 0.4 else 0.3,
		BorderSizePixel = 0,
		LayoutOrder = order,
		Parent = parent,
	})
end

-- One floating tooltip shared by every hover target.
local function makeTooltip(root: Instance): (GuiObject, string) -> ()
	local tip = Widgets.walnutPanel({
		Name = "Tooltip",
		Visible = false,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.new(),
		ZIndex = 50,
		Parent = root,
	})
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 4),
		Parent = tip,
	})
	local text = label({ TextColor3 = C.TextOnFrame, TextSize = S.Small, ZIndex = 51, Parent = tip })
	return function(target: GuiObject, message: string)
		target.MouseEnter:Connect(function()
			text.Text = message
			local p = target.AbsolutePosition - (root :: GuiObject).AbsolutePosition
			local scale = (root :: any).UIScale and (root :: any).UIScale.Scale or 1
			tip.Position = UDim2.fromOffset(p.X / scale, (p.Y + target.AbsoluteSize.Y) / scale + 6)
			tip.Visible = true
		end)
		target.MouseLeave:Connect(function()
			tip.Visible = false
		end)
	end
end

local function resourceChip(parent: Instance, order: number, id: string, amount: number, tooltip: (GuiObject, string) -> (), name: string)
	local chip = new("Frame", {
		Name = id,
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 34),
		LayoutOrder = order,
		Parent = parent,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 5),
		}),
	})
	Widgets.icon(id, 30).Parent = chip
	label({
		Text = formatCount(amount),
		FontFace = F.Number,
		TextSize = S.Heading,
		TextColor3 = C.TextOnFrame,
		LayoutOrder = 2,
		Parent = chip,
	})
	tooltip(chip, name)
end

local function resourceBar(root: Instance, tooltip: (GuiObject, string) -> (), toggleStores: () -> ())
	local bar = Widgets.walnutPanel({
		Name = "ResourceBar",
		Position = UDim2.fromOffset(12, 10),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 44),
		Parent = root,
	})
	new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 6), Parent = bar })
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 14),
		Parent = bar,
	})
	resourceChip(bar, 1, "Population", Sample.Population, tooltip, "Population")
	divider(bar, 2, false)
	for i, r in Sample.Resources do
		resourceChip(bar, 2 + i, r.id, r.amount, tooltip, r.name)
	end
	divider(bar, 20, false)
	local stores = Widgets.button({ Text = "Stores", Size = UDim2.fromOffset(70, 30), LayoutOrder = 21, Parent = bar }, toggleStores)
	tooltip(stores, "Open the Storehouse window")
end

local function datePanel(root: Instance, tooltip: (GuiObject, string) -> ())
	local panel = Widgets.walnutPanel({
		Name = "Calendar",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.fromOffset(210, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = root,
	})
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 10),
		Parent = panel,
	})
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = panel })
	local header = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1, Parent = panel })
	local season = label({
		FontFace = F.Title,
		TextSize = S.Title,
		TextColor3 = C.Parchment,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Parent = header,
	})
	local year = label({
		TextSize = S.Small,
		TextColor3 = C.Brass,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.55),
		Parent = header,
	})
	local yearBar, setYear = Widgets.bar({ LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 6) })
	yearBar.Parent = panel
	tooltip(yearBar, "Progress through the year")

	local speeds = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 3, Parent = panel }, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local speed = 1
	local buttons: { TextButton } = {}
	for i, s in SPEEDS do
		buttons[i] = Widgets.button({ Text = s.text, Size = UDim2.fromOffset(38, 28), LayoutOrder = i, Parent = speeds }, function()
			speed = s.value
			for j, b in buttons do
				b:SetAttribute("Selected", j == i)
			end
		end)
		tooltip(buttons[i], if s.value == 0 then "Pause" else "Speed " .. s.text)
	end
	buttons[2]:SetAttribute("Selected", true)

	-- Calendar: twelve months, Early/Mid/Late of each season, starting in Early Spring of Year 1.
	local months = 0
	local shown = -1
	RunService.Heartbeat:Connect(function(dt)
		months += dt * speed / SECONDS_PER_MONTH
		local whole = math.floor(months)
		if whole ~= shown then
			shown = whole
			local m = whole % 12
			season.Text = PARTS[m % 3 + 1] .. " " .. SEASONS[m // 3 + 1]
			year.Text = "Year " .. (whole // 12 + 1)
		end
		setYear((months % 12) / 12)
	end)
end

local function storehouseWindow(root: Instance): Frame
	local data = Sample.Storehouse
	local window, body = Widgets.window(data.title, 300, root)
	window.Position = UDim2.fromOffset(12, 120)

	label({ Text = data.subtitle, TextColor3 = C.InkMuted, TextSize = S.Small, LayoutOrder = 1, Parent = body })

	local total = 0
	for _, item in data.contents do
		total += item.amount
	end
	local stored = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 2, Parent = body })
	label({ Text = "Stored", FontFace = F.Heading, Parent = stored })
	label({
		Text = `{total} / {data.capacity}`,
		FontFace = F.Number,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Parent = stored,
	})
	local fill, setFill = Widgets.bar({ LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 10) })
	fill.Parent = body
	setFill(total / data.capacity)
	divider(body, 4, true)

	for i, item in data.contents do
		local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 4 + i, Parent = body })
		local icon = Widgets.icon(item.id, 28)
		icon.Parent = row
		label({ Text = item.name, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 38, 0.5, 0), Parent = row })
		label({
			Text = formatCount(item.amount),
			FontFace = F.Number,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Parent = row,
		})
	end
	divider(body, 20, true)

	local carriers = data.carriers
	local workRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 21, Parent = body })
	label({ Text = "Carriers", FontFace = F.Heading, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Parent = workRow })
	local count = label({
		FontFace = F.Number,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -72, 0.5, 0),
		Parent = workRow,
	})
	local function refresh()
		count.Text = `{carriers} / {data.maxCarriers}`
	end
	Widgets.button({ Text = "−", Size = UDim2.fromOffset(28, 26), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -34, 0.5, 0), Parent = workRow }, function()
		carriers = math.max(0, carriers - 1)
		refresh()
	end)
	Widgets.button({ Text = "+", Size = UDim2.fromOffset(28, 26), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Parent = workRow }, function()
		carriers = math.min(data.maxCarriers, carriers + 1)
		refresh()
	end)
	refresh()

	label({
		Text = "Carriers bring goods here from nearby workplaces.",
		TextColor3 = C.InkMuted,
		TextSize = S.Small,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = 22,
		Parent = body,
	})
	return window
end

function HudController.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = new("ScreenGui", { Name = "Hud", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	local root = new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })

	-- Pixel sizes are designed at 1080p; scale the whole HUD with the window height.
	local uiScale = new("UIScale", { Parent = root })
	local function rescale()
		local h = Workspace.CurrentCamera.ViewportSize.Y
		uiScale.Scale = math.clamp(h / 1080, 0.9, 1.5) -- below 0.9 body text drops under 14 px
		root.Size = UDim2.fromScale(1 / uiScale.Scale, 1 / uiScale.Scale)
	end
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()

	local tooltip = makeTooltip(root)
	local stores: Frame
	resourceBar(root, tooltip, function()
		stores.Visible = not stores.Visible
	end)
	datePanel(root, tooltip)
	stores = storehouseWindow(root)
	gui.Parent = playerGui
end

return HudController
