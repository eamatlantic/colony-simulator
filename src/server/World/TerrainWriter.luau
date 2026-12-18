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

-- Clears the terrain and writes the world. Returns the number of voxels written.
function TerrainWriter.write(world: World, terrain: Terrain?): number
	local t = terrain or workspace.Terrain
	t:Clear()
	TerrainWriter.colours(t)

	local M = Scale.STUDS_PER_METRE
	local RES = 4 -- studs per voxel (1 m)
	local CH = 64 -- columns per chunk side
	local half = world.SizeM / 2 * M
	local water = world.WaterLevelM * M
	local minH = math.huge
	for _, h in world.Height do
		minH = math.min(minH, h)
	end
	local yMin = (math.floor(minH) - 2) * M -- studs, on the voxel grid
	local heightAt, cellAt = WorldGen.heightAt, WorldGen.cellAt
	local voxels = 0

	for cx = -half, half - 1, CH * RES do
		for cz = -half, half - 1, CH * RES do
			-- Column heights first, so the chunk is only as tall as its highest ground.
			local cols, colMat = table.create(CH * CH, 0), table.create(CH * CH, Enum.Material.Grass)
			local top = water
			for ix = 1, CH do
				for iz = 1, CH do
					local xm = (cx + (ix - 0.5) * RES) / M
					local zm = (cz + (iz - 0.5) * RES) / M
					local hs = heightAt(world, xm, zm) * M
					local k = (ix - 1) * CH + iz
					cols[k] = hs
					colMat[k] = MATERIAL_FOR[world.Surface[cellAt(world, xm, zm)]] or Enum.Material.Grass
					top = math.max(top, hs)
				end
			end
			local yMax = (math.ceil(top / RES) + 1) * RES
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
					local k = (ix - 1) * CH + iz
					local hs, mat = cols[k], colMat[k]
					for iy = 1, ny do
						local y0 = yMin + (iy - 1) * RES
						-- Voxel surfaces render half a voxel above their fill level, hence the -2 (TestMap calibration).
						local o = math.clamp((hs - 2 - y0) / RES, 0, 1)
						if o > 0 and not (o < 0.5 and y0 < water and hs < water) then
							mx[iy][iz] = if y0 + RES < hs - 6 then Enum.Material.Ground else mat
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
