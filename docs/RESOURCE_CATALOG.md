# Resource Catalog

Status: **Planned. Not implemented.**

Planned resources: Logs, Stone, Iron, Coal, Firewood, Food (by type), Herbs, Leather, Wool, Clothing, Tools, crop products, livestock products.

Each resource will define: Id, DisplayName, Category, Weight per unit (carry limits), Stack size, Decay (if any), Icon, Warmth/Nutrition values where relevant.
Resources always exist in an inventory: deposits, citizens, workplaces, households, stockpiles, barns, markets, trading posts, construction sites.

## Road materials
Cody, 2026-12-21: every road except dirt costs materials. Cobble costs stone. Brick roads will cost bricks and paved roads a medieval paving material, both in a future update.

| Road | Now | Future update |
|---|---|---|
| Dirt | Free | Free |
| Cobble | Stone | Stone |
| Brick | Stone and firewood (stand-in) | Bricks |
| Paved | Stone (stand-in) | Flagstones (proposed) |

Proposed chains, not yet approved: **Bricks** from clay, dug at a clay pit on a river bank, fired with firewood in a brick kiln. **Flagstones** cut from stone by a stonemason. When they exist, change the costs in `Colony.ROADS`.
