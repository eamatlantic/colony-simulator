# Settleroot villager VC01: child (boy) from Cody's sheet children_assets/boy_01.
# Outfit: cream linen shirt with rolled sleeves, brown wool vest with cream toggle fastenings, belt with brass buckle,
# olive knee breeches, cream stockings, brown ankle boots. Tousled brown hair. Height 1.15 m (Scale.luau ChildHeight).
#
# Run after vb_model.py, vb_rig.py, vb_texture.py and vb_export.py in the same namespace. The child reuses the adult
# man's builders and then warps every piece to child proportions: the body below the neck is scaled by B, the head by
# H (a child's head is large for its body), blended over the neck. Landmarks for the rig are warped the same way, and
# the painter un-warps baked positions so the adult paint coordinates still apply.
import bpy, math
import numpy as np
from mathutils import Vector

B, H = 0.632, 0.88            # body and head scale
Z0, Z1 = 1.40, 1.47           # neck blend band, in adult (male) heights
MALE = {k: globals()[k].copy() if hasattr(globals()[k], "copy") else globals()[k]
        for k in ("SH", "ARM_DIR", "L_UPPER", "L_FORE", "L_HAND", "HIP", "KNEE", "ANKLE", "TOE")}
_male_build = {k: globals()[k] for k in ("build_body", "build_hair", "build_shirt", "build_vest", "build_trousers",
                                        "build_boots", "build_belt")}
_male_paint = globals()["paint"]


def _k(z):
    t = np.clip((np.asarray(z, dtype=np.float64) - Z0) / (Z1 - Z0), 0, 1)
    t = t * t * (3 - 2 * t)
    return B + (H - B) * t


_ZS = np.linspace(-0.2, 2.2, 4801)
_ZW = np.concatenate([[0.0], np.cumsum(0.5 * (_k(_ZS[1:]) + _k(_ZS[:-1])) * np.diff(_ZS))])
_ZW += B * _ZS[0] - _ZW[0]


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
    "tag": "VC01_ChildBoy01", "prefix": "VC01", "rig": "VC01_Rig", "coll": "Villager_ChildBoy01",
    "spine_z": tuple(float(warp_z(z)) for z in (0.92, 1.13, 1.40, 1.70)),
    "head_rigid_z": float(warp_z(1.47)), "head_uv_z": float(warp_z(1.46)),
    "cloth": ("VB_Shirt", "VB_Vest", "VB_Trousers", "VB_Boots", "VB_Belt"),
    "rigid": {"VB_Belt": ("LowerTorso", None)},
    "head_pieces": ("VB_Hair",),
    "textures": "textures/VC01",
}


def set_landmarks(child):
    g = globals()
    for k, v in MALE.items():
        g[k] = v.copy() if hasattr(v, "copy") else v
    if child:
        for k in ("SH", "HIP", "KNEE", "ANKLE", "TOE"):
            g[k] = warp_point(MALE[k])
        for k in ("L_UPPER", "L_FORE", "L_HAND"):
            g[k] = MALE[k] * B


def build_all():
    set_landmarks(False)
    root = new_collection(CHAR["coll"])
    p = CHAR["prefix"]
    cols = {k: new_collection(f"{p}_{k}", root) for k in ("Body", "Hair", "Outfit_Everyday", "Gear")}
    for c in cols.values():
        for o in list(c.objects):
            bpy.data.objects.remove(o)
    oc = cols["Outfit_Everyday"]
    out = {
        "Body": _male_build["build_body"](cols["Body"]), "Hair": _male_build["build_hair"](cols["Hair"]),
        "Shirt": _male_build["build_shirt"](oc), "Vest": _male_build["build_vest"](oc),
        "Trousers": _male_build["build_trousers"](oc), "Boots": _male_build["build_boots"](oc),
        "Belt": _male_build["build_belt"](oc),
    }
    # knee breeches and ankle boots (adult heights; the warp comes after)
    delete_faces(out["Trousers"], lambda c: c.z < 0.425)
    smooth_open_edges(out["Trousers"])
    # the body under the breeches is never seen and pokes through them at the hips: remove it
    delete_faces(out["Body"], lambda c: 0.47 < c.z < 0.975 and abs(c.x) < 0.20)
    delete_faces(out["Shirt"], lambda c: c.z < 0.950)           # shirt tucked into the breeches
    smooth_open_edges(out["Shirt"])
    delete_faces(out["Vest"], lambda c: c.z < 0.895)            # waist-length vest, just below the belt
    smooth_open_edges(out["Vest"])
    delete_faces(out["Boots"], lambda c: c.z > 0.215)
    smooth_open_edges(out["Boots"])
    for ob in out.values():
        warp_object(ob)
    set_landmarks(True)
    return {k: {"tris": tri_count(v), "dims": [round(x, 3) for x in v.dimensions]} for k, v in out.items()}


# ---------------------------------------------------------------- textures
PIECES = {"VB_Body": 1024, "VB_Hair": 512, "VB_Shirt": 512, "VB_Vest": 512, "VB_Trousers": 512,
          "VB_Boots": 256, "VB_Belt": 256}
COL.update({"skin": "#DDB28E", "lip": "#B8786A", "brow": "#5A3826", "hair": "#6A4128",
            "linen": "#D6C6A2", "vest": "#6B4A30", "toggle": "#D9CBA8", "trouser": "#5E6238",
            "stocking": "#C9B98F", "leather": "#6E4A32"})


def paint(name, pos, ao, size):
    # back to adult coordinates, so the adult paint positions still apply
    pos = pos.copy()
    z = pos[..., 2].astype(np.float64)
    za = unwarp_z(z)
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
        legs = (z < 0.44) & (z > 0.15)                     # stockings between breeches and boots
        col[legs] = base("stocking", 0.08, 0.06)[legs] * (0.94 + 0.06 * weave[legs][..., None])
        col = paint_face(col, p, occ, {"eye": (0.030, 1.581, 0.0125, 0.0105), "brow": (1.605, 0.020, 0.0034, 0.004),
                                       "mouth": (1.522, 0.020), "nostril": 1.541})
        col = col * (0.75 + 0.25 * occ[..., None])
    elif name == "VB_Vest":
        col = base("vest", 0.12, 0.08) * (0.93 + 0.07 * weave[..., None])
        # cream frog toggles across the front opening, as on the sheet
        for zz in (1.17, 1.10, 1.03, 0.96):
            tog = (np.abs(z - zz) < 0.006) & (np.abs(x) < 0.040) & (y < -0.06)
            col[tog] = srgb(COL["toggle"]) * (0.9 + 0.2 * n2[tog][..., None])
        col = col * shade[..., None]
    elif name == "VB_Boots":
        col = base("leather", 0.16, 0.05)
        lace = (y < -0.05) & (np.abs(x - np.sign(x) * 0.10) < 0.012) & (np.sin(z * 700) > 0.6) & (z > 0.10)
        col[lace] = srgb(COL["leather_dark"])
        col[z < 0.026] = srgb(COL["sole"])
        col = col * shade[..., None]
    elif name in ("VB_Hair", "VB_Shirt", "VB_Trousers", "VB_Belt"):
        return _male_paint(name, pos, ao, size)
    else:
        raise KeyError(name)
    return finish_rgba(col)
