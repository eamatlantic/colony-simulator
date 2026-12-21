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
| Cobble | 1 stone a metre | Stone |
| Brick | Locked until the Brickworks exists | Bricks |
| Paved | Locked until the Stonemason exists | Flagstones |

Each kind must take more materials than the one before, so better roads mean more harvesting. Chains approved by Cody 2026-12-21, not built yet: **Bricks** from clay, dug at a clay pit on a river bank, fired with firewood in a brick kiln. **Flagstones** cut from stone by a stonemason. When they exist, remove `needs` and change the costs in `Colony.ROADS` (the ones there now are stand-ins). Stone does not grow back (about 1,600 on a default map), so these need a lasting source of stone, such as a quarry.
