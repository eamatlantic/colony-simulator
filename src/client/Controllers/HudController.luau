--!strict
-- Medieval HUD: start screen (Play or Continue / New settlement / Settings), resource bar, calendar with speed buttons, warnings,
-- notices, and the Stores and Jobs windows (the Town window is TownController's). Every number comes from ReplicatedStorage.ColonyState,
-- which the server's ColonyService keeps current; orders go through ColonyRemote.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme"))
local Widgets = require(UIFolder:WaitForChild("Widgets"))
local MenuArt = require(UIFolder:WaitForChild("MenuArt"))
local Colony = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Colony"))
local StartingConditions = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("StartingConditions"))

local C, F, S = Theme.Colour, Theme.Font, Theme.Size
local new, label = Widgets.new, Widgets.label

local RESOURCE_NAMES = { Food = "Food", Logs = "Logs", Stone = "Stone", Iron = "Iron ore", Firewood = "Firewood", Leather = "Leather", Tools = "Tools", Clothing = "Clothing" }

local HudController = {}
HudController.root = nil :: Frame?
HudController.showMore = function(_show: boolean) end -- opens or folds the More row (set in start)
HudController.tooltip = nil :: ((GuiObject, string) -> ())?
HudController.newTown = false -- the player started a new settlement this visit, rather than continuing one

local state: Folder
local remote: RemoteEvent
local windows: { [string]: Frame } = {}
local windowTop = 120 -- where windows open, just below the top bar; follows the interface scale
local placeTop: () -> () = function() end -- lines up everything along the top edge (set in start)
local placedTop: { [string]: number } = {}

local function formatCount(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end
HudController.formatCount = formatCount

local function attr(name: string): number
	return (state:GetAttribute(name) :: number?) or 0
end

local function watch(names: { string }, fn: () -> ())
	for _, n in names do
		state:GetAttributeChangedSignal(n):Connect(fn)
	end
	fn()
end

local function divider(parent: Instance, order: number, onParchment: boolean)
	new("Frame", {
		Name = "Divider",
		Size = if onParchment then UDim2.new(1, 0, 0, 2) else UDim2.new(0, 1, 0, 26),
		BackgroundColor3 = if onParchment then C.FrameLight else C.Brass,
		BackgroundTransparency = if onParchment then 0.65 else 0.3,
		BorderSizePixel = 0,
		LayoutOrder = order,
		Parent = parent,
	})
end
HudController.divider = divider

-- One floating tooltip shared by every hover target.
local function makeTooltip(root: Frame): (GuiObject, string) -> ()
	local tip = Widgets.walnutPanel({ Name = "Tooltip", Visible = false, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.new(), ZIndex = 50, Parent = root })
	new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = tip })
	local text = label({ TextColor3 = C.TextOnFrame, TextSize = S.Small, TextWrapped = true, ZIndex = 51, Parent = tip })
	local hovered: GuiObject? = nil
	-- Text size at up to 420 px wide. Measured here because AutomaticSize squeezes text near the screen edge.
	local function measure(message: string): Vector2
		local params = Instance.new("GetTextBoundsParams")
		params.Text, params.Font, params.Size, params.Width = message, F.Body, S.Small, 420
		local ok, size = pcall(TextService.GetTextBoundsAsync, TextService, params)
		return if ok then size else Vector2.new(420, 0)
	end
	return function(target: GuiObject, message: string)
		target.MouseEnter:Connect(function()
			hovered = target
			local size = measure(message)
			if hovered ~= target then
				return -- the mouse moved on while the font loaded
			end
			local wide = math.min(size.X + 6, 426)
			text.Text = message
			text.AutomaticSize = Enum.AutomaticSize.Y
			text.Size = UDim2.fromOffset(wide, 0)
			local p = target.AbsolutePosition - root.AbsolutePosition
			local scale = (root:FindFirstChildOfClass("UIScale") :: UIScale).Scale
			local below = p.Y + target.AbsoluteSize.Y < root.AbsoluteSize.Y * 0.7
			tip.AnchorPoint = Vector2.new(0, if below then 0 else 1)
			-- At the target's left edge, moved left if it would run off the screen.
			local x = math.clamp(p.X / scale, 8, math.max(8, root.AbsoluteSize.X / scale - wide - 24))
			tip.Position = UDim2.fromOffset(x, if below then (p.Y + target.AbsoluteSize.Y) / scale + 6 else p.Y / scale - 6)
			tip.Visible = true
		end)
		target.MouseLeave:Connect(function()
			if hovered == target then
				hovered = nil
				tip.Visible = false
			end
		end)
	end
end

local function row(parent: Instance, order: number, height: number?): Frame
	return new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height or 26), LayoutOrder = order, Parent = parent })
end

local function rightLabel(parent: Instance, props: { [string]: any }?): TextLabel
	local base = { FontFace = F.Number, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Parent = parent }
	for k, v in props or {} do
		base[k] = v
	end
	return label(base)
end

local function leftLabel(parent: Instance, text: string, props: { [string]: any }?): TextLabel
	local base = { Text = text, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Parent = parent }
	for k, v in props or {} do
		base[k] = v
	end
	return label(base)
end

----------------------------------------------------------------------------------------------------

-- The top bar sits in the strip beside Roblox's own buttons, where it covers none of the map. It
-- shows only what is watched all the time. More opens a second row with the other goods and the
-- window buttons; anything added later goes there, so the bar itself never gets longer.
local ALWAYS_SHOWN = { "Food", "Firewood", "Logs", "Stone" }

local function resourceBar(root: Frame, tooltip: (GuiObject, string) -> ())
	local function strip(name: string): Frame
		local bar = Widgets.walnutPanel({ Name = name, AnchorPoint = Vector2.new(0.5, 0), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 44), Parent = root })
		new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 6), Parent = bar })
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 12), Parent = bar })
		return bar
	end
	local main, bar = strip("ResourceBar"), strip("MoreBar")
	bar.Visible = false
	local function chip(parent: Frame, order: number, id: string, name: string, text: () -> string, watched: { string })
		local c = new("Frame", { Name = id, BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 34), LayoutOrder = order, Parent = parent }, {
			new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		Widgets.icon(id, 30).Parent = c
		local value = label({ FontFace = F.Number, TextSize = S.Heading, TextColor3 = C.TextOnFrame, LayoutOrder = 2, Parent = c })
		watch(watched, function()
			value.Text = text()
		end)
		tooltip(c, name)
	end
	chip(main, 1, "Population", "Population: adults and children", function()
		return formatCount(attr("Population"))
	end, { "Population" })
	divider(main, 2, false)
	for i, res in Colony.RESOURCES do
		local shown = table.find(ALWAYS_SHOWN, res)
		chip(if shown then main else bar, 2 + (shown or i), res, RESOURCE_NAMES[res], function()
			return formatCount(attr(res))
		end, { res })
	end
	local more: TextButton
	local function showMore(show: boolean)
		bar.Visible = show
		more.Text = if show then "More  -" else "More  +"
		placeTop()
	end
	more = Widgets.button({ Name = "More", Text = "More  +", Size = UDim2.fromOffset(76, 30), LayoutOrder = 20, Parent = main }, function()
		showMore(not bar.Visible)
	end)
	HudController.showMore = showMore
	-- No tooltip: it would cover the row this opens.
	divider(bar, 19, false)
	local town = Widgets.button({ Text = "Town", Size = UDim2.fromOffset(64, 30), LayoutOrder = 20, Parent = bar }, function()
		HudController.toggle("Town")
	end)
	tooltip(town, "How the settlement is doing: people, homes, supplies and recent news")
	local stores = Widgets.button({ Text = "Stores", Size = UDim2.fromOffset(70, 30), LayoutOrder = 21, Parent = bar }, function()
		HudController.toggle("Stores")
	end)
	tooltip(stores, "What the colony has in storage")
	local jobs = Widgets.button({ Text = "Jobs", Size = UDim2.fromOffset(60, 30), LayoutOrder = 22, Parent = bar }, function()
		HudController.toggle("Jobs")
	end)
	tooltip(jobs, "Split adults into Labourers and Builders, and see who works where")
	local sound = Widgets.button({ Text = "Sound", Size = UDim2.fromOffset(68, 30), LayoutOrder = 23, Parent = bar }, function()
		HudController.toggle("Sound")
	end)
	tooltip(sound, "Volume of music, nature, work and alerts")
	local help = Widgets.button({ Text = "Help", Size = UDim2.fromOffset(56, 30), LayoutOrder = 24, Parent = bar }, function()
		HudController.toggle("Help")
	end)
	tooltip(help, "Controls and how to look after a settlement (H)")
	local feedback = Widgets.button({ Text = "Feedback", Size = UDim2.fromOffset(86, 30), LayoutOrder = 25, Parent = bar }, function()
		HudController.toggle("Feedback")
	end)
	tooltip(feedback, "Send the developer an idea or tell them about a problem")
end

local function datePanel(root: Frame, tooltip: (GuiObject, string) -> ())
	local panel = Widgets.walnutPanel({ Name = "Calendar", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(230, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = root })
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 10), Parent = panel })
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = panel })
	local header = row(panel, 1, 30)
	local season = label({ FontFace = F.Title, TextSize = S.Title, TextColor3 = C.Parchment, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Parent = header })
	local year = label({ TextSize = S.Small, TextColor3 = C.Brass, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.55), Parent = header })
	local yearBar, setYear = Widgets.bar({ LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 6) })
	yearBar.Parent = panel
	tooltip(yearBar, "Progress through the year")
	watch({ "Month" }, function()
		local m = attr("Month")
		season.Text = Colony.monthName(m)
		year.Text = "Year " .. (math.floor(m) // 12 + 1)
		setYear((m % 12) / 12)
	end)

	local speeds = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 3, Parent = panel }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local buttons: { [number]: TextButton } = {}
	for i, s in Colony.SPEEDS do
		buttons[s] = Widgets.button({ Text = if s == 0 then "II" else `{s}×`, Size = UDim2.fromOffset(40, 28), LayoutOrder = i, Parent = speeds }, function()
			remote:FireServer("Speed", s)
		end)
		tooltip(buttons[s], if s == 0 then "Pause" else `Speed {s}×`)
	end
	watch({ "Speed" }, function()
		for s, b in buttons do
			b:SetAttribute("Selected", s == attr("Speed"))
		end
	end)

	-- Warnings from the colony's real stock, shown under the calendar.
	local warn = label({
		Name = "Warnings",
		TextColor3 = Color3.fromRGB(240, 150, 120),
		TextSize = S.Small,
		FontFace = F.Heading,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = 4,
		Parent = panel,
	})
	watch({ "Warnings" }, function()
		local w = (state:GetAttribute("Warnings") :: string?) or ""
		warn.Text = w
		warn.Visible = w ~= ""
	end)
end

local function storesWindow(root: Frame)
	local window, body = Widgets.window("Stores", 290, root)
	window.Position = UDim2.fromOffset(12, 120)
	window.Visible = false
	label({ Text = "Everything held in the colony's storage buildings.", TextColor3 = C.InkMuted, TextSize = S.Small, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 1, Parent = body })
	divider(body, 2, true)
	for i, res in Colony.RESOURCES do
		local r = row(body, 10 * i, 28)
		Widgets.icon(res, 28).Parent = r
		label({ Text = if res == "Food" then "Food, all kinds" else RESOURCE_NAMES[res], AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 38, 0.5, 0), Parent = r })
		local value = rightLabel(r)
		watch({ res }, function()
			value.Text = formatCount(attr(res))
		end)
		if res == "Food" then
			-- Each kind of food, by name. These add up to the total above.
			local kinds = table.clone(Colony.CROP_ORDER)
			table.insert(kinds, "OtherFood")
			for k, kind in kinds do
				local sub = row(body, 10 * i + k, 22)
				label({ Text = if kind == "OtherFood" then "Forage, fish and game" else Colony.CROPS[kind].name, TextSize = S.Small, TextColor3 = C.InkMuted, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 50, 0.5, 0), Parent = sub })
				local n = rightLabel(sub, { TextSize = S.Small, TextColor3 = C.InkMuted })
				watch({ kind }, function()
					n.Text = formatCount(attr(kind))
				end)
			end
		elseif res == "Tools" then
			for k, kind in Colony.TOOL_ORDER do
				local def = Colony.TOOLS[kind]
				if not def.needs then
					local sub = row(body, 10 * i + k, 22)
					label({ Text = def.name, TextSize = S.Small, TextColor3 = C.InkMuted, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 50, 0.5, 0), Parent = sub })
					local n = rightLabel(sub, { TextSize = S.Small, TextColor3 = C.InkMuted })
					watch({ def.count }, function()
						n.Text = formatCount(attr(def.count))
					end)
				end
			end
		end
	end
	divider(body, 200, true)
	local need = label({ TextColor3 = C.InkMuted, TextSize = S.Small, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 201, Parent = body })
	watch({ "Food", "Adults", "Children" }, function()
		local perMonth = attr("Adults") * Colony.FOOD_PER_ADULT_MONTH + attr("Children") * Colony.FOOD_PER_CHILD_MONTH
		local months = if perMonth > 0 then attr("Food") / perMonth else 0
		need.Text = `The colony eats about {perMonth} food a month. Stores last about {math.floor(months)} months.`
	end)
	windows.Stores = window
end

local function stepper(parent: Instance, order: number, title: string, value: () -> number, onChange: (number) -> (), watched: { string }, tip: string, tooltip: (GuiObject, string) -> ())
	local r = row(parent, order, 30)
	leftLabel(r, title, { FontFace = F.Heading })
	local count = rightLabel(r, { Position = UDim2.new(1, -72, 0.5, 0) })
	Widgets.button({ Text = "−", Size = UDim2.fromOffset(28, 26), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -34, 0.5, 0), Parent = r }, function()
		onChange(-1)
	end)
	Widgets.button({ Text = "+", Size = UDim2.fromOffset(28, 26), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Parent = r }, function()
		onChange(1)
	end)
	watch(watched, function()
		count.Text = tostring(value())
	end)
	tooltip(r, tip)
end

-- Sends the Jobs settings with these changes made to them.
local function sendJobs(builders: number, firewood: number, tools: number, clothing: number)
	remote:FireServer(
		"Jobs",
		math.clamp(attr("BuilderTarget") + builders, 0, attr("Adults")),
		math.max(0, attr("FirewoodTarget") + firewood),
		math.max(0, attr("ToolTarget") + tools),
		math.max(0, attr("ClothingTarget") + clothing)
	)
end

local function jobsWindow(root: Frame, tooltip: (GuiObject, string) -> ())
	local window, body = Widgets.window("Jobs", 300, root)
	window.AnchorPoint = Vector2.new(1, 0)
	window.Position = UDim2.new(1, -254, 0, 120) -- beside the calendar and the goals under it
	window.Visible = false
	local summary = label({ TextColor3 = C.InkMuted, TextSize = S.Small, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 1, Parent = body })
	watch({ "Adults", "Children", "Homeless", "Housed", "CouplesWaiting" }, function()
		local n = attr("CouplesWaiting")
		summary.Text = `{attr("Adults")} adults and {attr("Children")} children. {attr("Housed")} housed, {attr("Homeless")} without a home.`
			.. (if n > 0 then ` {n} {if n == 1 then "couple is" else "couples are"} waiting for an empty house to marry.` else "")
	end)
	divider(body, 2, true)
	local labourers = row(body, 3, 26)
	leftLabel(labourers, "Labourers", { FontFace = F.Heading })
	local lc = rightLabel(labourers)
	watch({ "Laborers" }, function()
		lc.Text = tostring(attr("Laborers"))
	end)
	tooltip(labourers, "Gather what you mark, haul goods, and split firewood when no woodcutter is working")
	stepper(body, 4, "Builders", function()
		return attr("BuilderTarget")
	end, function(d)
		sendJobs(d, 0, 0, 0)
	end, { "BuilderTarget" }, "Builders carry materials to sites and build them. With nothing to build they gather.", tooltip)
	local trades = label({ TextColor3 = C.InkMuted, TextSize = S.Small, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 5, Parent = body })
	watch({ "Trades" }, function()
		local t = (state:GetAttribute("Trades") :: string?) or ""
		trades.Text = if t == "" then "No workplaces staffed yet. Build one, then click it to set its workers." else `At workplaces: {t}. Click a workplace to change its workers.`
	end)
	divider(body, 6, true)
	stepper(body, 7, "Keep firewood", function()
		return attr("FirewoodTarget")
	end, function(d)
		sendJobs(0, d * 20, 0, 0)
	end, { "FirewoodTarget" }, "The woodcutter splits logs into firewood until storage holds this much. With no woodcutter, labourers split a little (up to 60).", tooltip)
	stepper(body, 8, "Keep tools", function()
		return attr("ToolTarget")
	end, function(d)
		sendJobs(0, 0, d * 5, 0)
	end, { "ToolTarget" }, "The blacksmith makes tools until storage holds this many, of all kinds together. Click a smithy to choose the kind.", tooltip)
	stepper(body, 9, "Keep clothing", function()
		return attr("ClothingTarget")
	end, function(d)
		sendJobs(0, 0, 0, d * 5)
	end, { "ClothingTarget" }, "The tailor sews leather into clothes until storage holds this many. Clothes last a year.", tooltip)
	label({
		Text = "Villagers only gather what you mark with the Gather tool. They fetch food and firewood for their homes, materials for build sites, and new tools and clothes on their own.",
		TextColor3 = C.InkMuted,
		TextSize = S.Small,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = 10,
		Parent = body,
	})
	windows.Jobs = window
end

local function notices(root: Frame)
	local stack = new("Frame", {
		Name = "Notices",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 64),
		Size = UDim2.fromOffset(520, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = root,
	}, { new("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
	local n = 0
	remote.OnClientEvent:Connect(function(kind, text)
		if kind ~= "Notice" or type(text) ~= "string" then
			return
		end
		n += 1
		local toast = Widgets.walnutPanel({ AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.new(), LayoutOrder = n, Parent = stack })
		new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), Parent = toast })
		label({ Text = text, TextColor3 = C.TextOnFrame, Parent = toast })
		if #stack:GetChildren() > 5 then
			for _, c in stack:GetChildren() do
				if c:IsA("Frame") then
					c:Destroy()
					break
				end
			end
		end
		task.delay(5, function()
			toast:Destroy()
		end)
	end)
end

-- The holiday menu's picture: it covers the whole screen, cut at the edges rather than squashed,
-- with a shade on the left behind the title and snow falling over it.
local GOLD = Color3.fromRGB(232, 178, 64)
local PINE = Color3.fromRGB(38, 56, 42)
local function holidayArt(cover: Frame)
	cover.BackgroundColor3 = Color3.fromRGB(17, 26, 44)
	cover.BackgroundTransparency = 0
	local art = new("Frame", { Name = "Art", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, ZIndex = 100, Parent = cover })
	for i, id in { MenuArt.LEFT, MenuArt.RIGHT } do
		if id ~= 0 then
			new("ImageLabel", {
				Image = `rbxassetid://{id}`,
				Position = UDim2.fromScale((i - 1) / 2, 0),
				Size = UDim2.new(0.5, 1, 1, 0), -- a pixel of overlap hides the seam
				BackgroundTransparency = 1,
				ZIndex = 100,
				Parent = art,
			})
		end
	end
	-- A calm wood-smoke plume over each chimney: soft puffs leave the chimney narrow, drift slowly
	-- up, curl a little with the wind, widen and thin away, like the smoke of a hearth fire.
	if MenuArt.SMOKE ~= 0 then
		for _, chimney in MenuArt.CHIMNEYS do
			local x, y, k = chimney.x / 1672, chimney.y / 941, chimney.size
			task.spawn(function()
				while cover.Parent do
					if not cover.Visible then
						cover:GetPropertyChangedSignal("Visible"):Wait()
					end
					local w = 0.013 * k
					local puff = new("ImageLabel", {
						Image = `rbxassetid://{MenuArt.SMOKE}`,
						ImageColor3 = Color3.fromRGB(238, 234, 228),
						ImageTransparency = 1,
						BackgroundTransparency = 1,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(x + (math.random() - 0.5) * 0.002 * k, y),
						Size = UDim2.fromScale(w, w * MenuArt.ASPECT),
						Rotation = math.random(0, 359),
						ZIndex = 100,
						Parent = art,
					})
					local life = 9 + math.random() * 3
					local grow = 3.5 + math.random()
					local spin = math.random(-30, 30)
					-- Rises at an even pace from the chimney top, leaning gently with the wind.
					TweenService:Create(puff, TweenInfo.new(life, Enum.EasingStyle.Linear), {
						Position = UDim2.fromScale(x + (0.035 + math.random() * 0.02) * k, y - (0.15 + math.random() * 0.04) * k),
						Rotation = puff.Rotation + spin,
					}):Play()
					TweenService:Create(puff, TweenInfo.new(life, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
						Size = UDim2.fromScale(w * grow, w * grow * MenuArt.ASPECT),
					}):Play()
					TweenService:Create(puff, TweenInfo.new(0.4), { ImageTransparency = 0.5 }):Play()
					task.delay(0.4, function()
						TweenService:Create(puff, TweenInfo.new(life - 0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { ImageTransparency = 1 }):Play()
					end)
					task.delay(life, function()
						puff:Destroy()
					end)
					task.wait(0.4 + math.random() * 0.2)
				end
			end)
		end
	end
	local function fill()
		local size = cover.AbsoluteSize
		if size.Y <= 0 then
			return
		end
		local w = math.max(size.X, size.Y * MenuArt.ASPECT)
		art.Size = UDim2.fromOffset(w, w / MenuArt.ASPECT)
	end
	cover:GetPropertyChangedSignal("AbsoluteSize"):Connect(fill)
	fill()
	new("Frame", { Name = "Shade", BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Size = UDim2.fromScale(0.62, 1), ZIndex = 100, Parent = cover }, {
		new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.6, 0.7), NumberSequenceKeypoint.new(1, 1) }) }),
	})

	-- Snow: each flake drifts down and starts again at the top, while the menu is open.
	local snow = new("Frame", { Name = "Snow", BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromScale(1, 1), ZIndex = 100, Parent = cover })
	for _ = 1, 45 do
		local px = math.random(2, 5)
		local flake = new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = math.random(25, 60) / 100, BorderSizePixel = 0, Size = UDim2.fromOffset(px, px), ZIndex = 100, Parent = snow }, {
			new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		})
		task.spawn(function()
			local first = true
			while cover.Parent do
				if not cover.Visible then
					cover:GetPropertyChangedSignal("Visible"):Wait()
				end
				local x = math.random()
				local from = if first then math.random() else -0.02
				first = false
				local seconds = math.random(90, 160) / 10 * (1 - from)
				flake.Position = UDim2.fromScale(x, from)
				local fall = TweenService:Create(flake, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Position = UDim2.fromScale(x + (math.random() - 0.5) * 0.08, 1.02) })
				fall:Play()
				fall.Completed:Wait()
			end
		end)
	end
end

-- The title: the golden Settleroot wordmark (gold lettering if it isn't uploaded), with a small
-- BETA mark and the holiday line under it.
local function holidayTitle(panel: Frame)
	if MenuArt.LOGO ~= 0 then
		new("ImageLabel", {
			Name = "Logo",
			Image = `rbxassetid://{MenuArt.LOGO}`,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(340, 340 / MenuArt.LOGO_ASPECT),
			LayoutOrder = 1,
			ZIndex = 102,
			Parent = panel,
		})
	else
		local title = label({ Text = "Settleroot", FontFace = F.Title, TextSize = 104, TextColor3 = Color3.new(1, 1, 1), LayoutOrder = 1, ZIndex = 102, Parent = panel })
		title.FontFace = Font.new(F.Title.Family, Enum.FontWeight.Bold)
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 214, 112), Color3.fromRGB(214, 138, 34)), Parent = title })
		new("UIStroke", { Color = Color3.fromRGB(70, 36, 12), Thickness = 2, Parent = title })
	end
	local line = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 2, Parent = panel }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local badge = label({ Text = "BETA", FontFace = F.Heading, TextSize = 12, TextColor3 = C.Parchment, BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(122, 38, 44), LayoutOrder = 1, ZIndex = 102, Parent = line })
	new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = badge })
	new("UICorner", { CornerRadius = UDim.new(0, 4), Parent = badge })
	new("UIStroke", { Color = Color3.fromRGB(190, 92, 92), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = badge })
	label({ Text = MenuArt.SUBTITLE, FontFace = F.Heading, TextSize = 18, TextColor3 = C.Parchment, LayoutOrder = 2, ZIndex = 102, Parent = line })
end

-- Start screen: Play (or Continue and New settlement when the player has a saved town, see the
-- server's Phase attribute) and Settings. In the walnut and parchment style of the HUD, or over the
-- holiday picture while MenuArt.HOLIDAY is on.
local function startScreen(gui: ScreenGui, root: Frame, uiScale: UIScale, rescale: () -> ())
	local holiday = MenuArt.HOLIDAY
	local cover = new("Frame", { Name = "StartScreen", BackgroundColor3 = Color3.fromRGB(22, 17, 13), BackgroundTransparency = 0.25, Size = UDim2.fromScale(1, 1), ZIndex = 100, Parent = gui })
	local panel: Frame
	if holiday then
		holidayArt(cover)
		panel = new("Frame", { Name = "Menu", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.065, 0, 0.5, 0), Size = UDim2.fromOffset(300, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 101, Parent = cover })
	else
		panel = Widgets.walnutPanel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(380, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 101, Parent = cover })
	end
	-- Follows the HUD's scale: at this point the window's real size may not be known yet.
	local panelScale = new("UIScale", { Scale = uiScale.Scale, Parent = panel })
	uiScale:GetPropertyChangedSignal("Scale"):Connect(function()
		panelScale.Scale = uiScale.Scale
	end)
	if holiday then
		new("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Left, Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder, Parent = panel })
		holidayTitle(panel)
	else
		new("UIPadding", { PaddingLeft = UDim.new(0, 24), PaddingRight = UDim.new(0, 24), PaddingTop = UDim.new(0, 18), PaddingBottom = UDim.new(0, 22), Parent = panel })
		new("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = panel })
		label({ Text = "Settleroot", FontFace = F.Title, TextSize = 44, TextColor3 = C.Parchment, LayoutOrder = 1, ZIndex = 102, Parent = panel })
		label({ Text = "Lead five families into the wilds and build a village that lasts.", TextColor3 = C.Brass, TextSize = S.Small, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 2, ZIndex = 102, Parent = panel })
	end

	local align = if holiday then Enum.HorizontalAlignment.Left else Enum.HorizontalAlignment.Center
	local menu = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Parent = panel }, {
		new("UIListLayout", { HorizontalAlignment = align, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local settings = new("Frame", { BackgroundTransparency = 1, Visible = false, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4, Parent = panel }, {
		new("UIListLayout", { HorizontalAlignment = align, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	-- On the holiday menu the buttons are wider, and Play and Settings take its gold and pine.
	local function big(parent: Instance, text: string, order: number, fn: () -> (), colour: Color3?): TextButton
		local props: { [string]: any } = { Text = text, TextSize = S.Heading, Size = if holiday then UDim2.fromOffset(290, 50) else UDim2.fromOffset(220, 40), LayoutOrder = order, ZIndex = 102, Parent = parent }
		if holiday and colour then
			props.BackgroundColor3 = colour
			props.TextColor3 = if colour == GOLD then C.InkDark else C.Parchment
		end
		return Widgets.button(props, fn)
	end
	local chosen = StartingConditions.DEFAULT.Difficulty :: string
	local function enter(order: string)
		HudController.newTown = order == "NewTown" or state:GetAttribute("Phase") == "New"
		remote:FireServer(order, chosen)
		TweenService:Create(cover, Theme.Motion.Open, { BackgroundTransparency = 1 }):Play()
		cover.Visible = false
		root.Visible = true
	end
	local function line(parent: Instance, order: number): TextLabel
		return label({ TextColor3 = C.Parchment, TextSize = S.Body, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), TextXAlignment = if holiday then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center, LayoutOrder = order, ZIndex = 102, Parent = parent })
	end
	-- Easy or Medium, with what it means. Both pickers (Play and New settlement) share one choice.
	local pickers: { () -> () } = {}
	local function startPicker(parent: Instance, order: number): Frame
		local frame = new("Frame", { Name = "StartPicker", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = parent }, {
			new("UIListLayout", { HorizontalAlignment = align, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		local choices = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(220, 32), LayoutOrder = 1, Parent = frame }, {
			new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = align, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		local buttons: { [string]: TextButton } = {}
		for i, id in StartingConditions.START_ORDER do
			buttons[id] = Widgets.button({ Text = StartingConditions.STARTS[id].name, Size = UDim2.fromOffset(106, 32), LayoutOrder = i, ZIndex = 102, Parent = choices }, function()
				chosen = id
				for _, update in pickers do
					update()
				end
			end)
		end
		local blurb = line(frame, 2)
		blurb.TextSize = S.Small
		local function update()
			for id, b in buttons do
				b:SetAttribute("Selected", id == chosen)
			end
			blurb.Text = StartingConditions.STARTS[chosen].blurb
		end
		table.insert(pickers, update)
		update()
		return frame
	end
	local note = line(menu, 1)
	local picker = startPicker(menu, 3)
	local play = big(menu, "Play", 2, function()
		enter("Play")
	end, GOLD)

	-- Warns that a new settlement deletes the saved one. A player has one saved town.
	local confirm = new("Frame", { BackgroundTransparency = 1, Visible = false, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4, Parent = panel }, {
		new("UIListLayout", { HorizontalAlignment = align, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	label({ Text = "Warning", FontFace = F.Title, TextSize = 28, TextColor3 = Color3.fromRGB(226, 112, 88), LayoutOrder = 0, ZIndex = 102, Parent = confirm })
	local question = line(confirm, 1)
	startPicker(confirm, 2)
	-- Last, so a double-click on New settlement cannot land on it.
	local delete = big(confirm, "Delete and start new", 5, function()
		enter("NewTown")
	end)
	delete.Name = "DeleteTown"
	big(confirm, "Back", 4, function()
		confirm.Visible = false
		menu.Visible = true
	end)
	local fresh = big(menu, "New settlement", 4, function()
		question.Text = `Starting a new town will delete your old town and its seeds. You cannot get it back.\n\nYour old town: {state:GetAttribute("SavedTown") or "saved"}`
		menu.Visible = false
		confirm.Visible = true
	end)
	local function refresh()
		local phase = state:GetAttribute("Phase")
		local saved = phase == "Saved"
		play.Visible = saved or phase == "New" or phase == "Ready"
		picker.Visible = phase == "New"
		play.Text = if saved then "Continue" else "Play"
		fresh.Visible = saved
		local text = (state:GetAttribute("LoadNote") :: string?) or (if saved then state:GetAttribute("SavedTown") :: string? elseif phase == "Loading" then "Loading your settlement…" else nil)
		if Players.LocalPlayer:GetAttribute("SentAway") then
			text, play.Visible, fresh.Visible, picker.Visible = "Opening a server for your settlement…", false, false, false
		end
		note.Text = text or ""
		note.Visible = text ~= nil
	end
	watch({ "Phase", "SavedTown", "LoadNote" }, refresh)
	Players.LocalPlayer:GetAttributeChangedSignal("SentAway"):Connect(refresh)
	big(menu, "Settings", 5, function()
		menu.Visible = false
		settings.Visible = true
	end, PINE)

	-- Settings: interface size and building grid snap.
	local player = Players.LocalPlayer
	label({ Text = "Interface size", FontFace = F.Heading, TextColor3 = C.Parchment, LayoutOrder = 1, ZIndex = 102, Parent = settings })
	local sizes = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(300, 32), LayoutOrder = 2, Parent = settings }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8) }),
	})
	local sizeButtons = {}
	for i, opt in { { "Small", 0.85 }, { "Normal", 1 }, { "Large", 1.2 } } do
		sizeButtons[i] = Widgets.button({ Text = opt[1], Size = UDim2.fromOffset(90, 30), ZIndex = 102, Parent = sizes }, function()
			player:SetAttribute("UIScale", opt[2])
			for j, b in sizeButtons do
				b:SetAttribute("Selected", j == i)
			end
			rescale()
		end)
	end
	sizeButtons[2]:SetAttribute("Selected", true)
	label({ Text = "Snap buildings to a 1 m grid", FontFace = F.Heading, TextColor3 = C.Parchment, LayoutOrder = 3, ZIndex = 102, Parent = settings })
	local snap: TextButton
	snap = Widgets.button({ Text = "Off", Size = UDim2.fromOffset(90, 30), LayoutOrder = 4, ZIndex = 102, Parent = settings }, function()
		local on = not player:GetAttribute("GridSnap")
		player:SetAttribute("GridSnap", on)
		snap.Text = if on then "On" else "Off"
		snap:SetAttribute("Selected", on)
	end)
	big(settings, "Back", 5, function()
		settings.Visible = false
		menu.Visible = true
	end)
	local controls = label({
		Text = "",
		TextColor3 = C.TextOnFrame,
		TextSize = S.Small,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		TextXAlignment = if holiday then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
		LayoutOrder = 5,
		ZIndex = 102,
		Parent = panel,
	})
	local function controlsText()
		controls.Text = if UserInputService.PreferredInput == Enum.PreferredInput.Touch
			then "Drag to move, pinch to zoom, twist two fingers to turn. Help is under More in the game."
			else "WASD to move, Q and E or right-drag to turn, wheel to zoom. Press H in the game for help."
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(controlsText)
	controlsText()
end

-- Lets another controller add a window that `toggle` opens.
function HudController.register(name: string, window: Frame)
	windows[name] = window
end

function HudController.toggle(name: string, show: boolean?)
	local w = windows[name]
	if w then
		w.Visible = if show == nil then not w.Visible else show
		-- Keep it below the resource bar, unless the player has dragged it somewhere.
		if w.Position.Y.Offset == (placedTop[name] or 120) then
			w.Position = UDim2.new(w.Position.X.Scale, w.Position.X.Offset, w.Position.Y.Scale, windowTop)
			placedTop[name] = windowTop
		end
	end
end

function HudController.start()
	state = ReplicatedStorage:WaitForChild("ColonyState") :: Folder
	remote = ReplicatedStorage:WaitForChild("ColonyRemote") :: RemoteEvent
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = new("ScreenGui", { Name = "Hud", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	local root = new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = gui })

	-- Pixel sizes are designed at 1080p; scale the whole HUD with the window height. On small windows,
	-- and with the Large setting, never so big that the top panels meet or a tall window runs off.
	local uiScale = new("UIScale", { Parent = root })
	local function rescale()
		local view = Workspace.CurrentCamera.ViewportSize
		local h = view.Y
		local user = (Players.LocalPlayer:GetAttribute("UIScale") :: number?) or 1
		local s = math.min(math.clamp(h / 1080, 0.9, 1.5) * user, h / 780, view.X / 1160)
		if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			-- Fingers need bigger buttons. Phones are short, so tall windows shrink to fit (Widgets.window);
			-- the width still has to hold the second row of the top bar beside the calendar.
			s = math.max(s, math.min(h / 480, view.X / 940) * user)
		end
		uiScale.Scale = math.max(s, 0.6)
		root.Size = UDim2.fromScale(1 / uiScale.Scale, 1 / uiScale.Scale)
	end
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(rescale)
	rescale()

	local tooltip = makeTooltip(root)
	HudController.root = root
	HudController.tooltip = tooltip
	resourceBar(root, tooltip)
	datePanel(root, tooltip)
	storesWindow(root)
	jobsWindow(root, tooltip)
	notices(root)
	startScreen(gui, root, uiScale, rescale)

	-- Keep the top panels below Roblox's own top bar (menu, chat, voice), which the HUD ignores.
	-- The resource bar goes beside that bar's buttons, in the part Roblox leaves free (TopbarInset).
	local main = root:WaitForChild("ResourceBar") :: Frame
	local more = root:WaitForChild("MoreBar") :: Frame
	local calendar = root:WaitForChild("Calendar") :: GuiObject
	local stack = root:WaitForChild("Notices") :: GuiObject
	placeTop = function()
		local scale = uiScale.Scale
		local free = GuiService.TopbarInset
		local inset = if free.Max.Y > 0 then free.Max.Y else GuiService:GetGuiInset().Y
		local view = Workspace.CurrentCamera.ViewportSize.X
		local left, right = 0, view
		if free.Width > 0 then
			left, right = free.Min.X, free.Max.X
		end
		-- In the middle of the screen, moved over if Roblox's buttons reach that far.
		local half = main.AbsoluteSize.X / 2 + 8
		local x = if right - left < half * 2 then (left + right) / 2 else math.clamp(view / 2, left + half, right - half)
		local y = math.max((inset - main.AbsoluteSize.Y) / 2, 4) / scale
		main.Position = UDim2.fromOffset(x / scale, y)
		local bottom = y + 44 + 6
		-- The second row is wider: keep it on the screen and clear of the calendar.
		local moreHalf = more.AbsoluteSize.X / 2 / scale
		local room = view / scale - 12 - 230 - 8
		more.Position = UDim2.fromOffset(math.max(math.min(x / scale, room - moreHalf), moreHalf + 8), bottom)
		calendar.Position = UDim2.new(1, -12, 0, math.max(inset, 0) / scale + 8)
		if more.Visible then
			bottom += 44 + 6
		end
		stack.Position = UDim2.new(0.5, 0, 0, bottom) -- below the bars, whose buttons they would cover
		windowTop = math.round(bottom)
	end
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(placeTop)
	uiScale:GetPropertyChangedSignal("Scale"):Connect(placeTop)
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeTop)
	for _, bar in { main, more } do
		bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeTop)
	end
	placeTop()
	gui.Parent = playerGui
end

return HudController
