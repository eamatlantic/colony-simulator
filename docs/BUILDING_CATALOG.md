# Building Catalog

Status: **Planned. Not implemented.**

Buildings are data definitions, never bespoke scripts. Planned fields per definition: Id, DisplayName, Category, Description, ModelRef, ThumbnailRef, ConstructionCost, WorkRequired, Footprint (m), Entrances, PlacementRules, WorkerCapacity, ProfessionId, InventoryCapacity, Recipes, OperationalRequirements, CoverageRadius, Collision, ConstructionStages.

Initial catalog (from master instructions): Housing (Wooden House, Stone House, Boarding House); Food (Crop Field, Orchard, Pasture, Fishing Dock, Hunting Cabin, Gatherer's Hut); Natural Resources (Forester Lodge, Quarry, Mine); Production (Woodcutter, Blacksmith, Tailor, Herbalist); Storage (Stockpile, Storage Barn, Market, Trading Post); Community (Schoolhouse, Hospital, Town Hall, Chapel, Cemetery, Well); Infrastructure (Dirt Road, Stone Road, Bridge, Fence, Gate).

## Housing (Banished parity, approved by Cody 2026-12-18)

All three homes are buildable from the start; there are no unlock tiers. Starting values come from Banished and will be tuned by playtesting.

| House | Starting cost | Holds | Winter firewood | Notes |
|---|---|---|---|---|
| Wooden House | 16 logs, 8 stone | 1 household, max 5 people | Baseline | Starter home. Reference asset exists (Draft). |
| Stone House | 24 logs, 40 stone, 10 iron | 1 household, max 5 people | About 2/3 of a wooden house | Built new or upgraded in place from a Wooden House: full cost, salvages some material, evicts the household and its stock. Same 6 x 8 m footprint as the Wooden House. Not built yet. |
| Boarding House | 100 logs, 45 stone | 5 households | Same as one wooden house | Only homeless citizens, nomads and disaster victims move in. Not built yet. |

Each house type gets six seeded style variants, cycled with F while placing. Comparison and sources: [Housing progression: Banished vs our assets](https://claude.ai/artifact/USioc4SLbWQjcj5mYuF8L9).

Other costs and numbers will be set in Phase 3–4 and tuned by playtesting.
