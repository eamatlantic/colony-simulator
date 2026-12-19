--!strict
-- World generator tests. Pure logic, so they run both in Studio (see tests/README.md) and offline
-- with the standalone Luau runner (tests/offline). Returns a function that takes the
-- StartingConditions and WorldGen modules and returns (passed, failed, messages).

return function(SC: any, WorldGen: any): (number, number, { string })
	local passed, failed, log = 0, 0, {}
	local function check(name: string, ok: boolean, detail: string?)
		if ok then
			passed += 1
		else
			failed += 1
			table.insert(log, `FAIL {name}{if detail then ": " .. detail else ""}`)
		end
	end

	local function conditions(seed: number, terrain: string, world: { [string]: any }?, size: number?): any
		local t = table.clone(SC.DEFAULT) :: any
		t.Terrain = terrain
		t.Seed = seed
		if world then
			t.World = world
		end
		if size then
			t.MapSizeCells = size
		end
		return SC.validate(t)
	end

	local function fingerprint(w: any): number
		local h = 0
		for i = 1, #w.Height, 97 do
			h = (h * 31 + math.floor(w.Height[i] * 1000)) % 2147483647
		end
		for _, t in w.Trees do
			h = (h * 31 + math.floor(t.x * 100) + t.seed) % 2147483647
		end
		for _, d in w.Deposits do
			h = (h * 31 + math.floor(d.z * 100)) % 2147483647
		end
		return h
	end

	-- Settings validation.
	do
		local v1 = table.clone(SC.DEFAULT) :: any
		v1.Version = 1
		v1.World = nil
		v1.Terrain = "Mountains"
		local c = SC.validate(v1)
		check("v1 migrates to preset", c.Version == 2 and c.World.MountainCoverage == SC.PRESETS.Mountains.MountainCoverage)
		local d = table.clone(SC.DEFAULT) :: any
		d.Terrain = "Valleys"
		check("terrain change with default World uses new preset", SC.validate(d).World.RiverCount == SC.PRESETS.Valleys.RiverCount)
		local o = conditions(1, "Rolling", { RiverCount = 9, ForestCoverage = -3, TreeSpacingM = 0 / 0, HerdSizeMin = 8, HerdSizeMax = 2, BorderMountains = false, Bogus = 5 })
		check("clamps integer max", o.World.RiverCount == 3)
		check("clamps min", o.World.ForestCoverage == 0)
		check("NaN keeps preset", o.World.TreeSpacingM == SC.PRESETS.Rolling.TreeSpacingM)
		check("herd max >= min", o.World.HerdSizeMax == 8)
		check("boolean override", o.World.BorderMountains == false)
		check("unknown key dropped", (o.World :: any).Bogus == nil)
		check("partial override keeps preset", o.World.LakeCount == SC.PRESETS.Rolling.LakeCount)
		check("resolveSeed fills nil", SC.resolveSeed(SC.validate(SC.DEFAULT), 99).Seed == 99)
	end

	-- Determinism.
	do
		local a = WorldGen.generate(conditions(4242, "Rolling"))
		local b = WorldGen.generate(conditions(4242, "Rolling"))
		local c = WorldGen.generate(conditions(4243, "Rolling"))
		check("same seed same world", fingerprint(a) == fingerprint(b))
		check("different seed different world", fingerprint(a) ~= fingerprint(c))
	end

	-- World invariants across presets and seeds.
	local S = WorldGen.Surface
	for _, terrain in { "Rolling", "Valleys", "Mountains" } do
		for _, seed in { 1, 77, 31337 } do
			local tag = `{terrain}/{seed}`
			local w = WorldGen.generate(conditions(seed, terrain))
			local site = w.StartSite
			local r = site.radiusM
			check(tag .. " start site dry", w.WaterDist[WorldGen.cellAt(w, site.x, site.z)] >= r, `water {w.WaterDist[WorldGen.cellAt(w, site.x, site.z)]}`)
			local level = true
			for k = 0, 11 do
				local a = k / 12 * math.pi * 2
				if math.abs(WorldGen.heightAt(w, site.x + math.cos(a) * r * 0.8, site.z + math.sin(a) * r * 0.8) - site.heightM) > 0.3 then
					level = false
				end
			end
			check(tag .. " clearing is level", level)
			local treeOk = true
			for _, t in w.Trees do
				local i = WorldGen.cellAt(w, t.x, t.z)
				if w.WaterDist[i] < 3 or (t.x - site.x) ^ 2 + (t.z - site.z) ^ 2 < r * r or w.Surface[i] == S.Rock then
					treeOk = false
				end
			end
			check(tag .. " trees on usable land outside clearing", treeOk)
			local starters = 0
			for _, d in w.Deposits do
				if d.starter then
					starters += 1
				end
			end
			check(tag .. " starter deposits", starters == 3, `{starters}`)
			local herdsOk = true
			for _, h in w.Herds do
				if math.sqrt((h.x - site.x) ^ 2 + (h.z - site.z) ^ 2) < 90 then
					herdsOk = false
				end
			end
			check(tag .. " herds away from start", herdsOk)
			local dryOk = true
			for i = 1, #w.Height do
				if w.WaterDist[i] >= 0 and w.Height[i] < 0.4 - 1e-6 then
					dryOk = false
					break
				end
			end
			check(tag .. " dry land above water line", dryOk)
			for _, lake in w.Lakes do
				check(tag .. " lake outside mountains", w.Mountain[WorldGen.cellAt(w, lake.x, lake.z)] < 0.05)
			end
			check(tag .. " has trees", #w.Trees > 200, `{#w.Trees}`)
			check(tag .. " no sheer cliffs", w.Stats.MaxSlope <= 1.9, -- limiter caps each step at 1.7; the gradient combines both axes
				 `{w.Stats.MaxSlope}`)
			check(tag .. " border mountains present", w.Mountain[1] > 0.9 and w.Mountain[#w.Mountain] > 0.9)
		end
	end

	-- Settings are honoured.
	do
		local dry = WorldGen.generate(conditions(5, "Rolling", { RiverCount = 0, LakeCount = 0 }))
		check("no water when rivers and lakes are 0", dry.Stats.WaterShare == 0 and #dry.Rivers == 0)
		local bare = WorldGen.generate(conditions(5, "Rolling", { ForestCoverage = 0, LoneTreeChance = 0 }))
		check("no trees when forest and lone trees are 0", #bare.Trees == 0, `{#bare.Trees}`)
		local still = WorldGen.generate(conditions(5, "Rolling", { DeerHerds = 0 }))
		check("no herds when DeerHerds is 0", #still.Herds == 0)
		local flat = WorldGen.generate(conditions(5, "Rolling", { MountainCoverage = 0, Relief = 0 }))
		check("flat world stays low", flat.Stats.MaxHeightM < 3, `{flat.Stats.MaxHeightM}`)
		local three = WorldGen.generate(conditions(5, "Rolling", { RiverCount = 3 }))
		check("three rivers", #three.Rivers == 3)
		check("later rivers are tributaries", not three.Rivers[1].tributary and three.Rivers[2].tributary and three.Rivers[3].tributary)
		local dense = WorldGen.generate(conditions(5, "Rolling", { TreeSpacingM = 4 }))
		local sparse = WorldGen.generate(conditions(5, "Rolling", { TreeSpacingM = 10 }))
		check("tree spacing changes count", #dense.Trees > #sparse.Trees * 3, `{#dense.Trees} vs {#sparse.Trees}`)
		for _, size in { 256, 1024 } do
			local w = WorldGen.generate(conditions(9, "Rolling", nil, size))
			check(`map size {size}`, w.SizeM == size and w.N == size / 2)
		end
	end

	return passed, failed, log
end
