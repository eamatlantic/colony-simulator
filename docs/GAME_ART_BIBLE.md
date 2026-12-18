# Game Art Bible

Status: **Draft v0.1 (Phase 0).** Nothing here is an approved asset yet. Approval happens on the Art Direction Test Map (Phase 1).

## 1. Style
**Refined stylised medieval realism.** Grounded rural Europe, roughly the 13th to 15th century. Natural proportions, modular geometry, restrained texture, consistent light. Rustic, weathered and peaceful in good times; harsh in bad ones.

**Avoid:** neon, plastic-looking surfaces, cartoon proportions, heavy fantasy, modern forms, default blocky Roblox characters, outlines, heavy bloom, mixed asset styles.

## 2. Palette
Codified in `src/shared/Config/Palette.luau`. Never hardcode a colour outside that module.

| Group | Swatches |
|---|---|
| Architecture | Walnut #49372B, Oak #806344, Timber #A58B68, Thatch #B9A46C, Plaster #D5C7A9 |
| Vegetation | Pine #344B35, Forest #526744, Moss #788253, Grass #909B65, Wheat #C3AD69 |
| Terrain | Earth #75634B, Road #AA9678, Stone #85847A, Iron #535A58, Water #64858B |
| Clothing | Linen #C9C0A8, Leather #76513B, Burgundy #79483F, Indigo #536477, Olive #656B48 |
| UI | Dark Walnut #35271E, Weathered Oak #795A3D, Aged Parchment #E4D5B4, Antique Brass #AD9057, Forest Green #4B5B3D, Oxide Red #8D4136 |

**Variation rule:** `Palette.vary(color, seed)` shifts value by up to ±6% and saturation by up to ±5%. The seed is stable per instance, so a reloaded save looks identical.

## 3. Universal scale (approved by Cody, 2026-12-18)
**1 metre = 4 studs.** A terrain voxel (4 studs) equals 1 m, and the planning grid cell is 1 m. Codified in `src/shared/Config/Scale.luau`. Assets are authored in metres via `Scale.m()`.

| Reference | Metres | Studs |
|---|---|---|
| Adult male / female | 1.70 / 1.60 | 6.8 / 6.4 |
| Child (about 8) | 1.15 | 4.6 |
| Door | 1.0 × 2.0 | 4 × 8 |
| Window (sill at 1.0 m) | 0.6 × 0.8 | 2.4 × 3.2 |
| Storey wall height | 2.6 | 10.4 |
| Wooden house footprint | 6 × 8 | 24 × 32 |
| Stone house footprint | 7 × 9 | 28 × 36 |
| Storage barn footprint | 10 × 14 | 40 × 56 |
| Dirt / stone road width | 3.0 / 3.5 | 12 / 14 |
| Fence height | 1.1 | 4.4 |
| Pine / oak mature height | 9–13 / 8–11 | 36–52 / 32–44 |
| Cow (withers × length) | 1.35 × 2.3 | 5.4 × 9.2 |
| Sheep | 0.75 × 1.2 | 3 × 4.8 |
| Barrel / crate | 0.6⌀ × 0.9 / 0.8 cube | 2.4 × 3.6 / 3.2 |

Trees are deliberately shorter than real life (real pines reach 25 m+) so towns stay readable from the strategy camera. Buildings are true to life.

**Why 4 studs/m:** voxel-aligned terrain edits for roads and fields; enough resolution for 0.25 m detail parts (beams, shutters); a 512 m map is 2048 studs, well inside Roblox precision limits. Approved 2026-12-18. Individual reference dimensions below are still drafts and will be checked on the test map.

**Asset standards:** pivot at ground-contact centre of the footprint, +Z facing the main entrance; entrance and navigation access points marked with Attachments named `Entrance_n` and `Access_n`; collision on simplified hulls only (decor CanCollide off, CanQuery on where selectable).

## 4. Materials
See MATERIAL_LIBRARY.md. Built-in Roblox materials coloured from the palette in Phase 0; MaterialVariants added in Phase 1 only where built-ins fail the test map review (thatch is the most likely).

## 5. Architecture language
One civilisation, one way of building:
- **Wooden house:** stone plinth (0.3 m), oak timber frame with walnut corner posts, plaster infill, thatched roof at 45°, one door, two shuttered windows, one stone chimney.
- **Stone house:** rough stone walls to eaves, timber gable ends, wooden plank roof or thatch, two chimneys.
- **Storage barn:** timber frame on stone footings, vertical plank walls, large double doors, steep plank roof.
- Roofs are 40–50°, eaves overhang 0.4 m, gable boards in walnut.
- Weathering: darker bases (soil splash), lighter sun-bleached upper timber, through colour variation, not decals, in Phase 1.

## 6. Characters and animals
Natural proportions (about 7.5 heads tall), simplified readable faces, no oversized heads or hands. Modular body: adult male, adult female, child and elder, with skin tones, hair and clothing sets plus profession markers (blacksmith apron, farmer scythe, forester axe, fisher rod, builder hammer). Winter cloaks. Animals share the same restraint. Characters and animals are the strongest candidates for external meshes or Studio's mesh and avatar generation (see PHASE_0_PLAN.md §5).

## 7. Environment and seasons
Rolling hills, valleys, rivers with soft shorelines, mixed forests with natural clustering, undergrowth, rocks and fallen logs. Seasons swap colours and foliage, not geometry: spring soft greens, summer dense foliage, autumn gold and brown, winter snow on terrain and roofs, bare deciduous trees, chimney smoke, cold light. Winter feels harsh, not festive.

## 8. Lighting
Future lighting technology; natural sun with soft shadows; restrained Atmosphere haze; ColorCorrection for seasonal grading; no heavy bloom; warm window glow at night. Readability from the strategy camera wins over drama.

## 9. UI art
Dark walnut frames, parchment interiors, subtle bevels, antique brass details, serif headings and highly readable body text. Nine-slice frames. Details in UI_DESIGN_SYSTEM.md.
