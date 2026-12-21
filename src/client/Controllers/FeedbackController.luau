--!strict
-- The Feedback window (More > Feedback): players send the developer an idea, a bug or anything
-- else. The server filters each note and keeps the limits (FeedbackService); this only draws the
-- window and shows what the server answered.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme"))
local Widgets = require(UIFolder:WaitForChild("Widgets"))
local Hud = require(script.Parent:WaitForChild("HudController"))

local C, F, S = Theme.Colour, Theme.Font, Theme.Size
local new, label = Widgets.new, Widgets.label

local FeedbackController = {}

local WIDTH = 330
local MAX_CHARS = 500
local KINDS = { "Idea", "Bug", "Other" }
local HINTS = {
	Idea = "What would you like to see in the game?",
	Bug = "What went wrong, and what were you doing when it happened?",
	Other = "Anything else you'd like to tell us.",
}

function FeedbackController.start()
	local remote = ReplicatedStorage:WaitForChild("FeedbackRemote") :: RemoteFunction
	local window, body = Widgets.window("Feedback", WIDTH, Hud.root :: Frame)
	window.Position = UDim2.fromOffset(700, 120)
	window.Visible = false
	Hud.register("Feedback", window)

	label({
		Text = "Ideas and problems go straight to the developer. Every note is read.",
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Parent = body,
	})

	local kind = "Idea"
	local row = new("Frame", { Name = "Kinds", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2, Parent = body }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local kindButtons: { [string]: TextButton } = {}

	local box: TextBox = new("TextBox", {
		Name = "Note",
		Text = "",
		PlaceholderText = HINTS.Idea,
		PlaceholderColor3 = C.InkMuted,
		ClearTextOnFocus = false,
		MultiLine = true,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		FontFace = F.Body,
		TextSize = S.Body,
		TextColor3 = C.InkDark,
		BackgroundColor3 = C.Parchment:Lerp(Color3.new(1, 1, 1), 0.35),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 120),
		LayoutOrder = 3,
		Parent = body,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0, S.Corner) }),
		new("UIStroke", { Color = C.Brass, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
		new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }),
	})

	local footer = new("Frame", { Name = "Footer", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 4, Parent = body })
	local count = label({ Text = `0 / {MAX_CHARS}`, TextSize = S.Small, TextColor3 = C.InkMuted, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Parent = footer })
	local status = label({
		Text = "",
		TextSize = S.Small,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 5,
		Visible = false,
		Parent = body,
	})
	label({
		Text = "Please don't share personal details. Notes are checked by Roblox's text filter.",
		TextSize = S.Small,
		TextColor3 = C.InkMuted,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 6,
		Parent = body,
	})

	local sending = false
	local send: TextButton
	send = Widgets.button({ Name = "Send", Text = "Send", Size = UDim2.fromOffset(90, 28), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Parent = footer }, function()
		if sending then
			return
		end
		sending = true
		send.Text = "Sending…"
		status.Visible = false
		task.spawn(function()
			local ok, kept, message = pcall(function()
				return remote:InvokeServer(kind, box.Text)
			end)
			sending = false
			send.Text = "Send"
			status.Visible = true
			if ok and kept == true then
				box.Text = ""
				status.TextColor3 = C.Good
				status.Text = if type(message) == "string" then message else "Thank you!"
			else
				status.TextColor3 = C.Warn
				status.Text = if ok and type(message) == "string" then message else "The note couldn't be sent just now. Please try again in a minute."
			end
		end)
	end)

	for i, name in KINDS do
		kindButtons[name] = Widgets.button({ Name = name, Text = name, Size = UDim2.fromOffset(72, 28), LayoutOrder = i, Parent = row }, function()
			kind = name
			box.PlaceholderText = HINTS[name]
			for other, b in kindButtons do
				b:SetAttribute("Selected", other == name)
			end
		end)
	end
	kindButtons.Idea:SetAttribute("Selected", true)

	box:GetPropertyChangedSignal("Text"):Connect(function()
		local n = utf8.len(box.Text) or #box.Text
		if n > MAX_CHARS then
			box.Text = box.Text:sub(1, (utf8.offset(box.Text, MAX_CHARS + 1) or MAX_CHARS + 1) - 1)
			return
		end
		count.Text = `{n} / {MAX_CHARS}`
		count.TextColor3 = if n >= MAX_CHARS then C.Warn else C.InkMuted
	end)
end

return FeedbackController
