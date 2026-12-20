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
| 2026-12-18 | Every world generator parameter lives in `StartingConditions.World`; `Terrain` presets (Rolling default, Valleys, Mountains) fill defaults and `validate` clamps each field to published ranges | The paid Custom Settlement screen can expose the same fields as sliders without touching the generator | Proposed |
| 2026-12-18 | World generator is pure Luau with its own seeded RNG and Perlin noise, not Roblox `Random`/`math.noise` | Deterministic everywhere, testable offline, unaffected by engine changes | Proposed |
| 2026-12-18 | One water level (y = 0) for all rivers and lakes; rivers enter and leave through gaps in the border mountains | Matches Banished; Roblox water is flat per voxel, so sloped rivers would step | Proposed |
| 2026-12-18 | Trees are clones of 8 Asset Factory variants per species, scaled and turned, grouped in 64 m regions | Fewer unique models to build; regions are the unit for streaming and culling later | Proposed |
