# Asset Registry

Status: **In progress.** First asset built 2026-12-18.

Every asset used in the game, generated or third-party, is recorded here with its origin, licence, status and dependencies.

| Asset id | Name | Origin | Licence / permission | Status | Notes |
|---|---|---|---|---|---|
| ThatchHouse | Thatch House (tier 1, starter) | Native, Asset Factory v1.3.0 (`tools/AssetFactory/Blueprints/ThatchHouse.luau`) | Original, made in project | Draft | 5 × 6 m, wattle-and-daub walls 2.3 m (raised after review so the eaves clear head height), log posts, hipped thatch roof 45°, no chimney, fieldstone skirt. 96 parts. Cody asked for a humbler starter home; roof height approved by Cody. |
| StoneHouse | Stone House (tier 2) | Native, Asset Factory v1.4.0 (`tools/AssetFactory/Blueprints/StoneHouse.luau`) | Original, made in project | Draft | 6 × 7 m, 0.45 m rubble-stone walls with quoins, stone gables, thatch gable roof 48°, gable-end chimney. 78 parts. |
| WoodenHouse | Wooden House (tier 3, best home) | Native, Asset Factory v1.0.0 (`tools/AssetFactory/Blueprints/WoodenHouse.luau`) | Original, made in project | Draft | Timber frame, plaster infill, thatch gable roof, chimney. Too fine for a starter, so it is the top tier (Cody, 2026-12-18). 6 × 8 m, 116 visible parts + 1 collision hull, stages Foundation/Frame/Walls/Roof. Review shots in `docs/review/`. |

Status values: Draft (made, not reviewed), Approved (Cody approved as a standard), Rejected, Deprecated.
Third-party assets: record the Creator Store id only after verifying it in Studio; inspect and strip scripts first.
