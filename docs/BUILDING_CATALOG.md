# Building Catalog

Status: **Planned. Not implemented.**

Buildings are data definitions, never bespoke scripts. Planned fields per definition: Id, DisplayName, Category, Description, ModelRef, ThumbnailRef, ConstructionCost, WorkRequired, Footprint (m), Entrances, PlacementRules, WorkerCapacity, ProfessionId, InventoryCapacity, Recipes, OperationalRequirements, CoverageRadius, Collision, ConstructionStages.

Initial catalog (from master instructions): Housing (Wooden House, Stone House, Boarding House); Food (Crop Field, Orchard, Pasture, Fishing Dock, Hunting Cabin, Gatherer's Hut); Natural Resources (Forester Lodge, Quarry, Mine); Production (Woodcutter, Blacksmith, Tailor, Herbalist); Storage (Stockpile, Storage Barn, Market, Trading Post); Community (Schoolhouse, Hospital, Town Hall, Chapel, Cemetery, Well); Infrastructure (Dirt Road, Stone Road, Bridge, Fence, Gate).

## Housing (based on Banished, approved by Cody 2026-12-18)

Three family homes in a visible progression, plus the Boarding House for overflow: **Thatch Hut → Stone House → Timber House**. As in Banished, every house is buildable from the start; there are no unlock tiers. Cost and firewood decide when each makes sense. Footprints grow with each tier, so there is no in-place upgrade: a household moves up when the player builds a better house and it is free. This differs from Banished, which upgrades wood to stone in place.

Thatch Hut and Stone House numbers are Banished's (Wooden House and Stone House). Timber House numbers are a proposal, since Banished has no fourth home. All will be tuned by playtesting.

| House | Footprint | Starting cost | Holds | Winter firewood | Notes |
|---|---|---|---|---|---|
| Thatch Hut | 5 x 6 m | 16 logs, 8 stone | 1 household, max 5 people | Baseline | Humble starter: thatch roof, log or wattle-and-daub walls, no plaster or decorative framing. Not built yet. |
| Stone House | 6 x 7 m (draft) | 24 logs, 40 stone, 10 iron | 1 household, max 5 people | About 2/3 of a hut | Mid tier. Not built yet. |
| Timber House | 6 x 8 m | Proposed: 40 logs, 30 stone, 15 iron | 1 household, max 5 people | Proposed: about 1/2 of a hut | Top tier: timber frame, plaster infill, stone plinth and chimney. The existing reference asset (`WoodenHouse`, Draft) fills this role. |
| Boarding House | TBD (proposal 8 x 16 m, two storeys) | 100 logs, 45 stone | 5 households | Same as one hut | Only homeless citizens, nomads and disaster victims move in. Not built yet. |

Each house type gets six seeded style variants, cycled with F while placing. Comparison and sources: [Housing progression: Banished vs our assets](https://claude.ai/artifact/USioc4SLbWQjcj5mYuF8L9).

Other costs and numbers will be set in Phase 3–4 and tuned by playtesting.
