--!strict
-- How villagers move their bodies: walking, carrying, and one motion for each kind of work, with the
-- tool it needs in hand. AgentController picks the motion from the villager's Task and puts the pose
-- on the skeleton.
--
-- A pose is a set of angles in radians, all 0 for someone standing with their arms down. Leaning,
-- raising an arm forward (Lift) and bending an elbow are about the axis across the body.
-- Working motions repeat: `p` runs from 0 to 1 through each `period`, and the tool strikes at 0.
-- To add one: write its pose here, then name the first word of the Task that uses it in TASKS.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Materials = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Materials"))

export type Pose = {
	crouch: number, -- 0 standing to 1 squatting on the heels
	lean: number, -- forward
	twist: number, -- negative winds up over the right shoulder
	head: number, -- nodding down
	rLift: number, -- negative raises the arm forward: -1.57 straight ahead, -3 overhead
	rIn: number, -- towards the middle of the body
	rElbow: number, -- negative bends it
	rWrist: number,
	lLift: number,
	lIn: number,
	lElbow: number,
	lWrist: number,
	legL: number,
	legR: number,
	shinL: number,
	shinR: number,
}

export type Motion = {
	period: number, -- seconds
	tool: string?, -- a key of TOOLS
	left: boolean?, -- held in the left hand
	pose: (p: number, t: number, o: Pose) -> (),
}

local Motions = {}

Motions.KEYS = table.freeze({ "crouch", "lean", "twist", "head", "rLift", "rIn", "rElbow", "rWrist", "lLift", "lIn", "lElbow", "lWrist", "legL", "legR", "shinL", "shinR" })

function Motions.blank(): Pose
	return { crouch = 0, lean = 0, twist = 0, head = 0, rLift = 0, rIn = 0, rElbow = 0, rWrist = 0, lLift = 0, lIn = 0, lElbow = 0, lWrist = 0, legL = 0, legR = 0, shinL = 0, shinR = 0 }
end

-- Walking, `g` radians through the stride. With a load the hands go up to hold it on the back.
function Motions.walk(g: number, carrying: boolean, o: Pose)
	local s = math.sin(g)
	o.legL, o.legR = -0.5 * s, 0.5 * s
	o.shinL, o.shinR = 0.75 * math.max(0, -s), 0.75 * math.max(0, s)
	if carrying then
		o.lean = 0.14
		o.lLift, o.lIn, o.lElbow = -0.3, 0.12, -2.35
		o.rLift, o.rIn, o.rElbow = -0.3, 0.12, -2.35
	else
		o.twist = 0.06 * s
		o.lLift, o.rLift = 0.38 * s, -0.38 * s
		o.lElbow, o.rElbow = -0.25, -0.25
	end
end

-- A blow: 0 as it lands, slowly up to 1, and fast back down.
local function stroke(p: number): number
	if p < 0.12 then
		return 0
	elseif p < 0.68 then
		local q = (p - 0.12) / 0.56
		return q * q * (3 - 2 * q)
	elseif p < 0.8 then
		return 1
	end
	local q = (p - 0.8) / 0.2
	return 1 - q * q
end

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- 0 to 1 and back, smoothly.
local function wave(p: number): number
	return 0.5 - 0.5 * math.cos(p * 2 * math.pi)
end

local MOTIONS: { [string]: Motion } = {
	-- Felling: the axe swings in from over the right shoulder, level into the trunk.
	fell = {
		period = 1.35,
		tool = "Axe",
		pose = function(p, _, o)
			local h = stroke(p)
			o.crouch = 0.18
			o.lean = mix(0.22, 0.02, h)
			o.twist = mix(0.5, -1.0, h)
			o.head = 0.1
			o.rLift, o.rIn, o.rElbow = mix(-1.05, -1.75, h), mix(0.35, 0.1, h), mix(-0.15, -1.1, h)
			o.lLift, o.lIn, o.lElbow = mix(-1.1, -1.6, h), mix(0.3, 0.75, h), mix(-0.1, -0.5, h)
		end,
	},
	-- Splitting firewood: straight up overhead and down onto the block.
	split = {
		period = 1.6,
		tool = "Axe",
		pose = function(p, _, o)
			local h = stroke(p)
			o.crouch = mix(0.4, 0, h)
			o.lean = mix(0.55, -0.18, h)
			o.head = mix(0.1, 0.2, h)
			o.rLift, o.rIn, o.rElbow = mix(-0.85, -2.75, h), 0.28, mix(-0.05, -0.7, h)
			o.lLift, o.lIn, o.lElbow = mix(-0.85, -2.7, h), 0.28, mix(-0.05, -0.7, h)
		end,
	},
	-- Quarrying: short hard blows with a pick from one side.
	pick = {
		period = 1.25,
		tool = "Pick",
		pose = function(p, _, o)
			local h = stroke(p)
			o.crouch = 0.3
			o.lean = mix(0.62, 0.15, h)
			o.twist = mix(0.12, -0.45, h)
			o.rLift, o.rIn, o.rElbow = mix(-0.8, -2.1, h), 0.2, mix(-0.2, -0.9, h)
			o.lLift, o.lIn, o.lElbow = mix(-0.95, -1.7, h), 0.45, mix(-0.1, -0.6, h)
		end,
	},
	-- Building: the left hand holds the peg, the right hammers it, high up and then low down.
	hammer = {
		period = 0.85,
		tool = "Hammer",
		pose = function(p, t, o)
			local h = stroke(p)
			local low = math.clamp(0.5 + 1.4 * math.sin(t * 0.55), 0, 1)
			o.crouch = 0.65 * low
			o.lean = 0.12
			o.head = mix(-0.15, 0.2, low)
			o.twist = mix(0.08, -0.12, h)
			o.lLift, o.lIn, o.lElbow = mix(-1.65, -1.2, low), 0.2, -0.35
			o.rLift, o.rIn, o.rElbow = mix(-1.45, -1.75, h) + 0.35 * low, 0.15, mix(-0.4, -1.75, h)
		end,
	},
	-- Laying a road: down on the haunches, tapping stones into place.
	pave = {
		period = 0.7,
		tool = "Hammer",
		pose = function(p, t, o)
			local h = stroke(p)
			o.crouch = 0.95
			o.lean = 0.6
			o.head = 0.15
			o.twist = 0.25 * math.sin(t * 0.6)
			o.lLift, o.lIn, o.lElbow = -0.85, 0.15, -0.1
			o.rLift, o.rIn, o.rElbow = mix(-0.8, -1.15, h), 0.15, mix(-0.15, -1.2, h)
		end,
	},
	-- The smith: tongs in the left hand at the anvil, full-armed blows with the right.
	forge = {
		period = 1.0,
		tool = "Hammer",
		pose = function(p, _, o)
			local h = stroke(p)
			o.lean = mix(0.35, 0.12, h)
			o.twist = mix(0.12, -0.3, h)
			o.head = 0.25
			o.lLift, o.lIn, o.lElbow = -0.55, 0.25, -0.75
			o.rLift, o.rIn, o.rElbow = mix(-0.7, -2.3, h), 0.12, mix(-0.55, -1.2, h)
		end,
	},
	-- Picking berries: one hand after the other into the bush and back to the chest.
	pick_berries = {
		period = 1.8,
		pose = function(p, t, o)
			local a, b = wave(p), wave(p + 0.5)
			o.crouch = 0.3
			o.lean = 0.35
			o.head = 0.15
			o.twist = 0.12 * math.sin(t * 0.9)
			o.rLift, o.rIn, o.rElbow = mix(-0.6, -1.25, a), mix(0.45, 0.05, a), mix(-1.7, -0.15, a)
			o.lLift, o.lIn, o.lElbow = mix(-0.6, -1.25, b), mix(0.45, 0.05, b), mix(-1.7, -0.15, b)
		end,
	},
	-- Mushrooms: squatting, cutting them close to the ground.
	pick_low = {
		period = 1.5,
		tool = "Knife",
		pose = function(p, _, o)
			local a = wave(p)
			o.crouch = 1
			o.lean = mix(0.5, 0.65, a)
			o.head = 0.1
			o.lLift, o.lIn, o.lElbow = -0.75, 0.2, -0.15
			o.rLift, o.rIn, o.rElbow = mix(-0.65, -0.95, a), mix(0.1, 0.35, a), mix(-0.9, -0.1, a)
		end,
	},
	-- Harvest: bent low, the left hand gathers the stalks and the sickle sweeps across.
	reap = {
		period = 1.2,
		tool = "Sickle",
		pose = function(p, _, o)
			local h = stroke(p)
			o.crouch = 0.4
			o.lean = 0.85
			o.head = -0.2
			o.twist = mix(0.45, -0.5, h)
			o.lLift, o.lIn, o.lElbow = mix(-1.0, -0.7, h), 0.3, mix(-0.5, -0.1, h)
			o.rLift, o.rIn, o.rElbow = -0.9, mix(0.4, -0.45, h), mix(-0.2, -0.5, h)
		end,
	},
	-- Hoeing: a chop into the soil, then a long pull back towards the feet.
	hoe = {
		period = 1.7,
		tool = "Hoe",
		pose = function(p, _, o)
			local up = if p < 0.45 then 0 else stroke(0.12 + (p - 0.45) / 0.55 * 0.88)
			local pull = if p < 0.45 then math.sin(p / 0.45 * math.pi / 2) else 1 - math.min(1, (p - 0.45) / 0.3)
			o.crouch = 0.2
			o.lean = mix(0.5, 0.08, up) - 0.15 * pull
			o.twist = -0.2
			o.rLift, o.rIn, o.rElbow = mix(-0.75, -1.7, up) + 0.3 * pull, 0.25, mix(-0.25, -0.6, up) - 0.8 * pull
			o.lLift, o.lIn, o.lElbow = mix(-1.05, -1.9, up) + 0.3 * pull, 0.35, mix(-0.05, -0.4, up) - 0.6 * pull
		end,
	},
	-- Planting: seed from the left hand, pressed into the soil with the right.
	plant = {
		period = 1.3,
		pose = function(p, t, o)
			local a = 1 - wave(p)
			o.crouch = 0.55
			o.lean = mix(0.55, 0.95, a)
			o.head = -0.15
			o.twist = 0.2 * math.sin(t * 0.8)
			o.lLift, o.lIn, o.lElbow = -0.5, 0.3, -1.5
			o.rLift, o.rIn, o.rElbow = mix(-0.7, -1.0, a), mix(0.55, 0, a), mix(-1.5, 0, a)
		end,
	},
	-- Fishing: the rod held out with small lifts, and a new cast each time round.
	fish = {
		period = 6.5,
		tool = "Rod",
		pose = function(p, t, o)
			-- Back over the shoulder in the last fifth, and flicked forward to land at 0.
			local back = if p < 0.78 then 0 elseif p < 0.93 then wave((p - 0.78) / 0.3) else 1 - ((p - 0.93) / 0.07) ^ 2
			local twitch = if p > 0.3 and p < 0.75 then 0.09 * math.max(0, math.sin(t * 5)) else 0
			o.lean = mix(0.06, -0.12, back)
			o.twist = mix(0, -0.3, back)
			o.head = 0.12
			o.rLift, o.rIn, o.rElbow = mix(-0.6, -1.9, back) - twitch, 0.2, mix(-0.95, -1.2, back)
			o.lLift, o.lIn, o.lElbow = mix(-0.85, -1.7, back) - twitch, 0.45, mix(-0.7, -0.9, back)
		end,
	},
	-- Sewing: cloth held up in the left hand, the right draws the thread out to the side.
	sew = {
		period = 1.6,
		tool = "Cloth",
		left = true,
		pose = function(p, _, o)
			local a = wave(p)
			o.lean = 0.12
			o.head = 0.42
			o.lLift, o.lIn, o.lElbow = -0.6, 0.3, -1.25
			o.rLift, o.rIn, o.rElbow = mix(-0.6, -0.95, a), mix(0.45, -0.55, a), mix(-1.35, -1.55, a)
		end,
	},
	-- Waiting for a clear shot: half crouched, bow out, string drawn slowly back.
	aim = {
		period = 4,
		tool = "Bow",
		left = true,
		pose = function(p, t, o)
			local draw = if p < 0.15 then 0 elseif p < 0.6 then (p - 0.15) / 0.45 else 1
			o.crouch = 0.42
			o.lean = 0.1 + 0.02 * math.sin(t * 1.6)
			o.twist = -0.55
			o.lLift, o.lIn, o.lElbow = -1.6, -0.35, -0.05
			o.rLift, o.rIn, o.rElbow = mix(-1.45, -1.5, draw), mix(0.55, -0.35, draw), mix(-0.4, -2.2, draw)
		end,
	},
	-- Dressing game: squatting over it with a knife, both hands low.
	dress = {
		period = 1.0,
		tool = "Knife",
		pose = function(p, _, o)
			local a = wave(p)
			o.crouch = 1
			o.lean = 0.7
			o.head = 0.05
			o.twist = mix(-0.08, 0.08, a)
			o.lLift, o.lIn, o.lElbow = -0.8, 0.25, -0.25
			o.rLift, o.rIn, o.rElbow = mix(-0.55, -1.0, a), 0.25, mix(-0.9, -0.1, a)
		end,
	},
}
Motions.ALL = table.freeze(MOTIONS)

-- The first word of a Task, or the whole of it, to the motion.
local TASKS: { [string]: string } = {
	Felling = "fell",
	Splitting = "split",
	Quarrying = "pick",
	Mining = "pick",
	Building = "hammer",
	Digging = "hoe",
	Paving = "pave",
	Forging = "forge",
	Gathering = "pick_berries",
	["Gathering mushrooms"] = "pick_low",
	Harvesting = "reap",
	Tilling = "hoe",
	Planting = "plant",
	Fishing = "fish",
	Sewing = "sew",
	Stalking = "aim",
	Dressing = "dress",
}

function Motions.forTask(text: string?): Motion
	local task = text or ""
	return MOTIONS[TASKS[task] or TASKS[task:match("^%a+") or ""] or "hammer"]
end

----------------------------------------------------------------------------------------------------
-- Tools: parts placed along the handle, which runs forward (+Z) out of the fist of an arm hanging
-- down. `tip` turns the handle towards the way the arm points.

type Piece = { size: Vector3, at: Vector3, turn: number?, material: string }
local function piece(material: string, x: number, y: number, z: number, at: Vector3, turn: number?): Piece
	return { material = material, size = Vector3.new(x, y, z), at = at, turn = turn }
end

local TOOLS: { [string]: { tip: number, pieces: { Piece } } } = {
	Axe = {
		tip = 0.55,
		pieces = {
			piece("LightTimber", 0.15, 0.15, 2.9, Vector3.new(0, 0, 0.75)),
			piece("DarkIron", 0.14, 0.95, 0.55, Vector3.new(0, -0.35, 1.95)),
		},
	},
	Pick = {
		tip = 0.55,
		pieces = {
			piece("LightTimber", 0.15, 0.15, 2.8, Vector3.new(0, 0, 0.7)),
			piece("DarkIron", 0.16, 1.1, 0.22, Vector3.new(0, -0.5, 1.9), 0.2),
			piece("DarkIron", 0.16, 1.1, 0.22, Vector3.new(0, 0.5, 1.9), -0.2),
		},
	},
	Hammer = {
		tip = 0.35,
		pieces = {
			piece("LightTimber", 0.13, 0.13, 1.3, Vector3.new(0, 0, 0.4)),
			piece("DarkIron", 0.28, 0.7, 0.3, Vector3.new(0, -0.05, 1)),
		},
	},
	Hoe = {
		tip = 0.75,
		pieces = {
			piece("LightTimber", 0.14, 0.14, 4.6, Vector3.new(0, 0, 1.2)),
			piece("DarkIron", 0.65, 0.7, 0.12, Vector3.new(0, -0.3, 3.45), -0.25),
		},
	},
	Sickle = {
		tip = 0.5,
		pieces = {
			piece("LightTimber", 0.15, 0.15, 0.7, Vector3.new(0, 0, 0.15)),
			piece("DarkIron", 0.07, 0.2, 0.7, Vector3.new(0, 0.12, 0.75), -0.4),
			piece("DarkIron", 0.07, 0.18, 0.7, Vector3.new(0, 0.1, 1.3), 0.5),
			piece("DarkIron", 0.07, 0.14, 0.55, Vector3.new(0, -0.3, 1.6), 1.2),
		},
	},
	Knife = {
		tip = 0.7,
		pieces = {
			piece("LightTimber", 0.14, 0.16, 0.45, Vector3.new(0, 0, 0.05)),
			piece("DarkIron", 0.05, 0.16, 0.65, Vector3.new(0, 0, 0.6)),
		},
	},
	Rod = {
		tip = 0.75,
		pieces = {
			piece("WeatheredTimber", 0.13, 0.13, 3.6, Vector3.new(0, 0, 1.3)),
			piece("LightTimber", 0.08, 0.08, 3.6, Vector3.new(0, -0.12, 4.8), 0.07),
		},
	},
	Bow = {
		tip = 0,
		pieces = {
			piece("WeatheredTimber", 0.14, 0.18, 1.3, Vector3.new(0, 0, 0)),
			piece("WeatheredTimber", 0.11, 0.13, 1.4, Vector3.new(0, 0.28, 1.2), -0.45),
			piece("WeatheredTimber", 0.11, 0.13, 1.4, Vector3.new(0, 0.28, -1.2), 0.45),
			piece("ClothLinen", 0.04, 0.04, 3.7, Vector3.new(0, 0.6, 0)),
		},
	},
	Cloth = {
		tip = 1.2,
		pieces = {
			piece("ClothIndigo", 1.1, 0.07, 0.8, Vector3.new(-0.35, 0, 0.45)),
		},
	},
}

-- Builds a tool: its parts welded to the first one, and where that one sits in the hand.
function Motions.tool(name: string): (Model, BasePart, CFrame)
	local def = TOOLS[name]
	local model = Instance.new("Model")
	model.Name = "HeldTool"
	local handle: BasePart
	for i, spec in def.pieces do
		local p = Instance.new("Part")
		p.Name = if i == 1 then "Handle" else "Head"
		p.Size = spec.size
		p.CFrame = CFrame.new(spec.at) * CFrame.Angles(spec.turn or 0, 0, 0)
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Massless = false, false, false, false, true
		Materials.apply(p, spec.material)
		if i == 1 then
			p.Anchored = true
			handle = p
		else
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = handle, p
			w.Parent = handle
		end
		p.Parent = model
	end
	return model, handle, CFrame.Angles(def.tip, 0, 0) * CFrame.new(def.pieces[1].at)
end

return Motions
