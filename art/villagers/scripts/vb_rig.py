# Settleroot villager skeleton and skinning. Run after a model script (vb_model.py, then vb_female01.py for VF01)
# in the same namespace, then call rig_all(). Per-villager settings come from the model script's CHAR table.
#
# Skeleton: R15 bone names so Roblox tooling recognises the parts. 17 bones:
#   Root > HumanoidRootPart > LowerTorso > UpperTorso > Head
#   UpperTorso > {Left,Right}UpperArm > LowerArm > Hand
#   LowerTorso > {Left,Right}UpperLeg > LowerLeg > Foot
# Rest pose is a 42 degree A-pose. Each vertex keeps at most 4 bone weights (the Roblox limit).
#
# CHAR keys used here:
#   rig, coll, prefix  names of the armature, the villager's collection and the collection prefix
#   spine_z            (pelvis, chest, neck, crown) heights of the spine bones
#   head_rigid_z       body vertices above this height are weighted fully to Head
#   cloth              pieces that copy the body's weights
#   rigid              {piece: (bone, predicate or None)}: weighted fully to one bone after the copy
#   hips_follow        {piece: k}: leg weights scaled by k, the rest given to LowerTorso (skirts, aprons)
#   arms_follow        {piece: k}: arm weights scaled by k, the rest given to UpperTorso (capes)
#   head_pieces        pieces weighted fully to Head (hair)
import bpy, math
from mathutils import Vector, Matrix, Quaternion

LEG_BONES = ("LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot")
ARM_BONES = ("LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand")


def bone_table():
    P0, P1, P2, P3 = CHAR["spine_z"]
    t = [
        ("Root", None, (0, 0, 0), (0, 0, 0.20)),
        ("HumanoidRootPart", "Root", (0, 0.012, P0), (0, 0.012, P0 + 0.10)),
        ("LowerTorso", "HumanoidRootPart", (0, 0.012, P0), (0, 0.012, P1)),
        ("UpperTorso", "LowerTorso", (0, 0.012, P1), (0, 0.012, P2)),
        ("Head", "UpperTorso", (0, 0.012, P2), (0, 0.012, P3)),
    ]
    for s, side in ((1, "Left"), (-1, "Right")):
        sh, el, wr, tip, d = arm_points(s)
        t += [
            (side + "UpperArm", "UpperTorso", sh, el),
            (side + "LowerArm", side + "UpperArm", el, wr),
            (side + "Hand", side + "LowerArm", wr, tip),
            (side + "UpperLeg", "LowerTorso", mirror(HIP, s), mirror(KNEE, s)),
            (side + "LowerLeg", side + "UpperLeg", mirror(KNEE, s), mirror(ANKLE, s)),
            (side + "Foot", side + "LowerLeg", mirror(ANKLE, s), mirror(TOE, s)),
        ]
    return t


def select_only(*obs, active=None):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or obs[-1]


def build_armature():
    name = CHAR["rig"]
    root = new_collection(CHAR["coll"])
    coll = new_collection(CHAR["prefix"] + "_Rig", root)
    old = bpy.data.objects.get(name)
    if old:
        bpy.data.objects.remove(old)
    arm = bpy.data.armatures.new(name)
    ob = bpy.data.objects.new(name, arm)
    coll.objects.link(ob)
    arm.display_type = 'STICK'
    ob.show_in_front = True
    select_only(ob)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = {}
    for bname, parent, h, tl in bone_table():
        b = arm.edit_bones.new(bname)
        b.head = Vector(h); b.tail = Vector(tl)
        b.roll = 0
        if parent:
            b.parent = eb[parent]
            b.use_connect = False
        eb[bname] = b
    bpy.ops.object.mode_set(mode='OBJECT')
    return ob


def limit_and_normalise(ob, limit=4):
    select_only(ob)
    bpy.ops.object.mode_set(mode='WEIGHT_PAINT')
    bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=limit)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
    bpy.ops.object.mode_set(mode='OBJECT')


def add_armature_mod(ob, rig):
    for m in list(ob.modifiers):
        if m.type == 'ARMATURE':
            ob.modifiers.remove(m)
    m = ob.modifiers.new("Armature", 'ARMATURE'); m.object = rig
    ob.parent = rig
    ob.matrix_parent_inverse = rig.matrix_world.inverted()


def weights_from_body(ob, body):
    ob.vertex_groups.clear()
    for g in body.vertex_groups:
        ob.vertex_groups.new(name=g.name)
    m = ob.modifiers.new("WeightsFromBody", 'DATA_TRANSFER')
    m.object = body
    m.use_vert_data = True
    m.data_types_verts = {'VGROUP_WEIGHTS'}
    m.vert_mapping = 'POLYINTERP_NEAREST'
    m.layers_vgroup_select_src = 'ALL'
    m.layers_vgroup_select_dst = 'NAME'
    select_only(ob)
    bpy.ops.object.modifier_apply(modifier=m.name)


def rigid(ob, bone, pred=None):
    """Weight every vertex (or those matching pred(world co)) fully to one bone."""
    g = ob.vertex_groups.get(bone) or ob.vertex_groups.new(name=bone)
    idx = [v.index for v in ob.data.vertices if pred is None or pred(ob.matrix_world @ v.co)]
    for other in ob.vertex_groups:
        if other.name != bone:
            other.remove(idx)
    g.add(idx, 1.0, 'REPLACE')


def damp(ob, bones, k, to_bone):
    """Scale the weights of `bones` by k and hand what they lose to `to_bone` (loose garments)."""
    gi = {g.index: g.name for g in ob.vertex_groups}
    dst = ob.vertex_groups.get(to_bone) or ob.vertex_groups.new(name=to_bone)
    for v in ob.data.vertices:
        moved = 0.0
        for ge in v.groups:
            if gi[ge.group] in bones:
                moved += ge.weight * (1 - k)
                ge.weight *= k
        if moved > 0:
            dst.add([v.index], moved, 'ADD')


def skirt_weights(ob, top_z, hem_z, leg_share=0.35, width=0.16):
    """Below top_z a skirt hangs from the hips: LowerTorso, plus a share of the upper leg on each side that grows
    towards the hem, so the hem swings a little with the stride instead of stretching around each leg."""
    names = ("LowerTorso", "LeftUpperLeg", "RightUpperLeg")
    groups = {n: (ob.vertex_groups.get(n) or ob.vertex_groups.new(name=n)) for n in names}
    for v in ob.data.vertices:
        c = ob.matrix_world @ v.co
        if c.z >= top_z:
            continue
        for g in ob.vertex_groups:
            g.remove([v.index])
        t = min(1.0, max(0.0, (top_z - c.z) / (top_z - hem_z)))
        s = min(1.0, max(0.0, 0.5 + c.x / width))          # 1 on her left side, 0 on her right
        wl, wr = leg_share * t * s, leg_share * t * (1 - s)
        groups["LowerTorso"].add([v.index], 1 - wl - wr, 'REPLACE')
        if wl > 0:
            groups["LeftUpperLeg"].add([v.index], wl, 'REPLACE')
        if wr > 0:
            groups["RightUpperLeg"].add([v.index], wr, 'REPLACE')


def reset_piece(ob):
    ob.vertex_groups.clear()
    for m in list(ob.modifiers):
        ob.modifiers.remove(m)


def rig_all():
    rig = build_armature()
    body = bpy.data.objects["VB_Body"]
    reset_piece(body)
    select_only(body, rig, active=rig)
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    missed = [v.index for v in body.data.vertices if not v.groups]
    rigid(body, "Head", lambda c: c.z > CHAR["head_rigid_z"])
    limit_and_normalise(body)

    for name in CHAR["cloth"]:
        ob = bpy.data.objects[name]
        reset_piece(ob)
        weights_from_body(ob, body)
        add_armature_mod(ob, rig)
    for name, k in CHAR.get("hips_follow", {}).items():
        damp(bpy.data.objects[name], LEG_BONES, k, "LowerTorso")
    for name, fn in CHAR.get("custom_weights", {}).items():
        fn(bpy.data.objects[name])
    for name, k in CHAR.get("arms_follow", {}).items():
        damp(bpy.data.objects[name], ARM_BONES, k, "UpperTorso")
    for name, (bone, pred) in CHAR.get("rigid", {}).items():
        ob = bpy.data.objects[name]
        if name not in CHAR["cloth"]:
            reset_piece(ob)
            add_armature_mod(ob, rig)
        rigid(ob, bone, pred)
    for name in CHAR["head_pieces"]:
        ob = bpy.data.objects[name]
        reset_piece(ob)
        rigid(ob, "Head")
        add_armature_mod(ob, rig)
    pieces = list(CHAR["cloth"]) + [n for n in CHAR.get("rigid", {}) if n not in CHAR["cloth"]] + list(CHAR["head_pieces"])
    for name in pieces:
        limit_and_normalise(bpy.data.objects[name])
    unweighted = {}
    for name in ["VB_Body"] + pieces:
        ob = bpy.data.objects[name]
        n = sum(1 for v in ob.data.vertices if not v.groups)
        if n:
            unweighted[name] = n
    return {"bones": len(rig.data.bones), "heat_missed": len(missed), "unweighted": unweighted}


# ---------------------------------------------------------------- test poses
def set_pose(rig, pose):
    """pose: {bone: [(world_axis, degrees), ...]} rotations about rest-frame world axes ('X','Y','Z'),
    applied after the parent's pose (so an elbow bend swings the forearm from wherever the upper arm now points).
    Everything else returns to rest."""
    world = {}

    def visit(pb):
        par = world.get(pb.parent.name, Quaternion()) if pb.parent else Quaternion()
        q = Quaternion()
        for axis, deg in pose.get(pb.name, ()):
            q = Matrix.Rotation(math.radians(deg), 3, axis).to_quaternion() @ q
        d = q @ par                                   # this bone's total rotation in rest/world axes
        world[pb.name] = d
        rel = par.inverted() @ d                      # the part this bone adds, in rest/world axes
        rest = pb.bone.matrix_local.to_3x3().to_quaternion()
        pb.rotation_mode = 'QUATERNION'
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = rest.inverted() @ rel @ rest
        for c in pb.children:
            visit(c)

    for pb in rig.pose.bones:
        if pb.parent is None:
            visit(pb)
    bpy.context.view_layer.update()


def pose_lib(name, t=0.0):
    """Test poses. Forward is -Y. Positive X rotation swings a hanging limb backwards."""
    down = {"LeftUpperArm": [("Y", 34)], "RightUpperArm": [("Y", -34)]}
    if name == "rest":
        return {}
    if name == "idle":
        return {**down, "LeftLowerArm": [("X", -8)], "RightLowerArm": [("X", -8)]}
    if name == "walk":
        sw = math.sin(t * 2 * math.pi)
        return {
            "LeftUpperArm": [("Y", 34), ("X", 22 * sw)], "RightUpperArm": [("Y", -34), ("X", -22 * sw)],
            "LeftLowerArm": [("X", -15)], "RightLowerArm": [("X", -15)],
            "LeftUpperLeg": [("X", -28 * sw)], "RightUpperLeg": [("X", 28 * sw)],
            "LeftLowerLeg": [("X", 30 * max(0, sw) + 8)], "RightLowerLeg": [("X", 30 * max(0, -sw) + 8)],
            "UpperTorso": [("Z", 6 * sw)],
        }
    if name == "carry":  # a sack or log held against the chest with both forearms
        return {
            "LeftUpperArm": [("Y", 30), ("X", -30)], "RightUpperArm": [("Y", -30), ("X", -30)],
            "LeftLowerArm": [("X", -85), ("Z", -20)], "RightLowerArm": [("X", -85), ("Z", 20)],
            "UpperTorso": [("X", 6)],
        }
    raise KeyError(name)
