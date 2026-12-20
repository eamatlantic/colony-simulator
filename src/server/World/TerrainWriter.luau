--!strict
-- Writes a generated World's ground and water into workspace.Terrain with WriteVoxels, one
-- 64 x 64 m chunk at a time (1 voxel = 1 m = 4 studs). Yields between chunks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared:WaitForChild("Config"):WaitForChild("Palette"))
local Scale = require(Shared:WaitForChild("Config"):WaitForChild("Scale"))
local WorldGen = require(Shared:WaitForChild("WorldGen"))

type World = WorldGen.World

local TerrainWriter = {}

local SURFACE = WorldGen.Surface
local MATERIAL_FOR: { [number]: Enum.Material } = {
	[SURFACE.Grass] = Enum.Material.Grass,
	[SURFACE.Forest] = Enum.Material.LeafyGrass,
	[SURFACE.Rock] = Enum.Material.Rock,
	[SURFACE.Mud] = Enum.Material.Mud,
	[SURFACE.Shore] = Enum.Material.Ground,
	[SURFACE.Bed] = Enum.Material.Mud,
}

function TerrainWriter.colours(terrain: Terrain)
	terrain:SetMaterialColor(Enum.Material.Grass, Palette.Vegetation.Grass)
	terrain:SetMaterialColor(Enum.Material.LeafyGrass, Palette.Vegetation.Moss)
	terrain:SetMaterialColor(Enum.Material.Ground, Palette.Terrain.Earth)
	terrain:SetMaterialColor(Enum.Material.Rock, Palette.Terrain.Stone)
	terrain:SetMaterialColor(Enum.Material.Mud, Color3.fromHex("#5E4E3B"))
	terrain:SetMaterialColor(Enum.Material.Sand, Palette.Terrain.Road)
	terrain.WaterColor = Palette.Terrain.Water
	terrain.Decoration = false -- see KNOWN_ISSUES: animated grass reads knee-high at this scale
end

-- Ground beyond the playable map: the edge profile continues outward and rises, so the map
-- does not end in a cliff over the void. Rivers keep their channel out through the skirt.
TerrainWriter.SKIRT_M = 64 -- one chunk on every side
local SKIRT_RISE = 0.6 -- metres of rise per metre beyond the edge

local function groundAt(world: World, xm: number, zm: number): (number, Enum.Material)
	local half = world.SizeM / 2
	local cx, cz = math.clamp(xm, -half, half), math.clamp(zm, -half, half)
	local h = WorldGen.heightAt(world, cx, cz)
	local cell = WorldGen.cellAt(world, cx, cz)
	local mat = MATERIAL_FOR[world.Surface[cell]] or Enum.Material.Grass
	local out = math.max(math.abs(xm - cx), math.abs(zm - cz))
	if out > 0 then
		local wd = world.WaterDist[cell]
		local keep = 1 - math.clamp((wd - 6) / 24, 0, 1) -- 1 at a river mouth, 0 well away from it
		-- The gorge closes before the skirt ends, so the river seems to turn away into the hills
		-- instead of stopping at a cut with empty space behind it.
		local t = math.clamp((out - 28) / 28, 0, 1)
		keep *= 1 - t * t * (3 - 2 * t)
		h += out * SKIRT_RISE * (1 - keep)
		if out > 6 and keep < 0.5 then
			mat = Enum.Material.Rock
		end
	end
	return h, mat
end

-- Clears the terrain and writes the world, plus the skirt, nearest chunks to the start first. Returns the number of voxels written.
function TerrainWriter.write(world: World, terrain: Terrain?): number
	local t = terrain or workspace.Terrain
	t:Clear()
	TerrainWriter.colours(t)

	local M = Scale.STUDS_PER_METRE
	local RES = 4 -- studs per voxel (1 m)
	local CH = 64 -- columns per chunk side
	local half = (world.SizeM / 2 + TerrainWriter.SKIRT_M) * M
	local water = world.WaterLevelM * M
	local minH = math.huge
	for _, h in world.Height do
		minH = math.min(minH, h)
	end
	local floor = (math.floor(minH) - 2) * M -- studs, on the voxel grid: 2 m below the deepest bed
	local voxels = 0
	local W = CH + 2 -- columns with a one-column border, for neighbour heights

	-- Chunks nearest the starting site first, so the view the player opens on fills in first.
	local chunks = {}
	for cx = -half, half - 1, CH * RES do
		for cz = -half, half - 1, CH * RES do
			table.insert(chunks, Vector2.new(cx, cz))
		end
	end
	local site = Vector2.new(world.StartSite.x, world.StartSite.z) * M
	local centre = Vector2.one * CH * RES / 2
	table.sort(chunks, function(a, b)
		return (a + centre - site).Magnitude < (b + centre - site).Magnitude
	end)

	for _, chunk in chunks do
		local cx, cz = chunk.X, chunk.Y
		do
			-- Column heights first (with a border), so the chunk is only as tall as its highest
			-- ground and each column knows its lowest neighbour.
			local cols, colMat = table.create(W * W, 0), table.create(W * W, Enum.Material.Grass)
			local top, bottom = water, math.huge
			for ix = 0, CH + 1 do
				for iz = 0, CH + 1 do
					local xm = (cx + (ix - 0.5) * RES) / M
					local zm = (cz + (iz - 0.5) * RES) / M
					local h, mat = groundAt(world, xm, zm)
					local k = ix * W + iz + 1
					cols[k] = h * M
					colMat[k] = mat
					bottom = math.min(bottom, h * M)
					if ix >= 1 and ix <= CH and iz >= 1 and iz <= CH then
						top = math.max(top, h * M)
					end
				end
			end
			local yMax = (math.ceil(top / RES) + 1) * RES
			-- Ground is filled 2 m below the chunk's lowest surface, never below the map's floor: the
			-- hollow underneath is never seen, and mountain and skirt chunks skip most of their depth.
			local yMin = math.max(floor, (math.floor(math.min(bottom, water) / RES) - 2) * RES)
			local ny = (yMax - yMin) // RES
			local region = Region3.new(Vector3.new(cx, yMin, cz), Vector3.new(cx + CH * RES, yMax, cz + CH * RES))
			local mats, occ = table.create(CH), table.create(CH)
			for ix = 1, CH do
				local mx, ox = table.create(ny), table.create(ny)
				mats[ix], occ[ix] = mx, ox
				for iy = 1, ny do
					mx[iy], ox[iy] = table.create(CH, Enum.Material.Air), table.create(CH, 0)
				end
				for iz = 1, CH do
					local k = ix * W + iz + 1
					local hs, mat = cols[k], colMat[k]
					-- The surface material runs down every face a neighbour exposes, so steep sides
					-- show rock or grass, not stripes of the earth underneath.
					local exposed = math.min(cols[k - W], cols[k + W], cols[k - 1], cols[k + 1], hs - 6) - RES
					for iy = 1, ny do
						local y0 = yMin + (iy - 1) * RES
						-- Voxel surfaces render half a voxel above their fill level, hence the -2 (TestMap calibration).
						local o = math.clamp((hs - 2 - y0) / RES, 0, 1)
						if o > 0 and not (o < 0.5 and y0 < water and hs < water) then
							-- Rock stays rock all the way down, so steep rock faces never show earth bands.
							mx[iy][iz] = if y0 + RES < exposed and mat ~= Enum.Material.Rock then Enum.Material.Ground else mat
							ox[iy][iz] = o
						elseif y0 < water then
							mx[iy][iz] = Enum.Material.Water
							ox[iy][iz] = math.clamp((water - y0) / RES, 0, 1) -- water has no half-voxel offset
						else
							break -- everything above is air (already filled)
						end
					end
				end
			end
			t:WriteVoxels(region, RES, mats, occ)
			voxels += CH * CH * ny
			task.wait()
		end
	end
	return voxels
end

return table.freeze(TerrainWriter)
