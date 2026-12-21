--!strict
-- Gatherable things on the map: trees, stone and iron deposits, berry bushes and mushrooms.
-- The player marks them (drag a box with the Gather tool); labourers only work marked nodes.
-- Positions are metres. Each node keeps a reference to its model under workspace.World or Colony.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Colony = require(Shared:WaitForChild("Config"):WaitForChild("Colony"))
local WorldGen = require(Shared:WaitForChild("WorldGen"))
local RoadPath = require(Shared:WaitForChild("RoadPath"))
local Rng = require(Shared:WaitForChild("WorldGen"):WaitForChild("Rng"))
local Nav = require(script.Parent:WaitForChild("Nav"))

local M = 4

export type Node = {
	id: number,
	index: number?, -- trees and deposits: place in the generated world's list
	kind: string, -- key of Colony.NODES
	x: number,
	z: number,
	model: Model?,
	marked: boolean,
	claimedBy: any?,
	cycles: number,
	available: boolean,
	regrowMonth: number?,
	clearFor: number, -- how many crop fields need this node gone (see Nodes.queueClearing)
	markedBefore: boolean, -- was it marked by the player before a field queued it
	mine: boolean?, -- a finished mining hut works it, so labourers leave it alone
}

local Nodes = {}

local all: { Node } = {}
local byModel: { [Model]: Node } = {}
local deposits: { [number]: Node } = {} -- by their place in the world's list
local worldData: any
local forageFolder: Folder
local factoryModule: any

-- How far from its centre each kind stands in the way, in metres. Mushrooms are stepped over.
Nodes.SOLID = { Tree = 0.3, Stone = 1.5, Iron = 1.5, Berries = 0.7 } :: { [string]: number }

-- Takes a node's model off the map for good, and out of villagers' way.
local function removeModel(node: Node)
	local model = node.model
	if model then
		byModel[model] = nil
		model:Destroy()
		node.model = nil
		if Nodes.SOLID[node.kind] then
			Nav.disc(node.x, node.z, Nodes.SOLID[node.kind], -1)
		end
	end
end

local function setVisible(model: Model, name: string, visible: boolean)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Name == name then
			p.Transparency = if visible then 0 else 1
		end
	end
end

local function setMarkVisual(node: Node)
	local model = node.model
	if not model then
		return
	end
	local ring = model:FindFirstChild("MarkRing")
	if node.marked and node.available and not ring then
		local p = Instance.new("Part")
		p.Name = "MarkRing"
		p.Shape = Enum.PartType.Cylinder
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(214, 170, 82)
		p.Transparency = 0.35
		local d = if node.kind == "Tree" then 2.6 else 2.2
		p.Size = Vector3.new(0.15, d * M, d * M)
		local pivot = model:GetPivot().Position
		p.CFrame = CFrame.new(pivot.X, pivot.Y + 0.35, pivot.Z) * CFrame.Angles(0, 0, math.pi / 2)
		p.Parent = model
	elseif not (node.marked and node.available) and ring then
		ring:Destroy()
	end
end

local function add(kind: string, x: number, z: number, model: Model?, index: number?): Node
	local node: Node = {
		id = #all + 1,
		index = index,
		kind = kind,
		x = x,
		z = z,
		model = model,
		marked = false,
		claimedBy = nil,
		cycles = Colony.NODES[kind].cycles,
		available = true,
		regrowMonth = nil,
		clearFor = 0,
		markedBefore = false,
	}
	table.insert(all, node)
	if model then
		byModel[model] = node
		model:SetAttribute("NodeKind", kind)
		if Nodes.SOLID[kind] then
			Nav.disc(x, z, Nodes.SOLID[kind], 1)
		end
	end
	return node
end

-- Registers trees and deposits already built by WorldGenerationService and spawns forage around
-- the start site. `factory` is the AssetFactory module.
function Nodes.init(world: any, worldRoot: Instance, colonyRoot: Instance, factory: any)
	local treeModels: { [number]: Model } = {}
	local depositModels: { [number]: Model } = {}
	for _, m in worldRoot:GetDescendants() do
		if m:IsA("Model") then
			local t, d = m:GetAttribute("TreeIndex"), m:GetAttribute("DepositIndex")
			if type(t) == "number" then
				treeModels[t] = m
			elseif type(d) == "number" then
				depositModels[d] = m
			end
		end
	end
	for i, t in world.Trees do
		if treeModels[i] then
			add("Tree", t.x, t.z, treeModels[i], i)
		end
	end
	for i, d in world.Deposits do
		if depositModels[i] then
			deposits[i] = add(d.kind, d.x, d.z, depositModels[i], i)
		end
	end

	-- Forage at the forest edge: near trees in a ring round the start site.
	local forage = Instance.new("Folder")
	forage.Name = "Forage"
	forage.Parent = colonyRoot
	worldData, forageFolder, factoryModule = world, forage, factory
	local site = world.StartSite
	local ring = Colony.FORAGE_RING_M
	local candidates = {}
	for _, t in world.Trees do
		local d = math.sqrt((t.x - site.x) ^ 2 + (t.z - site.z) ^ 2)
		if d > ring[1] and d < ring[2] then
			table.insert(candidates, t)
		end
	end
	local rng = Rng.new(world.Seed + 77)
	local placed = 0
	local tries = 0
	while placed < Colony.FORAGE_COUNT and #candidates > 0 and tries < Colony.FORAGE_COUNT * 6 do
		tries += 1
		local t = candidates[math.floor(rng:range(1, #candidates + 0.999))]
		local a, r = rng:range(0, math.pi * 2), rng:range(2.5, 6)
		local x, z = t.x + math.cos(a) * r, t.z + math.sin(a) * r
		local cell = WorldGen.cellAt(world, x, z)
		if world.WaterDist[cell] > 3 and math.sqrt((x - site.x) ^ 2 + (z - site.z) ^ 2) > site.radiusM * 0.5 then
			local kind = if rng:range(0, 1) < 0.6 then "Berries" else "Mushrooms"
			local y = WorldGen.heightAt(world, x, z) * M
			local model = factory.prop(if kind == "Berries" then "BerryBush" else "Mushrooms", CFrame.new(x * M, y - 0.2, z * M) * CFrame.Angles(0, rng:range(0, 6.28), 0), world.Seed + placed)
			model.Parent = forage
			add(kind, x, z, model)
			placed += 1
		end
	end
	return placed
end

local FORAGE_KINDS = { Berries = true, Mushrooms = true }

-- Seeds up to `count` berry bushes and mushroom patches under trees within `radius` metres of
-- (cx, cz), for a gatherer's hut. Counts the forage already there. Returns how many it added.
function Nodes.seedForage(cx: number, cz: number, radius: number, count: number, seed: number): number
	local have = 0
	for _, node in all do
		if FORAGE_KINDS[node.kind] and node.model and (node.x - cx) ^ 2 + (node.z - cz) ^ 2 < radius * radius then
			have += 1
		end
	end
	local want = count - have
	if want <= 0 then
		return 0
	end
	local trees = {}
	for _, node in all do
		local d2 = (node.x - cx) ^ 2 + (node.z - cz) ^ 2
		if node.kind == "Tree" and node.model and d2 < (radius - 3) ^ 2 and d2 > 36 then
			table.insert(trees, node)
		end
	end
	local rng = Random.new(seed)
	local added, tries = 0, 0
	while added < want and #trees > 0 and tries < want * 8 do
		tries += 1
		local t = trees[rng:NextInteger(1, #trees)]
		local a, r = rng:NextNumber() * math.pi * 2, rng:NextNumber(2, 4.5)
		local x, z = t.x + math.cos(a) * r, t.z + math.sin(a) * r
		if worldData.WaterDist[WorldGen.cellAt(worldData, x, z)] > 3 then
			local kind = if rng:NextNumber() < 0.6 then "Berries" else "Mushrooms"
			local y = WorldGen.heightAt(worldData, x, z) * M
			local model = factoryModule.prop(if kind == "Berries" then "BerryBush" else "Mushrooms", CFrame.new(x * M, y - 0.2, z * M) * CFrame.Angles(0, rng:NextNumber() * 6.28, 0), seed + added)
			model.Parent = forageFolder
			add(kind, x, z, model)
			added += 1
		end
	end
	return added
end

-- Claims the nearest ripe forage within `radius` of (cx, cz) for a gatherer, marked or not.
function Nodes.claimForageWithin(cx: number, cz: number, radius: number, pos: Vector3, who: any, reachable: (Vector3) -> boolean): Node?
	local best, bestD = nil, math.huge
	for _, node in all do
		if FORAGE_KINDS[node.kind] and node.available and node.claimedBy == nil and node.model and (node.x - cx) ^ 2 + (node.z - cz) ^ 2 < radius * radius then
			local d = (node.x - pos.X) ^ 2 + (node.z - pos.Z) ^ 2
			if d < bestD and reachable(Vector3.new(node.x, 0, node.z)) then
				best, bestD = node, d
			end
		end
	end
	if best then
		best.claimedBy = who
	end
	return best
end

function Nodes.fromModel(model: Instance): Node?
	local m: Instance? = model
	while m and m ~= workspace do
		if m:IsA("Model") and byModel[m :: Model] then
			return byModel[m :: Model]
		end
		m = m.Parent
	end
	return nil
end

-- A deposit by its place in the world's list, and the ones still standing of a kind (or of both).
function Nodes.deposit(index: number): Node?
	return deposits[index]
end

function Nodes.deposits(kind: string?): { Node }
	local list = {}
	for _, node in deposits do
		if node.model and (kind == nil or node.kind == kind) then
			table.insert(list, node)
		end
	end
	return list
end

-- Hands a deposit to a mining hut: from now on only its miners work it.
function Nodes.giveToMine(node: Node)
	node.mine = true
	node.marked = false
	if node.model then
		node.model:SetAttribute("Mined", true) -- for the client's previews
	end
	setMarkVisual(node)
end

-- Miners take up to `amount` from a deposit's rock. Returns how much they got.
function Nodes.dig(node: Node, amount: number): number
	local yield = Colony.NODES[node.kind].yield
	local cycles = math.min(node.cycles, math.ceil(amount / yield))
	node.cycles -= cycles
	if node.cycles <= 0 then
		Nodes.drop(node)
	end
	return cycles * yield
end

-- Takes a node off the map for good.
function Nodes.drop(node: Node)
	removeModel(node)
	node.available = false
end

-- Which node kinds each Gather filter covers ("All" covers every kind).
local FILTER_KINDS: { [string]: { [string]: boolean } } = {
	Tree = { Tree = true },
	Stone = { Stone = true },
	Iron = { Iron = true },
	Forage = { Berries = true, Mushrooms = true },
}
Nodes.FILTERS = { "All", "Tree", "Stone", "Iron", "Forage" }

-- Marks (or unmarks) every node inside the box whose kind passes `filter`. The box has opposite
-- corners (x1, z1) and (x2, z2) and is turned by `angle` (radians from X towards Z). Returns how many
-- changed, and how many of those `reachable` (when given) says no villager can walk to.
function Nodes.mark(x1: number, z1: number, x2: number, z2: number, on: boolean, filter: string?, angle: number?, reachable: ((Vector3) -> boolean)?): (number, number)
	local kinds = filter and FILTER_KINDS[filter]
	local c, s = math.cos(angle or 0), math.sin(angle or 0)
	local midX, midZ = (x1 + x2) / 2, (z1 + z2) / 2
	local dx, dz = x2 - x1, z2 - z1
	local halfU, halfV = math.abs(dx * c + dz * s) / 2, math.abs(-dx * s + dz * c) / 2
	local function inside(x: number, z: number): boolean
		local px, pz = x - midX, z - midZ
		return math.abs(px * c + pz * s) <= halfU and math.abs(-px * s + pz * c) <= halfV
	end
	local count, cutOff = 0, 0
	for _, node in all do
		-- Nodes a crop field is waiting on stay marked until they are gone.
		if node.model and not node.mine and (kinds == nil or kinds[node.kind]) and node.marked ~= on and inside(node.x, node.z) and not (not on and node.clearFor > 0) then
			node.marked = on
			count += 1
			if reachable and not reachable(Vector3.new(node.x, 0, node.z)) then
				cutOff += 1
			end
			setMarkVisual(node)
		end
	end
	return count, cutOff
end

-- Nearest marked, available, unclaimed node to `pos`, claimed for `who`. Nodes that yield
-- `prefer` (a resource) count as five times closer, so food comes first when stores run low.
function Nodes.claimNearest(pos: Vector3, who: any, reachable: (Vector3) -> boolean, prefer: string?): Node?
	local best, bestD = nil, math.huge
	for _, node in all do
		if node.marked and node.available and node.claimedBy == nil and node.model then
			local d = (node.x - pos.X) ^ 2 + (node.z - pos.Z) ^ 2
			if prefer and Colony.NODES[node.kind].resource == prefer then
				d /= 25
			end
			if d < bestD and reachable(Vector3.new(node.x, 0, node.z)) then
				best, bestD = node, d
			end
		end
	end
	if best then
		best.claimedBy = who
	end
	return best
end

function Nodes.release(node: Node)
	node.claimedBy = nil
end

function Nodes.anyMarked(): boolean
	for _, node in all do
		if node.marked and node.available and node.model then
			return true
		end
	end
	return false
end

-- One work cycle on a node. Returns the resource and amount gathered.
function Nodes.harvest(node: Node, month: number): (string, number)
	local def = Colony.NODES[node.kind]
	node.cycles -= 1
	node.claimedBy = nil
	if node.cycles <= 0 then
		local model = node.model
		if def.regrowMonths and node.clearFor == 0 then -- forage in a field's way is dug up, not left to regrow
			node.available = false
			node.regrowMonth = month + def.regrowMonths
			if model then
				setVisible(model, "Berry", false)
			end
		else
			removeModel(node)
			node.available = false
		end
		setMarkVisual(node)
	end
	return def.resource, def.yield
end

-- Regrows forage (not in winter). Regrown forage keeps its mark.
function Nodes.monthTick(month: number)
	local winter = (math.floor(month) % 12) >= 9
	for _, node in all do
		if node.regrowMonth and month >= node.regrowMonth and not winter and node.model then
			node.regrowMonth = nil
			node.available = true
			node.cycles = Colony.NODES[node.kind].cycles
			setVisible(node.model, "Berry", true)
			setMarkVisual(node)
		end
	end
end

-- Clears trees and forage inside a building footprint (oriented box). Returns false if a
-- deposit is in the way.
function Nodes.clearFootprint(cx: number, cz: number, halfW: number, halfD: number, yaw: number): boolean
	local cf = CFrame.new(cx, 0, cz) * CFrame.Angles(0, yaw, 0)
	local inside = {}
	for _, node in all do
		if node.model then
			local p = cf:PointToObjectSpace(Vector3.new(node.x, 0, node.z))
			local rock = node.kind == "Stone" or node.kind == "Iron"
			local pad = if rock then 1.2 elseif node.kind == "Tree" then 0.8 else 0.4
			if math.abs(p.X) < halfW + pad and math.abs(p.Z) < halfD + pad then
				if node.kind == "Stone" or node.kind == "Iron" then
					return false
				end
				table.insert(inside, node)
			end
		end
	end
	for _, node in inside do
		removeModel(node)
		node.available = false
	end
	return true
end

-- Clears trees and forage from a strip `half` metres either side of a path. False, with nothing
-- cleared, if a rock deposit is in the way.
function Nodes.clearPath(points: { Vector3 }, half: number): boolean
	local inside = {}
	for _, node in all do
		if node.model then
			local solid = Nodes.SOLID[node.kind]
			local _, off = RoadPath.nearest(points, node.x, node.z)
			if off < half + (if solid then solid + 0.3 else 0) then
				if node.kind == "Stone" or node.kind == "Iron" then
					return false
				end
				table.insert(inside, node)
			end
		end
	end
	for _, node in inside do
		removeModel(node)
		node.available = false
	end
	return true
end

-- Trees and forage inside an axis-aligned box (metres), for a crop field. Returns nil if a stone
-- or iron deposit is in the way.
function Nodes.inBox(cx: number, cz: number, halfW: number, halfD: number): { Node }?
	local inside = {}
	for _, node in all do
		if node.model then
			local pad = if node.kind == "Tree" then 0.8 else 0.4
			if math.abs(node.x - cx) < halfW + pad and math.abs(node.z - cz) < halfD + pad then
				if node.kind == "Stone" or node.kind == "Iron" then
					return nil
				end
				table.insert(inside, node)
			end
		end
	end
	return inside
end

-- A crop field needs these nodes gone: they are marked so the usual gatherers cut them and haul the
-- yield to storage. Each node is harvested once whichever fields or marks ask for it, because a
-- villager must claim it first and it disappears when its last cycle is cut.
function Nodes.queueClearing(list: { Node })
	for _, node in list do
		if node.clearFor == 0 then
			node.markedBefore = node.marked
		end
		node.clearFor += 1
		node.marked = true
		if not node.available then -- a picked bush waiting to regrow: nothing to gather, dig it up
			removeModel(node)
		end
		setMarkVisual(node)
	end
end

-- A removed field no longer needs its nodes cleared. Nodes the player had not marked are unmarked
-- again, unless another field still needs them. A villager already cutting one finishes the job.
function Nodes.cancelClearing(list: { Node })
	for _, node in list do
		node.clearFor = math.max(0, node.clearFor - 1)
		if node.clearFor == 0 and node.model then
			node.marked = node.markedBefore
			setMarkVisual(node)
		end
	end
end

-- The solid node this point is inside, if any (for tests).
function Nodes.touching(x: number, z: number): Node?
	for _, node in all do
		local r = Nodes.SOLID[node.kind]
		if r and node.model and (node.x - x) ^ 2 + (node.z - z) ^ 2 < r * r then
			return node
		end
	end
	return nil
end

-- How many of these nodes are still standing.
function Nodes.remaining(list: { Node }): number
	local n = 0
	for _, node in list do
		if node.model then
			n += 1
		end
	end
	return n
end

-- Claims one of these nodes for `who`, nearest first: a farmer clearing their own field.
function Nodes.claimFrom(list: { Node }, pos: Vector3, who: any, reachable: (Vector3) -> boolean): Node?
	local best, bestD = nil, math.huge
	for _, node in list do
		if node.model and node.available and node.claimedBy == nil then
			local d = (node.x - pos.X) ^ 2 + (node.z - pos.Z) ^ 2
			if d < bestD and reachable(Vector3.new(node.x, 0, node.z)) then
				best, bestD = node, d
			end
		end
	end
	if best then
		best.claimedBy = who
	end
	return best
end

----------------------------------------------------------------------------------------------------
-- Saving. Trees and deposits are stored as differences from the generated world, by their index in
-- it; forage is stored whole, because gatherers' huts add to it.

local function r2(n: number): number
	return math.round(n * 100) / 100
end

function Nodes.snapshot(): any
	local function group(): any
		return { gone = {}, marked = {}, cut = {} }
	end
	local out = { trees = group(), deposits = group(), forage = {} }
	for _, node in all do
		-- A mark that only exists because a field asked for it comes back with the field.
		local marked = if node.clearFor > 0 then node.markedBefore else node.marked
		if FORAGE_KINDS[node.kind] then
			if node.model then
				table.insert(out.forage, { node.kind, r2(node.x), r2(node.z), node.cycles, node.regrowMonth or -1, marked })
			end
			continue
		end
		local g = if node.kind == "Tree" then out.trees else out.deposits
		if not node.model then
			table.insert(g.gone, node.index)
		else
			if marked then
				table.insert(g.marked, node.index)
			end
			if node.cycles ~= Colony.NODES[node.kind].cycles then
				table.insert(g.cut, { node.index, node.cycles })
			end
		end
	end
	return out
end

-- Puts a freshly initialised map back to a snapshot. Call after init, before any fields exist.
function Nodes.restore(saved: any)
	local byIndex = { trees = {}, deposits = {} } :: any
	for i = #all, 1, -1 do
		local node = all[i]
		if FORAGE_KINDS[node.kind] then
			removeModel(node)
			table.remove(all, i)
		else
			byIndex[if node.kind == "Tree" then "trees" else "deposits"][node.index] = node
		end
	end
	for _, name in { "trees", "deposits" } do
		local g, nodes = saved[name], byIndex[name]
		for _, index in g.gone do
			local node = nodes[index]
			if node and node.model then
				removeModel(node)
				node.available = false
			end
		end
		for _, c in g.cut do
			local node = nodes[c[1]]
			if node then
				node.cycles = c[2]
			end
		end
		for _, index in g.marked do
			local node = nodes[index]
			if node then
				node.marked = true
				setMarkVisual(node)
			end
		end
	end
	for _, f in saved.forage do
		local kind, x, z = f[1], f[2], f[3]
		local seed = math.floor(math.abs(x * 73 + z * 131))
		local y = WorldGen.heightAt(worldData, x, z) * M
		local model = factoryModule.prop(if kind == "Berries" then "BerryBush" else "Mushrooms", CFrame.new(x * M, y - 0.2, z * M) * CFrame.Angles(0, seed % 628 / 100, 0), seed)
		model.Parent = forageFolder
		local node = add(kind, x, z, model)
		node.cycles, node.marked = f[4], f[6]
		if f[5] >= 0 then -- picked, waiting to regrow
			node.available, node.regrowMonth = false, f[5]
			setVisible(model, "Berry", false)
		end
		setMarkVisual(node)
	end
end

function Nodes.count(): number
	return #all
end

return Nodes
