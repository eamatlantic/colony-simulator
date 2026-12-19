# Development Roadmap

Legend: ✅ done · 🔶 in progress · ⬜ not started. Only items marked ✅ have actually happened.

## Phase 0: Environment Verification and Planning ✅
- ✅ Inspected the PC: Studio installed, Studio MCP present, no existing project
- ✅ Project folder structure, Rojo project file, lint configs
- ✅ Foundational docs (GDD, Art Bible, Architecture, Roadmap, and others)
- ✅ Universal scale 1 m = 4 studs (approved); palette and material libraries as Luau config (unrun)
- ✅ Asset Factory and Art Direction Test Map plans (PHASE_0_PLAN.md)
- ✅ Studio MCP connected to Claude Code on the PC; verified 2026-12-18 by running Luau in Edit mode and taking a viewport capture
- ✅ Cody approved the 1 m = 4 studs scale and the private GitHub repo; other plan items carry into Phase 1

## Phase 1: Art Direction and Technical Test ✅
Universal scale validated in Studio, material library tested (MaterialVariants where needed), Asset Factory v1, 15 master reference assets, Art Direction Test Map, strategy camera, first performance measurements. **Gate:** Cody approves the test map. ✅ Approved by Cody 2026-12-18.

## Phase 2: Simulation Foundation 🔶
SimulationClock, world generation from StartingConditions, citizen and household records, inventories, task scheduling, navigation grid, persistence skeleton.
- 🔶 World generation v0.1.0 (WORLD_GENERATION.md): seeded rivers, lakes, hills, mountains, forests, stone and iron deposits, deer herds, starting site; every parameter in `StartingConditions.World`. Offline tests pass; Studio verification in progress.
- ⬜ SimulationClock, citizen and household records, inventories, task scheduling, navigation grid, persistence skeleton

## Phase 3: Placement and Construction ⬜
Free and grid placement, previews, shared validation, blueprints, clearing tasks, material delivery, construction stages.

## Phase 4: Citizen Intelligence and Resource Economy ⬜
Profession assignment, laborer hauling, gathering, workplace inventories, recipes, storage, household consumption.

## Phase 5: Survival Systems ⬜
Hunger, warmth, housing, firewood, tools, clothing, health, happiness, seasons, weather, births, aging, death.

## Phase 6: Interface and Management ⬜
Master HUD, WindowManager, management windows, notifications, statistics. Foundational UI pieces arrive earlier when testing needs them. **Milestone:** First Playable Prototype (GDD §8).

## Phase 7: Advanced Settlement Systems ⬜
Agriculture, orchards, livestock, trade, education, healthcare, community buildings, disasters.

## Phase 8: Optimization and Persistence ⬜
Large-settlement profiling, simulation and rendering optimisation, save validation, UX polish.

## Phase 9: Premium Features ⬜
Reserved. No monetization without explicit approval.
