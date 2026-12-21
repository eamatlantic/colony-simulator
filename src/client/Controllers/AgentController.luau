--!strict
-- Animates villagers and wildlife on the client. The server publishes each walk as a straight leg
-- (LegFrom, LegTo in studs, LegStart in server time, LegDur in real seconds, -1 while paused) on
-- models tagged "Agent" (server/Colony/Sim). This moves the anchored parts locally, follows the
-- terrain with a downward ray, faces the walking direction, bobs while walking, sways while working
-- ("Working") and shows a load on the shoulder ("Carry"). Villagers built on the artist rig (bones named
-- like R15 limbs) also get a procedural pose: arms lowered from the bind A-pose, legs and arms swinging
-- while walking, a chopping motion while working. A held basket (VB_Basket) is hidden while hauling.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local AgentController = {}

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
	legL: Joint?,
	legR: Joint?,
	shinL: Joint?,
	shinR: Joint?,
}

type Agent = {
	model: Model,
	parts: { BasePart },
	offsets: { CFrame },
	carry: Part?,
	basket: BasePart?,
	rig: Rig?,
	yaw: number,
	groundAt: Vector3?,
	groundY: number,
	frozenUntil: number,
	phase: number,
}

local agents: { [Model]: Agent } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { workspace.Terrain }

local function joint(model: Model, name: string, pivot: CFrame, lower: boolean): Joint?
	local bone = model:FindFirstChild(name, true)
	if not (bone and bone:IsA("Bone")) then
		return nil
	end
	local rest = pivot:ToObjectSpace(bone.WorldCFrame).Rotation
	local down = CFrame.identity
	if lower then
		-- Bones point down their Y axis. Bring an arm from the bind A-pose to hang beside the body.
		local dir = rest.UpVector
		local target = Vector3.new(math.sign(dir.X) * 0.14, -0.99, 0).Unit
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
		armL = joint(model, "LeftUpperArm", pivot, true),
		armR = joint(model, "RightUpperArm", pivot, true),
		legL = joint(model, "LeftUpperLeg", pivot, false),
		legR = joint(model, "RightUpperLeg", pivot, false),
		shinL = joint(model, "LeftLowerLeg", pivot, false),
		shinR = joint(model, "RightLowerLeg", pivot, false),
	}
	local basket = model:FindFirstChild("VB_Basket", true)
	agent.basket = if basket and basket:IsA("BasePart") then basket else nil
end

-- Pose for this frame. Model frame: +Z forward, +X across, so limbs swing about X.
local function animate(rig: Rig, moving: boolean, working: boolean, t: number)
	if moving then
		local s = math.sin(t * 7)
		pose(rig.legL, CFrame.Angles(-0.45 * s, 0, 0))
		pose(rig.legR, CFrame.Angles(0.45 * s, 0, 0))
		pose(rig.shinL, CFrame.Angles(0.7 * math.max(0, -s), 0, 0))
		pose(rig.shinR, CFrame.Angles(0.7 * math.max(0, s), 0, 0))
		if rig.armL then
			pose(rig.armL, CFrame.Angles(0.35 * s, 0, 0) * rig.armL.down)
		end
		if rig.armR then
			pose(rig.armR, CFrame.Angles(-0.35 * s, 0, 0) * rig.armR.down)
		end
		return
	end
	pose(rig.legL, CFrame.identity)
	pose(rig.legR, CFrame.identity)
	pose(rig.shinL, CFrame.identity)
	pose(rig.shinR, CFrame.identity)
	local lift = if working then -(0.95 + 0.6 * math.sin(t * 5)) else 0
	if rig.armL then
		pose(rig.armL, CFrame.Angles(lift, 0, 0) * rig.armL.down)
	end
	if rig.armR then
		pose(rig.armR, CFrame.Angles(lift, 0, 0) * rig.armR.down)
	end
end

local function bind(agent: Agent)
	local pivot = agent.model:GetPivot()
	bindRig(agent, pivot)
	table.clear(agent.parts)
	table.clear(agent.offsets)
	for _, p in agent.model:GetDescendants() do
		if p:IsA("BasePart") and p ~= agent.carry then
			table.insert(agent.parts, p)
			table.insert(agent.offsets, pivot:ToObjectSpace(p.CFrame))
		end
	end
	local _, y, _ = pivot:ToOrientation()
	agent.yaw = y
end

local function add(model: Instance)
	if not model:IsA("Model") or agents[model] then
		return
	end
	local agent: Agent = {
		model = model,
		parts = {},
		offsets = {},
		carry = nil,
		basket = nil,
		rig = nil,
		yaw = 0,
		groundAt = nil,
		groundY = 0,
		frozenUntil = 0,
		phase = math.random() * 10,
	}
	if model:GetAttribute("Kind") == "Villager" then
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
	agents[model] = agent
	model:GetAttributeChangedSignal("Grown"):Connect(function()
		-- The server rescaled the model: let its new part positions arrive, then rebind.
		agent.frozenUntil = os.clock() + 0.4
		task.delay(0.35, function()
			bind(agent)
		end)
	end)
	model.AncestryChanged:Connect(function()
		if not model.Parent then
			agents[model] = nil
		end
	end)
end

function AgentController.start()
	for _, m in CollectionService:GetTagged("Agent") do
		add(m)
	end
	CollectionService:GetInstanceAddedSignal("Agent"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Agent"):Connect(function(m)
		agents[m :: Model] = nil
	end)

	local parts: { BasePart } = {}
	local cfs: { CFrame } = {}
	RunService.RenderStepped:Connect(function()
		local now = workspace:GetServerTimeNow()
		local clock = os.clock()
		table.clear(parts)
		table.clear(cfs)
		for model, a in agents do
			if clock < a.frozenUntil then
				continue
			end
			local from = model:GetAttribute("LegFrom") :: Vector3?
			local to = model:GetAttribute("LegTo") :: Vector3?
			local start = model:GetAttribute("LegStart") :: number?
			local dur = model:GetAttribute("LegDur") :: number?
			if not (from and to and start and dur) then
				continue
			end
			local pos: Vector3
			local moving = false
			if dur < 0 then
				pos = from
			elseif dur == 0 then
				pos = to
			else
				local t = math.clamp((now - start) / dur, 0, 1)
				pos = from:Lerp(to, t)
				moving = t < 1
			end
			local dir = to - from
			if moving and dir.Magnitude > 0.05 then
				a.yaw = math.atan2(dir.X, dir.Z)
			end
			if not a.groundAt or (a.groundAt - pos).Magnitude > 0.6 then
				local hit = workspace:Raycast(Vector3.new(pos.X, 800, pos.Z), Vector3.new(0, -1600, 0), rayParams)
				a.groundY = if hit then hit.Position.Y else a.groundY
				a.groundAt = pos
			end
			local working = model:GetAttribute("Working") == true
			local y = a.groundY
			local tilt = CFrame.identity
			if moving then
				y += math.abs(math.sin(clock * 9 + a.phase)) * 0.18
			elseif working then
				tilt = CFrame.Angles(math.sin(clock * 5 + a.phase) * 0.1, 0, 0)
			end
			if a.rig then
				animate(a.rig, moving, working, clock + a.phase)
			end
			local base = CFrame.new(pos.X, y, pos.Z) * CFrame.Angles(0, a.yaw, 0) * tilt
			for i, p in a.parts do
				table.insert(parts, p)
				table.insert(cfs, base * a.offsets[i])
			end
			local carry = a.carry
			if carry then
				local res = model:GetAttribute("Carry") :: string?
				local basket = a.basket
				if basket then
					basket.LocalTransparencyModifier = if res then 1 else 0
				end
				if res then
					carry.Transparency = 0
					carry.Color = CARRY_COLOURS[res] or Color3.fromRGB(160, 140, 110)
					table.insert(parts, carry)
					-- On the back, below the head (models face +Z, so the back is -Z).
					table.insert(cfs, base * CFrame.new(0, 4.6, -0.75))
				elseif carry.Transparency < 1 then
					carry.Transparency = 1
				end
			end
		end
		if #parts > 0 then
			workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return AgentController
