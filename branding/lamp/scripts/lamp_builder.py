"""DengUI letter-D folding book lamp: landscape builder.

Run inside Blender (headless), e.g.:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        --python scripts/lamp_builder.py -- --sweep 140 --mode front --res 900

Concept
-------
The lamp is a D-shaped book:
  * a thick, hinged walnut SPINE (the vertical stem of the D);
  * a rigid D-shaped walnut COVER (bowl) attached behind it;
  * a cream endpaper glued to the cover;
  * 15 individual thin paper leaves hinged on a brass pivot at the gutter,
    fanned open by `sweep_deg` (the opening angle of the lamp).

Front view = XZ plane, camera on -Y. With the cover supplying the D outline,
the fan can be opened "just a little" and still read as a D. The gutter glows
via an emission gradient baked into the paper material plus a hidden warm LED
rod and point light.

World units: bowl radius = 1.0 (documented as ~11 cm on a real object).
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
TEX = os.path.join(ROOT, "textures")

# ------------------------------------------------------------------ config
CFG = dict(
    # fan
    sweep_deg=150.0,
    n_leaves=11,
    leaf_radius=1.0,
    leaf_u0=0.016,
    leaf_w_in=0.090,
    leaf_w_out=0.170,
    leaf_corner=0.050,
    leaf_thickness=0.0042,
    leaf_cup=0.002,
    leaf_spread=0.030,
    leaf_y_dy=0.0075,
    leaf_jitter_deg=0.30,
    leaf_len_jitter=0.0045,
    leaf_twist=0.015,       # per-leaf roll about its own radial axis (radians)
    leaf_tip_curl=0.003,    # tips curl gently toward the viewer
    pivot_x=0.032,
    # light / paper
    emission_strength=0.85,
    endpaper_emission=0.45,
    cover_finish="walnut",  # "walnut" | "ink"
    # structural toggles (for A/B studies)
    use_endpaper=False,
    use_backcover=True,
)

# rigid spine / cover (the D)
SPINE_X0, SPINE_X1 = -0.25, 0.02
SPINE_Z0, SPINE_Z1 = -1.062, 1.062
SPINE_Y0, SPINE_Y1 = -0.195, 0.172
COVER_XB0 = -0.10
COVER_R = 1.06
COVER_Y0, COVER_Y1 = 0.126, 0.166
ENDPAPER_R = 1.012
ENDPAPER_Y0, ENDPAPER_Y1 = 0.116, 0.120

MARK_CENTER_X = (SPINE_X0 + CFG["pivot_x"] + COVER_R) * 0.5  # 0.42

MATS = {}


def smoothstep(a, b, x):
    if b == a:
        return 0.0 if x < a else 1.0
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def ensure_workspace():
    os.makedirs(os.path.join(ROOT, "work"), exist_ok=True)
    os.makedirs(os.path.join(ROOT, "renders"), exist_ok=True)


# ------------------------------------------------------------------ scene helpers
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    sc.unit_settings.scale_length = 0.11  # 1 BU = 11 cm -> lamp ~23 cm tall
    return sc


def new_collection(name, parent=None):
    col = bpy.data.collections.new(name)
    (parent or bpy.context.scene.collection).children.link(col)
    return col


def link_to(obj, col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


# ------------------------------------------------------------------ materials
def load_image(name, colorspace="sRGB"):
    img = bpy.data.images.load(os.path.join(TEX, name), check_existing=True)
    img.colorspace_settings.name = colorspace
    return img


def make_paper_material(name, emission_strength, base_tint=(1.0, 1.0, 1.0), rough=0.58, bump=0.10):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); out.location = (560, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled"); bsdf.location = (180, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.location = (-640, 240)
    tex.image = load_image("paper_cream.png")
    tex.interpolation = "Smart"
    if base_tint != (1.0, 1.0, 1.0):
        mix = nt.nodes.new("ShaderNodeMixRGB"); mix.location = (-360, 260)
        mix.blend_type = "MULTIPLY"
        mix.inputs["Fac"].default_value = 1.0
        mix.inputs["Color2"].default_value = (*base_tint, 1.0)
        nt.links.new(tex.outputs["Color"], mix.inputs["Color1"])
        nt.links.new(mix.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    em = nt.nodes.new("ShaderNodeTexImage"); em.location = (-640, -80)
    em.image = load_image("paper_glow.png")
    em.interpolation = "Smart"
    nt.links.new(em.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = emission_strength
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Specular IOR Level"].default_value = 0.30
    try:
        bsdf.inputs["Sheen Weight"].default_value = 0.06
        bsdf.inputs["Sheen Roughness"].default_value = 0.45
    except Exception:
        pass
    noise = nt.nodes.new("ShaderNodeTexNoise"); noise.location = (-640, -380)
    noise.inputs["Scale"].default_value = 165.0
    noise.inputs["Detail"].default_value = 3.0
    noise.inputs["Roughness"].default_value = 0.62
    bmp = nt.nodes.new("ShaderNodeBump"); bmp.location = (-240, -360)
    bmp.inputs["Strength"].default_value = bump
    bmp.inputs["Distance"].default_value = 0.0035
    nt.links.new(noise.outputs["Fac"], bmp.inputs["Height"])
    nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def make_materials(cfg=None):
    cfg = cfg or CFG
    global MATS
    MATS = {}

    # paper leaves: three subtly different paper stocks so overlapping leaves separate
    MATS["papers"] = [
        make_paper_material("Paper_Leaf_Ivory", cfg["emission_strength"]),
        make_paper_material("Paper_Leaf_Butter", cfg["emission_strength"] * 0.88,
                            base_tint=(0.955, 0.92, 0.86)),
        make_paper_material("Paper_Leaf_Honey", cfg["emission_strength"] * 1.16,
                            base_tint=(1.0, 0.97, 0.92)),
    ]
    MATS["paper"] = MATS["papers"][0]

    # endpaper (slightly more matte, gentler glow)
    MATS["endpaper"] = make_paper_material("Paper_Endpaper", cfg["endpaper_emission"],
                                           base_tint=(0.965, 0.94, 0.89), rough=0.66, bump=0.08)

    # thin paper edges
    m = bpy.data.materials.new("Paper_Edge")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (0.60, 0.48, 0.32, 1.0)
    b.inputs["Roughness"].default_value = 0.76
    b.inputs["Specular IOR Level"].default_value = 0.22
    MATS["paper_edge"] = m

    # walnut wood
    m = bpy.data.materials.new("Wood_Walnut")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); out.location = (540, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled"); bsdf.location = (180, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.location = (-460, 140)
    tex.image = load_image("wood_walnut.png")
    tex.interpolation = "Cubic"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.44
    bsdf.inputs["Specular IOR Level"].default_value = 0.5
    try:
        bsdf.inputs["Coat Weight"].default_value = 0.18
        bsdf.inputs["Coat Roughness"].default_value = 0.2
    except Exception:
        pass
    noise = nt.nodes.new("ShaderNodeTexNoise"); noise.location = (-460, -280)
    noise.inputs["Scale"].default_value = 70.0
    noise.inputs["Detail"].default_value = 3.0
    bmp = nt.nodes.new("ShaderNodeBump"); bmp.location = (-160, -240)
    bmp.inputs["Strength"].default_value = 0.16
    bmp.inputs["Distance"].default_value = 0.006
    nt.links.new(noise.outputs["Fac"], bmp.inputs["Height"])
    nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    MATS["wood"] = m

    # ink lacquer cover finish (matches the ink side of the vector mark)
    m = bpy.data.materials.new("Ink_Lacquer")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); out.location = (520, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled"); bsdf.location = (180, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Base Color"].default_value = (0.0065, 0.0085, 0.013, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.30
    bsdf.inputs["Specular IOR Level"].default_value = 0.55
    try:
        bsdf.inputs["Coat Weight"].default_value = 0.75
        bsdf.inputs["Coat Roughness"].default_value = 0.07
    except Exception:
        pass
    noise = nt.nodes.new("ShaderNodeTexNoise"); noise.location = (-460, -280)
    noise.inputs["Scale"].default_value = 45.0
    noise.inputs["Detail"].default_value = 2.0
    bmp = nt.nodes.new("ShaderNodeBump"); bmp.location = (-160, -240)
    bmp.inputs["Strength"].default_value = 0.035
    bmp.inputs["Distance"].default_value = 0.002
    nt.links.new(noise.outputs["Fac"], bmp.inputs["Height"])
    nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    MATS["ink"] = m

    # dark inner / groove
    m = bpy.data.materials.new("Wood_Inner_Dark")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (0.018, 0.011, 0.007, 1.0)
    b.inputs["Roughness"].default_value = 0.68
    MATS["inner"] = m

    # aged brass
    m = bpy.data.materials.new("Brass_Aged")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (0.62, 0.42, 0.18, 1.0)
    b.inputs["Metallic"].default_value = 1.0
    b.inputs["Roughness"].default_value = 0.32
    MATS["brass"] = m

    # gutter emitter
    m = bpy.data.materials.new("Gutter_Emitter")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); out.location = (300, 0)
    emi = nt.nodes.new("ShaderNodeEmission"); emi.location = (0, 0)
    emi.inputs["Color"].default_value = (1.0, 0.42, 0.12, 1.0)
    emi.inputs["Strength"].default_value = 26.0
    nt.links.new(emi.outputs["Emission"], out.inputs["Surface"])
    MATS["emitter"] = m

    # backdrops
    for key, color, rough in (
        ("backdrop_light", (0.82, 0.79, 0.74, 1.0), 0.94),
        ("backdrop_dark", (0.011, 0.008, 0.006, 1.0), 0.86),
    ):
        m = bpy.data.materials.new("Backdrop_" + key.split("_")[1].title())
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        b.inputs["Base Color"].default_value = color
        b.inputs["Roughness"].default_value = rough
        b.inputs["Specular IOR Level"].default_value = 0.08
        MATS[key] = m

    return MATS


# ------------------------------------------------------------------ mesh helpers
def mesh_from_bm(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def rounded_rect_prism(name, x0, x1, z0, z1, y0, y1, radius, bevel=0.0, segments=10):
    r = min(radius, (x1 - x0) * 0.5 - 1e-4, (z1 - z0) * 0.5 - 1e-4)
    pts = []
    corners = [
        (x1 - r, z1 - r, 0.0),
        (x0 + r, z1 - r, math.pi * 0.5),
        (x0 + r, z0 + r, math.pi),
        (x1 - r, z0 + r, math.pi * 1.5),
    ]
    for cx, cz, a0 in corners:
        for k in range(segments):
            a = a0 + (math.pi * 0.5) * k / (segments - 1)
            pts.append((cx + r * math.cos(a), cz + r * math.sin(a)))
    n = len(pts)
    bm = bmesh.new()
    front = [bm.verts.new((x, y0, z)) for x, z in pts]
    back = [bm.verts.new((x, y1, z)) for x, z in pts]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((front[i], front[j], back[j], back[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = mesh_from_bm(name, bm)
    if bevel > 0:
        activate(obj)
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(50)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def d_outline(xb0, px, R, left_corner=0.045, arc_segments=128, corner_segments=10):
    """Closed D profile in XZ: half-disc on the right, straight stem side left."""
    pts = []
    for k in range(arc_segments + 1):
        a = math.pi * 0.5 - math.pi * k / arc_segments
        pts.append((px + R * math.cos(a), R * math.sin(a)))
    lc = left_corner
    for k in range(1, corner_segments + 1):
        a = -math.pi * 0.5 - (math.pi * 0.5) * k / corner_segments
        pts.append((xb0 + lc + lc * math.cos(a), -R + lc + lc * math.sin(a)))
    pts.append((xb0, R - lc))
    for k in range(1, corner_segments + 1):
        a = math.pi - (math.pi * 0.5) * k / corner_segments
        pts.append((xb0 + lc + lc * math.cos(a), R - lc + lc * math.sin(a)))
    return pts


def d_prism(name, xb0, px, R, y0, y1, left_corner=0.045, bevel=0.0, arc_segments=128):
    pts = d_outline(xb0, px, R, left_corner, arc_segments)
    n = len(pts)
    bm = bmesh.new()
    front = [bm.verts.new((x, y0, z)) for x, z in pts]
    back = [bm.verts.new((x, y1, z)) for x, z in pts]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((front[i], front[j], back[j], back[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = mesh_from_bm(name, bm)
    if bevel > 0:
        activate(obj)
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(50)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def cube_project_uv(obj, cube_size=0.62):
    activate(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.cube_project(cube_size=cube_size, correct_aspect=True, clip_to_bounds=False, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def polar_uv(obj, px, rmax):
    """Planar polar UVs so the paper emission gradient radiates from the gutter."""
    me = obj.data
    uv_layer = me.uv_layers.new(name="UVMap") if not me.uv_layers else me.uv_layers[0]
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            dx = co.x - px
            dz = co.z
            r = math.hypot(dx, dz)
            if dx >= 0.0:
                ang = math.atan2(dz, dx)
                v = 0.5 + ang / math.pi
            else:
                v = 0.5
            u = min(1.0, max(0.0, r / rmax))
            uv_layer.data[li].uv = (u, min(1.0, max(0.0, v)))


def shade_smooth(obj):
    activate(obj)
    bpy.ops.object.shade_smooth()


def make_cylinder(name, radius, p0, p1, vertices=48, bevel=0.0):
    p0 = Vector(p0); p1 = Vector(p1)
    d = p1 - p0
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=vertices,
                          radius1=radius, radius2=radius, depth=d.length)
    obj = mesh_from_bm(name, bm)
    obj.location = (p0 + p1) * 0.5
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = d.normalized().to_track_quat("Z", "Y")
    activate(obj)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(40)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    # smooth the round sides, keep caps flat
    for p in obj.data.polygons:
        p.use_smooth = len(p.vertices) == 4
    return obj


# ------------------------------------------------------------------ geometry: stem + cover + endpaper
def build_stem(stem_col, cfg=None):
    cfg = cfg or CFG
    finish = MATS.get(cfg.get("cover_finish", "walnut"), MATS["wood"])
    objs = []
    # thick spine bar, left part = exposed spine
    a = rounded_rect_prism("Spine_Board_Main", SPINE_X0, -0.055, SPINE_Z0, SPINE_Z1,
                           SPINE_Y0, SPINE_Y1, 0.05, bevel=0.014)
    cube_project_uv(a, 0.62)
    a.data.materials.append(finish)
    shade_smooth(a)
    link_to(a, stem_col)
    objs.append(a)
    # hinge flap (right part of the spine, slightly recessed in Y)
    b = rounded_rect_prism("Spine_Board_Hinge", -0.043, SPINE_X1, SPINE_Z0 - 0.012, SPINE_Z1 - 0.012,
                           SPINE_Y0 + 0.012, SPINE_Y1 - 0.012, 0.028, bevel=0.010)
    cube_project_uv(b, 0.62)
    b.data.materials.append(finish)
    shade_smooth(b)
    link_to(b, stem_col)
    objs.append(b)
    # dark filler in the hinge groove
    g = rounded_rect_prism("Spine_Hinge_Groove", -0.068, -0.030, SPINE_Z0 - 0.02, SPINE_Z1 - 0.02,
                           SPINE_Y0 + 0.035, SPINE_Y1 - 0.02, 0.010, bevel=0.004)
    g.data.materials.append(MATS["inner"])
    shade_smooth(g)
    link_to(g, stem_col)
    objs.append(g)
    return objs


def build_backcover(cover_col, cfg):
    """Rigid D-shaped walnut cover + cream endpaper (the D bowl is structural)."""
    objs = []
    px = cfg["pivot_x"]
    if cfg.get("use_backcover", True):
        finish = MATS.get(cfg.get("cover_finish", "walnut"), MATS["wood"])
        cov = d_prism("Cover_D_" + cfg.get("cover_finish", "walnut").title(), COVER_XB0, px, COVER_R, COVER_Y0, COVER_Y1,
                      left_corner=0.05, bevel=0.011)
        if cfg.get("cover_finish", "walnut") == "walnut":
            cube_project_uv(cov, 0.8)
        cov.data.materials.append(finish)
        shade_smooth(cov)
        link_to(cov, cover_col)
        objs.append(cov)
    if cfg.get("use_endpaper", True):
        ep = d_prism("Endpaper_Cream", COVER_XB0 + 0.005, px, ENDPAPER_R, ENDPAPER_Y0, ENDPAPER_Y1,
                     left_corner=0.04, bevel=0.003)
        polar_uv(ep, px, ENDPAPER_R)
        ep.data.materials.append(MATS["endpaper"])
        shade_smooth(ep)
        link_to(ep, cover_col)
        objs.append(ep)
    return objs


# ------------------------------------------------------------------ geometry: leaves
def leaf_radial(s, t, phase, cfg, tip_var):
    """Return local (u, v) for leaf params s in [0,1] (root->tip), t in [-1,1].
    Straight-ish sides, flat outer end, rounded outer corners, gathered root."""
    u_in = cfg["leaf_u0"]
    L = cfg["leaf_radius"] * (1.0 + tip_var)
    w_out = cfg["leaf_w_out"]; w_in = cfg["leaf_w_in"]; rc = cfg["leaf_corner"]
    v_end = t * w_out
    straight = w_out - rc
    if abs(v_end) <= straight:
        u_end = L
    else:
        q = abs(v_end) - straight
        u_end = L - rc + math.sqrt(max(0.0, rc * rc - q * q))
    u = u_in + s * (u_end - u_in)
    un = (u - u_in) / (L - u_in)
    W = w_in + (w_out - w_in) * smoothstep(0.0, 0.34, un)
    g_root = math.sqrt(max(0.0, 1.0 - (1.0 - s) ** 8))
    v = t * W * g_root
    # deckle: wobble on the long edges, small dips along the rounded end
    v *= 1.0 + 0.008 * math.sin(2 * math.pi * (s * 2.4) + phase * 1.3)
    if s > 0.86:
        u -= 0.006 * ((s - 0.86) / 0.14) * (0.5 + 0.5 * math.sin(2 * math.pi * t * 2.3 + phase * 2.1))
    return u, v


def build_leaf(name, cfg, angle_deg, index, phase, y_base, mat_paper, mat_edge):
    ns, nt = 30, 15
    s_hi = 0.9985
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    mid = (cfg["n_leaves"] - 1) * 0.5
    spread = cfg["leaf_spread"] * ((index - mid) / mid) if mid > 0 else 0.0
    phi = math.radians(angle_deg)
    c, s_ = math.cos(phi), math.sin(phi)
    tau = cfg.get("leaf_twist", 0.0) * math.sin(index * 1.93 + 0.4)
    px = cfg["pivot_x"]
    th = cfg["leaf_thickness"]
    tip_var = cfg["leaf_len_jitter"] * math.sin(index * 2.39 + 0.6)
    cup = cfg["leaf_cup"]
    u_in = cfg["leaf_u0"]
    Lfull = cfg["leaf_radius"] * (1.0 + tip_var)

    rings = []
    for side in (-1, 1):  # -1 front (camera at -Y), +1 back
        grid = []
        for i in range(ns):
            uu = i / (ns - 1)
            s = u_in + (s_hi - u_in) * (0.5 - 0.5 * math.cos(math.pi * uu)) if False else uu
            s = uu
            row = []
            for j in range(nt):
                vv = j / (nt - 1)
                t = math.sin(math.pi * 0.5 * (2.0 * vv - 1.0))
                u, v = leaf_radial(s, t, phase, cfg, tip_var)
                un = (u - u_in) / (Lfull - u_in)
                yc = (y_base + spread * (s ** 2.2) + cup * (t * t) * (0.35 + 0.65 * s)
                      - cfg.get("leaf_tip_curl", 0.0) * (s ** 2.4))
                y0 = yc + side * th * 0.5
                # roll the leaf cross-section about its own radial axis
                y = y0 * math.cos(tau) - v * math.sin(tau)
                vv = y0 * math.sin(tau) + v * math.cos(tau)
                gx = px + u * c - vv * s_
                gz = u * s_ + vv * c
                row.append(bm.verts.new((gx, y, gz)))
            grid.append(row)
        rings.append(grid)

    def add_quad(vs, mat_index, uvs):
        f = bm.faces.new(vs)
        f.material_index = mat_index
        f.smooth = True
        for loop, uv in zip(f.loops, uvs):
            loop[uv_layer].uv = uv

    for side_i, grid in enumerate(rings):
        for i in range(ns - 1):
            for j in range(nt - 1):
                v00, v10, v11, v01 = grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]
                u0_ = i / (ns - 1); u1_ = (i + 1) / (ns - 1)
                v0_ = j / (nt - 1); v1_ = (j + 1) / (nt - 1)
                uvs = [(u0_, v0_), (u1_, v0_), (u1_, v1_), (u0_, v1_)]
                if side_i == 0:
                    add_quad((v00, v01, v11, v10), 0, [uvs[0], uvs[3], uvs[2], uvs[1]])
                else:
                    add_quad((v00, v10, v11, v01), 0, uvs)

    fgrid, bgrid = rings
    # rim at root and tip
    for j in range(nt - 1):
        for (i, flip) in ((0, False), (ns - 1, True)):
            a0, a1 = fgrid[i][j], fgrid[i][j + 1]
            b0, b1 = bgrid[i][j], bgrid[i][j + 1]
            vs = (a0, a1, b1, b0) if not flip else (a0, b0, b1, a1)
            u0_ = i / (ns - 1)
            add_quad(vs, 1, [(u0_, j / (nt - 1)), (u0_, (j + 1) / (nt - 1)),
                             (u0_, (j + 1) / (nt - 1)), (u0_, j / (nt - 1))])
    # rim along the two long sides
    for i in range(ns - 1):
        for (j, flip) in ((0, False), (nt - 1, True)):
            a0, a1 = fgrid[i][j], fgrid[i + 1][j]
            b0, b1 = bgrid[i][j], bgrid[i + 1][j]
            vs = (a0, b0, b1, a1) if not flip else (a0, a1, b1, b0)
            u0_ = i / (ns - 1); u1_ = (i + 1) / (ns - 1)
            add_quad(vs, 1, [(u0_, 0.0), (u0_, 1.0), (u1_, 1.0), (u1_, 0.0)])

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = mesh_from_bm(name, bm)
    obj.data.materials.append(mat_paper)
    obj.data.materials.append(mat_edge)
    return obj


def leaf_angles(cfg, seed=11):
    n = cfg["n_leaves"]
    sweep = cfg["sweep_deg"]
    if n == 1:
        return [0.0]
    rng = random.Random(seed)
    angs = []
    for i in range(n):
        a = -sweep * 0.5 + sweep * i / (n - 1)
        if 0 < i < n - 1:
            a += rng.uniform(-1.0, 1.0) * cfg["leaf_jitter_deg"]
        angs.append(a)
    return angs


def build_pages(cfg, page_col, clear=True):
    if clear:
        for o in list(page_col.objects):
            bpy.data.objects.remove(o, do_unlink=True)
    angs = leaf_angles(cfg)
    objs = []
    for i, a in enumerate(angs):
        y_base = (i - (len(angs) - 1) * 0.5) * cfg["leaf_y_dy"]
        phase = i * 1.37 + 0.4
        paper = MATS["papers"][i % len(MATS["papers"])]
        ob = build_leaf("Page_%02d_%+05.1fdeg" % (i + 1, a), cfg, a, i, phase, y_base,
                        paper, MATS["paper_edge"])
        link_to(ob, page_col)
        objs.append(ob)
    return objs


def build_pivot(pivot_col, cfg):
    objs = []
    px = cfg["pivot_x"]
    head = make_cylinder("Pivot_Head", 0.036, (px, -0.212, 0.0), (px, -0.150, 0.0), vertices=64, bevel=0.007)
    head.data.materials.append(MATS["brass"])
    link_to(head, pivot_col)
    objs.append(head)
    shaft = make_cylinder("Pivot_Shaft", 0.013, (px, -0.16, 0.0), (px, 0.130, 0.0), vertices=32)
    shaft.data.materials.append(MATS["brass"])
    link_to(shaft, pivot_col)
    objs.append(shaft)
    washer = make_cylinder("Pivot_Washer", 0.047, (px, -0.198, 0.0), (px, -0.190, 0.0), vertices=64, bevel=0.002)
    washer.data.materials.append(MATS["brass"])
    link_to(washer, pivot_col)
    objs.append(washer)
    # two small brass hinge pins at the top/bottom of the spine, echoing a book's hinges
    for z in (-0.86, 0.86):
        pin = make_cylinder("Spine_Pin_%+.2f" % z, 0.020, (-0.086, SPINE_Y0 + 0.004, z), (-0.086, SPINE_Y0 - 0.010, z), vertices=48, bevel=0.004)
        pin.data.materials.append(MATS["brass"])
        link_to(pin, pivot_col)
        objs.append(pin)
    return objs


def build_emitter(emitter_col, cfg):
    px = cfg["pivot_x"] - 0.006
    rod = make_cylinder("Gutter_LED", 0.011, (px, 0.005, -0.36), (px, 0.005, 0.36), vertices=24, bevel=0.003)
    rod.data.materials.append(MATS["emitter"])
    rod.visible_camera = False
    link_to(rod, emitter_col)
    return [rod]


# ------------------------------------------------------------------ camera + lights
def look_at(obj, target):
    d = Vector(target) - obj.location
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def add_area(name, loc, target, power, size, color, shape="SQUARE", col=None):
    data = bpy.data.lights.new(name, "AREA")
    data.energy = power
    data.shape = shape
    data.size = size
    data.color = color
    obj = bpy.data.objects.new(name, data)
    obj.location = loc
    bpy.context.scene.collection.objects.link(obj)
    look_at(obj, target)
    if col is not None:
        link_to(obj, col)
    return obj


def add_light(name, loc, power, color, radius=0.05, col=None, light_type="POINT"):
    data = bpy.data.lights.new(name, light_type)
    data.energy = power
    data.color = color
    if light_type == "POINT":
        data.shadow_soft_size = radius
    obj = bpy.data.objects.new(name, data)
    obj.location = loc
    bpy.context.scene.collection.objects.link(obj)
    if col is not None:
        link_to(obj, col)
    return obj


def setup_camera(mode="front", res=(1200, 1200), cfg=None, cam_col=None):
    sc = bpy.context.scene
    cfg = cfg or CFG
    cam_data = bpy.data.cameras.new("Lamp_Camera")
    cam = bpy.data.objects.new("Lamp_Camera", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    if cam_col is not None:
        link_to(cam, cam_col)
    sc.camera = cam
    cx = MARK_CENTER_X
    target = Vector((cx, 0.0, 0.0))
    if mode == "front":
        cam_data.type = "ORTHO"
        cam_data.ortho_scale = 2.52
        cam.location = (cx, -8.0, 0.0)
        cam.rotation_euler = (math.radians(90), 0.0, 0.0)
    elif mode == "icon":
        cam_data.type = "ORTHO"
        cam_data.ortho_scale = 2.36
        cam.location = (cx, -8.0, 0.0)
        cam.rotation_euler = (math.radians(90), 0.0, 0.0)
    elif mode in ("hero", "hero_right"):
        cam_data.type = "PERSP"
        cam_data.lens = 85.0
        cam_data.sensor_width = 36.0
        az = math.radians(13.0 if mode == "hero_right" else -13.0)
        el = math.radians(7.0)
        dist = 6.35
        cam.location = target + Vector((math.sin(az) * math.cos(el) * dist,
                                        -math.cos(az) * math.cos(el) * dist,
                                        math.sin(el) * dist))
        look_at(cam, target + Vector((0.0, 0.0, 0.0)))
    cam_data.dof.use_dof = False
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    return cam


def setup_world(mode="transparent"):
    sc = bpy.context.scene
    world = bpy.data.worlds.new("Lamp_World")
    sc.world = world
    world.use_nodes = True
    nt = world.node_tree
    bg = nt.nodes.get("Background")
    if mode == "light":
        bg.inputs["Color"].default_value = (0.92, 0.89, 0.85, 1.0)
        bg.inputs["Strength"].default_value = 0.5
    elif mode == "dark":
        bg.inputs["Color"].default_value = (0.10, 0.070, 0.048, 1.0)
        bg.inputs["Strength"].default_value = 0.35
    else:
        bg.inputs["Color"].default_value = (0.95, 0.82, 0.68, 1.0)
        bg.inputs["Strength"].default_value = 0.30
    return world


def setup_backdrop(mode, backdrop_col):
    if mode not in ("light", "dark"):
        return None
    me = bpy.data.meshes.new("Backdrop")
    bm = bmesh.new()
    s = 30.0
    vs = [bm.verts.new((0.4 + sx * s, 2.8, sz * s)) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    bm.faces.new(vs)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = mesh_from_bm("Backdrop", bm)
    obj.data.materials.append(MATS["backdrop_" + mode])
    link_to(obj, backdrop_col)
    return obj


def setup_lights(mode, light_col, cfg=None):
    cfg = cfg or CFG
    lights = []
    gx = cfg["pivot_x"] + 0.05
    gutter = (gx + 0.03, -0.15, 0.0)
    if mode == "light":
        lights.append(add_area("Key_Softbox", (-2.5, -4.0, 3.3), (0.34, 0, 0.05), 260.0, 3.8, (1.0, 0.96, 0.90), col=light_col))
        lights.append(add_area("Fill_Right", (3.4, -3.6, 0.4), (0.45, 0, 0.0), 62.0, 3.4, (1.0, 0.92, 0.84), col=light_col))
        lights.append(add_area("Rim_Warm", (0.9, 2.2, 2.3), (0.45, 0, 0.15), 85.0, 2.4, (1.0, 0.64, 0.36), col=light_col))
        lights.append(add_light("Gutter_Glow", gutter, 10.0, (1.0, 0.28, 0.06), radius=0.07, col=light_col))
    elif mode == "dark":
        lights.append(add_area("Key_Softbox", (-2.4, -3.8, 3.5), (0.34, 0, 0.08), 235.0, 3.0, (1.0, 0.86, 0.70), col=light_col))
        lights.append(add_area("Fill_Right", (3.4, -3.4, 0.2), (0.45, 0, 0.0), 26.0, 2.8, (1.0, 0.77, 0.55), col=light_col))
        lights.append(add_area("Rim_Warm", (0.9, 2.2, 2.0), (0.45, 0, 0.15), 190.0, 2.0, (1.0, 0.50, 0.20), col=light_col))
        lights.append(add_light("Gutter_Glow", gutter, 21.0, (1.0, 0.27, 0.055), radius=0.07, col=light_col))
    else:
        lights.append(add_area("Key_Softbox", (-2.5, -4.0, 3.3), (0.34, 0, 0.05), 270.0, 3.6, (1.0, 0.93, 0.85), col=light_col))
        lights.append(add_area("Fill_Right", (3.4, -3.6, 0.4), (0.45, 0, 0.0), 55.0, 3.2, (1.0, 0.88, 0.76), col=light_col))
        lights.append(add_area("Rim_Warm", (0.9, 2.2, 2.3), (0.45, 0, 0.15), 115.0, 2.2, (1.0, 0.62, 0.32), col=light_col))
        lights.append(add_light("Gutter_Glow", gutter, 15.0, (1.0, 0.28, 0.06), radius=0.07, col=light_col))
    return lights


# ------------------------------------------------------------------ render setup
def configure_render(res=(1200, 1200), samples=128, transparent=False, use_gpu=True, denoise=True, exposure=0.0):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = transparent
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    sc.render.image_settings.color_depth = "8"
    sc.render.image_settings.compression = 20
    sc.cycles.samples = samples
    sc.cycles.use_denoising = denoise
    sc.cycles.max_bounces = 8
    sc.cycles.diffuse_bounces = 4
    sc.cycles.glossy_bounces = 4
    sc.cycles.transmission_bounces = 6
    sc.cycles.transparent_max_bounces = 8
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.adaptive_threshold = 0.02
    sc.cycles.device = "CPU"
    if use_gpu:
        try:
            prefs = bpy.context.preferences.addons["cycles"].preferences
            prefs.compute_device_type = "METAL"
            prefs.refresh_devices()
            for d in prefs.devices:
                d.use = d.type == "METAL"
            sc.cycles.device = "GPU"
        except Exception as e:
            print("[lamp] GPU setup failed, CPU fallback:", e)
    try:
        sc.cycles.denoiser = "OPENIMAGEDENOISE"
        sc.cycles.denoising_input_passes = "RGB_ALBEDO_NORMAL"
    except Exception:
        pass
    # "Standard" keeps the amber gutter saturated (AgX pushes the glow to white/pink)
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = exposure
    sc.view_settings.gamma = 1.0
    return sc


def render_to(path):
    sc = bpy.context.scene
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("[lamp] rendered", path)
    return path


# ------------------------------------------------------------------ assembly
def _build_base(cfg):
    global CFG, MATS
    CFG = cfg
    reset_scene()
    ensure_workspace()
    MATS = make_materials(cfg)
    root = new_collection("DengUI_BookLamp")
    cols = {
        "root": root,
        "stem": new_collection("Lamp_Spine_Cover", root),
        "backcover": new_collection("Lamp_D_Cover_Endpaper", root),
        "pages": new_collection("Lamp_Fan_Pages", root),
        "pivot": new_collection("Lamp_Brass_Hardware", root),
        "emitter": new_collection("Lamp_Gutter_LED", root),
        "lights": new_collection("Lights", root),
        "camera": new_collection("Camera", root),
        "backdrop": new_collection("Backdrop", root),
    }
    build_stem(cols["stem"], cfg)
    build_backcover(cols["backcover"], cfg)
    build_pages(cfg, cols["pages"])
    build_pivot(cols["pivot"], cfg)
    build_emitter(cols["emitter"], cfg)
    return cols


def build_lamp(cfg=None, mode="front", res=(1200, 1200), samples=128, gpu=True, transparent=True):
    cfg = dict(CFG if cfg is None else cfg)
    bg_mode = mode if mode in ("light", "dark") else "transparent"
    cfg["emission_strength"] = cfg["emission_strength"] * {"light": 0.78, "dark": 1.25}.get(bg_mode, 1.0)
    cols = _build_base(cfg)
    setup_camera(mode if mode in ("front", "icon") else "front", res, cfg, cols["camera"])
    setup_world(bg_mode)
    setup_lights(bg_mode, cols["lights"], cfg)
    if mode in ("light", "dark"):
        setup_backdrop(bg_mode, cols["backdrop"])
        transparent = False
    configure_render(res=res, samples=samples, transparent=transparent, use_gpu=gpu)
    bpy.context.scene.render.filepath = ""
    return cols


def build_hero(cfg=None, backdrop="light", camera="hero", res=(2048, 2048), samples=160, gpu=True):
    cfg = dict(CFG if cfg is None else cfg)
    cfg["emission_strength"] = cfg["emission_strength"] * {"light": 0.85, "dark": 1.25}.get(backdrop, 1.0)
    cols = _build_base(cfg)
    setup_camera(camera, res, cfg, cols["camera"])
    setup_world(backdrop)
    setup_lights(backdrop, cols["lights"], cfg)
    setup_backdrop(backdrop, cols["backdrop"])
    configure_render(res=res, samples=samples, transparent=False, use_gpu=gpu)
    return cols


if __name__ == "__main__":
    import argparse
    import sys

    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--sweep", type=float, default=140.0)
    ap.add_argument("--leaves", type=int, default=15)
    ap.add_argument("--mode", default="front", choices=["front", "light", "dark", "icon", "hero", "hero_right"])
    ap.add_argument("--res", type=int, default=1024)
    ap.add_argument("--samples", type=int, default=64)
    ap.add_argument("--out", default=os.path.join(ROOT, "work", "preview.png"))
    ap.add_argument("--no-endpaper", action="store_true")
    ap.add_argument("--endpaper", action="store_true")
    ap.add_argument("--no-backcover", action="store_true")
    ap.add_argument("--finish", default="walnut", choices=["walnut", "ink"])
    ap.add_argument("--out-blend", default="")
    ap.add_argument("--no-gpu", action="store_true")
    a = ap.parse_args(argv)
    cfg = dict(CFG); cfg["sweep_deg"] = a.sweep; cfg["n_leaves"] = a.leaves
    if a.no_endpaper:
        cfg["use_endpaper"] = False
    if a.endpaper:
        cfg["use_endpaper"] = True
    if a.no_backcover:
        cfg["use_backcover"] = False
    cfg["cover_finish"] = a.finish
    if a.mode in ("hero", "hero_right"):
        build_hero(cfg, backdrop="light", camera=a.mode, res=(a.res, a.res), samples=a.samples, gpu=not a.no_gpu)
    else:
        build_lamp(cfg, mode=a.mode, res=(a.res, a.res), samples=a.samples, gpu=not a.no_gpu)
    bpy.context.scene.render.filepath = a.out
    if a.out_blend:
        bpy.ops.wm.save_as_mainfile(filepath=a.out_blend)
    bpy.ops.render.render(write_still=True)
    print("[lamp] rendered", a.out)
