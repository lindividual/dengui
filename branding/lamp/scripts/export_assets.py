"""Build the selected 150-degree lamp, save the .blend source and export .glb.
    Blender -b --factory-startup --python scripts/export_assets.py -- walnut
    Blender -b --factory-startup --python scripts/export_assets.py -- ink
"""
import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lamp_builder as lb

ROOT = lb.ROOT
LAMP_COLLS = ["Lamp_Spine_Cover", "Lamp_D_Cover_Endpaper", "Lamp_Fan_Pages", "Lamp_Brass_Hardware", "Lamp_Gutter_LED"]


def export(finish):
    cfg = dict(lb.CFG)
    cfg["cover_finish"] = finish
    cfg["sweep_deg"] = 150.0
    cols = lb.build_hero(cfg, backdrop="light", camera="hero_right", res=(2048, 2048), samples=128, gpu=True)
    sc = bpy.context.scene
    # extra front camera in the .blend (hero camera stays active)
    camd = bpy.data.cameras.new("Camera_Front_Ortho")
    camd.type = "ORTHO"
    camd.ortho_scale = 2.52
    camo = bpy.data.objects.new("Camera_Front_Ortho", camd)
    sc.collection.objects.link(camo)
    camo.location = (lb.MARK_CENTER_X, -8.0, 0.0)
    camo.rotation_euler = (math.radians(90), 0.0, 0.0)
    lb.link_to(camo, cols["camera"])
    root = cols["root"]
    root["chosen_sweep_deg"] = 150.0
    root["leaf_count"] = cfg["n_leaves"]
    root["cover_finish"] = finish
    root["pivot_x"] = cfg["pivot_x"]
    root["note"] = "Front view = -Y. D cover radius 1.06, 150 deg fan, 11 leaves. 1 BU = 11 cm."
    sc.render.filepath = "//renders/hero-%s-light-2048.png" % finish
    try:
        bpy.ops.file.pack_all()
    except Exception as e:
        print("[export] pack_all warn:", e)
    blend_path = os.path.join(ROOT, "lamp.blend" if finish == "walnut" else "lamp-%s.blend" % finish)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print("[export] saved", blend_path, flush=True)

    # select just the lamp geometry
    bpy.ops.object.select_all(action="DESELECT")
    n = 0
    for cname in LAMP_COLLS:
        col = bpy.data.collections.get(cname)
        if col:
            for o in col.objects:
                o.select_set(True)
                n += 1
    bpy.context.view_layer.objects.active = bpy.data.objects.get("Cover_D_Walnut") or bpy.data.objects.get("Cover_D_Ink")
    glb_path = os.path.join(ROOT, "lamp.glb" if finish == "walnut" else "lamp-%s.glb" % finish)
    kwargs = dict(
        filepath=glb_path, export_format="GLB", use_selection=True, export_apply=True,
        export_yup=True, export_materials="EXPORT", export_image_format="AUTO",
        export_cameras=False, export_lights=False, export_extras=False,
        export_animations=False, export_texcoords=True, export_normals=True,
    )
    try:
        bpy.ops.export_scene.gltf(**kwargs)
    except TypeError as e:
        print("[export] gltf arg fallback:", e)
        for k in ("export_image_format", "export_extras", "export_texcoords", "export_normals", "export_animations"):
            kwargs.pop(k, None)
        bpy.ops.export_scene.gltf(**kwargs)
    print("[export] exported", glb_path, "objects:", n, "size:", round(os.path.getsize(glb_path) / 1e6, 2), "MB", flush=True)


argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["walnut"]
export(argv[0])
