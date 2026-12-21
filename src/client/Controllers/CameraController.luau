--!strict
-- Strategy camera: orbits a focus point on the ground. The player never controls an avatar.
--
-- Keyboard and mouse: WASD or arrow keys pan, Q / E rotate, mouse wheel or T / F zoom,
-- hold the middle or right mouse button and drag to rotate and tilt.
-- Gamepad: left stick pans, right stick rotates and tilts, L1 / R1 zoom.
-- Touch: drag one finger to move over the land, pinch to zoom, twist two fingers to turn. While a
-- tool draws boxes with one finger (BuildController sets `oneFingerPans`), two fingers move the map.
--
-- Input uses the Input Action System. The context is built in code so it lives in the repo,
-- and it sinks its keys at high priority so the default player scripts never see them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Scale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Scale"))

local M = Scale.STUDS_PER_METRE

local SETTINGS = table.freeze({
	MinDistance = 12 * M, -- closest zoom, metres from focus
	MaxDistance = 90 * M,
	MinPitch = math.rad(28), -- looking across the village when zoomed in
	MaxPitch = math.rad(68), -- looking down on the map when zoomed out
	PanSpeed = 1.1, -- fraction of the camera distance per second
	RotateSpeed = math.rad(110), -- degrees per second at full key or stick
	MouseRotate = math.rad(0.2), -- per pixel of mouse drag
	MouseTilt = math.rad(0.12),
	WheelStep = 0.14, -- fraction of distance per wheel notch
	HoldZoomSpeed = 1.2, -- fraction of distance per second for keys and shoulder buttons
	Smoothing = 12, -- higher is snappier
	MapHalfSize = 125 * M, -- keep the focus on the map (replaced by workspace MapSizeM when a world exists)
	MinEyeHeight = 4.5 * M, -- above the ground under the eye, so the view clears hills
	RoofClearance = 1.5 * M, -- above a building the eye is over
	RoofReach = 7 * M, -- the eye starts to rise this far from a building
})

local CameraController = {}

type State = {
	focus: Vector3,
	yaw: number,
	tilt: number, -- 0..1 offset added to the zoom-driven pitch
	distance: number,
}

local function makeAction(context: InputContext, name: string, kind: Enum.InputActionType): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = kind
	action.Parent = context
	return action
end

local function bind(action: InputAction, name: string, props: { [string]: any })
	local binding = Instance.new("InputBinding")
	binding.Name = name
	for key, value in props do
		(binding :: any)[key] = value
	end
	binding.Parent = action
end

local function buildContext(): (InputContext, { [string]: InputAction })
	local folder = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	folder.Name = "Inputs"
	folder.Parent = ReplicatedStorage
	local old = folder:FindFirstChild("StrategyCamera")
	if old then
		old:Destroy()
	end

	local context = Instance.new("InputContext")
	context.Name = "StrategyCamera"
	context.Priority = 2000
	context.Sink = true
	context.Parent = folder

	local K = Enum.KeyCode
	local pan = makeAction(context, "Pan", Enum.InputActionType.Direction2D)
	bind(pan, "Keyboard", { Up = K.W, Down = K.S, Left = K.A, Right = K.D })
	bind(pan, "Arrows", { Up = K.Up, Down = K.Down, Left = K.Left, Right = K.Right })
	bind(pan, "Gamepad", { KeyCode = K.Thumbstick1 })

	local orbit = makeAction(context, "Orbit", Enum.InputActionType.Direction2D)
	bind(orbit, "Keyboard", { Left = K.Q, Right = K.E })
	bind(orbit, "Gamepad", { KeyCode = K.Thumbstick2 })

	local zoomHold = makeAction(context, "ZoomHold", Enum.InputActionType.Direction1D)
	bind(zoomHold, "Keyboard", { Up = K.T, Down = K.F })
	bind(zoomHold, "Gamepad", { Up = K.ButtonR1, Down = K.ButtonL1 })

	local zoomWheel = makeAction(context, "ZoomWheel", Enum.InputActionType.Direction1D)
	bind(zoomWheel, "Mouse", { KeyCode = K.MouseWheel })

	local drag = makeAction(context, "DragRotate", Enum.InputActionType.Bool)
	bind(drag, "Middle", { KeyCode = K.MouseMiddleButton })
	bind(drag, "Right", { KeyCode = K.MouseRightButton })

	return context, { Pan = pan, Orbit = orbit, ZoomHold = zoomHold, ZoomWheel = zoomWheel, DragRotate = drag }
end

local function groundHeight(x: number, z: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	params.IgnoreWater = false
	local hit = workspace:Raycast(Vector3.new(x, 1000, z), Vector3.new(0, -1200, 0), params) -- generated mountains reach about 100 m (400 studs)
	return if hit then hit.Position.Y else 0
end

-- Where the buildings are, so the eye can pass over them. Placement previews are elsewhere.
type Block = { cf: CFrame, half: Vector3 }
local blocks: { [Instance]: Block } = {}

local function watchBuildings()
	local folder = workspace:WaitForChild("Colony"):WaitForChild("Buildings")
	local function add(model: Instance)
		if model:IsA("Model") and model.Parent == folder then
			local cf, size = model:GetBoundingBox()
			blocks[model] = { cf = cf, half = size / 2 }
		end
	end
	folder.ChildAdded:Connect(function(model)
		add(model)
		task.delay(1, add, model) -- a new building's parts can arrive after the model itself
	end)
	folder.ChildRemoved:Connect(function(model)
		blocks[model] = nil
	end)
	for _, model in folder:GetChildren() do
		add(model)
	end
end

-- How high the eye must be to clear the buildings it is over or beside, rising smoothly on the way in.
local function clearRoofs(eye: Vector3, floor: number): number
	local reach = SETTINGS.RoofReach
	local need = floor
	for _, b in blocks do
		local top = b.cf.Position.Y + b.half.Y + SETTINGS.RoofClearance
		if top > need then
			local p = b.cf:PointToObjectSpace(eye)
			local dx, dz = math.max(0, math.abs(p.X) - b.half.X), math.max(0, math.abs(p.Z) - b.half.Z)
			local away = math.sqrt(dx * dx + dz * dz)
			if away < reach then
				-- Full height is reached a metre before the wall.
				local t = math.clamp((reach - away) / (reach - M), 0, 1)
				need = math.max(need, floor + (top - floor) * t * t * (3 - 2 * t))
			end
		end
	end
	return need
end

local function pitchFor(distance: number, tilt: number): number
	local t = (distance - SETTINGS.MinDistance) / (SETTINGS.MaxDistance - SETTINGS.MinDistance)
	local p = SETTINGS.MinPitch + (SETTINGS.MaxPitch - SETTINGS.MinPitch) * math.clamp(t, 0, 1) ^ 0.7
	return math.clamp(p + tilt, math.rad(15), math.rad(85))
end

local function cframeFor(s: State): CFrame
	local pitch = pitchFor(s.distance, s.tilt)
	local rot = CFrame.Angles(0, s.yaw, 0) * CFrame.Angles(-pitch, 0, 0)
	local eye = s.focus + rot:VectorToWorldSpace(Vector3.new(0, 0, s.distance))
	local floor = clearRoofs(eye, math.max(s.focus.Y, groundHeight(eye.X, eye.Z)) + SETTINGS.MinEyeHeight)
	if eye.Y < floor then
		eye = Vector3.new(eye.X, floor, eye.Z)
	end
	return CFrame.lookAt(eye, s.focus)
end

-- Glides the view to a place, keeping the zoom and angle. Set once the camera starts.
CameraController.lookAt = function(_position: Vector3) end
-- Whether one finger moves the map. Off while a tool uses one finger to drag out a box.
CameraController.oneFingerPans = true

local TAP_SLOP = 12 -- pixels a finger may wander before a touch counts as a drag

function CameraController.start()
	local camera = workspace.CurrentCamera
	local _, actions = buildContext()
	task.spawn(watchBuildings)

	local target: State = { focus = Vector3.new(0, 0, 0), yaw = math.rad(25), tilt = 0, distance = 45 * M }
	local current: State = table.clone(target)

	-- A generated world publishes its size and starting site; start the view over the settlement.
	local function mapHalf(): number
		local size = workspace:GetAttribute("MapSizeM")
		return if type(size) == "number" then size / 2 * M else SETTINGS.MapHalfSize
	end
	local function focusStart()
		local site = workspace:GetAttribute("StartSite")
		if typeof(site) == "Vector3" then
			target.focus = Vector3.new(site.X, 0, site.Z)
			current.focus = site
		end
	end
	focusStart()
	CameraController.lookAt = function(position: Vector3)
		target.focus = Vector3.new(position.X, 0, position.Z)
	end
	workspace:GetAttributeChangedSignal("StartSite"):Connect(focusStart)

	actions.ZoomWheel.StateChanged:Connect(function(value: number)
		if value ~= 0 then
			target.distance *= 1 - math.sign(value) * SETTINGS.WheelStep
		end
	end)

	local dragging = false
	actions.DragRotate.StateChanged:Connect(function(held: boolean)
		dragging = held
		UserInputService.MouseBehavior = if held then Enum.MouseBehavior.LockCurrentPosition else Enum.MouseBehavior.Default
	end)

	-- Touch. A finger that lands on the interface is left to it.
	local fingers: { [InputObject]: { at: Vector2, from: Vector2 } } = {}
	local count = 0
	local dragging1 = false -- the one finger has moved far enough to be a drag, not a tap
	local function panBy(delta: Vector2)
		-- The land under the finger follows it.
		local fov = math.rad(camera.FieldOfView)
		local perPixel = 2 * math.tan(fov / 2) * current.distance / math.max(camera.ViewportSize.Y, 1)
		local pitch = pitchFor(current.distance, current.tilt)
		local forward = Vector3.new(-math.sin(target.yaw), 0, -math.cos(target.yaw))
		local right = Vector3.new(math.cos(target.yaw), 0, -math.sin(target.yaw))
		local f = target.focus - right * delta.X * perPixel + forward * delta.Y * perPixel / math.max(math.sin(pitch), 0.3)
		local h = mapHalf()
		target.focus = Vector3.new(math.clamp(f.X, -h, h), 0, math.clamp(f.Z, -h, h))
	end
	local function at(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y)
	end
	UserInputService.TouchStarted:Connect(function(input, processed)
		if processed then
			return
		end
		fingers[input] = { at = at(input), from = at(input) }
		count += 1
		dragging1 = false
	end)
	UserInputService.TouchMoved:Connect(function(input)
		local f = fingers[input]
		if not f then
			return
		end
		local now = at(input)
		if count == 1 then
			if CameraController.oneFingerPans then
				if not dragging1 and (now - f.from).Magnitude > TAP_SLOP then
					dragging1 = true
				end
				if dragging1 then
					panBy(now - f.at)
				end
			end
		elseif count == 2 then
			local other: Vector2? = nil
			for i, g in fingers do
				if i ~= input then
					other = g.at
				end
			end
			if other then
				panBy((now - f.at) / 2) -- the midpoint moves half as far as the finger
				local before, after = f.at - other, now - other
				if before.Magnitude > 20 and after.Magnitude > 20 then
					target.distance = math.clamp(target.distance * before.Magnitude / after.Magnitude, SETTINGS.MinDistance, SETTINGS.MaxDistance)
					local turnBy = math.atan2(after.Y, after.X) - math.atan2(before.Y, before.X)
					target.yaw += (turnBy + math.pi) % (2 * math.pi) - math.pi
				end
			end
		end
		f.at = now
	end)
	UserInputService.TouchEnded:Connect(function(input)
		if fingers[input] then
			fingers[input] = nil
			count -= 1
		end
	end)

	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep("StrategyCamera", Enum.RenderPriority.Camera.Value, function(dt: number)
		-- Pan relative to the view direction, faster when zoomed out.
		local pan = actions.Pan:GetState() :: Vector2
		if pan.Magnitude > 0 then
			local forward = Vector3.new(-math.sin(target.yaw), 0, -math.cos(target.yaw))
			local right = Vector3.new(math.cos(target.yaw), 0, -math.sin(target.yaw))
			local step = (right * pan.X + forward * pan.Y) * target.distance * SETTINGS.PanSpeed * dt
			local f = target.focus + step
			local h = mapHalf()
			target.focus = Vector3.new(math.clamp(f.X, -h, h), 0, math.clamp(f.Z, -h, h))
		end

		local orbit = actions.Orbit:GetState() :: Vector2
		target.yaw -= orbit.X * SETTINGS.RotateSpeed * dt
		target.tilt = math.clamp(target.tilt - orbit.Y * SETTINGS.RotateSpeed * 0.5 * dt, -0.4, 0.4)
		if dragging then
			-- In pixels. A MouseDelta input binding gives pixels per second instead, some 60 times as much.
			local delta = UserInputService:GetMouseDelta()
			target.yaw -= delta.X * SETTINGS.MouseRotate
			target.tilt = math.clamp(target.tilt + delta.Y * SETTINGS.MouseTilt, -0.4, 0.4)
		end

		local zoom = actions.ZoomHold:GetState() :: number
		target.distance *= 1 - zoom * SETTINGS.HoldZoomSpeed * dt
		target.distance = math.clamp(target.distance, SETTINGS.MinDistance, SETTINGS.MaxDistance)

		-- Ease toward the target; the focus follows the ground so hills do not swallow the view.
		local a = 1 - math.exp(-SETTINGS.Smoothing * dt)
		local groundFocus = Vector3.new(target.focus.X, groundHeight(target.focus.X, target.focus.Z), target.focus.Z)
		current.focus = current.focus:Lerp(groundFocus, a)
		current.yaw += (target.yaw - current.yaw) * a
		current.tilt += (target.tilt - current.tilt) * a
		current.distance += (target.distance - current.distance) * a
		camera.CFrame = cframeFor(current)
	end)
end

return CameraController
