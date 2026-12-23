"""Oblique top-down 'on the tabletop' posing for the D book lamp.
Imports lamp_builder, lays the upright lamp flat on a surface (old front = up,
old +Z = table 'north'), adds a warm tabletop, top-down camera and light rig.

New work only: used by the oblique study / final renders and exports.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lamp_builder as lb

LAMP_COLLS = ["Lamp_Spine_Cover", "Lamp_D_Cover_Endpaper", "Lamp_Fan_Pages", "Lamp_Brass_Hardware", "Lamp_Gutter_LED"]
LIFT = 0.172          # old +Y (back of spine) becomes the lowest point: rests on z = 0
OBLIQUE_DIR = os.path.join(lb.ROOT, "oblique")
OBLIQUE_WORK = os.path.join(OBLIQUE_DIR, "work")


def lie_flat():
    """Rotate all lamp geometry from the upright XZ plane onto the tabletop (XY).
    old front (-Y) -> up (+Z); old up (+Z) -> table 'north' (+Y)."""
    M = Matrix.Translation((0.0, 0.0, LIFT)) @ Matrix.Rotation(math.radians(-90.0), 4, "X")
    for cname in LAMP_COLLS:
        col = bpy.data.collections.get(cname)
        if col:
            for o in col.objects:
                o.matrix_world = M @ o.matrix_world
    bpy.context.view_layer.update()


def make_tabletop_material():
    m = bpy.data.materials.new("Tabletop_Warm")
    m.use_nodes = True
    nt = m.node_tree
    nodes, links = nt.nodes, nt.links
    b = nodes.get("Principled BSDF")
    noise = nodes.new("ShaderNodeTexNoise"); noise.location = (-500, 180)
    noise.inputs["Scale"].default_value = 2.3
    noise.inputs["Detail"].default_value = 5.0
    noise.inputs["Roughness"].default_value = 0.55
    ramp = nodes.new("ShaderNodeValToRGB"); ramp.location = (-260, 180)
    ramp.color_ramp.elements[0].position = 0.32
    ramp.color_ramp.elements[0].color = (0.690, 0.650, 0.585, 1.0)
    ramp.color_ramp.elements[1].position = 0.72
    ramp.color_ramp.elements[1].color = (0.600, 0.560, 0.495, 1.0)
    links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.80
    b.inputs["Specular IOR Level"].default_value = 0.22
    n2 = nodes.new("ShaderNodeTexNoise"); n2.location = (-500, -220)
    n2.inputs["Scale"].default_value = 90.0
    n2.inputs["Detail"].default_value = 2.0
    bump = nodes.new("ShaderNodeBump"); bump.location = (-220, -200)
    bump.inputs["Strength"].default_value = 0.10
    bump.inputs["Distance"].default_value = 0.003
    links.new(n2.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m


def add_tabletop():
    me = bpy.data.meshes.new("Tabletop")
    bm = bmesh.new()
    s = 24.0
    vs = [bm.verts.new((0.42 + dx * s, dy * s, 0.0)) for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    bm.faces.new(vs)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("Tabletop", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(make_tabletop_material())
    return obj


def setup_world():
    sc = bpy.context.scene
    world = bpy.data.worlds.new("Oblique_World")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.90, 0.87, 0.82, 1.0)
    bg.inputs["Strength"].default_value = 0.34


def add_camera(target, az_deg, el_deg, dist, ortho=False, cam_col=None, cam_col_name="Camera"):
    sc = bpy.context.scene
    data = bpy.data.cameras.new("Camera_Oblique")
    cam = bpy.data.objects.new("Camera_Oblique", data)
    sc.collection.objects.link(cam)
    if cam_col is not None:
        lb.link_to(cam, cam_col)
    sc.camera = cam
    az, el = math.radians(az_deg), math.radians(el_deg)
    target = Vector(target)
    cam.location = target + Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el))) * dist
    if ortho:
        data.type = "ORTHO"
        data.ortho_scale = 2.6
    else:
        data.type = "PERSP"
        data.lens = 85.0
        data.sensor_width = 36.0
    data.dof.use_dof = False
    lb.look_at(cam, target)
    return cam, target


def fit_camera(cam, objects, target, fill=0.86, ortho=False, iterations=8):
    """Centre the lamp bbox in frame and fit it to 'fill' of the square frame."""
    from bpy_extras.object_utils import world_to_camera_view
    sc = bpy.context.scene
    target = Vector(target)
    for _ in range(iterations):
        bpy.context.view_layer.update()
        pts = []
        for o in objects:
            for c in o.bound_box:
                pts.append(o.matrix_world @ Vector(c))
        co = [world_to_camera_view(sc, cam, p) for p in pts]
        xs = [p.x for p in co]; ys = [p.y for p in co]
        minx, maxx, miny, maxy = min(xs), max(xs), min(ys), max(ys)
        cx, cy = (minx + maxx) * 0.5, (miny + maxy) * 0.5
        w, h = maxx - minx, maxy - miny
        f = max(w, h) / fill
        if ortho:
            cam.data.ortho_scale *= f
            half = cam.data.ortho_scale
        else:
            cam.location = target + (cam.location - target) * f
            half = 0.4235 * (cam.location - target).length
        q = cam.matrix_world.to_quaternion()
        right = q @ Vector((1, 0, 0)); up = q @ Vector((0, 1, 0))
        shift = right * ((cx - 0.5) * half) + up * ((cy - 0.5) * half)
        cam.location += shift
        target = target + shift
        lb.look_at(cam, target)
    return target


def lamp_objects():
    objs = []
    for cname in LAMP_COLLS:
        col = bpy.data.collections.get(cname)
        if col:
            objs.extend(list(col.objects))
    return objs


def add_lights(light_col, emission=1.0):
    tgt = (0.42, 0.03, 0.10)
    lb.add_area("Oblique_Key", (-2.9, -3.0, 3.8), tgt, 195.0, 4.2, (1.0, 0.95, 0.89), col=light_col)
    lb.add_area("Oblique_Fill", (3.1, -2.2, 2.9), tgt, 42.0, 3.6, (1.0, 0.90, 0.80), col=light_col)
    lb.add_area("Oblique_Rim", (0.9, 2.7, 2.6), tgt, 80.0, 2.6, (1.0, 0.66, 0.38), col=light_col)
    lb.add_light("Oblique_Gutter_Glow", (0.112, 0.0, 0.31), 6.0, (1.0, 0.30, 0.07), radius=0.07, col=light_col)


def build_oblique(sweep=100.0, finish="ink", az=28.0, el=50.0, ortho=False, res=(960, 960),
                  samples=56, fill=0.86, emission_factor=0.72, transparent=False, dist=6.0,
                  gutter_col=None):
    """Build a complete oblique top-down scene. Returns dict with cols/camera."""
    os.makedirs(OBLIQUE_WORK, exist_ok=True)
    cfg = dict(lb.CFG)
    cfg["sweep_deg"] = sweep
    cfg["cover_finish"] = finish
    cfg["emission_strength"] = cfg["emission_strength"] * emission_factor
    cols = lb._build_base(cfg)
    lie_flat()
    setup_world()
    if not transparent:
        add_tabletop()
    # resolution MUST be square before fitting, world_to_camera_view uses it
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = res
    bpy.context.scene.render.resolution_percentage = 100
    cam, target = add_camera((0.42, 0.02, 0.10), az, el, dist, ortho=ortho, cam_col=cols["camera"])
    fit_camera(cam, lamp_objects(), target, fill=fill, ortho=ortho)
    add_lights(cols["lights"], cfg["emission_strength"])
    lb.configure_render(res=res, samples=samples, transparent=transparent, use_gpu=True)
    bpy.context.scene.camera = cam
    if gutter_col is not None:
        cols["camera"] = gutter_col
    return cols, cam




# ------------------------------------------------------------------ upright / reclined (sketch angle)
def _stand_up(lean_deg=0.0):
    """Stand the lamp on the tabletop (bottom at z=0), optionally leaning back
    around its bottom-back edge so the top and right cover thickness show."""
    T = Matrix.Translation((0.0, 0.0, 1.062))
    M = T
    if lean_deg:
        piv = Vector((0.42, 0.172, 0.0))
        M = Matrix.Translation(piv) @ Matrix.Rotation(math.radians(-lean_deg), 4, "X") @ Matrix.Translation(-piv) @ T
    for o in lamp_objects():
        o.matrix_world = M @ o.matrix_world
    bpy.context.view_layer.update()
    return M



def add_peek_fan(cfg, page_col, n=5, angles=(30.0, 44.0, 58.0, 72.0, 86.0), radius=1.22, y_behind=0.184):
    """Optional 'back fan': a few larger leaves hinged at the same pivot but
    sitting BEHIND the rigid D cover, so their tips fan out above / behind the
    cover's top and right edges (like the user's sketch). The cover front face
    is unchanged."""
    pcfg = dict(cfg)
    pcfg.update(dict(leaf_radius=radius, leaf_w_out=0.14, leaf_w_in=0.08, leaf_corner=0.05,
                     leaf_twist=0.0, leaf_tip_curl=0.0, leaf_cup=0.0, leaf_spread=0.0,
                     leaf_len_jitter=0.008, n_leaves=n))
    objs = []
    for k, a in enumerate(angles[:n]):
        yb = y_behind + k * 0.004
        paper = lb.MATS["papers"][k % len(lb.MATS["papers"])]
        ob = lb.build_leaf("Peek_%02d_%+05.1fdeg" % (k + 1, a), pcfg, a, k, k * 1.7 + 0.9, yb, paper, lb.MATS["paper_edge"])
        lb.link_to(ob, page_col)
        objs.append(ob)
    return objs

def add_upright_lights(light_col, M, sweep, peek=False):
    tgt = (0.42, 0.03, 0.9)
    lb.add_area("Upright_Key", (-2.6, -3.2, 3.7), tgt, 210.0, 4.0, (1.0, 0.95, 0.89), col=light_col)
    lb.add_area("Upright_Fill", (3.1, -2.2, 2.7), tgt, 46.0, 3.6, (1.0, 0.90, 0.80), col=light_col)
    lb.add_area("Upright_Rim", (1.0, 2.6, 2.5), tgt, 95.0, 2.6, (1.0, 0.66, 0.38), col=light_col)
    if peek:
        lb.add_area("Upright_BackFill", (0.4, 2.4, 2.4), (0.45, 0.24, 1.05), 70.0, 2.8, (1.0, 0.86, 0.68), col=light_col)
    gp = M @ Vector((0.112, -0.17, 0.0))
    lb.add_light("Upright_Gutter_Glow", tuple(gp), 7.0, (1.0, 0.30, 0.07), radius=0.07, col=light_col)


def build_upright(sweep=100.0, finish="ink", az=24.0, el=36.0, lean=0.0, res=(900, 900),
                  samples=40, fill=0.84, emission_factor=0.72, dist=7.5, transparent=False,
                  ortho=False, fan_shift=None, peek=False):
    """Upright (optionally reclined) lamp on a tabletop, camera above-front-right.
    fan_shift: optional (dx, dz) applied to all pages in the front plane (for A/B tests)."""
    os.makedirs(OBLIQUE_WORK, exist_ok=True)
    cfg = dict(lb.CFG)
    cfg["sweep_deg"] = sweep
    cfg["cover_finish"] = finish
    cfg["emission_strength"] = cfg["emission_strength"] * emission_factor
    cols = lb._build_base(cfg)
    if peek:
        add_peek_fan(cfg, cols["pages"])
    M = _stand_up(lean)
    setup_world()
    if not transparent:
        add_tabletop()
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = res
    bpy.context.scene.render.resolution_percentage = 100
    cam, target = add_camera((0.42, 0.04, 0.92), az, el, dist, ortho=ortho, cam_col=cols["camera"])
    fit_camera(cam, lamp_objects(), target, fill=fill, ortho=ortho)
    add_upright_lights(cols["lights"], M, sweep, peek=peek)
    lb.configure_render(res=res, samples=samples, transparent=transparent, use_gpu=True)
    bpy.context.scene.camera = cam
    return cols, cam


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--sweep", type=float, default=100.0)
    ap.add_argument("--el", type=float, default=50.0)
    ap.add_argument("--az", type=float, default=28.0)
    ap.add_argument("--ortho", action="store_true")
    ap.add_argument("--finish", default="ink", choices=["ink", "walnut"])
    ap.add_argument("--res", type=int, default=900)
    ap.add_argument("--samples", type=int, default=48)
    ap.add_argument("--out", default=os.path.join(OBLIQUE_WORK, "test.png"))
    a = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    build_oblique(sweep=a.sweep, finish=a.finish, az=a.az, el=a.el, ortho=a.ortho,
                  res=(a.res, a.res), samples=a.samples, transparent=False)
    bpy.context.scene.render.filepath = a.out
    bpy.ops.render.render(write_still=True)
    print("[oblique] rendered", a.out, flush=True)
