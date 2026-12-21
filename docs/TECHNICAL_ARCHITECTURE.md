# Technical Architecture

Status: **Draft v0.1 (Phase 0).** Only the shared config modules and bootstrap scripts exist. Nothing has been run in Studio yet.

## 1. Principles
- **Server-authoritative.** Every gameplay-changing action (placement, profession changes, designations, speed) is a request that the server validates. The client renders, previews and handles input.
- **Simulation state is separate from visuals.** Citizens, resources and buildings are plain Luau records on the server. Roblox Instances are views of that state and can be pooled, culled or simplified.
- **Data-driven content.** Buildings, resources, recipes, professions and crops are definition tables, not bespoke scripts.
- **Modules, not globals.** ModuleScripts with explicit `require`; no `_G`; `--!strict` everywhere.
- **Pure logic is testable.** Needs decay, recipes, reservations and validation are pure functions with unit tests.

## 2. Toolchain and environment (verified 2026-12-18)
| Item | Finding |
|---|---|
| Roblox Studio | Installed on Cody's Windows PC (found `AppData/Local/Roblox/RobloxStudio` and `StudioMCP`). Version not checked. |
| Roblox Studio MCP | Studio ships a built-in MCP server (Assistant › Manage MCP Servers › Enable Studio as MCP server). It offers `execute_luau`, `multi_edit`, `search_game_tree`, `inspect_instance`, `start_stop_play`, `get_console_output`, `screen_capture`, `generate_procedural_model`, `generate_material`, `generate_mesh`, `save_place` and more. **Connected and verified 2026-12-18** for Claude Code on the PC (user-scope MCP entry `Roblox_Studio` → `%LOCALAPPDATA%\Roblox\mcp.bat`). Verified by `execute_luau` in Edit mode (Studio version 0.751.0.7511587) and `screen_capture`. Used from a Claude Code Remote Control session in the ColonySim folder. |
| Existing place / scripts / assets | None found. `D:\OneDrive\Desktop\Roblox Project` was empty. |
| Rojo / Wally / Selene / StyLua | Not installed on the PC (checked 2026-12-18). Config files are included; install via Rokit or Aftman when needed. |
| Luau type checker | Not available in Claude's cloud environment (GitHub release downloads blocked). Code is written to `--!strict` but **has not been type-checked or executed.** |
| Version control | Private GitHub repo `eamatlantic/colony-simulator`; git 2.56 on the PC. |
| Project folder | `D:\OneDrive\Desktop\ColonySim`, a git working copy (inside OneDrive; see KNOWN_ISSUES.md). |
| Studio place | Cloud-saved place, placeId 124171741001726, nearly empty (Terrain + 6 Workspace descendants) at verification. |

### Working model
1. **Code and docs** live as files in the project folder (source of truth), synced into Studio by Rojo.
2. **Building, generating geometry, running and screenshotting** happen through the Studio MCP, driven by a Claude Code Remote Control session on the PC.
3. Without either, Claude writes files and Cody pastes or syncs them; Claude must then say plainly that nothing was run.

## 3. Place layout
```
ReplicatedStorage.Shared      src/shared   Config, Types, pure logic, Definitions
ServerScriptService.Server    src/server   bootstrap + Services/
StarterPlayerScripts.Client   src/client   bootstrap + Controllers/
ServerStorage.AssetLibrary    (place)      approved generated models and prefabs
Workspace.World               (runtime)    Terrain, Buildings, Citizens (views), Resources (views)
```

## 4. Services (server)
Names follow the master instructions; any change will be logged in DECISION_LOG.md.

| Layer | Services |
|---|---|
| Core | SimulationClock (fixed tick, speed multiplier, staggered buckets), SaveManagementService, StatisticsService |
| World | WorldGenerationService, TerrainManagementService, SeasonService, WeatherService, DisasterService (Phase 7) |
| Population | CitizenSimulationService, HouseholdManagementService, ProfessionManagementService |
| Work | TaskSchedulingService, NavigationService (planning grid + cached flow fields; Roblox PathfindingService only as fallback, so the name differs from the built-in), ConstructionManagementService |
| Economy | ResourceManagementService, InventoryManagementService, BuildingManagementService, ProductionManagementService, AgricultureService, LivestockService, TradingService |
| Shared registries | AssetRegistry, AssetFactory (edit-time generator + runtime instancing) |

## 5. Controllers (client)
CameraController, InputManager (rebindable actions), PlacementController, SelectionController, WindowManager, TooltipManager, LayoutManager, ThemeManager, HudController, WorldIndicatorController, CitizenViewController (LOD rendering of citizens).

## 6. Simulation model
- **Clock:** fixed simulation step (proposed 0.25 s game-time at 1x). Speed multiplies steps per frame, so 5x runs 5x more steps, not faster animations. Work is split into buckets so each citizen updates every N steps (staggered).
- **Citizens:** records `{id, name, birthTick, householdId, professionId, workplaceId, needs, inventory, taskId, position}`. Rendered via pooled lightweight rigs (AnimationController, no Humanoid) near the camera and impostors or nothing far away.
- **Tasks:** jobs are posted by buildings and designations (gather, haul, build, produce) into per-profession queues; citizens claim jobs by priority and distance. Resource **reservations** stop two citizens chasing the same log.
- **Navigation:** 1 m planning grid with cost per cell (terrain, slope, roads cheaper, water impassable except bridges). Hierarchical A* or flow fields to frequent destinations, cached and invalidated by region when the world changes.
- **Spatial index:** uniform grid buckets (16 m) for "nearest stockpile with X", "trees in area" and similar queries.

## 7. Networking
- Remotes are defined in one module and every handler validates type, range, ownership and rate.
- The server replicates **summaries**, not raw state: HUD totals once per second, inspected entity detail on demand, citizen positions as compact batched updates only for citizens near the camera.
- Placement: client previews locally, then sends `{buildingId, cframe}`; the server re-runs the same validation code (shared module) and answers.

## 8. Persistence
- Private single-player server; one settlement per save slot.
- DataStore with session locking, retries with backoff, autosave on interval plus BindToClose, and a `SaveVersion` with migration functions.
- Save is the **seed + starting conditions + deltas** (terrain edits, removed trees, buildings, citizens, inventories, calendar, statistics), never the full terrain.
- Built 2026-12-20: one slot per player, one key (about 10 KB for an 18-person town). `ColonyService.snapshotTown` and `restoreTown` own the town format; new state must be added to both.
- 4 MB per-key limit: chunk large saves across keys with a manifest and checksum. Sizes measured in Phase 8.

## 9. Testing
Pure-logic unit tests (TestEZ-style) run in Studio via `execute_luau`; scripted scenario tests (e.g. "5 families, no firewood, winter: expect deaths") run headless on the server; a gated debug panel for QA in Studio only. See TESTING_CHECKLIST.md.
