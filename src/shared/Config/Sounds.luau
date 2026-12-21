--!strict
-- Every sound in the game: which uploaded file it is in and how loud it plays. They are made
-- from scratch by audio/make_sounds.py, with the files in audio/export under the same names, except the
-- axe on trees and on firewood and the building hammer: audio/cut_recordings.py cuts those from recordings that are not kept in the repo.
-- Short sounds share a file ("sheet") and play a slice of it; the script's `sheets` step prints the slices.

-- Uploaded asset ids. 0 means not uploaded yet, and its sounds are skipped.
-- To change the music, upload another file and put its id here.
local FILES = {
	sheet_work = 138150415249421,
	sheet_interface = 104858743648137,
	sheet_axe = 124293900396830,
	sheet_split = 98589099187072,
	sheet_peg = 74703425684968,
	amb_breeze = 114557638794586,
	amb_winter = 133798689223729,
	amb_birds = 131741925129579,
	amb_crickets = 111113062028483,
	amb_river = 114374690739681,
	music_hearth = 91811238825232,
	music_meadow = 87700744184041,
}

-- `from` and `length` in seconds; a length of 0 plays the whole file.
export type Sound = { id: number, volume: number, from: number, length: number }

local function whole(file: string, volume: number): Sound
	return table.freeze({ id = FILES[file], volume = volume, from = 0, length = 0 })
end

local function slice(file: string, from: number, length: number, volume: number): Sound
	return table.freeze({ id = FILES[file], volume = volume, from = from, length = length })
end

local Sounds = {}

Sounds.LIST = table.freeze({
	amb_breeze = whole("amb_breeze", 0.5),
	amb_winter = whole("amb_winter", 0.7),
	amb_birds = whole("amb_birds", 0.6),
	amb_crickets = whole("amb_crickets", 0.25),
	amb_river = whole("amb_river", 1),
	music_hearth = whole("music_hearth", 0.8),
	music_meadow = whole("music_meadow", 0.8),

	axe_1 = slice("sheet_axe", 0.250, 0.550, 1.1),
	axe_2 = slice("sheet_axe", 1.100, 0.550, 1.1),
	axe_3 = slice("sheet_axe", 1.950, 0.550, 1.1),
	axe_4 = slice("sheet_axe", 2.800, 0.550, 1.1),
	axe_5 = slice("sheet_axe", 3.650, 0.550, 1.1),
	split_1 = slice("sheet_split", 0.250, 0.950, 0.85),
	split_2 = slice("sheet_split", 1.500, 0.950, 0.85),
	split_3 = slice("sheet_split", 2.750, 0.950, 0.85),
	split_4 = slice("sheet_split", 4.000, 0.950, 0.85),
	split_5 = slice("sheet_split", 5.250, 0.950, 0.85),
	pick_1 = slice("sheet_work", 3.991, 0.947, 0.5),
	pick_2 = slice("sheet_work", 5.238, 0.947, 0.5),
	pick_3 = slice("sheet_work", 6.485, 0.947, 0.5),
	peg_1 = slice("sheet_peg", 0.250, 0.420, 0.6),
	peg_2 = slice("sheet_peg", 0.970, 0.420, 0.6),
	peg_3 = slice("sheet_peg", 1.690, 0.420, 0.6),
	peg_4 = slice("sheet_peg", 2.410, 0.420, 0.6),
	peg_5 = slice("sheet_peg", 3.130, 0.420, 0.6),
	anvil_1 = slice("sheet_work", 11.024, 2.000, 0.45),
	anvil_2 = slice("sheet_work", 13.324, 2.000, 0.45),
	rustle_1 = slice("sheet_work", 15.624, 0.747, 0.6),
	rustle_2 = slice("sheet_work", 16.671, 0.747, 0.6),
	dig_1 = slice("sheet_work", 17.718, 0.497, 0.7),
	dig_2 = slice("sheet_work", 18.515, 0.497, 0.7),
	splash_1 = slice("sheet_work", 19.312, 0.997, 0.6),
	splash_2 = slice("sheet_work", 20.609, 0.997, 0.6),
	treefall = slice("sheet_work", 21.906, 3.500, 0.9),

	ui_click = slice("sheet_interface", 0.250, 0.087, 0.35),
	ui_window = slice("sheet_interface", 0.637, 0.373, 0.5),
	ui_place = slice("sheet_interface", 1.310, 0.347, 0.6),
	ui_refuse = slice("sheet_interface", 1.957, 0.297, 0.5),
	news = slice("sheet_interface", 2.554, 2.600, 0.4),
	good_news = slice("sheet_interface", 5.454, 3.480, 0.5),
	goal = slice("sheet_interface", 9.234, 4.060, 0.6),
	bell = slice("sheet_interface", 13.594, 5.200, 0.5),
} :: { [string]: Sound })

-- What each kind of work sounds like: the sounds to pick from, and one hit every `every` swings.
export type Work = { sounds: { string }, every: number }
local function w(sounds: { string }, every: number): Work
	return table.freeze({ sounds = sounds, every = every })
end

-- Matched against the start of a villager's Task.
Sounds.WORK = table.freeze({
	{ "Felling", w({ "axe_1", "axe_2", "axe_3", "axe_4", "axe_5" }, 1) },
	{ "Digging", w({ "dig_1", "dig_2" }, 1) },
	{ "Paving", w({ "peg_1", "peg_2", "peg_3", "peg_4", "peg_5" }, 2) },
	{ "Splitting", w({ "split_1", "split_2", "split_3", "split_4", "split_5" }, 1) },
	{ "Quarrying", w({ "pick_1", "pick_2", "pick_3" }, 1) },
	{ "Mining", w({ "pick_1", "pick_2", "pick_3" }, 1) },
	{ "Building", w({ "peg_1", "peg_2", "peg_3", "peg_4", "peg_5" }, 1) },
	{ "Forging", w({ "anvil_1", "anvil_2" }, 1) },
	{ "Gathering", w({ "rustle_1", "rustle_2" }, 1) },
	{ "Harvesting", w({ "rustle_1", "rustle_2" }, 1) },
	{ "Sewing", w({ "rustle_1", "rustle_2" }, 4) },
	{ "Tilling", w({ "dig_1", "dig_2" }, 1) },
	{ "Planting", w({ "dig_1", "dig_2" }, 2) },
	{ "Fishing", w({ "splash_1", "splash_2" }, 1) },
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
