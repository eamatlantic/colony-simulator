# Asset Registry

Status: **In progress.** First asset built 2026-12-18.

Every asset used in the game, generated or third-party, is recorded here with its origin, licence, status and dependencies.

| Asset id | Name | Origin | Licence / permission | Status | Notes |
|---|---|---|---|---|---|
| ThatchHouse | Thatch House (tier 1 starter) | Native, Asset Factory v1.1.0 (`tools/AssetFactory/Blueprints/ThatchHouse.luau`) | Original, made in project | Draft | 5 × 6 m, wattle-and-daub walls 2.3 m (raised after review so the eaves clear head height), log posts, hipped thatch roof 45°, no chimney, fieldstone skirt. 96 parts. Added after Cody asked for a humbler starter home. |
| WoodenHouse | Timber House (tier 2 upgrade) | Native, Asset Factory v1.0.0 (`tools/AssetFactory/Blueprints/WoodenHouse.luau`) | Original, made in project | Draft | 6 × 8 m, 116 visible parts + 1 collision hull, stages Foundation/Frame/Walls/Roof. Review shots in `docs/review/`. |

Status values: Draft (made, not reviewed), Approved (Cody approved as a standard), Rejected, Deprecated.
Third-party assets: record the Creator Store id only after verifying it in Studio; inspect and strip scripts first.
