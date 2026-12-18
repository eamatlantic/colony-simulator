--!strict
-- UI theme: colours, fonts, sizes and motion for every screen. Colours come from Palette.UI.
-- Sizes are pixels at 1080p; the HUD's UIScale adapts them to the window height.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Palette"))

local UI = Palette.UI

local Theme = {}

Theme.Colour = table.freeze({
	Frame = UI.DarkWalnut, -- window frames and the resource bar
	FrameLight = UI.WeatheredOak, -- bevels, pressed buttons, empty bars
	Parchment = UI.AgedParchment, -- window interiors
	Brass = UI.AntiqueBrass, -- trims, highlights, progress
	Good = UI.ForestGreen,
	Warn = UI.OxideRed,
	InkDark = Color3.fromHex("#2B2019"), -- text on parchment
	InkMuted = Color3.fromHex("#6B5A47"), -- secondary text on parchment
	TextOnFrame = UI.AgedParchment, -- text on walnut
})

-- Fondamento is a calligraphic serif for titles; Merriweather is a sturdy serif that stays
-- readable at body sizes.
Theme.Font = table.freeze({
	Title = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Regular),
	Heading = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold),
	Body = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular),
	Number = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold),
})

Theme.Size = table.freeze({
	Body = 15, -- at least 14 px at 1080p (UI_DESIGN_SYSTEM.md)
	Small = 13,
	Heading = 17,
	Title = 22,
	Corner = 3, -- slight softening; frames stay mostly square like carpentry
	Stroke = 2,
})

Theme.Motion = table.freeze({
	Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Open = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
})

return table.freeze(Theme)
