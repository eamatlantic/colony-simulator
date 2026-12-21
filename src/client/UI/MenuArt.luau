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
	RIGHT = 85326110149760, -- with the painted chimney smoke taken out: the menu draws its own
	ASPECT = 1672 / 941, -- width over height of the whole picture
	-- Smoke rising from the chimneys in the picture: a soft puff image, and each chimney's top in
	-- the picture's pixels (1672 by 941) with how big its smoke is (the near house is largest).
	SMOKE = 79824510596332,
	CHIMNEYS = {
		{ x = 1085, y = 186, size = 1 },
		{ x = 1221, y = 176, size = 0.6 },
		{ x = 1496, y = 134, size = 0.5 },
	},
})
