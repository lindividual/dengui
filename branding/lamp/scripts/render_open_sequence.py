"""Render a fan-opening loop (0° -> 150° -> 0°) as transparent 640² plates.
    Blender -b --factory-startup --python scripts/render_open_sequence.py
"""
import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lamp_builder as lb

OUT = os.path.join(lb.ROOT, "work", "anim")
os.makedirs(OUT, exist_ok=True)


def smooth(t):
    return 0.5 - 0.5 * math.cos(math.pi * max(0.0, min(1.0, t)))


open_sweeps = [150.0 * smooth(i / 9.0) for i in range(10)]          # 0 .. 150
hold = [150.0, 150.0]
close_sweeps = [150.0 * smooth(1.0 - i / 9.0) for i in range(1, 10)]  # 150 -> 0
close_sweeps[-1] = 0.0
frames = open_sweeps + hold + close_sweeps + [0.0, 0.0]

for k, ang in enumerate(frames):
    c = dict(lb.CFG)
    c["cover_finish"] = "ink"
    c["sweep_deg"] = ang
    lb.build_lamp(c, mode="light", res=(640, 640), samples=16, gpu=True)
    for o in list(bpy.data.collections.get("Backdrop").objects):
        bpy.data.objects.remove(o, do_unlink=True)
    sc = bpy.context.scene
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.filepath = os.path.join(OUT, "frame_%02d.png" % k)
    bpy.ops.render.render(write_still=True)
    print("[anim] frame %02d/%02d  sweep %.1f" % (k + 1, len(frames), ang), flush=True)
print("[anim] done", len(frames))
