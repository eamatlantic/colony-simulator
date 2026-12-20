--!strict
-- Colony rules shared by server and client: buildable structures, costs, rates and the calendar.
-- Distances are metres, durations are game seconds at 1× speed. Tune balance here only.

export type Cost = { [string]: number }
export type BuildingDef = {
	name: string,
	kind: "House" | "Storage",
	cost: Cost,
	work: number, -- builder-seconds to finish once materials are on site
	widthM: number,
	depthM: number,
	residents: number?, -- houses only
	buildable: boolean, -- shown in the build menu
	blurb: string,
}

local Colony = {}

Colony.RESOURCES = table.freeze({ "Food", "Logs", "Stone", "Iron", "Firewood", "Tools" })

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
Colony.BIRTH_CHANCE_PER_MONTH = 0.22 -- per house with two adults and a free bed, while fed
Colony.WALK_SPEED_M = 2.4 -- villagers stroll a little faster than life so the opening keeps moving
Colony.CARRY = 10 -- units per trip
Colony.HOME_PANTRY = 30 -- food a household keeps at home; fetched from storage when it runs low
Colony.HOME_FIREWOOD = 10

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

Colony.BUILD_ORDER = table.freeze({ "ThatchHouse", "StoneHouse", "StorageHut", "Storehouse" })

function Colony.monthName(month: number): string
	local m = math.floor(month) % 12
	local parts = { "Early", "Mid", "Late" }
	return parts[m % 3 + 1] .. " " .. Colony.SEASONS[m // 3 + 1]
end

function Colony.season(month: number): string
	return Colony.SEASONS[(math.floor(month) % 12) // 3 + 1]
end

return table.freeze(Colony)
