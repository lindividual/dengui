"""DengUI D book lamp — CORRECTED mechanism (vertical-spine book/fan).

A D-shaped rigid BACK cover and FRONT cover are hinged on the vertical straight
spine (left). The front cover swings open toward the viewer by cover_open degrees
(like a book cover), and 5–9 D-shaped paper leaves, hinged on the same vertical
spine, fan out between/behind them (page_fan = max leaf angle). The D silhouette
is the union of the rigid spine bar, the opened covers and the fanned leaves.

Reuses lamp_builder materials/spine/hardware and oblique_builder's tabletop,
camera + auto-fit helpers. The old radial-fan model is untouched.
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
import oblique_builder as ob

# geometry (local coords: hinge axis at x=0, y=0, z vertical; +x bowl; -y toward camera)
HINGE_X = 0.02
COVER_STEM = 0.11
COVER_R = 1.0
COVER_T = 0.060
LEAF_STEM = 0.10
LEAF_R = 0.965
LEAF_T = 0.0045
LEAF_X0 = 0.015

BOOK_COLLS = ["Lamp_Spine_Cover", "Lamp_D_Covers", "Lamp_Leaf_Fan", "Lamp_Brass_Hardware", "Lamp_Gutter_LED"]
MECH_DIR = os.path.join(lb.ROOT, "oblique", "mechanism")
MECH_WORK = os.path.join(MECH_DIR, "work")


def d_leaf_outline(xb0, px, R, lc=0.028, seg=110, deckle=0.006, phase=0.0, tip_var=0.0):
    """D outline with a deckled outer arc; straight hinge edge at xb0."""
    Rr = R * (1.0 + tip_var)
    pts = []
    for k in range(seg + 1):
        a = math.pi * 0.5 - math.pi * k / seg
        rr = Rr + deckle * (0.6 * math.sin(5.2 * a + phase) + 0.4 * math.sin(11.3 * a + phase * 1.7))
        pts.append((px + rr * math.cos(a), rr * math.sin(a)))
    for k in range(1, 7):
        a = -math.pi * 0.5 - (math.pi * 0.5) * k / 6
        pts.append((xb0 + lc + lc * math.cos(a), -R + lc + lc * math.sin(a)))
    pts.append((xb0, R - lc))
    for k in range(1, 7):
        a = math.pi - (math.pi * 0.5) * k / 6
        pts.append((xb0 + lc + lc * math.cos(a), R - lc + lc * math.sin(a)))
    return pts


def make_d_leaf(name, angle_deg, idx, phase, mat_paper, mat_edge, tip_var=0.0):
    """D-shaped thin paper sheet with deckled arc, hinged at local x=0.
    UVs are remapped to the warm/emissive band of the paper textures so the
    visible fan reads as backlit paper."""
    xb0 = LEAF_X0
    px = LEAF_STEM
    R = LEAF_R
    xmax = px + R
    pts = d_leaf_outline(xb0, px, R, phase=phase, tip_var=tip_var)
    n = len(pts)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    front = [bm.verts.new((x, -LEAF_T * 0.5, z)) for x, z in pts]
    back = [bm.verts.new((x, LEAF_T * 0.5, z)) for x, z in pts]
    f_front = bm.faces.new(front)
    f_front.material_index = 0
    f_front.smooth = True
    f_back = bm.faces.new(list(reversed(back)))
    f_back.material_index = 0
    f_back.smooth = True
    for f in (f_front, f_back):
        for lp in f.loops:
            co = lp.vert.co
            u = 0.30 * max(0.0, min(1.0, (co.x - xb0) / (xmax - xb0)))
            v = 0.06 + 0.88 * max(0.0, min(1.0, (co.z + R) / (2.0 * R)))
            lp[uv].uv = (u, v)
    for i in range(n):
        j = (i + 1) % n
        f = bm.faces.new((front[i], front[j], back[j], back[i]))
        f.material_index = 1
        f.smooth = True
        for lp in f.loops:
            lp[uv].uv = (0.0, 0.0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = lb.mesh_from_bm(name, bm)
    obj.data.materials.append(mat_paper)
    obj.data.materials.append(mat_edge)
    obj.location = (HINGE_X, 0.0, 0.0)
    obj.rotation_mode = "XYZ"
    obj.rotation_euler = (0.0, 0.0, -math.radians(angle_deg))
    return obj


def make_d_cover(name, angle_deg, cfg, mat):
    """Rigid D-shaped cover board; positive angle_deg swings toward the viewer."""
    obj = lb.d_prism(name, 0.0, COVER_STEM, COVER_R, -COVER_T * 0.5, COVER_T * 0.5,
                     left_corner=0.032, bevel=0.012, arc_segments=128)
    if cfg.get("cover_finish", "ink") == "walnut":
        lb.cube_project_uv(obj, 0.8)
    obj.data.materials.append(mat)
    lb.shade_smooth(obj)
    obj.location = (HINGE_X, 0.0, 0.0)
    obj.rotation_mode = "XYZ"
    obj.rotation_euler = (0.0, 0.0, -math.radians(angle_deg))
    return obj


def make_collections():
    root = lb.new_collection("DengUI_DBookLamp")
    cols = {
        "root": root,
        "stem": lb.new_collection("Lamp_Spine_Cover", root),
        "covers": lb.new_collection("Lamp_D_Covers", root),
        "pages": lb.new_collection("Lamp_Leaf_Fan", root),
        "pivot": lb.new_collection("Lamp_Brass_Hardware", root),
        "emitter": lb.new_collection("Lamp_Gutter_LED", root),
        "lights": lb.new_collection("Lights", root),
        "camera": lb.new_collection("Camera", root),
        "backdrop": lb.new_collection("Tabletop", root),
    }
    return cols


def rect_outline(W, H, r_outer=0.085, r_hinge=0.022, deckle=0.005, phase=0.0):
    """Book-like page outline: hinge edge at x=0, rounded outer corners,
    slight deckle along the top/bottom edges."""
    x0, x1 = 0.0, W
    z0, z1 = -H * 0.5, H * 0.5
    pts = [(x0 + r_hinge, z1)]
    for t in (0.14, 0.3, 0.46, 0.62, 0.78, 0.9):
        xx = x0 + r_hinge + (x1 - r_outer - (x0 + r_hinge)) * t
        pts.append((xx, z1 + deckle * math.sin(2 * math.pi * 1.7 * t + phase)))
    for k in range(0, 7):
        a = math.pi * 0.5 - (math.pi * 0.5) * k / 6
        pts.append((x1 - r_outer + r_outer * math.cos(a), z1 - r_outer + r_outer * math.sin(a)))
    for t in (0.16, 0.34, 0.52, 0.7, 0.86):
        zz = z1 - r_outer - (z1 - r_outer - (z0 + r_outer)) * t
        pts.append((x1 + deckle * 0.8 * math.sin(2 * math.pi * 1.5 * t + phase * 1.3), zz))
    for k in range(0, 7):
        a = -(math.pi * 0.5) * k / 6
        pts.append((x1 - r_outer + r_outer * math.cos(a), z0 + r_outer + r_outer * math.sin(a)))
    for t in (0.86, 0.7, 0.52, 0.34, 0.16):
        xx = (x0 + r_hinge) + (x1 - r_outer - (x0 + r_hinge)) * t
        pts.append((xx, z0 - deckle * math.sin(2 * math.pi * 1.7 * t + phase)))
    for k in range(0, 7):
        a = -math.pi * 0.5 - (math.pi * 0.5) * k / 6
        pts.append((x0 + r_hinge + r_hinge * math.cos(a), z0 + r_hinge + r_hinge * math.sin(a)))
    for k in range(1, 7):
        a = math.pi - (math.pi * 0.5) * k / 6
        pts.append((x0 + r_hinge + r_hinge * math.cos(a), z1 - r_hinge + r_hinge * math.sin(a)))
    return pts


def make_rect_leaf(name, angle_deg, idx, phase, mat_paper, mat_edge, W=0.84, H=1.86, tip_var=0.0):
    """Book-like rounded-rectangle page, hinged along the left long edge."""
    pts = rect_outline(W * (1.0 + 0.5 * tip_var), H, phase=phase)
    n = len(pts)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    front = [bm.verts.new((x, -LEAF_T * 0.5, z)) for x, z in pts]
    back = [bm.verts.new((x, LEAF_T * 0.5, z)) for x, z in pts]
    f1 = bm.faces.new(front); f1.material_index = 0; f1.smooth = True
    f2 = bm.faces.new(list(reversed(back))); f2.material_index = 0; f2.smooth = True
    for fc in (f1, f2):
        for lp in fc.loops:
            co = lp.vert.co
            u = 0.30 * max(0.0, min(1.0, co.x / W))
            v = 0.06 + 0.88 * max(0.0, min(1.0, (co.z + H * 0.5) / H))
            lp[uv].uv = (u, v)
    for i in range(n):
        j = (i + 1) % n
        fq = bm.faces.new((front[i], front[j], back[j], back[i]))
        fq.material_index = 1; fq.smooth = True
        for lp in fq.loops:
            lp[uv].uv = (0.0, 0.0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = lb.mesh_from_bm(name, bm)
    obj.data.materials.append(mat_paper)
    obj.data.materials.append(mat_edge)
    obj.location = (HINGE_X, 0.0, 0.0)
    obj.rotation_mode = "XYZ"
    obj.rotation_euler = (0.0, 0.0, -math.radians(angle_deg))
    return obj


def build_mechanism(cfg, cover_open=25.0, page_fan=40.0, back_open=8.0, n_leaves=7,
                    lean=12.0, az=26.0, el=38.0, res=(900, 900), samples=40, fill=0.84,
                    emission_factor=0.74, transparent=False, dist=7.5, ortho=False,
                    leaf_style="d", page_fan_deg=None):
    os.makedirs(MECH_WORK, exist_ok=True)
    cfg = dict(cfg)
    cfg["emission_strength"] = cfg["emission_strength"] * emission_factor
    lb.reset_scene()
    lb.ensure_workspace()
    lb.MATS = lb.make_materials(cfg)
    cols = make_collections()
    finish = cfg.get("cover_finish", "ink")
    mat = lb.MATS["wood"] if finish == "walnut" else lb.MATS["ink"]

    # rigid spine bar (old stem, D stem) + brass hardware (hinge pins + center boss)
    lb.build_stem(cols["stem"], cfg)
    lb.build_emitter(cols["emitter"], cfg)
    lb.build_pivot(cols["pivot"], cfg)

    # covers
    back = make_d_cover("Cover_Back", -back_open, cfg, mat)   # -angle = away from viewer
    lb.link_to(back, cols["covers"])
    front = make_d_cover("Cover_Front", cover_open, cfg, mat)  # +angle = toward viewer
    lb.link_to(front, cols["covers"])

    # D-shaped paper leaves fanning from near the back cover to the front
    if n_leaves > 1:
        alphas = [2.5 + (page_fan - 2.5) * i / (n_leaves - 1) for i in range(n_leaves)]
    else:
        alphas = [page_fan]
    for i, a in enumerate(alphas):
        paper = lb.MATS["papers"][i % len(lb.MATS["papers"])]
        tip_var = 0.007 * math.sin(i * 2.1 + 0.7)
        if leaf_style == "rect":
            leaf = make_rect_leaf("Leaf_%02d_%+05.1fdeg" % (i + 1, a), a, i, i * 1.3 + 0.4,
                                  paper, lb.MATS["paper_edge"], tip_var=tip_var)
        else:
            leaf = make_d_leaf("Leaf_%02d_%+05.1fdeg" % (i + 1, a), a, i, i * 1.3 + 0.4,
                               paper, lb.MATS["paper_edge"], tip_var=tip_var)
        lb.link_to(leaf, cols["pages"])

    objs = []
    for cname in BOOK_COLLS:
        c = bpy.data.collections.get(cname)
        if c:
            objs.extend(list(c.objects))
    bpy.context.view_layer.update()

    # stand on tabletop then lean the whole book back, then sit on z=0
    T = Matrix.Translation((0.0, 0.0, 1.062))
    for o in objs:
        o.matrix_world = T @ o.matrix_world
    bpy.context.view_layer.update()
    low = min((o.matrix_world @ Vector(c)).z for o in objs for c in o.bound_box)
    # find the bottom-back edge y (spine back at y=+0.172)
    piv = Vector((0.42, 0.172, low))
    Mrot = Matrix.Translation(piv) @ Matrix.Rotation(math.radians(-lean), 4, "X") @ Matrix.Translation(-piv)
    Rtot = Mrot @ T
    for o in objs:
        o.matrix_world = Mrot @ o.matrix_world
    bpy.context.view_layer.update()
    minz = min((o.matrix_world @ Vector(c)).z for o in objs for c in o.bound_box)
    Lfix = Matrix.Translation((0.0, 0.0, -minz))
    for o in objs:
        o.matrix_world = Lfix @ o.matrix_world
    Mtot = Lfix @ Rtot
    bpy.context.view_layer.update()

    ob.setup_world()
    if not transparent:
        ob.add_tabletop()
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    cam, target = ob.add_camera((0.42, 0.04, 0.92), az, el, dist, ortho=ortho, cam_col=cols["camera"])
    ob.fit_camera(cam, objs, target, fill=fill, ortho=ortho)

    # lights (upright study rig + warm interior gutter glow)
    tgt = (0.42, 0.03, 0.9)
    lb.add_area("Book_Key", (-2.7, -3.2, 3.7), tgt, 210.0, 4.0, (1.0, 0.95, 0.89), col=cols["lights"])
    lb.add_area("Book_Fill", (3.1, -2.2, 2.7), tgt, 46.0, 3.6, (1.0, 0.90, 0.80), col=cols["lights"])
    lb.add_area("Book_Rim", (1.0, 2.6, 2.5), tgt, 95.0, 2.6, (1.0, 0.66, 0.38), col=cols["lights"])
    gp = Mtot @ Vector((HINGE_X + 0.10, -0.10, 0.0))
    lb.add_light("Book_Gutter_Glow", tuple(gp), 8.0, (1.0, 0.30, 0.07), radius=0.07, col=cols["lights"])

    lb.configure_render(res=res, samples=samples, transparent=transparent, use_gpu=True)
    sc.camera = cam
    return cols, cam, Mtot


CFG = dict(lb.CFG)
CFG["cover_finish"] = "ink"


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--cover", type=float, default=25.0)
    ap.add_argument("--pages", type=float, default=40.0)
    ap.add_argument("--back", type=float, default=8.0)
    ap.add_argument("--leaves", type=int, default=7)
    ap.add_argument("--lean", type=float, default=12.0)
    ap.add_argument("--az", type=float, default=26.0)
    ap.add_argument("--el", type=float, default=38.0)
    ap.add_argument("--res", type=int, default=900)
    ap.add_argument("--samples", type=int, default=40)
    ap.add_argument("--out", default=os.path.join(MECH_WORK, "test.png"))
    a = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    build_mechanism(CFG, cover_open=a.cover, page_fan=a.pages, back_open=a.back, n_leaves=a.leaves,
                    lean=a.lean, az=a.az, el=a.el, res=(a.res, a.res), samples=a.samples, transparent=False)
    bpy.context.scene.render.filepath = a.out
    bpy.ops.render.render(write_still=True)
    print("[mech] rendered", a.out, flush=True)
