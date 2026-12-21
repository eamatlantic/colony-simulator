--!strict
-- The main menu's picture and its line under the title. While HOLIDAY is true the menu shows the
-- holiday picture with falling snow; set it to false after the holidays for the plain walnut menu.
-- The picture is uploaded in two halves (art/menu, kept out of git) because Roblox shrinks any
-- image wider than 1024 pixels. An id of 0 means not uploaded yet: the menu then shows a dark
-- winter blue behind the title.

return table.freeze({
	HOLIDAY = true,
	-- Christmas decorations on the buildings (DecorController) come down at midnight, player's time, on this day.
	DECOR_UNTIL = { year = 2027, month = 1, day = 2 },
	SUBTITLE = "Christmas in the Colony",
	LEFT = 126740795729228,
	RIGHT = 118403882642317, -- a picture with clear chimneys: the menu draws its own smoke
	ASPECT = 1672 / 941, -- width over height of the whole picture
	-- The golden Settleroot wordmark shown as the menu's title (0 falls back to plain text).
	LOGO = 81671691130532,
	LOGO_ASPECT = 1024 / 341,
	-- Smoke rising from the chimneys in the picture: a soft puff image, and each chimney's top in
	-- the picture's pixels (1672 by 941) with how big its smoke is (the near house is largest).
	SMOKE = 79824510596332,
	CHIMNEYS = {
		{ x = 1082, y = 192, size = 1.3 },
		{ x = 1221, y = 182, size = 0.6 },
		{ x = 1495, y = 141, size = 0.5 },
	},
})
