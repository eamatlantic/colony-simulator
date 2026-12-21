--!strict
-- The settlement's roads: their models, how fast people walk where, and the quickest way that uses
-- them. ColonyService decides who lays them and what they cost.
--
-- A road is laid in stretches of about two metres. Its model is see-through until each stretch is
-- done. Finished roads are painted into a grid of half-metre cells (for walking speed) and joined
-- into a network of points (for finding the way). Metres, map centred on (0, 0).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Colony = require(Shared:WaitForChild("Config"):WaitForChild("Colony"))
local Materials = require(Shared:WaitForChild("Config"):WaitForChild("Materials"))
local RoadPath = require(Shared:WaitForChild("RoadPath"))
local Nav = require(script.Parent:WaitForChild("Nav"))

local M = 4
local CELL = 0.5
local JOIN = 2.4 -- points of different roads this near are joined
local MIN_WALK = 7 -- walks shorter than this many metres don't go looking for a road
local WORTH = 0.95 -- a way by road must take less than this share of the time straight across
local GHOST = 0.7 -- transparency of a stretch still to be laid
local RANK: { [string]: number } = {}
for i, kind in { "DirtRoad", "CobbleRoad", "BrickRoad", "PavedRoad" } do
	RANK[kind] = i -- the better road lies on top where two cross
end

export type Road = {
	id: number,
	kind: string,
	def: Colony.RoadDef,
	line: RoadPath.Line,
	points: RoadPath.Path,
	length: number,
	cost: { [string]: number },
	delivered: { [string]: number },
	inTransit: { [string]: number },
	todo: { number }, -- stretches nobody has taken yet
	left: number, -- stretches not yet laid
	complete: boolean,
	removed: boolean,
	model: Model,
	stretches: { { BasePart } },
}

type Point = { x: number, z: number, speed: number, road: Road, links: { number }, costs: { number } }

local Roads = {}
Roads.list = {} :: { Road }

local folder: Folder
local size = 0
local n = 0
local speeds: buffer = buffer.create(0) -- u8 per cell: walking speed in hundredths above 1
local network: { Point } = {}
local best = 1 -- the fastest speed on the network

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include

function Roads.init(sizeM: number, parent: Folder)
	size = sizeM
	n = math.floor(sizeM / CELL)
	speeds = buffer.create(n * n)
	groundParams.FilterDescendantsInstances = { workspace.Terrain }
	folder = Instance.new("Folder")
	folder.Name = "Roads"
	folder.Parent = parent
end

----------------------------------------------------------------------------------------------------
-- Models

local function ground(p: Vector3): Vector3
	local hit = workspace:Raycast(Vector3.new(p.X * M, 800, p.Z * M), Vector3.new(0, -1600, 0), groundParams)
	return Vector3.new(p.X * M, if hit then hit.Position.Y else 0, p.Z * M)
end

-- A slab lying on the ground between four corners (studs): a and b the near side (left, right), c and
-- d the far side. Its top is `lift` above the ground.
local function slab(name: string, material: string, a: Vector3, b: Vector3, c: Vector3, d: Vector3, lift: number, gap: number, seed: number): Part
	local mid = (a + b + c + d) / 4
	local on = ground(Vector3.new(mid.X / M, 0, mid.Z / M))
	local along, across = (c + d - a - b) / 2, (b + d - a - c) / 2
	local up = along:Cross(across).Unit
	if up.Y < 0 then
		up = -up
	end
	local p = Instance.new("Part")
	p.Name = name
	local long = math.max((c - a).Magnitude, (d - b).Magnitude) -- the outside of a bend is longer
	p.Size = Vector3.new(across.Magnitude - gap, 0.6, long - gap)
	p.CFrame = CFrame.fromMatrix(Vector3.new(mid.X, math.max(mid.Y, on.Y), mid.Z) + up * (lift - 0.3), up:Cross(along.Unit), up)
	p.Anchored, p.CanCollide, p.CanTouch, p.CastShadow = true, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	Materials.apply(p, material, seed)
	return p
end

local LOOK: { [string]: { lanes: number, rows: number, gap: number, kerb: boolean, ragged: number } } = {
	DirtRoad = { lanes = 2, rows = 1, gap = -0.35, kerb = false, ragged = 0.3 },
	CobbleRoad = { lanes = 2, rows = 1, gap = -0.2, kerb = false, ragged = 0.18 },
	BrickRoad = { lanes = 2, rows = 1, gap = -0.1, kerb = true, ragged = 0 },
	PavedRoad = { lanes = 2, rows = 2, gap = 0.14, kerb = true, ragged = 0 },
}

local function draw(road: Road)
	local look, def = LOOK[road.kind], road.def
	local rng = Random.new(road.id * 77)
	local lift = 0.1 + RANK[road.kind] * 0.05 + road.id % 5 * 0.008 -- no two crossing roads quite level
	local count = #road.points - 1
	-- Ragged edges are shared by neighbouring stretches, so they meet.
	local edges = {}
	for i = 1, #road.points do
		edges[i] = { def.widthM / 2 + rng:NextNumber(-look.ragged, look.ragged), def.widthM / 2 + rng:NextNumber(-look.ragged, look.ragged) }
	end
	local function at(i: number, t: number, off: number): Vector3 -- off: -1 one edge to 1 the other
		local j = math.min(i + 1, #road.points)
		local p = road.points[i]:Lerp(road.points[j], t)
		local side = RoadPath.across(road.points, i):Lerp(RoadPath.across(road.points, j), t)
		local half = edges[i][if off < 0 then 1 else 2] * (1 - t) + edges[j][if off < 0 then 1 else 2] * t
		return ground(p + side * off * half)
	end
	for i = 1, count do
		local parts: { BasePart } = {}
		for row = 1, look.rows do
			local t0, t1 = (row - 1) / look.rows, row / look.rows
			for lane = 1, look.lanes do
				local o0, o1 = -1 + 2 * (lane - 1) / look.lanes, -1 + 2 * lane / look.lanes
				table.insert(parts, slab("Paving", def.material, at(i, t0, o0), at(i, t0, o1), at(i, t1, o0), at(i, t1, o1), lift, look.gap, rng:NextInteger(1, 9999)))
			end
		end
		if look.kerb then
			-- A bed under the slabs, so the joints on the outside of a bend show stone and not grass.
			table.insert(parts, slab("Bed", "RoadKerb", at(i, 0, -0.95), at(i, 0, 0.95), at(i, 1, -0.95), at(i, 1, 0.95), lift - 0.07, -0.9, 1))
			local inner = 1 - 0.3 / def.widthM * 2
			for _, s in { -1, 1 } do
				table.insert(parts, slab("Kerb", "RoadKerb", at(i, 0, s * inner), at(i, 0, s), at(i, 1, s * inner), at(i, 1, s), lift + 0.12, 0.05, rng:NextInteger(1, 9999)))
			end
		end
		for _, p in parts do
			p.Transparency = GHOST
			p.Parent = road.model
		end
		road.stretches[i] = parts
	end
end

local function publish(road: Road)
	local m = road.model
	m:SetAttribute("Laid", 1 - road.left / math.max(1, #road.stretches))
	if road.complete then
		m:SetAttribute("Status", `{math.round(road.length)} m. People walk {math.round((road.def.speed - 1) * 100)}% faster on it.`)
		return
	end
	local missing = {}
	for res, need in road.cost do
		local have = road.delivered[res] or 0
		if have < need then
			table.insert(missing, `{res} {have}/{need}`)
		end
	end
	m:SetAttribute("Status", if #missing > 0 then "Materials: " .. table.concat(missing, ", ") else "Being laid. Builders do this work.")
end
Roads.publish = publish

----------------------------------------------------------------------------------------------------
-- Speed and network

local function paint(road: Road)
	local value = math.round((road.def.speed - 1) * 100)
	local reach = road.def.widthM / 2 + 0.25
	for i = 2, #road.points do
		local a, b = road.points[i - 1], road.points[i]
		local parts = math.max(1, math.ceil((b - a).Magnitude / CELL))
		for k = 0, parts do
			local p = a:Lerp(b, k / parts)
			for iz = math.max(0, math.floor((p.Z - reach + size / 2) / CELL)), math.min(n - 1, math.floor((p.Z + reach + size / 2) / CELL)) do
				for ix = math.max(0, math.floor((p.X - reach + size / 2) / CELL)), math.min(n - 1, math.floor((p.X + reach + size / 2) / CELL)) do
					local dx, dz = (ix + 0.5) * CELL - size / 2 - p.X, (iz + 0.5) * CELL - size / 2 - p.Z
					if dx * dx + dz * dz <= reach * reach and buffer.readu8(speeds, iz * n + ix) < value then
						buffer.writeu8(speeds, iz * n + ix, value)
					end
				end
			end
		end
	end
end

-- How many times faster than usual people walk at a point.
function Roads.speedAt(x: number, z: number): number
	if #network == 0 then
		return 1
	end
	local ix, iz = math.floor((x + size / 2) / CELL), math.floor((z + size / 2) / CELL)
	if ix < 0 or iz < 0 or ix >= n or iz >= n then
		return 1
	end
	return 1 + buffer.readu8(speeds, iz * n + ix) / 100
end

local function link(i: number, j: number)
	local a, b = network[i], network[j]
	local cost = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) / math.min(a.speed, b.speed)
	table.insert(a.links, j)
	table.insert(a.costs, cost)
	table.insert(b.links, i)
	table.insert(b.costs, cost)
end

-- Rebuilds the network from the finished roads.
local function connect()
	table.clear(network)
	best = 1
	local squares: { [number]: { number } } = {}
	local function key(x: number, z: number): number
		return math.floor(x / JOIN) * 10000 + math.floor(z / JOIN)
	end
	for _, road in Roads.list do
		if not road.complete then
			continue
		end
		best = math.max(best, road.def.speed)
		for i, p in road.points do
			table.insert(network, { x = p.X, z = p.Z, speed = road.def.speed, road = road, links = {}, costs = {} })
			local id = #network
			if i > 1 then
				link(id - 1, id)
			end
			for dx = -1, 1 do
				for dz = -1, 1 do
					for _, other in squares[key(p.X + dx * JOIN, p.Z + dz * JOIN)] or {} do
						local o = network[other]
						if (o.x - p.X) ^ 2 + (o.z - p.Z) ^ 2 < JOIN * JOIN then
							link(other, id)
						end
					end
				end
			end
		end
		for back = #network - #road.points + 1, #network do
			local k = key(network[back].x, network[back].z)
			squares[k] = squares[k] or {}
			table.insert(squares[k], back)
		end
	end
end

-- The open list of the search: a binary heap by estimated total time.
local heapKey: { number } = {}
local heapId: { number } = {}
local heapSize = 0
local function push(k: number, id: number)
	heapSize += 1
	local i = heapSize
	while i > 1 and heapKey[i // 2] > k do
		heapKey[i], heapId[i] = heapKey[i // 2], heapId[i // 2]
		i //= 2
	end
	heapKey[i], heapId[i] = k, id
end
local function pop(): (number, number)
	local topKey, topId = heapKey[1], heapId[1]
	local k, id = heapKey[heapSize], heapId[heapSize]
	heapSize -= 1
	local i = 1
	while i * 2 <= heapSize do
		local down = i * 2
		if down < heapSize and heapKey[down + 1] < heapKey[down] then
			down += 1
		end
		if heapKey[down] >= k then
			break
		end
		heapKey[i], heapId[i] = heapKey[down], heapId[down]
		i = down
	end
	heapKey[i], heapId[i] = k, id
	return topKey, topId
end

-- The points of the quickest way by road from `a` to `b`, or nil if going straight is as good.
-- Walking up to a road and off it again counts as open ground. `keep` metres to one side of the middle.
function Roads.way(a: Vector3, b: Vector3, keep: number): { Vector3 }?
	local straight = math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
	if #network == 0 or straight < MIN_WALK then
		return nil
	end
	local limit = straight * WORTH
	local cost: { [number]: number }, from: { [number]: number }, settled: { [number]: boolean } = {}, {}, {}
	heapSize = 0
	local function ahead(p: Point): number
		return math.sqrt((p.x - b.X) ^ 2 + (p.z - b.Z) ^ 2)
	end
	for id, p in network do
		local on = math.sqrt((p.x - a.X) ^ 2 + (p.z - a.Z) ^ 2)
		local guess = on + ahead(p) / best
		if guess < limit then
			cost[id] = on
			push(guess, id)
		end
	end
	local goal, total = 0, limit
	while heapSize > 0 do
		local guess, id = pop()
		if guess >= total then
			break
		end
		if settled[id] then
			continue
		end
		settled[id] = true
		local p = network[id]
		local off = cost[id] + ahead(p)
		if from[id] and off < total then
			goal, total = id, off
		end
		for i, to in p.links do
			local new = cost[id] + p.costs[i]
			if not settled[to] and new < (cost[to] or math.huge) then
				local g = new + ahead(network[to]) / best
				if g < total then
					cost[to], from[to] = new, id
					push(g, to)
				end
			end
		end
	end
	if goal == 0 then
		return nil
	end
	local back: { Vector3 } = {}
	local at: number? = goal
	while at do
		table.insert(back, Vector3.new(network[at].x, 0, network[at].z))
		at = from[at]
	end
	-- Turn it round, drop the points along straight stretches, and keep to one side.
	local way: { Vector3 } = {}
	for i = #back, 1, -1 do
		local p = back[i]
		local last, after = way[#way], back[i - 1]
		if last and (p - last).Magnitude < 0.05 then
			continue
		end
		if last and after and (after - p).Magnitude > 0.05 and (p - last).Unit:Dot((after - p).Unit) > 0.9995 then
			continue
		end
		table.insert(way, p)
	end
	local out: { Vector3 } = {}
	for i, p in way do
		local q = p + RoadPath.across(way, i) * keep
		out[i] = if Nav.free(q.X, q.Z) then q else p
	end
	-- Don't wade a river to reach a road on the far bank.
	if not Nav.open(a, out[1], true) or not Nav.open(out[#out], b, true) then
		return nil
	end
	return out
end

----------------------------------------------------------------------------------------------------

-- Puts a road on the map, see-through until it is laid.
function Roads.add(id: number, kind: string, line: RoadPath.Line): Road
	local points, length = RoadPath.points(line)
	local def = Colony.ROADS[kind]
	local model = Instance.new("Model")
	model.Name = `{kind}_{id}`
	model:SetAttribute("Kind", "Road")
	model:SetAttribute("BuildingId", id)
	model:SetAttribute("RoadKind", kind)
	model:SetAttribute("Title", def.name)
	model:SetAttribute("Line", RoadPath.write(line))
	model:SetAttribute("Complete", false)
	local road: Road = {
		id = id,
		kind = kind,
		def = def,
		line = line,
		points = points,
		length = length,
		cost = Colony.roadCost(kind, length),
		delivered = {},
		inTransit = {},
		todo = {},
		left = #points - 1,
		complete = false,
		removed = false,
		model = model,
		stretches = {},
	}
	for i = 1, #points - 1 do
		road.todo[i] = i
	end
	draw(road)
	table.insert(Roads.list, road)
	publish(road)
	model.Parent = folder
	return road
end

function Roads.lay(road: Road, stretch: number)
	for _, p in road.stretches[stretch] do
		p.Transparency = 0
	end
	road.left -= 1
	if road.left == 0 then
		road.complete = true
		road.model:SetAttribute("Complete", true)
		paint(road)
		connect()
	end
	publish(road)
end

-- Sets a road loaded from a save to how far it had got: `todo` lists the stretches still to lay.
function Roads.restore(road: Road, todo: { number })
	local open = {}
	road.todo = {}
	for _, i in todo do
		if road.stretches[i] and not open[i] then
			open[i] = true
			table.insert(road.todo, i)
		end
	end
	for i in road.stretches do
		if not open[i] then
			Roads.lay(road, i)
		end
	end
	publish(road)
end

-- The stretches not yet laid, counting those someone is on now.
function Roads.unlaid(road: Road): { number }
	local list = {}
	for i, parts in road.stretches do
		if parts[1].Transparency > 0 then
			table.insert(list, i)
		end
	end
	return list
end

function Roads.remove(road: Road)
	road.removed = true
	road.model:Destroy()
	local i = table.find(Roads.list, road)
	if i then
		table.remove(Roads.list, i)
	end
	if road.complete then
		buffer.fill(speeds, 0, 0)
		for _, other in Roads.list do
			if other.complete then
				paint(other)
			end
		end
		connect()
	end
end

-- Is there a road in a box turned by `yaw`?
function Roads.inBox(cx: number, cz: number, halfW: number, halfD: number, yaw: number): boolean
	for _, road in Roads.list do
		if RoadPath.hitsBox(road.points, road.def.widthM, cx, cz, halfW, halfD, yaw) then
			return true
		end
	end
	return false
end

function Roads.metres(): number
	local total = 0
	for _, road in Roads.list do
		total += road.length
	end
	return total
end

return Roads
