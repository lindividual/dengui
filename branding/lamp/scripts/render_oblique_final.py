"""Final 2048 renders for the chosen upright/leaning U3 pose
(Reclined 12°, 100° sweep, el 38°, yaw 26° right, el; ink cover; no back fan) and
the U6 alternate (upright, 100°, el 36°, yaw 24° right, with 5-leaf back fan).
    Blender -b --factory-startup --python scripts/render_oblique_final.py -- u3
    Blender -b --factory-startup --python scripts/render_oblique_final.py -- u6
Writes oblique/work/final_u3_*.png / final_u6_*.png  (2048², 96 samples).
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import oblique_builder as ob

WORK = ob.OBLIQUE_WORK
os.makedirs(WORK, exist_ok=True)

JOBS = {
    "u3": [
        # tag, finish, transparent, lean, az, el, emission_factor
        ("final_u3_ink_transparent", "ink", True, 12.0, 26.0, 38.0, 0.74),
        ("final_u3_walnut_transparent", "walnut", True, 12.0, 26.0, 38.0, 0.74),
        ("final_u3_ink_tabletop", "ink", False, 12.0, 26.0, 38.0, 0.72),
    ],
    "u6": [
        ("final_u6_ink_transparent", "ink", True, 0.0, 24.0, 36.0, 0.74),
        ("final_u6_walnut_transparent", "walnut", True, 0.0, 24.0, 36.0, 0.74),
    ],
}
sel = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["u3"]
for key in sel:
    for tag, finish, transparent, lean, az, el, ef in JOBS[key]:
        ob.build_upright(sweep=100.0, finish=finish, az=az, el=el, lean=lean,
                         res=(2048, 2048), samples=96, fill=0.84,
                         emission_factor=ef, transparent=transparent, peek=(key == "u6"))
        path = os.path.join(WORK, tag + ".png")
        bpy.context.scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        print("[oblfinal] wrote", path, flush=True)
print("[oblfinal] done", flush=True)
