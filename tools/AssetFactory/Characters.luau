--!strict
-- Asset Factory: villagers. A static stand-in built from parts in METRES, feet at the origin,
-- facing +Z. About 7.5 heads tall (Game Art Bible §6). Seed picks skin tone and clothing colour.
-- Animated, rigged villagers replace this in the villager phase; proportions carry over.

local Primitives = require(script.Parent.Primitives)

type Ctx = Primitives.Ctx

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local SKINS = { "SkinLight", "SkinMedium", "SkinDeep" }
local TUNICS = { "ClothLinen", "ClothBurgundy", "ClothIndigo", "ClothOlive" }

local Characters = {}

export type VillagerOptions = {
	profession: string?, -- "Farmer" adds a straw hat; nil is a plain labourer
}

function Characters.Villager(ctx: Ctx, rng: Random, opts: VillagerOptions?)
	local skin = SKINS[rng:NextInteger(1, #SKINS)]
	local tunic = TUNICS[rng:NextInteger(1, #TUNICS)]
	local function b(name: string, size: Vector3, pos: Vector3, mat: string, rot: CFrame?)
		Primitives.box(ctx, name, size, CFrame.new(pos) * (rot or CFrame.identity), mat)
	end

	for _, side in { -1, 1 } do
		b("Shoe", Vector3.new(0.11, 0.08, 0.26), Vector3.new(side * 0.08, 0.04, 0.03), "WeatheredLeather")
		b("Leg", Vector3.new(0.13, 0.74, 0.15), Vector3.new(side * 0.08, 0.08 + 0.37, 0), "ClothOlive")
		-- Sleeve hangs from the shoulder with a slight outward swing; hand below it.
		b("Sleeve", Vector3.new(0.11, 0.55, 0.12), Vector3.new(side * 0.26, 1.13, 0), tunic, CFrame.Angles(0, 0, side * math.rad(4)))
		b("Hand", Vector3.new(0.085, 0.1, 0.1), Vector3.new(side * 0.28, 0.81, 0), skin)
		b("Eye", Vector3.new(0.028, 0.022, 0.01), Vector3.new(side * 0.045, 1.6, 0.106), "Eye")
	end
	b("Skirt", Vector3.new(0.42, 0.4, 0.26), Vector3.new(0, 0.74, 0), tunic)
	b("Torso", Vector3.new(0.4, 0.52, 0.24), Vector3.new(0, 1.15, 0), tunic)
	b("Belt", Vector3.new(0.43, 0.06, 0.27), Vector3.new(0, 0.93, 0), "WeatheredLeather")
	b("Pouch", Vector3.new(0.09, 0.1, 0.05), Vector3.new(0.13, 0.87, 0.15), "WeatheredLeather")
	b("Neck", Vector3.new(0.1, 0.06, 0.1), Vector3.new(0, 1.44, 0), skin)
	b("Head", Vector3.new(0.19, 0.23, 0.21), Vector3.new(0, 1.585, 0), skin)
	b("Nose", Vector3.new(0.03, 0.05, 0.03), Vector3.new(0, 1.57, 0.115), skin)
	b("Hair", Vector3.new(0.205, 0.06, 0.22), Vector3.new(0, 1.68, -0.005), "Hair")
	b("HairBack", Vector3.new(0.205, 0.14, 0.04), Vector3.new(0, 1.62, -0.1), "Hair")

	local o = opts or {}
	if o.profession == "Farmer" then
		Primitives.cylinder(ctx, "HatBrim", 0.02, 0.44, CFrame.new(0, 1.705, 0) * UPRIGHT, "WheatStalks")
		Primitives.cylinder(ctx, "HatCrown", 0.1, 0.22, CFrame.new(0, 1.76, 0) * UPRIGHT, "WheatStalks")
	end
end

export type AnimalOptions = {
	stag: boolean?, -- antlers
}

-- Placeholder red deer (Draft): withers and length from Scale.Reference.Animals, feet at the origin,
-- facing +Z, 20 parts (24 with antlers). Stands in until animals get proper art and animation.
function Characters.Deer(ctx: Ctx, rng: Random, withers: number, length: number, opts: AnimalOptions?)
	local s = 0.92 + rng:NextNumber() * 0.16
	local W, L = withers * s, length * s
	local legH = W * 0.6
	local bodyH = W * 0.42
	local bodyY = legH + bodyH / 2 - 0.04
	local bodyL = L * 0.62
	local function b(name: string, size: Vector3, cf: CFrame, mat: string)
		Primitives.box(ctx, name, size, cf, mat)
	end
	b("Body", Vector3.new(W * 0.3, bodyH, bodyL), CFrame.new(0, bodyY, 0), "DeerHide")
	b("Belly", Vector3.new(W * 0.26, 0.05, bodyL * 0.8), CFrame.new(0, bodyY - bodyH / 2 - 0.01, 0), "DeerPale")
	b("Rump", Vector3.new(W * 0.26, bodyH * 0.6, 0.04), CFrame.new(0, bodyY + 0.02, -bodyL / 2 - 0.01), "DeerPale")
	b("Tail", Vector3.new(0.06, 0.12, 0.04), CFrame.new(0, bodyY + bodyH * 0.3, -bodyL / 2 - 0.04), "DeerHide")
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local z = sz * (bodyL / 2 - 0.1)
			b("Leg", Vector3.new(0.07, legH + 0.04, 0.08), CFrame.new(sx * W * 0.1, legH / 2, z), "DeerHide")
			b("Hoof", Vector3.new(0.075, 0.05, 0.09), CFrame.new(sx * W * 0.1, 0.025, z + 0.005), "Eye")
		end
	end
	-- Neck rises forward from the shoulders; head at its top.
	local neckBase = Vector3.new(0, bodyY + bodyH * 0.25, bodyL / 2 - 0.08)
	local headAt = neckBase + Vector3.new(0, W * 0.45, W * 0.22)
	Primitives.beam(ctx, "Neck", neckBase, headAt, W * 0.13, W * 0.16, "DeerHide")
	b("Head", Vector3.new(W * 0.13, W * 0.14, W * 0.2), CFrame.new(headAt + Vector3.new(0, 0, W * 0.07)), "DeerHide")
	b("Muzzle", Vector3.new(W * 0.09, W * 0.08, W * 0.12), CFrame.new(headAt + Vector3.new(0, -0.03, W * 0.2)), "DeerPale")
	b("Nose", Vector3.new(0.04, 0.03, 0.02), CFrame.new(headAt + Vector3.new(0, -0.01, W * 0.265)), "Eye")
	for _, sx in { -1, 1 } do
		b("Ear", Vector3.new(0.03, 0.12, 0.07), CFrame.new(headAt + Vector3.new(sx * W * 0.09, W * 0.09, -W * 0.02)) * CFrame.Angles(0, 0, sx * math.rad(-35)), "DeerHide")
		b("Eye", Vector3.new(0.01, 0.025, 0.025), CFrame.new(headAt + Vector3.new(sx * W * 0.066, 0.02, W * 0.1)), "Eye")
	end
	local o = opts or {}
	if o.stag then
		for _, sx in { -1, 1 } do
			local base = headAt + Vector3.new(sx * 0.04, W * 0.08, 0)
			local tip = base + Vector3.new(sx * 0.16, 0.34, -0.06)
			Primitives.beam(ctx, "Antler", base, tip, 0.025, 0.025, "Antler")
			Primitives.beam(ctx, "Tine", base:Lerp(tip, 0.45), base:Lerp(tip, 0.45) + Vector3.new(0, 0.1, 0.12), 0.02, 0.02, "Antler")
		end
	end
end

return table.freeze(Characters)
