# Builds the browser version of the game (for phones, through GitHub Pages).
#   python tools/web_build.py <godot console exe> <out dir> [<stage dir>]
#
# A browser build has to be small (GitHub refuses a file over 100 MB, and a phone has to download and hold it all), so
# this stages a slimmed copy of the project and exports that:
#   - only the world textures the game loads (World.tex_used: 36 of 96), only the lance and board each armour set
#     carries, only the three music tracks it plays; no tools, no raw animation sources
#   - textures made smaller and stored as lossy WebP, which every browser and GPU can use (a GPU format would need
#     one copy for phones and another for desktops): world colour 1024, world detail 512, armour, gear and kobolds
#     512 (the armour is sixteen parts, each with its own texture)
#   - single-threaded, because GitHub Pages does not send the headers a threaded build needs
# The game itself picks the cheaper world (Game.lite: see "The phone and browser tier" in the README) and, on a phone,
# the touch layout and larger interface. Add ?perf to the page's address for a line of running costs.
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
godot = sys.argv[1]
out = os.path.abspath(sys.argv[2])
stage = os.path.abspath(sys.argv[3]) if len(sys.argv) > 3 else os.path.join(ROOT, "build", "web_stage")

TEX_USED = """bark_2_c bark_2_d dirt_1_c dirt_1_d dirt_2_c dirt_2_d granite_1_c granite_1_d grass_1_c grass_1_d grass_3_c
leaves_2_c leaves_2_d leaves_3_c leaves_3_d leaves_4_c leaves_4_d limestone_1_c limestone_1_d moss_1_c moss_1_d
pine_2_c pine_2_d pine_bark_2_c pine_bark_2_d pinefloor_1_c pinefloor_1_d road_stones_c road_stones_d rubble_c
rubble_d stone_c stone_d wood_c wood_d fern_c""".split()
GEAR_USED = ["silver_lance", "blood_lance", "shadow_lance", "black_dragon_lance",
             "tower_lancer", "tower_dragon", "tower_iron", "tower_white_griffin"]
MUSIC_USED = ["action_2", "ambient_3", "title_frozen_hearts"]


def keep(rel):
    """whether a project file (path from the project root, forward slashes) goes into the browser build"""
    top = rel.split("/")[0]
    if top in (".godot", ".claude", "build", "tools") or rel in ("README.md", ".gitignore"):
        return False
    if rel.startswith(("assets/anims/mixamo/", "assets/anims/mixamo2/", "assets/anims/custom/")):
        return False
    name = os.path.basename(rel)
    if rel.startswith("assets/tex/"):
        return name.split(".")[0] in TEX_USED
    if rel.startswith("assets/gear/"):
        return any(name.startswith(g) for g in GEAR_USED)
    if rel.startswith("assets/audio/music/"):
        return name.split(".")[0] in MUSIC_USED
    return True


def limit_for(rel):
    """the longest side a texture may have in the browser build (0: leave it)"""
    name = os.path.basename(rel)
    if rel.startswith("assets/tex/"):
        return 1024 if "_c." in name else 512
    if rel.startswith(("assets/hero/", "assets/kobold/")):
        return 512
    if rel.startswith("assets/gear/"):
        return 1024 if "basecolor" in name else 512
    return 0


if os.path.isdir(stage):
    shutil.rmtree(stage)
n = 0
for base, dirs, files in os.walk(ROOT):
    dirs[:] = [d for d in dirs if d not in (".godot", ".claude", "build", ".git")]
    for f in files:
        rel = os.path.relpath(os.path.join(base, f), ROOT).replace("\\", "/")
        if not keep(rel):
            continue
        dst = os.path.join(stage, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(os.path.join(base, f), dst)
        n += 1
        if f.endswith(".import") and re.search(r"\.(jpg|png|webp)\.import$", f):
            lim = limit_for(rel)
            if lim:
                s = open(dst, encoding="utf-8").read()
                s = re.sub(r"compress/mode=\d", "compress/mode=1", s)
                s = re.sub(r"compress/lossy_quality=[\d.]+", "compress/lossy_quality=0.8", s)
                s = re.sub(r"process/size_limit=\d+", "process/size_limit=%d" % lim, s)
                open(dst, "w", encoding="utf-8").write(s)
print("staged", n, "files in", stage)

subprocess.run([godot, "--headless", "--path", stage, "--import"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
subprocess.run([godot, "--headless", "--path", stage, "--import"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
os.makedirs(out, exist_ok=True)
r = subprocess.run([godot, "--headless", "--path", stage, "--export-release", "Web", os.path.join(out, "index.html")],
                   capture_output=True, text=True)
for line in (r.stdout + r.stderr).splitlines():
    if "ERROR" in line or "rror:" in line:
        print(line)
for f in sorted(os.listdir(out)):
    print("%10.1f MB  %s" % (os.path.getsize(os.path.join(out, f)) / 1e6, f))
