# Settleroot villager VG01: child (girl) from Cody's sheet children_assets/girl_01.
# Outfit: cream short-sleeved chemise, green pinafore dress to mid-shin with toggles at the neck, a cream petticoat
# showing under the hem, cream apron tied with a brown sash and bow, brown laced boots. Brown hair parted in the
# middle with two plaits worn in front of the shoulders. Height 1.15 m (Scale.luau ChildHeight).
#
# Run after vb_model, vb_rig, vb_texture, vb_export and vb_female01 in the same namespace. Like the boy, she is
# authored at the adult woman's size, reusing her helpers (lathe skirts, skirt weights), and then every piece is warped
# to child proportions: body scaled by B, head by H, blended over the neck. Rig landmarks are warped the same way
# and the painter un-warps baked positions back to adult coordinates.
import bpy, math
import numpy as np
from mathutils import Vector, Quaternion

H = 0.88
Z0, Z1 = 1.33, 1.40           # neck blend band, in adult (female) heights
ADULT = {k: globals()[k].copy() if hasattr(globals()[k], "copy") else globals()[k]
         for k in ("SH", "ARM_DIR", "L_UPPER", "L_FORE", "L_HAND", "HIP", "KNEE", "ANKLE", "TOE")}
HEM_Z = 0.36                  # dress hem (adult heights): mid-shin on the child
SLIP_Z = 0.295                # petticoat hem
WAIST_Z = 1.005
SKIRT_PROFILE = [(1.030, 0.128), (0.960, 0.165), (0.860, 0.212), (0.700, 0.252), (0.520, 0.278),
                 (0.360, 0.294), (0.280, 0.300)]


def _kk(z, b):
    t = np.clip((np.asarray(z, dtype=np.float64) - Z0) / (Z1 - Z0), 0, 1)
    t = t * t * (3 - 2 * t)
    return b + (H - b) * t


_ZS = np.linspace(-0.2, 2.2, 4801)


def _table(b):
    k = _kk(_ZS, b)
    zw = np.concatenate([[0.0], np.cumsum(0.5 * (k[1:] + k[:-1]) * np.diff(_ZS))])
    return zw + b * _ZS[0]


# body scale chosen so the top of the hair (1.62 m on the woman) lands at 1.15 m
_b_lo, _b_hi = 0.4, 0.9
for _ in range(40):
    _b = 0.5 * (_b_lo + _b_hi)
    if np.interp(1.62, _ZS, _table(_b)) > 1.15:
        _b_hi = _b
    else:
        _b_lo = _b
B = _b
_ZW = _table(B)


def _k(z):
    return _kk(z, B)


def warp_z(z):
    return np.interp(z, _ZS, _ZW)


def unwarp_z(z):
    return np.interp(z, _ZW, _ZS)


def warp_point(p):
    k = float(_k(p[2]))
    return Vector((p[0] * k, p[1] * k, float(warp_z(p[2]))))


def warp_object(ob):
    me = ob.data
    co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    k = _k(co[:, 2])
    out = np.column_stack([co[:, 0] * k, co[:, 1] * k, warp_z(co[:, 2])])
    me.vertices.foreach_set("co", out.ravel()); me.update()


CHAR = {
    "tag": "VG01_ChildGirl01", "prefix": "VG01", "rig": "VG01_Rig", "coll": "Villager_ChildGirl01",
    "spine_z": tuple(float(warp_z(z)) for z in (0.865, 1.065, 1.315, 1.60)),
    "head_rigid_z": float(warp_z(1.385)), "head_uv_z": float(warp_z(1.375)),
    "cloth": ("VB_Chemise", "VB_Dress", "VB_Petticoat", "VB_Apron", "VB_Boots", "VB_Sash"),
    "rigid": {"VB_Sash": ("LowerTorso", None)},
    "custom_weights": {
        "VB_Dress": lambda ob: skirt_weights(ob, warp_z(0.98), warp_z(HEM_Z), 0.50),
        "VB_Petticoat": lambda ob: skirt_weights(ob, warp_z(0.98), warp_z(SLIP_Z), 0.52),
        "VB_Apron": lambda ob: skirt_weights(ob, warp_z(0.98), warp_z(HEM_Z), 0.42),
    },
    "head_pieces": ("VB_Hair",),
    "textures": "textures/VG01",
}


def set_landmarks(child):
    g = globals()
    for k, v in ADULT.items():
        g[k] = v.copy() if hasattr(v, "copy") else v
    if child:
        for k in ("SH", "HIP", "KNEE", "ANKLE", "TOE"):
            g[k] = warp_point(ADULT[k])
        for k in ("L_UPPER", "L_FORE", "L_HAND"):
            g[k] = ADULT[k] * B


# ---------------------------------------------------------------- pieces (authored at adult size)
def build_body(coll):
    b = Blob("VB_Body")
    b.ell((0, 0.004, 1.497), 0.068, 0.082, 0.102)                     # head
    b.ell((0, -0.016, 1.436), 0.054, 0.062, 0.050)                    # round cheeks and jaw
    b.ell((0, -0.040, 1.415), 0.025, 0.024, 0.020)                    # chin
    b.ell((0, -0.078, 1.466), 0.007, 0.010, 0.013, stiff=4)           # small nose
    for s in SIDE:
        b.ell((0.066 * s, 0.006, 1.482), 0.009, 0.016, 0.023, stiff=4)
    b.cap((0, 0.011, 1.320), (0, 0.009, 1.415), 0.040)                # neck
    b.cap((-0.112, 0.014, 1.284), (0.112, 0.014, 1.284), 0.052)       # shoulders
    b.ell((0, 0.004, 1.190), 0.128, 0.086, 0.110)                     # chest, no bust
    b.ell((0, 0.008, 1.045), 0.118, 0.080, 0.100)                     # straight child's waist
    b.ell((0, 0.012, 0.905), 0.140, 0.090, 0.088)
    for s in SIDE:
        b.ball((0.070 * s, 0.054, 0.862), 0.064)
        sh, el, wr, tip, d = arm_points(s)
        b.ball(sh + Vector((0, 0, -0.01)), 0.050)
        b.taper(sh, el, 0.040, 0.032)
        b.taper(el, wr, 0.032, 0.024)
        rot = d.to_track_quat('X', 'Y')
        b.ell(wr + d * 0.064, 0.064, 0.040, 0.019, rot=Quaternion(rot))
        b.taper(wr + d * 0.018 + Vector((0, -0.027, 0)), wr + d * 0.068 + Vector((0, -0.043, 0)), 0.012, 0.010, n=2)
        hip, knee, ank = mirror(HIP, s), mirror(KNEE, s), mirror(ANKLE, s)
        b.taper(hip + Vector((0.008 * s, 0, 0.02)), knee, 0.072, 0.046)
        b.ell(knee + Vector((0, 0.020, -0.110)), 0.040, 0.042, 0.082)
        b.taper(knee, ank, 0.044, 0.030)
        b.ell((0.096 * s, -0.036, 0.035), 0.037, 0.100, 0.032)
    ob = b.to_mesh(coll)
    return finish(ob, 3200)


def build_hair(coll):
    b = Blob("VB_Hair", res=0.007)
    b.ell((0, 0.014, 1.538), 0.082, 0.094, 0.082)                     # crown
    for s in SIDE:
        b.ell((0.040 * s, -0.050, 1.572), 0.040, 0.030, 0.024)        # smooth sides of a centre parting
        b.ell((0.072 * s, 0.000, 1.490), 0.024, 0.060, 0.070)         # over the ears
    b.ell((0, 0.062, 1.455), 0.084, 0.044, 0.080)                     # back, gathered into the plaits
    # two plaits from behind the ears, forward over the shoulders, down the front to the chest
    for s in SIDE:
        pts = [Vector((0.078 * s, 0.020, 1.440)), Vector((0.104 * s, -0.020, 1.370)),
               Vector((0.118 * s, -0.060, 1.300)), Vector((0.120 * s, -0.082, 1.230)),
               Vector((0.118 * s, -0.090, 1.165))]
        n = 16
        for i in range(n + 1):
            t = i / n * (len(pts) - 1)
            k = min(int(t), len(pts) - 2)
            b.ball(pts[k].lerp(pts[k + 1], t - k), 0.026 - 0.007 * i / n)
        b.ball(pts[-1] + Vector((0, -0.002, -0.032)), 0.020)          # loose tuft below the tie
    b.ell((0, -0.086, 1.465), 0.084, 0.058, 0.080, neg=True)          # carve the face
    ob = b.to_mesh(coll)
    return finish(ob, 1300, displace=(0.006, 0.030))


def build_chemise(coll):
    b = Blob("VB_Chemise")
    b.cap((0, 0.011, 1.318), (0, 0.010, 1.345), 0.048)                # round neckline
    b.cap((-0.112, 0.014, 1.284), (0.112, 0.014, 1.284), 0.063)
    b.ell((0, 0.004, 1.190), 0.138, 0.096, 0.112)
    for s in SIDE:
        sh, el, wr, tip, d = arm_points(s)
        b.ball(sh + Vector((0, 0, -0.005)), 0.064)                    # covers the shoulder joint
        b.ball(sh + d * 0.045, 0.066)                                 # short puffed sleeve
        b.cap(sh + d * 0.06, sh + d * 0.125, 0.050)
    ob = b.to_mesh(coll)
    return finish(ob, 1300, cuts=[lambda c: c.z > 1.335 and c.y < 0.03, lambda c: c.z < 1.08])


def build_dress(coll):
    b = Blob("VB_Dress", res=0.008)
    b.ell((0, 0.004, 1.180), 0.146, 0.102, 0.114)                     # sleeveless bodice
    b.ell((0, 0.010, 1.040), 0.128, 0.092, 0.090)
    bod = b.to_mesh(coll)
    bod = finish(bod, 1200, cuts=[
        lambda c: c.z > 1.262,                                        # neckline
        lambda c: c.z > 1.205 and abs(c.x) > 0.118,                   # straps
        lambda c: c.z < 0.985,
    ])
    sk = lathe("VB_DressSkirt", coll, 1.035, HEM_Z)
    ob = join([bod, sk])
    bpy.ops.object.shade_smooth()
    return ob


def build_petticoat(coll):
    ob = lathe("VB_Petticoat", coll, 0.62, SLIP_Z, grow=-0.008, rows=12, segs=36)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.shade_smooth()
    return ob


def build_apron(coll):
    ob = lathe("VB_Apron", coll, WAIST_Z - 0.008, 0.47, grow=0.010, rows=14, segs=12, x_span=0.135)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.shade_smooth()
    return ob


def build_sash(coll):
    rx = skirt_radius(WAIST_Z) + 0.016
    ry = rx * SKIRT_DEPTH
    sash = ring_band("VB_Sash", coll, WAIST_Z, rx, ry, 0.036, 0.008)
    front = 0.012 - ry - 0.008
    parts = [sash, box("VB_BowKnot", coll, (0, front, WAIST_Z), (0.030, 0.016, 0.032), bevel=0.006)]
    for s in SIDE:
        parts.append(box("VB_BowLoop", coll, (0.036 * s, front + 0.002, WAIST_Z + 0.004), (0.046, 0.014, 0.036),
                         bevel=0.010, rot_z=0.0))
        parts.append(box("VB_BowTail", coll, (0.014 * s, front + 0.004, WAIST_Z - 0.060), (0.022, 0.008, 0.090),
                         bevel=0.004))
    ob = join(parts)
    return ob


def build_boots(coll):
    b = Blob("VB_Boots")
    for s in SIDE:
        ank = mirror(ANKLE, s)
        b.taper(ank + Vector((0, 0, 0.105)), ank, 0.042, 0.040)       # ankle boot shaft
        b.ell((0.096 * s, -0.040, 0.046), 0.050, 0.114, 0.047)
        b.ell((0.096 * s, -0.032, 0.012), 0.052, 0.116, 0.013, stiff=3)
    ob = b.to_mesh(coll)
    return finish(ob, 1000, cuts=[lambda c: c.z < 0.0])


def build_all():
    set_landmarks(False)
    globals()["SKIRT_PROFILE"] = SKIRT_PROFILE_GIRL
    root = new_collection(CHAR["coll"])
    p = CHAR["prefix"]
    cols = {k: new_collection(f"{p}_{k}", root) for k in ("Body", "Hair", "Outfit_Everyday", "Gear")}
    for c in cols.values():
        for o in list(c.objects):
            bpy.data.objects.remove(o)
    oc = cols["Outfit_Everyday"]
    out = {
        "Body": build_body(cols["Body"]), "Hair": build_hair(cols["Hair"]),
        "Chemise": build_chemise(oc), "Dress": build_dress(oc), "Petticoat": build_petticoat(oc),
        "Apron": build_apron(oc), "Sash": build_sash(oc), "Boots": build_boots(oc),
    }
    # the body under the skirts is never seen: remove it so it cannot poke through on a stride
    delete_faces(out["Body"], lambda c: 0.50 < c.z < 0.98 and abs(c.x) < 0.20)
    for ob in out.values():
        warp_object(ob)
    set_landmarks(True)
    return {k: {"tris": tri_count(v), "dims": [round(x, 3) for x in v.dimensions]} for k, v in out.items()}


SKIRT_PROFILE_GIRL = SKIRT_PROFILE


# ---------------------------------------------------------------- textures
PIECES = {"VB_Body": 1024, "VB_Hair": 512, "VB_Chemise": 512, "VB_Dress": 1024, "VB_Petticoat": 256,
          "VB_Apron": 512, "VB_Sash": 256, "VB_Boots": 256}
COL.update({"skin": "#DDB28E", "lip": "#B8786A", "brow": "#5A3826", "hair": "#6A4128", "freckle": "#B98663",
            "chemise": "#D8C9A6", "dress": "#5A6A3C", "dress_dark": "#434F2C", "toggle": "#D9CBA8",
            "slip": "#D6C8A4", "apron": "#D2C29C", "apron_trim": "#A88E5E", "sash": "#7A5234",
            "boot": "#5E3D27"})


def paint(name, pos, ao, size):
    pos = pos.copy()
    za = unwarp_z(pos[..., 2].astype(np.float64))
    k = _k(za)
    pos[..., 0] /= k; pos[..., 1] /= k; pos[..., 2] = za
    p = pos[..., :3]
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    occ = np.clip(ao[..., 0], 0, 1)
    shade = 0.55 + 0.45 * occ
    n1 = fbm(p, 40.0); n2 = fbm(p, 160.0, 2)
    u = np.arange(size, dtype=np.float32)
    uu, vv = np.meshgrid(u, u)
    weave = 0.5 + 0.5 * np.sin(uu * 1.9) * np.sin(vv * 1.9)

    def base(c, amp=0.12, fine=0.06):
        return srgb(COL[c])[None, None, :] * (1 + amp * (n1[..., None] - 0.5) * 2 + fine * (n2[..., None] - 0.5) * 2)

    if name == "VB_Body":
        col = base("skin", 0.05, 0.02)
        col = paint_face(col, p, occ, {"eye": (0.028, 1.489, 0.0125, 0.0105), "brow": (1.510, 0.018, 0.0030, 0.004),
                                       "mouth": (1.433, 0.018), "nostril": 1.452})
        fr = (y < -0.05) & (np.abs(np.abs(x) - 0.036) < 0.016) & (np.abs(z - 1.465) < 0.010) & \
             (fbm(p, 1400.0, 1) > 0.62)
        col[fr] = col[fr] * 0.55 + srgb(COL["freckle"]) * 0.45
        col = col * (0.75 + 0.25 * occ[..., None])
    elif name == "VB_Hair":
        streak = fbm(p * np.array([1, 1, 0.25]), 220.0, 2)
        col = srgb(COL["hair"]) * (0.80 + 0.45 * streak[..., None] + 0.15 * (n1[..., None] - 0.5))
        plait = (np.abs(x) > 0.085) & (z < 1.43)
        cross = 0.72 + 0.28 * np.abs(np.sin((z + 0.6 * np.abs(y)) * 260))
        col[plait] = col[plait] * cross[plait][..., None]
        tie = plait & (np.abs(z - 1.150) < 0.008)
        col[tie] = srgb(COL["sash"])
        col = col * shade[..., None]
    elif name == "VB_Chemise":
        col = base("chemise", 0.08, 0.06) * (0.94 + 0.06 * weave[..., None]) * shade[..., None]
    elif name == "VB_Dress":
        col = base("dress", 0.10, 0.07) * (0.94 + 0.06 * weave[..., None])
        col[(z > HEM_Z) & (z < HEM_Z + 0.014)] = srgb(COL["dress_dark"])
        for zz in (1.236, 1.200, 1.164):                              # toggles down the front of the bodice
            tog = (y < -0.05) & (np.abs(z - zz) < 0.006) & (np.abs(x) < 0.016)
            col[tog] = srgb(COL["toggle"])
        col[(y < -0.03) & (z > 1.244) & (z < 1.262)] = srgb(COL["dress_dark"])
        col = col * shade[..., None]
    elif name == "VB_Petticoat":
        col = base("slip", 0.06, 0.05) * (0.95 + 0.05 * weave[..., None])
        lace = (z < SLIP_Z + 0.022) & (np.sin(np.arctan2(x, -y) * 60) > 0.2)
        col[lace] = col[lace] * 0.86
        col = col * shade[..., None]
    elif name == "VB_Apron":
        col = base("apron", 0.06, 0.05) * (0.95 + 0.05 * weave[..., None])
        edge = (np.abs(x) > 0.120) | (z < 0.485)
        col[edge] = col[edge] * 0.90
        col = col * shade[..., None]
    elif name == "VB_Sash":
        col = base("sash", 0.12, 0.05) * shade[..., None]
    elif name == "VB_Boots":
        col = base("boot", 0.16, 0.05)
        lace = (y < -0.05) & (np.abs(np.abs(x) - 0.096) < 0.012) & (np.sin(z * 700) > 0.6) & (z > 0.07)
        col[lace] = srgb(COL["leather_dark"])
        col[z < 0.026] = srgb(COL["sole"])
        col = col * shade[..., None]
    else:
        raise KeyError(name)
    return finish_rgba(col)
