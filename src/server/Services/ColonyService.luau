--!strict
-- ColonyService: the settlement simulation for the first playable build.
--
-- Owns the stock, buildings, households and villagers, the calendar, hunger and births. The player
-- directs the work: they mark nodes to gather (Nodes), place build sites and workplaces, and split
-- adults into Labourers, Builders and each workplace's workers (gatherers, hunters, fishermen,
-- woodcutters). Villagers then carry it out on their own, and haul supplies from storage to build
-- sites and to their homes whenever the supplies are there.
--
-- Clients read ReplicatedStorage.ColonyState attributes and the attributes on each villager and
-- building model, and send orders through ReplicatedStorage.ColonyRemote. Positions are metres.
--
-- One settlement per server: it belongs to the first player who joins, is loaded from their save
-- (SettlementStore) and saved every minute, when they leave and when the server closes. Anyone else
-- who lands here is sent to a server of their own.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Colony = require(Shared:WaitForChild("Config"):WaitForChild("Colony"))
local StartingConditions = require(Shared:WaitForChild("Config"):WaitForChild("StartingConditions"))
local WorldGen = require(Shared:WaitForChild("WorldGen"))
local Waterside = require(Shared:WaitForChild("Waterside"))
local RoadPath = require(Shared:WaitForChild("RoadPath"))
local MineSite = require(Shared:WaitForChild("MineSite"))

local ColonyFolder = script.Parent.Parent:WaitForChild("Colony")
local Sim = require(ColonyFolder:WaitForChild("Sim"))
local Nav = require(ColonyFolder:WaitForChild("Nav"))
local Layout = require(ColonyFolder:WaitForChild("Layout"))
local Nodes = require(ColonyFolder:WaitForChild("Nodes"))
local Wildlife = require(ColonyFolder:WaitForChild("Wildlife"))
local Fields = require(ColonyFolder:WaitForChild("Fields"))
local Roads = require(ColonyFolder:WaitForChild("Roads"))
local SettlementStore = require(ColonyFolder:WaitForChild("SettlementStore"))
local Metrics = require(script.Parent:WaitForChild("Metrics"))

local M = 4
local WALK = Colony.WALK_SPEED_M

type Building = {
	id: number,
	asset: string,
	def: Colony.BuildingDef,
	x: number,
	z: number,
	yaw: number,
	y: number,
	w: number, -- footprint in metres (crop fields set their own; others use the def's)
	d: number,
	model: Model?,
	complete: boolean,
	cancelled: boolean?, -- a build site the player called off while people were still at it
	progress: number,
	delivered: { [string]: number },
	inTransit: { [string]: number },
	household: Household?,
	wanted: number, -- workplaces: workers the player asked for
	staff: number, -- workplaces: workers assigned now
	produced: number, -- workplaces: goods brought to storage so far
	layout: Layout.Layout?, -- its entrance and yard (crop fields have none)
	blocking: "Site" | "Building" | nil, -- how it now stands in villagers' way (see standInWay)
	field: Fields.Field?, -- crop fields: the plots
	tool: string?, -- smithies: the kind of tool being made (a key of Colony.TOOLS)
	deposit: number?, -- mining huts: the deposit they work, by its place in the world's list
	reserve: number?, -- and how much is left below ground
	spent: boolean?, -- a mining hut with nothing left to dig
	demolish: number?, -- seconds of work done taking it down, once the player has asked for that
}

type Household = {
	id: number,
	surname: string,
	members: { Villager },
	home: Building?,
	pantry: number,
	firewood: number,
	starving: number,
	cold: number,
	hauling: boolean,
}

type Villager = {
	id: number,
	name: string,
	model: Model,
	mover: Sim.Mover,
	adult: boolean,
	sex: string, -- "Male" | "Female"
	ageMonths: number,
	spouse: Villager?,
	lastBirth: number?, -- mothers: the month their youngest was born
	household: Household,
	role: string,
	alive: boolean,
	claim: Nodes.Node?,
	deer: Wildlife.Deer?,
	workplace: Building?,
	plot: Fields.Plot?, -- farmers: the plot they are working
	transit: { site: Building, res: string, amount: number }?,
	tool: number, -- months of wear left in their tool (adults) and clothes; 0 means they have none
	clothes: number,
	toolKind: string, -- what the tool is made of (a key of Colony.TOOLS)
	load: { [string]: number }?, -- goods in hand that no store counts; a save puts them back in storage
}

local ColonyService = {}

local FIRST: { [string]: { string } } = {
	Male = { "Bram", "Edric", "Godwin", "Jory", "Leofric", "Osric", "Rowan", "Wat", "Aldous", "Cuthbert", "Gunnar", "Hugh", "Ivo", "Kenric", "Oswin", "Alric", "Bennet", "Cedric", "Dunstan", "Edmund", "Giles", "Hal", "Merek", "Piers", "Robin", "Simon", "Tobias", "Ulric", "Walter", "Wystan" },
	Female = { "Alda", "Cecily", "Elsbeth", "Hild", "Isolde", "Maud", "Sabine", "Tamsin", "Ysolt", "Bertha", "Edith", "Fenna", "Joan", "Mildred", "Ness", "Agnes", "Avice", "Beatrice", "Clarice", "Ebba", "Emma", "Gisela", "Hawise", "Ida", "Lettice", "Mabel", "Nell", "Odette", "Rohesia", "Winifred" },
}
local SURNAMES = { "Ashford", "Brook", "Carter", "Dunmore", "Fletcher", "Greaves", "Hollins", "Marsh", "Thatcher", "Wyke" }

local state: Folder
local remote: RemoteEvent
local world: any
local factory: any
local root: Folder
local buildingsFolder: Folder
local villagersFolder: Folder
local templates: Folder

local stock: { [string]: number } = {}
local buildings: { Building } = {}
local households: { Household } = {}
local villagers: { Villager } = {}
local nextId = 0
local builderTarget = Colony.DEFAULT_BUILDERS
local firewoodTarget = Colony.DEFAULT_FIREWOOD_TARGET
local toolTarget = Colony.DEFAULT_TOOL_TARGET
local clothingTarget = Colony.DEFAULT_CLOTHING_TARGET
local splitting = 0
local month = 0
local unlocked: { [string]: boolean } = {} -- crops the settlement has seed for
local owner: number? = nil -- UserId the settlement is saved under

local assignRoles: () -> () -- defined with the villagers; finished workplaces call it
local publishUnlocks: () -> () -- defined with the seed unlocks
local houseFamilies: () -> () -- defined with the villagers; finished houses call it

local function uid(): number
	nextId += 1
	return nextId
end

----------------------------------------------------------------------------------------------------
-- State published to clients

-- All food in storage: the plain "Food" pile (forage, fish, game) and every crop by name.
local function foodTotal(): number
	local n = stock.Food or 0
	for _, crop in Colony.CROP_ORDER do
		n += stock[crop] or 0
	end
	return n
end

-- Tools are stored by kind too, one pile for each of Colony.TOOLS.
local Tooling = {}
Tooling.kindOf = {} :: { [string]: string } -- pile to kind
for kind, def in Colony.TOOLS do
	Tooling.kindOf[def.recipe.output] = kind
end

function Tooling.total(): number
	local n = 0
	for pile in Tooling.kindOf do
		n += stock[pile] or 0
	end
	return n
end

-- The best kind of tool there is one of.
function Tooling.best(): string?
	for i = #Colony.TOOL_ORDER, 1, -1 do
		if (stock[Colony.TOOLS[Colony.TOOL_ORDER[i]].recipe.output] or 0) >= 1 then
			return Colony.TOOL_ORDER[i]
		end
	end
	return nil
end

-- What a workshop makes and from what. The smithy's is the player's choice.
function Tooling.recipe(b: Building): Colony.Recipe
	return if b.def.trade == "Blacksmith" then Colony.TOOLS[b.tool or Colony.DEFAULT_TOOL].recipe else Colony.RECIPES[b.def.trade :: string]
end

-- How much of what a workshop makes is in storage: for a smithy, tools of any kind.
function Tooling.held(output: string): number
	return if Tooling.kindOf[output] then Tooling.total() else stock[output] or 0
end

local function setStock(res: string, delta: number)
	stock[res] = math.max(0, (stock[res] or 0) + delta)
	state:SetAttribute(res, math.floor(stock[res]))
	if Tooling.kindOf[res] then
		state:SetAttribute(Colony.TOOLS[Tooling.kindOf[res]].count, math.floor(stock[res]))
		state:SetAttribute("Tools", math.floor(Tooling.total()))
	end
	if res == "Food" or Colony.CROPS[res] then
		-- The HUD shows one Food total; the Stores window shows each kind.
		state:SetAttribute("OtherFood", math.floor(stock.Food or 0))
		state:SetAttribute("Food", math.floor(foodTotal()))
	end
end

-- Takes `n` food out of storage, a share from every kind there is (so meals stay varied).
-- Returns how much it took, and how much of each kind.
local function takeFood(n: number): (number, { [string]: number })
	local total = foodTotal()
	local take = math.min(n, total)
	local shares = {}
	if take <= 0 then
		return 0, shares
	end
	local piles = { "Food" }
	for _, crop in Colony.CROP_ORDER do
		table.insert(piles, crop)
	end
	for _, pile in piles do
		local have = stock[pile] or 0
		if have > 0 then
			shares[pile] = take * have / total
			setStock(pile, -shares[pile])
		end
	end
	return take, shares
end

local function notice(text: string, player: Player?)
	if player then
		remote:FireClient(player, "Notice", text)
	else
		remote:FireAllClients("Notice", text, true) -- true: news of the settlement, kept in the Town window
	end
end

-- Births, deaths and marriages this year and last, for the Town window.
type Tally = { year: number, Births: number, Deaths: number, Marriages: number }
local function blankTally(year: number): Tally
	return { year = year, Births = 0, Deaths = 0, Marriages = 0 }
end
local tally, lastTally = blankTally(0), blankTally(-1)

local function publishTally()
	local year = math.floor(month) // 12
	if tally.year ~= year then
		lastTally = if tally.year == year - 1 then tally else blankTally(year - 1)
		tally = blankTally(year)
	end
	for _, kind in { "Births", "Deaths", "Marriages" } do
		state:SetAttribute(kind .. "ThisYear", (tally :: any)[kind])
		state:SetAttribute(kind .. "LastYear", (lastTally :: any)[kind])
	end
end

local function record(kind: string)
	publishTally()
	local t = tally :: any
	t[kind] += 1
	publishTally()
end

-- First-year goals (Colony.GOALS): which are met, how many houses the Homes goal wants, and
-- whether hunger or cold has killed anyone this year.
type Goals = { done: { [string]: boolean }, homes: number, lost: boolean }
local goals: Goals = { done = {}, homes = 0, lost = false }

local function publishGoals()
	local all = true
	for _, goal in Colony.GOALS do
		state:SetAttribute("Goal" .. goal.id, goals.done[goal.id] == true)
		all = all and goals.done[goal.id] == true
	end
	state:SetAttribute("GoalHomesTarget", goals.homes)
	state:SetAttribute("GoalLost", goals.lost)
	state:SetAttribute("GoalsDone", all)
end

local function meetGoal(id: string)
	if goals.done[id] then
		return
	end
	goals.done[id] = true
	Metrics.event("GoalMet", math.floor(month), `Goal - {id}`)
	if id == "Food" then
		Metrics.step(Metrics.STEP.Food)
	end
	for _, goal in Colony.GOALS do
		if goal.id == id then
			notice(`Goal met: {goal.title}.`)
		end
	end
	publishGoals()
end

local function checkGoals()
	if state:GetAttribute("GoalsDone") then
		return
	end
	local houses = 0
	for _, b in buildings do
		if b.complete then
			houses += if b.def.kind == "House" then 1 else 0
			local trade = b.def.trade
			if trade == "Farmer" or trade == "Gatherer" or trade == "Hunter" or trade == "Fisher" then
				if b.produced > 0 then -- food has reached storage, not just a field drawn on the grass
					meetGoal("Food")
				end
			elseif trade == "Woodcutter" and b.staff > 0 then
				meetGoal("Firewood")
			end
		end
	end
	if houses >= goals.homes then
		meetGoal("Homes")
	end
end

-- A year has ended: did everyone get through its winter?
local function goalYear()
	if not goals.lost and #villagers > 0 then
		meetGoal("Winter")
	end
	goals.lost = false
	publishGoals()
end

local function publishPeople()
	local adults, children, builders, laborers, homeless, housed = 0, 0, 0, 0, 0, 0
	local trades: { [string]: number } = {}
	for _, v in villagers do
		if v.adult then
			adults += 1
			if v.role == "Builder" then
				builders += 1
			elseif v.role == "Laborer" then
				laborers += 1
			else
				trades[v.role] = (trades[v.role] or 0) + 1
			end
		else
			children += 1
		end
	end
	local parts = {}
	for _, id in { "Farmer", "Gatherer", "Hunter", "Fisher", "Woodcutter", "Miner", "Blacksmith", "Tailor" } do
		if trades[id] then
			table.insert(parts, `{trades[id]} {if trades[id] == 1 then Colony.TRADES[id].title else Colony.TRADES[id].plural}`)
		end
	end
	state:SetAttribute("Trades", table.concat(parts, ", "))
	for _, h in households do
		if #h.members > 0 then
			if h.home then
				housed += #h.members
			else
				homeless += #h.members
			end
		end
	end
	state:SetAttribute("Population", adults + children)
	state:SetAttribute("Adults", adults)
	state:SetAttribute("Children", children)
	state:SetAttribute("Builders", builders)
	state:SetAttribute("Laborers", laborers)
	state:SetAttribute("BuilderTarget", builderTarget)
	state:SetAttribute("FirewoodTarget", firewoodTarget)
	state:SetAttribute("ToolTarget", toolTarget)
	state:SetAttribute("ClothingTarget", clothingTarget)
	state:SetAttribute("Homeless", homeless)
	state:SetAttribute("Housed", housed)
	publishTally()
end

local function monthlyNeed(): number
	local n = 0
	for _, v in villagers do
		n += if v.adult then Colony.FOOD_PER_ADULT_MONTH else Colony.FOOD_PER_CHILD_MONTH
	end
	return n
end

local function publishWarnings()
	local warnings = {}
	local saveState = state:GetAttribute("SaveState")
	if saveState == "Failed" then
		table.insert(warnings, "The settlement could not be saved. Trying again.")
	elseif saveState == "Off" then
		table.insert(warnings, "Not saving: Studio has no DataStore access")
	end
	if #villagers == 0 and state:GetAttribute("Phase") == "Ready" then
		table.insert(warnings, "Everyone is gone. Rejoin to start a new settlement.")
	end
	local need = monthlyNeed()
	local food = foodTotal()
	if food < need * 3 then
		table.insert(warnings, if food < need then "Food is almost gone" else "Food is running low")
	end
	local m = math.floor(month) % 12
	local houses = 0
	for _, b in buildings do
		if b.complete and b.def.kind == "House" and b.household then
			houses += 1
		end
	end
	if m >= 6 and (stock.Firewood or 0) < houses * Colony.FIREWOOD_PER_HOUSE_WINTER_MONTH * 3 then
		table.insert(warnings, "Not enough firewood for winter")
	end
	if m >= 6 and (state:GetAttribute("Homeless") :: number? or 0) > 0 then
		table.insert(warnings, "Families have no home before winter")
	end
	local noTool, noClothes = 0, 0
	for _, v in villagers do
		noTool += if v.adult and v.tool <= 0 then 1 else 0
		noClothes += if v.clothes <= 0 then 1 else 0
	end
	if noTool > 0 and not Tooling.best() then
		table.insert(warnings, `No tools left: {noTool} {if noTool == 1 then "person works" else "people work"} slowly`)
	end
	if noClothes > 0 and m >= 6 and (stock.Clothing or 0) < 1 then
		table.insert(warnings, `{noClothes} {if noClothes == 1 then "person has" else "people have"} no warm clothes`)
	end
	for _, h in households do
		if h.starving > 0 and #h.members > 0 then
			table.insert(warnings, "People are starving")
			break
		end
	end
	for _, h in households do
		if h.cold > 0 and #h.members > 0 then
			table.insert(warnings, "Homes are freezing")
			break
		end
	end
	state:SetAttribute("Warnings", table.concat(warnings, "\n"))
end

----------------------------------------------------------------------------------------------------
-- Geometry

local function heightM(x: number, z: number): number
	return WorldGen.heightAt(world, x, z)
end

local function waterDist(x: number, z: number): number
	return world.WaterDist[WorldGen.cellAt(world, x, z)]
end

-- Straight-line walk check: no water on the way.
local function reachableFrom(a: Vector3, b: Vector3): boolean
	local d = (b - a).Magnitude
	local steps = math.ceil(math.min(d, 2 * world.SizeM) / 2) -- never longer than the map, whatever was asked
	for i = 1, steps - 1 do
		local p = a:Lerp(b, i / steps)
		if waterDist(p.X, p.Z) < 0.5 then
			return false
		end
	end
	return true
end

local function corners(cx: number, cz: number, hw: number, hd: number, yaw: number): { Vector3 }
	local cf = CFrame.new(cx, 0, cz) * CFrame.Angles(0, yaw, 0)
	return {
		cf:PointToWorldSpace(Vector3.new(-hw, 0, -hd)),
		cf:PointToWorldSpace(Vector3.new(hw, 0, -hd)),
		cf:PointToWorldSpace(Vector3.new(hw, 0, hd)),
		cf:PointToWorldSpace(Vector3.new(-hw, 0, hd)),
	}
end

-- Separating-axis test for two footprints.
local function overlaps(a: { Vector3 }, b: { Vector3 }): boolean
	for _, poly in { a, b } do
		for i = 1, 4 do
			local p1, p2 = poly[i], poly[i % 4 + 1]
			local axis = Vector3.new(-(p2.Z - p1.Z), 0, p2.X - p1.X)
			local minA, maxA, minB, maxB = math.huge, -math.huge, math.huge, -math.huge
			for _, c in a do
				local d = c:Dot(axis)
				minA, maxA = math.min(minA, d), math.max(maxA, d)
			end
			for _, c in b do
				local d = c:Dot(axis)
				minB, maxB = math.min(minB, d), math.max(maxB, d)
			end
			if maxA < minB or maxB < minA then
				return false
			end
		end
	end
	return true
end

local function footprintOf(b: Building, pad: number): { Vector3 }
	return corners(b.x, b.z, b.w / 2 + pad, b.d / 2 + pad, b.yaw)
end

-- A point in a building's own frame (metres, front towards +Z) on the map, and back.
local function fromBuilding(b: Building, x: number, z: number): Vector3
	return (CFrame.new(b.x, 0, b.z) * CFrame.Angles(0, b.yaw, 0)):PointToWorldSpace(Vector3.new(x, 0, z))
end

local function toBuilding(b: Building, p: Vector3): Vector3
	return (CFrame.new(b.x, 0, b.z) * CFrame.Angles(0, b.yaw, 0)):PointToObjectSpace(Vector3.new(p.X, 0, p.Z))
end

-- The spot in front of a building's entrance.
local function accessPoint(b: Building): Vector3
	local l = b.layout
	if l then
		return fromBuilding(b, l.x, l.out)
	end
	return fromBuilding(b, 0, b.d / 2 + 1.2)
end

-- The spot just past the entrance.
local function insidePoint(b: Building): Vector3
	local l = b.layout :: Layout.Layout
	return fromBuilding(b, l.x, l.inside)
end

-- The building or build site whose walls are round `p`, if any.
local function buildingAt(p: Vector3): Building?
	for _, b in buildings do
		if b.layout and (b.x - p.X) ^ 2 + (b.z - p.Z) ^ 2 < b.w * b.w + b.d * b.d then
			local at = toBuilding(b, p)
			if math.abs(at.X) < b.w / 2 and math.abs(at.Z) < b.d / 2 then
				return b
			end
		end
	end
	return nil
end

-- Tells the route finder that a building's walls, and once it is finished the goods in its yard, are
-- in the way. nil takes it off the map again.
local function standInWay(b: Building, as: "Site" | "Building" | nil)
	local function mark(what: "Site" | "Building" | nil, by: number)
		local l = b.layout
		if not what or not l then
			return
		end
		Nav.box(b.x, b.z, b.w / 2, b.d / 2, b.yaw, by)
		if what == "Building" then
			for _, s in l.solids do
				local p = fromBuilding(b, s.x, s.z)
				Nav.box(p.X, p.Z, s.halfW, s.halfD, b.yaw, by)
			end
		end
	end
	mark(b.blocking, -1)
	b.blocking = as
	mark(as, 1)
end

-- The layout of each kind of building, read from its template the first time it is needed.
local layouts: { [string]: Layout.Layout } = {}
local function layoutOf(asset: string): Layout.Layout
	if not layouts[asset] then
		local def = Colony.Buildings[asset]
		layouts[asset] = Layout.of(templates:FindFirstChild(asset) :: Model, def.widthM, def.depthM)
	end
	return layouts[asset]
end

-- The corners of the ground a building needs: walls, yard goods and room in front of the entrance.
local function yardCorners(l: Layout.Layout, x: number, z: number, yaw: number): { Vector3 }
	local c = (CFrame.new(x, 0, z) * CFrame.Angles(0, yaw, 0)):PointToWorldSpace(Vector3.new(l.yard.x, 0, l.yard.z))
	return corners(c.X, c.Z, l.yard.halfW, l.yard.halfD, yaw)
end

-- Clears trees and forage from that ground. False if a rock deposit is in the way.
local function clearYard(l: Layout.Layout, x: number, z: number, yaw: number): boolean
	local c = (CFrame.new(x, 0, z) * CFrame.Angles(0, yaw, 0)):PointToWorldSpace(Vector3.new(l.yard.x, 0, l.yard.z))
	return Nodes.clearFootprint(c.X, c.Z, l.yard.halfW, l.yard.halfD, yaw)
end

local function nearestStorage(from: Vector3): Building?
	local best, bestD = nil, math.huge
	for _, b in buildings do
		if b.complete and b.def.kind == "Storage" then
			local d = (accessPoint(b) - from).Magnitude
			if d < bestD then
				best, bestD = b, d
			end
		end
	end
	return best
end

----------------------------------------------------------------------------------------------------
-- Buildings

local function ghostModel(asset: string, cf: CFrame): Model
	local template = templates:FindFirstChild(asset) :: Model
	local model = template:Clone()
	model:PivotTo(cf * template:GetPivot()) -- templates are built with their ground centre at the origin
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Transparency = if p.Name == "CollisionHull" then 1 else math.max(p.Transparency, 0.72)
			p.CastShadow = false
		end
	end
	return model
end

local function tagBuilding(b: Building)
	local model = b.model :: Model
	model:SetAttribute("Kind", if b.complete then "Building" else "Site")
	model:SetAttribute("BuildingId", b.id)
	model:SetAttribute("Title", b.def.name)
	model:SetAttribute("Category", b.def.kind)
	model:SetAttribute("Foot", string.format("%.2f,%.2f,%.2f,%.2f,%.4f", b.x, b.z, b.w / 2, b.d / 2, b.yaw)) -- for the road preview
	model.Name = `{b.asset}_{b.id}`
end

local function publishSite(b: Building)
	local model = b.model
	if not model then
		return
	end
	local missing = {}
	for res, n in b.def.cost do
		local have = b.delivered[res] or 0
		if have < n then
			table.insert(missing, `{res} {have}/{n}`)
		end
	end
	model:SetAttribute("Progress", math.clamp(b.progress / b.def.work, 0, 1))
	model:SetAttribute("Status", if #missing > 0 then "Materials: " .. table.concat(missing, ", ") else "Under construction")
end

local function publishHome(b: Building)
	local model = b.model
	if not model or b.def.kind ~= "House" then
		return
	end
	local h = b.household
	model:SetAttribute("Beds", b.def.residents or 5)
	model:SetAttribute("Hungry", h ~= nil and h.starving > 0)
	model:SetAttribute("Cold", h ~= nil and h.cold > 0)
	if h then
		local names = {}
		for _, v in h.members do
			table.insert(names, v.name)
			v.model:SetAttribute("HomeId", b.id) -- the client lists a home's people by this
		end
		model:SetAttribute("Status", `The {h.surname} family`)
		model:SetAttribute("Residents", table.concat(names, ", "))
		model:SetAttribute("Pantry", math.floor(h.pantry))
		model:SetAttribute("HomeFirewood", math.floor(h.firewood))
	else
		model:SetAttribute("Status", "Empty")
		model:SetAttribute("Residents", "")
	end
end

-- Most workers a workplace takes. A crop field's depends on its size.
local function maxWorkers(b: Building): number
	if b.spent then
		return 0
	end
	if b.def.kind == "Field" then
		return Colony.fieldFarmers(b.w, b.d)
	end
	return b.def.workers or 1
end

local function isWorkplace(b: Building): boolean
	return b.def.kind == "Work" or b.def.kind == "Field"
end

-- Mining huts. Each works one deposit: first the rock itself, then what lies below it (Colony.MINE).
local Mining = {}

-- What is left in the rock, and below ground.
function Mining.left(b: Building): (number, number)
	local node = Nodes.deposit(b.deposit or 0)
	return if node and node.model then node.cycles * Colony.NODES[node.kind].yield else 0, b.reserve or 0
end

-- The deposit a hut standing here would work, or what is wrong with the spot.
function Mining.depositFor(def: Colony.BuildingDef, x: number, z: number, yaw: number): (Nodes.Node?, string?)
	local walls = { x = 0, z = 0, halfW = def.widthM / 2, halfD = def.depthM / 2 }
	local best: Nodes.Node?, bestD, taken = nil, Colony.MINE.reachM + 0.01, false
	for _, node in Nodes.deposits(def.mines) do
		local d = MineSite.gap(x, z, yaw, walls, node.x, node.z)
		if d < bestD then
			local free = true
			for _, b in buildings do
				free = free and b.deposit ~= node.index
			end
			if free then
				best, bestD = node, d
			else
				taken = true
			end
		end
	end
	if best then
		return best, nil
	end
	return nil, if taken then "Another mining hut already works this deposit." else `This must stand right beside {if def.mines == "Iron" then "an iron" else "a stone"} deposit.`
end

function Mining.publish(b: Building)
	local model = b.model :: Model
	local kind = (b.def.mines :: string):lower()
	local rock, under = Mining.left(b)
	local text = `{math.floor(b.produced)} {kind} mined. `
	if b.spent then
		text ..= "Worked out: nothing is left here."
	else
		text = `{b.staff} of {maxWorkers(b)} miners. {text}Left: {if rock > 0 then `{rock} in the rock and {under}` else tostring(under)} below ground.`
		if b.staff == 0 and b.wanted > 0 then
			text ..= " No one is free to work here."
		end
	end
	model:SetAttribute("WorkedOut", b.spent == true)
	model:SetAttribute("Status", text)
end

-- Marks a deposit as spoken for while its hut is built (or not, once the site is cancelled), so the
-- build preview offers it no more.
function Mining.claim(b: Building, on: boolean)
	local node = Nodes.deposit(b.deposit or 0)
	if node and node.model then
		node.model:SetAttribute("Claimed", if on then true else nil)
	end
end

-- A finished hut takes over its deposit.
function Mining.open(b: Building)
	local node = Nodes.deposit(b.deposit or 0)
	if node then
		Nodes.giveToMine(node)
	end
end

local function publishWork(b: Building)
	local model = b.model
	if not model or not isWorkplace(b) or not b.complete then
		return
	end
	local trade = Colony.TRADES[b.def.trade :: string]
	model:SetAttribute("Trade", b.def.trade)
	model:SetAttribute("Workers", b.staff)
	model:SetAttribute("WorkersWanted", b.wanted)
	model:SetAttribute("WorkersMax", maxWorkers(b))
	model:SetAttribute("RadiusM", b.def.radiusM)
	local field = b.field
	if field then
		local bare, tilled, growing, ripe = Fields.counts(field, month)
		local crop = Colony.CROPS[field.crop]
		local left = Nodes.remaining(field.clearing)
		model:SetAttribute("Crop", field.crop)
		model:SetAttribute("ClearingLeft", left)
		model:SetAttribute("SizeText", `{b.w} x {b.d} m, {#field.plots} plots`)
		if left > 0 then
			model:SetAttribute("Status", `{b.staff} of {maxWorkers(b)} farmers. Needs clearing: {left} {if left == 1 then "tree or bush" else "trees and bushes"} still to cut. Farming starts once the land is clear.`)
		elseif month % 12 >= Colony.FIELD.frostMonth then
			model:SetAttribute("Status", `{b.staff} of {maxWorkers(b)} farmers. Resting until spring. {math.floor(b.produced)} food harvested.`)
		elseif not unlocked[field.crop] then
			model:SetAttribute("Status", `{b.staff} of {maxWorkers(b)} farmers. No {crop.name:lower()} seed: pick a crop you have seed for.`)
		else
			model:SetAttribute("Status", `{b.staff} of {maxWorkers(b)} farmers. Growing {crop.name:lower()}. {math.floor(b.produced)} food harvested.`)
		end
		model:SetAttribute("Plots", `{growing} growing, {ripe} ripe, {tilled} tilled, {bare} still to till`)
		return
	end
	if b.def.mines then
		Mining.publish(b)
		return
	end
	local recipe = Tooling.recipe(b)
	if b.def.trade == "Blacksmith" then
		model:SetAttribute("ToolKind", b.tool or Colony.DEFAULT_TOOL)
	end
	local what = if recipe then recipe.made elseif b.def.trade == "Hunter" then "food and leather brought in" else "food brought in"
	local trouble = ""
	if b.staff == 0 and b.wanted > 0 then
		trouble = " No one is free to work here: lower the workers somewhere else, or wait for children to grow up."
	end
	model:SetAttribute("Status", `{b.staff} of {maxWorkers(b)} {trade.plural:lower()}. {math.floor(b.produced)} {what}.{trouble}`)
end

local function moveIn(b: Building)
	if b.def.kind ~= "House" or b.household then
		return
	end
	for _, h in households do
		if not h.home and #h.members > 0 then
			h.home = b
			b.household = h
			notice(`The {h.surname} family moved into a {b.def.name}.`)
			break
		end
	end
	publishHome(b)
end

-- `restoring`: the building comes from a save, so its forage and its workers are already decided.
local function finish(b: Building, restoring: boolean?)
	b.complete = true
	local old = b.model
	local model = factory.build(b.asset, CFrame.new(b.x * M, b.y * M, b.z * M) * CFrame.Angles(0, b.yaw, 0), b.id * 31)
	b.model = model
	standInWay(b, "Building")
	tagBuilding(b)
	model.Parent = buildingsFolder
	if old then
		old:Destroy()
	end
	if restoring then
		publishHome(b)
	else
		houseFamilies()
	end
	publishPeople()
	if b.def.kind == "Storage" then
		model:SetAttribute("Status", "Labourers drop goods here")
	elseif b.def.kind == "Work" then
		b.wanted = b.def.workers or 1
		Mining.open(b)
		if b.def.trade == "Gatherer" and not restoring then
			Nodes.seedForage(b.x, b.z, b.def.radiusM or 30, Colony.GATHERER_FORAGE, b.id * 17)
		end
		assignRoles()
		publishWork(b)
		if b.staff == 0 and not restoring then
			notice(`No one is free to work at the {b.def.name}. Lower the workers somewhere else, or wait for children to grow up.`)
		end
	end
end

local function addBuilding(asset: string, x: number, z: number, yaw: number, complete: boolean, savedId: number?): Building
	local def = Colony.Buildings[asset]
	local y = math.huge
	for _, c in corners(x, z, def.widthM / 2, def.depthM / 2, yaw) do
		y = math.min(y, heightM(c.X, c.Z))
	end
	y = math.min(y, heightM(x, z))
	if def.pierM then -- it stands by its land end, not by the river bed
		local _, base = Waterside.check(heightM, def, x, z, yaw)
		y = base
	end
	local b: Building = {
		id = savedId or uid(),
		asset = asset,
		def = def,
		x = x,
		z = z,
		yaw = yaw,
		y = y,
		w = def.widthM,
		d = def.depthM,
		model = nil,
		complete = false,
		progress = 0,
		delivered = {},
		inTransit = {},
		household = nil,
		wanted = 0,
		staff = 0,
		produced = 0,
		layout = layoutOf(asset),
		blocking = nil,
		field = nil,
	}
	table.insert(buildings, b)
	if complete then
		finish(b, savedId ~= nil)
	else
		standInWay(b, "Site")
		b.model = ghostModel(asset, CFrame.new(x * M, y * M, z * M) * CFrame.Angles(0, yaw, 0))
		tagBuilding(b)
		publishSite(b);
		(b.model :: Model).Parent = buildingsFolder
	end
	return b
end

-- Checks a spot for a building and clears its trees and forage. Returns an error message when the
-- building can't stand there. Yards may overlap, but no building stands in another's yard, so
-- entrances stay open.
local function claimGround(asset: string, x: number, z: number, yaw: number): string?
	local def = Colony.Buildings[asset]
	local layout = layoutOf(asset)
	local half = world.SizeM / 2 - 8
	if math.abs(x) > half or math.abs(z) > half then
		return "Too close to the edge of the map."
	end
	local hw, hd = def.widthM / 2, def.depthM / 2
	if def.pierM then
		local err = Waterside.check(heightM, def, x, z, yaw)
		if err then
			return err
		end
	else
		local pts = corners(x, z, hw, hd, yaw)
		table.insert(pts, Vector3.new(x, 0, z))
		local lo, hi = math.huge, -math.huge
		for _, c in pts do
			if waterDist(c.X, c.Z) < 1.5 then
				return "Can't build on or beside water."
			end
			local h = heightM(c.X, c.Z)
			lo, hi = math.min(lo, h), math.max(hi, h)
		end
		if hi - lo > 2.2 then
			return "The ground is too steep here."
		end
	end
	local onRoad = Roads.inBox(x, z, hw + 0.1, hd + 0.1, yaw)
	for _, s in layout.solids do
		local p = (CFrame.new(x, 0, z) * CFrame.Angles(0, yaw, 0)):PointToWorldSpace(Vector3.new(s.x, 0, s.z))
		onRoad = onRoad or Roads.inBox(p.X, p.Z, s.halfW, s.halfD, yaw)
	end
	if onRoad then
		return "A road runs here. Build beside it, or remove the road first."
	end
	local mine = corners(x, z, hw + 0.4, hd + 0.4, yaw)
	local yard = yardCorners(layout, x, z, yaw)
	for _, b in buildings do
		if overlaps(mine, footprintOf(b, 0.4)) then
			return "Something is already built here."
		elseif b.layout then
			if overlaps(yard, footprintOf(b, 0.2)) then
				return `Too close to the {b.def.name}. Leave room for the entrance and yard, or turn the building.`
			elseif overlaps(mine, yardCorners(b.layout, b.x, b.z, b.yaw)) then
				return `That would stand in the yard or doorway of the {b.def.name}.`
			end
		end
	end
	if not clearYard(layout, x, z, yaw) then
		return "A rock deposit is in the way."
	end
	return nil
end

-- Validates and places a build site. Returns an error message on failure.
-- Can someone carrying goods from a store walk straight to `p`? Villagers other than hunters stay dry.
local function fromStorage(p: Vector3): boolean
	for _, b in buildings do
		if b.complete and b.def.kind == "Storage" and reachableFrom(accessPoint(b), p) then
			return true
		end
	end
	return false
end

-- Is there room for one more under Colony.LIMITS? `what` is a key of it. Returns what to tell the player if not.
local function overLimit(what: string): string?
	if #buildings >= Colony.LIMITS.buildings then
		return "The settlement has as many buildings as it can hold."
	end
	local count = 0
	for _, b in buildings do
		count += if (what == "fields" and b.field) or (what == "sites" and not b.complete) then 1 else 0
	end
	if count >= Colony.LIMITS[what] then
		return if what == "sites" then "Too many build sites are waiting. Let the builders finish some first." else "The settlement has as many crop fields as it can hold."
	end
	return nil
end

-- Is a point an order names on the map or just off it? The first check on every position a client
-- sends: the ones after it walk the ground between that point and storage.
local function nearMap(...: number): boolean
	for i = 1, select("#", ...) do
		if math.abs((select(i, ...))) > world.SizeM then
			return false
		end
	end
	return true
end

local function placeSite(asset: string, x: number, z: number, yaw: number): string?
	local def = Colony.Buildings[asset]
	if not def or not def.buildable or def.kind == "Field" then
		return "That can't be built."
	end
	if not nearMap(x, z) then
		return "Too close to the edge of the map."
	end
	local full = overLimit("sites")
	if full then
		return full
	end
	yaw %= 2 * math.pi
	local door = Vector3.new(x, 0, z)
	if def.pierM then -- its middle may be over the water's edge, so ask for the ground at the door
		door += Vector3.new(math.sin(yaw), 0, math.cos(yaw)) * layoutOf(asset).out
	end
	if not fromStorage(door) then
		return "Water lies between here and storage, so villagers can't bring materials."
	end
	local node: Nodes.Node?, err: string? = nil, nil
	if def.mines then
		node, err = Mining.depositFor(def, x, z, yaw)
	end
	err = err or claimGround(asset, x, z, yaw)
	if not err then
		local b = addBuilding(asset, x, z, yaw, false)
		if node then
			b.deposit, b.reserve = node.index, Colony.MINE[node.kind].under
			Mining.claim(b, true)
		end
	end
	return err
end

-- Puts a crop field on the map. `clearing` lists the trees and forage in its way.
local function addField(cx: number, cz: number, w: number, d: number, clearing: { Nodes.Node }, savedId: number?): Building
	local b: Building = {
		id = savedId or uid(),
		asset = "CropField",
		def = Colony.Buildings.CropField,
		x = cx,
		z = cz,
		yaw = 0,
		y = heightM(cx, cz),
		w = w,
		d = d,
		model = nil,
		complete = true,
		progress = 0,
		delivered = {},
		inTransit = {},
		household = nil,
		wanted = 0,
		staff = 0,
		produced = 0,
		layout = nil,
		blocking = nil,
		field = nil,
	}
	local field = Fields.create(b.id, cx, cz, w, d, heightM)
	for _, crop in Colony.CROP_ORDER do -- start with the first crop the settlement has seed for
		if unlocked[crop] then
			field.crop = crop
			break
		end
	end
	-- Trees and bushes in the way are marked for cutting; the logs go to storage as usual.
	field.clearing = clearing
	Nodes.queueClearing(clearing)
	b.field = field
	b.model = field.model
	tagBuilding(b)
	field.model.Parent = buildingsFolder
	table.insert(buildings, b)
	return b
end

-- Lays out a crop field over a dragged box (metres). Fields need no materials or builders: farmers
-- till them plot by plot. Returns an error message on failure.
local function placeField(ax: number, az: number, bx: number, bz: number, player: Player?): string?
	if not nearMap(ax, az, bx, bz) then
		return "Too close to the edge of the map."
	end
	local full = overLimit("fields")
	if full then
		return full
	end
	local cx, cz, w, d = Colony.fieldRect(ax, az, bx, bz)
	local half = world.SizeM / 2 - 8
	if math.abs(cx) + w / 2 > half or math.abs(cz) + d / 2 > half then
		return "Too close to the edge of the map."
	end
	if not fromStorage(Vector3.new(cx, 0, cz)) then
		return "Water lies between here and storage, so farmers can't bring the harvest in."
	end
	local lo, hi = math.huge, -math.huge
	local step = Colony.FIELD.plotM
	for px = cx - w / 2 + step / 2, cx + w / 2, step do
		for pz = cz - d / 2 + step / 2, cz + d / 2, step do
			if waterDist(px, pz) < 1.2 then
				return "A field can't reach into water."
			end
			local h = heightM(px, pz)
			lo, hi = math.min(lo, h), math.max(hi, h)
		end
	end
	if hi - lo > 4 then
		return "The ground is too steep for a field here."
	end
	local mine = corners(cx, cz, w / 2 + 0.2, d / 2 + 0.2, 0)
	for _, b in buildings do
		if overlaps(mine, footprintOf(b, 0.2)) then
			return "Something is already built here."
		end
	end
	if Roads.inBox(cx, cz, w / 2, d / 2, 0) then
		return "A road runs here. Lay the field beside it, or remove the road first."
	end
	local clearing = Nodes.inBox(cx, cz, w / 2, d / 2)
	if not clearing then
		return "A rock deposit is in the way."
	end
	local b = addField(cx, cz, w, d, clearing)
	if #clearing > 0 then
		notice(`This field needs clearing first: {#clearing} {if #clearing == 1 then "tree or bush is" else "trees and bushes are"} marked for cutting.`, player)
	end
	b.wanted = maxWorkers(b)
	assignRoles()
	publishWork(b)
	return nil
end

-- Takes a crop field away. Its plots and clearing orders are cancelled and its farmers go back to
-- being labourers. Crops already harvested, or on their way to storage, still arrive.
local function removeField(b: Building)
	local field = b.field :: Fields.Field
	Nodes.cancelClearing(field.clearing)
	Fields.remove(field)
	b.model = nil
	local i = table.find(buildings, b)
	if i then
		table.remove(buildings, i)
	end
	assignRoles()
end

----------------------------------------------------------------------------------------------------
-- Villagers

local function setTask(v: Villager, text: string)
	v.model:SetAttribute("Task", text)
end

local function setCarry(v: Villager, res: string?)
	v.model:SetAttribute("Carry", res)
end

local function publishGear(v: Villager)
	v.model:SetAttribute("ToolMonths", math.ceil(v.tool))
	v.model:SetAttribute("ToolKind", v.toolKind)
	v.model:SetAttribute("ClothesMonths", math.ceil(v.clothes))
end

local function publishLife(v: Villager)
	local years = Colony.ageYears(v.ageMonths)
	local spouse = v.spouse
	v.model:SetAttribute("Age", years)
	v.model:SetAttribute("Elder", years >= Colony.LIFE.elder)
	v.model:SetAttribute("Spouse", if spouse then spouse.name else nil)
end

local function publishName(v: Villager)
	local full = `{v.name} {v.household.surname}`
	v.model.Name = full
	v.model:SetAttribute("VillagerName", full)
end

local function deadCheck(v: Villager): () -> boolean
	return function()
		return not v.alive
	end
end

type WalkOptions = {
	pace: number?, -- metres per second
	face: number?, -- the way to face on arrival (yaw)
	into: Vector3?, -- one more step at the end, straight through an entrance
	atMost: number?, -- stop after this many metres of the way
}

-- Walks to `p` round whatever is in the way. Only hunters choose to cross water. Someone indoors leaves by the entrance first.
local function goTo(v: Villager, p: Vector3, options: WalkOptions?)
	local o: WalkOptions = options or {}
	local from = v.mover:position()
	local points: { Vector3 } = {}
	local b = buildingAt(from)
	local l = b and b.complete and b.layout
	if b and l then
		local at = toBuilding(b, from)
		local spare = math.max(0, l.width / 2 - 0.35)
		local lane = math.clamp(at.X, l.x - spare, l.x + spare)
		if math.abs(at.X - lane) > 0.05 then -- line up with the door
			table.insert(points, fromBuilding(b, lane, math.min(at.Z, l.inside)))
		end
		from = fromBuilding(b, lane, l.out)
		table.insert(points, from)
	end
	-- By road where that is quicker. Everyone keeps to the right, some nearer the middle than others.
	local way = Roads.way(from, p, -(0.3 + v.id % 4 * 0.12)) or {}
	table.insert(way, p)
	for _, stop in way do
		for _, q in Nav.route(from, stop, v.role == "Hunter") do
			table.insert(points, q)
		end
		from = stop
	end
	if o.into then
		table.insert(points, o.into)
	end
	local left = o.atMost
	if left then
		local at = v.mover:position()
		for i, q in points do
			local step = (Vector3.new(q.X, 0, q.Z) - at).Magnitude
			if step >= left then
				points[i] = at:Lerp(Vector3.new(q.X, 0, q.Z), left / step)
				points = table.move(points, 1, i, 1, {})
				break
			end
			left -= step
			at = Vector3.new(q.X, 0, q.Z)
		end
	end
	v.mover:follow(points, o.pace or WALK, o.face)
end

-- Walks in through a building's entrance, and pauses there to pick up or put down.
local function goInside(v: Villager, b: Building)
	local l = b.layout :: Layout.Layout
	if buildingAt(v.mover:position()) ~= b then
		local lane = l.x + (math.random() - 0.5) * math.max(0, l.width - 0.7)
		goTo(v, fromBuilding(b, lane, l.out), { into = fromBuilding(b, lane, l.inside) })
	end
	Sim.wait(0.5, deadCheck(v))
end

-- 0 for the first worker of a workplace, 1 for the second and so on, so they don't stand in one spot.
local function placeAmong(v: Villager, b: Building): number
	local n = 0
	for _, other in villagers do
		if other.workplace == b and other.id < v.id then
			n += 1
		end
	end
	return n
end

-- Walks to a free spot along the walls of a build site and faces it. Spots where its goods will stand
-- once it is finished are left out.
local function goToSite(v: Villager, b: Building)
	local spot, face = accessPoint(b), b.yaw + math.pi
	for _ = 1, 8 do
		local side = math.random(0, 3) -- front, right, back, left
		local along, out = b.w, b.d
		if side % 2 == 1 then
			along, out = b.d, b.w
		end
		local a = side * math.pi / 2
		local x, z = (math.random() - 0.5) * along, out / 2 + 0.8
		local bx, bz = x * math.cos(a) + z * math.sin(a), -x * math.sin(a) + z * math.cos(a)
		local p = fromBuilding(b, bx, bz)
		local clear = true
		for _, s in (b.layout :: Layout.Layout).solids do
			clear = clear and (math.abs(bx - s.x) > s.halfW + 0.35 or math.abs(bz - s.z) > s.halfD + 0.35)
		end
		if clear and Nav.free(p.X, p.Z) and waterDist(p.X, p.Z) > 0.5 then
			spot, face = p, b.yaw + a + math.pi
			break
		end
	end
	goTo(v, spot, { face = face })
end

-- Where to stand `r` metres from something at (x, z) to work on it, as near as can be to the side
-- `from` is on, and the way to face.
local function standBy(x: number, z: number, r: number, from: Vector3): (Vector3, number)
	local toward = math.atan2(from.X - x, from.Z - z)
	for k = 0, 11 do
		local a = toward + (if k % 2 == 0 then k / 2 else -(k + 1) / 2) * math.pi / 6
		local p = Vector3.new(x + math.sin(a) * r, 0, z + math.cos(a) * r)
		if Nav.free(p.X, p.Z) then
			return p, a + math.pi
		end
	end
	return Vector3.new(x + math.sin(toward) * r, 0, z + math.cos(toward) * r), toward + math.pi
end

local STAND_M = { Tree = 1.1, Stone = 2.1, Iron = 2.1, Berries = 1.4, Mushrooms = 0.9 }

-- Works on the spot. Having no tool or a poor one, or no warm clothes in winter, makes it take longer.
local function work(v: Villager, seconds: number): boolean
	seconds *= if v.tool <= 0 then Colony.GEAR.noToolWork else Colony.TOOLS[v.toolKind].workTime
	if v.clothes <= 0 and Colony.season(month) == "Winter" then
		seconds *= Colony.GEAR.noClothesWork
	end
	v.model:SetAttribute("Working", true)
	local ok = Sim.wait(seconds, deadCheck(v))
	if v.alive then
		v.model:SetAttribute("Working", false)
	end
	return ok
end

local function here(v: Villager): Vector3
	return v.mover:position()
end

-- Carries `amount` of `res` from the nearest store to `dest`, a building or a spot on the map. Stock is taken when picked up.
local function fetch(v: Villager, res: string, amount: number, dest: Building | Vector3, label: string): boolean
	local store = nearestStorage(here(v))
	if not store then
		return false
	end
	setTask(v, `Fetching {res} {label}`)
	goInside(v, store)
	if not v.alive then
		return false
	end
	setCarry(v, res)
	setTask(v, `Carrying {res} {label}`)
	if typeof(dest) == "Vector3" then
		goTo(v, dest)
	elseif dest.complete then
		goInside(v, dest)
	else
		goToSite(v, dest)
	end
	setCarry(v, nil)
	return v.alive
end

-- Fetches a new tool or new clothes from storage when the old ones are about to wear out.
local function tryEquip(v: Villager): boolean
	local kind = Tooling.best()
	local res = if v.adult and v.tool <= 1 and kind then "Tools" elseif v.clothes <= 1 and (stock.Clothing or 0) >= 1 then "Clothing" else nil
	local store = if res then nearestStorage(here(v)) else nil
	if not res or not store or not reachableFrom(here(v), accessPoint(store)) then
		return false
	end
	setTask(v, if res == "Tools" then "Fetching a new tool" else "Fetching new clothes")
	goInside(v, store)
	kind = Tooling.best() -- someone may have taken the last of that kind meanwhile
	if v.alive and res == "Tools" and kind then
		local def = Colony.TOOLS[kind]
		setStock(def.recipe.output, -1)
		v.tool, v.toolKind = def.months, kind
		publishGear(v)
	elseif v.alive and res ~= "Tools" and (stock[res] or 0) >= 1 then
		setStock(res, -1)
		v.clothes = Colony.GEAR.clothingMonths
		publishGear(v)
	end
	return true
end

local function tryHouseholdHaul(v: Villager): boolean
	local h = v.household
	local home = h.home
	if not home or h.hauling then
		return false
	end
	local winterSoon = (math.floor(month) % 12) >= 6
	local res, room
	if h.pantry < 10 and foodTotal() > 0 then
		res, room = "Food", Colony.HOME_PANTRY - h.pantry
	elseif winterSoon and h.firewood < 4 and (stock.Firewood or 0) > 0 then
		res, room = "Firewood", Colony.HOME_FIREWOOD - h.firewood
	else
		return false
	end
	local amount = math.min(Colony.CARRY * 2, room, if res == "Food" then foodTotal() else stock[res] or 0)
	if amount <= 0 or not reachableFrom(here(v), accessPoint(home)) then
		return false
	end
	h.hauling = true
	if res == "Food" then
		local _, shares = takeFood(amount)
		v.load = shares
	else
		setStock(res, -amount)
		v.load = { [res] = amount }
	end
	local ok = fetch(v, res, amount, home, "home")
	v.load = nil
	h.hauling = false
	if ok then
		local family = if #h.members > 0 then h else v.household -- the whole family may have moved on the way
		if res == "Food" then
			family.pantry += amount
		else
			family.firewood += amount
		end
		publishHome(home)
	end
	return true
end

local function siteNeeds(b: Building): (string?, number)
	for res, n in b.def.cost do
		local short = n - (b.delivered[res] or 0) - (b.inTransit[res] or 0)
		if short > 0 and (stock[res] or 0) > 0 then
			return res, math.min(short, Colony.CARRY, stock[res])
		end
	end
	return nil, 0
end

local function siteSupplied(b: Building): boolean
	for res, n in b.def.cost do
		if (b.delivered[res] or 0) < n then
			return false
		end
	end
	return true
end

local function openSites(v: Villager): { Building }
	local list = {}
	for _, b in buildings do
		if not b.complete and b.model and reachableFrom(here(v), accessPoint(b)) then
			table.insert(list, b)
		end
	end
	return list
end

-- Hauls materials to the oldest site that still needs some.
local function tryHaulToSite(v: Villager): boolean
	for _, b in openSites(v) do
		local res, amount = siteNeeds(b)
		if res then
			setStock(res, -amount)
			b.inTransit[res] = (b.inTransit[res] or 0) + amount
			v.transit = { site = b, res = res, amount = amount }
			v.load = { [res] = amount }
			local ok = fetch(v, res, amount, b, "to the build site")
			v.transit = nil
			v.load = nil
			b.inTransit[res] -= amount
			if ok and not b.complete and not b.cancelled then
				b.delivered[res] = (b.delivered[res] or 0) + amount
			else
				setStock(res, amount) -- dropped on death, or the site is gone: back to stock so nothing is lost
			end
			publishSite(b)
			return true
		end
	end
	return false
end

local function tryBuild(v: Villager): boolean
	for _, b in openSites(v) do
		if siteSupplied(b) then
			setTask(v, `Building a {b.def.name}`)
			goToSite(v, b)
			while v.alive and not b.complete and not b.cancelled and b.progress < b.def.work do
				if not work(v, 5) then
					return true
				end
				b.progress += 5
				publishSite(b)
			end
			if not b.complete and not b.cancelled and b.progress >= b.def.work then
				finish(b)
				Metrics.step(Metrics.STEP.Built, `Building - {b.def.name}`)
				Metrics.event("BuildingFinished", 1, `Building - {b.def.name}`)
				notice(`A {b.def.name} is finished.`)
			end
			return true
		end
	end
	return tryHaulToSite(v)
end

-- Demolition: the player asks for a finished building to come down, and builders and labourers
-- (people with no trade) take it apart. It takes half as long as building it did, and half its
-- materials go back to storage. A family living there moves to another empty house if there is one.
local Demolition = {}
Demolition.SHARE = 0.5

function Demolition.publish(b: Building)
	local model = b.model
	if model then
		model:SetAttribute("Demolish", if b.demolish then math.clamp(b.demolish / (b.def.work * Demolition.SHARE), 0, 1) else nil)
	end
end

-- Takes the building away for good and gives back what it is owed.
function Demolition.finish(b: Building)
	local i = table.find(buildings, b)
	if not i then
		return
	end
	table.remove(buildings, i)
	b.cancelled = true -- anyone still working or fetching for it lets go
	standInWay(b, nil)
	if b.model then
		b.model:Destroy()
	end
	b.model = nil
	if b.def.mines then
		Mining.claim(b, false)
	end
	for res, n in b.def.cost do
		setStock(res, math.floor(n * Demolition.SHARE))
	end
	local h = b.household
	if h then
		setStock("Food", math.floor(h.pantry))
		setStock("Firewood", math.floor(h.firewood))
		h.pantry, h.firewood, h.home = 0, 0, nil
		b.household = nil
		for _, v in h.members do
			v.model:SetAttribute("HomeId", nil)
		end
	end
	assignRoles()
	houseFamilies()
	publishPeople()
	notice(`The {b.def.name} has been taken down. Half its materials went back to storage.`)
end

-- A builder or labourer takes apart the oldest building marked for it that they can reach.
function Demolition.work(v: Villager): boolean
	for _, b in buildings do
		if b.demolish and b.complete and b.model and reachableFrom(here(v), accessPoint(b)) then
			setTask(v, `Taking down a {b.def.name}`)
			goToSite(v, b)
			local target = b.def.work * Demolition.SHARE
			while v.alive and b.demolish and not b.cancelled and (b.demolish :: number) < target do
				if not work(v, 5) then
					return true
				end
				if b.demolish then
					b.demolish += 5
					Demolition.publish(b)
				end
			end
			if b.demolish and not b.cancelled and (b.demolish :: number) >= target then
				Demolition.finish(b)
			end
			return true
		end
	end
	return false
end

-- The player's order, or calling it off. The last store can't come down: goods need somewhere to go.
function Demolition.order(b: Building, player: Player?)
	if not b.complete or b.field or not b.model then
		return
	end
	if b.demolish then
		b.demolish = nil
		Demolition.publish(b)
		notice(`The {b.def.name} will stay standing.`, player)
		return
	end
	if b.def.kind == "Storage" then
		local others = 0
		for _, s in buildings do
			if s ~= b and s.complete and s.def.kind == "Storage" and not s.demolish then
				others += 1
			end
		end
		if others == 0 then
			notice("This is your last store. Build another before taking this one down.", player)
			return
		end
	end
	b.demolish = 0
	Demolition.publish(b)
	notice(`Builders and labourers will take down the {b.def.name}.`, player)
end

-- Roads: laying them out, bringing their materials and paving them. Roads.luau keeps the roads
-- themselves. One table, because a Luau file can only have so many locals.
local RoadWork = {}

-- Checks a road the player drew and lays it out for the builders. Returns an error message on failure.
function RoadWork.place(kind: string, line: RoadPath.Line): string?
	local def = Colony.ROADS[kind]
	if not def then
		return "That can't be built."
	end
	if def.needs then
		return `{def.name}s arrive with the {def.needs} in the spring update.`
	end
	if not nearMap(line.ax, line.az, line.bx, line.bz, line.cx or 0, line.cz or 0) then
		return "Too close to the edge of the map."
	end
	line = RoadPath.read(RoadPath.write(line)) -- rounded as a save rounds it, so it loads with the same stretches and cost
	local points, length = RoadPath.points(line)
	if #Roads.list >= Colony.LIMITS.roads or Roads.metres() + length > Colony.LIMITS.roadMetres then
		return "The settlement has as many roads as it can look after."
	end
	local edge = world.SizeM / 2 - 6
	for _, p in points do
		if math.abs(p.X) > edge or math.abs(p.Z) > edge then
			return "Too close to the edge of the map."
		end
	end
	local err = RoadPath.check(heightM, points, length, def.widthM)
	if err then
		return err
	end
	for _, b in buildings do
		if RoadPath.hitsBox(points, def.widthM, b.x, b.z, b.w / 2, b.d / 2, b.yaw) then
			return `The {b.def.name} is in the way.`
		end
		for _, s in if b.layout then b.layout.solids else {} do
			local p = fromBuilding(b, s.x, s.z)
			if RoadPath.hitsBox(points, def.widthM, p.X, p.Z, s.halfW, s.halfD, b.yaw) then
				return `The goods beside the {b.def.name} are in the way.`
			end
		end
	end
	-- A better road may go over an older one, but the same road twice is a waste.
	local covered = 0
	for i = 2, #points do
		local p = (points[i - 1] + points[i]) / 2
		for _, other in Roads.list do
			if other.def.speed >= def.speed then
				local _, off = RoadPath.nearest(other.points, p.X, p.Z)
				if off < 0.8 then
					covered += 1
					break
				end
			end
		end
	end
	if covered > (#points - 1) * 0.7 then
		return "There is already a road here as good as that."
	end
	if not fromStorage(points[1]) and not fromStorage(points[#points]) then
		return "Water lies between here and storage, so villagers can't bring materials."
	end
	if not Nodes.clearPath(points, def.widthM / 2) then
		return "A rock deposit is in the way."
	end
	Roads.add(uid(), kind, line)
	return nil
end

-- Takes a road away. One still being laid gives back everything brought to it, a finished one half.
function RoadWork.remove(road: Roads.Road): string
	local back = {}
	for res, n in if road.complete then road.cost else road.delivered do
		n = if road.complete then n // 2 else n
		if n > 0 then
			setStock(res, n)
			table.insert(back, `{n} {res}`)
		end
	end
	Roads.remove(road)
	return `{road.def.name} removed.{if #back > 0 then ` {table.concat(back, " and ")} went back to storage.` else ""}`
end

-- Roads still to be laid that someone can walk to.
function RoadWork.open(v: Villager): { Roads.Road }
	local list = {}
	for _, road in Roads.list do
		if not road.complete and (reachableFrom(here(v), road.points[1]) or reachableFrom(here(v), road.points[#road.points])) then
			table.insert(list, road)
		end
	end
	return list
end

function RoadWork.haul(v: Villager): boolean
	for _, road in RoadWork.open(v) do
		for res, n in road.cost do
			local short = n - (road.delivered[res] or 0) - (road.inTransit[res] or 0)
			local amount = math.min(short, Colony.CARRY, stock[res] or 0)
			if amount > 0 then
				setStock(res, -amount)
				road.inTransit[res] = (road.inTransit[res] or 0) + amount
				v.load = { [res] = amount }
				local ok = fetch(v, res, amount, road.points[math.random(1, #road.points)], "to the road")
				v.load = nil
				road.inTransit[res] -= amount
				if ok and not road.removed then
					road.delivered[res] = (road.delivered[res] or 0) + amount
					Roads.publish(road)
				else
					setStock(res, amount)
				end
				return true
			end
		end
	end
	return false
end

-- Lays the stretches nearest the builder of a road that has all its materials, or brings some.
function RoadWork.build(v: Villager): boolean
	for _, road in RoadWork.open(v) do
		local ready = #road.todo > 0
		for res, n in road.cost do
			ready = ready and (road.delivered[res] or 0) >= n
		end
		if not ready then
			continue
		end
		for _ = 1, 8 do -- then see to other things for a moment
			local at, pick, pickD = here(v), 0, math.huge
			for i, stretch in road.todo do
				local d = (road.points[stretch] - at).Magnitude
				if d < pickD then
					pick, pickD = i, d
				end
			end
			if pick == 0 then
				break
			end
			local stretch = table.remove(road.todo, pick) :: number
			local a, b = road.points[stretch], road.points[stretch + 1]
			local mid, along = (a + b) / 2, (b - a).Unit
			local spot = mid - along * 1.2
			setTask(v, if next(road.cost) then `Paving the {road.def.name:lower()}` else `Digging the {road.def.name:lower()}`)
			goTo(v, if Nav.free(spot.X, spot.Z) then spot else mid, { face = math.atan2(along.X, along.Z) })
			local done = v.alive and not road.removed and work(v, road.def.work * (b - a).Magnitude)
			if road.removed then
				return true
			elseif not done then
				table.insert(road.todo, stretch)
				return true
			end
			Roads.lay(road, stretch)
			if road.complete then
				notice(`A {road.def.name} is finished. People walk faster on it.`)
			end
		end
		return true
	end
	return RoadWork.haul(v)
end

-- Works a node the villager has claimed and carries its yield to storage.
local function gatherNode(v: Villager, node: Nodes.Node, from: Vector3): boolean
	v.claim = node
	local def = Colony.NODES[node.kind]
	local verb = if node.kind == "Tree" then "Felling a tree" elseif def.resource == "Food" then `Gathering {node.kind:lower()}` else `Quarrying {node.kind:lower()}`
	setTask(v, verb)
	local spot, face = standBy(node.x, node.z, STAND_M[node.kind], from)
	goTo(v, spot, { face = face })
	if not v.alive or not node.model or not node.available then
		Nodes.release(node)
		v.claim = nil
		return true
	end
	if not work(v, def.work) or not node.model or node.mine then -- or miners took it over meanwhile
		Nodes.release(node)
		v.claim = nil
		return true
	end
	v.claim = nil
	local res, amount = Nodes.harvest(node, month)
	local store = nearestStorage(here(v))
	if store then
		v.load = { [res] = amount }
		setCarry(v, res)
		setTask(v, `Carrying {res} to storage`)
		goInside(v, store)
		setCarry(v, nil)
		v.load = nil
		if v.alive then
			setStock(res, amount)
		end
	end
	return true
end

local function tryGather(v: Villager): boolean
	local from = here(v)
	local node = Nodes.claimNearest(from, v, function(p)
		return reachableFrom(from, p)
	end, if foodTotal() < monthlyNeed() * 4 then "Food" else nil)
	if not node then
		return false
	end
	return gatherNode(v, node, from)
end

local function woodcutterStaffed(): boolean
	for _, b in buildings do
		if b.complete and b.def.trade == "Woodcutter" and b.staff > 0 then
			return true
		end
	end
	return false
end

-- Labourers split a little firewood at the store, only while no woodcutter is staffed, and stop at a
-- low mark so they don't burn the logs needed for building.
local function trySplitFirewood(v: Villager): boolean
	if (stock.Firewood or 0) >= math.min(firewoodTarget, Colony.LABOURER_FIREWOOD) or (stock.Logs or 0) < 2 or splitting >= 2 or woodcutterStaffed() then
		return false
	end
	local store = nearestStorage(here(v))
	if not store then
		return false
	end
	splitting += 1
	setStock("Logs", -2)
	v.load = { Logs = 2 }
	setTask(v, "Splitting firewood")
	local l = store.layout :: Layout.Layout
	goTo(v, fromBuilding(store, l.x + (if splitting % 2 == 0 then 1 else -1) * (l.width / 2 + 0.9), l.out + 1), { face = store.yaw + math.pi })
	local ok = work(v, 8)
	v.load = nil
	splitting -= 1
	if ok then
		setStock("Firewood", 6)
	else
		setStock("Logs", 2)
	end
	return true
end

----------------------------------------------------------------------------------------------------
-- Trades: one work cycle for a villager staffed at a workplace. Each returns false when there is
-- nothing to do there right now (no ripe forage, no deer in range, the firewood store is full).

-- Carries what a worker made to the nearest store and counts it for their workplace.
local function deliver(v: Villager, b: Building, res: string, amount: number, extra: { [string]: number }?, countExtra: boolean?)
	v.load = nil
	local store = nearestStorage(here(v))
	if not store then
		return
	end
	local load = table.clone(extra or {})
	load[res] = amount
	v.load = load
	local name = if Tooling.kindOf[res] then "Tools" else res
	setCarry(v, name)
	setTask(v, `Carrying {name:lower()} to storage`)
	goInside(v, store)
	setCarry(v, nil)
	v.load = nil
	if v.alive then
		setStock(res, amount)
		for r, n in extra or {} do
			setStock(r, n)
			if countExtra then
				b.produced += n
			end
		end
		b.produced += amount
		publishWork(b)
	end
end

local function gatherCycle(v: Villager, b: Building): boolean
	local from = here(v)
	local node = Nodes.claimForageWithin(b.x, b.z, b.def.radiusM or 30, from, v, function(p)
		return reachableFrom(from, p)
	end)
	if not node then
		return false
	end
	v.claim = node
	setTask(v, `Gathering {node.kind:lower()}`)
	local spot, face = standBy(node.x, node.z, STAND_M[node.kind], from)
	goTo(v, spot, { face = face })
	if not v.alive or not node.model or not node.available or not work(v, Colony.NODES[node.kind].work) then
		Nodes.release(node)
		v.claim = nil
		return true
	end
	v.claim = nil
	local res, amount = Nodes.harvest(node, month)
	deliver(v, b, res, amount)
	return true
end

local function huntCycle(v: Villager, b: Building): boolean
	local HUNT = Colony.HUNT
	local taken = 0
	while v.alive and v.workplace == b and taken < HUNT.perTrip do
		local deer = Wildlife.claimNearest(here(v), if taken == 0 then math.huge else HUNT.followM, v)
		if not deer then
			break
		end
		v.deer = deer
		-- Walk after it in short legs, because herds move, until it is in bow range. Hunters wade rivers.
		while v.alive and v.workplace == b do
			local from = here(v)
			local way = Wildlife.position(deer) - from
			if way.Magnitude <= 9 then
				break
			end
			setTask(v, if way.Magnitude > 40 then "Out searching for deer" else "Stalking a deer")
			goTo(v, Wildlife.position(deer), { atMost = math.min(way.Magnitude - 7, 20), face = math.atan2(way.X, way.Z) })
		end
		-- Then wait for a clear shot while it grazes.
		if not v.alive or v.workplace ~= b or not work(v, HUNT.stalk) then
			Wildlife.release(deer)
			v.deer = nil
			break
		end
		local fell = Wildlife.kill(deer)
		v.deer = nil
		taken += 1
		v.load = { Food = HUNT.food * taken, Leather = HUNT.leather * taken }
		setTask(v, "Dressing the deer")
		local spot, face = standBy(fell.X, fell.Z, 0.9, here(v))
		goTo(v, spot, { face = face })
		if not work(v, HUNT.dress) then
			return true
		end
	end
	if taken > 0 and v.alive then
		deliver(v, b, "Food", HUNT.food * taken, { Leather = HUNT.leather * taken })
	end
	return taken > 0
end

local function fishCycle(v: Villager, b: Building): boolean
	setTask(v, "Fishing")
	-- In at the door, through the hut and out onto the pier, to stand side by side at its end.
	goInside(v, b)
	if not v.alive then
		return true
	end
	local x, z = (b.layout :: Layout.Layout).x, 0.5 - b.d / 2
	local side = if placeAmong(v, b) % 2 == 0 then -0.5 else 0.5
	v.mover:follow({ fromBuilding(b, x, z + 1), fromBuilding(b, x + side, z) }, WALK, b.yaw + math.pi)
	if not work(v, Colony.FISH.work) then
		return true
	end
	deliver(v, b, "Food", Colony.FISH.food)
	return true
end

-- Miners quarry the rock from all sides, and once it is gone they work the shaft in their hut.
function Mining.cycle(v: Villager, b: Building): boolean
	local rock, under = Mining.left(b)
	if rock + under <= 0 then
		return false
	end
	local kind = b.def.mines :: string
	local rates: Colony.MineDef = (Colony.MINE :: any)[kind]
	local n = placeAmong(v, b)
	local amount
	if rock > 0 then
		local node = Nodes.deposit(b.deposit :: number) :: Nodes.Node
		setTask(v, `Quarrying {kind:lower()}`)
		local a = math.atan2(b.x - node.x, b.z - node.z) + (n - 1) * 1.1
		local spot, face = standBy(node.x, node.z, STAND_M[kind], Vector3.new(node.x + math.sin(a), 0, node.z + math.cos(a)))
		goTo(v, spot, { face = face })
		if not v.alive or not work(v, rates.work) or v.workplace ~= b then
			return true
		end
		amount = Nodes.dig(node, rates.amount)
	else
		setTask(v, `Mining {kind:lower()} below ground`)
		goInside(v, b)
		if not v.alive then
			return true
		end
		local l = b.layout :: Layout.Layout
		v.mover:follow({ fromBuilding(b, l.x + (n % 3 - 1) * 1.35, l.inside) }, WALK, b.yaw + math.pi)
		if not work(v, rates.work) or v.workplace ~= b then
			return true
		end
		amount = math.min(rates.amount, b.reserve or 0)
		b.reserve = (b.reserve or 0) - amount
	end
	if amount > 0 then
		deliver(v, b, kind, amount)
	end
	rock, under = Mining.left(b)
	if rock + under <= 0 and not b.spent then
		b.spent = true
		b.wanted = 0
		notice(`The {b.def.name} is worked out. Its miners are labourers again.`)
		assignRoles()
		publishWork(b)
	end
	return true
end

-- How much of a crafted good storage should hold (set in Jobs).
local function craftTarget(output: string): number
	return if output == "Firewood" then firewoodTarget elseif Tooling.kindOf[output] then toolTarget else clothingTarget
end

-- The first input storage is short of for one trip, if any.
local function missingInput(recipe: Colony.Recipe): string?
	for _, input in recipe.inputs do
		if (stock[input[1]] or 0) < input[2] then
			return input[1]
		end
	end
	return nil
end

-- Crafting trades (woodcutter, blacksmith, tailor): walk to storage, take the inputs, carry them to
-- the workplace, work them, carry the output back to storage, repeat. Nobody else supplies them.
local function craftCycle(v: Villager, b: Building): boolean
	local recipe = Tooling.recipe(b)
	if Tooling.held(recipe.output) >= craftTarget(recipe.output) or missingInput(recipe) then
		return false
	end
	local names, load = {}, {}
	for _, input in recipe.inputs do
		table.insert(names, input[1]:lower())
		load[input[1]] = input[2]
	end
	local goods = table.concat(names, " and ")
	local function giveBack() -- dropped on death: return the inputs so nothing is lost
		for res, n in load do
			setStock(res, n)
		end
	end
	local store = nearestStorage(here(v))
	if not store then
		return false
	end
	setTask(v, `Fetching {goods} from storage`)
	goInside(v, store)
	if not v.alive then
		return true
	end
	if missingInput(recipe) then -- someone else took the last of it on the way
		return true
	end
	for res, n in load do
		setStock(res, -n)
	end
	v.load = load
	setCarry(v, recipe.inputs[1][1])
	setTask(v, `Carrying {goods} to the {b.def.name:lower()}`)
	local bench = (b.layout :: Layout.Layout).work -- the chopping block, anvil or table in front
	if bench then
		local p = fromBuilding(b, bench.x + placeAmong(v, b) * 0.9, bench.z)
		goTo(v, if Nav.free(p.X, p.Z) then p else fromBuilding(b, bench.x, bench.z), { face = b.yaw + math.pi })
	else
		goInside(v, b)
	end
	setCarry(v, nil)
	if not v.alive then
		giveBack()
		return true
	end
	setTask(v, recipe.doing)
	if not work(v, recipe.work) then
		giveBack()
		return true
	end
	deliver(v, b, recipe.output, recipe.amount)
	return true
end

-- Farmers: harvest what is ripe first, then plant while the crop can still ripen before the frost,
-- then till bare ground. Nothing to do (summer, winter) means they tend the field while idle.
local function farmPlot(v: Villager, plot: Fields.Plot, doing: string, seconds: number): boolean
	plot.claimedBy = v
	v.plot = plot
	setTask(v, doing)
	goTo(v, Vector3.new(plot.x + (math.random() - 0.5) * 0.6, 0, plot.z + 1.1))
	local ok = v.alive and work(v, seconds)
	plot.claimedBy = nil
	v.plot = nil
	return ok
end

local function farmCycle(v: Villager, b: Building): boolean
	local field = b.field
	if not field then
		return false
	end
	if field.removed then
		return false
	end
	-- Land still to clear: the field's own farmers cut its trees too, hauling the logs to storage.
	if Nodes.remaining(field.clearing) > 0 then
		local from = here(v)
		local node = Nodes.claimFrom(field.clearing, from, v, function(p)
			return reachableFrom(from, p)
		end)
		if not node then
			return false
		end
		gatherNode(v, node, from)
		publishWork(b)
		return true
	end
	local cfg = Colony.FIELD
	local mY = month % 12
	-- Harvest: plot after plot until the basket is full, then to storage, each crop under its name.
	if Fields.nearest(field, here(v), function(p)
		return Fields.ripe(p, month)
	end) then
		local loads: { [string]: number } = {}
		local load = 0
		v.load = loads -- the basket, filled below
		while v.alive and load < cfg.harvestLoad do
			local plot = Fields.nearest(field, here(v), function(p)
				return Fields.ripe(p, month)
			end)
			if not plot then
				break
			end
			local crop = plot.crop :: string
			if not farmPlot(v, plot, `Harvesting {Colony.CROPS[crop].name:lower()}`, cfg.harvestWork) then
				return true
			end
			if field.removed then
				break -- the field was taken away: keep what is in the basket
			end
			if Fields.ripe(plot, month) then -- the frost may have come while they worked
				local yield = Colony.CROPS[crop].yield
				loads[crop] = (loads[crop] or 0) + yield
				load += yield
				plot.state = "Tilled"
				plot.crop = nil
				Fields.refresh(field, month)
				publishWork(b)
			end
		end
		local main, mainN = nil, 0
		for crop, n in loads do
			if n > mainN then
				main, mainN = crop, n
			end
		end
		if main then
			local extra = table.clone(loads)
			extra[main] = nil
			deliver(v, b, main, mainN, extra, true)
		end
		return true
	end
	local grow = Colony.CROPS[field.crop].growMonths
	if unlocked[field.crop] and mY < cfg.frostMonth and mY + grow <= cfg.frostMonth - 0.15 then
		local plot = Fields.nearest(field, here(v), function(p)
			return p.state == "Tilled"
		end)
		if plot then
			if farmPlot(v, plot, `Planting {field.crop:lower()}`, cfg.plantWork) and plot.state == "Tilled" then
				plot.state = "Planted"
				plot.crop = field.crop
				plot.plantedAt = month
				Fields.refresh(field, month)
				publishWork(b)
			end
			return true
		end
	end
	if mY < cfg.frostMonth then
		local plot = Fields.nearest(field, here(v), function(p)
			return p.state == "Bare"
		end)
		if plot then
			if farmPlot(v, plot, "Tilling the field", cfg.tillWork) and plot.state == "Bare" then
				plot.state = "Tilled"
				Fields.refresh(field, month)
				publishWork(b)
			end
			return true
		end
	end
	return false
end

local TRADE_CYCLES: { [string]: (Villager, Building) -> boolean } = {
	Farmer = farmCycle,
	Gatherer = gatherCycle,
	Hunter = huntCycle,
	Fisher = fishCycle,
	Miner = Mining.cycle,
	Woodcutter = craftCycle,
	Blacksmith = craftCycle,
	Tailor = craftCycle,
}
local INPUT_HINTS: { [string]: string } = { Logs = "Mark trees to fell.", Stone = "Mark stone, or build a mining hut.", Iron = "Mark iron, or build a mining hut.", Leather = "Hunters bring it in.", IronIngots = "" }
local function craftWaiting(b: Building): string
	local recipe = Tooling.recipe(b)
	local missing = missingInput(recipe)
	local held, target = Tooling.held(recipe.output), craftTarget(recipe.output)
	if missing and held < target then
		return `Waiting: not enough {if missing == "Iron" then "iron ore" else missing:lower()} in storage. {INPUT_HINTS[missing]}`
	end
	return `Resting: storage has {math.floor(held)} {if Tooling.kindOf[recipe.output] then "tools" else recipe.output:lower()}, the {target} set in Jobs`
end
local TRADE_WAITING: { [string]: (Building) -> string } = {
	Farmer = function()
		local mY = month % 12
		if mY >= Colony.FIELD.frostMonth then
			return "Waiting for spring"
		end
		return "Tending the crops"
	end,
	Gatherer = function()
		return "Waiting: no ripe forage nearby"
	end,
	Hunter = function()
		return "Waiting for the deer herds to recover"
	end,
	Fisher = function()
		return "Mending nets"
	end,
	Miner = function()
		return "Waiting: the mine is worked out"
	end,
	Woodcutter = craftWaiting,
	Blacksmith = craftWaiting,
	Tailor = craftWaiting,
}

local function tryTrade(v: Villager): boolean
	local b = v.workplace
	if not b or not b.model then
		return false
	end
	return TRADE_CYCLES[b.def.trade :: string](v, b)
end

local function idle(v: Villager)
	local anchor = if v.household.home then accessPoint(v.household.home :: Building) else nil
	if not anchor then
		local s = nearestStorage(here(v))
		anchor = if s then accessPoint(s) else here(v)
	end
	local wp = v.workplace
	if wp and wp.model then
		anchor = accessPoint(wp)
		local field = wp.field
		if field then -- farmers walk among their rows
			local plot = field.plots[math.random(1, #field.plots)]
			anchor = Vector3.new(plot.x, 0, plot.z)
		end
	end
	setTask(v, if not v.adult then "Playing" elseif wp then TRADE_WAITING[wp.def.trade :: string](wp) else "Idle: nothing marked to do")
	for _ = 1, 5 do
		local a, r = math.random() * math.pi * 2, 2 + math.random() * 5
		local p = (anchor :: Vector3) + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if waterDist(p.X, p.Z) > 1 and Nav.free(p.X, p.Z) then
			goTo(v, p, { pace = WALK * 0.6 })
			break
		end
	end
	Sim.wait(3 + math.random() * 5, deadCheck(v))
end

local function brain(v: Villager)
	Sim.wait(math.random() * 2)
	while v.alive do
		local didSomething = tryEquip(v)
		if v.adult and not didSomething then
			didSomething = tryHouseholdHaul(v)
			if not didSomething then
				if v.workplace then
					-- With nothing to do at their workplace, workers lend a hand with marked work.
					didSomething = tryTrade(v) or tryHaulToSite(v) or RoadWork.haul(v) or tryGather(v)
				elseif v.role == "Builder" then
					didSomething = tryBuild(v) or Demolition.work(v) or RoadWork.build(v) or tryGather(v)
				else
					didSomething = tryGather(v) or tryHaulToSite(v) or Demolition.work(v) or RoadWork.haul(v) or trySplitFirewood(v)
				end
			end
		end
		if not didSomething and v.alive then
			idle(v)
		end
		task.wait()
	end
end

-- The artist-made villagers (ServerStorage.Assets.Villagers: feet at the origin, facing +Z, skinned
-- to a 17-bone rig the client animates). Each template has a Sex attribute, and child models also
-- have Child = true. Returns the model and whether it is a real child model; with no child model for
-- that sex, the caller shrinks an adult one. Falls back to the factory stand-in with no templates.
local function villagerModel(sex: string, child: boolean, cf: CFrame, seed: number): (Model, boolean)
	local folder = ServerStorage:FindFirstChild("Assets")
	folder = folder and folder:FindFirstChild("Villagers")
	local function pick(wantChild: boolean): Model?
		local choices = {}
		if folder then
			for _, t in folder:GetChildren() do
				if t:IsA("Model") and t:GetAttribute("Sex") == sex and (t:GetAttribute("Child") == true) == wantChild then
					table.insert(choices, t)
				end
			end
		end
		return if #choices > 0 then choices[seed % #choices + 1] else nil
	end
	local template = if child then pick(true) else nil
	local isChild = template ~= nil
	template = template or pick(false)
	if not template then
		return factory.villager(cf, seed), false
	end
	local model = template:Clone()
	model:PivotTo(cf)
	return model, isChild
end

-- Puts a new model in place of a villager's old one (a child growing up), keeping its attributes.
local function swapModel(v: Villager, model: Model)
	local old = v.model
	model:PivotTo(old:GetPivot())
	for k, value in old:GetAttributes() do
		if k ~= "Pieces" and model:GetAttribute(k) == nil then -- keep the new template's own Sex/Child/SourceAsset
			model:SetAttribute(k, value)
		end
	end
	model.Name = old.Name
	model.Parent = old.Parent
	v.model = model
	v.mover.model = model
	Sim.showAgent(model)
	v.mover:publish()
	old:Destroy()
end

-- A first name nobody living has, or failing that nobody in the family.
local function freshName(sex: string, h: Household): string
	local pool = FIRST[sex]
	local from = math.random(1, #pool)
	for _, group in { villagers, h.members } do
		local used = {}
		for _, v in group do
			used[v.name] = true
		end
		for i = 0, #pool - 1 do
			local name = pool[(from + i - 1) % #pool + 1]
			if not used[name] then
				return name
			end
		end
	end
	return pool[from]
end

-- Age in months of a settler who arrives grown.
local function settlerAge(): number
	local range = Colony.LIFE.startYears
	return Colony.CHILD_MONTHS + math.random(range[1], range[2]) - 12
end

local function spawnVillager(h: Household, adult: boolean, at: Vector3, name: string?, sex: string?, savedId: number?): Villager
	local seed = savedId or uid()
	local sx = sex or (if math.random() < 0.5 then "Male" else "Female")
	local cf = CFrame.new(at.X * M, heightM(at.X, at.Z) * M, at.Z * M) * CFrame.Angles(0, math.random() * 6.28, 0)
	local model, childModel = villagerModel(sx, not adult, cf, seed * 13)
	-- ScaleTo is absolute and the artist models are not at scale 1, so remember the adult scale.
	model:SetAttribute("AdultScale", model:GetScale())
	model:SetAttribute("ChildModel", childModel)
	if not adult and not childModel then
		model:ScaleTo(model:GetScale() * 0.68)
	end
	local wear = Colony.GEAR.startMonths
	local startWear = wear[1] + seed % (wear[2] - wear[1] + 1) -- spread out, so things don't all wear out at once
	local v: Villager = {
		id = seed,
		name = name or freshName(sx, h),
		model = model,
		mover = nil :: any,
		adult = adult,
		sex = sx,
		ageMonths = if adult then settlerAge() else 0,
		spouse = nil,
		lastBirth = nil,
		household = h,
		role = "Laborer",
		alive = true,
		claim = nil,
		deer = nil,
		workplace = nil,
		plot = nil,
		transit = nil,
		tool = if adult then startWear else 0,
		toolKind = Colony.DEFAULT_TOOL,
		clothes = startWear,
		load = nil,
	}
	publishName(v)
	model:SetAttribute("Kind", "Villager")
	model:SetAttribute("Role", if adult then "Labourer" else "Child")
	model:SetAttribute("Sex", sx)
	model.Parent = villagersFolder
	v.mover = Sim.mover(model, at)
	publishGear(v)
	publishLife(v)
	table.insert(h.members, v)
	table.insert(villagers, v)
	task.spawn(brain, v)
	return v
end

-- Only gatherers hold the basket. Adult models all have one, hidden (VB_Basket).
local function showBasket(v: Villager)
	local basket = v.model:FindFirstChild("VB_Basket")
	if basket and basket:IsA("BasePart") then
		basket.Transparency = if v.role == "Gatherer" then 0 else 1
	end
end

-- Splits adults into Builders (up to the Jobs target), workers for each finished workplace (up to
-- what the player asked for there) and Labourers. People keep their current job where they can.
assignRoles = function()
	local slots: { [Building]: number } = {}
	local workplaces: { Building } = {}
	for _, b in buildings do
		if b.complete and isWorkplace(b) then
			slots[b] = b.wanted
			b.staff = 0
			table.insert(workplaces, b)
		end
	end
	local builders = 0
	local free: { Villager } = {}
	for _, v in villagers do
		if not v.adult then
			continue
		end
		local wp = v.workplace
		if v.role == "Builder" and builders < builderTarget then
			builders += 1
			v.workplace = nil
		elseif wp and slots[wp] and slots[wp] > 0 then
			slots[wp] -= 1
			wp.staff += 1
		else
			v.workplace = nil
			table.insert(free, v)
		end
	end
	for _, v in free do
		if builders < builderTarget then
			builders += 1
			v.role = "Builder"
			continue
		end
		v.role = "Laborer"
		for _, b in workplaces do
			if slots[b] > 0 then
				slots[b] -= 1
				b.staff += 1
				v.workplace = b
				break
			end
		end
	end
	for _, v in villagers do
		if v.adult then
			if v.workplace then
				v.role = v.workplace.def.trade :: string
			end
			v.model:SetAttribute("Role", if v.role == "Builder" then "Builder" elseif v.role == "Laborer" then "Labourer" else Colony.TRADES[v.role].title)
			showBasket(v)
		end
	end
	for _, b in workplaces do
		publishWork(b)
	end
	publishPeople()
end

----------------------------------------------------------------------------------------------------
-- Families: who lives where. Homeless families take an empty house first. Then single adults marry:
-- into a home whose family has no couple (children who inherited it), or by starting a new household
-- in an empty house. With neither, they wait at home until the player builds one.

local function newHousehold(id: number, surname: string): Household
	local h: Household = {
		id = id,
		surname = surname,
		members = {},
		home = nil,
		pantry = 0,
		firewood = 0,
		starving = 0,
		cold = 0,
		hauling = false,
	}
	table.insert(households, h)
	return h
end

local function marriageable(sex: string): { Villager }
	local list = {}
	for _, v in villagers do
		local years = Colony.ageYears(v.ageMonths)
		if v.adult and v.sex == sex and not v.spouse and years >= Colony.LIFE.marry[1] and years <= Colony.LIFE.marry[2] then
			table.insert(list, v)
		end
	end
	table.sort(list, function(a, b)
		return if a.ageMonths ~= b.ageMonths then a.ageMonths > b.ageMonths else a.id < b.id
	end)
	return list
end

-- Everyone who comes along when `v` leaves home: children left with no adult go too.
local function leavers(v: Villager): { Villager }
	for _, other in v.household.members do
		if other ~= v and other.adult then
			return { v }
		end
	end
	return table.clone(v.household.members)
end

-- Whether a couple could live in `h`, one of them already there and the other bringing `coming`.
local function canHost(h: Household, coming: { Villager }): boolean
	if not h.home then
		return false
	end
	for _, v in h.members do
		if v.spouse then
			return false
		end
	end
	return #h.members + #coming <= ((h.home :: Building).def.residents or 5)
end

local function moveTo(people: { Villager }, h: Household)
	for _, v in people do
		local old = v.household
		if old == h then
			continue
		end
		table.remove(old.members, table.find(old.members, v) :: number)
		table.insert(h.members, v)
		v.household = h
		publishName(v)
		local home = old.home
		if #old.members == 0 then -- an empty household takes its stores along and frees the house
			h.pantry += old.pantry
			h.firewood += old.firewood
			old.pantry, old.firewood, old.home = 0, 0, nil
			if home then
				home.household = nil
			end
		end
		if home then
			publishHome(home)
		end
	end
	if h.home then
		publishHome(h.home :: Building)
	end
end

houseFamilies = function()
	local empty: { Building } = {}
	local function findEmpty()
		table.clear(empty)
		for _, b in buildings do
			if b.complete and b.def.kind == "House" then
				moveIn(b)
				if not b.household then
					table.insert(empty, b)
				end
			end
		end
	end
	findEmpty()
	local women = marriageable("Female")
	local waiting = 0
	for _, man in marriageable("Male") do
		local at, gap = nil, Colony.LIFE.marryGap + 1
		for i, w in women do
			local d = math.abs(w.ageMonths - man.ageMonths)
			if w.household ~= man.household and d < gap then
				at, gap = i, d
			end
		end
		if not at then
			continue
		end
		local wife = women[at]
		local his, hers = leavers(man), leavers(wife)
		local h: Household? = nil
		if canHost(man.household, hers) then
			h = man.household
		elseif canHost(wife.household, his) then
			h = wife.household
		else
			for _, b in empty do
				if not b.household and #his + #hers <= (b.def.residents or 5) then
					local new = newHousehold(uid(), man.household.surname)
					new.home = b
					b.household = new
					h = new
					break
				end
			end
		end
		table.remove(women, at)
		if h then
			notice(`{man.name} {man.household.surname} and {wife.name} {wife.household.surname} have married and share a {(h.home :: Building).def.name}.`)
			record("Marriages")
			man.spouse, wife.spouse = wife, man
			moveTo(if h == man.household then {} else his, h)
			moveTo(if h == wife.household then {} else hers, h)
			publishLife(man)
			publishLife(wife)
			findEmpty() -- one of them may have left a house empty
		else
			waiting += 1
		end
	end
	state:SetAttribute("CouplesWaiting", waiting)
end

local function kill(v: Villager, cause: string)
	v.alive = false
	record("Deaths")
	Metrics.event("VillagerDied", 1, `Cause - {cause}`, `Year - {math.floor(month) // 12 + 1}`)
	if cause ~= "old age" then
		goals.lost = true
		publishGoals()
	end
	local spouse = v.spouse
	if spouse then
		spouse.spouse = nil
		publishLife(spouse)
	end
	if v.claim then
		Nodes.release(v.claim)
	end
	if v.deer then
		Wildlife.release(v.deer)
	end
	if v.plot then
		(v.plot :: Fields.Plot).claimedBy = nil
	end
	v.mover:destroy()
	v.model:Destroy()
	local idx = table.find(villagers, v)
	if idx then
		table.remove(villagers, idx)
	end
	local h = v.household
	local i = table.find(h.members, v)
	if i then
		table.remove(h.members, i)
	end
	if #h.members == 0 and h.home then
		(h.home :: Building).household = nil
		publishHome(h.home :: Building)
		h.home = nil
	elseif h.home then
		publishHome(h.home :: Building)
	end
	notice(`{v.name} {h.surname} has died of {cause}.`)
	assignRoles()
end

----------------------------------------------------------------------------------------------------
-- Calendar

local function seasonColours()
	local terrain = workspace.Terrain
	local base = terrain:GetAttribute("BaseGrass") :: Color3?
	if not base then
		base = terrain:GetMaterialColor(Enum.Material.Grass)
		terrain:SetAttribute("BaseGrass", base)
		terrain:SetAttribute("BaseLeafy", terrain:GetMaterialColor(Enum.Material.LeafyGrass))
	end
	local leafy = terrain:GetAttribute("BaseLeafy") :: Color3
	local season = Colony.season(month)
	local tint, amount = Color3.new(1, 1, 1), 0
	if season == "Summer" then
		tint, amount = Color3.fromRGB(120, 130, 60), 0.12
	elseif season == "Autumn" then
		tint, amount = Color3.fromRGB(160, 128, 66), 0.4
	elseif season == "Winter" then
		tint, amount = Color3.fromRGB(196, 196, 188), 0.55
	end
	terrain:SetMaterialColor(Enum.Material.Grass, (base :: Color3):Lerp(tint, amount))
	terrain:SetMaterialColor(Enum.Material.LeafyGrass, leafy:Lerp(tint, amount))
end

local function monthTick()
	local m = math.floor(month) % 12
	local winter = m >= 9
	local hungry = 0
	for _, h in households do
		if #h.members == 0 then
			continue
		end
		-- Eat: from the home pantry first, then straight from storage.
		local need = 0
		for _, v in h.members do
			need += if v.adult then Colony.FOOD_PER_ADULT_MONTH else Colony.FOOD_PER_CHILD_MONTH
		end
		local fromPantry = math.min(h.pantry, need)
		h.pantry -= fromPantry
		local rest = need - fromPantry
		local fromStock = takeFood(rest)
		if fromStock < rest then
			h.starving += 1
			hungry += 1
		else
			h.starving = 0
		end
		-- Heat: housed families burn firewood in winter; homeless families are always cold in winter.
		-- Warm clothes save firewood and slow the cold down.
		if winter then
			local clothed = true
			for _, v in h.members do
				clothed = clothed and v.clothes > 0
			end
			local chill = if clothed then Colony.GEAR.clothedCold else 1
			local burn = Colony.FIREWOOD_PER_HOUSE_WINTER_MONTH + (if clothed then 0 else Colony.GEAR.noClothesFirewood)
			if h.home then
				local fromHome = math.min(h.firewood, burn)
				h.firewood -= fromHome
				local fromStore = math.min(stock.Firewood or 0, burn - fromHome)
				setStock("Firewood", -fromStore)
				h.cold = if fromHome + fromStore < burn then h.cold + chill else 0
			else
				h.cold += chill
			end
		else
			h.cold = 0
		end
		if h.home then
			publishHome(h.home :: Building)
		end
	end
	-- Deaths from hunger and cold: one member of each suffering household.
	for _, h in households do
		if #h.members > 0 and (h.starving >= Colony.STARVING_MONTHS_TO_DIE or h.cold >= Colony.STARVING_MONTHS_TO_DIE) then
			local victim = h.members[#h.members]
			kill(victim, if h.starving >= Colony.STARVING_MONTHS_TO_DIE then "starvation" else "the cold")
			h.starving, h.cold = 0, 0
			if h.home then
				publishHome(h.home :: Building)
			end
		end
	end
	if m == 0 then
		goalYear() -- after the deaths above, which belong to the month just gone
		Metrics.step(Metrics.STEP.Year)
		Metrics.event("YearReached", #villagers, `Year - {math.floor(month) // 12 + 1}`)
	end
	-- Ageing, old age, marriages and births.
	for _, v in table.clone(villagers) do
		v.ageMonths += 1
		v.tool = math.max(0, v.tool - 1)
		v.clothes = math.max(0, v.clothes - 1)
		publishGear(v)
		if not v.adult and v.ageMonths >= Colony.CHILD_MONTHS then
			v.adult = true
			if v.model:GetAttribute("ChildModel") then
				local grown = villagerModel(v.sex, false, v.model:GetPivot(), v.id * 13)
				swapModel(v, grown)
				grown:SetAttribute("AdultScale", grown:GetScale())
				grown:SetAttribute("ChildModel", false)
			else
				v.model:ScaleTo((v.model:GetAttribute("AdultScale") :: number?) or 1)
			end
			v.model:SetAttribute("Grown", true) -- clients rebind their part offsets (AgentController)
			notice(`{v.name} {v.household.surname} is old enough to work.`)
		end
		publishLife(v)
		if math.random() < Colony.oldAgeChance(Colony.ageYears(v.ageMonths)) then
			kill(v, "old age")
		end
	end
	houseFamilies()
	for _, mother in table.clone(villagers) do
		local h = mother.household
		local home = h.home
		if mother.sex == "Female" and mother.spouse and home and h.starving == 0 and foodTotal() > 0 then
			local rested = not mother.lastBirth or month - (mother.lastBirth :: number) >= Colony.LIFE.birthGapMonths - 0.5
			if rested and Colony.ageYears(mother.ageMonths) <= Colony.LIFE.lastBirth and #h.members < (home.def.residents or 5) and math.random() < Colony.BIRTH_CHANCE_PER_MONTH then
				mother.lastBirth = month
				local baby = spawnVillager(h, false, insidePoint(home))
				notice(`{baby.name} was born to the {h.surname} family.`)
				record("Births")
				publishHome(home)
			end
		end
	end
	if m == Colony.FIELD.frostMonth then
		local lost = 0
		for _, b in buildings do
			if b.field then
				lost += Fields.frost(b.field :: Fields.Field)
				Fields.refresh(b.field :: Fields.Field, month)
				publishWork(b)
			end
		end
		if lost > 0 then
			notice(`The first frost killed crops still in the ground on {lost} plots.`)
		end
	end
	assignRoles()
	Nodes.monthTick(month)
	Wildlife.breed(month, Colony.DEER_REGROW_MONTHS)
	if m % 3 == 0 then
		seasonColours()
	end
	if hungry > 0 then
		notice("There is not enough food. People are going hungry.")
	end
	publishWarnings()
end

----------------------------------------------------------------------------------------------------
-- Seed unlocks: saved with the settlement, never lost once gained.

local function unlockedList(): { string }
	local list = {}
	for _, crop in Colony.CROP_ORDER do
		if unlocked[crop] then
			table.insert(list, crop)
		end
	end
	return list
end

publishUnlocks = function()
	state:SetAttribute("UnlockedCrops", table.concat(unlockedList(), ","))
end

-- Gives the settlement a crop for good (starting seed, trade). Returns false if it already had it.
function ColonyService.unlockCrop(name: string, how: string): boolean
	local crop = Colony.CROPS[name]
	if not crop or unlocked[name] then
		return false
	end
	unlocked[name] = true
	publishUnlocks()
	task.spawn(ColonyService.save)
	notice(`{crop.name} seed {how}. Every field can now grow {crop.name:lower()}.`)
	return true
end

----------------------------------------------------------------------------------------------------
-- The town as plain data, for the save.

local conditions: StartingConditions.StartingConditions

-- A town only fits the map it was built on. Deposits added at the end of the list don't change it.
local function mapSignature(): string
	return `{world.Seed}/{WorldGen.VERSION}/{world.SizeM}/{#world.Trees}/{world.BaseDeposits}`
end

local function r2(n: number): number
	return math.round(n * 100) / 100
end

-- Everything about the town, as JSON-safe tables. Must not yield, so the parts agree. Goods being
-- carried count as still in storage: whoever carried them starts afresh after a load.
local function snapshotTown(): any
	local goods = table.clone(stock)
	for _, v in villagers do
		for res, n in v.load or {} do
			goods[res] = (goods[res] or 0) + n
		end
	end
	local town: any = {
		map = mapSignature(),
		deposits = #world.Deposits, -- how many the map had; ones added since keep off the town (restoreTown)
		savedAt = os.time(),
		life = 1, -- ages and marriages as in Colony.LIFE; towns saved before that lack this
		month = Sim.now() / Colony.SECONDS_PER_MONTH,
		nextId = nextId,
		tally = tally,
		lastTally = lastTally,
		goals = goals,
		builderTarget = builderTarget,
		firewoodTarget = firewoodTarget,
		toolTarget = toolTarget,
		clothingTarget = clothingTarget,
		stock = goods,
		nodes = Nodes.snapshot(),
		herds = Wildlife.snapshot(),
		buildings = {},
		households = {},
		roads = {},
	}
	for _, road in Roads.list do
		table.insert(town.roads, {
			id = road.id,
			kind = road.kind,
			line = RoadPath.write(road.line),
			delivered = if road.complete then nil else table.clone(road.delivered),
			todo = if road.complete then nil else Roads.unlaid(road),
		})
	end
	for _, b in buildings do
		local out: any = {
			id = b.id,
			asset = b.asset,
			x = b.x,
			z = b.z,
			yaw = b.yaw,
			complete = b.complete,
			progress = b.progress,
			delivered = table.clone(b.delivered),
			wanted = b.wanted,
			produced = b.produced,
			tool = b.tool,
			deposit = b.deposit,
			reserve = b.reserve,
			demolish = b.demolish,
		}
		local field = b.field
		if field then
			local plots = {}
			for i, plot in field.plots do
				plots[i] = if plot.state == "Planted" then { plot.crop, plot.plantedAt } else { plot.state } :: any
			end
			out.field = { w = b.w, d = b.d, crop = field.crop, plots = plots, clearing = Nodes.remaining(field.clearing) > 0 }
		end
		table.insert(town.buildings, out)
	end
	for _, h in households do
		if #h.members == 0 then
			continue
		end
		local members = {}
		for _, v in h.members do
			local p = v.mover:position()
			table.insert(members, {
				id = v.id,
				name = v.name,
				sex = v.sex,
				adult = v.adult,
				age = v.ageMonths,
				spouse = if v.spouse then v.spouse.id else nil,
				lastBirth = v.lastBirth,
				tool = v.tool,
				toolKind = v.toolKind,
				clothes = v.clothes,
				builder = v.role == "Builder",
				workplace = if v.workplace then v.workplace.id else nil,
				x = r2(p.X),
				z = r2(p.Z),
			})
		end
		table.insert(town.households, {
			id = h.id,
			surname = h.surname,
			home = if h.home then h.home.id else nil,
			pantry = h.pantry,
			firewood = h.firewood,
			starving = h.starving,
			cold = h.cold,
			members = members,
		})
	end
	return town
end

local function describeTown(town: any): string
	local people, built = 0, 0
	for _, h in town.households do
		people += #h.members
	end
	for _, b in town.buildings do
		built += if b.complete then 1 else 0
	end
	return `Year {math.floor(town.month) // 12 + 1}, {Colony.monthName(town.month)}. {people} {if people == 1 then "person" else "people"}, {built} {if built == 1 then "building" else "buildings"}.`
end

-- Fisherman's huts saved before they had a pier stand back from the water. Finds the nearest bank
-- where one fits and is free, and returns its new spot; where there is none it stays as it was.
local function toTheBank(asset: string, x: number, z: number, yaw: number): (number, number, number)
	local def = Colony.Buildings[asset]
	for r = 0, 16, 2 do
		for i = 0, if r == 0 then 0 else 11 do
			local a = i * math.pi / 6
			local fx, fz, fyaw = Waterside.fit(heightM, def, x + math.sin(a) * r, z + math.cos(a) * r)
			if fx and reachableFrom(Vector3.new(x, 0, z), Vector3.new(fx + math.sin(fyaw) * 4, 0, fz + math.cos(fyaw) * 4)) and not claimGround(asset, fx, fz, fyaw) then
				return fx, fz, fyaw
			end
		end
	end
	return x, z, yaw
end

-- Rebuilds a saved town on the untouched map.
local function restoreTown(town: any)
	Sim.setNow(town.month * Colony.SECONDS_PER_MONTH)
	month = town.month
	nextId = town.nextId
	tally, lastTally = town.tally or tally, town.lastTally or lastTally -- missing in older saves
	builderTarget, firewoodTarget = town.builderTarget, town.firewoodTarget
	toolTarget, clothingTarget = town.toolTarget or toolTarget, town.clothingTarget or clothingTarget -- missing in saves from before tools wore out
	for res, n in town.stock do
		setStock(res, n)
	end
	Nodes.restore(town.nodes)
	for _, s in town.roads or {} do -- missing in saves from before there were roads
		if Colony.ROADS[s.kind] then
			local road = Roads.add(s.id, s.kind, RoadPath.read(s.line))
			road.delivered = s.delivered or {}
			Roads.restore(road, s.todo or {})
		end
	end
	local byId: { [number]: Building } = {}
	-- Huts that must move to the bank come last, so they find the ground everything else leaves free.
	local ordered, moving = {}, {}
	for _, s in town.buildings do
		local def = Colony.Buildings[s.asset]
		local misfit = def and def.pierM and Waterside.check(heightM, def, s.x, s.z, s.yaw) ~= nil
		table.insert(if misfit then moving else ordered, s)
	end
	for _, s in moving do
		table.insert(ordered, s)
	end
	for i, s in ordered do
		local b: Building
		if i > #ordered - #moving then
			s.x, s.z, s.yaw = toTheBank(s.asset, s.x, s.z, s.yaw)
		end
		if s.field then
			local f = s.field
			b = addField(s.x, s.z, f.w, f.d, if f.clearing then Nodes.inBox(s.x, s.z, f.w / 2, f.d / 2) or {} else {}, s.id)
			local field = b.field :: Fields.Field
			field.crop = f.crop
			for i, saved in f.plots do
				local plot = field.plots[i]
				if saved[2] then
					plot.state, plot.crop, plot.plantedAt = "Planted", saved[1], saved[2]
				else
					plot.state = saved[1]
				end
			end
			Fields.refresh(field, month)
		else
			b = addBuilding(s.asset, s.x, s.z, s.yaw, s.complete, s.id)
			b.progress, b.delivered = s.progress, s.delivered
			b.tool = if Colony.TOOLS[s.tool or ""] then s.tool else nil -- the rest is missing in older saves
			if b.def.mines then
				b.deposit, b.reserve = s.deposit, s.reserve
				Mining.claim(b, true)
				local rock, under = Mining.left(b)
				b.spent = rock + under <= 0
				if b.complete then
					Mining.open(b)
				end
			end
			if not s.complete then
				publishSite(b)
			elseif type(s.demolish) == "number" and s.demolish == s.demolish then -- missing in older saves
				b.demolish = math.max(s.demolish, 0)
				Demolition.publish(b)
			end
		end
		b.wanted, b.produced = s.wanted, s.produced
		byId[b.id] = b
	end
	-- Deposits the map has gained since the town was saved keep off its streets and yards.
	for _, node in Nodes.deposits() do
		if (node.index :: number) > (town.deposits or world.BaseDeposits) then
			local inTown = Roads.inBox(node.x, node.z, 2.5, 2.5, 0)
			for _, b in buildings do
				inTown = inTown or MineSite.gap(b.x, b.z, b.yaw, { x = 0, z = 0, halfW = b.w / 2, halfD = b.d / 2 }, node.x, node.z) < 9
			end
			if inTown then
				Nodes.drop(node)
			end
		end
	end
	for _, s in town.households do
		local h = newHousehold(s.id, s.surname)
		h.pantry, h.firewood, h.starving, h.cold = s.pantry, s.firewood, s.starving, s.cold
		for _, m in s.members do
			local v = spawnVillager(h, m.adult, Vector3.new(m.x, 0, m.z), m.name, m.sex, m.id)
			if town.life or m.age < 240 then
				v.ageMonths = m.age
			else -- before the life cycle every settler was 240 months old: keep the age just drawn, as half of a couple
				local first = h.members[1]
				if first ~= v and first.sex ~= v.sex and not first.spouse then
					v.spouse, first.spouse = first, v
				end
			end
			v.lastBirth = m.lastBirth
			if m.spouse then
				for _, other in h.members do
					if other.id == m.spouse then
						v.spouse, other.spouse = other, v
					end
				end
			end
			v.tool, v.clothes = m.tool or v.tool, m.clothes or v.clothes
			v.toolKind = if Colony.TOOLS[m.toolKind or ""] then m.toolKind else Colony.DEFAULT_TOOL
			publishGear(v)
			if m.adult then
				v.role = if m.builder then "Builder" else "Laborer"
				v.workplace = if m.workplace then byId[m.workplace] else nil
			end
		end
		for _, v in h.members do
			publishLife(v)
		end
		local home = if s.home then byId[s.home] else nil
		if home then
			h.home = home
			home.household = h
			publishHome(home)
		end
	end
end

-- Finished homes for the first families, in a loose arc round the green in front of the barn with
-- their doors facing it. Fewer than `count` only if the ground has no room.
local function startingHomes(asset: string, count: number): { Building }
	local site = world.StartSite
	local homes = {}
	for ring = 0, 2 do
		local radius = 17 + ring * 9
		local slots = 5 + ring * 3
		for i = 1, slots do
			if #homes >= count then
				return homes
			end
			-- Angles from due south, away from the barn. Small steps off the arc keep it from looking planned.
			local wobble = (i * 7 + ring * 3) % 5 - 2
			local a = math.rad(-108 + 216 * (i - 1) / (slots - 1) + wobble * 2)
			local r = radius + wobble * 0.6
			local ox, oz = math.sin(a) * r, math.cos(a) * r
			local yaw = math.atan2(-ox, -oz) + math.rad(wobble * 5)
			if not claimGround(asset, site.x + ox, site.z + oz, yaw) then
				table.insert(homes, addBuilding(asset, site.x + ox, site.z + oz, yaw, true))
			end
		end
	end
	return homes
end

-- A new settlement: the storage barn and the first families, with homes on an Easy start.
local function foundTown()
	local start = StartingConditions.STARTS[conditions.Difficulty]
	for _, res in Colony.RESOURCES do
		setStock(res, (conditions.StartingResources[res] or 0) + (start.extra[res] or 0))
	end
	for _, crop in conditions.StartingSeeds do
		if Colony.CROPS[crop] then
			unlocked[crop] = true
		end
	end

	-- The settlers' storage barn at the start site, facing the clearing's centre from its north edge.
	local site = world.StartSite
	local barn = addBuilding(Colony.STARTING_BUILDING, site.x, site.z - 9, 0, true)
	Nodes.clearFootprint(barn.x, barn.z, barn.def.widthM / 2 + 1, barn.def.depthM / 2 + 1, 0)
	clearYard(layoutOf(barn.asset), barn.x, barn.z, 0)

	local homes = if start.homes then startingHomes(start.homes, conditions.StartingFamilies) else {}

	-- Families by their own door, or gathered in front of the barn.
	local front = accessPoint(barn) + Vector3.new(0, 0, 4)
	for f = 1, conditions.StartingFamilies do
		local h = newHousehold(f, SURNAMES[(f - 1) % #SURNAMES + 1])
		local cx, cz = front.X + (f - (conditions.StartingFamilies + 1) / 2) * 3.2, front.Z + (f % 2) * 2
		local home = homes[f]
		if home then
			h.home = home
			home.household = h
			local door = accessPoint(home)
			cx, cz = door.X, door.Z
		end
		local kids = if f % 2 == 1 then 1 else 0
		for k = 1, 2 + kids do
			-- A husband and wife, then their child.
			local sex = if k == 1 then "Male" elseif k == 2 then "Female" else nil
			spawnVillager(h, k <= 2, Vector3.new(cx + (k - 1.5) * 0.9, 0, cz + (k - 1) * 0.6), nil, sex)
		end
		local man, wife = h.members[1], h.members[2]
		man.spouse, wife.spouse = wife, man
		publishLife(man)
		publishLife(wife)
	end
	for _, home in homes do
		publishHome(home)
	end
end

-- The goals a town opens with. A town saved before there were goals gets them only while it is
-- still in its first year.
local function openGoals(town: any?)
	if town and town.goals then
		goals = town.goals
	else
		local houses = 0
		for _, b in buildings do
			houses += if b.complete and b.def.kind == "House" then 1 else 0
		end
		-- A home for every family, or one more house where all of them already have one.
		local families = conditions.StartingFamilies
		goals = { done = {}, homes = if houses >= families then houses + 1 else families, lost = false }
		if town and month >= 12 then
			for _, goal in Colony.GOALS do
				goals.done[goal.id] = true
			end
		end
	end
	publishGoals()
end

-- Puts a town on the map (a saved one, or a new one) and starts its calendar, still paused.
local function openTown(town: any?)
	if town then
		restoreTown(town)
	else
		foundTown()
	end
	openGoals(town)
	publishUnlocks()
	houseFamilies()
	assignRoles()

	-- Deer keep clear of homes.
	local wildlife = workspace:WaitForChild("World"):FindFirstChild("Wildlife")
	if wildlife then
		local site = world.StartSite
		Wildlife.start(world, wildlife, function()
			local list = {}
			for _, b in buildings do
				if b.def.kind == "House" then
					table.insert(list, { b.x, b.z, math.max(b.def.widthM, b.def.depthM) / 2 })
				end
			end
			-- Treat the start barn as settled ground too.
			table.insert(list, { site.x, site.z - 9, 8 })
			return list
		end)
		if town then
			Wildlife.restore(town.herds)
		end
	end
	state:SetAttribute("Month", month)
	state:SetAttribute("Phase", "Ready")
	seasonColours()
	publishWarnings()

	-- Calendar loop.
	task.spawn(function()
		local lastWhole = math.floor(month)
		while true do
			task.wait(0.5)
			month = Sim.now() / Colony.SECONDS_PER_MONTH
			state:SetAttribute("Month", month)
			checkGoals()
			for _, b in buildings do
				if b.field then
					Fields.refresh(b.field :: Fields.Field, month)
					publishWork(b) -- clearing progress, growth
				end
			end
			local whole = math.floor(month)
			while lastWhole < whole do
				lastWhole += 1
				monthTick()
			end
		end
	end)
	print(`[ColonyService] {if town then "Saved" else "New"} settlement open: {#villagers} people, {#buildings} buildings.`)
end

----------------------------------------------------------------------------------------------------
-- Loading and saving: who owns this server's settlement, and when it is written.

local session = HttpService:GenerateGUID(false)
local claimed = false -- this server holds the owner's record and may write it
local present = false -- the owner is in the server
local busy = false -- a DataStore call for the record is under way
local spoiled = false -- a load broke half way; nobody can play on this server
local savedRecord: SettlementStore.Record? = nil -- loaded, waiting for Continue or New settlement

local function exclusive(fn: () -> ())
	while busy do
		task.wait()
	end
	busy = true
	local ok, err = pcall(fn)
	busy = false
	if not ok then
		warn(`[ColonyService] save system error: {err}`)
	end
end

local function setSaveState(value: string)
	if state:GetAttribute("SaveState") ~= value then
		state:SetAttribute("SaveState", value)
		publishWarnings()
	end
end

-- Writes the settlement now. Once the owner has left, this is the last save and gives up the claim.
function ColonyService.save()
	exclusive(function()
		if not claimed or not owner then
			return
		end
		-- QAKeepSave (Studio tests only, through ColonyQA): the stored town stays as it was.
		local ready = state:GetAttribute("Phase") == "Ready" and not state:GetAttribute("QAKeepSave")
		local release = not present
		local result = SettlementStore.save(
			owner :: number,
			session,
			if ready then unlockedList() else nil,
			if ready then snapshotTown() else nil, -- nothing chosen yet: the stored town stays as it is
			release,
			Colony.CROPS
		)
		if result == "ok" then
			setSaveState("Saved")
			claimed = not release
		elseif result == "lost" then
			claimed = false
			setSaveState("Lost")
			local p = Players:GetPlayerByUserId(owner :: number)
			if p then
				p:Kick("Your settlement was opened on another server, so this one has closed. Rejoin to carry on.")
			end
		else
			setSaveState("Failed")
		end
	end)
end

-- This server already runs someone else's settlement: give the player a server of their own.
local function sendAway(p: Player)
	if RunService:IsStudio() then
		return -- teleports don't work in Studio; extra test clients just watch
	end
	p:SetAttribute("SentAway", true)
	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = HttpService:GenerateGUID(false)
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, { p }, options)
	end)
	if not ok then
		warn(`[ColonyService] Could not send {p.UserId} to their own server: {err}`)
	end
	task.wait(if ok then 30 else 0)
	if p.Parent then
		p:Kick("Could not open a server for your settlement. Please rejoin.")
	end
end

-- Loads the first player's record. With a saved town the start screen offers Continue or New
-- settlement (chooseTown); without one it offers the starts for a new town (Phase "New").
local function loadSettlement(p: Player)
	local status, record
	while p.Parent do
		exclusive(function()
			status, record = SettlementStore.open(p.UserId, session, Colony.CROPS, false)
			claimed = status == "ok"
		end)
		if status ~= "locked" then
			break
		end
		state:SetAttribute("LoadNote", "Your settlement is still being saved on another server. This can take up to three minutes.")
		task.wait(6)
	end
	state:SetAttribute("LoadNote", nil)
	if not p.Parent then
		if claimed then -- they left while it was loading: give the claim back
			claimed = false
			SettlementStore.save(p.UserId, session, nil, nil, true, Colony.CROPS)
		end
		if owner == p.UserId and not present then
			owner = nil
		end
		return
	end
	if status == "failed" or not record then
		if RunService:IsStudio() then
			setSaveState("Off")
			state:SetAttribute("Phase", "New")
		else
			-- Never start a fresh town over a save that could not be read.
			p:Kick("Your settlement could not be loaded, and nothing was changed. Please rejoin in a minute.")
		end
		return
	end
	local town = record.town
	if town and town.map == mapSignature() then
		savedRecord = record
		state:SetAttribute("SavedTown", describeTown(town))
		state:SetAttribute("Phase", "Saved")
		return
	end
	if town then
		SettlementStore.backup(p.UserId, record)
		state:SetAttribute("LoadNote", "The land has changed since your last visit, so a new settlement begins here.")
	end
	for _, crop in record.unlockedCrops do
		unlocked[crop] = true
	end
	state:SetAttribute("Phase", "New")
end

-- The start screen's Play, Continue and New settlement. `start` picks a new town's start.
local function chooseTown(fresh: boolean, start: any)
	if type(start) == "string" and StartingConditions.STARTS[start] then
		conditions = table.clone(conditions)
		conditions.Difficulty = start :: StartingConditions.Difficulty
	end
	local record = savedRecord
	if state:GetAttribute("Phase") == "New" then
		state:SetAttribute("Phase", "Loading")
		openTown(nil)
		Metrics.step(Metrics.STEP.Started, `Start - {conditions.Difficulty}`)
		task.spawn(ColonyService.save)
	elseif record and owner then
		savedRecord = nil
		state:SetAttribute("Phase", "Loading")
		if fresh then
			SettlementStore.backup(owner :: number, record)
			openTown(nil)
			local old = (record.town :: any).month
			Metrics.event("SettlementRestarted", if type(old) == "number" then math.floor(old) else 0)
		else
			for _, crop in record.unlockedCrops do
				unlocked[crop] = true
			end
			local ok, err = pcall(openTown, record.town)
			if not ok then
				-- Leave the stored town as it was; a half-loaded one must never be saved over it.
				warn(`[ColonyService] Could not rebuild the saved town: {err}`)
				spoiled = true
				state:SetAttribute("Phase", "Loading")
				ColonyService.save()
				local p = Players:GetPlayerByUserId(owner :: number)
				if p then
					p:Kick("Your settlement could not be opened. It is still saved. Please rejoin.")
				end
				return
			end
		end
		task.spawn(ColonyService.save)
	end
	if state:GetAttribute("Phase") == "Ready" and Sim.speed() == 0 then
		Sim.setSpeed(1)
		state:SetAttribute("Speed", 1)
	end
end

local function playerJoined(p: Player)
	if spoiled or (owner and owner ~= p.UserId) then
		sendAway(p)
		return
	end
	present = true
	if not owner then
		owner = p.UserId
		Metrics.setOwner(p.UserId)
		Metrics.step(Metrics.STEP.Joined)
		loadSettlement(p)
	elseif not claimed and state:GetAttribute("SaveState") ~= "Off" then
		-- The owner is back on the same server: carry on if nothing was saved elsewhere meanwhile.
		local status
		exclusive(function()
			if claimed then
				status = "ok"
				return
			end
			status = SettlementStore.open(p.UserId, session, Colony.CROPS, true)
			claimed = status == "ok"
		end)
		if status ~= "ok" then
			sendAway(p)
		end
	end
end

local function ownerLeft(p: Player)
	if p.UserId ~= owner then
		return
	end
	present = false
	Sim.setSpeed(0)
	state:SetAttribute("Speed", 0)
	if claimed then
		ColonyService.save()
	elseif state:GetAttribute("Phase") == "Loading" and not spoiled then
		owner = nil
	end
end

----------------------------------------------------------------------------------------------------
-- Orders from clients

-- Everything a client sends is checked here or in what it calls: type, range, then whether the
-- settlement allows it. Only the owner's orders count, at a pace no real player reaches. Each order
-- costs from an allowance that refills with time; the ones that search the map cost more.
local ORDER_ALLOWANCE = 24 -- the most that can be saved up
local ORDER_REFILL = 12 -- per second
local ORDER_COST: { [string]: number } = { Mark = 3, Place = 2, PlaceField = 3, Road = 3 }
local allowance, allowanceAt, warnedAt = ORDER_ALLOWANCE, 0, 0

local function affordable(cost: number): boolean
	local t = os.clock()
	allowance = math.min(ORDER_ALLOWANCE, allowance + (t - allowanceAt) * ORDER_REFILL)
	allowanceAt = t
	if allowance < cost then
		return false
	end
	allowance -= cost
	return true
end

local function finite(...: any): boolean
	for i = 1, select("#", ...) do
		local n = select(i, ...)
		if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
			return false
		end
	end
	return true
end

local function onOrder(player: Player, kind: any, a: any, b: any, c: any, d: any, e: any, f: any, g: any)
	if player.UserId ~= owner or type(kind) ~= "string" then
		return
	end
	if not affordable(ORDER_COST[kind] or 1) then
		if os.clock() - warnedAt > 5 then
			warnedAt = os.clock()
			notice("Too many orders at once. Give your people a moment.", player)
		end
		return
	end
	if kind == "Play" or kind == "NewTown" then
		chooseTown(kind == "NewTown", a)
	elseif state:GetAttribute("Phase") ~= "Ready" then
		return
	elseif kind == "Speed" and finite(a) and table.find(Colony.SPEEDS, a) then
		Sim.setSpeed(a)
		state:SetAttribute("Speed", a)
	elseif kind == "Place" and type(a) == "string" and finite(b, c, d) then
		local err = placeSite(a, b, c, d)
		if err then
			notice(err, player)
		else
			Metrics.step(Metrics.STEP.Placed)
		end
	elseif kind == "Mark" and finite(a, b, c, d) and nearMap(a, b, c, d) and type(e) == "boolean" then
		if (a - c) ^ 2 + (b - d) ^ 2 > 2 * 160 ^ 2 then
			notice("That area is too large. Mark a smaller box.", player)
			return
		end
		local filter = if type(f) == "string" and table.find(Nodes.FILTERS, f) then f else "All"
		local n, cutOff = Nodes.mark(a, b, c, d, e, filter, if finite(g) then g % (2 * math.pi) else 0, fromStorage)
		if e and cutOff > 0 then
			notice(`Water lies between storage and {if cutOff == n then "everything" else tostring(cutOff) .. " of the " .. n .. " things"} you marked, so villagers may not reach {if n == 1 then "it" else "them"}.`, player)
		end
		if e and n > 0 then
			meetGoal("Gather")
			Metrics.step(Metrics.STEP.Marked)
		end
		if e and n == 0 then
			local what = ({ All = "trees, rocks, iron, berries or mushrooms", Tree = "trees", Stone = "stone", Iron = "iron", Forage = "berries or mushrooms" })[filter]
			notice(`Nothing to gather there. Drag over {what}.`, player)
		end
	elseif kind == "Jobs" and finite(a, b) then
		builderTarget = math.clamp(math.floor(a), 0, 50)
		firewoodTarget = math.clamp(math.floor(b), 0, 999)
		if finite(c, d) then
			toolTarget = math.clamp(math.floor(c), 0, 999)
			clothingTarget = math.clamp(math.floor(d), 0, 999)
		end
		assignRoles()
	elseif kind == "Workers" and finite(a, b) then
		for _, w in buildings do
			if w.id == a and w.complete and isWorkplace(w) then
				w.wanted = math.clamp(math.floor(b), 0, maxWorkers(w))
				assignRoles()
				break
			end
		end
	elseif kind == "PlaceField" and finite(a, b, c, d) then
		local err = placeField(a, b, c, d, player)
		if err then
			notice(err, player)
		else
			Metrics.step(Metrics.STEP.Placed)
		end
	elseif kind == "Road" and type(a) == "string" and finite(b, c, d, e) and ((f == nil and g == nil) or finite(f, g)) then
		local err = RoadWork.place(a, { ax = b, az = c, bx = d, bz = e, cx = f, cz = g })
		if err then
			notice(err, player)
		end
	elseif kind == "RemoveRoad" and finite(a) then
		for _, road in Roads.list do
			if road.id == a then
				notice(RoadWork.remove(road), player)
				break
			end
		end
	elseif kind == "Crop" and finite(a) and type(b) == "string" and Colony.CROPS[b] then
		if not unlocked[b] then
			notice(`The settlement has no {Colony.CROPS[b].name:lower()} seed yet. Get some through trade.`, player)
			return
		end
		for _, w in buildings do
			if w.id == a and w.field then
				(w.field :: Fields.Field).crop = b
				publishWork(w)
				break
			end
		end
	elseif kind == "ToolKind" and finite(a) and type(b) == "string" and Colony.TOOLS[b] then
		local def = Colony.TOOLS[b]
		if def.needs then
			notice(`{def.name} need iron ingots, which arrive with the {def.needs} in a future update.`, player)
			return
		end
		for _, w in buildings do
			if w.id == a and w.complete and w.def.trade == "Blacksmith" then
				w.tool = b
				publishWork(w)
				break
			end
		end
	elseif kind == "ClearMine" and finite(a) then -- only a worked-out one; half its materials come back
		for i, w in buildings do
			if w.id == a and w.spent and w.model then
				standInWay(w, nil);
				(w.model :: Model):Destroy()
				w.model = nil
				w.cancelled = true
				table.remove(buildings, i)
				for res, n in w.def.cost do
					setStock(res, math.floor(n / 2))
				end
				assignRoles()
				notice(`{w.def.name} taken down. Half its materials went back to storage.`, player)
				break
			end
		end
	elseif kind == "Demolish" and finite(a) then
		for _, w in buildings do
			if w.id == a then
				Demolition.order(w, player)
				break
			end
		end
	elseif kind == "RemoveField" and finite(a) then
		for _, w in buildings do
			if w.id == a and w.field then
				removeField(w)
				notice("Field removed. Its land and farmers are free again.", player)
				break
			end
		end
	elseif kind == "Cancel" and finite(a) then
		for i, s in buildings do
			if s.id == a and not s.complete then
				for res, n in s.delivered do
					setStock(res, n)
				end
				standInWay(s, nil)
				if s.model then
					s.model:Destroy()
				end
				s.model = nil
				s.cancelled = true
				Mining.claim(s, false)
				table.remove(buildings, i)
				notice("Build site cancelled. Delivered materials went back to storage.", player)
				break
			end
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Start

local function assetFactory(): any
	local module = ServerStorage:WaitForChild("Tools"):WaitForChild("AssetFactory")
	return (require :: any)(module)
end

function ColonyService.start(worldData: any)
	world = worldData
	factory = assetFactory()

	state = Instance.new("Folder")
	state.Name = "ColonyState"
	remote = Instance.new("RemoteEvent")
	remote.Name = "ColonyRemote"
	remote.Parent = ReplicatedStorage
	remote.OnServerEvent:Connect(onOrder)

	-- Building templates for the client placement preview.
	templates = Instance.new("Folder")
	templates.Name = "BuildTemplates"
	for asset, def in Colony.Buildings do
		if def.kind ~= "Field" then -- fields are dragged out, with no model to preview
			local model = factory.build(asset, CFrame.identity, 1)
			model.Name = asset
			-- How far the building and its goods reach on each side, so the preview can stand it beside a road.
			local front, back, left, right = def.depthM / 2, def.depthM / 2, def.widthM / 2, def.widthM / 2
			for _, s in Layout.of(model, def.widthM, def.depthM).solids do
				front, back = math.max(front, s.z + s.halfD), math.max(back, s.halfD - s.z)
				left, right = math.max(left, s.halfW - s.x), math.max(right, s.x + s.halfW)
			end
			model:SetAttribute("FrontM", front)
			model:SetAttribute("BackM", back)
			model:SetAttribute("LeftM", left)
			model:SetAttribute("RightM", right)
			model.Parent = templates
		end
	end
	templates.Parent = ReplicatedStorage

	local old = workspace:FindFirstChild("Colony")
	if old then
		old:Destroy()
	end
	root = Instance.new("Folder")
	root.Name = "Colony"
	root.Parent = workspace
	buildingsFolder = Instance.new("Folder")
	buildingsFolder.Name = "Buildings"
	buildingsFolder.Parent = root
	villagersFolder = Instance.new("Folder")
	villagersFolder.Name = "Villagers"
	villagersFolder.Parent = root

	-- Paused until a player presses Play.
	Sim.setSpeed(0)
	state:SetAttribute("Speed", 0)
	state:SetAttribute("Month", 0)

	local worldRoot = workspace:WaitForChild("World")
	Nav.init(world)
	Roads.init(world.SizeM, root)
	Sim.speedAt = Roads.speedAt
	local forage = Nodes.init(world, worldRoot, root, factory)

	conditions = StartingConditions.DEFAULT
	local stored = worldRoot:GetAttribute("StartingConditions")
	if type(stored) == "string" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, stored)
		if ok then
			conditions = StartingConditions.validate(decoded)
		end
	end
	for _, res in Colony.RESOURCES do
		setStock(res, 0)
	end
	for _, crop in Colony.CROP_ORDER do
		setStock(crop, 0)
	end
	for pile in Tooling.kindOf do
		setStock(pile, 0)
	end
	state:SetAttribute("Phase", "Loading")
	state.Parent = ReplicatedStorage

	Players.PlayerRemoving:Connect(ownerLeft)
	Players.PlayerAdded:Connect(playerJoined)
	for _, p in Players:GetPlayers() do
		task.spawn(playerJoined, p)
	end
	game:BindToClose(function()
		present = false
		ColonyService.save()
	end)
	task.spawn(function()
		while true do
			task.wait(SettlementStore.AUTOSAVE_S)
			ColonyService.save()
		end
	end)
	-- Hook for tests, in Studio only. No client could reach it in ServerStorage, but the published game has no use for it.
	if not RunService:IsStudio() then
		return
	end
	local qa = Instance.new("BindableFunction")
	qa.Name = "ColonyQA"
	qa.OnInvoke = function(command: string, arg: any, amount: any): any
		if command == "UnlockCrop" then
			return ColonyService.unlockCrop(arg, "bought through trade")
		elseif command == "Unlocked" then
			return unlockedList()
		elseif command == "Stock" then -- adds `amount` of a resource
			setStock(arg, amount)
			return stock[arg]
		elseif command == "Wear" then -- leaves everyone's tool and clothes `arg` months of wear
			for _, v in villagers do
				v.tool, v.clothes = if v.adult then arg else 0, arg
				publishGear(v)
			end
			return #villagers
		elseif command == "Grow" then -- a big town for performance tests: `arg` finished houses with a family of five each
			local built = 0
			local site = world.StartSite
			for i = 1, 4000 do
				if built >= arg then
					break
				end
				local a, d = i * 2.4, 14 + math.sqrt(i) * 4 -- a spiral of spots around the start site
				local x, z = site.x + math.cos(a) * d, site.z + math.sin(a) * d
				if not claimGround("ThatchHouse", x, z, a) then
					built += 1
					local h = newHousehold(uid(), SURNAMES[built % #SURNAMES + 1])
					for k = 1, 5 do
						spawnVillager(h, true, Vector3.new(x + k - 3, 0, z + 5), nil, if k % 2 == 1 then "Male" else "Female")
					end
					addBuilding("ThatchHouse", x, z, a, true)
				end
			end
			assignRoles()
			return built
		elseif command == "Clipping" then -- who is inside something solid now, other than on the way through an entrance
			local out = {}
			for _, v in villagers do
				local p = here(v)
				local what: string? = nil
				for _, b in buildings do
					local l = b.layout
					if not l or (b.x - p.X) ^ 2 + (b.z - p.Z) ^ 2 > 400 then
						continue
					end
					local at = toBuilding(b, p)
					if math.abs(at.X) < b.w / 2 and math.abs(at.Z) < b.d / 2 then
						if not b.complete or math.abs(at.X - l.x) > l.width / 2 + (if b.def.pierM then 0.1 else 0) or (at.Z < l.inside - 0.05 and not b.def.pierM) then -- a pier is reached through its hut
							what = b.asset .. (if b.complete then "" else " site")
						end
					elseif b.complete then
						for _, s in l.solids do
							if math.abs(at.X - s.x) < s.halfW and math.abs(at.Z - s.z) < s.halfD then
								what = b.asset .. " goods"
							end
						end
					end
				end
				local node = Nodes.touching(p.X, p.Z)
				if what or node then
					table.insert(out, { name = v.name, what = what or (node :: Nodes.Node).kind, task = v.model:GetAttribute("Task"), x = r2(p.X), z = r2(p.Z) })
				end
			end
			return out
		elseif command == "NavStats" then -- since last asked
			local stats = table.clone(Nav.stats)
			for k in Nav.stats do
				Nav.stats[k] = 0
			end
			return stats
		elseif command == "Metrics" then -- the analytics events so far (Studio only)
			return table.concat(Metrics.recent, "\n")
		elseif command == "Snapshot" then
			return HttpService:JSONEncode(snapshotTown())
		elseif command == "Finished" then -- a finished `arg` near the start site, wherever the ground is free; true if placed
			local site = world.StartSite
			for i = 1, 600 do
				local a, d = i * 2.4, 20 + math.sqrt(i) * 5
				local x, z = site.x + math.cos(a) * d, site.z + math.sin(a) * d
				if not claimGround(arg, x, z, a) then
					addBuilding(arg, x, z, a, true)
					assignRoles()
					return true
				end
			end
			return false
		elseif command == "KeepSave" then -- true: saves leave the stored town alone, so a test can't change it
			state:SetAttribute("QAKeepSave", arg == true)
			return arg == true
		elseif command == "Save" then
			ColonyService.save()
			return state:GetAttribute("SaveState")
		end
		return nil
	end
	qa.Parent = ServerStorage
	print(`[ColonyService] Land ready: {forage} forage spots, {Nodes.count()} gatherable nodes.`)
end

return ColonyService
