# Settleroot villager VF01: adult woman from Cody's sheet adult_villagers/female_01.
# Outfit: linen chemise with elbow sleeves, green laced dress with an embroidered hem, cream apron with a
# stitched border, short brown wool capelet with a brass brooch, belt with brass buckle and a pouch, low shoes.
# Held prop: wicker basket of lavender in her right hand. Long wavy brown hair with a braid over her right shoulder.
#
# Run after vb_model.py, vb_rig.py, vb_texture.py and vb_export.py in the same namespace: this file overrides
# CHAR, the landmarks, the builders, PIECES and paint().  Height 1.60 m (Scale.luau AdultFemaleHeight).
import bpy, math
import numpy as np
from mathutils import Vector, Quaternion

CHAR = {
    "tag": "VF01_AdultFemale01", "prefix": "VF01", "rig": "VF01_Rig", "coll": "Villager_AdultFemale01",
    "spine_z": (0.865, 1.065, 1.315, 1.60), "head_rigid_z": 1.385, "head_uv_z": 1.375,
    "cloth": ("VB_Chemise", "VB_Dress", "VB_Apron", "VB_Capelet", "VB_Shoes", "VB_Belt"),
    "rigid": {"VB_Belt": ("LowerTorso", None), "VB_Basket": ("RightHand", None)},
    "custom_weights": {
        "VB_Dress": lambda ob: skirt_weights(ob, 0.98, HEM_Z, 0.50),
        "VB_Apron": lambda ob: skirt_weights(ob, 0.98, HEM_Z, 0.42),
    },
    "arms_follow": {"VB_Capelet": 0.25},
    "head_pieces": ("VB_Hair",),
    "textures": "textures/VF01",
}

# ---------- landmarks (metres); faces -Y, +X is her left ----------
SH = Vector((0.160, 0.011, 1.300))
A_POSE = math.radians(42)
ARM_DIR = Vector((math.sin(A_POSE), 0, -math.cos(A_POSE)))
L_UPPER, L_FORE, L_HAND = 0.265, 0.228, 0.160
HIP = Vector((0.090, 0.011, 0.850))
KNEE = Vector((0.092, 0.000, 0.465))
ANKLE = Vector((0.094, 0.020, 0.080))
TOE = Vector((0.096, -0.135, 0.028))

HEM_Z = 0.135      # skirt hem
WAIST_Z = 1.005    # belt line


def build_body(coll):
    b = Blob("VB_Body")
    b.ell((0, 0.004, 1.497), 0.068, 0.082, 0.102)                     # head
    b.ell((0, -0.016, 1.434), 0.052, 0.060, 0.048)                    # jaw
    b.ell((0, -0.040, 1.413), 0.025, 0.024, 0.020)                    # chin
    b.ell((0, -0.078, 1.466), 0.007, 0.011, 0.015, stiff=4)           # nose
    for s in SIDE:
        b.ell((0.066 * s, 0.006, 1.482), 0.009, 0.016, 0.023, stiff=4)  # ears
    b.cap((0, 0.011, 1.320), (0, 0.009, 1.415), 0.039)                # neck
    b.cap((-0.118, 0.014, 1.284), (0.118, 0.014, 1.284), 0.052)       # shoulders
    b.ell((0, 0.002, 1.195), 0.132, 0.088, 0.108)                     # ribcage
    for s in SIDE:
        b.ball((0.047 * s, -0.058, 1.200), 0.050)                     # bust
    b.ell((0, 0.008, 1.045), 0.108, 0.076, 0.100)                     # waist
    b.ell((0, 0.012, 0.905), 0.152, 0.094, 0.088)                     # hips
    for s in SIDE:
        b.ball((0.074 * s, 0.056, 0.862), 0.068)                      # seat
        sh, el, wr, tip, d = arm_points(s)
        b.ball(sh + Vector((0, 0, -0.01)), 0.050)
        b.taper(sh, el, 0.040, 0.032)
        b.taper(el, wr, 0.032, 0.023)
        rot = d.to_track_quat('X', 'Y')
        b.ell(wr + d * 0.064, 0.064, 0.040, 0.018, rot=Quaternion(rot))
        b.taper(wr + d * 0.018 + Vector((0, -0.027, 0)), wr + d * 0.068 + Vector((0, -0.043, 0)), 0.012, 0.010, n=2)
        hip, knee, ank = mirror(HIP, s), mirror(KNEE, s), mirror(ANKLE, s)
        b.taper(hip + Vector((0.008 * s, 0, 0.02)), knee, 0.074, 0.046)
        b.ell(knee + Vector((0, 0.020, -0.110)), 0.040, 0.043, 0.082)  # calf
        b.taper(knee, ank, 0.044, 0.029)
        b.ell((0.096 * s, -0.036, 0.035), 0.037, 0.100, 0.032)          # foot
    ob = b.to_mesh(coll)
    return finish(ob, 3200)


def build_hair(coll):
    b = Blob("VB_Hair", res=0.007)
    b.ell((0, 0.014, 1.538), 0.082, 0.094, 0.082)                     # crown
    for x, y, z, r in ((-0.050, -0.058, 1.566, 0.022), (-0.010, -0.068, 1.578, 0.020),
                       (0.035, -0.062, 1.572, 0.022), (0.064, -0.034, 1.548, 0.022),
                       (-0.070, -0.030, 1.545, 0.022)):
        b.ball((x, y, z), r)                                          # waves at the hairline, parted to her left
    b.ell((0, 0.062, 1.420), 0.090, 0.048, 0.120)                     # long hair down the back
    b.ell((0, 0.070, 1.300), 0.085, 0.040, 0.060)
    for s in SIDE:
        b.ell((0.074 * s, 0.020, 1.470), 0.024, 0.055, 0.075)         # sides past the ears
        b.ball((0.082 * s, 0.052, 1.360), 0.032)                      # loose curls on the shoulders
    # braid over her right shoulder (-X) down to the bust, as on the sheet
    pts = [(-0.072, -0.005, 1.420), (-0.094, -0.050, 1.355), (-0.102, -0.092, 1.290),
           (-0.100, -0.112, 1.225), (-0.095, -0.120, 1.160), (-0.090, -0.122, 1.100)]
    # a continuous plait: balls every ~1.5 cm along the path, tapering to the tie
    path = [Vector(q) for q in pts]
    n = 18
    for i in range(n + 1):
        t = i / n * (len(path) - 1)
        k = min(int(t), len(path) - 2)
        q = path[k].lerp(path[k + 1], t - k)
        b.ball(q, 0.024 - 0.008 * i / n)
    b.ell((0, -0.086, 1.465), 0.084, 0.058, 0.080, neg=True)          # carve the face
    ob = b.to_mesh(coll)
    return finish(ob, 1300, displace=(0.009, 0.030))


def build_chemise(coll):
    b = Blob("VB_Chemise")
    b.cap((0, 0.011, 1.318), (0, 0.010, 1.345), 0.047)                # round neckline
    b.cap((-0.118, 0.014, 1.284), (0.118, 0.014, 1.284), 0.057)
    b.ell((0, 0.002, 1.195), 0.142, 0.098, 0.108)
    for s in SIDE:
        b.ball((0.047 * s, -0.062, 1.200), 0.058)
        sh, el, wr, tip, d = arm_points(s)
        b.ball(sh + Vector((0, 0, -0.01)), 0.055)
        b.taper(sh, el + d * 0.02, 0.050, 0.046)                      # full sleeve
        b.cap(el + d * 0.010, el + d * 0.060, 0.052)                  # rolled cuff just below the elbow
    ob = b.to_mesh(coll)
    return finish(ob, 1500, cuts=[lambda c: c.z > 1.335 and c.y < 0.03, lambda c: c.z < 1.08])


# skirt silhouette: (height, half-width); depth is SKIRT_DEPTH x the width, centred SKIRT_Y
SKIRT_PROFILE = [(1.030, 0.128), (0.960, 0.160), (0.860, 0.200), (0.700, 0.234), (0.520, 0.256),
                 (0.340, 0.272), (0.200, 0.282), (HEM_Z, 0.287)]
SKIRT_DEPTH, SKIRT_Y = 0.90, 0.020


def skirt_radius(z, grow=0.0):
    zs = [p[0] for p in reversed(SKIRT_PROFILE)]; rs = [p[1] for p in reversed(SKIRT_PROFILE)]
    return float(np.interp(z, zs, rs)) + grow


def lathe(name, coll, z_top, z_bot, grow=0.0, rows=26, segs=40, x_span=None):
    """A smooth skirt surface (or, with x_span, only the front panel between -x_span and +x_span)."""
    import bmesh
    me = bpy.data.meshes.new(name); bm = bmesh.new()
    grid = []
    for i in range(rows + 1):
        t = i / rows
        z = z_top + (z_bot - z_top) * (t ** 0.85)
        rx = skirt_radius(z, grow); ry = rx * SKIRT_DEPTH
        row = []
        if x_span is None:
            for j in range(segs):
                a = 2 * math.pi * j / segs
                row.append(bm.verts.new((rx * math.sin(a), SKIRT_Y - ry * math.cos(a), z)))
        else:
            for j in range(segs + 1):
                xx = -x_span + 2 * x_span * j / segs
                yy = SKIRT_Y - ry * math.sqrt(max(0.0, 1 - (xx / rx) ** 2))
                row.append(bm.verts.new((xx, yy, z)))
        grid.append(row)
    n = len(grid[0])
    for a, c in zip(grid, grid[1:]):
        for j in range(n if x_span is None else n - 1):
            k = (j + 1) % n
            bm.faces.new((a[j], a[k], c[k], c[j]))
    # normals must face outwards: Roblox culls back faces (new bmesh faces have no normal until updated)
    bm.normal_update()
    for f in bm.faces:
        cen = f.calc_center_median()
        if f.normal.dot(Vector((cen.x, cen.y - SKIRT_Y, 0))) < 0:
            f.normal_flip()
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); coll.objects.link(ob)
    return ob


def join(objs):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    return objs[0]


def build_dress(coll):
    b = Blob("VB_Dress", res=0.008)
    # laced bodice, sleeveless, over the chemise; the skirt is a separate smooth surface joined below
    b.ell((0, 0.004, 1.185), 0.150, 0.104, 0.112)
    for s in SIDE:
        b.ball((0.047 * s, -0.064, 1.196), 0.060)
    b.ell((0, 0.010, 1.040), 0.126, 0.094, 0.090)
    bod = b.to_mesh(coll)
    bod = finish(bod, 1400, cuts=[
        lambda c: c.z > 1.255,                                        # square neckline
        lambda c: c.z > 1.215 and abs(c.x) > 0.128,                   # straps sit inside the shoulder
        lambda c: c.z < 0.985,                                        # the skirt takes over below the belt
    ])
    sk = lathe("VB_Skirt", coll, 1.035, HEM_Z)
    ob = join([bod, sk])
    bpy.ops.object.shade_smooth()
    return ob


def build_apron(coll):
    ob = lathe("VB_Apron", coll, WAIST_Z - 0.008, 0.255, grow=0.010, rows=16, segs=12, x_span=0.150)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.shade_smooth()
    return ob


def build_capelet(coll):
    b = Blob("VB_Capelet", res=0.008)
    b.cap((-0.112, 0.016, 1.292), (0.112, 0.016, 1.292), 0.074)       # over the shoulders
    b.ell((0, 0.034, 1.215), 0.166, 0.126, 0.095)                     # the upper back
    for s in SIDE:
        sh, el, wr, tip, d = arm_points(s)
        b.ball(sh + d * 0.025, 0.064)
    ob = b.to_mesh(coll)
    cuts = [
        lambda c: c.z > 1.325 and abs(c.x) < 0.072,                   # neck opening
        lambda c: c.y < -0.035 and abs(c.x) < 0.065 and c.z < 1.31,   # open front
        lambda c: c.z < 1.150,                                        # hem at the upper arm
    ]
    return finish(ob, 900, cuts=cuts)


def build_shoes(coll):
    b = Blob("VB_Shoes")
    for s in SIDE:
        ank = mirror(ANKLE, s)
        b.taper(ank + Vector((0, 0, 0.045)), ank, 0.040, 0.038)
        b.ell((0.096 * s, -0.040, 0.044), 0.048, 0.112, 0.045)
        b.ell((0.096 * s, -0.032, 0.012), 0.050, 0.114, 0.013, stiff=3)
    ob = b.to_mesh(coll)
    return finish(ob, 900, cuts=[lambda c: c.z < 0.0])


def build_belt(coll):
    # sized to sit on the dress at the waist (ring_band adds 0.012 to y, matching SKIRT_Y)
    rx = skirt_radius(WAIST_Z) + 0.006
    ry = rx * SKIRT_DEPTH
    belt = ring_band("VB_Belt", coll, WAIST_Z, rx, ry, 0.040, 0.009)
    front = 0.012 - ry - 0.010
    buckle = box("VB_Buckle", coll, (0, front, WAIST_Z), (0.048, 0.010, 0.044), bevel=0.004)
    pouch = box("VB_Pouch", coll, (-0.070, front + 0.004, WAIST_Z - 0.062), (0.078, 0.030, 0.072), bevel=0.010)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in (belt, buckle, pouch):
        o.select_set(True)
    bpy.context.view_layer.objects.active = belt
    bpy.ops.object.join()
    return belt


def build_basket(coll):
    """Wicker basket of lavender, held in her right hand (rest pose: at the right hand, handle in the palm)."""
    import bmesh
    from mathutils import Matrix
    sh, el, wr, tip, d = arm_points(-1)
    grip = wr + d * 0.065                     # middle of the palm
    me = bpy.data.meshes.new("VB_Basket"); bm = bmesh.new()
    # bowl: an open cylinder that narrows to the base, with a rim
    segs, rows = 20, [(0.0, 0.085), (0.02, 0.092), (0.10, 0.112), (0.115, 0.118)]
    rings = []
    for z, r in rows:
        rings.append([bm.verts.new((r * math.cos(2 * math.pi * i / segs), r * 0.72 * math.sin(2 * math.pi * i / segs), z)) for i in range(segs)])
    for a, c in zip(rings, rings[1:]):
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((a[i], a[j], c[j], c[i]))
    bm.faces.new(list(reversed(rings[0])))
    # handle arch over the top, along X
    hv = []
    for k in range(13):
        a = math.pi * k / 12
        hv.append(Vector((0.112 * math.cos(a), 0, 0.115 + 0.11 * math.sin(a))))
    for p0, p1 in zip(hv, hv[1:]):
        mid, dv = (p0 + p1) / 2, p1 - p0
        r = bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.006, radius2=0.006, depth=dv.length * 1.08,
                                  matrix=Matrix.Translation(mid) @ dv.to_track_quat('Z', 'Y').to_matrix().to_4x4())
    # lavender sprigs and leaves poking out of the top
    import random
    rnd = random.Random(4)
    for k in range(14):
        x, y = rnd.uniform(-0.08, 0.08), rnd.uniform(-0.05, 0.05)
        h = rnd.uniform(0.07, 0.13)
        tilt = Vector((x * 0.8, y * 0.8, 1)).normalized()
        base = Vector((x, y, 0.10))
        bmesh.ops.create_cone(bm, cap_ends=True, segments=5, radius1=0.010 if k % 3 else 0.016,
                              radius2=0.004, depth=h,
                              matrix=Matrix.Translation(base + tilt * h / 2) @ tilt.to_track_quat('Z', 'Y').to_matrix().to_4x4())
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new("VB_Basket", me); coll.objects.link(ob)
    # hang it from the hand: handle top at the grip
    top = Vector((0, 0, 0.115 + 0.11))
    ob.location = grip - top + Vector((0, 0, -0.01))
    globals()["BASKET_ORIGIN"] = tuple(ob.location)
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.shade_flat()
    return ob


def build_all():
    root = new_collection(CHAR["coll"])
    p = CHAR["prefix"]
    cols = {k: new_collection(f"{p}_{k}", root) for k in ("Body", "Hair", "Outfit_Everyday", "Gear")}
    for c in cols.values():
        for o in list(c.objects):
            bpy.data.objects.remove(o)
    out = {
        "Body": build_body(cols["Body"]), "Hair": build_hair(cols["Hair"]),
        "Chemise": build_chemise(cols["Outfit_Everyday"]), "Dress": build_dress(cols["Outfit_Everyday"]),
        "Apron": build_apron(cols["Outfit_Everyday"]), "Capelet": build_capelet(cols["Outfit_Everyday"]),
        "Shoes": build_shoes(cols["Outfit_Everyday"]), "Belt": build_belt(cols["Outfit_Everyday"]),
        "Basket": build_basket(cols["Gear"]),
    }
    return {k: {"tris": tri_count(v), "dims": [round(x, 3) for x in v.dimensions]} for k, v in out.items()}


# ---------------------------------------------------------------- textures
PIECES = {"VB_Body": 1024, "VB_Hair": 512, "VB_Chemise": 512, "VB_Dress": 1024, "VB_Apron": 512,
          "VB_Capelet": 512, "VB_Shoes": 256, "VB_Belt": 256, "VB_Basket": 256}
COL.update({
    "skin": "#DCB596", "lip": "#B5766A", "brow": "#5A3826", "hair": "#5E3A22",
    "chemise": "#D3C3A0", "dress": "#5B6A3E", "dress_dark": "#45512F", "trim": "#CDBB8E",
    "apron": "#D9CDB0", "apron_trim": "#A88E5E", "cape": "#6E4A30", "shoe": "#5A3B26",
    "wicker": "#A07A45", "lavender": "#8C7BB0", "leaf": "#6E7F4A",
})


def paint(name, pos, ao, size):
    p = pos[..., :3]
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    occ = np.clip(ao[..., 0], 0, 1)
    shade = 0.55 + 0.45 * occ
    n1 = fbm(p, 40.0)
    n2 = fbm(p, 160.0, 2)
    u = np.arange(size, dtype=np.float32)
    uu, vv = np.meshgrid(u, u)
    weave = 0.5 + 0.5 * np.sin(uu * 1.9) * np.sin(vv * 1.9)
    ang = np.arctan2(x, -y)  # around the body, 0 at the front

    def base(c, amp=0.12, fine=0.06):
        return srgb(COL[c])[None, None, :] * (1 + amp * (n1[..., None] - 0.5) * 2 + fine * (n2[..., None] - 0.5) * 2)

    if name == "VB_Body":
        col = base("skin", 0.05, 0.02)
        col = paint_face(col, p, occ, {"eye": (0.028, 1.490, 0.0105, 0.0085), "brow": (1.509, 0.019, 0.0032, 0.004),
                                       "mouth": (1.433, 0.017), "nostril": 1.452})
        col = col * (0.75 + 0.25 * occ[..., None])
    elif name == "VB_Hair":
        streak = fbm(p * np.array([1, 1, 0.25]), 220.0, 2)
        col = srgb(COL["hair"]) * (0.80 + 0.45 * streak[..., None] + 0.15 * (n1[..., None] - 0.5))
        braid = (x < -0.06) & (y < -0.02) & (z < 1.40)
        plait = 0.75 + 0.25 * np.abs(np.sin((z + 0.6 * y) * 260))  # crossing strands on the braid
        col[braid] = col[braid] * plait[braid][..., None]
        col = col * shade[..., None]
    elif name == "VB_Chemise":
        col = base("chemise", 0.08, 0.06) * (0.94 + 0.06 * weave[..., None]) * shade[..., None]
    elif name == "VB_Dress":
        col = base("dress", 0.10, 0.07) * (0.94 + 0.06 * weave[..., None])
        # embroidered hem band: cream band with a zigzag, as on the sheet
        band = (z > HEM_Z + 0.012) & (z < HEM_Z + 0.050)
        zig = np.abs(((ang * 18 / math.pi) % 2) - 1)               # 0..1 triangle wave around the skirt
        stitch = band & (np.abs((z - HEM_Z - 0.031) / 0.012 - (zig * 2 - 1)) < 0.35)
        col[band] = srgb(COL["trim"]) * 0.92
        col[stitch] = srgb(COL["dress_dark"])
        edge = (z > HEM_Z) & (z < HEM_Z + 0.012)
        col[edge] = srgb(COL["dress_dark"])
        # front lacing on the bodice: dark crossing cord between two rows of eyelets
        lace_zone = (y < -0.05) & (np.abs(x) < 0.028) & (z > 1.065) & (z < 1.245)
        cross = np.abs(np.abs(x) - 0.024 * np.abs(((z - 1.065) / 0.03) % 2 - 1)) < 0.0025
        col[lace_zone & cross] = srgb(COL["cape"]) * 0.6
        bodice_edge = (y < -0.03) & (z > 1.232) & (z < 1.255)
        col[bodice_edge] = srgb(COL["dress_dark"])
        col = col * shade[..., None]
    elif name == "VB_Apron":
        col = base("apron", 0.06, 0.05) * (0.95 + 0.05 * weave[..., None])
        border = (np.abs(x) > 0.122) | (z < 0.290)
        dots = border & ((np.sin(x * 420) * np.sin(z * 420)) > 0.55)
        col[border] = srgb(COL["apron_trim"]) * 1.15
        col[dots] = srgb(COL["dress_dark"])
        col = col * shade[..., None]
    elif name == "VB_Capelet":
        col = base("cape", 0.14, 0.08) * (0.93 + 0.07 * weave[..., None])
        brooch = (((x - 0.088) ** 2 + (z - 1.262) ** 2) < 0.016 ** 2) & (y < -0.04)
        col[brooch] = srgb(COL["brass"]) * (0.9 + 0.2 * n2[brooch][..., None])
        ring = (np.abs(np.sqrt((x - 0.088) ** 2 + (z - 1.262) ** 2) - 0.010) < 0.002) & (y < -0.04)
        col[ring] = srgb(COL["brass"]) * 0.7
        col = col * shade[..., None]
    elif name == "VB_Shoes":
        col = base("shoe", 0.16, 0.05)
        col[z < 0.022] = srgb(COL["sole"])
        col = col * shade[..., None]
    elif name == "VB_Belt":
        col = base("leather_dark", 0.14, 0.05)
        buckle = (y < -0.106) & (np.abs(x) < 0.026) & (np.abs(z - WAIST_Z) < 0.024)
        col[buckle] = srgb(COL["brass"])
        pouch = (z < WAIST_Z - 0.025)
        col[pouch] = base("leather", 0.18, 0.06)[pouch]
        col = col * shade[..., None]
    elif name == "VB_Basket":
        _, _, wr_, _, d_ = arm_points(-1)
        ox, oy, oz = wr_ + d_ * 0.065 - Vector((0, 0, 0.225)) + Vector((0, 0, -0.01))  # same as build_basket
        lx, ly, lz = x - ox, y - oy, z - oz
        wick = 0.75 + 0.25 * np.abs(np.sin(lz * 380 + np.sign(np.sin(np.arctan2(ly, lx) * 20)) * 1.5))
        col = base("wicker", 0.10, 0.05) * wick[..., None]
        handle = (np.abs(np.sqrt(lx ** 2 + (lz - 0.115) ** 2) - 0.112) < 0.012) & (np.abs(ly) < 0.012) & (lz > 0.11)
        plants = (lz > 0.105) & ~handle & (np.sqrt(lx ** 2 + ly ** 2) < 0.105)
        flower = plants & (lz > 0.15) & (n2 > 0.45)
        col[plants] = srgb(COL["leaf"]) * (0.9 + 0.2 * n1[plants][..., None])
        col[flower] = srgb(COL["lavender"]) * (0.9 + 0.2 * n2[flower][..., None])
        col = col * shade[..., None]
    else:
        raise KeyError(name)
    return finish_rgba(col)
