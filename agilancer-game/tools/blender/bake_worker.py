# Background bake: blender -b --factory-startup --python bake_worker.py -- <clip,clip,...> <out.blend>
#                  blender -b --factory-startup --python bake_worker.py -- --merge <a.blend,b.blend,...>
# Builds the Lancer's work scene from the armour .glb (rig, controls, gear), bakes the named moves with every frame
# cleared (make_clear), and writes their actions to out.blend. --merge loads the actions from several such files and
# writes the game's animation library (save_lib). Lets the clips bake side by side, with no timeout.
import sys
import time
import bpy

argv = sys.argv[sys.argv.index("--") + 1:]
bpy.context.scene.name = "AG_Lancer"
G = {"__name__": "aganims"}
exec(open(r"F:/AGILANCER GAME CLAUDE/tools/blender/lancer_anims.py", encoding="utf-8").read(), G)
G["build_rig"]()
G["gear"]()
if argv[0] == "--merge":
    # later files win: a clip baked again replaces the earlier take
    for path in argv[1].split(","):
        with bpy.data.libraries.load(path, link=False) as (src, dst):
            names = [n for n in src.actions if n.startswith("l_")]
            for n in names:
                old = bpy.data.actions.get(n)
                if old is not None:
                    bpy.data.actions.remove(old)
            dst.actions = names
        print("loaded", path, [a.name for a in dst.actions if a])
    G["save_lib"]()
else:
    names = argv[0].split(",")
    out = argv[1]
    acts = set()
    for n in names:
        t = time.time()
        acts.add(G["make_clear"](n))
        bad = []
        keys, loop = G["MOVES"][n]()
        for fr in range(keys[0][0], keys[-1][0] + 1):
            G["preview"](n, fr)
            c = G["fist_check"]() if G["free"](n) else G["clip_check"]()
            if c:
                bad.append((fr, c))
        print("BAKED", n, "%.0fs" % (time.time() - t), "unclear frames:", len(bad), bad[:6], flush=True)
    bpy.data.libraries.write(out, acts, fake_user=True)
    print("WROTE", out, sorted(a.name for a in acts))
