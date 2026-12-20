# Villager art (Blender)

Villagers so far: **VM01** adult man (sheet male_01) and **VF01** adult woman (sheet female_01). Each has its own
`.blend`, FBX/GLB and texture folder; all share the scripts and the 17-bone skeleton.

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

## VF01 adult woman (sheet female_01)

- 1.60 m. Pieces: Body, Hair (long, braid over her right shoulder), Chemise, Dress (laced bodice + smooth skirt with
  embroidered hem band), Apron (front panel, stitched border), Capelet (brown wool, brass brooch), Shoes, Belt (buckle
  and pouch) and the lavender Basket held in her right hand (weighted to RightHand). About 12.6k triangles.
- Textures in `textures/VF01/`. Rebuild: exec vb_model, vb_rig, vb_texture, vb_export, then `vb_female01.py`
  (it overrides CHAR, landmarks, builders and paint), then the same build_all / rig_all / bake_all / export_villager calls.
- Skirt and apron are not copied from the legs: below the belt they hang from LowerTorso with a share of the upper
  leg that grows to 50 % (apron 42 %) at the hem (`skirt_weights` in vb_rig.py). At a full 28° stride the back calf
  can just show through the back of the skirt.
- The basket is a held prop: in the carry pose it turns with the hand, so carry tasks should hide it or swap props.

### VF01 Studio check (2026-12-20)

- Model asset 120398621806465 (revision 2, approved) in ServerStorage.ArtTest_Villagers.VF01_AdultFemale01, left
  unscaled there so the package isn't modified; scale copies by 0.03965 (6.4 studs tall).
- Revision 1 had the skirt and apron inside out (Roblox culls back faces). Check new pieces in Blender with
  back-face culling on before uploading.
- Captures: review/Studio_VF01_*.jpg.

## VC01 child boy (sheet boy_01)

- 1.15 m. Built from the adult man's builders, then warped to child proportions (`vb_child01.py`: body x0.632,
  head x0.88, blended over the neck), so he shares the 17-bone skeleton. Pieces: Body, Hair, Shirt (tucked in),
  Vest (waist length, cream toggles), Trousers (knee breeches), Boots (ankle), Belt. Cream stockings are painted on
  the body. About 8.4k triangles. Textures in `textures/VC01/`; the painter un-warps positions to adult coordinates.

## VG01 child girl (sheet girl_01)

- 1.15 m. `vb_childgirl01.py` (run after vb_female01) authors her at the adult woman's size with a child's body (no
  bust, straight waist) and then warps her like the boy (body x0.678, head x0.88). Pieces: Body, Hair (centre
  parting, two plaits in front of the shoulders), Chemise (short puffed sleeves), Dress (green pinafore to mid-shin),
  Petticoat (shows under the hem), Apron, Sash (brown, bow in front), Boots. About 11.1k triangles.
- Dress, petticoat and apron use skirt_weights. Textures in `textures/VG01/`.
