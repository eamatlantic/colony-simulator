# Quick Workbench previews of the villager (front, three-quarter, side, top-down strategy view).
import bpy, math
from mathutils import Vector

PREVIEW_COLORS = {
    "VB_Body": "#D9B494", "VB_Hair": "#5A3A26", "VB_Shirt": "#CDB894", "VB_Vest": "#656B48",
    "VB_Trousers": "#4A3A2E", "VB_Boots": "#76513B", "VB_Belt": "#4B2E1A", "VB_Satchel": "#7D4C28",
}


def hex_rgba(h):
    h = h.lstrip("#")
    def lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return tuple(lin(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)) + (1.0,)


def setup(use_textures=False):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sh = sc.display.shading
    sh.light = 'STUDIO'
    sh.color_type = 'TEXTURE' if use_textures else 'OBJECT'
    sh.show_cavity = True; sh.cavity_type = 'WORLD'
    sh.show_shadows = False
    sh.show_specular_highlight = False
    sc.render.film_transparent = False
    sc.world.color = (0.55, 0.58, 0.55) if sc.world else None
    PREVIEW_COLORS.update({"VB_Chemise": "#D3C3A0", "VB_Dress": "#5B6A3E", "VB_Apron": "#D9CDB0",
                           "VB_Capelet": "#6E4A30", "VB_Shoes": "#5A3B26", "VB_Basket": "#A07A45"})
    for name, col in PREVIEW_COLORS.items():
        ob = bpy.data.objects.get(name)
        if ob:
            ob.color = hex_rgba(col)
    sc.render.resolution_x = 900; sc.render.resolution_y = 1200
    cam = bpy.data.objects.get("Camera")
    cam.data.sensor_fit = 'AUTO'
    return sc, cam


def shoot(path, azimuth_deg, elev_deg, dist=3.2, target=(0, 0, 0.88), lens=50, res=(900, 1200), ortho=None, vfov=None):
    sc, cam = setup.__globals__["_cur"]
    if vfov:
        cam.data.sensor_fit = 'VERTICAL'
        cam.data.angle_y = math.radians(vfov)
        lens = cam.data.lens
    else:
        cam.data.sensor_fit = 'AUTO'
    sc.render.resolution_x, sc.render.resolution_y = res
    a, e = math.radians(azimuth_deg), math.radians(elev_deg)
    t = Vector(target)
    # azimuth 0 = in front of the villager (camera on -Y looking +Y)
    pos = t + Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * dist
    cam.location = pos
    cam.rotation_euler = (t - pos).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    if ortho:
        cam.data.type = 'ORTHO'; cam.data.ortho_scale = ortho
    else:
        cam.data.type = 'PERSP'
    cam.data.clip_end = 500
    sc.camera = cam
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


def sheet(folder, tag, use_textures=False):
    _cur = setup(use_textures)
    setup.__globals__["_cur"] = _cur
    out = []
    out.append(shoot(f"{folder}/{tag}_front.png", 0, 5))
    out.append(shoot(f"{folder}/{tag}_34.png", 35, 12))
    out.append(shoot(f"{folder}/{tag}_side.png", 90, 5))
    out.append(shoot(f"{folder}/{tag}_back.png", 180, 5))
    out.append(shoot(f"{folder}/{tag}_face.png", 20, 5, dist=0.9, target=(0, 0, 1.56), res=(800, 800)))
    return {"files": out}


def strategy(folder, tag, use_textures=False):
    """The game's strategy camera (CameraController.luau): 70 degree vertical FOV.
    Default zoom 45 m at about 45 degrees pitch; closest zoom 12 m at 28 degrees. Crops keep the villager large enough to judge."""
    _cur = setup(use_textures)
    setup.__globals__["_cur"] = _cur
    out = [
        shoot(f"{folder}/{tag}_strategy_default.png", 25, 45, dist=45, target=(0, 0, 0.85), res=(1920, 1080), vfov=70),
        shoot(f"{folder}/{tag}_strategy_close.png", 25, 28, dist=12, target=(0, 0, 0.85), res=(1920, 1080), vfov=70),
    ]
    _cur[1].data.sensor_fit = 'AUTO'
    return {"files": out}
