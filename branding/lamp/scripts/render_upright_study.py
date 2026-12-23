"""Render upright / reclined sketch-angle options (4 crops).
    Blender -b --factory-startup --python scripts/render_upright_study.py
Writes oblique/work/up_<id>.png at 900 x 900.
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import oblique_builder as ob

# id, sweep, el, yaw, lean, label
OPTIONS = [
    ("U1", 100.0, 36.0, 24.0, 0.0, "Upright · 100° sweep · el 36° · yaw 24° R"),
    ("U2", 100.0, 42.0, 28.0, 0.0, "Upright · 100° sweep · el 42° · yaw 28° R"),
    ("U3", 100.0, 38.0, 26.0, 12.0, "Reclined 12° · 100° sweep · el 38° · yaw 26° R"),
    ("U4", 85.0, 38.0, 26.0, 12.0, "Reclined 12° · 85° sweep · el 38° · yaw 26° R"),
    ("U5", 100.0, 38.0, 26.0, 12.0, "Reclined 12° · 100° sweep · el 38° · yaw 26° R · BACK FAN peek"),
    ("U6", 100.0, 36.0, 24.0, 0.0, "Upright · 100° sweep · el 36° · yaw 24° R · BACK FAN peek"),
]
sel = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for oid, sweep, el, az, lean, label in OPTIONS:
    if sel and oid not in sel:
        continue
    ob.build_upright(sweep=sweep, finish="ink", az=az, el=el, lean=lean, res=(900, 900),
                     samples=40, transparent=False, peek=(oid in ("U5", "U6")))
    path = os.path.join(ob.OBLIQUE_WORK, "up_%s.png" % oid)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("[upright] %s  %s" % (oid, label), flush=True)
print("[upright] done", flush=True)
