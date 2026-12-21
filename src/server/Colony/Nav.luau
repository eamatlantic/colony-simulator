--!strict
--!native
--!optimize 2
-- Finds walking routes round buildings, yard goods, trees, rocks and water.
--
-- The map is a grid of half-metre cells. Each cell counts the solid things covering it, already grown
-- by a person's half-width, so a route is a line through cells that count zero. Things are added
-- when they appear and removed with the same shape when they go. A route is a straight line when
-- nothing is in the way; otherwise A* finds the cells and the result is pulled straight.
-- Buildings are solid here: ColonyService adds the step through the door (see Layout).
-- Coordinates are metres, map centred on (0, 0).

local Nav = {}

local CELL = 0.5
local BODY = 0.3 -- half a person's width, metres
local WATER = 0x8000 -- flag beside the count: water, which only hunters wade
local WATER_EDGE = 0.3 -- metres from the water's edge that still count as water
local GREED = 1.2 -- above 1 looks towards the goal first: far fewer cells for a slightly longer way
local MAX_CELLS = 15000 -- give up beyond this many cells looked at
local SNAP = 12 -- how many cells away to look for free ground when a route starts or ends in something solid

local n = 0
local half = 0
local solid: buffer = buffer.create(0) -- u16 per cell: count, plus the WATER flag
local cost: buffer = buffer.create(0) -- f32: cost to reach a cell in the current search
local mark: buffer = buffer.create(0) -- u32: search number * 2, plus 1 once a cell is settled
local came: buffer = buffer.create(0) -- u32: the cell before it
local search = 0

-- For performance tests.
Nav.stats = { routes = 0, searches = 0, failed = 0, cells = 0, seconds = 0 }

function Nav.init(world: any)
	n = math.floor(world.SizeM / CELL)
	half = world.SizeM / 2
	solid = buffer.create(n * n * 2)
	cost = buffer.create(n * n * 4)
	mark = buffer.create(n * n * 4)
	came = buffer.create(n * n * 4)
	search = 0
	local k = math.floor(world.CellM / CELL)
	for wz = 0, world.N - 1 do
		for wx = 0, world.N - 1 do
			if world.WaterDist[wz * world.N + wx + 1] < WATER_EDGE then
				for iz = wz * k, math.min(n, wz * k + k) - 1 do
					for ix = wx * k, math.min(n, wx * k + k) - 1 do
						buffer.writeu16(solid, (iz * n + ix) * 2, WATER)
					end
				end
			end
		end
	end
end

local function bump(i: number, by: number)
	buffer.writeu16(solid, i * 2, buffer.readu16(solid, i * 2) + by)
end

local function cellRange(low: number, high: number): (number, number)
	return math.max(0, math.floor((low + half) / CELL)), math.min(n - 1, math.floor((high + half) / CELL))
end

-- Adds (by = 1) or removes (by = -1) a solid box turned by `yaw`, as CFrame.Angles(0, yaw, 0) turns it.
function Nav.box(cx: number, cz: number, halfW: number, halfD: number, yaw: number, by: number)
	local w, d = halfW + BODY, halfD + BODY
	local c, s = math.cos(yaw), math.sin(yaw)
	local ex, ez = math.abs(c) * w + math.abs(s) * d, math.abs(s) * w + math.abs(c) * d
	local x0, x1 = cellRange(cx - ex, cx + ex)
	local z0, z1 = cellRange(cz - ez, cz + ez)
	for iz = z0, z1 do
		local dz = (iz + 0.5) * CELL - half - cz
		for ix = x0, x1 do
			local dx = (ix + 0.5) * CELL - half - cx
			if math.abs(dx * c - dz * s) <= w and math.abs(dx * s + dz * c) <= d then
				bump(iz * n + ix, by)
			end
		end
	end
end

-- Adds or removes a round solid thing.
function Nav.disc(cx: number, cz: number, radius: number, by: number)
	local r = radius + BODY
	local x0, x1 = cellRange(cx - r, cx + r)
	local z0, z1 = cellRange(cz - r, cz + r)
	for iz = z0, z1 do
		local dz = (iz + 0.5) * CELL - half - cz
		for ix = x0, x1 do
			local dx = (ix + 0.5) * CELL - half - cx
			if dx * dx + dz * dz <= r * r then
				bump(iz * n + ix, by)
			end
		end
	end
end

local function cellOf(x: number, z: number): number
	local ix = math.clamp(math.floor((x + half) / CELL), 0, n - 1)
	local iz = math.clamp(math.floor((z + half) / CELL), 0, n - 1)
	return iz * n + ix
end

local function centre(i: number): (number, number)
	return (i % n + 0.5) * CELL - half, (i // n + 0.5) * CELL - half
end

-- Can someone stand here? Dry ground with nothing solid on it.
function Nav.free(x: number, z: number): boolean
	return buffer.readu16(solid, cellOf(x, z) * 2) == 0
end

local function clear(ax: number, az: number, bx: number, bz: number, mask: number): boolean
	local dx, dz = bx - ax, bz - az
	local steps = math.ceil(math.sqrt(dx * dx + dz * dz) / (CELL / 2))
	for i = 0, steps do
		local t = if steps > 0 then i / steps else 0
		if bit32.band(buffer.readu16(solid, cellOf(ax + dx * t, az + dz * t) * 2), mask) ~= 0 then
			return false
		end
	end
	return true
end

-- Is the straight line between two points free of everything, or (`dry`) only of water?
function Nav.open(a: Vector3, b: Vector3, dry: boolean?): boolean
	return clear(a.X, a.Z, b.X, b.Z, if dry then WATER else 0xFFFF)
end

-- The free cell nearest (x, z), or nil when there is none close by.
local function freeNear(x: number, z: number, mask: number): number?
	local at = cellOf(x, z)
	if bit32.band(buffer.readu16(solid, at * 2), mask) == 0 then
		return at
	end
	local ix, iz = at % n, at // n
	local best: number?, bestD = nil, math.huge
	for jz = math.max(0, iz - SNAP), math.min(n - 1, iz + SNAP) do
		for jx = math.max(0, ix - SNAP), math.min(n - 1, ix + SNAP) do
			local i = jz * n + jx
			if bit32.band(buffer.readu16(solid, i * 2), mask) == 0 then
				local cx, cz = centre(i)
				local d = (cx - x) ^ 2 + (cz - z) ^ 2
				if d < bestD then
					best, bestD = i, d
				end
			end
		end
	end
	return best
end

-- The open list: a binary heap of cells by estimated total cost.
local heapKey: { number } = {}
local heapCell: { number } = {}
local heapSize = 0

local function push(key: number, cell: number)
	heapSize += 1
	local i = heapSize
	while i > 1 do
		local up = i // 2
		if heapKey[up] <= key then
			break
		end
		heapKey[i], heapCell[i] = heapKey[up], heapCell[up]
		i = up
	end
	heapKey[i], heapCell[i] = key, cell
end

local function pop(): number
	local top = heapCell[1]
	local key, cell = heapKey[heapSize], heapCell[heapSize]
	heapSize -= 1
	local i = 1
	while true do
		local down = i * 2
		if down > heapSize then
			break
		end
		if down < heapSize and heapKey[down + 1] < heapKey[down] then
			down += 1
		end
		if heapKey[down] >= key then
			break
		end
		heapKey[i], heapCell[i] = heapKey[down], heapCell[down]
		i = down
	end
	heapKey[i], heapCell[i] = key, cell
	return top
end

-- Cells from start to goal, or nil when there is no way (or none within MAX_CELLS).
local function aStar(start: number, goal: number, mask: number): { number }?
	search += 1
	local open, settled = search * 2, search * 2 + 1
	local gx, gz = goal % n, goal // n
	local function estimate(ix: number, iz: number): number
		local dx, dz = math.abs(ix - gx), math.abs(iz - gz)
		return (math.max(dx, dz) + 0.4142 * math.min(dx, dz)) * GREED
	end
	heapSize = 0
	buffer.writef32(cost, start * 4, 0)
	buffer.writeu32(mark, start * 4, open)
	push(estimate(start % n, start // n), start)
	local looked = 0
	local found = false
	while heapSize > 0 do
		local at = pop()
		if at == goal then
			found = true
			break
		end
		if buffer.readu32(mark, at * 4) == settled then
			continue
		end
		buffer.writeu32(mark, at * 4, settled)
		looked += 1
		if looked > MAX_CELLS then
			break
		end
		local ix, iz = at % n, at // n
		local g = buffer.readf32(cost, at * 4)
		for dz = -1, 1 do
			local jz = iz + dz
			if jz < 0 or jz >= n then
				continue
			end
			for dx = -1, 1 do
				local jx = ix + dx
				if (dx == 0 and dz == 0) or jx < 0 or jx >= n then
					continue
				end
				local to = jz * n + jx
				if bit32.band(buffer.readu16(solid, to * 2), mask) ~= 0 then
					continue
				end
				local step = 1
				if dx ~= 0 and dz ~= 0 then
					-- No squeezing past a corner.
					if bit32.band(buffer.readu16(solid, (iz * n + jx) * 2), mask) ~= 0 or bit32.band(buffer.readu16(solid, (jz * n + ix) * 2), mask) ~= 0 then
						continue
					end
					step = 1.4142
				end
				local seen = buffer.readu32(mark, to * 4)
				local new = g + step
				if seen == settled or (seen == open and buffer.readf32(cost, to * 4) <= new) then
					continue
				end
				buffer.writeu32(mark, to * 4, open)
				buffer.writef32(cost, to * 4, new)
				buffer.writeu32(came, to * 4, at)
				push(new + estimate(jx, jz), to)
			end
		end
	end
	Nav.stats.searches += 1
	Nav.stats.cells += looked
	if not found then
		return nil
	end
	local back = { goal }
	local at = goal
	while at ~= start do
		at = buffer.readu32(came, at * 4)
		table.insert(back, at)
	end
	local cells = table.create(#back)
	for i = #back, 1, -1 do
		table.insert(cells, back[i])
	end
	return cells
end

-- The points to walk through from `a` to reach `b`, ending with `b`. `wade` lets the route cross
-- water. With no dry way round it wades anyway, and with no way at all it is the straight line.
function Nav.route(a: Vector3, b: Vector3, wade: boolean?): { Vector3 }
	local began = os.clock()
	Nav.stats.routes += 1
	local mask = if wade then 0x7FFF else 0xFFFF
	if clear(a.X, a.Z, b.X, b.Z, mask) then
		Nav.stats.seconds += os.clock() - began
		return { b }
	end
	local route: { Vector3 } = {}
	local start, goal = freeNear(a.X, a.Z, mask), freeNear(b.X, b.Z, mask)
	local cells = if start and goal then aStar(start, goal, mask) else nil
	if start and goal and cells then
		-- Someone standing in something solid (a building went up round them) steps out first.
		local x, z = a.X, a.Z
		if start ~= cellOf(x, z) then
			x, z = centre(start)
			table.insert(route, Vector3.new(x, 0, z))
		end
		-- The corners of the cell path, then only those needed to keep clear of everything.
		local corners: { Vector3 } = {}
		for i = 2, #cells - 1 do
			if cells[i] - cells[i - 1] ~= cells[i + 1] - cells[i] then
				local cx, cz = centre(cells[i])
				table.insert(corners, Vector3.new(cx, 0, cz))
			end
		end
		local ex, ez = b.X, b.Z
		if goal ~= cellOf(ex, ez) then
			ex, ez = centre(goal)
		end
		table.insert(corners, Vector3.new(ex, 0, ez))
		for i = 1, #corners - 1 do
			local after = corners[i + 1]
			if not clear(x, z, after.X, after.Z, mask) then
				table.insert(route, corners[i])
				x, z = corners[i].X, corners[i].Z
			end
		end
		if goal ~= cellOf(b.X, b.Z) then
			table.insert(route, corners[#corners])
		end
	else
		if not wade then
			return Nav.route(a, b, true)
		end
		Nav.stats.failed += 1
	end
	table.insert(route, b)
	Nav.stats.seconds += os.clock() - began
	return route
end

return Nav
