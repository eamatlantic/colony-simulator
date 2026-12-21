# Material Library

Status: **Defined in code (`src/shared/Config/Materials.luau`), not yet viewed in Studio.** All entries are *Draft* until approved on the test map.

| Key | Roblox material | Palette colour | Notes |
|---|---|---|---|
| WeatheredTimber | Wood | Walnut | Frames, posts, gable boards |
| WoodenPlanks | WoodPlanks | Oak | Walls, doors, barn cladding, roofs |
| LightTimber | Wood | Timber | Sun-bleached upper timbers, tool handles |
| RoughStone | Rock | Stone | Foundations, deposits, field stones |
| StoneMasonry | Cobblestone | Stone | Stone house walls, chimneys, wells |
| RoofThatch | Grass (placeholder) | Thatch | Most likely to need a `CS_Thatch` MaterialVariant |
| AgedPlaster | Plaster | Plaster | Infill panels |
| WattleDaub | Plaster | Daub (#A8946F) | Thatch House walls |
| PackedDirt | Ground | Earth | Dirt roads, yards |
| RoadBrick | Brick | #8A5F4A | Brick roads |
| RoadPaving | Limestone | #A39E92 | Paved roads |
| RoadKerb | Rock | #7D7A72 | Kerbs and road beds |
| Gravel | Pebble | Road | Stone roads, paths |
| NaturalGrass | Grass | Grass | Part-based grass (terrain grass uses Terrain colours) |
| WovenLinen | Fabric | Linen | Clothing, sacks, awnings |
| WeatheredLeather | Leather | Leather | Aprons, harness, bindings |
| ForgedIron | CorrodedMetal | Iron | Hinges, tools, bands on barrels |
| Snow | Snow | #E6E8E6 | Roof caps and winter props |
| Mud | Mud | #5E4E3B | Spring and wet-weather ground |

**Rules:** reference a key, never an `Enum.Material`; one variant per key at most; any custom texture keeps the same texture scale (target: 1 tile = 1 m) and weathering level; external textures need verified usage rights recorded in ASSET_REGISTRY.md.

**Terrain colours** (set via `Terrain:SetMaterialColor`, Phase 1): Grass → Grass, LeafyGrass → Forest, Ground → Earth, Rock → Stone, Mud → Mud, Snow → Snow, Water colour → Water.

Added 2026-12-18: `RoofShingle` (WoodPlanks, Shingle #5E5246), used only on storage roofs so stores read apart from thatched homes; `Burlap` (Fabric, #9C8662) for sacks.
