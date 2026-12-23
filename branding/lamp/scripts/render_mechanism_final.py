"""Final 2048 renders for the SELECTED S1 mechanism:
D-card leaves x7, cover open 25°, pages fan 45°, back cover 8°, ink covers;
lamp standing, leaning 12° back; camera el 38°, yaw 26° right, 85 mm.
Also renders the walnut-cover alternate and tabletop heroes.
    Blender -b --factory-startup --python scripts/render_mechanism_final.py
Writes oblique/mechanism/work/final_s1_*.png
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import book_builder as bb

WORK = bb.MECH_WORK
os.makedirs(WORK, exist_ok=True)

JOBS = [
    # tag, finish, transparent, emission_factor
    ("final_s1_ink_transparent", "ink", True, 0.76),
    ("final_s1_walnut_transparent", "walnut", True, 0.76),
    ("final_s1_ink_tabletop", "ink", False, 0.72),
    ("final_s1_walnut_tabletop", "walnut", False, 0.72),
]
for tag, finish, transparent, ef in JOBS:
    cfg = dict(bb.CFG)
    cfg["cover_finish"] = finish
    bb.build_mechanism(cfg, cover_open=25.0, page_fan=45.0, back_open=8.0, n_leaves=7,
                       lean=12.0, az=26.0, el=38.0, res=(2048, 2048), samples=96,
                       fill=0.84, emission_factor=ef, transparent=transparent, leaf_style="d")
    path = os.path.join(WORK, tag + ".png")
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("[mechfinal] wrote", path, flush=True)
print("[mechfinal] done", flush=True)
