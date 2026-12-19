# Asset Registry

Status: **In progress.** First asset built 2026-12-18.

Every asset used in the game, generated or third-party, is recorded here with its origin, licence, status and dependencies.

| Asset id | Name | Origin | Licence / permission | Status | Notes |
|---|---|---|---|---|---|
| ThatchHouse | Thatch House (tier 1, starter) | Native, Asset Factory v1.3.0 (`tools/AssetFactory/Blueprints/ThatchHouse.luau`) | Original, made in project | Draft | 5 × 6 m, wattle-and-daub walls 2.3 m (raised after review so the eaves clear head height), log posts, hipped thatch roof 45°, no chimney, fieldstone skirt. 96 parts. Cody asked for a humbler starter home; roof height approved by Cody. |
| StoneHouse | Stone House (tier 2) | Native, Asset Factory v1.4.0 (`tools/AssetFactory/Blueprints/StoneHouse.luau`) | Original, made in project | Approved (Cody, 2026-12-18) | 6 × 7 m, 0.45 m rubble-stone walls with quoins, stone gables, thatch gable roof 48°, gable-end chimney. 78 parts. |
| WoodenHouse | Wooden House (tier 3, best home) | Native, Asset Factory v1.0.0 (`tools/AssetFactory/Blueprints/WoodenHouse.luau`) | Original, made in project | Draft | Timber frame, plaster infill, thatch gable roof, chimney. Too fine for a starter, so it is the top tier (Cody, 2026-12-18). 6 × 8 m, 116 visible parts + 1 collision hull, stages Foundation/Frame/Walls/Roof. Review shots in `docs/review/`. |
| StorageShelter | Storage Shelter (storage tier 1) | Native, Asset Factory v1.6.0 (`Blueprints/StorageShelter.luau`) | Original, made in project | Approved (Cody, 2026-12-18) | 2 × 4 m open lean-to: rough log posts and beams, mono-pitch board roof, earth pad, sacks, crate and barrel under cover. 40 parts. |
| StorageHut | Storage Hut (storage tier 2) | Native, Asset Factory v1.6.0 (`Blueprints/StorageHut.luau`) | Original, made in project | Approved (Cody, 2026-12-18) | 4 × 4 m wattle-and-daub, pyramid board roof, plank door, sacks and barrel outside. 83 parts. |
| Storehouse | Storehouse (storage tier 3) | Native, Asset Factory v1.6.0 (`Blueprints/Storehouse.luau`) | Original, made in project | Approved (Cody, 2026-12-18) | 4 × 8 m rubble stone with quoins and stone gables, board roof, two small vents, hoist beam, crates, barrel and sack outside. 109 parts. |
| StorageBarn | Storage Barn (storage tier 4) | Native, Asset Factory v1.5.0 (`tools/AssetFactory/Blueprints/StorageBarn.luau`) | Original, made in project | Approved (Cody, 2026-12-18) | 10 × 14 m, board-clad timber frame on stone plinth, board gable roof 40°, 3 m cart doors, side door, earth ramp, hoist beam, sacks. 98 parts. |
| Barrel | Barrel | Native, `tools/AssetFactory/Props.luau` | Original | Draft | 0.6 × 0.9 m, iron hoops. 6 parts. |
| Crate | Crate | Native, Props | Original | Draft | 0.8 m cube, framed edges. 13 parts. |
| FirewoodStack | Firewood Stack | Native, Props | Original | Draft | 1.6 × 1.2 × 0.6 m, staggered logs between stakes. About 40 parts; candidate for merging later. |
| Handcart | Handcart | Native, Props | Original | Draft | 2.2 m with handles, two wheels. 16 parts. |
| Sack | Grain Sack | Native, Props | Original | Draft | 0.5 × 0.7 m burlap sack, tied neck. 4 parts. |
| Oak | Oak Tree | Native, `tools/AssetFactory/Trees.luau` | Original | Draft | 8–11 m, about 12 parts. Only the lower trunk collides. |
| Pine | Pine Tree | Native, Trees | Original | Draft | 9–13 m, 4 needle tiers, about 39 parts: reduce before forests use it at scale. |
| Birch | Birch Tree | Native, Trees | Original | Draft | 8–12 m, pale trunk, about 25 parts. |
| StoneDeposit | Stone Deposit | Native, Props | Original | Draft | About 3 × 3 m boulder cluster. 9 parts. |
| IronDeposit | Iron Deposit | Native, Props | Original | Draft | Boulder cluster with rust-red ore chunks. 9 parts. |
| WheatClump | Wheat Clump (mesh) | Generated in Studio, ServerStorage.Assets.Meshes | Original | Draft | Low-poly mesh, ids in Config/MeshAssets. Coloured by the WheatMesh material. |
| WheatField | Wheat Field | Native, Props | Original | Draft | 10 × 16 m, furrows plus about 250 WheatClump instances. 276 parts. |
| Bush | Bush | Native, Props | Original | Draft | 0.8–1.4 m shrub. 2–4 parts. |
| FallenLog | Fallen Log | Native, Props | Original | Draft | About 5 m, moss patch and stub. 4 parts. |
| Villager | Villager (stand-in) | Native, `tools/AssetFactory/Characters.luau` | Original | Draft | 1.70 m static figure, seeded skin and tunic, farmer hat option. 21 parts. Replaced by a rigged villager later; proportions carry over. |
| Deer | Red Deer (placeholder) | Native, `tools/AssetFactory/Characters.luau`, `AssetFactory.animal` | Original | Draft | 1.0 m at the withers, 1.7 m long (Scale.Reference.Animals), seeded size ±8 %, stag option with antlers. 20 parts (24 with antlers). Static stand-in for world-generation herds; needs art review and animation later. |
| Gate | Field Gate | Native, Props | Original | Draft | 1.2 m wide, matches the 1.1 m fence. 8 parts. |

Status values: Draft (made, not reviewed), Approved (Cody approved as a standard), Rejected, Deprecated.
Third-party assets: record the Creator Store id only after verifying it in Studio; inspect and strip scripts first.
