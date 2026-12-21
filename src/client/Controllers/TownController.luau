--!strict
-- The Town window: one place to see how the settlement is doing. People, homes, supplies against
-- what is needed, births, deaths and marriages, and the latest news. Numbers come from
-- ReplicatedStorage.ColonyState and the attributes the server keeps on villagers and houses.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme"))
local Widgets = require(UIFolder:WaitForChild("Widgets"))
local Hud = require(script.Parent:WaitForChild("HudController"))
local Colony = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Colony"))

local C, F, S = Theme.Colour, Theme.Font, Theme.Size
local new, label = Widgets.new, Widgets.label

local REFRESH = 0.5 -- seconds between updates while the window is open
local NEWS_KEPT = 5
local WINTER_MONTHS = 3

local TownController = {}

export type Homes = { count: number, empty: number, freeBeds: number, firewood: number, winterFirewood: number }

-- Finished houses, and the firewood held (in storage and at home) against what one winter burns.
function TownController.homes(): Homes
	local state = ReplicatedStorage:WaitForChild("ColonyState")
	local colony = workspace:FindFirstChild("Colony")
	local villagers = colony and colony:FindFirstChild("Villagers")
	local buildings = colony and colony:FindFirstChild("Buildings")
	local living: { [number]: number } = {} -- building id -> people living there
	for _, v in if villagers then villagers:GetChildren() else {} do
		local id = v:GetAttribute("HomeId") :: number?
		if id then
			living[id] = (living[id] or 0) + 1
		end
	end
	local out: Homes = { count = 0, empty = 0, freeBeds = 0, firewood = (state:GetAttribute("Firewood") :: number?) or 0, winterFirewood = 0 }
	for _, b in if buildings then buildings:GetChildren() else {} do
		local id = b:GetAttribute("BuildingId") :: number?
		if id and b:GetAttribute("Category") == "House" and b:GetAttribute("Kind") == "Building" then
			local people = living[id] or 0
			out.count += 1
			out.freeBeds += math.max(0, ((b:GetAttribute("Beds") :: number?) or 0) - people)
			if people > 0 then
				out.firewood += (b:GetAttribute("HomeFirewood") :: number?) or 0
				out.winterFirewood += Colony.FIREWOOD_PER_HOUSE_WINTER_MONTH * WINTER_MONTHS
			else
				out.empty += 1
			end
		end
	end
	return out
end

function TownController.start()
	local state = ReplicatedStorage:WaitForChild("ColonyState")
	local remote = ReplicatedStorage:WaitForChild("ColonyRemote") :: RemoteEvent
	local tooltip = Hud.tooltip :: (GuiObject, string) -> ()
	local function attr(name: string): number
		return (state:GetAttribute(name) :: number?) or 0
	end

	local window, body = Widgets.window("Town", 320, Hud.root :: Frame)
	window.Position = UDim2.fromOffset(312, 120)
	window.Visible = false
	Hud.register("Town", window)

	local order = 0
	local function section(title: string): Frame
		order += 1
		if order > 1 then
			Hud.divider(body, order * 10 - 1, true)
		end
		local f: Frame = new("Frame", { Name = title, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order * 10, Parent = body }, {
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1) }),
		})
		label({ Text = title, FontFace = F.Heading, TextSize = S.Heading, Parent = f })
		return f
	end
	-- One line: a name on the left, a value on the right. `bad` paints the value red.
	local line = 0
	local function entry(parent: Frame, name: string, tip: string?): (string, boolean?) -> ()
		line += 1
		local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 21), LayoutOrder = line, Parent = parent })
		label({ Text = name, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Parent = r })
		local value = label({ FontFace = F.Number, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Parent = r })
		if tip then
			tooltip(r, tip)
		end
		return function(text: string, bad: boolean?)
			value.Text = text
			value.TextColor3 = if bad then C.Warn else C.InkDark
		end
	end

	local people = section("People")
	local adults = entry(people, "Adults")
	local elders = entry(people, "Of them, elders", `Aged {Colony.LIFE.elder} or more. They still work, but old age can take them.`)
	local children = entry(people, "Children", `They start work after {Colony.CHILD_MONTHS} months.`)

	local homes = section("Homes")
	local houses = entry(homes, "Houses")
	local beds = entry(homes, "Free beds", "Married couples only have children while their home has a free bed.")
	local homeless = entry(homes, "People without a home", "They freeze in winter. Build houses under Build, Housing.")
	local couples = entry(homes, "Couples waiting for a house", "They marry and move in as soon as a house is empty.")

	local supplies = section("Supplies")
	local food = entry(supplies, "Food in storage lasts")
	local firewood = entry(supplies, "Firewood for a winter", "What storage and homes hold, against what every lived-in house burns in one winter.")
	local tools = entry(supplies, "Adults without a tool", "They work slowly. A blacksmith makes tools.")
	local clothes = entry(supplies, "People without warm clothes", "They get cold in winter. A tailor makes clothing.")

	local year = section("This year (last year)")
	local births = entry(year, "Births")
	local marriages = entry(year, "Marriages")
	local deaths = entry(year, "Deaths")

	local news = section("Latest news")
	local newsText = label({ Text = "Nothing yet.", TextColor3 = C.InkMuted, TextSize = S.Small, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 100, Parent = news })
	local kept: { string } = {}
	remote.OnClientEvent:Connect(function(kind, text, isNews)
		if kind ~= "Notice" or type(text) ~= "string" or not isNews then
			return
		end
		local month = attr("Month")
		table.insert(kept, 1, `{Colony.season(month)}, year {math.floor(month) // 12 + 1}: {text}`)
		kept[NEWS_KEPT + 1] = nil
		newsText.Text = table.concat(kept, "\n")
	end)

	local function refresh()
		local colony = workspace:FindFirstChild("Colony")
		local villagers = colony and colony:FindFirstChild("Villagers")
		if not villagers then
			return
		end
		local old, noTool, noClothes = 0, 0, 0
		for _, v in villagers:GetChildren() do
			old += if v:GetAttribute("Elder") then 1 else 0
			noTool += if v:GetAttribute("Role") ~= "Child" and v:GetAttribute("ToolMonths") == 0 then 1 else 0
			noClothes += if v:GetAttribute("ClothesMonths") == 0 then 1 else 0
		end
		local h = TownController.homes()
		adults(tostring(attr("Adults")))
		elders(tostring(old))
		children(tostring(attr("Children")))
		houses(if h.empty > 0 then `{h.count}, {h.empty} empty` else tostring(h.count))
		beds(tostring(h.freeBeds))
		homeless(tostring(attr("Homeless")), attr("Homeless") > 0)
		couples(tostring(attr("CouplesWaiting")))
		local eaten = attr("Adults") * Colony.FOOD_PER_ADULT_MONTH + attr("Children") * Colony.FOOD_PER_CHILD_MONTH
		local months = if eaten > 0 then math.floor(attr("Food") / eaten) else 0
		food(if months == 1 then "1 month" elseif months < 1 then "under a month" else `{months} months`, months < 3 and eaten > 0)
		firewood(`{Hud.formatCount(h.firewood)} of {h.winterFirewood}`, h.firewood < h.winterFirewood)
		tools(tostring(noTool), noTool > 0)
		clothes(tostring(noClothes), noClothes > 0)
		births(`{attr("BirthsThisYear")} ({attr("BirthsLastYear")})`)
		marriages(`{attr("MarriagesThisYear")} ({attr("MarriagesLastYear")})`)
		deaths(`{attr("DeathsThisYear")} ({attr("DeathsLastYear")})`)
	end
	window:GetPropertyChangedSignal("Visible"):Connect(function()
		if window.Visible then
			refresh()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(REFRESH)
			if window.Visible then
				refresh()
			end
		end
	end)
end

return TownController
