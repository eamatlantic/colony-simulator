--!strict
-- Placeholder colony numbers for the Art Direction Test Map HUD. The real values come from the
-- server's colony state once the simulation exists; the HUD only renders what it is given.

export type Resource = "Population" | "Food" | "Firewood" | "Logs" | "Stone" | "Iron"

return table.freeze({
	Population = 12,
	Resources = table.freeze({
		{ id = "Food" :: Resource, name = "Food", amount = 840 },
		{ id = "Firewood" :: Resource, name = "Firewood", amount = 210 },
		{ id = "Logs" :: Resource, name = "Logs", amount = 120 },
		{ id = "Stone" :: Resource, name = "Stone", amount = 64 },
		{ id = "Iron" :: Resource, name = "Iron", amount = 18 },
	}),
	Storehouse = table.freeze({
		title = "Storehouse",
		subtitle = "Tier 3 · stone and timber",
		capacity = 600,
		contents = table.freeze({
			{ id = "Food" :: Resource, name = "Wheat", amount = 180 },
			{ id = "Firewood" :: Resource, name = "Firewood", amount = 96 },
			{ id = "Logs" :: Resource, name = "Logs", amount = 64 },
			{ id = "Stone" :: Resource, name = "Stone", amount = 42 },
			{ id = "Iron" :: Resource, name = "Iron", amount = 30 },
		}),
		carriers = 1,
		maxCarriers = 2,
	}),
})
