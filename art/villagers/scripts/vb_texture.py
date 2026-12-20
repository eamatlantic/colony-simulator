# Settleroot villager textures. Run after vb_model.py / vb_rig.py in the same namespace, with the rig at rest.
# For each piece: smart-UV unwrap, bake object-space position and ambient occlusion with Cycles,
# then paint the colour map in numpy (palette colour, cloth/leather noise, AO, face features) and save a PNG.
# Every piece ends with one material: Image Texture -> Principled BSDF base colour (what Roblox imports).
import bpy, math, os
import numpy as np

TEX_DIR = None  # set by bake_all(folder)

# Palette (sRGB hex). Clothing entries follow sheet male_01, kept near Palette.luau's muted earth tones.
COL = {
    "skin": "#D6AE8C", "lip": "#B07C66", "eye": "#2A1E18", "brow": "#4A2E1E", "stubble": "#8A6A55",
    "hair": "#5A3A26", "linen": "#CDB894", "olive": "#5F6640", "trouser": "#4A3A2E",
    "leather": "#76513B", "leather_dark": "#4B2E1A", "sole": "#2E2119", "brass": "#AD9057",
    "satchel": "#7D4C28",
}

PIECES = {  # object: (texture size, painter)
    "VB_Body": 1024, "VB_Hair": 512, "VB_Shirt": 512, "VB_Vest": 512, "VB_Trousers": 512,
    "VB_Boots": 512, "VB_Belt": 256, "VB_Satchel": 256,
}


def srgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], dtype=np.float32)


# ---------------------------------------------------------------- noise
def _hash(ix, iy, iz):
    h = np.sin(ix * 127.1 + iy * 311.7 + iz * 74.7) * 43758.5453
    return h - np.floor(h)


def vnoise(p, scale):
    q = p * scale
    i = np.floor(q); f = q - i
    f = f * f * (3 - 2 * f)
    ix, iy, iz = i[..., 0], i[..., 1], i[..., 2]
    fx, fy, fz = f[..., 0], f[..., 1], f[..., 2]
    def h(dx, dy, dz):
        return _hash(ix + dx, iy + dy, iz + dz)
    x00 = h(0, 0, 0) * (1 - fx) + h(1, 0, 0) * fx
    x10 = h(0, 1, 0) * (1 - fx) + h(1, 1, 0) * fx
    x01 = h(0, 0, 1) * (1 - fx) + h(1, 0, 1) * fx
    x11 = h(0, 1, 1) * (1 - fx) + h(1, 1, 1) * fx
    y0 = x00 * (1 - fy) + x10 * fy
    y1 = x01 * (1 - fy) + x11 * fy
    return y0 * (1 - fz) + y1 * fz


def fbm(p, scale, octaves=3):
    s, a, tot, norm = scale, 1.0, 0.0, 0.0
    for _ in range(octaves):
        tot = tot + vnoise(p, s) * a; norm += a; s *= 2.1; a *= 0.5
    return tot / norm


# ---------------------------------------------------------------- unwrap and bake helpers
def select_only(*obs, active=None):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or obs[-1]


def unwrap(ob, head_boost=False):
    select_only(ob)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.01, scale_to_bounds=False)
    if head_boost:
        # give the face more texels: scale head islands up before packing
        import bmesh
        bm = bmesh.from_edit_mesh(ob.data)
        uv = bm.loops.layers.uv.active
        bpy.ops.mesh.select_all(action='DESELECT')
        for f in bm.faces:
            f.select = f.calc_center_median().z > CHAR["head_uv_z"]
        # scale the head faces' UVs about their common centroid; packing then spreads the islands out
        sel = [f for f in bm.faces if f.select]
        cen = sum((l[uv].uv for f in sel for l in f.loops), start=__import__('mathutils').Vector((0, 0))) / max(1, sum(len(f.loops) for f in sel))
        for f in sel:
            for l in f.loops:
                l[uv].uv = cen + (l[uv].uv - cen) * 2.2
        bmesh.update_edit_mesh(ob.data)
        bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(margin=0.012, rotate=True)
    bpy.ops.object.mode_set(mode='OBJECT')


def bake_target(ob, size, kind):
    name = f"{ob.name}_{kind}"
    img = bpy.data.images.get(name)
    if img:
        bpy.data.images.remove(img)
    img = bpy.data.images.new(name, size, size, alpha=True, float_buffer=True)
    img.colorspace_settings.name = 'Non-Color'
    mat = bpy.data.materials.new(f"{ob.name}_bake_{kind}")
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    if kind == "POS":
        tc = nt.nodes.new('ShaderNodeTexCoord')
        em = nt.nodes.new('ShaderNodeEmission')
        nt.links.new(tc.outputs['Object'], em.inputs['Color'])
        nt.links.new(em.outputs['Emission'], out.inputs['Surface'])
    else:
        bs = nt.nodes.new('ShaderNodeBsdfDiffuse')
        nt.links.new(bs.outputs['BSDF'], out.inputs['Surface'])
    tn = nt.nodes.new('ShaderNodeTexImage'); tn.image = img
    nt.nodes.active = tn
    ob.data.materials.clear(); ob.data.materials.append(mat)
    select_only(ob)
    sc = bpy.context.scene
    sc.render.bake.margin = 6
    sc.render.bake.use_clear = True
    if kind == "POS":
        bpy.ops.object.bake(type='EMIT')
    else:
        bpy.ops.object.bake(type='AO')
    a = np.empty(size * size * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    bpy.data.materials.remove(mat)
    bpy.data.images.remove(img)
    return a.reshape(size, size, 4)


# ---------------------------------------------------------------- painters
def paint(name, pos, ao, size):
    p = pos[..., :3]
    z, x, y = p[..., 2], p[..., 0], p[..., 1]
    occ = np.clip(ao[..., 0], 0, 1)
    shade = 0.55 + 0.45 * occ  # AO kept soft so colours stay readable from the strategy camera
    n1 = fbm(p, 40.0)
    n2 = fbm(p, 160.0, 2)
    u = np.arange(size, dtype=np.float32)
    uu, vv = np.meshgrid(u, u)
    weave = 0.5 + 0.5 * np.sin(uu * 1.9) * np.sin(vv * 1.9)

    def base(c, amp=0.12, fine=0.06):
        col = srgb(COL[c])[None, None, :] * (1 + amp * (n1[..., None] - 0.5) * 2 + fine * (n2[..., None] - 0.5) * 2)
        return col

    if name == "VB_Body":
        col = base("skin", 0.05, 0.02)
        front = y < -0.035
        # light stubble on jaw, chin and upper lip (sheet male_01)
        def ramp(v, a, b):
            return np.clip((v - a) / (b - a), 0, 1)
        top = 1.531 + 0.010 * ramp(np.abs(x), 0.02, 0.06)          # rises towards the sideburns
        jaw = ramp(top - z, 0.0, 0.010) * ramp(z, 1.478, 1.490) * (y < -0.01)
        lip = (np.abs(x) < 0.013) & (z > 1.526) & (z < 1.533)      # clean skin between lip and stubble
        speck = (fbm(p, 900.0, 1) > 0.45).astype(np.float32)
        stub = jaw * (0.20 + 0.18 * speck) * (~lip)
        col = col * (1 - stub[..., None]) + srgb(COL["stubble"]) * stub[..., None]
        for s in (1, -1):
            ex, ez = 0.030 * s, 1.583
            e = ((x - ex) / 0.0105) ** 2 + ((z - ez) / 0.0080) ** 2
            eye = front & (e < 1)
            col[eye] = srgb(COL["eye"])
            glint = front & ((((x - ex - 0.003 * s) / 0.003) ** 2 + ((z - ez - 0.003) / 0.003) ** 2) < 1)
            col[glint] = np.array([0.85, 0.82, 0.78])
            # brow: a slightly arched band above each eye
            bx = (x - ex) / 0.020
            bz = 1.603 + 0.004 * (1 - bx ** 2) - 0.002 * s * bx
            brow = front & (np.abs(bx) < 1) & (np.abs(z - bz) < 0.0042)
            col[brow] = srgb(COL["brow"])
        mouth = front & (np.abs(x) < 0.019) & (np.abs(z - (1.521 + 0.004 * (x / 0.019) ** 2)) < 0.0028)
        col[mouth] = srgb(COL["lip"]) * 0.8
        nostril = front & (np.abs(z - 1.540) < 0.0025) & (np.abs(np.abs(x) - 0.008) < 0.003)
        col[nostril] = srgb(COL["skin"]) * 0.7
        col = col * (0.75 + 0.25 * occ[..., None])
    elif name == "VB_Hair":
        streak = fbm(p * np.array([1, 1, 0.25]), 220.0, 2)
        col = srgb(COL["hair"]) * (0.80 + 0.45 * streak[..., None] + 0.15 * (n1[..., None] - 0.5))
        col = col * shade[..., None]
    elif name == "VB_Shirt":
        col = base("linen", 0.08, 0.06) * (0.94 + 0.06 * weave[..., None]) * shade[..., None]
    elif name == "VB_Vest":
        rib = 0.5 + 0.5 * np.sin(z * 900.0)
        col = base("olive", 0.10, 0.08) * (0.93 + 0.07 * rib[..., None]) * shade[..., None]
        # brass rivets along the front opening edges, as on the sheet
        for s in (1, -1):
            for zz in np.arange(0.76, 1.24, 0.055):
                d = ((x - 0.020 * s) ** 2 + (z - zz) ** 2) < 0.0045 ** 2
                col[d & (y < -0.06)] = srgb(COL["brass"])
    elif name == "VB_Trousers":
        col = base("trouser", 0.12, 0.08) * (0.95 + 0.05 * weave[..., None]) * shade[..., None]
    elif name == "VB_Boots":
        col = base("leather", 0.16, 0.05)
        cuff = z > 0.27
        col[cuff] = col[cuff] * 0.88
        col[z < 0.026] = srgb(COL["sole"])
        col = col * shade[..., None]
    elif name == "VB_Belt":
        col = base("leather_dark", 0.14, 0.05)
        buckle = (y < -0.118) & (np.abs(x) < 0.032)
        col[buckle] = srgb(COL["brass"]) * (0.9 + 0.2 * n2[buckle][..., None])
        col = col * shade[..., None]
    elif name == "VB_Satchel":
        col = base("satchel", 0.18, 0.06)
        flap = x < -0.232
        col[flap] = col[flap] * 0.82
        strap = z > 0.965
        col[strap] = srgb(COL["leather_dark"]) * (1 + 0.1 * (n1[strap][..., None] - 0.5))
        col = col * shade[..., None]
    else:
        raise KeyError(name)
    return finish_rgba(col)


def finish_rgba(col):
    rgba = np.concatenate([np.clip(col, 0, 1), np.ones(col.shape[:2] + (1,), np.float32)], axis=-1)
    return rgba.astype(np.float32)


def paint_face(col, p, occ, f):
    """Shared painted face. f: dict with eye (x, z, rx, rz), brow (z, half width, half thickness, arch),
    mouth (z, half width), nostril z, and optional stubble (top z, bottom z)."""
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    front = y < -0.035
    ex0, ez, erx, erz = f["eye"]
    for s in (1, -1):
        ex = ex0 * s
        eye = front & ((((x - ex) / erx) ** 2 + ((z - ez) / erz) ** 2) < 1)
        col[eye] = srgb(COL["eye"])
        glint = front & ((((x - ex - 0.003 * s) / 0.0028) ** 2 + ((z - ez - 0.0028) / 0.0028) ** 2) < 1)
        col[glint] = np.array([0.85, 0.82, 0.78])
        bz0, bw, bt, arch = f["brow"]
        bx = (x - ex) / bw
        bz = bz0 + arch * (1 - bx ** 2) - 0.002 * s * bx
        brow = front & (np.abs(bx) < 1) & (np.abs(z - bz) < bt)
        col[brow] = srgb(COL["brow"])
    mz, mw = f["mouth"]
    mouth = front & (np.abs(x) < mw) & (np.abs(z - (mz + 0.004 * (x / mw) ** 2)) < 0.0026)
    col[mouth] = srgb(COL["lip"]) * 0.85
    nz = f["nostril"]
    nostril = front & (np.abs(z - nz) < 0.0023) & (np.abs(np.abs(x) - 0.0075) < 0.0028)
    col[nostril] = srgb(COL["skin"]) * 0.72
    return col


def final_material(ob, img):
    mat = bpy.data.materials.get(f"M_{ob.name[3:]}") or bpy.data.materials.new(f"M_{ob.name[3:]}")
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    bs = nt.nodes.new('ShaderNodeBsdfPrincipled')
    bs.inputs['Roughness'].default_value = 0.85
    tn = nt.nodes.new('ShaderNodeTexImage'); tn.image = img
    nt.links.new(tn.outputs['Color'], bs.inputs['Base Color'])
    nt.links.new(bs.outputs['BSDF'], out.inputs['Surface'])
    ob.data.materials.clear(); ob.data.materials.append(mat)


def bake_all(folder):
    os.makedirs(folder, exist_ok=True)
    sc = bpy.context.scene
    prev_engine = sc.render.engine
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 64
    sc.cycles.device = 'CPU'
    report = {}
    for name, size in PIECES.items():
        ob = bpy.data.objects[name]
        unwrap(ob, head_boost=(name == "VB_Body"))
        pos = bake_target(ob, size, "POS")
        ao = bake_target(ob, size, "AO")
        rgba = paint(name, pos, ao, size)
        fname = f"T_{name[3:]}.png"
        img = bpy.data.images.get(fname) or bpy.data.images.new(fname, size, size, alpha=False)
        if img.size[0] != size:
            img.scale(size, size)
        img.pixels.foreach_set(rgba.ravel())
        img.filepath_raw = os.path.join(folder, fname)
        img.file_format = 'PNG'
        img.save()
        final_material(ob, img)
        report[name] = fname
    sc.render.engine = prev_engine
    return report
