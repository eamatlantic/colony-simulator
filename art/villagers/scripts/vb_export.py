# Save the editable .blend and export the dressed, rigged villager (FBX with embedded textures, plus a GLB copy).
# Exports the rig and every mesh in the villager's collection (CHAR["coll"]).
import bpy, os


def villager_meshes():
    coll = bpy.data.collections[CHAR["coll"]]
    return sorted({o for o in coll.all_objects if o.type == 'MESH'}, key=lambda o: o.name)


def export_villager(art_dir):
    tag, rig = CHAR["tag"], bpy.data.objects[CHAR["rig"]]
    src = os.path.join(art_dir, "source"); exp = os.path.join(art_dir, "export")
    os.makedirs(src, exist_ok=True); os.makedirs(exp, exist_ok=True)
    for pb in rig.pose.bones:  # export in the rest pose
        pb.rotation_mode = 'QUATERNION'; pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)
    bpy.context.view_layer.update()
    meshes = villager_meshes()
    for o in meshes:  # mesh data named like its object, so Studio parts get clean names
        o.data.name = o.name
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(src, tag + ".blend"), relative_remap=True)
    bpy.ops.file.make_paths_relative()
    bpy.ops.wm.save_mainfile()

    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    rig.hide_set(False); rig.select_set(True)
    for o in meshes:
        o.hide_set(False); o.select_set(True)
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
            "glb": glb, "glb_bytes": os.path.getsize(glb), "meshes": [o.name for o in meshes]}
