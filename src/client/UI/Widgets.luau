--!strict
-- Shared UI building blocks: walnut panels, parchment windows, buttons, bars, resource icons.
-- Every screen builds from these so the whole interface keeps one look.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local C, F, S = Theme.Colour, Theme.Font, Theme.Size

local Widgets = {}

-- Set by SoundController: called on every button press.
Widgets.hooks = {} :: { press: (() -> ())? }

local function new(className: string, props: { [string]: any }, children: { Instance }?): any
	local inst = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(inst :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = inst
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end
Widgets.new = new

local function corner(): UICorner
	return new("UICorner", { CornerRadius = UDim.new(0, S.Corner) })
end

local function stroke(colour: Color3, thickness: number?): UIStroke
	return new("UIStroke", { Color = colour, Thickness = thickness or S.Stroke, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

-- Text label with theme defaults.
function Widgets.label(props: { [string]: any }): TextLabel
	local base = {
		BackgroundTransparency = 1,
		FontFace = F.Body,
		TextSize = S.Body,
		TextColor3 = C.InkDark,
		TextXAlignment = Enum.TextXAlignment.Left,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.new(),
	}
	for key, value in props do
		base[key] = value
	end
	return new("TextLabel", base)
end

-- Dark walnut panel with an antique brass trim: the frame for bars and windows.
function Widgets.walnutPanel(props: { [string]: any }): Frame
	local base = { BackgroundColor3 = C.Frame, BorderSizePixel = 0 }
	for key, value in props do
		base[key] = value
	end
	return new("Frame", base, {
		corner(),
		stroke(C.Brass, 1.5),
		-- Subtle top-down bevel: light catches the upper edge of the wood.
		new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)),
		}),
	})
end

-- Button on walnut: brass outline, oak fill on hover, darker when pressed, a soft pop on click.
function Widgets.button(props: { [string]: any }, onClick: () -> ()): TextButton
	local base = {
		BackgroundColor3 = C.Frame,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		FontFace = F.Heading,
		TextSize = S.Body,
		TextColor3 = C.TextOnFrame,
		Size = UDim2.fromOffset(34, 28),
	}
	for key, value in props do
		base[key] = value
	end
	local button: TextButton = new("TextButton", base, { corner(), stroke(C.Brass, 1) })
	local scale = new("UIScale", { Parent = button })
	local hovering = false
	-- A button given its own colours keeps them, a little lighter under the pointer.
	local fill, ink = base.BackgroundColor3 :: Color3, base.TextColor3 :: Color3
	local own = fill ~= C.Frame
	local function paint()
		local selected = button:GetAttribute("Selected") == true
		button.BackgroundColor3 = if selected then C.Brass
			elseif hovering then (if own then fill:Lerp(Color3.new(1, 1, 1), 0.15) else C.FrameLight)
			else fill
		button.TextColor3 = if selected then C.Frame else ink
	end
	button.MouseEnter:Connect(function()
		hovering = true
		paint()
	end)
	button.MouseLeave:Connect(function()
		hovering = false
		paint()
	end)
	button:GetAttributeChangedSignal("Selected"):Connect(paint)
	button.Activated:Connect(function()
		if Widgets.hooks.press then
			Widgets.hooks.press()
		end
		scale.Scale = 0.92
		TweenService:Create(scale, Theme.Motion.Open, { Scale = 1 }):Play()
		onClick()
	end)
	paint()
	return button
end

-- Horizontal fill bar. Returns the bar and a setter for 0..1.
function Widgets.bar(props: { [string]: any }, fillColour: Color3?): (Frame, (number) -> ())
	local base = { BackgroundColor3 = C.FrameLight, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 8) }
	for key, value in props do
		base[key] = value
	end
	local bar: Frame = new("Frame", base, { corner(), stroke(C.Frame, 1) })
	local fill: Frame = new("Frame", {
		BackgroundColor3 = fillColour or C.Brass,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = bar,
	}, { corner() })
	local function set(fraction: number)
		TweenService:Create(fill, Theme.Motion.Open, { Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1) }):Play()
	end
	return bar, set
end

-- Resource icon: a small 3D render of the resource's own Asset Factory model, so icons match
-- the world exactly. Models are baked into ReplicatedStorage.UIIcons (tools/TestMap icons()).
-- Falls back to a brass square if an icon model is missing.
function Widgets.icon(resource: string, px: number): GuiObject
	local folder = ReplicatedStorage:FindFirstChild("UIIcons")
	local source = folder and folder:FindFirstChild(resource)
	if not source or not source:IsA("Model") then
		return new("Frame", { Size = UDim2.fromOffset(px, px), BackgroundColor3 = C.Brass, BorderSizePixel = 0 }, { corner() })
	end
	local viewport: ViewportFrame = new("ViewportFrame", {
		Name = resource .. "Icon",
		Size = UDim2.fromOffset(px, px),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(165, 155, 140),
		LightColor = Color3.fromRGB(255, 244, 225),
		LightDirection = Vector3.new(-0.6, -1, -0.5),
	})
	local model = source:Clone()
	model.Parent = viewport
	local box, size = model:GetBoundingBox()
	local camera = new("Camera", { FieldOfView = 30, Parent = viewport })
	local radius = size.Magnitude / 2
	local distance = radius / math.sin(math.rad(camera.FieldOfView / 2)) * 0.82
	local dir = (Vector3.new(0.85, 0.55, 1)).Unit
	camera.CFrame = CFrame.lookAt(box.Position + dir * distance, box.Position)
	viewport.CurrentCamera = camera
	return viewport
end

-- Parchment window with a walnut title bar. Drag it by the title bar; the close button hides it.
-- Returns the window and its content frame (a vertical list).
function Widgets.window(title: string, width: number, parent: Instance): (Frame, Frame)
	local window: Frame = Widgets.walnutPanel({
		Name = title .. "Window",
		Size = UDim2.fromOffset(width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = parent,
	})
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = window })
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 4),
		Parent = window,
	})

	local titleBar: Frame = new("Frame", {
		Name = "TitleBar",
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = window,
	})
	Widgets.label({
		Text = title,
		FontFace = F.Title,
		TextSize = S.Title,
		TextColor3 = C.Parchment,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 1),
		Parent = titleBar,
	})
	local close = Widgets.button({
		Name = "Close",
		Text = "×",
		TextSize = 20,
		Size = UDim2.fromOffset(24, 24),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Parent = titleBar,
	}, function()
		window.Visible = false
	end)
	close.ZIndex = 2

	-- Native UI dragging, started from the title bar only so clicks inside the window stay clicks.
	local drag = new("UIDragDetector", { Parent = window, Enabled = false })
	titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			drag.Enabled = true
		end
	end)
	drag.DragEnd:Connect(function()
		drag.Enabled = false
	end)

	-- The content sits in a scrolling frame. On a short screen (a phone on its side) a tall window
	-- stops above the bottom edge, clear of the bars at the top, and its content scrolls; the rest of
	-- the time the frame is exactly as tall as the content.
	local scroll: ScrollingFrame = new("ScrollingFrame", {
		Name = "Scroll",
		Size = UDim2.new(1, 0, 0, 0),
		CanvasSize = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = C.Brass,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		LayoutOrder = 2,
		Parent = window,
	})

	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.Parchment,
		BorderSizePixel = 0,
		Parent = scroll,
	}, {
		corner(),
		new("UIPadding", {
			PaddingLeft = UDim.new(0, 14),
			PaddingRight = UDim.new(0, 14),
			PaddingTop = UDim.new(0, 12),
			PaddingBottom = UDim.new(0, 14),
		}),
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }),
		-- Parchment ages towards its edges.
		new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(226, 216, 200)),
			}),
		}),
	})
	local function refit()
		local area = window.Parent
		if not (area and area:IsA("GuiObject")) then
			return
		end
		local areaScale = area:FindFirstChildOfClass("UIScale")
		local unit = if areaScale then areaScale.Scale else 1
		local natural = body.AbsoluteSize.Y / unit
		local height = natural
		if window.Visible then
			local top = area.AbsolutePosition.Y + 110 * unit -- below the bars at the top
			local bottom = area.AbsolutePosition.Y + area.AbsoluteSize.Y - 84 * unit -- above the build bar
			local room = if window.AnchorPoint.Y >= 1
				then window.AbsolutePosition.Y + window.AbsoluteSize.Y - top
				else bottom - window.AbsolutePosition.Y
			local chrome = (window.AbsoluteSize.Y - scroll.AbsoluteSize.Y) / unit
			height = math.min(natural, math.max(room / unit - chrome, 120))
		end
		if math.abs(scroll.Size.Y.Offset - height) > 0.5 then
			scroll.Size = UDim2.new(1, 0, 0, height)
		end
		scroll.CanvasSize = UDim2.new(1, 0, 0, natural)
	end
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
	for _, property in { "AbsolutePosition", "Visible" } do
		window:GetPropertyChangedSignal(property):Connect(refit)
	end
	task.defer(refit)
	return window, body
end

return table.freeze(Widgets)
