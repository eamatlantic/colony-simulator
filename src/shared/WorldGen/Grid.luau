--!strict
-- Lookups into a generated World's cell grid.

local Types = require(script.Parent.Types)

type World = Types.World

local Grid = {}

-- Ground height (m) at any point, bilinear between cell centres.
function Grid.heightAt(world: World, x: number, z: number): number
	local n, c = world.N, world.CellM
	local fx = math.clamp((x + world.SizeM / 2) / c - 0.5, 0, n - 1)
	local fz = math.clamp((z + world.SizeM / 2) / c - 0.5, 0, n - 1)
	local ix, iz = math.min(math.floor(fx), n - 2), math.min(math.floor(fz), n - 2)
	local tx, tz = fx - ix, fz - iz
	local h = world.Height
	local i = iz * n + ix + 1
	local a = h[i] + (h[i + 1] - h[i]) * tx
	local b = h[i + n] + (h[i + n + 1] - h[i + n]) * tx
	return a + (b - a) * tz
end

-- Index of the cell containing a point (clamped to the map).
function Grid.cellAt(world: World, x: number, z: number): number
	local n, c = world.N, world.CellM
	local ix = math.clamp(math.floor((x + world.SizeM / 2) / c), 0, n - 1)
	local iz = math.clamp(math.floor((z + world.SizeM / 2) / c), 0, n - 1)
	return iz * n + ix + 1
end

return table.freeze(Grid)
