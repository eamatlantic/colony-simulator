# Phase 0 Report and Implementation Plan

Date: 2026-12-18. For review by Cody.

## 1. What Claude can do today
| Capability | Status | How |
|---|---|---|
| Read and write project files on your PC | ✅ Working | Folder access to `Roblox Project\colony simulator` |
| Write Luau, docs, config | ✅ Working | Files in this folder |
| Run Luau in Studio, build geometry, playtest, screenshot | ⬜ Not yet | Needs Studio MCP enabled + a Claude Code Remote Control session on your PC |
| Generate materials, meshes, procedural models, animations | ⬜ Not yet | Studio MCP tools (`generate_material`, `generate_mesh`, `generate_procedural_model`, `generate_animation`); outputs need your approval before becoming standards |
| Search and insert Creator Store assets | ⬜ Not yet | Studio MCP `search_asset` / `insert_asset`; only with your approval, never invented IDs |
| Upload images (UI textures, icons) | ⬜ Not yet | Studio MCP `upload_image` |
| Publish the game | ❌ Not planned | You publish manually |
| Type-check Luau in Claude's cloud | ❌ Blocked | Will type-check in Studio instead |

**To unlock Studio work (one-time, about 2 minutes):**
1. Open Roblox Studio › Assistant › … › Manage MCP Servers › turn on **Enable Studio as MCP server**.
2. In the same panel, under Quick connect, turn on **Claude Code**.
3. Open a new Baseplate and save it as `ColonySim.rbxl` inside the `colony simulator` folder (the MCP cannot save a never-saved place).
4. Tell me it's done; I'll start a Remote Control session on your PC pointed at the project folder and verify by running a tiny Luau snippet and taking a screenshot.

## 2. Folder structure
```
colony simulator/
  default.project.json   Rojo mapping
  selene.toml stylua.toml .gitignore README.md
  docs/                  all 17 required docs + this plan
  src/shared/Config/     Palette, Scale, Materials, StartingConditions (written, unrun)
  src/shared/Types/      (Phase 2)
  src/server/            init.server.luau bootstrap + Services/
  src/client/            init.client.luau bootstrap + Controllers/
  tools/AssetFactory/    generator modules (Phase 1)
```

## 3. Medieval Asset Factory plan
A Luau library run in Studio edit mode that builds models from shared components. All dimensions come from `Scale`, all surfaces from `Materials`, all colour variation from `Palette.vary` with a seed.

**Layers**
1. `Primitives`: beam(from, to, section), plank run, wedge, cylinder (post or log), each tagged with a material key.
2. `Components`: TimberFrameWall(width, height, openings[]), StoneWall, PlasterInfill, Foundation, Roof(gable/hip, pitch, overhang, covering = thatch/planks), Door, Window(+Shutters), Chimney, SupportPost, FenceRun, Gate, Barrel, Crate, Handcart, FirewoodStack, Well, Workbench.
3. `Blueprints`: data tables describing a building as components (e.g. WoodenHouse = foundation 6×8, 4 timber-frame walls with door on +Z, thatch gable roof 45°, chimney at -X).
4. `Build(blueprint, seed)` returns a Model with pivot at ground centre, `Entrance_n` and `Access_n` attachments, a simplified collision hull, and attributes (`AssetId`, `FactoryVersion`, `Seed`).
5. `ConstructionStages(blueprint)` returns the same model split into stage groups (foundation, frame, walls, roof) so construction progress can reveal them.

**Rules:** no free-floating hand-made parts in production assets; every new component is added to the library and the registry; generated models are saved into `ServerStorage.AssetLibrary` and logged in ASSET_REGISTRY.md as *Draft* until you approve them.

**Performance hooks:** count parts per asset; merge static detail into fewer parts where it doesn't change silhouette; mark distant LOD variants (e.g. a 6-part house silhouette) for Phase 8.

## 4. Art Direction Test Map plan
A 128 m × 128 m (512 × 512 stud) handcrafted-by-script scene, rebuilt by a `tools/TestMap` script so it is reproducible.

| Zone | Contents |
|---|---|
| Terrain | Rolling grass meadow, a gentle hill, a river with a soft bank crossing one corner, rocky outcrop with stone and iron deposits |
| Village core | Wooden house, stone house, storage barn, all from the Asset Factory, linked by a curving dirt road |
| Yard | Barrels, crates, a handcart, a firewood stack, wooden fence with gate |
| Farm | Small wheat field (about 10 × 16 m) |
| Forest edge | 3+ tree types (pine, oak, birch), undergrowth, fallen log, natural clustering |
| People | One representative villager at true scale beside a door |
| UI | Representative HUD (resource bar, date and season, speed buttons) and one floating parchment window |
| Camera | Strategy camera (WASD, zoom, rotate, pitch) to judge readability near and far |

**Review checklist:** scale beside door and fence, material consistency, palette fidelity, lighting (noon and dusk), readability at max zoom, part count, FPS on your RTX 4070 Ti and on a low-end setting (Studio graphics quality 1).

## 5. Native vs external assets
| Asset | Plan | Notes |
|---|---|---|
| Houses, barn, all buildings | Native (Asset Factory) | Parts and wedges carry this style well |
| Fences, gates, barrels, crates, carts, wells, firewood, workstations | Native | Cylinders and parts |
| Roads, fields, terrain, rivers | Native Terrain + parts | Road surface via Terrain material paint or thin parts (test both) |
| Resource deposits | Native | Rock-material parts with palette variation |
| Thatch, plaster, timber surfaces | Built-in materials first; MaterialVariant if they look plastic | `generate_material` or textures you supply with clear rights |
| Trees | Native first (trunk cylinders + leaf clusters); mesh if not good enough | Likely candidate for meshes |
| Villagers | **Likely external or generated mesh** | Natural proportions are hard in parts; options: Studio `generate_avatar`, a commissioned rig, or a licensed rig you approve |
| Animals | **Likely external or generated mesh** | Same as villagers |
| Animations | Studio `generate_animation` or hand-keyed in the Animation Editor | Needs a rig first |
| UI frames, icons | Uploaded images (nine-slice); first drafts can be pure Frames with UIStroke/UIGradient | Need image creation; see question 3 |

## 6. Next steps once approved
1. Connect Studio MCP and verify (above).
2. Validate the scale: place a door, fence and 1.70 m figure in Studio, screenshot from the strategy camera.
3. Build Asset Factory v1 and the wooden house. Screenshot for your review before making the other 14 reference assets.
4. Test map, camera, HUD sample, measurements, review.

## 7. Questions for you
1. OK with **1 m = 4 studs** as the provisional scale? (Recommended.)
2. Do you want a private GitHub repo for version history? (Recommended; I can create it.)
3. For villagers, animals and UI art, are you open to Studio's AI generation tools and to external or commissioned meshes, with your approval each time?
