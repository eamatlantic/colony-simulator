# World Generation

Status: **Planned. Not implemented.**

Seeded, deterministic generation driven only by a validated StartingConditions table (src/shared/Config/StartingConditions.luau). Same seed + same conditions = same world.

Planned pipeline: heightmap (layered noise by Terrain preset) → river carving → lakes → biome masks (grass, forest, rock) → resource deposits → forest scatter (Poisson-disc with clustering) → starting site selection (flat, near water and wood) → terrain write in chunks.
Map size is provisional (512 m) until Phase 2 measures generation time and memory.
