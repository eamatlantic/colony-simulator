# Building Catalog

Status: **Planned. Not implemented.**

Buildings are data definitions, never bespoke scripts. Planned fields per definition: Id, DisplayName, Category, Description, ModelRef, ThumbnailRef, ConstructionCost, WorkRequired, Footprint (m), Entrances, PlacementRules, WorkerCapacity, ProfessionId, InventoryCapacity, Recipes, OperationalRequirements, CoverageRadius, Collision, ConstructionStages.

Initial catalog (from master instructions): Housing (Thatch House, Stone House, Wooden House, Boarding House); Food (Crop Field, Orchard, Pasture, Fishing Dock, Hunting Cabin, Gatherer's Hut); Natural Resources (Forester Lodge, Quarry, Mine); Production (Woodcutter, Blacksmith, Tailor, Herbalist); Storage (Stockpile, Storage Shelter, Storage Hut, Storehouse, Storage Barn, Market, Trading Post); Community (Schoolhouse, Hospital, Town Hall, Chapel, Cemetery, Well); Infrastructure (Dirt Road, Stone Road, Bridge, Fence, Gate).

Housing line (decided by Cody 2026-12-18), from starter to best:
1. **Thatch House**: the starter home. Wattle-and-daub walls, log posts, hipped thatch roof. 5 × 6 m. Asset built (Draft, roof height approved).
2. **Stone House**: the first upgrade. 6 × 7 m, stone walls and chimney. Asset built (Draft).
3. **Wooden House**: the best home. Timber frame with plaster infill, chimney. 6 × 8 m. Asset built (Draft).

**Boarding House**: larger shared housing, outside the upgrade line. Not built yet.

Storage line (decided by Cody 2026-12-18), each tier built from better materials and upgraded by building the next one:
1. **Storage Shelter**: 2 × 4 m open lean-to. Rough logs and thatch only. Asset built (Draft).
2. **Storage Hut**: 4 × 4 m closed hut. Wattle-and-daub walls, log posts, thatch. Asset built (Draft).
3. **Storehouse**: 4 × 8 m. Rubble-stone walls, stone gables, thatch. Asset built (Draft).
4. **Storage Barn**: 10 × 14 m. Heavy timber frame, sawn plank cladding, stone plinth, ironwork, thatch. Asset built (Draft).

How storage reads apart from housing (Cody, 2026-12-18): stores have dark weathered-board roofs, homes have thatch; stores show goods (sacks, crates, barrels) at the door; the Storehouse and Barn carry a hoist beam; stores have no chimneys or glazed windows.

Material ladder shared by homes and stores: logs and thatch → wattle and daub → stone → timber frame with sawn planks. Construction costs will follow the same order.

Costs and numbers will be set in Phase 3–4 and tuned by playtesting.
