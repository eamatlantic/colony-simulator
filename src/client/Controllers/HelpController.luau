--!strict
-- The Help window: the controls, how to give orders, and what keeps a settlement alive. Opened with
-- the Help button (under More) or H. A new settlement opens the More row so the button is easy to find. Keep it in step with the
-- bindings in CameraController and BuildController.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme"))
local Widgets = require(UIFolder:WaitForChild("Widgets"))
local Hud = require(script.Parent:WaitForChild("HudController"))
local Colony = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Colony"))

local C, F, S = Theme.Colour, Theme.Font, Theme.Size
local new, label = Widgets.new, Widgets.label

local WIDTH = 460
local KEYS_WIDTH = 134
local K = Enum.KeyCode

-- One line: what to press (key codes show as the player's own keyboard prints them) and what it
-- does. Without keys it is a plain paragraph with a heading.
type Line = { keys: { Enum.KeyCode | string }?, title: string?, text: string }
type Page = { name: string, sections: { { title: string, lines: { Line } } } }

local PAGES: { Page } = {
	{
		name = "Controls",
		sections = {
			{
				title = "Looking around",
				lines = {
					{ keys = { K.W, K.A, K.S, K.D }, text = "Move over the land. The arrow keys work too." },
					{ keys = { K.Q, K.E }, text = "Turn the view." },
					{ keys = { "Right-drag" }, text = "Turn and tilt the view." },
					{ keys = { "Mouse wheel" }, text = `Zoom. {K.T.Name} and {K.F.Name} zoom too.` },
				},
			},
			{
				title = "Giving orders",
				lines = {
					{ keys = { "Click" }, text = "See who or what something is, and choose how many work there." },
					{ keys = { K.G }, text = "Show or hide the gathering orders." },
					{ keys = { K.B }, text = "Show or hide everything you can build. 1 to 5 open its groups." },
					{ keys = { K.R }, text = "Turn a building before you place it." },
					{ keys = { "Shift" }, text = "Hold while placing to place several." },
					{ keys = { K.V }, text = "While drawing a road, switch between straight and curved." },
					{ keys = { K.N }, text = "Make buildings snap to roads, or stop it." },
					{ keys = { "Right-click" }, text = "Put the tool away." },
					{ keys = { K.H }, text = "Open or close this window." },
				},
			},
			{
				title = "On a phone or tablet",
				lines = {
					{ keys = { "Drag" }, text = "Move over the land." },
					{ keys = { "Pinch" }, text = "Zoom in and out." },
					{ keys = { "Twist" }, text = "Turn the view with two fingers." },
					{ keys = { "Tap" }, text = "See who or what something is, or show a tool where to go." },
					{ keys = { "Buttons" }, text = "While a tool is in hand, the buttons above the build bar place, turn and put it away." },
				},
			},
		},
	},
	{
		name = "First steps",
		sections = {
			{
				title = "How a settlement works",
				lines = {
					{ title = "Mark what to gather", text = "Villagers only fell, quarry and pick what you mark. Open Gather, choose what you want, and drag a box over it." },
					{ title = "Place what to build", text = "Builders bring the logs and stone from storage by themselves. Buildings need clear ground at the door." },
					{ title = "Mine what lies deep", text = "A mining hut beside a stone or iron deposit digs up about twenty times what gathering by hand does. The deposits it could work glow while you place it." },
					{ title = "Draw roads", text = "Open Build, then Roads. Click where a road begins and where it ends, and carry on from there. Builders lay it, and people walk faster on it: the better the road, the faster." },
					{ title = "Take buildings down", text = "Click a finished building and choose Demolish. Builders and labourers take it apart, and half its materials go back to storage." },
					{ title = "Put people to work", text = "Click a finished workplace to add or remove workers. They come from your labourers, so keep some free to haul and gather." },
					{ title = "Let them carry", text = "Workers fetch what they need and families stock their own homes. A store close to the work saves them long walks." },
					{ title = "Take your time", text = "The buttons under the date pause the game or speed it up. You can give orders while it is paused. Your settlement saves by itself." },
				},
			},
		},
	},
	{
		name = "Staying alive",
		sections = {
			{
				title = "What people need",
				lines = {
					{ title = "Food", text = `An adult eats {Colony.FOOD_PER_ADULT_MONTH} a month and a child {Colony.FOOD_PER_CHILD_MONTH}. Have at least {Colony.WINTER_FOOD_MONTHS} months stored when winter begins.` },
					{ title = "A home and firewood", text = `Homes burn firewood in winter, about {Colony.FIREWOOD_PER_HOUSE_WINTER_MONTH * 3} each. A woodcutter splits it from logs. People without a home freeze.` },
					{ title = "Fields", text = "Plant in spring and early summer. Anything still in the ground when winter comes is lost." },
					{ title = "Tools and clothes", text = "Both wear out. A blacksmith makes tools from wood and stone, or better ones from wood and iron ore: click the smithy to choose. A tailor makes clothes from the leather hunters bring." },
					{ title = "New families", text = "Couples marry when a house is empty and have children when it has a free bed. Without new homes a settlement grows old and dies out." },
					{ title = "Keep watch", text = "Warnings appear under the date. Open More at the top, then Town, to see how long your food and firewood will last." },
				},
			},
		},
	},
}

local function keyText(key: Enum.KeyCode | string): string
	if typeof(key) == "EnumItem" then
		local text = UserInputService:GetStringForKeyCode(key :: Enum.KeyCode)
		return if text ~= "" then text else (key :: Enum.KeyCode).Name
	end
	return key :: string
end

local function keycap(text: string, order: number, parent: Instance)
	local cap = Widgets.walnutPanel({ Name = "Key", Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order, Parent = parent })
	new("UISizeConstraint", { MinSize = Vector2.new(12, 0), Parent = cap }) -- the padding comes on top
	new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7), Parent = cap })
	new("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Parent = cap })
	label({ Text = text, FontFace = F.Heading, TextSize = S.Small, TextColor3 = C.TextOnFrame, Parent = cap })
end

local HelpController = {}

function HelpController.start()
	local root = Hud.root :: Frame
	local window, body = Widgets.window("Help", WIDTH, root)
	window.Position = UDim2.new(0.5, -WIDTH / 2, 0, 120)
	window.Visible = false
	Hud.register("Help", window)

	local tabs = new("Frame", { Name = "Tabs", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1, Parent = body }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local pages: { [string]: Frame } = {}
	local buttons: { [string]: TextButton } = {}
	local function open(name: string)
		for id, page in pages do
			page.Visible = id == name
			buttons[id]:SetAttribute("Selected", id == name)
		end
	end

	for p, def in PAGES do
		buttons[def.name] = Widgets.button({ Name = def.name, Text = def.name, Size = UDim2.new(1 / #PAGES, -6, 1, 0), LayoutOrder = p, Parent = tabs }, function()
			open(def.name)
		end)
		local page = new("Frame", { Name = def.name, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 + p, Parent = body }, {
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 7) }),
		})
		pages[def.name] = page
		local order = 0
		for s, section in def.sections do
			order += 1
			if s > 1 then
				Hud.divider(page, order, true)
				order += 1
			end
			label({ Text = section.title, FontFace = F.Heading, TextSize = S.Heading, LayoutOrder = order, Parent = page })
			for _, line in section.lines do
				order += 1
				if line.keys then
					local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = page })
					local caps = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(KEYS_WIDTH, 24), Parent = r }, {
						new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }),
					})
					for i, key in line.keys :: { Enum.KeyCode | string } do
						keycap(keyText(key), i, caps)
					end
					label({ Text = line.text, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.fromOffset(KEYS_WIDTH, 2), Size = UDim2.new(1, -KEYS_WIDTH, 0, 0), Parent = r })
				else
					local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = page }, {
						new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1) }),
					})
					label({ Text = line.title or "", FontFace = F.Heading, LayoutOrder = 1, Parent = r })
					label({ Text = line.text, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 2, Parent = r })
				end
			end
		end
	end
	open(PAGES[1].name)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and root.Visible and input.KeyCode == K.H then
			Hud.toggle("Help")
		end
	end)
	root:GetPropertyChangedSignal("Visible"):Connect(function()
		-- A new settlement opens the More row, so the Help button is in sight without the window in the way.
		if root.Visible and Hud.newTown then
			Hud.showMore(true)
		end
	end)
end

return HelpController
