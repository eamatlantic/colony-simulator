# Decision Log

| Date | Decision | Why | Status |
|---|---|---|---|
| 2026-12-18 | Rojo file workflow; files are source of truth for code and docs | Versionable, diffable, Claude can edit files directly | Proposed |
| 2026-12-18 | Studio MCP via Claude Code Remote Control for in-Studio building and testing | Only path for Claude to run Luau, generate assets and screenshot | Proposed |
| 2026-12-18 | Universal scale 1 m = 4 studs | Terrain voxel = 1 m = planning grid cell; fine detail resolution | Approved by Cody 2026-12-18 |
| 2026-12-18 | Trees scaled to about half real height | Strategy-camera readability | Proposed |
| 2026-12-18 | Citizens rendered without Humanoid (AnimationController rigs, LOD) | Scale to large populations | Proposed |
| 2026-12-18 | `NavigationService` instead of `PathfindingService` | Avoid clash with Roblox's built-in service name; custom grid nav | Proposed |
| 2026-12-18 | World gen reads only validated `StartingConditions` | Premium custom starts later without core rewrite | Proposed |
| 2026-12-18 | Housing order: Thatch House (starter) → Stone House → Wooden House (timber frame, best). Boarding House separate | Starter homes must look humble; the posh timber-frame house is the reward | Approved by Cody 2026-12-18 (corrected same day) |
| 2026-12-18 | Storage progression: Shelter 2 × 4 → Hut 4 × 4 → Storehouse 4 × 8 → Barn 10 × 14, better materials each tier (logs/thatch → wattle and daub → stone → timber frame and planks) | Visible growth for storage, matching the housing ladder | Requested by Cody 2026-12-18 |
| 2026-12-18 | Storage tiers approved; stores read apart from homes by dark board roofs (homes thatch), goods at the door, hoist beams | Instant recognition from the strategy camera | Approved by Cody 2026-12-18 |
| 2026-12-18 | No player avatar (CharacterAutoLoads off); strategy camera built on the Input Action System | Colony sim is played from the camera; Roblox recommends the Input Action System over ContextActionService | Plan, Phase 1 |
| 2026-12-18 | Real maps are randomly generated (rivers, mountains, hills, forests, wildlife) from a seed in Phase 2; the generator settings form the paid Custom Settlement options. The hand-built test map is for art review only | Matches Banished; the terrain code already separates the height/material function from the voxel writer so a generator can replace it | Confirmed by Cody 2026-12-18 |
| 2026-12-18 | Wheat field built from our own low-poly WheatClump mesh made with Studio's mesh generator, coloured from the palette in code, instead of Creator Store wheat | Original art in one style, no third-party scripts, one mesh repeated is cheap to draw | Chosen by Cody 2026-12-18 |
