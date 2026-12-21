--!strict
-- The main menu's picture and its line under the title. While HOLIDAY is true the menu shows the
-- holiday picture with falling snow; set it to false after the holidays for the plain walnut menu.
-- The picture is uploaded in two halves (art/menu, kept out of git) because Roblox shrinks any
-- image wider than 1024 pixels. An id of 0 means not uploaded yet: the menu then shows a dark
-- winter blue behind the title.

return table.freeze({
	HOLIDAY = true,
	SUBTITLE = "Christmas in the Colony",
	LEFT = 116686832677932,
	RIGHT = 89569482718717,
	ASPECT = 1672 / 941, -- width over height of the whole picture
	-- Smoke rising from the chimneys in the picture: a soft puff image, and each chimney's top in
	-- the picture's pixels (1672 by 941) with how big its smoke is (the near house is largest).
	SMOKE = 79824510596332,
	CHIMNEYS = {
		{ x = 1085, y = 192, size = 1 },
		{ x = 1221, y = 183, size = 0.65 },
		{ x = 1496, y = 143, size = 0.5 },
	},
})
