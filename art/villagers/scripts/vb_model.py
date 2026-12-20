# Settleroot villager builder: geometry pass for the first adult (sheet male_01).
# Run inside Blender:  exec(open(r"<repo>/art/villagers/scripts/vb_model.py").read())
# Units: metres, Z up, the villager faces -Y. Ground is Z = 0. Height 1.70 m (Scale.luau AdultMaleHeight).
# Shapes are metaball blobs (surface radius about 0.57 x element radius), converted to mesh and decimated.
import bpy, math
from mathutils import Vector, Quaternion

K = 1 / 0.57  # element radius per metre of surface radius

# Per-villager settings read by vb_rig.py, vb_texture.py and vb_export.py (see vb_rig.py for the keys).
CHAR = {
    "tag": "VM01_AdultMale01", "prefix": "VM01", "rig": "VM01_Rig", "coll": "Villager_AdultMale01",
    "spine_z": (0.92, 1.13, 1.40, 1.70), "head_rigid_z": 1.47, "head_uv_z": 1.46,
    "cloth": ("VB_Shirt", "VB_Vest", "VB_Trousers", "VB_Boots", "VB_Belt", "VB_Satchel"),
    "rigid": {"VB_Belt": ("LowerTorso", None), "VB_Satchel": ("LowerTorso", lambda c: c.z < 1.0)},
    "head_pieces": ("VB_Hair",),
    "textures": "textures",
}
SIDE = (1, -1)  # +X is the villager's left, -X his right

# ---------- landmarks (metres) ----------
SH = Vector((0.185, 0.012, 1.385))        # left shoulder joint
A_POSE = math.radians(42)                 # arm angle away from the body, from vertical
ARM_DIR = Vector((math.sin(A_POSE), 0, -math.cos(A_POSE)))
L_UPPER, L_FORE, L_HAND = 0.285, 0.245, 0.175
HIP = Vector((0.094, 0.012, 0.905))
KNEE = Vector((0.100, 0.000, 0.495))
ANKLE = Vector((0.102, 0.022, 0.085))
TOE = Vector((0.104, -0.150, 0.030))


def mirror(v, s):
    return Vector((v.x * s, v.y, v.z))


def arm_points(s):
    sh = mirror(SH, s)
    d = mirror(ARM_DIR, s)
    el = sh + d * L_UPPER
    wr = el + d * L_FORE
    tip = wr + d * L_HAND
    return sh, el, wr, tip, d


def new_collection(name, parent=None):
    c = bpy.data.collections.get(name) or bpy.data.collections.new(name)
    p = parent or bpy.context.scene.collection
    if c.name not in [x.name for x in p.children]:
        p.children.link(c)
    return c


def quat_x_to(d):
    return Vector((1, 0, 0)).rotation_difference(d.normalized())


class Blob:
    def __init__(self, name, res=0.008):
        self.mb = bpy.data.metaballs.new(name + "_mb")
        self.mb.resolution = res
        self.mb.render_resolution = res
        self.mb.threshold = 0.6
        self.name = name

    def ball(self, co, s, neg=False, stiff=2.0):
        e = self.mb.elements.new(); e.type = 'BALL'; e.co = co; e.radius = s * K
        e.use_negative = neg; e.stiffness = stiff
        return e

    def ell(self, co, sx, sy, sz, rot=None, neg=False, stiff=2.0):
        r = max(sx, sy, sz)
        e = self.mb.elements.new(); e.type = 'ELLIPSOID'; e.co = co; e.radius = r * K
        e.size_x, e.size_y, e.size_z = sx / r, sy / r, sz / r
        if rot is not None:
            e.rotation = rot
        e.use_negative = neg; e.stiffness = stiff
        return e

    def cap(self, a, b, s, neg=False, stiff=2.0):
        a, b = Vector(a), Vector(b)
        d = b - a
        e = self.mb.elements.new(); e.type = 'CAPSULE'; e.co = (a + b) / 2; e.radius = s * K
        e.size_x = max(d.length / 2, 1e-4); e.rotation = quat_x_to(d)
        e.use_negative = neg; e.stiffness = stiff
        return e

    def taper(self, a, b, s0, s1, n=4):
        a, b = Vector(a), Vector(b)
        for i in range(n):
            t0, t1 = i / n, (i + 1) / n
            self.cap(a.lerp(b, t0), a.lerp(b, t1), s0 + (s1 - s0) * (t0 + t1) / 2)

    def to_mesh(self, coll, ratio=None, target_tris=None):
        ob = bpy.data.objects.new(self.name + "_tmp", self.mb)
        coll.objects.link(ob)
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        bpy.data.objects.remove(ob); bpy.data.metaballs.remove(self.mb)
        old = bpy.data.objects.get(self.name)
        if old:
            bpy.data.objects.remove(old)
        me.name = self.name
        mo = bpy.data.objects.new(self.name, me)
        coll.objects.link(mo)
        return mo


def tri_count(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    m = ob.evaluated_get(dg).to_mesh()
    n = sum(len(p.vertices) - 2 for p in m.polygons)
    ob.evaluated_get(dg).to_mesh_clear()
    return n


def finish(ob, tris, displace=None, smooth=True, cuts=()):
    """Cut openings on the dense mesh, optional displacement, then decimate to about `tris` triangles."""
    for pred in cuts:
        delete_faces(ob, pred)
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    if displace:
        tex = bpy.data.textures.get(ob.name + "_disp") or bpy.data.textures.new(ob.name + "_disp", 'CLOUDS')
        tex.noise_scale = displace[1]; tex.noise_depth = 1
        m = ob.modifiers.new("Displace", 'DISPLACE'); m.texture = tex; m.strength = displace[0]; m.mid_level = 0.5
        m.texture_coords = 'OBJECT' if False else 'LOCAL'
        bpy.ops.object.modifier_apply(modifier=m.name)
    cur = tri_count(ob)
    if cur > tris:
        m = ob.modifiers.new("Decimate", 'DECIMATE'); m.ratio = tris / cur
        bpy.ops.object.modifier_apply(modifier=m.name)
    if cuts:
        smooth_open_edges(ob)
    if smooth:
        bpy.ops.object.shade_smooth()
    return ob


def smooth_open_edges(ob, iters=6):
    """Relax the staircase left along cut openings: average each boundary vertex with its boundary neighbours."""
    import bmesh
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bverts = [v for v in bm.verts if v.is_boundary]
    for _ in range(iters):
        new = {}
        for v in bverts:
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2:
                new[v] = v.co * 0.5 + (nb[0].co + nb[1].co) * 0.25
        for v, co in new.items():
            v.co = co
    bm.to_mesh(ob.data); bm.free(); ob.data.update()


def delete_faces(ob, pred):
    import bmesh
    bm = bmesh.new(); bm.from_mesh(ob.data)
    kill = [f for f in bm.faces if pred(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bm.to_mesh(ob.data); bm.free(); ob.data.update()


# =====================================================================
def build_body(coll):
    b = Blob("VB_Body")
    # head and face
    b.ell((0, 0.004, 1.590), 0.074, 0.088, 0.110)
    b.ell((0, -0.018, 1.522), 0.060, 0.068, 0.056)          # jaw
    b.ell((0, -0.046, 1.498), 0.030, 0.028, 0.024)          # chin
    b.ell((0, -0.084, 1.556), 0.008, 0.012, 0.018, stiff=4) # nose, small and straight
    for s in SIDE:
        b.ell((0.072 * s, 0.006, 1.574), 0.010, 0.018, 0.026, stiff=4)  # ears
    # neck and torso
    b.cap((0, 0.012, 1.405), (0, 0.010, 1.505), 0.045)
    b.cap((-0.135, 0.016, 1.365), (0.135, 0.016, 1.365), 0.062)        # shoulder girdle
    b.ell((0, 0.000, 1.270), 0.150, 0.098, 0.120)                     # chest
    b.ell((0, -0.020, 1.300), 0.120, 0.070, 0.070)                    # pectorals
    b.ell((0, 0.010, 1.110), 0.128, 0.084, 0.115)                     # waist
    b.ell((0, 0.014, 0.960), 0.150, 0.094, 0.090)                     # pelvis
    for s in SIDE:
        b.ball((0.072 * s, 0.062, 0.905), 0.068)                      # seat
        sh, el, wr, tip, d = arm_points(s)
        b.ball(sh + Vector((0, 0, -0.01)), 0.058)                     # deltoid
        b.taper(sh, el, 0.047, 0.037)
        b.taper(el, wr, 0.037, 0.026)
        # hand: flat mitten along the arm, palm facing the body, thumb forward
        side = Vector((0, 1, 0)).cross(d).normalized()  # perpendicular in the arm plane
        rot = d.to_track_quat('X', 'Y')
        b.ell(wr + d * 0.070, 0.070, 0.044, 0.020, rot=Quaternion(rot))
        b.taper(wr + d * 0.020 + Vector((0, -0.030, 0)), wr + d * 0.075 + Vector((0, -0.048, 0)), 0.014, 0.011, n=2)
        # leg
        hip, knee, ank, toe = mirror(HIP, s), mirror(KNEE, s), mirror(ANKLE, s), mirror(TOE, s)
        b.taper(hip + Vector((0.01 * s, 0, 0.02)), knee, 0.078, 0.050)
        b.ell(knee + Vector((0, 0.022, -0.120)), 0.045, 0.048, 0.090)  # calf
        b.taper(knee, ank, 0.048, 0.032)
        b.ell((0.104 * s, -0.040, 0.038), 0.042, 0.112, 0.036)          # foot
    ob = b.to_mesh(coll)
    return finish(ob, 3200)


def build_hair(coll):
    b = Blob("VB_Hair", res=0.007)
    b.ell((0, 0.012, 1.628), 0.084, 0.098, 0.084)                     # cap
    for x, y, z, r in ((-0.045, -0.066, 1.668, 0.024), (0.000, -0.072, 1.676, 0.024),
                       (0.045, -0.064, 1.670, 0.022), (-0.070, -0.040, 1.650, 0.022),
                       (0.072, -0.036, 1.652, 0.020)):
        b.ball((x, y, z), r)                                          # waves along the hairline
    b.ell((0, 0.064, 1.560), 0.076, 0.036, 0.064)                     # back to the nape
    for s in SIDE:
        b.ell((0.076 * s, 0.024, 1.602), 0.020, 0.052, 0.052)         # sides over the ear tops
        b.ball((0.068 * s, 0.058, 1.540), 0.026)                      # curls behind the ears
    # carve the face: the forehead shows below the hairline
    b.ell((0, -0.090, 1.560), 0.090, 0.060, 0.082, neg=True)
    ob = b.to_mesh(coll)
    return finish(ob, 1100, displace=(0.010, 0.030))


def build_shirt(coll):
    b = Blob("VB_Shirt")
    b.cap((0, 0.012, 1.395), (0, 0.010, 1.440), 0.051)                # collar
    b.cap((-0.135, 0.016, 1.365), (0.135, 0.016, 1.365), 0.068)
    b.ell((0, 0.000, 1.268), 0.158, 0.106, 0.126)
    b.ell((0, -0.020, 1.300), 0.124, 0.076, 0.072)
    b.ell((0, 0.008, 1.105), 0.137, 0.094, 0.120)
    b.ell((0, 0.012, 0.975), 0.155, 0.100, 0.070)
    for s in SIDE:
        sh, el, wr, tip, d = arm_points(s)
        b.ball(sh + Vector((0, 0, -0.01)), 0.064)
        b.taper(sh, el - d * 0.03, 0.054, 0.048)                       # loose sleeve
        b.cap(el - d * 0.050, el + d * 0.012, 0.056)                   # rolled cuff above the elbow
    ob = b.to_mesh(coll)
    # keep the throat open: no fabric above the collarbone at the front
    return finish(ob, 1600, cuts=[lambda c: c.z > 1.40 and c.y < -0.02 and abs(c.x) < 0.035])


def build_vest(coll):
    b = Blob("VB_Vest")
    b.cap((-0.112, 0.016, 1.362), (0.112, 0.016, 1.362), 0.078)       # over the shoulder tops
    b.ell((0, 0.002, 1.262), 0.170, 0.118, 0.134)
    b.ell((0, -0.022, 1.296), 0.134, 0.088, 0.076)
    b.ell((0, 0.010, 1.105), 0.150, 0.108, 0.128)
    b.ell((0, 0.014, 0.945), 0.182, 0.122, 0.105)
    b.ell((0, 0.018, 0.880), 0.198, 0.134, 0.080)                     # seat
    b.ell((0, 0.016, 0.830), 0.212, 0.134, 0.070)                     # over the thigh tops
    b.ell((0, 0.016, 0.745), 0.214, 0.136, 0.120)                     # tails flare over the thighs
    ob = b.to_mesh(coll)
    cuts = [
        # V neckline down to the chest lacing
        lambda c: c.y < -0.02 and c.z > 1.23 and abs(c.x) < 0.030 + (c.z - 1.23) * 0.50,
        # neck hole
        lambda c: c.z > 1.41 and abs(c.x) < 0.065,
        # short front split below the belt
        lambda c: c.y < -0.03 and c.z < 0.90 and abs(c.x) < 0.012,
        # hem at 0.73 m, and an open bottom
        lambda c: c.z < 0.73,
    ]
    return finish(ob, 1500, cuts=cuts)


def build_trousers(coll):
    b = Blob("VB_Trousers")
    b.ell((0, 0.012, 0.990), 0.146, 0.096, 0.078)
    for s in SIDE:
        b.ball((0.070 * s, 0.058, 0.905), 0.070)
        hip, knee, ank = mirror(HIP, s), mirror(KNEE, s), mirror(ANKLE, s)
        b.taper(hip + Vector((0.00 * s, 0, 0.02)), knee, 0.080, 0.062)
        b.taper(knee, knee.lerp(ank, 0.60), 0.062, 0.054)
    ob = b.to_mesh(coll)
    return finish(ob, 1400, cuts=[lambda c: c.z > 1.03])


def build_boots(coll):
    b = Blob("VB_Boots")
    for s in SIDE:
        knee, ank = mirror(KNEE, s), mirror(ANKLE, s)
        top = knee.lerp(ank, 0.50)
        b.taper(top, ank, 0.060, 0.048)
        b.cap(top + Vector((0, 0, -0.015)), top + Vector((0, 0, 0.035)), 0.078)        # turned-down cuff
        b.ell((0.104 * s, -0.045, 0.048), 0.054, 0.124, 0.050)                       # foot, round toe
        b.ell((0.104 * s, -0.035, 0.014), 0.056, 0.126, 0.015, stiff=3)              # sole
    ob = b.to_mesh(coll)
    return finish(ob, 1300, cuts=[lambda c: c.z < 0.0])


def ring_band(name, coll, z, rx, ry, h, t, segs=40):
    import bmesh
    me = bpy.data.meshes.new(name); bm = bmesh.new()
    rows = []
    for (zz, grow) in ((z - h / 2, 0), (z + h / 2, 0)):
        rows.append([])
        for (off) in (0, t):
            ring = []
            for i in range(segs):
                a = 2 * math.pi * i / segs
                ring.append(bm.verts.new(((rx + off) * math.cos(a), (ry + off) * math.sin(a) + 0.012, zz)))
            rows[-1].append(ring)
    (bi, bo), (ti, to) = rows
    for i in range(segs):
        j = (i + 1) % segs
        bm.faces.new((bo[i], bo[j], to[j], to[i]))
        bm.faces.new((ti[i], ti[j], bi[j], bi[i]))
        bm.faces.new((to[i], to[j], ti[j], ti[i]))
        bm.faces.new((bi[i], bi[j], bo[j], bo[i]))
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); coll.objects.link(ob)
    return ob


def box(name, coll, center, size, bevel=0.006, rot_z=0.0):
    me = bpy.data.meshes.new(name)
    import bmesh
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect='EDGES')
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=__import__('mathutils').Matrix.Rotation(rot_z, 3, 'Z'))
    bmesh.ops.translate(bm, vec=center, verts=bm.verts)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); coll.objects.link(ob)
    return ob


def build_belt(coll):
    belt = ring_band("VB_Belt", coll, 0.985, 0.166, 0.112, 0.048, 0.010)
    buckle = box("VB_Buckle", coll, (0, -0.128, 0.985), (0.058, 0.012, 0.052), bevel=0.004)
    # join buckle into the belt mesh (one prop, two materials later via UV islands)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    belt.select_set(True); buckle.select_set(True)
    bpy.context.view_layer.objects.active = belt
    bpy.ops.object.join()
    return belt


def build_satchel(coll):
    bag = box("VB_Satchel", coll, (-0.205, -0.040, 0.880), (0.060, 0.175, 0.140), bevel=0.018, rot_z=math.radians(-8))
    flap = box("VB_SatchelFlap", coll, (-0.238, -0.040, 0.915), (0.008, 0.170, 0.090), bevel=0.003, rot_z=math.radians(-8))
    # strap: from the bag over the left (+X) shoulder and down the back, as a flat band
    pts = [(-0.200, -0.040, 0.960), (-0.150, -0.105, 1.120), (-0.020, -0.122, 1.250),
           (0.110, -0.098, 1.360), (0.170, -0.010, 1.440), (0.120, 0.105, 1.360),
           (0.000, 0.125, 1.230), (-0.140, 0.100, 1.080), (-0.200, 0.020, 0.960)]
    cu = bpy.data.curves.new("VB_Strap_cu", 'CURVE'); cu.dimensions = '3D'
    sp = cu.splines.new('POLY'); sp.points.add(len(pts) - 1)
    for p, co in zip(sp.points, pts):
        p.co = (*co, 1)
    sp.use_cyclic_u = True
    cu.extrude = 0.004; cu.bevel_depth = 0.0
    prof = bpy.data.curves.new("VB_Strap_prof", 'CURVE'); prof.dimensions = '2D'
    ps = prof.splines.new('POLY'); ps.points.add(3)
    for p, co in zip(ps.points, [(-0.018, -0.004), (0.018, -0.004), (0.018, 0.004), (-0.018, 0.004)]):
        p.co = (*co, 0, 1)
    ps.use_cyclic_u = True
    po = bpy.data.objects.new("VB_Strap_prof", prof); coll.objects.link(po)
    cu.bevel_mode = 'OBJECT'; cu.bevel_object = po; cu.extrude = 0
    so = bpy.data.objects.new("VB_Strap", cu); coll.objects.link(so)
    dg = bpy.context.evaluated_depsgraph_get()
    sme = bpy.data.meshes.new_from_object(so.evaluated_get(dg)); sme.name = "VB_Strap"
    bpy.data.objects.remove(so); bpy.data.objects.remove(po)
    smo = bpy.data.objects.new("VB_StrapMesh", sme); coll.objects.link(smo)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in (bag, flap, smo):
        o.select_set(True)
    bpy.context.view_layer.objects.active = bag
    bpy.ops.object.join()
    bpy.ops.object.shade_flat()
    return bag


def build_all():
    root = new_collection("Villager_AdultMale01")
    cols = {k: new_collection(f"VM01_{k}", root) for k in ("Body", "Hair", "Outfit_Everyday", "Gear")}
    for c in cols.values():
        for o in list(c.objects):
            bpy.data.objects.remove(o)
    out = {}
    out["Body"] = build_body(cols["Body"])
    out["Hair"] = build_hair(cols["Hair"])
    out["Shirt"] = build_shirt(cols["Outfit_Everyday"])
    out["Vest"] = build_vest(cols["Outfit_Everyday"])
    out["Trousers"] = build_trousers(cols["Outfit_Everyday"])
    out["Boots"] = build_boots(cols["Outfit_Everyday"])
    out["Belt"] = build_belt(cols["Outfit_Everyday"])
    out["Satchel"] = build_satchel(cols["Gear"])
    return {k: {"name": v.name, "tris": tri_count(v), "dims": [round(x, 3) for x in v.dimensions]} for k, v in out.items()}
