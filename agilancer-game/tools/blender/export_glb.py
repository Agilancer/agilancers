# Background export: blender -b --factory-startup --python export_glb.py -- <lib.blend> <out.glb>
# Links every object from the library .blend into an empty scene and writes a GLB (Y up, no animation unless asked).
import bpy, sys
argv = sys.argv[sys.argv.index("--") + 1:]
lib, out = argv[0], argv[1]
anim = len(argv) > 2 and argv[2] == "anim"
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
with bpy.data.libraries.load(lib, link=False) as (src, dst):
    dst.objects = list(src.objects)
    if anim:
        dst.actions = list(src.actions)
sc = bpy.context.scene
for o in dst.objects:
    if o is not None:
        sc.collection.objects.link(o)
        o.select_set(True)
if anim:
    # the exporter takes an armature's actions from its NLA tracks: one track per action, each on its own slot
    sc.render.fps = 30          # the moves are keyed at 30 fps (a factory scene would time them at 24)
    sc.render.fps_base = 1.0
    rig = next(o for o in dst.objects if o is not None and o.type == 'ARMATURE')
    ad = rig.animation_data or rig.animation_data_create()
    ad.action = None
    for act in sorted(dst.actions, key=lambda a: a.name):
        tr = ad.nla_tracks.new()
        tr.name = act.name
        st = tr.strips.new(act.name, int(act.frame_range[0]), act)
        if hasattr(st, "action_slot") and len(act.slots):
            st.action_slot = act.slots[0]
        tr.mute = True
bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_format='GLB', export_yup=True, export_apply=True,
                          export_materials='PLACEHOLDER', export_normals=True, export_texcoords=True,
                          export_animations=anim, export_skins=anim)
print("EXPORTED", out, len(dst.objects))
