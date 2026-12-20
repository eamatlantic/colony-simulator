--!strict
-- Covers the view with a walnut-and-parchment card while the server builds the world, so players
-- do not see terrain that is still drawing (holes, trees over empty ground). Shown only while the
-- workspace attribute WorldReady is false; fades out when it turns true.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme"))
local Widgets = require(UIFolder:WaitForChild("Widgets"))

local C, F, S = Theme.Colour, Theme.Font, Theme.Size
local new = Widgets.new

local LoadingController = {}

function LoadingController.start()
	local gui = new("ScreenGui", {
		Name = "LoadingCover",
		DisplayOrder = 100, -- above the HUD
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		Enabled = false,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local cover = new("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Frame,
		Parent = gui,
	})
	local card = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(360, 90),
		BackgroundColor3 = C.Parchment,
		Parent = cover,
	}, {
		new("UIStroke", { Color = C.Brass, Thickness = S.Stroke }),
		new("UICorner", { CornerRadius = UDim.new(0, S.Corner) }),
	})
	new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.fromOffset(0, 10),
		BackgroundTransparency = 1,
		FontFace = F.Title,
		TextSize = S.Title + 4,
		TextColor3 = C.InkDark,
		Text = "Preparing the land",
		Parent = card,
	})
	new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.fromOffset(0, 54),
		BackgroundTransparency = 1,
		FontFace = F.Body,
		TextSize = S.Body,
		TextColor3 = C.InkMuted,
		Text = "Rivers, hills and forests are taking shape…",
		Parent = card,
	})

	local function update()
		local ready = workspace:GetAttribute("WorldReady")
		if ready == false then
			cover.GroupTransparency = 0
			gui.Enabled = true
		elseif gui.Enabled then
			local tween = TweenService:Create(cover, TweenInfo.new(0.8), { GroupTransparency = 1 })
			tween.Completed:Once(function()
				gui.Enabled = workspace:GetAttribute("WorldReady") == false
			end)
			tween:Play()
		end
	end
	workspace:GetAttributeChangedSignal("WorldReady"):Connect(update)
	update()
end

return LoadingController
