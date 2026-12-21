--!strict
-- Everything the player hears: nature by season, water near the view, villagers at work in time with
-- their swings, interface clicks, news and warnings, and now and then a lute tune. Also the Sound window.
-- Sounds and volumes are in Shared/Config/Sounds. All playback is local to this client.
--
-- Wiring: AudioPlayer > (AudioEmitter > AudioListener for sounds in the world) > one fader per setting > speakers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme"))
local Widgets = require(UIFolder:WaitForChild("Widgets"))
local Hud = require(script.Parent:WaitForChild("HudController"))
local Agents = require(script.Parent:WaitForChild("AgentController"))
local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Colony = require(Config:WaitForChild("Colony"))
local Sounds = require(Config:WaitForChild("Sounds"))

local C, F, S = Theme.Colour, Theme.Font, Theme.Size
local new, label = Widgets.new, Widgets.label

local SoundController = {}

local GROUP = "Settlement" -- our emitters and listener; Roblox's own listener does not hear them
local VOICES = 2 -- how many of the same sound can overlap in the world
local STEPS = 10 -- volume settings run from 0 to this

local folder: Folder
local faders: { [string]: AudioFader } = {}
local levels: { [string]: number } = { Music = 5, Nature = 7, Work = 7, Alerts = 7 }

local function wire(from: Instance, to: Instance)
	new("Wire", { SourceInstance = from, TargetInstance = to, Parent = to })
end

local function applyLevel(name: string)
	-- Squared, so each step sounds like an even change. 7 is the level the sounds are mixed for.
	faders[name].Volume = math.min((levels[name] / 7) ^ 2, 3)
end

-- A player for one sound, or nil if it has no asset yet.
local function player(name: string, target: Instance, looping: boolean?): AudioPlayer?
	local sound = Sounds.LIST[name]
	if not sound or sound.id == 0 then
		return nil
	end
	local p = new("AudioPlayer", { Name = name, Asset = `rbxassetid://{sound.id}`, Volume = sound.volume, Looping = looping == true, Parent = folder })
	if sound.length > 0 then
		p.PlaybackRegion = NumberRange.new(sound.from, sound.from + sound.length)
	end
	wire(p, target)
	return p
end

local function restart(p: AudioPlayer, from: number?)
	p:Stop()
	p.TimePosition = p.PlaybackRegion.Min + (from or 0)
	p:Play()
end

----------------------------------------------------------------------------------------------------
-- Flat sounds: interface, news

local flat: { [string]: AudioPlayer } = {}
local lastPlayed: { [string]: number } = {}

local function playFlat(name: string, gap: number?)
	local now = os.clock()
	local p = flat[name]
	if p and now - (lastPlayed[name] or -math.huge) >= (gap or 0) then
		lastPlayed[name] = now
		restart(p)
	end
end

-- The sound for a line of news. Lines are written by the server's notice() calls.
local function noticeSound(text: string, news: boolean): string
	if not news then
		return "ui_refuse" -- an answer to something this player just tried
	elseif text:find("^Goal met") then
		return "goal"
	elseif text:find("was born") or text:find("have married") or text:find("old enough") then
		return "good_news"
	elseif text:find("has died") or text:find("frost killed") or text:find("not enough food") then
		return "bell"
	end
	return "news"
end

----------------------------------------------------------------------------------------------------
-- Sounds in the world

type Voice = { spot: Attachment, player: AudioPlayer, volume: number }
local voices: { [string]: { Voice } } = {}

local function emitter(spot: Attachment, falloff: { [number]: number }): AudioEmitter
	local e = new("AudioEmitter", { AudioInteractionGroup = GROUP, Parent = spot }) :: AudioEmitter
	e:SetDistanceAttenuation(falloff)
	return e
end

local function playAt(name: string, at: Vector3, from: number?)
	for _, v in voices[name] or {} do
		if not v.player.IsPlaying then
			v.spot.WorldPosition = at
			v.player.PlaybackSpeed = 0.94 + math.random() * 0.12
			v.player.Volume = v.volume * (0.75 + math.random() * 0.25)
			restart(v.player, from)
			return
		end
	end
	-- Every copy is busy: enough people are making that noise already.
end

local WORK: { [string]: Sounds.Work } = {}
for _, entry in Sounds.WORK do
	WORK[entry[1]] = entry[2]
end

local swings: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function onSwing(state: Folder, model: Model, at: Vector3)
	if state:GetAttribute("Speed") == 0 then
		return
	end
	local task = model:GetAttribute("Task") :: string?
	local work = task and WORK[task:match("^%a+") or ""]
	if not work then
		return
	end
	local count = (swings[model] or math.random(0, work.every - 1)) + 1
	swings[model] = count
	if count % work.every == 0 then
		playAt(work.sounds[math.random(#work.sounds)], at + Vector3.new(0, 3, 0))
	end
end

-- Plays a tree coming down when someone who was felling starts carrying logs away.
local function watchFelling(model: Instance)
	if not model:IsA("Model") or model:GetAttribute("Kind") ~= "Villager" then
		return
	end
	local felling = false
	model:GetAttributeChangedSignal("Task"):Connect(function()
		local text = (model:GetAttribute("Task") :: string?) or ""
		if felling and text:find("^Carrying Logs") then
			playAt("treefall", model:GetPivot().Position, 1.1) -- from where the trunk goes over: the tree is already gone
		end
		felling = text:find("^Felling") ~= nil
	end)
end

----------------------------------------------------------------------------------------------------
-- Nature and music

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }

-- The nearest water to the middle of the view, looking outwards in rings.
local function nearestWater(): Vector3?
	local camera = workspace.CurrentCamera
	local hit = workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * 1200, groundParams)
	local centre = if hit then hit.Position else camera.CFrame.Position
	for _, radius in { 0, 25, 50, 80, 120, 170 } do
		local count = if radius == 0 then 1 elseif radius < 80 then 8 else 20 -- close enough together not to step over a river
		for k = 1, count do
			local angle = k * 2 * math.pi / count
			local from = centre + Vector3.new(math.cos(angle) * radius, 400, math.sin(angle) * radius)
			local ground = workspace:Raycast(from, Vector3.new(0, -1200, 0), groundParams)
			if ground and ground.Material == Enum.Material.Water then
				return ground.Position
			end
		end
	end
	return nil
end

local function nature(state: Folder)
	local loops: { [string]: AudioPlayer } = {}
	for _, name in { "amb_breeze", "amb_winter", "amb_birds", "amb_crickets" } do
		local p = player(name, faders.Nature, true)
		if p then
			p.Volume = 0
			loops[name] = p
		end
	end
	local spot = new("Attachment", { Name = "Water", Parent = workspace.Terrain }) :: Attachment
	-- The river has its own listener so that it follows the Nature setting.
	local ear = new("AudioListener", { AudioInteractionGroup = GROUP .. "Water", Parent = workspace.CurrentCamera })
	wire(ear, faders.Nature)
	local river = player("amb_river", emitter(spot, Sounds.RIVER_FALLOFF), true)
	if river then
		(spot:FindFirstChildOfClass("AudioEmitter") :: AudioEmitter).AudioInteractionGroup = GROUP .. "Water"
		river.Volume = 0
	end
	local water: Vector3? = nil
	local nextLook = 0
	while true do
		local dt = task.wait(0.2)
		local mix = Sounds.SEASONS[Colony.season((state:GetAttribute("Month") :: number?) or 0)]
		local k = 1 - math.exp(-dt / 3) -- a season fades in over a few seconds
		for name, p in loops do
			local goal = (mix[name] or 0) * Sounds.LIST[name].volume
			p.Volume += (goal - p.Volume) * k
			if goal > 0 and not p.IsPlaying then
				p:Play()
			elseif goal == 0 and p.Volume < 0.005 and p.IsPlaying then
				p:Stop()
			end
		end
		if river then
			if os.clock() >= nextLook then
				nextLook = os.clock() + 0.6
				water = nearestWater()
				if water and river.Volume < 0.02 then
					spot.WorldPosition = water
				end
			end
			if water then
				spot.WorldPosition = spot.WorldPosition:Lerp(water, 1 - math.exp(-dt * 2))
			end
			local goal = if water then Sounds.LIST.amb_river.volume else 0
			river.Volume += (goal - river.Volume) * (1 - math.exp(-dt * 1.5))
			if water and not river.IsPlaying then
				river:Play()
			elseif not water and river.Volume < 0.01 and river.IsPlaying then
				river:Stop()
			end
		end
	end
end

-- On the main menu the hearth tune plays over and over. In the settlement: one tune, then a few
-- quiet minutes. Winter keeps to the darker one.
local function music(state: Folder, root: Frame)
	local hearth = player("music_hearth", faders.Music)
	local meadow = player("music_meadow", faders.Music)
	if not (hearth and meadow) then
		return
	end
	local last: AudioPlayer? = nil
	task.wait(1)
	while true do
		local menu = not root.Visible
		local winter = Colony.season((state:GetAttribute("Month") :: number?) or 0) == "Winter"
		local tune = if menu or winter or last == meadow then hearth else meadow
		last = tune
		restart(tune)
		tune.Ended:Wait()
		if not root.Visible then
			task.wait(2)
		else
			task.wait(math.random(100, 200))
		end
	end
end

----------------------------------------------------------------------------------------------------

local function soundWindow(root: Frame, tooltip: (GuiObject, string) -> ())
	local window, body = Widgets.window("Sound", 260, root)
	window.Position = UDim2.fromOffset(642, 120)
	window.Visible = false
	for i, entry in
		{
			{ "Music", "Lute tunes, with quiet in between" },
			{ "Nature", "Wind, birds, crickets and water" },
			{ "Work", "Villagers chopping, building, digging and forging" },
			{ "Alerts", "Clicks, news and warnings" },
		}
	do
		local name = entry[1]
		local r = new("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = i, Parent = body })
		label({ Text = name, FontFace = F.Heading, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Parent = r })
		local value = label({ FontFace = F.Number, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -72, 0.5, 0), Parent = r })
		local function set(d: number)
			levels[name] = math.clamp(levels[name] + d, 0, STEPS)
			value.Text = if levels[name] == 0 then "Off" else tostring(levels[name])
			applyLevel(name)
		end
		for k, step in { -1, 1 } do
			Widgets.button({
				Text = if step < 0 then "−" else "+",
				Size = UDim2.fromOffset(28, 26),
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, if k == 1 then -34 else 0, 0.5, 0),
				Parent = r,
			}, function()
				set(step)
			end)
		end
		set(0)
		tooltip(r, entry[2])
	end
	label({ Text = "Each runs from Off to 10.", TextColor3 = C.InkMuted, TextSize = S.Small, LayoutOrder = 9, Parent = body })
	Hud.register("Sound", window)
end

function SoundController.start()
	local state = ReplicatedStorage:WaitForChild("ColonyState") :: Folder
	local remote = ReplicatedStorage:WaitForChild("ColonyRemote") :: RemoteEvent
	local root = Hud.root :: Frame
	folder = new("Folder", { Name = "SettlerootAudio", Parent = SoundService })
	local output = new("AudioDeviceOutput", { Parent = folder })
	for name in levels do
		local fader = new("AudioFader", { Name = name, Parent = folder })
		wire(fader, output)
		faders[name] = fader
		applyLevel(name)
	end
	soundWindow(root, Hud.tooltip :: any)

	for _, name in { "ui_click", "ui_window", "ui_place", "ui_refuse", "news", "good_news", "goal", "bell" } do
		local p = player(name, faders.Alerts)
		if p then
			flat[name] = p
		end
	end
	Widgets.hooks.press = function()
		playFlat("ui_click", 0.04)
	end
	for _, window in root:GetChildren() do
		if window:IsA("Frame") and window.Name:find("Window$") then
			window:GetPropertyChangedSignal("Visible"):Connect(function()
				playFlat("ui_window", 0.1)
			end)
		end
	end

	task.spawn(music, state, root) -- the menu has music too
	-- The rest starts once the player has entered the settlement.
	if not root.Visible then
		root:GetPropertyChangedSignal("Visible"):Wait()
	end
	remote.OnClientEvent:Connect(function(kind, text, news)
		if kind == "Notice" and type(text) == "string" then
			playFlat(noticeSound(text, news == true), 1.5)
		end
	end)
	-- The bell also rings when a new warning appears under the calendar.
	local function warningCount(): number
		local text = (state:GetAttribute("Warnings") :: string?) or ""
		return if text == "" then 0 else #text:split("\n")
	end
	local warnings = warningCount()
	state:GetAttributeChangedSignal("Warnings"):Connect(function()
		local n = warningCount()
		if n > warnings then
			playFlat("bell", 20)
		end
		warnings = n
	end)

	-- Work, heard from the camera.
	local listener = new("AudioListener", { AudioInteractionGroup = GROUP, Parent = workspace.CurrentCamera })
	wire(listener, faders.Work)
	for name in Sounds.LIST do
		if name:find("_%d$") or name == "treefall" then
			voices[name] = {}
			for _ = 1, VOICES do
				local spot = new("Attachment", { Name = "WorkSound", Parent = workspace.Terrain }) :: Attachment
				local p = player(name, emitter(spot, Sounds.WORK_FALLOFF))
				if p then
					table.insert(voices[name], { spot = spot, player = p, volume = Sounds.LIST[name].volume })
				else
					spot:Destroy()
				end
			end
		end
	end
	Agents.hooks.swing = function(model: Model, at: Vector3)
		onSwing(state, model, at)
	end
	local tags = game:GetService("CollectionService")
	for _, model in tags:GetTagged("Agent") do
		watchFelling(model)
	end
	tags:GetInstanceAddedSignal("Agent"):Connect(watchFelling)

	-- A knock when a new building site or field is set down.
	task.delay(3, function() -- after a saved town's own sites have arrived
		local buildings = workspace:WaitForChild("Colony"):WaitForChild("Buildings")
		buildings.ChildAdded:Connect(function(model)
			if model:GetAttribute("Kind") == "Site" or model.Name:find("^CropField") then
				playFlat("ui_place", 0.3)
			end
		end)
	end)

	task.spawn(nature, state)
end

return SoundController
