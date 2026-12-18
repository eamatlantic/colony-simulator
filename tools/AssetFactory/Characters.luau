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

return table.freeze(Characters)
