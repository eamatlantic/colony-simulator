# Villager art (Blender)

First pass: one adult man, outfit from Cody's sheet `adult_villagers/male_01` (linen shirt with rolled sleeves,
olive wool vest to mid-thigh, belt with brass buckle, satchel on the right hip, dark trousers, turned-down boots).
Body proportions follow `docs/GAME_ART_BIBLE.md` §6 (natural, about 7.3 heads), not the blocky sheet body.

| Path | What |
| --- | --- |
| `source/VM01_AdultMale01.blend` | Editable source. Collections: Body, Hair, Outfit_Everyday, Gear, Rig. |
| `export/VM01_AdultMale01.fbx` | Rigged FBX, textures embedded (the file for Studio). |
| `export/VM01_AdultMale01.glb` | Same model as GLB, kept as a fallback for the importer. |
| `textures/T_*.png` | Colour maps, one per piece (body 1024², others 512² or 256²). |
| `review/` | Blender renders: idle, walk, carry, face, back. |
| `scripts/` | The whole model is rebuilt by these scripts (see below). |

## Rebuild

In Blender's Python console (or through the Blender MCP), with an empty scene:

```python
S = r"<repo>/art/villagers/scripts"
ns = {}
for f in ("vb_model", "vb_rig", "vb_texture", "vb_export"):
    exec(open(f"{S}/{f}.py").read(), ns)
ns["build_all"](); ns["rig_all"](); ns["set_pose"](bpy.data.objects["VM01_Rig"], {})
ns["bake_all"](r"<repo>/art/villagers/textures"); ns["export_villager"](r"<repo>/art/villagers")
```

## Specs

- Units metres, ground at Z = 0, faces −Y in Blender. Height 1.70 m (`Scale.Reference.Citizen.AdultMaleHeight`) = 6.8 studs.
- Rest pose: A-pose, arms 42° from vertical.
- Skeleton (17 bones, R15 names): `Root > HumanoidRootPart > LowerTorso > UpperTorso > Head`;
  `UpperTorso > {Left,Right}UpperArm > LowerArm > Hand`; `LowerTorso > {Left,Right}UpperLeg > LowerLeg > Foot`.
  "Left" is the villager's own left (+X).
- Skinning: body by bone heat; clothes copy the body's weights (nearest surface); hair is rigid to Head,
  belt to LowerTorso, satchel bag to LowerTorso. At most 4 weights per vertex.
- Triangles: body 3200, hair 1100, shirt 1600, vest 1500, trousers 1400, boots 1300, belt 380, satchel 192 (≈10.7k).
- Pieces are separate meshes so outfits, coats and profession gear can be swapped on the same rig.

## Studio check (2026-12-20)

- Uploaded as Model asset `138143722140257` on Cody's account (moderation: Approved). The importer also created one Image asset per texture.
- Master copy: `ServerStorage.ArtTest_Villagers.VM01_AdultMale01`, a linked package (version 1), scaled to 6.8 studs (factor 0.03965: FBX arrives at 1 cm = 1 stud) and anchored.
- Imported as 8 skinned MeshParts plus 17 Bones; colour maps arrived as `TextureID`. The model faces −Z.
- Poses are applied in Edit through `Bone.Transform` (no animation upload needed). Blender world axes map to model axes as X → −X, Y → +Z, Z → +Y.
- Captures: `review/Studio_*.jpg` (close up by a ThatchHouse door, closest zoom 12 m, default zoom 45 m).
