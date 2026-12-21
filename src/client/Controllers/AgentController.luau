--!strict
-- Animates villagers and wildlife on the client. The server publishes each walk as a route
-- (Route, points in studs; LegStart in server time, LegDur in real seconds, -1 while paused; LegFace,
-- the way to face on arrival) on models tagged "Agent" (server/Colony/Sim). This moves the anchored
-- parts locally, follows the terrain and building floors with a downward ray, faces the walking direction, bobs while walking, sways while working
-- ("Working") and shows a load on the shoulder ("Carry"). Villagers built on the artist rig (bones named
-- like R15 limbs) also get a procedural pose: arms lowered from the bind A-pose, legs and arms swinging
-- while walking, a chopping motion while working. A held basket (VB_Basket) is hidden while hauling.
--
-- Built for hundreds of villagers: each model's parts hang off one moving root, attributes are read
-- only when they change, people standing still cost nothing, distant ones pose less often, and those
-- out of view are only kept in place.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local AgentController = {}

-- Set by SoundController: called at the bottom of each working swing of a villager in view.
-- `walking` is set by DoorController: called each frame for a villager in view who is on the move.
AgentController.hooks = {} :: { swing: ((Model, Vector3) -> ())?, walking: ((Vector3, Vector3) -> ())? }
local SWING_RATE = 5 -- radians per second of the working motion

local CARRY_COLOURS = {
	Food = Color3.fromRGB(150, 62, 58),
	Logs = Color3.fromRGB(112, 80, 52),
	Stone = Color3.fromRGB(140, 138, 130),
	Iron = Color3.fromRGB(90, 76, 70),
	Firewood = Color3.fromRGB(150, 112, 70),
	Tools = Color3.fromRGB(120, 120, 128),
	Leather = Color3.fromRGB(156, 122, 88),
	Clothing = Color3.fromRGB(104, 124, 142),
}

-- One animated bone: its rest orientation in the model's frame, and the rest-pose fix (arms down).
type Joint = {
	bone: Bone,
	rest: CFrame,
	down: CFrame,
}

type Rig = {
	armL: Joint?,
	armR: Joint?,
	armOut: Joint?, -- the right arm again, held clear of the body for a basket
	handR: Joint?,
	legL: Joint?,
	legR: Joint?,
	shinL: Joint?,
	shinR: Joint?,
}

-- Parts whose shadow nobody can tell apart from the body's.
local NO_SHADOW = {
	VB_Belt = true,
	VB_Boots = true,
	VB_Shoes = true,
	VB_Satchel = true,
	VB_Basket = true,
	VB_Hair = true,
	VB_Shirt = true,
	VB_Vest = true,
	VB_Chemise = true,
	VB_Apron = true,
	VB_Capelet = true,
	Eye = true,
	Nose = true,
	Hoof = true,
}

local POSE_EVERY = { { 160, 1 }, { 280, 2 }, { math.huge, 3 } } -- { up to this many studs away, pose every n frames }
local VIEW_MARGIN = 45 -- studs outside the view that still count as in view, for shadows reaching in
local HIDDEN_REFRESH = 0.5 -- seconds between position updates of agents out of view
local TURN_RATE = 12 -- how quickly people turn at a corner: the higher, the sharper

-- Building parts that are walked on.
local FLOORS = { Plinth = true, Floor = true, EarthFloor = true, EarthPad = true, DoorStep = true, Ramp = true }

type Agent = {
	model: Model,
	root: BasePart?, -- everything else in the model is welded to this
	offset: CFrame, -- the root relative to the model's pivot
	welds: { WeldConstraint },
	-- The attributes the server publishes, copied when they change.
	route: string?,
	points: { Vector3 },
	along: { number }, -- studs walked on reaching each point
	leg: number, -- which point they last passed
	face: number?,
	start: number?,
	dur: number?,
	working: boolean,
	settled: boolean, -- standing still in the right pose: nothing to do until an attribute changes
	hiddenUntil: number, -- out of view: next position update
	turn: number, -- spreads the pose updates of distant agents over frames
	carry: Part?,
	basket: BasePart?,
	holding: boolean, -- a gatherer with the basket in hand
	rig: Rig?,
	yaw: number,
	groundAt: Vector3?,
	groundY: number,
	frozenUntil: number,
	phase: number,
	swing: number?, -- which swing the arms are in, while working
}

local agents: { [Model]: Agent } = {}
local nextTurn = 0
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
local bedParams = RaycastParams.new() -- the ground under water
bedParams.FilterType = Enum.RaycastFilterType.Include
bedParams.FilterDescendantsInstances = { workspace.Terrain }
bedParams.IgnoreWater = true
rayParams.FilterDescendantsInstances = { workspace.Terrain }

local function joint(model: Model, name: string, pivot: CFrame, hang: number?): Joint?
	local bone = model:FindFirstChild(name, true)
	if not (bone and bone:IsA("Bone")) then
		return nil
	end
	local rest = pivot:ToObjectSpace(bone.WorldCFrame).Rotation
	local down = CFrame.identity
	if hang then
		-- Bones point down their Y axis. Bring an arm from the bind A-pose to hang beside the body,
		-- `hang` to the side.
		local dir = rest.UpVector
		local target = Vector3.new(math.sign(dir.X) * hang, -0.99, 0).Unit
		local axis = dir:Cross(target)
		if axis.Magnitude > 1e-4 then
			down = CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(dir:Dot(target), -1, 1)))
		end
	end
	return { bone = bone, rest = rest, down = down }
end

-- Sets a bone so it turns by `rot` (in the model's frame) from its rest pose.
local function pose(j: Joint?, rot: CFrame)
	if j then
		j.bone.Transform = j.rest:Inverse() * rot * j.rest
	end
end

local function bindRig(agent: Agent, pivot: CFrame)
	local model = agent.model
	if not model:FindFirstChild("LeftUpperArm", true) then
		agent.rig = nil
		return
	end
	for _, b in model:GetDescendants() do
		if b:IsA("Bone") then
			b.Transform = CFrame.identity
		end
	end
	agent.rig = {
		armL = joint(model, "LeftUpperArm", pivot, 0.14),
		armR = joint(model, "RightUpperArm", pivot, 0.14),
		armOut = joint(model, "RightUpperArm", pivot, 0.4),
		handR = joint(model, "RightHand", pivot),
		legL = joint(model, "LeftUpperLeg", pivot),
		legR = joint(model, "RightUpperLeg", pivot),
		shinL = joint(model, "LeftLowerLeg", pivot),
		shinR = joint(model, "RightLowerLeg", pivot),
	}
	local basket = model:FindFirstChild("VB_Basket", true)
	agent.basket = if basket and basket:IsA("BasePart") then basket else nil
end

-- The right arm turned by `swing` about X. With a basket the arm is held out and the hand kept level.
local function poseRight(rig: Rig, swing: number, holding: boolean)
	local arm = if holding then rig.armOut else rig.armR
	if arm then
		local rot = CFrame.Angles(if holding then swing * 0.4 else swing, 0, 0) * arm.down
		pose(arm, rot)
		pose(rig.handR, if holding then rot:Inverse() else CFrame.identity)
	end
end

-- Pose for this frame. Model frame: +Z forward, +X across, so limbs swing about X.
local function animate(rig: Rig, moving: boolean, working: boolean, holding: boolean, t: number)
	if moving then
		local s = math.sin(t * 7)
		pose(rig.legL, CFrame.Angles(-0.45 * s, 0, 0))
		pose(rig.legR, CFrame.Angles(0.45 * s, 0, 0))
		pose(rig.shinL, CFrame.Angles(0.7 * math.max(0, -s), 0, 0))
		pose(rig.shinR, CFrame.Angles(0.7 * math.max(0, s), 0, 0))
		if rig.armL then
			pose(rig.armL, CFrame.Angles(0.35 * s, 0, 0) * rig.armL.down)
		end
		poseRight(rig, -0.35 * s, holding)
		return
	end
	pose(rig.legL, CFrame.identity)
	pose(rig.legR, CFrame.identity)
	pose(rig.shinL, CFrame.identity)
	pose(rig.shinR, CFrame.identity)
	local lift = if working then -(0.95 + 0.6 * math.sin(t * SWING_RATE)) else 0
	if rig.armL then
		pose(rig.armL, CFrame.Angles(lift, 0, 0) * rig.armL.down)
	end
	poseRight(rig, lift, holding)
end

local function bind(agent: Agent)
	local pivot = agent.model:GetPivot()
	bindRig(agent, pivot)
	for _, w in agent.welds do
		w:Destroy()
	end
	table.clear(agent.welds)
	local parts: { BasePart } = {}
	for _, p in agent.model:GetDescendants() do
		if p:IsA("BasePart") and p ~= agent.carry then
			table.insert(parts, p)
		elseif p:IsA("Motor6D") then
			p.Enabled = false -- the welds below hold the parts exactly where the server placed them
		end
	end
	local root = agent.model:FindFirstChild("RootPart", true) or agent.model:FindFirstChild("Body", true) or parts[1]
	agent.root = root :: BasePart?
	if root then
		agent.offset = pivot:ToObjectSpace((root :: BasePart).CFrame)
		for _, p in parts do
			if NO_SHADOW[p.Name] then
				p.CastShadow = false
			end
			if p ~= root then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = root :: BasePart, p
				w.Parent = root
				p.Anchored = false
				table.insert(agent.welds, w)
			end
		end
	end
	local _, y, _ = pivot:ToOrientation()
	agent.yaw = y
	agent.settled = false
end

-- Copies the server's attributes, and shows or hides the load on the shoulder.
local function read(agent: Agent)
	local model = agent.model
	local route = model:GetAttribute("Route") :: string?
	if route and route ~= agent.route then
		agent.route = route
		table.clear(agent.points)
		table.clear(agent.along)
		local walked = 0
		for x, z in string.gmatch(route, "([^,;]+),([^,;]+)") do
			local p = Vector3.new(tonumber(x) :: number, 0, tonumber(z) :: number)
			local last = agent.points[#agent.points]
			walked += if last then (p - last).Magnitude else 0
			table.insert(agent.points, p)
			table.insert(agent.along, walked)
		end
	end
	agent.leg = 1
	agent.face = model:GetAttribute("LegFace") :: number?
	agent.start = model:GetAttribute("LegStart") :: number?
	agent.dur = model:GetAttribute("LegDur") :: number?
	agent.working = model:GetAttribute("Working") == true
	agent.settled = false
	agent.hiddenUntil = 0
	agent.holding = agent.basket ~= nil and model:GetAttribute("Role") == "Gatherer" and not model:GetAttribute("Carry")
	local carry = agent.carry
	if carry then
		local res = model:GetAttribute("Carry") :: string?
		if agent.basket then
			agent.basket.LocalTransparencyModifier = if res then 1 else 0
		end
		carry.Transparency = if res then 0 else 1
		if res then
			carry.Color = CARRY_COLOURS[res] or Color3.fromRGB(160, 140, 110)
		end
	end
end

local READ = { Route = true, LegFace = true, LegStart = true, LegDur = true, Working = true, Carry = true, Role = true }

local function add(model: Instance)
	if not model:IsA("Model") or agents[model] then
		return
	end
	local agent: Agent = {
		model = model,
		root = nil,
		offset = CFrame.identity,
		welds = {},
		route = nil,
		points = {},
		along = {},
		leg = 1,
		face = nil,
		start = nil,
		dur = nil,
		working = false,
		settled = false,
		hiddenUntil = 0,
		turn = nextTurn,
		carry = nil,
		basket = nil,
		holding = false,
		rig = nil,
		yaw = 0,
		groundAt = nil,
		groundY = 0,
		frozenUntil = 0,
		phase = math.random() * 10,
		swing = nil,
	}
	nextTurn += 1
	if model:GetAttribute("Kind") == "Villager" then
		-- Only here for drawing: Roblox batches a model with a Humanoid on its own. Without one,
		-- villagers share batches by area, and each one walking into another area makes the engine
		-- rebuild that whole batch (50 to 90 ms stutters at 200 people).
		local humanoid = Instance.new("Humanoid")
		humanoid.EvaluateStateMachine = false
		humanoid.RequiresNeck = false
		humanoid.BreakJointsOnDeath = false
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.Parent = model
		local box = Instance.new("Part")
		box.Name = "CarryLoad"
		box.Size = Vector3.new(1.2, 1.0, 0.8)
		box.Anchored, box.CanCollide, box.CanQuery, box.CanTouch = true, false, false, false
		box.Material = Enum.Material.Fabric
		box.Transparency = 1
		box.Parent = model
		agent.carry = box
	end
	bind(agent)
	read(agent)
	agents[model] = agent
	model.AttributeChanged:Connect(function(name)
		if READ[name] then
			read(agent)
		end
	end)
	model:GetAttributeChangedSignal("Grown"):Connect(function()
		-- The server rescaled the model: let its new part positions arrive, then rebind.
		agent.frozenUntil = os.clock() + 0.4
		task.delay(0.35, function()
			bind(agent)
			read(agent)
		end)
	end)
	model.AncestryChanged:Connect(function()
		if not model.Parent then
			agents[model] = nil
		end
	end)
end

-- People stand on the floors of finished buildings, not on the terrain under them.
local function watchFloors()
	local buildings = workspace:WaitForChild("Colony"):WaitForChild("Buildings")
	local function floor(p: Instance)
		if FLOORS[p.Name] and p:IsA("BasePart") and p.Transparency < 0.5 then -- build sites are see-through
			rayParams:AddToFilter(p)
		end
	end
	buildings.DescendantAdded:Connect(floor)
	for _, p in buildings:GetDescendants() do
		floor(p)
	end
end

function AgentController.start()
	task.spawn(watchFloors)
	for _, m in CollectionService:GetTagged("Agent") do
		add(m)
	end
	CollectionService:GetInstanceAddedSignal("Agent"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Agent"):Connect(function(m)
		agents[m :: Model] = nil
	end)

	local parts: { BasePart } = {}
	local cfs: { CFrame } = {}
	local frame = 0
	RunService.RenderStepped:Connect(function(dt)
		local turnBy = 1 - math.exp(-TURN_RATE * dt)
		local now = workspace:GetServerTimeNow()
		local clock = os.clock()
		frame += 1
		table.clear(parts)
		table.clear(cfs)
		local camera = workspace.CurrentCamera
		local eye = camera.CFrame
		local eyeAt, look, right, up = eye.Position, eye.LookVector, eye.RightVector, eye.UpVector
		local tanY = math.tan(math.rad(camera.FieldOfView / 2))
		local tanX = tanY * camera.ViewportSize.X / math.max(1, camera.ViewportSize.Y)
		for _, a in agents do
			if a.settled or clock < a.frozenUntil then
				continue
			end
			local points, along, start, dur, root = a.points, a.along, a.start, a.dur, a.root
			if not (points[1] and start and dur and root) then
				continue
			end
			local pos: Vector3
			local moving = false
			if dur < 0 then
				pos = points[1]
			elseif dur == 0 or now >= start + dur or not points[2] then
				pos = points[#points]
			else
				local walked = math.max(0, now - start) / dur * along[#along]
				while a.leg < #points - 1 and along[a.leg + 1] < walked do
					a.leg += 1
				end
				local from, to = along[a.leg], along[a.leg + 1]
				pos = points[a.leg]:Lerp(points[a.leg + 1], math.clamp((walked - from) / math.max(to - from, 1e-3), 0, 1))
				moving = true
			end
			-- Out of view: keep the model roughly in place and skip the rest.
			local rel = Vector3.new(pos.X, a.groundY, pos.Z) - eyeAt
			local depth = rel:Dot(look)
			local reach = math.max(depth, 0)
			local seen = depth > -VIEW_MARGIN and math.abs(rel:Dot(right)) < reach * tanX + VIEW_MARGIN and math.abs(rel:Dot(up)) < reach * tanY + VIEW_MARGIN
			if not seen then
				if clock < a.hiddenUntil then
					continue
				end
				a.hiddenUntil = clock + HIDDEN_REFRESH
			end
			local heading: number? = nil
			if moving then
				local dir = points[a.leg + 1] - points[a.leg]
				if dir.Magnitude > 0.02 then
					heading = math.atan2(dir.X, dir.Z)
					if seen and a.carry and AgentController.hooks.walking then
						AgentController.hooks.walking(pos, dir.Unit)
					end
				end
			elseif dur >= 0 then
				heading = a.face
			end
			local turning = false
			if heading then
				local off = (heading - a.yaw + math.pi) % (2 * math.pi) - math.pi
				if seen and math.abs(off) > 0.02 then
					a.yaw += off * turnBy
					turning = true
				else
					a.yaw = heading
				end
			end
			if not a.groundAt or (a.groundAt - pos).Magnitude > 0.6 then
				local hit = workspace:Raycast(Vector3.new(pos.X, 800, pos.Z), Vector3.new(0, -1600, 0), rayParams)
				a.groundY = if hit then hit.Position.Y else a.groundY
				if hit and hit.Material == Enum.Material.Water then
					-- Hunters cross rivers: wade chest-deep, or on the bed where it is shallower.
					local bed = workspace:Raycast(hit.Position, Vector3.new(0, -60, 0), bedParams)
					a.groundY = math.max(hit.Position.Y - 4.2, if bed then bed.Position.Y else -math.huge)
				end
				a.groundAt = pos
			end
			local working = a.working
			local y = a.groundY
			local tilt = CFrame.identity
			if moving then
				y += math.abs(math.sin(clock * 9 + a.phase)) * 0.18
			elseif working then
				tilt = CFrame.Angles(math.sin(clock * 5 + a.phase) * 0.1, 0, 0)
			end
			local rest = not moving and not working and not turning
			if working and not moving and seen then
				-- The arms are lowest when the sine is at -1.
				local swing = math.floor(((clock + a.phase) * SWING_RATE - 1.5 * math.pi) / (2 * math.pi))
				if a.swing and swing > a.swing and AgentController.hooks.swing then
					AgentController.hooks.swing(a.model, Vector3.new(pos.X, y, pos.Z))
				end
				a.swing = swing
			else
				a.swing = nil
			end
			local rig = a.rig
			if rig then
				local every = 1
				for _, step in POSE_EVERY do
					if depth < step[1] then
						every = step[2]
						break
					end
				end
				if rest or (seen and (frame + a.turn) % every == 0) then
					animate(rig, moving, working, a.holding, clock + a.phase)
				end
			end
			a.settled = rest
			local base = CFrame.new(pos.X, y, pos.Z) * CFrame.Angles(0, a.yaw, 0) * tilt
			table.insert(parts, root)
			table.insert(cfs, base * a.offset)
			local carry = a.carry
			if carry and carry.Transparency < 1 then
				table.insert(parts, carry)
				-- On the back, below the head (models face +Z, so the back is -Z).
				table.insert(cfs, base * CFrame.new(0, 4.6, -0.75))
			end
		end
		if #parts > 0 then
			workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return AgentController
