--!strict
-- First-year goals (Colony.GOALS), listed under the calendar. The first goal still open explains
-- how to meet it. The server decides when a goal is met and publishes it on ColonyState. The panel
-- folds away with its header button and is gone once every goal is met.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme"))
local Widgets = require(UIFolder:WaitForChild("Widgets"))
local Hud = require(script.Parent:WaitForChild("HudController"))
local Town = require(script.Parent:WaitForChild("TownController"))
local Colony = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Colony"))

local C, F, S = Theme.Colour, Theme.Font, Theme.Size
local new, label = Widgets.new, Widgets.label

local REFRESH = 0.5
local FAREWELL = 20 -- seconds the finished list stays up

local GoalsController = {}

function GoalsController.start()
	local state = ReplicatedStorage:WaitForChild("ColonyState")
	local root = Hud.root :: Frame
	local calendar = root:WaitForChild("Calendar") :: Frame
	local scale = root:FindFirstChildOfClass("UIScale") :: UIScale

	local panel = Widgets.walnutPanel({ Name = "Goals", AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(230, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false, Parent = root })
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 10), Parent = panel })
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = panel })
	local function place()
		panel.Position = UDim2.new(1, -12, 0, calendar.Position.Y.Offset + calendar.AbsoluteSize.Y / scale.Scale + 8)
	end
	calendar:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	calendar:GetPropertyChangedSignal("Position"):Connect(place)
	place()

	local header = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 1, Parent = panel })
	local title = label({ Text = "First year", FontFace = F.Title, TextSize = S.Title, TextColor3 = C.Parchment, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Parent = header })
	local list = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = panel }, {
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }),
	})
	local fold: TextButton
	fold = Widgets.button({ Text = "-", Size = UDim2.fromOffset(26, 24), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Parent = header }, function()
		list.Visible = not list.Visible
		fold.Text = if list.Visible then "-" else "+"
	end);
	(Hud.tooltip :: (GuiObject, string) -> ())(fold, "Fold or open the goals")

	type Row = { box: Frame, name: TextLabel, how: TextLabel }
	local rows: { [string]: Row } = {}
	for i, goal in Colony.GOALS do
		local r = new("Frame", { Name = goal.id, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = i, Parent = list }, {
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
		})
		local line = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 1, Parent = r })
		-- A brass box: outlined while the goal is open, filled once it is met.
		local box = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 1, 0.5, 0), Size = UDim2.fromOffset(11, 11), BackgroundColor3 = C.Brass, BorderSizePixel = 0, Parent = line }, {
			new("UIStroke", { Color = C.Brass, Thickness = 1 }),
		})
		rows[goal.id] = {
			box = box,
			name = label({ TextSize = S.Small, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 20, 0.5, 0), Parent = line }),
			how = label({ TextSize = S.Small, TextColor3 = C.TextOnFrame, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 2, Parent = r }),
		}
	end

	local wasOpen = false -- goals were still open earlier in this visit
	local finished = false
	local function refresh()
		if state:GetAttribute("Phase") ~= "Ready" or state:GetAttribute("GoalsDone") == nil then
			return
		end
		if state:GetAttribute("GoalsDone") then
			if wasOpen and not finished then
				finished = true
				title.Text = "All goals met"
				task.delay(FAREWELL, function()
					panel.Visible = false
				end)
			elseif not wasOpen then
				return
			end
		else
			wasOpen = true
			panel.Visible = true
		end
		local homes = Town.homes()
		local current = true -- the next open goal is the one to explain
		for _, goal in Colony.GOALS do
			local r = rows[goal.id]
			local done = state:GetAttribute("Goal" .. goal.id) == true
			local text, how = goal.title, goal.how
			if goal.id == "Homes" and not done then
				text = `{text}: {homes.count} of {state:GetAttribute("GoalHomesTarget") or 0}`
			elseif goal.id == "Winter" then
				local adults = (state:GetAttribute("Adults") :: number?) or 0
				local children = (state:GetAttribute("Children") :: number?) or 0
				local food = (state:GetAttribute("Food") :: number?) or 0
				local need = (adults * Colony.FOOD_PER_ADULT_MONTH + children * Colony.FOOD_PER_CHILD_MONTH) * Colony.WINTER_FOOD_MONTHS
				how ..= `\nFood: {Hud.formatCount(food)} of {Hud.formatCount(need)}\nFirewood: {Hud.formatCount(homes.firewood)} of {homes.winterFirewood}`
				if state:GetAttribute("GoalLost") then
					how = "Hunger or cold has taken someone this year. Try again next winter.\n" .. how
				end
			end
			r.name.Text = text
			r.name.FontFace = if not done and current then F.Heading else F.Body
			r.name.TextColor3 = if not done and current then C.Parchment else C.TextOnFrame
			r.name.TextTransparency = if done then 0.45 else 0
			r.box.BackgroundTransparency = if done then 0 else 1
			r.how.Text = how
			r.how.Visible = not done and current
			if not done then
				current = false
			end
		end
	end
	task.spawn(function()
		while not finished do
			refresh()
			task.wait(REFRESH)
		end
	end)
end

return GoalsController
