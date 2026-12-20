# Settleroot villager skeleton and skinning. Run after vb_model.py in the same namespace:
#   ns = {}; exec(open(".../vb_model.py").read(), ns); exec(open(".../vb_rig.py").read(), ns); ns["rig_all"]()
#
# Skeleton: R15 bone names so Roblox tooling recognises the parts. 16 bones:
#   Root > HumanoidRootPart > LowerTorso > UpperTorso > Head
#   UpperTorso > {Left,Right}UpperArm > LowerArm > Hand
#   LowerTorso > {Left,Right}UpperLeg > LowerLeg > Foot
# Rest pose is a 42 degree A-pose. Each vertex keeps at most 4 bone weights (the Roblox limit).
import bpy
from mathutils import Vector

RIG_NAME = "VM01_Rig"
CLOTH_OBJECTS = ("VB_Shirt", "VB_Vest", "VB_Trousers", "VB_Boots", "VB_Belt", "VB_Satchel")


def bone_table():
    t = [
        ("Root", None, (0, 0, 0), (0, 0, 0.20)),
        ("HumanoidRootPart", "Root", (0, 0.012, 0.92), (0, 0.012, 1.02)),
        ("LowerTorso", "HumanoidRootPart", (0, 0.012, 0.92), (0, 0.012, 1.13)),
        ("UpperTorso", "LowerTorso", (0, 0.012, 1.13), (0, 0.012, 1.40)),
        ("Head", "UpperTorso", (0, 0.012, 1.40), (0, 0.012, 1.70)),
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
    root = new_collection("Villager_AdultMale01")
    coll = new_collection("VM01_Rig", root)
    old = bpy.data.objects.get(RIG_NAME)
    if old:
        bpy.data.objects.remove(old)
    arm = bpy.data.armatures.new(RIG_NAME)
    ob = bpy.data.objects.new(RIG_NAME, arm)
    coll.objects.link(ob)
    arm.display_type = 'STICK'
    ob.show_in_front = True
    select_only(ob)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = {}
    for name, parent, h, tl in bone_table():
        b = arm.edit_bones.new(name)
        b.head = Vector(h); b.tail = Vector(tl)
        b.roll = 0
        if parent:
            b.parent = eb[parent]
            b.use_connect = False
        eb[name] = b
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


def weights_from_body(ob, body, rig):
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


def rig_all():
    rig = build_armature()
    body = bpy.data.objects["VB_Body"]
    body.vertex_groups.clear()
    for m in list(body.modifiers):
        body.modifiers.remove(m)
    select_only(body, rig, active=rig)
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    # every body vertex must have weights; report any the heat solver missed
    missed = [v.index for v in body.data.vertices if not v.groups]
    # head and neck stay rigid to the Head bone above the collar
    rigid(body, "Head", lambda c: c.z > 1.47)
    limit_and_normalise(body)

    for name in CLOTH_OBJECTS:
        ob = bpy.data.objects[name]
        for m in list(ob.modifiers):
            ob.modifiers.remove(m)
        weights_from_body(ob, body, rig)
        add_armature_mod(ob, rig)
    rigid(bpy.data.objects["VB_Belt"], "LowerTorso")
    rigid(bpy.data.objects["VB_Satchel"], "LowerTorso", lambda c: c.z < 1.0)
    hair = bpy.data.objects["VB_Hair"]
    hair.vertex_groups.clear()
    for m in list(hair.modifiers):
        hair.modifiers.remove(m)
    rigid(hair, "Head")
    add_armature_mod(hair, rig)
    for name in CLOTH_OBJECTS + ("VB_Hair",):
        limit_and_normalise(bpy.data.objects[name])
    unweighted = {}
    for name in ("VB_Body", "VB_Hair") + CLOTH_OBJECTS:
        ob = bpy.data.objects[name]
        n = sum(1 for v in ob.data.vertices if not v.groups)
        if n:
            unweighted[name] = n
    return {"bones": len(rig.data.bones), "heat_missed": len(missed), "unweighted": unweighted}


# ---------------------------------------------------------------- test poses
import math


from mathutils import Matrix, Quaternion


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
