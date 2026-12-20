# Performance Budget

Status: **Planned. Not implemented.**

No budgets are set yet. Budgets will be measured, not assumed.

Plan: Phase 1 measures part count and FPS of the test map; Phase 2 measures simulation step cost per 100 citizens; Phase 8 runs scaling tests (50 / 100 / 200 / 400 citizens, 50 / 200 / 500 buildings) on high and low graphics settings, recording server step ms, client FPS, memory, and network kB/s.
Target hardware: Cody's RTX 4070 Ti PC as high end; Studio graphics level 1 and the Studio device emulator as a low-end proxy.

## Measured
| Date | What | Result |
|---|---|---|
| 2026-12-18/19 | World generation, 512 m map, Studio on Cody's PC (RTX 4070 Ti) | About 3.5–4 s per world: generator data about 0.2 s, terrain 2.5–2.9 s (20–28 M voxels incl. skirt; most of the time is computing column heights and materials, not writing), trees about 0.9 s. 38,500–55,000 parts. |
