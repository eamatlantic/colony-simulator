--!strict
-- Animates villagers and wildlife on the client. The server publishes each walk as a route
-- (Route, points in studs; LegStart in server time, LegDur in real seconds, -1 while paused; LegFace,
-- the way to face on arrival) on models tagged "Agent" (server/Colony/Sim). This moves the anchored
-- parts locally, follows the terrain and building floors with a downward ray, faces the walking direction
-- and shows a load on the back ("Carry"). Villagers (bones named like R15 limbs) are posed from
-- client/Motions: walking, carrying, or the motion and tool of the Task they are "Working" on, with a
-- short blend between them. A held basket (VB_Basket) is hidden while hauling.
-- Deer have no bones: their legs and head are moved as separate parts (Limb), stepping at the pace they
-- cover ground and lowering the head to graze.
--
-- Built for hundreds of villagers: each model's parts hang off one moving root, attributes are read
-- only when they change, people standing still cost nothing, distant ones pose less often, and those
-- out of view are only kept in place.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Motions = require(script.Parent.Parent:WaitForChild("Motions"))

local AgentController = {}

-- Set by SoundController: called at the bottom of each working swing of a villager in view.
-- `walking` is set by DoorController: called each frame for a villager in view who is on the move.
AgentController.hooks = {} :: { swing: ((Model, Vector3) -> ())?, walking: ((Vector3, Vector3) -> ())? }
local BLEND = 0.22 -- seconds from one pose into the next
local STRIDE_PER_STUD = 0.73 -- how far through the stride a stud of ground takes a villager
local STRIDE_MAX = 15 -- radians per second, so legs don't blur at high game speed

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

-- One animated bone, with its rest orientation in the model's frame.
type Joint = {
	bone: Bone,
	rest: CFrame,
	still: boolean, -- in its rest pose now
}

type Rig = {
	torso: Joint,
	head: Joint,
	armL: Joint,
	armR: Joint,
	foreL: Joint,
	foreR: Joint,
	handL: Joint,
	handR: Joint,
	legL: Joint,
	legR: Joint,
	shinL: Joint,
	shinR: Joint,
	footL: Joint,
	footR: Joint,
	downL: CFrame, -- brings an arm from the A-pose it was modelled in to hang beside the body
	downR: CFrame,
	thigh: number, -- lengths, for how far a crouch lowers the body
	shin: number,
	skirted: boolean, -- wears a long skirt: bends down further instead of squatting, which would poke the knees through it
}

-- One moving part of an animal, turned about a hinge across the body. Places are in the model's frame.
type Limb = {
	part: BasePart,
	hinge: Vector3,
	rest: CFrame, -- the part relative to the hinge
	beat: number?, -- a leg: when in the stride it steps; nil for the neck
}

local HEAD = { Head = true, Muzzle = true, Nose = true, Ear = true, Eye = true, Antler = true, Tine = true } -- carried by the neck
local LEG_SWING = 0.38 -- radians either way
local STEP_PER_STUD = 1.05 -- how far through the stride a stud of ground takes a deer (keeps hooves from sliding)
local STEP_MAX = 15 -- radians per second, so legs don't blur at high game speed
local GRAZE_TURN = 1.75 -- radians the neck swings down to graze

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
	along: { number }, -- studs walked on reaching each point, less where a road makes it faster
	boost: { number }, -- how many times faster the way to each point is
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
	motion: Motions.Motion?, -- while working
	doing: any, -- the motion, "walk", "haul" or "stand" the pose now shows
	pose: Motions.Pose, -- as last put on the bones
	from: Motions.Pose, -- as it was when `doing` changed
	blendUntil: number,
	tool: Model?,
	toolName: string?,
	grip: BasePart?, -- the tool's main part
	inHand: CFrame,
	limbs: { Limb }?, -- animals only
	placed: CFrame, -- where the root goes this frame
	stride: number, -- 0 standing to 1 walking, eased
	graze: number, -- 0 head up to 1 head down, eased
	gait: number, -- how far through the stride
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

local BONES = {
	torso = "UpperTorso",
	head = "Head",
	armL = "LeftUpperArm",
	armR = "RightUpperArm",
	foreL = "LeftLowerArm",
	foreR = "RightLowerArm",
	handL = "LeftHand",
	handR = "RightHand",
	legL = "LeftUpperLeg",
	legR = "RightUpperLeg",
	shinL = "LeftLowerLeg",
	shinR = "RightLowerLeg",
	footL = "LeftFoot",
	footR = "RightFoot",
}
local HANG = 0.14 -- how far to the side a hanging arm points

-- Sets a bone so it turns by `rot` (in the model's frame) from its rest pose; nil is the rest pose.
local function turn(j: Joint, rot: CFrame?)
	if rot then
		j.bone.Transform = j.rest:Inverse() * rot * j.rest
		j.still = false
	elseif not j.still then
		j.bone.Transform = CFrame.identity
		j.still = true
	end
end

-- Bones point down their Y axis: the turn from the way an arm was modelled to hanging down.
local function hangDown(arm: Joint): CFrame
	local dir = arm.rest.UpVector
	local target = Vector3.new(math.sign(dir.X) * HANG, -0.99, 0).Unit
	local axis = dir:Cross(target)
	return if axis.Magnitude > 1e-4 then CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(dir:Dot(target), -1, 1))) else CFrame.identity
end

local function bindRig(agent: Agent, pivot: CFrame)
	local bones: { [string]: Bone } = {}
	for _, b in agent.model:GetDescendants() do
		if b:IsA("Bone") then
			b.Transform = CFrame.identity
			bones[b.Name] = b
		end
	end
	agent.rig = nil
	local joints: { [string]: Joint } = {}
	for key, name in BONES do
		local bone = bones[name]
		if not bone then
			return -- the factory's stand-in villager has no skeleton
		end
		joints[key] = { bone = bone, rest = pivot:ToObjectSpace(bone.WorldCFrame).Rotation, still = true }
	end
	local rig: any = joints
	rig.downL, rig.downR = hangDown(joints.armL), hangDown(joints.armR)
	rig.thigh = (joints.legL.bone.WorldPosition - joints.shinL.bone.WorldPosition).Magnitude
	rig.shin = (joints.shinL.bone.WorldPosition - joints.footL.bone.WorldPosition).Magnitude
	rig.skirted = agent.model:GetAttribute("Sex") == "Female"
	agent.rig = rig
	local basket = agent.model:FindFirstChild("VB_Basket", true)
	agent.basket = if basket and basket:IsA("BasePart") then basket else nil
end

-- A crouch turns the thighs forward and the shins back by these much.
local THIGH, SHIN = -1.15, 0.85

local function about(x: number): CFrame
	return CFrame.Angles(x, 0, 0)
end

-- Puts a pose on the skeleton. Model frame: +Z forward, +X to the left, so limbs swing about X.
local function apply(rig: Rig, o: Motions.Pose, holding: boolean)
	local lean = o.lean + (if rig.skirted then o.crouch * 0.4 else 0)
	local torso = if lean ~= 0 or o.twist ~= 0 then CFrame.Angles(0, o.twist, 0) * about(lean) else nil
	turn(rig.torso, torso)
	turn(rig.head, if o.head ~= 0 then about(o.head) else nil)
	local function arm(upper: Joint, fore: Joint, hand: Joint, down: CFrame, lift: number, side: number, elbow: number, wrist: number, level: boolean)
		local up = down:Inverse()
		local whole = CFrame.Angles(lift, 0, 0) * CFrame.Angles(0, 0, side) * down
		turn(upper, whole)
		turn(fore, if elbow ~= 0 then up * about(elbow) * down else nil)
		if level then -- the basket hangs straight however the arm moves
			whole = (torso or CFrame.identity) * whole * up * about(elbow) * down
			turn(hand, whole:Inverse())
		else
			turn(hand, if wrist ~= 0 then up * about(wrist) * down else nil)
		end
	end
	arm(rig.armL, rig.foreL, rig.handL, rig.downL, o.lLift, -o.lIn, o.lElbow, o.lWrist, false)
	if holding then
		arm(rig.armR, rig.foreR, rig.handR, rig.downR, o.rLift * 0.35, -0.28, 0, 0, true)
	else
		arm(rig.armR, rig.foreR, rig.handR, rig.downR, o.rLift, o.rIn, o.rElbow, o.rWrist, false)
	end
	local c = if rig.skirted then 0 else o.crouch
	local function leg(hip: Joint, knee: Joint, foot: Joint, swing: number, bend: number)
		turn(hip, if swing ~= 0 or c ~= 0 then about(swing + THIGH * c) else nil)
		turn(knee, if bend ~= 0 or c ~= 0 then about(bend + (SHIN - THIGH) * c) else nil)
		turn(foot, if c ~= 0 then about(-SHIN * c) else nil)
	end
	leg(rig.legL, rig.shinL, rig.footL, o.legL, o.shinL)
	leg(rig.legR, rig.shinR, rig.footR, o.legR, o.shinR)
end

-- How far a pose lowers the hips.
local function drop(rig: Rig, crouch: number): number
	return rig.thigh * (1 - math.cos(THIGH * crouch)) + rig.shin * (1 - math.cos(SHIN * crouch))
end

-- The tool a motion needs, in hand; nil puts it away.
local function hold(a: Agent, motion: Motions.Motion?)
	local name = motion and motion.tool
	if name == a.toolName then
		return
	end
	if a.tool then
		a.tool:Destroy()
	end
	a.tool, a.grip, a.toolName = nil, nil, name
	if name then
		a.tool, a.grip, a.inHand = Motions.tool(name);
		(a.tool :: Model).Parent = a.model
	end
end

-- Works out and applies this frame's pose.
local function animate(a: Agent, rig: Rig, moving: boolean, clock: number)
	local motion = if moving or not a.working then nil else a.motion
	local carrying = a.carry ~= nil and (a.carry :: Part).Transparency < 1
	local doing: any = motion or (if moving then (if carrying then "haul" else "walk") else "stand")
	local o = a.pose
	if doing ~= a.doing then
		a.doing = doing
		a.blendUntil = clock + BLEND
		for _, key in Motions.KEYS do
			(a.from :: any)[key] = (o :: any)[key]
		end
		hold(a, if a.holding then nil else motion)
	end
	for _, key in Motions.KEYS do
		(o :: any)[key] = 0
	end
	if motion then
		local t = clock + a.phase
		motion.pose(t / motion.period % 1, t, o)
	elseif moving then
		Motions.walk(a.gait, carrying, o)
	end
	if clock < a.blendUntil then
		local left = (a.blendUntil - clock) / BLEND
		left = left * left * (3 - 2 * left)
		for _, key in Motions.KEYS do
			local new = (o :: any)[key];
			(o :: any)[key] = new + ((a.from :: any)[key] - new) * left
		end
	end
	apply(rig, o, a.holding)
end

local function weld(agent: Agent, to: BasePart, part: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = to, part
	w.Parent = to
	part.Anchored = false
	table.insert(agent.welds, w)
end

-- Sets up an animal's legs and neck, with hooves and head welded on. Returns the parts taken.
local function bindLimbs(agent: Agent, pivot: CFrame): { [BasePart]: boolean }
	local taken: { [BasePart]: boolean } = {}
	local limbs: { Limb } = {}
	local legs: { BasePart }, hooves: { BasePart }, head: { BasePart } = {}, {}, {}
	local neck: BasePart? = nil
	for _, p in agent.model:GetDescendants() do
		if p:IsA("BasePart") then
			if p.Name == "Leg" then
				table.insert(legs, p)
			elseif p.Name == "Hoof" then
				table.insert(hooves, p)
			elseif p.Name == "Neck" then
				neck = p
			elseif HEAD[p.Name] then
				table.insert(head, p)
			end
		end
	end
	local function limb(part: BasePart, hinge: Vector3, beat: number?)
		taken[part] = true
		table.insert(limbs, { part = part, hinge = hinge, rest = CFrame.new(-hinge) * pivot:ToObjectSpace(part.CFrame), beat = beat })
	end
	for _, leg in legs do
		local at = pivot:PointToObjectSpace(leg.Position)
		-- A walk: hind foot, the fore foot on the same side, then the other side.
		limb(leg, at + Vector3.new(0, leg.Size.Y / 2, 0), (if at.X > 0 then 0 else math.pi) - (if at.Z > 0 then math.pi / 2 else 0))
	end
	for _, hoof in hooves do
		local best, bestD = nil, math.huge
		for _, leg in legs do
			local d = (leg.Position - hoof.Position).Magnitude
			if d < bestD then
				best, bestD = leg, d
			end
		end
		if best then
			weld(agent, best, hoof)
			taken[hoof] = true
		end
	end
	if neck then
		local along = Vector3.new(0, 0, neck.Size.Z / 2)
		local a = pivot:PointToObjectSpace(neck.CFrame:PointToWorldSpace(along))
		local b = pivot:PointToObjectSpace(neck.CFrame:PointToWorldSpace(-along))
		limb(neck, if a.Y < b.Y then a else b, nil)
		for _, p in head do
			weld(agent, neck, p)
			taken[p] = true
		end
	end
	agent.limbs = limbs
	return taken
end

local function bind(agent: Agent)
	local pivot = agent.model:GetPivot()
	if agent.tool then
		agent.tool:Destroy()
	end
	agent.tool, agent.grip, agent.toolName, agent.doing = nil, nil, nil, nil
	bindRig(agent, pivot)
	for _, w in agent.welds do
		w:Destroy()
	end
	table.clear(agent.welds)
	local taken = if agent.model:GetAttribute("Kind") == "Villager" then {} else bindLimbs(agent, pivot)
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
			if p ~= root and not taken[p] then
				weld(agent, root :: BasePart, p)
			end
		end
	end
	local _, y, _ = pivot:ToOrientation()
	agent.yaw = y
	agent.settled = false
	if agent.rig then
		animate(agent, agent.rig, false, os.clock()) -- arms down from the first frame
	end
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
		table.clear(agent.boost)
		for x, z, boost in string.gmatch(route, "([^,;]+),([^,;]+),?([^,;]*)") do
			local p = Vector3.new(tonumber(x) :: number, 0, tonumber(z) :: number)
			local last = agent.points[#agent.points]
			local faster = tonumber(boost) or 1
			walked += if last then (p - last).Magnitude / faster else 0
			table.insert(agent.points, p)
			table.insert(agent.along, walked)
			table.insert(agent.boost, faster)
		end
	end
	agent.leg = 1
	agent.face = model:GetAttribute("LegFace") :: number?
	agent.start = model:GetAttribute("LegStart") :: number?
	agent.dur = model:GetAttribute("LegDur") :: number?
	agent.working = model:GetAttribute("Working") == true
	agent.motion = if agent.rig then Motions.forTask(model:GetAttribute("Task") :: string?) else nil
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

local READ = { Route = true, LegFace = true, LegStart = true, LegDur = true, Working = true, Carry = true, Role = true, Task = true }

-- Waits for every part and bone of a model (the server says how many), then animates it.
local PIECES_TIMEOUT = 20 -- seconds
local waiting: { [Instance]: boolean } = {}
local function whole(model: Instance): boolean
	local want = model:GetAttribute("Pieces") :: number?
	if not want then
		return false
	end
	local have = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Bone") then
			have += 1
		end
	end
	return have >= want
end

local function add(model: Instance)
	if not model:IsA("Model") or agents[model] or waiting[model] then
		return
	end
	if not whole(model) then
		waiting[model] = true
		local giveUp = os.clock() + PIECES_TIMEOUT
		repeat
			task.wait(0.1)
		until whole(model) or os.clock() > giveUp or not model.Parent
		waiting[model] = nil
		if not model.Parent then
			return
		end
	end
	local agent: Agent = {
		model = model,
		root = nil,
		offset = CFrame.identity,
		welds = {},
		route = nil,
		points = {},
		along = {},
		boost = {},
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
		motion = nil,
		doing = nil,
		pose = Motions.blank(),
		from = Motions.blank(),
		blendUntil = 0,
		tool = nil,
		toolName = nil,
		grip = nil,
		inHand = CFrame.identity,
		limbs = nil,
		placed = CFrame.identity,
		stride = 0,
		graze = 0,
		gait = 0,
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

-- Eases `value` towards `target`, arriving exactly.
local function ease(value: number, target: number, by: number): number
	local new = value + (target - value) * by
	return if math.abs(target - new) < 0.01 then target else new
end

-- Advances an animal's stride and grazing. Returns true once it stands still with its head up.
local function stepAnimal(a: Agent, pace: number, clock: number, dt: number): boolean
	a.stride = ease(a.stride, if pace > 0 then 1 else 0, 1 - math.exp(-7 * dt))
	-- Now and then a grazing deer looks up.
	local down = a.working and pace == 0 and math.sin(clock * 0.45 + a.phase * 3) < 0.7
	a.graze = ease(a.graze, if down then 1 else 0, 1 - math.exp(-3 * dt))
	a.gait = (a.gait + math.min(pace * STEP_PER_STUD, STEP_MAX) * dt) % (2 * math.pi)
	return a.stride == 0 and a.graze == 0
end

local function limbCFrame(a: Agent, limb: Limb, base: CFrame, clock: number): CFrame
	local beat = limb.beat
	if beat then
		local p = a.gait + beat
		-- The hoof lifts while the leg swings forward.
		local lift = 0.22 * math.max(0, -math.cos(p)) * a.stride
		return base * CFrame.new(limb.hinge + Vector3.new(0, lift, 0)) * CFrame.Angles(LEG_SWING * math.sin(p) * a.stride, 0, 0) * limb.rest
	end
	local turn = a.graze * (GRAZE_TURN + 0.07 * math.sin(clock * 3 + a.phase)) + 0.05 * math.sin(a.gait * 2) * a.stride
	return base * CFrame.new(limb.hinge + Vector3.new(0, -0.45, 0.25) * a.graze) * CFrame.Angles(turn, 0, 0) * limb.rest
end

function AgentController.start()
	task.spawn(watchFloors)
	for _, m in CollectionService:GetTagged("Agent") do
		task.spawn(add, m)
	end
	CollectionService:GetInstanceAddedSignal("Agent"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Agent"):Connect(function(m)
		agents[m :: Model] = nil
	end)

	local parts: { BasePart } = {}
	local cfs: { CFrame } = {}
	local held: { Agent } = {}
	local frame = 0
	RunService.RenderStepped:Connect(function(dt)
		local turnBy = 1 - math.exp(-TURN_RATE * dt)
		local now = workspace:GetServerTimeNow()
		local clock = os.clock()
		frame += 1
		table.clear(parts)
		table.clear(cfs)
		table.clear(held)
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
			local limbs = a.limbs
			if limbs then
				y += math.abs(math.sin(a.gait)) * 0.08 * a.stride
			elseif moving then
				local pace = along[#along] / math.max(dur, 1e-3) * (a.boost[a.leg + 1] or 1)
				a.gait = (a.gait + math.min(pace * STRIDE_PER_STUD, STRIDE_MAX) * dt) % (2 * math.pi)
				y += math.abs(math.cos(a.gait)) * 0.14
			elseif working and not a.rig then
				tilt = CFrame.Angles(math.sin(clock * 5 + a.phase) * 0.1, 0, 0)
			end
			local rest = not moving and not working and not turning
			if limbs then
				local still = stepAnimal(a, if moving then along[#along] / math.max(dur, 1e-3) else 0, clock, dt)
				rest = rest and still
			end
			if working and not moving and seen then
				local swing = math.floor((clock + a.phase) / (if a.motion then a.motion.period else 1.25)) -- each one lands as it begins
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
					animate(a, rig, moving, clock)
				end
				rest = rest and clock >= a.blendUntil
				y -= if rig.skirted then 0 else drop(rig, a.pose.crouch)
				if a.grip then
					table.insert(held, a)
				end
			end
			a.settled = rest
			local base = CFrame.new(pos.X, y, pos.Z) * CFrame.Angles(0, a.yaw, 0) * tilt
			a.placed = base * a.offset
			table.insert(parts, root)
			table.insert(cfs, base * a.offset)
			if limbs then
				for _, limb in limbs do
					table.insert(parts, limb.part)
					table.insert(cfs, limbCFrame(a, limb, base, clock))
				end
			end
			local carry = a.carry
			if carry and carry.Transparency < 1 then
				table.insert(parts, carry)
				-- On the back, below the head (models face +Z, so the back is -Z).
				table.insert(cfs, base * CFrame.new(0, 4.6, -0.75))
			end
		end
		for _, a in held do
			local rig, grip, root = a.rig :: Rig, a.grip :: BasePart, a.root :: BasePart
			local left = a.motion ~= nil and a.motion.left == true
			local hand, down = if left then rig.handL else rig.handR, if left then rig.downL else rig.downR
			-- The hand as posed, carried over to where the body goes this frame.
			local at = a.placed * root.CFrame:ToObjectSpace(hand.bone.TransformedWorldCFrame)
			table.insert(parts, grip)
			table.insert(cfs, at * hand.rest:Inverse() * down:Inverse() * a.inHand)
		end
		if #parts > 0 then
			workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return AgentController
