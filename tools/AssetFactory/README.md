# Medieval Asset Factory

Version 1.0.0. Plan: `docs/PHASE_0_PLAN.md` §3. Maps to `ServerStorage.Tools.AssetFactory` in Studio.

Layers:
1. `Primitives.luau`: box, wedge, cylinder, beam and attachment helpers. Inputs are metres in the model's local frame (origin at ground centre, entrance faces +Z). The only place metres become studs.
2. `Components.luau`: timber-frame wall (with door and window openings), door, shuttered window, gable, gable roof, chimney, foundation, door step, fence run.
3. `Blueprints/*.luau`: data tables describing a building. Homes: `ThatchHouse` (tier 1), `StoneHouse` (tier 2, planned), `WoodenHouse` (tier 3).
4. `init.luau`: `AssetFactory.build(id, originCFrame, seed)` returns a Model with stage groups (Foundation, Frame, Walls, Roof), a transparent `CollisionHull` as PrimaryPart, the set entrance as invisible attachments (`Entrance_1` in front, with its `Width`; `Inside_1` just past it; `Work_1` where a craftsman stands), and attributes `AssetId`, `FactoryVersion`, `Seed`, `PartCount`.

Every building needs an entrance villagers can use. It comes from the `Door` in `Walls.Front`; a shed with no walls uses its open front, or `Entrance = { x, width }` when goods stand in the way. Door leaves are grouped with `Components.hung` so they can open. Anything in `Goods` outside the walls is walked round.

Rules: all surfaces use Material Library keys; colour variation comes from `Palette.vary` with a seed, so the same seed always gives the same house. Detail parts never collide.

Run in Studio (command bar or MCP), using a clone so edited modules are not served from the require cache:
```lua
local clone = game.ServerStorage.Tools:Clone()
require(clone.TestMap).build()
clone:Destroy()
```
