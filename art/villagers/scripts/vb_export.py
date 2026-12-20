# Save the editable .blend and export the dressed, rigged villager (FBX with embedded textures, plus a GLB copy).
import bpy, os

PIECES = ("VB_Body", "VB_Hair", "VB_Shirt", "VB_Vest", "VB_Trousers", "VB_Boots", "VB_Belt", "VB_Satchel")


def export_villager(art_dir, tag="VM01_AdultMale01", rig_name="VM01_Rig"):
    src = os.path.join(art_dir, "source"); exp = os.path.join(art_dir, "export")
    os.makedirs(src, exist_ok=True); os.makedirs(exp, exist_ok=True)
    rig = bpy.data.objects[rig_name]
    for pb in rig.pose.bones:  # export in the rest pose
        pb.rotation_mode = 'QUATERNION'; pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)
    bpy.context.view_layer.update()
    # textures are saved next to the art; store them relative so the .blend travels with the folder
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(src, tag + ".blend"), relative_remap=True)
    bpy.ops.file.make_paths_relative()
    bpy.ops.wm.save_mainfile()

    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    rig.hide_set(False); rig.select_set(True)
    for n in PIECES:
        o = bpy.data.objects[n]; o.hide_set(False); o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    fbx = os.path.join(exp, tag + ".fbx")
    bpy.ops.export_scene.fbx(
        filepath=fbx, use_selection=True, object_types={'ARMATURE', 'MESH'},
        apply_unit_scale=True, apply_scale_options='FBX_SCALE_NONE', global_scale=1.0,
        axis_forward='-Z', axis_up='Y', use_mesh_modifiers=False, mesh_smooth_type='FACE',
        add_leaf_bones=False, primary_bone_axis='Y', secondary_bone_axis='X',
        use_armature_deform_only=False, bake_anim=False, path_mode='COPY', embed_textures=True,
    )
    glb = os.path.join(exp, tag + ".glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format='GLB', use_selection=True,
                              export_skins=True, export_animations=False, export_yup=True)
    return {"blend": os.path.join(src, tag + ".blend"), "fbx": fbx, "fbx_bytes": os.path.getsize(fbx),
            "glb": glb, "glb_bytes": os.path.getsize(glb)}
