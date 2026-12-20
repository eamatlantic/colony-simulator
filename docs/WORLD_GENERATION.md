# World Generation

Status: **v0.1.0 (Phase 2). Runs in Studio; awaiting Cody's visual review.**

Seeded, deterministic generation driven only by a validated StartingConditions table (`src/shared/Config/StartingConditions.luau`). Same seed + same conditions = same world. The hand-built Art Direction Test Map stays for art review only.

## Where the code lives
| Part | Path | Runs |
|---|---|---|
| Settings, presets, limits, validation | `src/shared/Config/StartingConditions.luau` | anywhere |
| Generator (pure Luau, no Instances) | `src/shared/WorldGen/` (`init`, `Rng`, `Noise`, `Water`, `Placement`, `Grid`, `Types`) | anywhere, including offline tests |
| Terrain voxel writer | `src/server/World/TerrainWriter.luau` | server / Studio |
| Service: generate data, build visuals, start-up | `src/server/Services/WorldGenerationService.luau` | server / Studio |
| Studio preview tool | `tools/WorldPreview` | Studio Edit mode |
| Tests | `tests/WorldGen.spec.luau` (offline runner in `tests/offline`) | Studio and offline |

The generator uses its own seeded random numbers (Park-Miller) and Perlin noise rather than Roblox `Random` and `math.noise`, so a world can be generated and checked outside Studio and results do not depend on engine changes.

## Pipeline
1. **Mountain mask.** Mountain cores are a band round the map edge (`BorderMountains`, edge warped by noise) plus interior ranges taken from the top of a low-frequency noise field so their share follows `MountainCoverage`. Each cell's distance inside a core (with noise on it, then blurred) ramps the mask from 0 to 1 over `max(25, 0.8 × MountainHeightM)` metres, so mountains rise from foothills instead of standing as walls.
2. **Water layout.** `RiverCount` rivers. The first crosses the map edge to edge on a winding path (`RiverMeander`); each later one is a tributary that runs from a side edge into an earlier river, so rivers branch and never cross. `LakeCount` lumpy lakes of about `LakeRadiusM`, kept away from rivers, other lakes and mountains.
3. **Water distance field.** Signed metres from every cell to the nearest water edge (negative under water). Exact within 10 m of water, spread further by a two-pass chamfer transform.
4. **Heights.** Rolling hills (fractal noise, `Relief`, `HillScaleM`, `Roughness`) plus ridged mountains (`MountainHeightM` × mask). Near water the ground eases down to a low valley floor; taller ground gets a wider valley, so rivers cut walkable gaps through the mountains. Channels and lake beds go up to 2.4 m below the water line; dry land never dips below 0.4 m, so water only appears where it is meant to. Finally a slope limiter cuts back any ground rising more than 1.7 m per metre (about 60°) above a neighbour.
5. **Forest mask.** Noise plus a bonus near water, minus steep slopes and mountains (no forest where the mountain mask is above 0.5). The forest takes the top `ForestCoverage` share of usable land.
6. **Starting site.** Scored on an 8 m grid in the middle 60 % of the map: flat, dry, a short walk from water (best at about clearing radius + 18 m), with woods around it, away from mountains, toward the centre. The clearing (`StartClearingM`) is levelled and eased into the surroundings, never touching water or banks.
7. **Surfaces.** Grass, forest floor, rock (slopes over about 40°, and mountain ground that is high or steeper than about 30°), mud banks, bare shore, riverbed.
8. **Deposits.** Stone favours hillsides and mountain feet, iron sits mostly near mountains, at least 14 m apart. With `GuaranteeStartResources`, 2 stone and 1 iron deposit are placed 10–55 m outside the clearing first.
9. **Trees.** A jittered grid at `TreeSpacingM` inside forests, thinning at forest edges, plus lone meadow trees (`LoneTreeChance`). Birch near water, pine on high ground and near mountains, oak in the lowlands. Each tree has a seed, scale (0.85–1.15) and turn.
10. **Wildlife.** `DeerHerds` herds of `HerdSizeMin`–`HerdSizeMax` deer on open ground beside woods, at least 90 m from the start and 70 m from each other.

Water sits at one level (y = 0) everywhere, like Banished; rivers do not slope.

## Settings (all exposed for Custom Settlement)
`StartingConditions.World` holds every generator parameter. The `Terrain` preset (`Rolling` default, `Valleys`, `Mountains`) fills in defaults; any field set in `World` overrides it. `validate` clamps each field to `WORLD_LIMITS`, so a settings screen can show them as sliders with those ranges.

| Field | Range | Rolling | Valleys | Mountains |
|---|---|---|---|---|
| Relief | 0–2.5 | 1 | 1.5 | 1.7 |
| HillScaleM | 40–400 | 140 | 110 | 120 |
| Roughness | 0.2–0.7 | 0.45 | 0.5 | 0.55 |
| MountainCoverage | 0–0.8 | 0.22 | 0.32 | 0.5 |
| MountainHeightM | 0–100 | 45 | 55 | 75 |
| BorderMountains | on/off | on | on | on |
| RiverCount | 0–3 | 1 | 2 | 1 |
| RiverWidthM | 4–24 | 10 | 9 | 8 |
| RiverMeander | 0–1 | 0.55 | 0.7 | 0.6 |
| LakeCount | 0–8 | 2 | 1 | 3 |
| LakeRadiusM | 6–40 | 18 | 16 | 14 |
| ForestCoverage | 0–0.85 | 0.45 | 0.5 | 0.4 |
| TreeSpacingM | 3–16 | 6 | 6 | 6 |
| LoneTreeChance | 0–0.2 | 0.03 | 0.02 | 0.02 |
| StoneDeposits | 0–80 | 14 | 16 | 22 |
| IronDeposits | 0–60 | 8 | 10 | 16 |
| DeerHerds | 0–30 | 6 | 6 | 4 |
| HerdSizeMin / Max | 1–12 / 1–16 | 3 / 6 | 3 / 6 | 2 / 5 |
| StartClearingM | 16–60 | 32 | 30 | 28 |
| GuaranteeStartResources | on/off | on | on | on |

Also used: `Seed` (nil = random, filled by `resolveSeed` on the server) and `MapSizeCells` (256–1024 m, default 512, still provisional). `Climate` and `Difficulty` do not affect generation yet. Version 1 tables (no `World`) migrate to the preset.

## Output (`WorldGen.World`)
Heightmap at 2 m cells (`Height`, `Surface`, `WaterDist`, `Mountain`, row-major), `Rivers`, `Lakes`, `Trees`, `Deposits`, `Herds`, `StartSite` and `Stats` (stage timings, water/rock/forest shares, counts). `WorldGen.heightAt` and `cellAt` look up any point.

## Building in Studio
`WorldGenerationService.build` clears the terrain, writes it with `WriteVoxels` in 64 × 64 m chunks (1 voxel = 1 m) plus a 64 m skirt beyond every edge (the edge profile continues and rises 0.6 m per metre, except at river mouths, so the map does not end in a cliff over the void; river gorges close before the skirt ends; the camera stays inside the playable map). Ground is filled only 2 m below each chunk's lowest surface (never below 2 m under the deepest bed), and chunks nearest the starting site are written first, then spawns under `workspace.World`: trees (8 Asset Factory variants per species, cloned, scaled and turned, grouped in 64 m region models), stone and iron deposits, and deer herds (placeholder deer, first of each herd a stag). While it builds, workspace `WorldReady` is false and clients show a loading cover; it turns true 6 s after the build so terrain can finish drawing. It stores the seed and the conditions (JSON) on `workspace.World` and sets workspace attributes `MapSizeM` and `StartSite`, which the strategy camera reads.

On server start, `WorldGenerationService.start()` keeps a world generated in Studio (regenerating only its data from the stored conditions), skips generation while the art test map is in the workspace, and otherwise generates the default world with a random seed.

Studio preview (Edit mode):
```lua
local clone = game.ServerStorage.Tools:Clone()
local stats = require(clone.WorldPreview).generate(12345, "Rolling", { RiverCount = 2 }) -- seed, preset, overrides
clone:Destroy()
-- require(clone.WorldPreview).restoreTestMap() brings the art test map back
```

## Verification
- **Offline (2026-12-18):** `tests/WorldGen.spec.luau`, 120 checks, pass with Luau 0.748 (standalone runner, see `tests/README.md`): validation and migration, determinism, start site dry and level, trees off water, rock and clearing, 3 starter deposits, herds away from start, dry land above the water line, lakes outside mountains, slope cap, border mountains, tributaries, settings honoured (no water, no trees, no herds, flat world, 3 rivers, tree spacing, map sizes 256 and 1024).
- **Studio (2026-12-18/19, Cody's PC, Edit and Play):** spec 120/120 in Studio. Builds with no errors; Play shows no [ColonySim] errors, the strategy camera starts over the starting site and pans to the map edge. Measured after the mountain/skirt fixes:

| Seed / preset | Build time | Trees | Deposits | Deer | Max height | Rock | Voxels | Parts |
|---|---|---|---|---|---|---|---|---|
| 12345 Rolling | about 3.6 s (terrain 2.48 s) | 2,079 | 25 | 23 | 59 m | 27 % | 20.1 M | 52,418 |
| 2026 Mountains | about 3.9 s (terrain 2.89 s) | 1,405 | 41 | 13 | 84 m | 40 % | 28.2 M | 38,540 |
| 42 Valleys | 3.44 s | 2,166 | 29 | 22 | 64 m | 22 % | 23.2 M | 54,880 |

  Checked in Studio: no floating or buried trees, deer or deposits (all within half a stud of the ground), no water leaks, no seams between terrain chunks, rivers run out through the skirt. Screenshots of the current version are in `docs/review/2026-12-18_worldgen_*.jpg` (Valleys and start-site shots are from the pass before the polish; generation there is unchanged apart from the iron colour). Measured after the polish pass (7a676c2); the Valleys row is from 3d30585.
