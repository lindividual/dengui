"""Mechanism study: 2 leaf styles (D cards vs book-like rounded pages) x 2 openings.
    Blender -b --factory-startup --python scripts/render_mechanism_study.py
Writes oblique/mechanism/work/mech_<id>.png at 900 x 900.
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import book_builder as bb

# id, leaf_style, n_leaves, cover_open, page_fan, label
OPTIONS = [
    ("S1", "d", 7, 25.0, 45.0, "D-card leaves · 7 · cover 25° · pages 45°"),
    ("S2", "d", 7, 40.0, 60.0, "D-card leaves · 7 · cover 40° · pages 60°"),
    ("S3", "rect", 10, 25.0, 45.0, "Book pages · 10 · cover 25° · pages 45°"),
    ("S4", "rect", 10, 40.0, 60.0, "Book pages · 10 · cover 40° · pages 60°"),
]
sel = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for oid, style, n, cov, fan, label in OPTIONS:
    if sel and oid not in sel:
        continue
    bb.build_mechanism(bb.CFG, cover_open=cov, page_fan=fan, back_open=8.0, n_leaves=n,
                       lean=12.0, az=26.0, el=38.0, res=(900, 900), samples=36,
                       emission_factor=0.72, transparent=False, leaf_style=style)
    path = os.path.join(bb.MECH_WORK, "mech_%s.png" % oid)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("[mech-study] %s  %s" % (oid, label), flush=True)
print("[mech-study] done", flush=True)
