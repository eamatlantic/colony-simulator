# Known Issues and Limitations

1. **Partly verified.** Config modules and the Asset Factory run in Studio. Strict type-checking has not been run yet.
2. **Studio MCP setup needs Cody.** Claude Code's auto mode refuses to register MCP servers itself, so any re-setup (new PC, reinstall) needs Cody to run `claude mcp add` manually.
3. **No Rojo sync yet.** Code is copied into Studio by script; the repo is the source of truth. The Studio copies of Scale and Materials have shorter comments but identical code.
4. **Project folder is inside OneDrive.** OneDrive sync can lock files while Rojo or Studio writes them, and can conflict on the `.rbxl` file. If problems appear, move the project out of OneDrive or pause sync while working. Git is recommended for history either way.
5. **Thatch has no built-in Roblox material.** Placeholder uses Grass; likely needs a MaterialVariant.
6. **Villagers and animals** will probably need meshes; not yet decided (PHASE_0_PLAN.md §5).
7. **Terrain grass decoration is off** on the test map. The animated blades looked knee-high next to the 1.70 m figure; a shorter grass look will be tested later.
12. **StreamingEnabled is off and two place settings live only in Studio.** With no avatar nothing told streaming where to load, so the map was blank. Before the big procedural map, turn streaming back on and stream around the camera focus (`Player:RequestStreamAroundAsync`). `CharacterAutoLoads = false` and `StreamingEnabled = false` are set in the place, not in `default.project.json`.
13. **Strategy camera has no touch bindings yet and can still clip a roof ridge** when fully zoomed in beside a tall building. Desktop first; touch comes with the mobile pass.
11. **Rocky slopes look harsh and faceted** where hills are steepest (test map). The generator now ramps mountains and caps slopes at 1.7 m per metre; how that renders still needs a new screenshot.
10. **Pine tiers show fold lines at their corners and cost about 39 parts each.** Fine for review; for forests, merge each tier or swap to a mesh (Phase 8).
9. **Firewood stack is about 40 parts.** Fine for a prop sample; merge into fewer parts before it is used in quantity (Phase 8).
8. **Window openings show the empty interior.** Fine at strategy-camera distance; a dark interior plane or glazing can be added if close-ups need it.
14. **Generated worlds are about 52,000 parts, almost all trees** (pines about 39 parts each). Fine on Cody's PC in Studio; needs merged or mesh trees and streaming before low-end devices (Phase 8). FPS not measured yet.
15. **Terrain skirt ends abruptly 64 m beyond the map edge.** The river channel and the rising rock stop there with nothing beyond. The camera stays inside the map, so it should rarely show; not yet seen in a screenshot.
16. **Studio require cache.** WorldGenerationService requires the real `ServerStorage.Tools.AssetFactory`, so after pasting new code into Studio, replace Tools, Shared and Server with fresh clones or stale modules are served. Rojo would remove this.
17. **Deer are static placeholders** with no behaviour or animation yet.
