# Game Design Document

Status: **Draft v0.1 (Phase 0).** Nothing below is implemented yet unless CHANGELOG.md says so.
Working title: *Colony Simulator*. The official name is not chosen.

## 1. Pitch
A medieval colony survival and settlement management simulator. The player is an unseen overseer guiding a small band of settlers through hard winters toward a self-sustaining town. Depth, autonomy and consequence come first. It should feel like a dedicated PC strategy game that happens to run on Roblox. It is inspired by the survival-economy depth of games like Banished, with its own name, art, UI and code.

## 2. Pillars
1. **Every citizen is a person.** Individually simulated lives: age, family, home, job, needs, inventory. The population is never just a number.
2. **Everything is physically moved.** Logs are carried from the forest to the stockpile to the building site. Distance, roads and storage placement matter.
3. **Winter is coming.** Seasons reshape every decision. Food and firewood stockpiled in autumn decide who lives in winter.
4. **Organic towns.** Free placement with optional grid snapping, terrain-following roads and player-sized work areas.
5. **No single path.** No quests, no tech tree walls. The world gives constraints; the player finds a way, or the town declines.

## 3. Explicit non-goals
Cash buttons, droppers, rebirths, auto-upgrades, click-to-earn, forced quests, extra currencies, avatar gameplay and monetization (until Phase 9 with approval).

## 4. Core loop
**Minute-to-minute:** inspect, place blueprints, designate areas, adjust professions.
**Season-to-season:** balance food, firewood, tools and clothing against population. Plant in spring, harvest in autumn, survive winter.
**Generation-to-generation:** children grow up, households form, elders die; education and health sustain the town.

Failure is real: starvation, freezing, disease and an ageing population can collapse a settlement.

## 5. Start of play
Default free start (see `src/shared/Config/StartingConditions.luau`): random seed, rolling terrain, temperate climate, about 5 families, modest food, logs, stone, iron, firewood, tools and clothing. All buildings and professions are available from the start, limited only by resources and labour.

## 6. Systems summary
Each system has (or will have) its own document.

| System | Doc | Summary |
|---|---|---|
| Citizens and households | CITIZEN_SIMULATION.md | Needs (hunger, warmth, health, happiness), life stages, families, homes |
| Professions | CITIZEN_SIMULATION.md | 19 professions; unassigned adults are laborers; +/- assignment |
| Resources | RESOURCE_CATALOG.md | Physical stacks in inventories; reservations; recipes; limits |
| Buildings | BUILDING_CATALOG.md | Data-driven definitions; blueprint, clearing, delivery, build stages |
| Placement | PLACEMENT_SYSTEM.md | Free and grid modes, previews, server validation |
| World | WORLD_GENERATION.md | Seeded, configurable terrain, rivers, forests, deposits |
| Seasons and weather | (GDD §7) | Four seasons; temperature drives warmth and firewood use |
| Agriculture and livestock | (Phase 7 doc) | Fields, orchards and pastures as simulations |
| Trade | (Phase 7 doc) | Resource barter at a trading post; never a substitute for self-sufficiency |
| UI | UI_DESIGN_SYSTEM.md | Classic medieval HUD and floating windows |
| Saves | TECHNICAL_ARCHITECTURE.md §8 | Versioned private single-player saves |

## 7. Calendar and seasons (proposed numbers, to tune in Phase 5)
- A year has 4 seasons of 3 months each. Proposed: one month is 2 real minutes at 1x speed, so one year is about 24 minutes at 1x.
- Speeds: pause, 1x, 2x, 5x and 10x (if performance allows). Speed changes the simulation tick rate, not animation playback.
- Temperature curve per climate preset drives the warmth decay rate and firewood consumption.

## 8. First playable prototype (target for end of Phase 6)
Generate a small world, strategy camera, inspect citizens, assign professions, designate gathering, gather logs and food with physical transport, place a wooden house (free or grid, rotate), deliver materials, build it, house a family, make firewood, manage food, live through one full year including a winter that can kill.

## 9. Open design questions
1. Exact time scale (month length) and how long a full lifetime lasts.
2. Whether citizens die of old age at a fixed range or by health-weighted chance.
3. Map size for the free default (depends on Phase 2 performance tests).
4. Whether nomads or immigration exist as a population source besides births.
