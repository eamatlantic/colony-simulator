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
})
