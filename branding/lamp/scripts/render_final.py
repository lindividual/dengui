"""Final render driver. Usage inside Blender:
    Blender -b --factory-startup --python scripts/render_final.py -- study
    Blender -b --factory-startup --python scripts/render_final.py -- final [front|hero|ink]
Outputs RGBA transparent plates into branding/lamp/work/final_*.png; the
light/dark backgrounds are composited from them by scripts/compose.py.
"""
import os, sys, time
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lamp_builder as lb

OUT = os.path.join(lb.ROOT, "work")
os.makedirs(OUT, exist_ok=True)


def transparentize(cols):
    for o in list(cols["backdrop"].objects):
        bpy.data.objects.remove(o, do_unlink=True)
    sc = bpy.context.scene
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"


def do_render(tag, res, samples):
    sc = bpy.context.scene
    p = os.path.join(OUT, tag + ".png")
    sc.render.filepath = p
    t = time.time()
    bpy.ops.render.render(write_still=True)
    print("[final] %s  %.1fs" % (tag, time.time() - t), flush=True)
    return p


def cfg_for(finish, **over):
    c = dict(lb.CFG)
    c["cover_finish"] = finish
    c["sweep_deg"] = 150.0
    c.update(over)
    return c


def study():
    angles = [110.0, 125.0, 140.0, 150.0, 155.0, 170.0]
    for ang in angles:
        c = cfg_for("ink", sweep_deg=ang)
        lb.build_lamp(c, mode="icon", res=(1200, 1200), samples=56, gpu=True, transparent=True)
        do_render("final_study_ink_%03d" % int(ang), 1200, 56)
    # recommended angle in walnut for comparison
    c = cfg_for("walnut")
    lb.build_lamp(c, mode="icon", res=(1200, 1200), samples=56, gpu=True, transparent=True)
    do_render("final_study_walnut_150", 1200, 56)


def final(which):
    R = 2048
    S = 96
    jobs = []
    if which in ("front", "all", "ink"):
        for finish in (["walnut", "ink"] if which in ("all", "ink") else ["walnut"]):
            # neutral transparent mark
            if which in ("all", "ink") or finish == "walnut":
                jobs.append(("front_%s_neutral" % finish, finish, "front", None))
            jobs.append(("front_%s_light" % finish, finish, "light", None))
            jobs.append(("front_%s_dark" % finish, finish, "dark", None))
    if which in ("hero", "all", "ink"):
        for finish in (["walnut", "ink"] if which in ("all", "ink") else ["walnut"]):
            jobs.append(("hero_%s_light" % finish, finish, "hero", "light"))
            jobs.append(("hero_%s_dark" % finish, finish, "hero", "dark"))
    for tag, finish, kind, backdrop in jobs:
        c = cfg_for(finish)
        if kind == "front":
            lb.build_lamp(c, mode="front", res=(R, R), samples=S, gpu=True, transparent=True)
        elif kind in ("light", "dark"):
            lb.build_lamp(c, mode=kind, res=(R, R), samples=S, gpu=True)
            transparentize(lb._build_base(c) and None or None) if False else None
            for o in list(bpy.data.collections.get("Backdrop").objects):
                bpy.data.objects.remove(o, do_unlink=True)
            sc = bpy.context.scene
            sc.render.film_transparent = True
            sc.render.image_settings.color_mode = "RGBA"
        elif kind == "hero":
            lb.build_hero(c, backdrop=backdrop, camera="hero_right", res=(R, R), samples=S, gpu=True)
            for o in list(bpy.data.collections.get("Backdrop").objects):
                bpy.data.objects.remove(o, do_unlink=True)
            sc = bpy.context.scene
            sc.render.film_transparent = True
            sc.render.image_settings.color_mode = "RGBA"
        do_render("final_" + tag, R, S)


argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["study"]
cmd = argv[0]
if cmd == "study":
    study()
elif cmd == "final":
    final(argv[1] if len(argv) > 1 else "all")
else:
    raise SystemExit("unknown command " + cmd)
