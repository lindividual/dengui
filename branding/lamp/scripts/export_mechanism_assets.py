"""Save the selected S1 mechanism as .blend / .glb (ink primary + walnut alternate).
    Blender -b --factory-startup --python scripts/export_mechanism_assets.py
Writes oblique/mechanism/lamp-mechanism.blend/.glb and ...-walnut.blend/.glb.
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import book_builder as bb

MECH = bb.MECH_DIR
os.makedirs(MECH, exist_ok=True)


def export(finish):
    cfg = dict(bb.CFG)
    cfg["cover_finish"] = finish
    cols, cam, M = bb.build_mechanism(cfg, cover_open=25.0, page_fan=45.0, back_open=8.0, n_leaves=7,
                                      lean=12.0, az=26.0, el=38.0, res=(2048, 2048), samples=96,
                                      fill=0.84, emission_factor=0.72, transparent=False, leaf_style="d")
    root = cols["root"]
    root["mechanism"] = "vertical-spine book/fan: D covers + D-card leaves hinged on the spine"
    root["chosen_pose"] = "S1"
    root["cover_open_deg"] = 25.0
    root["page_fan_deg"] = 45.0
    root["back_cover_open_deg"] = 8.0
    root["leaf_style"] = "D-card"
    root["leaf_count"] = 7
    root["camera_elevation_deg"] = 38.0
    root["camera_yaw_deg"] = 26.0
    root["lean_back_deg"] = 12.0
    root["note"] = "D cover STEM = spine bar; hinged at x=0.02; bowl R=1.0; 1 BU = 11 cm. Front cover opens toward -Y. Camera el 38 / yaw 26 right."
    sc = bpy.context.scene
    sc.render.filepath = "//renders/mechanism-%s-2048.png" % finish
    try:
        bpy.ops.file.pack_all()
    except Exception as e:
        print("[mech-export] pack warn:", e)
    base = os.path.join(MECH, "lamp-mechanism" if finish == "ink" else "lamp-mechanism-walnut")
    bpy.ops.wm.save_as_mainfile(filepath=base + ".blend")
    print("[mech-export] saved", base + ".blend", flush=True)

    bpy.ops.object.select_all(action="DESELECT")
    n = 0
    for cname in bb.BOOK_COLLS:
        c = bpy.data.collections.get(cname)
        if c:
            for o in c.objects:
                o.select_set(True)
                n += 1
    bpy.context.view_layer.objects.active = bpy.data.objects.get("Cover_Front")
    kwargs = dict(filepath=base + ".glb", export_format="GLB", use_selection=True, export_apply=True,
                  export_yup=True, export_materials="EXPORT", export_image_format="AUTO",
                  export_cameras=False, export_lights=False, export_extras=False,
                  export_animations=False, export_texcoords=True, export_normals=True)
    try:
        bpy.ops.export_scene.gltf(**kwargs)
    except TypeError as e:
        print("[mech-export] gltf arg fallback:", e)
        for k in ("export_image_format", "export_extras", "export_texcoords", "export_normals", "export_animations"):
            kwargs.pop(k, None)
        bpy.ops.export_scene.gltf(**kwargs)
    print("[mech-export] exported", base + ".glb", "objects:", n,
          "size:", round(os.path.getsize(base + ".glb") / 1e6, 2), "MB", flush=True)


for fin in ("ink", "walnut"):
    export(fin)
