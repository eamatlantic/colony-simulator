# Art Direction Test Map review (Phase 1)

Date: 2026-12-18. Checked against the plan in PHASE_0_PLAN.md §4.

## Contents

| Zone | Status |
|---|---|
| Terrain: meadow, hills, river with soft banks, rocky outcrop | Done |
| Stone and iron deposits | Done (two each, on a rocky knoll east of the barn) |
| Village core: three houses, storage line, curving dirt road | Done |
| Yard: barrels, crates, handcart, firewood, fence and gate | Done |
| Farm: wheat field 10 × 16 m | Done (generated WheatClump mesh, palette coloured) |
| Forest edge: pine, oak, birch, undergrowth, fallen logs | Done |
| People: one villager at true scale beside a door | Done (farmer at the Thatch House) |
| UI: resource bar, date and season, speed buttons, one parchment window | Done (placeholder numbers) |
| Camera: WASD, zoom, rotate, pitch | Done |

## Measurements

- **Parts:** 4,127 in total. Pines are 2,223 of them (54%), birch 425, oak 299, wheat field 276, each building 41–117.
- **FPS (Studio play test, 1734 × 804 window, quality Automatic):** steady 60 fps (the Studio frame cap), slowest 1% of frames 18 ms, client memory about 2.4 GB in Studio.
- **Lowest graphics quality:** not measured. Studio does not let scripts change the quality level, so this needs a manual check: in a play test, Esc → Settings → Graphics Quality 1.

## Lighting

- **Noon:** reads well. Materials and palette hold together; the warm thatch and wheat stand out from the greens.
- **Dusk (18:00):** too dark and blue, with heavy fog and no warm sunset light. Not a blocker for the test map, but the day/night system needs its own lighting presets (warm sun colour and lighter atmosphere at dusk).

## Follow-ups

1. Cut pine part count (merge each needle tier, or one mesh per tier). This is the biggest performance win.
2. Dusk and night lighting presets with the day/night cycle.
3. Lowest-quality FPS check on Cody's machine.
4. Earlier known items: hip-roll corners on the Thatch House, camera touch controls, streaming off.
