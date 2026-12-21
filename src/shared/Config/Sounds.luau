--!strict
-- Every sound in the game: its uploaded asset id and how loud it plays. All of them are made from
-- scratch by audio/make_sounds.py; the files are in audio/export under the same names.
-- An id of 0 means not uploaded yet, and that sound is skipped.

export type Sound = { id: number, volume: number }

local function s(id: number, volume: number): Sound
	return table.freeze({ id = id, volume = volume })
end

local Sounds = {}

Sounds.LIST = table.freeze({
	amb_breeze = s(0, 0.5),
	amb_winter = s(0, 0.7),
	amb_birds = s(0, 0.6),
	amb_crickets = s(0, 0.25),
	amb_river = s(0, 1.0),
	chop_1 = s(0, 0.7),
	chop_2 = s(0, 0.7),
	chop_3 = s(0, 0.7),
	pick_1 = s(0, 0.5),
	pick_2 = s(0, 0.5),
	pick_3 = s(0, 0.5),
	hammer_1 = s(0, 0.55),
	hammer_2 = s(0, 0.55),
	hammer_3 = s(0, 0.55),
	anvil_1 = s(0, 0.45),
	anvil_2 = s(0, 0.45),
	rustle_1 = s(0, 0.6),
	rustle_2 = s(0, 0.6),
	dig_1 = s(0, 0.7),
	dig_2 = s(0, 0.7),
	splash_1 = s(0, 0.6),
	splash_2 = s(0, 0.6),
	treefall = s(0, 0.9),
	ui_click = s(0, 0.35),
	ui_window = s(0, 0.5),
	ui_place = s(0, 0.6),
	ui_refuse = s(0, 0.5),
	news = s(0, 0.4),
	good_news = s(0, 0.5),
	goal = s(0, 0.6),
	bell = s(0, 0.5),
	music_hearth = s(0, 0.45),
	music_meadow = s(0, 0.45),
} :: { [string]: Sound })

-- What each kind of work sounds like: the sounds to pick from, and one hit every `every` swings.
export type Work = { sounds: { string }, every: number }
local function w(sounds: { string }, every: number): Work
	return table.freeze({ sounds = sounds, every = every })
end

-- Matched against the start of a villager's Task.
Sounds.WORK = table.freeze({
	{ "Felling", w({ "chop_1", "chop_2", "chop_3" }, 1) },
	{ "Splitting", w({ "chop_1", "chop_2", "chop_3" }, 1) },
	{ "Quarrying", w({ "pick_1", "pick_2", "pick_3" }, 1) },
	{ "Building", w({ "hammer_1", "hammer_2", "hammer_3" }, 1) },
	{ "Forging", w({ "anvil_1", "anvil_2" }, 1) },
	{ "Gathering", w({ "rustle_1", "rustle_2" }, 2) },
	{ "Harvesting", w({ "rustle_1", "rustle_2" }, 2) },
	{ "Sewing", w({ "rustle_1", "rustle_2" }, 4) },
	{ "Tilling", w({ "dig_1", "dig_2" }, 1) },
	{ "Planting", w({ "dig_1", "dig_2" }, 2) },
	{ "Fishing", w({ "splash_1", "splash_2" }, 5) },
} :: { { any } })

-- How loud each nature loop is in each season (times the volume above).
Sounds.SEASONS = table.freeze({
	Spring = { amb_breeze = 0.8, amb_birds = 1 },
	Summer = { amb_breeze = 0.6, amb_birds = 0.8, amb_crickets = 1 },
	Autumn = { amb_breeze = 1, amb_birds = 0.3, amb_crickets = 0.4 },
	Winter = { amb_winter = 1 },
} :: { [string]: { [string]: number } })

-- Studs from the camera (listener) to volume: full up close, a murmur across the village.
Sounds.WORK_FALLOFF = table.freeze({ [50] = 1, [110] = 0.6, [200] = 0.25, [320] = 0.07, [420] = 0 } :: { [number]: number })
Sounds.RIVER_FALLOFF = table.freeze({ [50] = 1, [120] = 0.55, [220] = 0.2, [340] = 0 } :: { [number]: number })

return table.freeze(Sounds)
