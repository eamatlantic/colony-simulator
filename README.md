# Colony Simulator (working title)

Medieval colony survival and settlement management simulator for Roblox. The official game name has not been chosen yet.

## Status
**Phase 0 — Environment Verification and Planning.** No gameplay systems are implemented. See `docs/CHANGELOG.md` and `docs/KNOWN_ISSUES.md` for the true state.

## Layout
| Path | Purpose | Roblox location (via Rojo) |
|---|---|---|
| `src/shared/` | Config, types and pure logic shared by server and client | `ReplicatedStorage.Shared` |
| `src/server/` | Authoritative simulation services | `ServerScriptService.Server` |
| `src/client/` | Camera, input, UI, placement previews, rendering | `StarterPlayer.StarterPlayerScripts.Client` |
| `tools/` | Studio-side generators (Asset Factory, test map builder) | Run in Studio edit mode |
| `docs/` | Permanent project documentation | — |

## Workflow
Files in this folder are the source of truth for code and config. Two ways to get them into Studio:
1. **Rojo** (recommended for code): install Rojo, run `rojo serve` in this folder, connect from the Rojo Studio plugin.
2. **Roblox Studio MCP** (for building, running and screenshotting inside Studio): see `docs/TECHNICAL_ARCHITECTURE.md` §2.

Geometry made by the Asset Factory lives in the place file, not here; the generator code that produces it lives in `tools/`.
