"""Render the oblique pose contact-sheet options (angle x camera).
    Blender -b --factory-startup --python scripts/render_oblique_study.py
Outputs oblique/work/opt_<id>.png at 900 x 900.
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import oblique_builder as ob

# id, sweep, elevation, yaw, ortho?, note
OPTIONS = [
    ("A", 80.0, 50.0, 28.0, False, "80° sweep · el 50° · yaw 28°"),
    ("B", 100.0, 50.0, 28.0, False, "100° sweep · el 50° · yaw 28°"),
    ("C", 120.0, 50.0, 28.0, False, "120° sweep · el 50° · yaw 28°"),
    ("D", 100.0, 42.0, 35.0, False, "100° sweep · el 42° · yaw 35°"),
    ("E", 100.0, 58.0, 25.0, False, "100° sweep · el 58° · yaw 25°"),
    ("F", 110.0, 55.0, 32.0, False, "110° sweep · el 55° · yaw 32°"),
    ("G", 100.0, 50.0, 15.0, False, "100° sweep · el 50° · yaw 15°"),
    ("H", 85.0, 50.0, 15.0, False, "85° sweep · el 50° · yaw 15°"),
]

sel = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for oid, sweep, el, az, ortho, note in OPTIONS:
    if sel and oid not in sel:
        continue
    ob.build_oblique(sweep=sweep, finish="ink", az=az, el=el, ortho=ortho,
                     res=(900, 900), samples=40, transparent=False)
    path = os.path.join(ob.OBLIQUE_WORK, "opt_%s.png" % oid)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("[study] %s  %s" % (oid, note), flush=True)
print("[study] done", flush=True)
