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
| 2026-12-18 | Housing follows Banished's progression: Wooden House, Stone House (upgrade in place), Boarding House; all available from the start, no unlock tiers | Cody wants to stay as close to Banished's housing progression as possible | Superseded 2026-12-18 by the three-tier progression below |
| 2026-12-18 | Household size cap of 5 people per house (one family); Boarding House holds 5 families | Matches what Banished players report; Cody chose 5 over the wiki's 8 | Approved by Cody 2026-12-18 |
| 2026-12-18 | The Wooden House is a humble thatch home; no separate hut tier. Progression shows as thatch Wooden House to Stone House | Cody found the first timber-frame house too posh for a starter home and chose this over adding a fourth tier | Superseded 2026-12-18 (Cody corrected the order) |
| 2026-12-18 | Family homes progress Thatch Hut → Stone House → Timber House (timber-frame, top tier), plus Boarding House; all buildable from the start | Cody wants visible progression from a humble starter; keeps Banished's no-unlock rules and its hut/stone numbers | Approved by Cody 2026-12-18 (Timber House numbers proposed) |
| 2026-12-18 | Family home footprints grow by tier: Thatch Hut 5 x 6 m, Stone House 6 x 7 m (draft), Timber House 6 x 8 m. No in-place upgrades; upgrading means building a new house | Makes progression visible in the town; Cody chose this over a shared footprint | Approved by Cody 2026-12-18 |
