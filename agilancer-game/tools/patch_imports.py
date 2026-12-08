# Writes the humanoid retarget settings (BoneMap) into the .import files of the hero GLBs and Mixamo/custom animations,
# and sets 3D texture import options (VRAM compression, mipmaps, normal maps for *_d).
import os, re, glob, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAP = {
 "Hips":"Hips","Spine":"Spine","Chest":"Spine1","UpperChest":"Spine2","Neck":"Neck","Head":"Head",
}
for s in ("Left","Right"):
    MAP.update({f"{s}Shoulder":f"{s}Shoulder", f"{s}UpperArm":f"{s}Arm", f"{s}LowerArm":f"{s}ForeArm", f"{s}Hand":f"{s}Hand",
        f"{s}UpperLeg":f"{s}UpLeg", f"{s}LowerLeg":f"{s}Leg", f"{s}Foot":f"{s}Foot", f"{s}Toes":f"{s}ToeBase",
        f"{s}ThumbMetacarpal":f"{s}HandThumb1", f"{s}ThumbProximal":f"{s}HandThumb2", f"{s}ThumbDistal":f"{s}HandThumb3"})
    for fp, mx in (("Index","Index"),("Middle","Middle"),("Ring","Ring"),("Little","Pinky")):
        MAP[f"{s}{fp}Proximal"] = f"{s}Hand{mx}1"; MAP[f"{s}{fp}Intermediate"] = f"{s}Hand{mx}2"; MAP[f"{s}{fp}Distal"] = f"{s}Hand{mx}3"

def bonemap_tres():
    lines = ['[gd_resource type="BoneMap" load_steps=2 format=3]', '', '[sub_resource type="SkeletonProfileHumanoid" id="1"]', '', '[resource]', 'profile = SubResource("1")']
    for k, v in MAP.items():
        lines.append(f'bone_map/{k} = &"mixamorig_{v}"')
    return "\n".join(lines) + "\n"

open(os.path.join(ROOT, "assets/anims/mixamo_bone_map.tres"), "w").write(bonemap_tres())

def set_sub(path, skel_path, extra_params=None):
    t = open(path, encoding="utf-8").read()
    sub = ('_subresources={\n"nodes": {\n"PATH:%s": {\n"retarget/bone_map": Resource("res://assets/anims/mixamo_bone_map.tres"),\n'
           '"retarget/bone_renamer/rename_bones": true,\n"retarget/bone_renamer/unique_node/make_unique": true,\n'
           '"retarget/bone_renamer/unique_node/skeleton_name": "GeneralSkeleton"\n}\n}\n}' % skel_path)
    t = re.sub(r'_subresources=\{.*?\n(?=\w)', sub + "\n", t, flags=re.S) if "_subresources={}" not in t else t.replace("_subresources={}", sub)
    for k, v in (extra_params or {}).items():
        t = re.sub(r'^%s=.*$' % re.escape(k), '%s=%s' % (k, v), t, flags=re.M)
    open(path, "w", encoding="utf-8").write(t)

for f in glob.glob(os.path.join(ROOT, "assets/hero/lancer_*.glb.import")):
    set_sub(f, "Node/node_0/Armature/Skeleton3D", {"animation/import": "false"})
for f in glob.glob(os.path.join(ROOT, "assets/anims/mixamo/*.fbx.import")) + glob.glob(os.path.join(ROOT, "assets/anims/mixamo2/*.fbx.import")):
    set_sub(f, "Skeleton3D", {"animation/trimming": "false"})
for f in glob.glob(os.path.join(ROOT, "assets/anims/custom/*.glb.import")):
    set_sub(f, sys.argv[1] if len(sys.argv) > 1 else "Armature/Skeleton3D")

# textures used on 3D surfaces: VRAM compressed with mipmaps; *_d are normal maps
for f in glob.glob(os.path.join(ROOT, "assets/tex/*.webp.import")):
    t = open(f, encoding="utf-8").read()
    t = re.sub(r'^compress/mode=.*$', 'compress/mode=2', t, flags=re.M)
    t = re.sub(r'^mipmaps/generate=.*$', 'mipmaps/generate=true', t, flags=re.M)
    t = re.sub(r'^detect_3d/compress_to=.*$', 'detect_3d/compress_to=0', t, flags=re.M)
    if f.endswith("_d.webp.import"):
        t = re.sub(r'^compress/normal_map=.*$', 'compress/normal_map=1', t, flags=re.M)
    open(f, "w", encoding="utf-8").write(t)
print("patched")
