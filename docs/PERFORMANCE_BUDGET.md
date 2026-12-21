# Performance Budget

Status: **First measurements done (2026-12-20). Low-end devices not measured yet.**

Target on the high-end PC: 60 fps with 400 villagers, no frame over 25 ms. Met on 2026-12-20.

How to repeat: in Play, `ServerStorage.ColonyQA:Invoke("Grow", 40)` adds 40 finished houses with 200 adults; mark land for gathering so everyone moves.

Plan: Phase 1 measures part count and FPS of the test map; Phase 2 measures simulation step cost per 100 citizens; Phase 8 runs scaling tests (50 / 100 / 200 / 400 citizens, 50 / 200 / 500 buildings) on high and low graphics settings, recording server step ms, client FPS, memory, and network kB/s.
Target hardware: Cody's RTX 4070 Ti PC as high end; Studio graphics level 1 and the Studio device emulator as a low-end proxy.

## Measured
| Date | What | Result |
|---|---|---|
| 2026-12-18/19 | World generation, 512 m map, Studio on Cody's PC (RTX 4070 Ti) | About 3.5–4 s per world: generator data about 0.2 s, terrain 2.5–2.9 s (20–28 M voxels incl. skirt; most of the time is computing column heights and materials, not writing), trees about 0.9 s. 38,500–55,000 parts. |
| 2026-12-20 | Client, Studio Play at 2x (fps capped at 60), town view, before the fixes | 13 people: 60 fps, p99 18 ms, 54,221 parts. 213 people, all working: 50 fps, p99 64 ms, 14.8M triangles, client scripts 6 to 8 ms a frame. |
| 2026-12-20 | Same, after the fixes (see CHANGELOG) | 13 people: 60 fps, about 6,700 parts. 213 people: 60 fps, p99 18.5 ms, worst 19.2 ms, 6.5M triangles. 413 people: 60 fps, p99 18.3 ms, worst 21.2 ms, 9.0M triangles; at 5x speed p99 20.2 ms. |
