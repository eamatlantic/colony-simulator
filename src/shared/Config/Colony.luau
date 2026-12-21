--!strict
-- Colony rules shared by server and client: buildable structures, costs, rates and the calendar.
-- Distances are metres, durations are game seconds at 1× speed. Tune balance here only.

export type Cost = { [string]: number }
export type BuildingDef = {
	name: string,
	kind: "House" | "Storage" | "Work" | "Field",
	cost: Cost,
	work: number, -- builder-seconds to finish once materials are on site
	widthM: number,
	depthM: number,
	residents: number?, -- houses only
	trade: string?, -- workplaces: the job its workers do (Colony.TRADES)
	workers: number?, -- workplaces: most workers it takes
	radiusM: number?, -- workplaces: how far from the door its workers go
	pierM: number?, -- how much of its depth is pier: that end must stand over water, the door end on land (see Shared.Waterside)
	mines: string?, -- mining huts: the kind of deposit ("Stone" or "Iron") it must stand beside (see Colony.MINE)
	buildable: boolean, -- shown in the build menu (see Colony.BUILD_CATEGORIES)
	blurb: string,
}

local Colony = {}

Colony.RESOURCES = table.freeze({ "Food", "Logs", "Stone", "Iron", "Firewood", "Leather", "Tools", "Clothing" })
-- Food is stored by kind: each crop under its own name (Colony.CROP_ORDER), and everything else
-- (forage, fish, venison) as "Food". ColonyState's "Food" attribute is the total of all of them and
-- "OtherFood" is the plain "Food" pile; the HUD shows the total, the Stores window each kind.

-- Calendar: twelve months, Early/Mid/Late of each season, starting in Early Spring of Year 1.
Colony.SECONDS_PER_MONTH = 120
Colony.SEASONS = table.freeze({ "Spring", "Summer", "Autumn", "Winter" })
Colony.SPEEDS = table.freeze({ 0, 1, 2, 5 })

-- People
Colony.FOOD_PER_ADULT_MONTH = 6
Colony.FOOD_PER_CHILD_MONTH = 4
Colony.FIREWOOD_PER_HOUSE_WINTER_MONTH = 3
Colony.STARVING_MONTHS_TO_DIE = 2
Colony.CHILD_MONTHS = 6 -- a newborn starts work after exactly six months (release plan)
Colony.BIRTH_CHANCE_PER_MONTH = 0.25 -- per married couple of child-bearing age with a home and a free bed, while fed

-- Life cycle, in years of age. A child ages 2 years a month and is grown at 12 (CHILD_MONTHS); an
-- adult ages 1 year a month. Tuned by simulation: two new houses a year make a town grow slowly,
-- and one that never builds dwindles over about eight years.
Colony.LIFE = table.freeze({
	startYears = table.freeze({ 18, 30 }), -- the first settlers
	marry = table.freeze({ 16, 50 }),
	marryGap = 15, -- most years between a couple
	lastBirth = 45, -- the mother's age
	birthGapMonths = 5,
	elder = 60, -- from here on, old age can kill: 2% a month, and 1% more each year
	oldest = 85,
})

function Colony.ageYears(months: number): number
	local grown = Colony.CHILD_MONTHS
	return math.floor(if months <= grown then months * 12 / grown else 12 + months - grown)
end

-- Chance of dying of old age this month.
function Colony.oldAgeChance(years: number): number
	if years < Colony.LIFE.elder then
		return 0
	end
	return if years >= Colony.LIFE.oldest then 1 else (years - Colony.LIFE.elder + 2) * 0.01
end
-- Most of each a settlement may hold. Far beyond ordinary play: they keep a modified client that sends
-- orders by the thousand from choking the server or outgrowing the save.
Colony.LIMITS = table.freeze({ sites = 40, fields = 60, buildings = 500, roads = 300, roadMetres = 2500 })
Colony.WALK_SPEED_M = 2.4 -- villagers stroll a little faster than life so the opening keeps moving
Colony.CARRY = 10 -- units per trip
Colony.HOME_PANTRY = 30 -- food a household keeps at home; fetched from storage when it runs low
Colony.HOME_FIREWOOD = 10

-- Tools and clothing. Everyone owns one set of clothes and every adult one tool. Both wear out with
-- time and people fetch a replacement from storage themselves. Without a tool all work is slower; how
-- long a tool lasts and how well it works depends on what it is made of (Colony.TOOLS).
-- Without warm clothes winter work is slower, the home burns more firewood, and a family with no fire
-- freezes a month sooner.
Colony.GEAR = table.freeze({
	clothingMonths = 12,
	startMonths = table.freeze({ 6, 12 }), -- wear left on what the first settlers arrive with
	noToolWork = 1.5, -- work takes this many times as long
	noClothesWork = 1.25, -- in winter
	noClothesFirewood = 1, -- extra a month for a home where someone has no warm clothes
	clothedCold = 0.7, -- how much of a month's cold a fully clothed family feels
})

-- Gathering marked nodes: work seconds per cycle and what one cycle yields.
Colony.NODES = table.freeze({
	Tree = table.freeze({ work = 12, resource = "Logs", yield = 4, cycles = 2 }),
	Stone = table.freeze({ work = 10, resource = "Stone", yield = 5, cycles = 20 }),
	Iron = table.freeze({ work = 12, resource = "Iron", yield = 3, cycles = 15 }),
	Berries = table.freeze({ work = 6, resource = "Food", yield = 10, cycles = 2, regrowMonths = 2 }),
	Mushrooms = table.freeze({ work = 5, resource = "Food", yield = 8, cycles = 1, regrowMonths = 2 }),
})
Colony.FORAGE_COUNT = 90
Colony.FORAGE_RING_M = table.freeze({ 14, 110 }) -- spawn distance from the start site

-- Workplaces. Each trade's worker walks out from their building, works one cycle and carries what it
-- yields to the nearest store. Yields go straight into the colony stock (fish and venison are Food).
Colony.TRADES = table.freeze({
	Gatherer = table.freeze({ title = "Gatherer", plural = "Gatherers" }),
	Hunter = table.freeze({ title = "Hunter", plural = "Hunters" }),
	Fisher = table.freeze({ title = "Fisherman", plural = "Fishermen" }),
	Woodcutter = table.freeze({ title = "Woodcutter", plural = "Woodcutters" }),
	Farmer = table.freeze({ title = "Farmer", plural = "Farmers" }),
	Miner = table.freeze({ title = "Miner", plural = "Miners" }),
	Blacksmith = table.freeze({ title = "Blacksmith", plural = "Blacksmiths" }),
	Tailor = table.freeze({ title = "Tailor", plural = "Tailors" }),
})
Colony.GATHERER_FORAGE = 10 -- berry bushes and mushroom patches a new gatherer's hut seeds in its woods
-- Seconds, yield per deer, and how a trip goes: hunters search the whole map for the nearest deer, then
-- keep hunting that herd (deer within `followM`) until they have `perTrip`, and carry it all home.
Colony.HUNT = table.freeze({ stalk = 8, dress = 6, food = 18, leather = 2, perTrip = 3, followM = 60 })
Colony.DEER_REGROW_MONTHS = 2 -- each herd gains back one deer this often, up to its first size
Colony.FISH = table.freeze({ work = 24, food = 8 })
-- Crafting trades: the worker fetches the inputs from storage, works at their building and carries
-- the output back, until storage holds the amount set in Jobs. Numbers are per trip.
export type Recipe = { inputs: { { any } }, output: string, amount: number, work: number, doing: string, made: string }
Colony.RECIPES = table.freeze({
	Woodcutter = table.freeze({ inputs = { { "Logs", 2 } }, output = "Firewood", amount = 8, work = 10, doing = "Splitting firewood", made = "firewood split and stored" }),
	Tailor = table.freeze({ inputs = { { "Leather", 4 } }, output = "Clothing", amount = 2, work = 22, doing = "Sewing clothes", made = "clothes made" }),
} :: { [string]: Recipe })
-- The blacksmith makes one kind of tool at a time, picked in the smithy's tool menu. `recipe.output` is
-- the pile in storage ("Tools" is the iron ore kind, the only one there used to be) and `count` the
-- ColonyState attribute with its size; the "Tools" attribute is all kinds together. People take the
-- best kind there is. `workTime` is how long work takes with it, against 1 for iron ore tools.
-- `needs` locks a kind until that building exists: drop it once something puts IronIngots in storage.
export type ToolDef = { name: string, from: string, months: number, workTime: number, count: string, blurb: string, needs: string?, recipe: Recipe }
Colony.TOOLS = table.freeze({
	Stone = table.freeze({
		name = "Stone tools",
		from = "Wood + stone",
		months = 8,
		workTime = 1.15,
		count = "StoneTools",
		blurb = "Lasts 8 months. Work takes 15% longer.",
		recipe = table.freeze({ inputs = { { "Stone", 4 }, { "Logs", 2 } }, output = "StoneTools", amount = 2, work = 18, doing = "Forging stone tools", made = "tools made" }),
	}),
	Iron = table.freeze({
		name = "Iron tools",
		from = "Wood + iron ore",
		months = 12,
		workTime = 1,
		count = "OreTools",
		blurb = "Lasts 12 months. Work at full speed.",
		recipe = table.freeze({ inputs = { { "Iron", 2 }, { "Logs", 2 } }, output = "Tools", amount = 2, work = 24, doing = "Forging iron tools", made = "tools made" }),
	}),
	Ingot = table.freeze({
		name = "Fine tools",
		from = "Wood + iron ingot",
		months = 20,
		workTime = 0.85,
		count = "IngotTools",
		blurb = "Lasts 20 months. Work is 15% quicker.",
		needs = "Smelter",
		recipe = table.freeze({ inputs = { { "IronIngots", 2 }, { "Logs", 2 } }, output = "IngotTools", amount = 2, work = 28, doing = "Forging fine tools", made = "tools made" }),
	}),
} :: { [string]: ToolDef })
Colony.TOOL_ORDER = table.freeze({ "Stone", "Iron", "Ingot" }) -- worst to best
Colony.DEFAULT_TOOL = "Iron"

-- Mining huts. One stands within `reachM` of a deposit, and `clearM` clear of it. Its miners take the
-- rock itself first (what is left of Colony.NODES' yield) and then go on below ground, where each
-- deposit holds `under` more. Per trip: `work` seconds for `amount`.
export type MineDef = { under: number, amount: number, work: number }
Colony.MINE = table.freeze({
	reachM = 5,
	clearM = 1.9,
	Stone = table.freeze({ under = 2000, amount = 10, work = 14 } :: MineDef),
	Iron = table.freeze({ under = 1000, amount = 6, work = 16 } :: MineDef),
})
Colony.DEFAULT_TOOL_TARGET = 20
Colony.DEFAULT_CLOTHING_TARGET = 20
Colony.DEFAULT_FIREWOOD_TARGET = 200 -- the woodcutter keeps splitting until storage holds this much
Colony.LABOURER_FIREWOOD = 60 -- with no woodcutter, labourers split firewood only up to this

-- Crop fields. The player drags a field out (sized in whole 2 m plots, rows along the longer side).
-- Fields are free. Trees and forage inside are marked for clearing and the field waits until they
-- are gone. Farmers till bare plots any month but winter, plant the field's crop while it can still
-- ripen before the frost, harvest ripe plots and carry the crop to storage under its own name.
-- Unharvested crops die at the frost. Months count from Early Spring (0) to Late Winter (11).
-- A crop can only be planted once the settlement has its seed: starting seeds
-- (StartingConditions.StartingSeeds) and seed bought through trade unlock it for good, saved with
-- the settlement.
export type CropDef = { name: string, growMonths: number, yield: number, blurb: string }
Colony.CROPS = table.freeze({
	Wheat = table.freeze({ name = "Wheat", growMonths = 5, yield = 10, blurb = "Slow, but the best yield. Plant in spring." }),
	Cabbage = table.freeze({ name = "Cabbage", growMonths = 3, yield = 7, blurb = "Quick to grow. Two crops a year if planted early." }),
	Beans = table.freeze({ name = "Beans", growMonths = 4, yield = 8, blurb = "Grown up stakes. A steady middle choice." }),
} :: { [string]: CropDef })
Colony.CROP_ORDER = table.freeze({ "Wheat", "Cabbage", "Beans" })
Colony.FIELD = table.freeze({
	plotM = 2, -- each plot is 2 x 2 m
	minM = 4,
	maxM = 20,
	plotsPerFarmer = 16, -- a field takes one farmer per this many plots, up to maxFarmers
	maxFarmers = 6,
	frostMonth = 9, -- Early Winter: anything still in the ground dies
	tillWork = 3, -- seconds per plot
	plantWork = 2,
	harvestWork = 3,
	harvestLoad = 20, -- a farmer harvests plots until carrying this much, then takes it to storage
})

-- Snaps a dragged box (metres) to whole plots on the world grid and clamps it to the allowed size.
-- Returns the field's centre and size in metres.
function Colony.fieldRect(ax: number, az: number, bx: number, bz: number): (number, number, number, number)
	local f = Colony.FIELD
	local function axis(a: number, b: number): (number, number)
		local lo = math.floor(math.min(a, b) / f.plotM) * f.plotM
		local hi = math.ceil(math.max(a, b) / f.plotM) * f.plotM
		local size = math.clamp(hi - lo, f.minM, f.maxM)
		if a > b then
			lo = math.ceil(a / f.plotM) * f.plotM - size -- grow away from where the drag started
		end
		return lo + size / 2, size
	end
	local cx, w = axis(ax, bx)
	local cz, d = axis(az, bz)
	return cx, cz, w, d
end

function Colony.fieldFarmers(w: number, d: number): number
	local f = Colony.FIELD
	local plots = (w / f.plotM) * (d / f.plotM)
	return math.clamp(math.ceil(plots / f.plotsPerFarmer), 1, f.maxFarmers)
end

-- First-year goals, in the order they are shown. ColonyService decides when each is met
-- (checkGoals); GoalsController shows them, with `how` under the first one still open.
export type Goal = { id: string, title: string, how: string }
Colony.GOALS = table.freeze({
	table.freeze({ id = "Gather", title = "Mark something to gather", how = "Open Gather, choose Trees or Stone, and drag a box over some. Villagers only gather what you mark." }),
	table.freeze({ id = "Food", title = "Bring in your own food", how = "Open Build, then Food. Place a crop field, a gatherer's hut, a hunter's cabin or a fisherman's hut, and see that someone works there. Met when the first food reaches storage." }),
	table.freeze({ id = "Homes", title = "Build more homes", how = "Open Build, then Housing. Every family needs a home before winter, and couples only marry when a house is empty." }),
	table.freeze({ id = "Firewood", title = "Put a woodcutter to work", how = "Open Build, then Resources. The woodcutter splits logs into the firewood your homes burn in winter." }),
	table.freeze({ id = "Winter", title = "Bring everyone through winter", how = "Reach spring without anyone starving or freezing. Have this in store when winter begins:" }),
} :: { Goal })
Colony.WINTER_FOOD_MONTHS = 3 -- the food the Winter goal tells the player to store

Colony.STARTING_BUILDING = "StorageBarn"
Colony.DEFAULT_BUILDERS = 3

Colony.Buildings = table.freeze({
	ThatchHouse = table.freeze({
		name = "Thatch House",
		kind = "House",
		cost = table.freeze({ Logs = 16, Stone = 4 }),
		work = 45,
		widthM = 5,
		depthM = 6,
		residents = 5,
		buildable = true,
		blurb = "Wattle and thatch home for one family.",
	}),
	StoneHouse = table.freeze({
		name = "Stone House",
		kind = "House",
		cost = table.freeze({ Logs = 10, Stone = 30 }),
		work = 80,
		widthM = 6,
		depthM = 7,
		residents = 6,
		buildable = true,
		blurb = "Warm stone home for a larger family.",
	}),
	StorageHut = table.freeze({
		name = "Storage Hut",
		kind = "Storage",
		cost = table.freeze({ Logs = 12 }),
		work = 30,
		widthM = 4,
		depthM = 4,
		buildable = true,
		blurb = "Small drop-off point for goods.",
	}),
	Storehouse = table.freeze({
		name = "Storehouse",
		kind = "Storage",
		cost = table.freeze({ Logs = 20, Stone = 20 }),
		work = 70,
		widthM = 4,
		depthM = 8,
		buildable = true,
		blurb = "Stone store. Labourers drop goods at the nearest store.",
	}),
	CropField = table.freeze({
		name = "Crop Field",
		kind = "Field",
		cost = table.freeze({}),
		work = 0,
		widthM = 10, -- the player sets the real size when dragging it out (Colony.fieldRect)
		depthM = 10,
		trade = "Farmer",
		workers = 6,
		buildable = true,
		blurb = "Drag out a field from 4 x 4 m up to 20 x 20 m, in the direction you want its rows. Trees inside are cut first. Farmers till it, plant your chosen crop in spring, and harvest it before the winter frost.",
	}),
	GathererHut = table.freeze({
		name = "Gatherer's Hut",
		kind = "Work",
		cost = table.freeze({ Logs = 14 }),
		work = 35,
		widthM = 4,
		depthM = 4,
		trade = "Gatherer",
		workers = 3,
		radiusM = 30,
		buildable = true,
		blurb = "Gatherers pick berries and mushrooms in the woods around it, for food. Build it near trees.",
	}),
	HunterCabin = table.freeze({
		name = "Hunter's Cabin",
		kind = "Work",
		cost = table.freeze({ Logs = 18, Stone = 4 }),
		work = 45,
		widthM = 4,
		depthM = 5,
		trade = "Hunter",
		workers = 2,
		radiusM = 0, -- hunters go wherever the deer are
		buildable = true,
		blurb = "Hunters go out in search of deer, however far, and bring back venison and leather. Herds slowly recover.",
	}),
	FishermanHut = table.freeze({
		name = "Fisherman's Hut",
		kind = "Work",
		cost = table.freeze({ Logs = 16, Stone = 4 }),
		work = 40,
		widthM = 4,
		depthM = 6,
		trade = "Fisher",
		workers = 2,
		radiusM = 0,
		pierM = 2.4,
		buildable = true,
		blurb = "Fishermen fish from its pier for food all year. Build it on the bank of a river or pond: the hut on land, the pier over the water.",
	}),
	Woodcutter = table.freeze({
		name = "Woodcutter",
		kind = "Work",
		cost = table.freeze({ Logs = 12, Stone = 6 }),
		work = 35,
		widthM = 5,
		depthM = 3,
		trade = "Woodcutter",
		workers = 1,
		radiusM = 0,
		buildable = true,
		blurb = "The woodcutter fetches logs from storage, splits them into firewood here and carries it back. Keeps going until storage holds the firewood amount set in Jobs.",
	}),
	StoneMine = table.freeze({
		name = "Stone Mining Hut",
		kind = "Work",
		cost = table.freeze({ Logs = 24, Stone = 10 }),
		work = 60,
		widthM = 5,
		depthM = 4,
		trade = "Miner",
		workers = 3,
		radiusM = 0,
		mines = "Stone",
		buildable = true,
		blurb = "Goes right beside a stone deposit. Its miners take the rock, then the stone deep below it: about twenty times what gathering by hand gives.",
	}),
	IronMine = table.freeze({
		name = "Iron Mining Hut",
		kind = "Work",
		cost = table.freeze({ Logs = 28, Stone = 14 }),
		work = 70,
		widthM = 5,
		depthM = 4,
		trade = "Miner",
		workers = 3,
		radiusM = 0,
		mines = "Iron",
		buildable = true,
		blurb = "Goes right beside an iron deposit. Its miners take the ore, then the seam deep below it: about twenty times what gathering by hand gives.",
	}),
	Blacksmith = table.freeze({
		name = "Blacksmith",
		kind = "Work",
		cost = table.freeze({ Logs = 16, Stone = 24 }),
		work = 70,
		widthM = 5,
		depthM = 5,
		trade = "Blacksmith",
		workers = 2,
		radiusM = 0,
		buildable = true,
		blurb = "The blacksmith makes tools from wood and either stone or iron ore: click the finished smithy and open its tool menu to choose. Tools wear out, and people without one work much slower.",
	}),
	Tailor = table.freeze({
		name = "Tailor",
		kind = "Work",
		cost = table.freeze({ Logs = 20, Stone = 6 }),
		work = 55,
		widthM = 4,
		depthM = 5,
		trade = "Tailor",
		workers = 2,
		radiusM = 0,
		buildable = true,
		blurb = "The tailor fetches leather from storage and sews warm clothes. Clothes wear out in a year, and people without them suffer in winter. Hunters bring in leather.",
	}),
	StorageBarn = table.freeze({
		name = "Storage Barn",
		kind = "Storage",
		cost = table.freeze({ Logs = 40, Stone = 20 }),
		work = 120,
		widthM = 10,
		depthM = 14,
		buildable = false,
		blurb = "The settlers' first store, stocked from the wagons.",
	}),
} :: { [string]: BuildingDef })

-- Roads. The player draws them piece by piece, straight or curved; builders lay them two metres at a
-- time, and people walk `speed` times as fast on a finished one. Costs are per metre, rounded up, and
-- each kind takes more than the one before.
-- `needs` is the building a road waits for: it can't be ordered until that exists, though towns that
-- already have one keep it. Drop `needs` and set the real costs then (docs/RESOURCE_CATALOG.md).
export type RoadDef = { name: string, speed: number, widthM: number, cost: Cost, work: number, material: string, blurb: string, needs: string? }
Colony.ROADS = table.freeze({
	DirtRoad = table.freeze({ name = "Dirt Road", speed = 1.15, widthM = 2.2, cost = table.freeze({}), work = 1, material = "PackedDirt", blurb = "A trodden track. It only takes digging." }),
	CobbleRoad = table.freeze({ name = "Cobble Road", speed = 1.3, widthM = 2.6, cost = table.freeze({ Stone = 1 }), work = 1.5, material = "StoneMasonry", blurb = "Field stones set in earth." }),
	BrickRoad = table.freeze({ name = "Brick Road", speed = 1.45, widthM = 2.6, cost = table.freeze({ Stone = 1, Firewood = 1 }), work = 2, material = "RoadBrick", blurb = "Baked bricks between stone kerbs.", needs = "Brickworks" }),
	PavedRoad = table.freeze({ name = "Paved Road", speed = 1.6, widthM = 3, cost = table.freeze({ Stone = 2.5 }), work = 2.5, material = "RoadPaving", blurb = "Cut slabs between stone kerbs. The fastest road there is.", needs = "Stonemason" }),
} :: { [string]: RoadDef })
Colony.ROAD = table.freeze({ stepM = 2, minM = 2, maxM = 60 }) -- length of one laid stretch, and of one drawn piece

-- What `metres` of a road cost.
function Colony.roadCost(kind: string, metres: number): Cost
	local cost = {}
	for res, n in Colony.ROADS[kind].cost do
		cost[res] = math.ceil(n * metres - 0.001)
	end
	return cost
end

-- Categories under the Build button in the build bar. Opening one closes the others; key is its
-- shortcut. Every new buildable building goes in one of these (add a category if none fits).
export type BuildCategory = { name: string, key: string, tip: string, items: { string } }
Colony.BUILD_CATEGORIES = table.freeze({
	table.freeze({ name = "Housing", key = "One", tip = "Homes for your families (1)", items = table.freeze({ "ThatchHouse", "StoneHouse" }) }),
	table.freeze({ name = "Storage", key = "Two", tip = "Stores where goods are dropped off (2)", items = table.freeze({ "StorageHut", "Storehouse" }) }),
	table.freeze({ name = "Food", key = "Three", tip = "Workplaces that bring in food (3)", items = table.freeze({ "CropField", "GathererHut", "HunterCabin", "FishermanHut" }) }),
	table.freeze({ name = "Resources", key = "Four", tip = "Workplaces that dig up raw materials and turn them into goods (4)", items = table.freeze({ "Woodcutter", "StoneMine", "IronMine", "Blacksmith", "Tailor" }) }),
	table.freeze({ name = "Roads", key = "Five", tip = "Roads people walk faster on (5)", items = table.freeze({ "DirtRoad", "CobbleRoad", "BrickRoad", "PavedRoad" }) }),
} :: { BuildCategory })

function Colony.monthName(month: number): string
	local m = math.floor(month) % 12
	local parts = { "Early", "Mid", "Late" }
	return parts[m % 3 + 1] .. " " .. Colony.SEASONS[m // 3 + 1]
end

function Colony.season(month: number): string
	return Colony.SEASONS[(math.floor(month) % 12) // 3 + 1]
end

return table.freeze(Colony)
