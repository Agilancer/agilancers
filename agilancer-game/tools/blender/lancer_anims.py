# Agilancer: the Lancer's own moves, authored in Blender (Blender MCP, live) on the hero's real skeleton, in his armour,
# with his lance and shield in his hands as the game mounts them:
#     G = {"__name__": "aganims"}; exec(open(r"F:/AGILANCER GAME CLAUDE/tools/blender/lancer_anims.py", encoding="utf-8").read(), G)
#     G["build_rig"](); G["make"]("l_walk_loop"); G["clips"]("l_walk_loop"); ... G["save_lib"]()
# then export in the background (tools/blender/export_glb.py <lib> assets/anims/custom/lancer_moves.glb anim).
#
# The rig is the armour's own skeleton (lancer_1.glb, the Tripo rig; all four sets share its proportions). Its rest is
# a T-pose; the base pose closes the fists. Poses are not keyed by hand: each move is a list of key poses written in the
# character's frame (r = his right, f = forward, u = up; he faces Blender -Y) in GAME metres (he stands 1.95 m), through
# a few controls: the hips (place and turn), three spine bends, neck, head, collars, the lance (grip point, direction,
# knuckles) and the shield (the board's centre, its up, the way its painted face looks), and the two ankles. The
# controls drive IK arms and legs; every frame is evaluated, read back as plain bone rotations and written into an
# action (the game gets FK keys and no constraints). clips() measures each frame for gear through armour.
import bpy
import math
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree

PROJ = r"F:/AGILANCER GAME CLAUDE"
SRC = PROJ + "/assets/hero/lancer_1.glb"
SCENE = "AG_Lancer"
RIG = "Lancer_Armor"
FPS = 30
GAME_H = 1.95
# the gear as the game mounts it (scripts/hero_body.gd, _fit_gear): kept in step by hand
LANCE = PROJ + "/assets/gear/lances/silver_lance.glb"
SHIELD = PROJ + "/assets/gear/shields/tower_lancer.glb"
LANCE_GRIP = 0.95                            # metres from the butt to the fist
SHIELD_SCALE = Vector((1.4, 1.15, 1.15))
# The board is held as a tower shield is: by one horizontal handle across the middle of its back, in the fist, the
# arm hanging nearly straight (the Roman scutum's grip). In the fist's frame (x: knuckles, y: shaft toward the thumb,
# z: x cross y) the handle runs along the shaft, and the knuckles point 45 deg down and forward of the board's face,
# which is where a hanging arm and a raised one both leave the wrist near straight. SHIELD_M's columns are the
# board's own axes (x across, y up, z out of its back) in that frame.
_Q = 0.70710678
SHIELD_M = Matrix(((0.0, -_Q, -_Q), (1.0, 0.0, 0.0), (0.0, -_Q, _Q)))
# where the board model's origin sits from the fist, metres, in the board's axes (across, up, toward its painted
# face): the fist is 4 cm above the board's middle, close behind its back
SHIELD_AT = (0.0, 0.026, 0.10)
SHIELD_REACH = 0.56                          # metres from the shoulder the fist can be (the arm all but straight)

GS = None


def gs():
    """game metres -> rig units"""
    global GS
    if GS is None:
        a = bpy.data.objects.get(RIG)
        GS = a["gs"] if a is not None and "gs" in a else 1.0
    return GS


def V(r, f, u):
    """The character's frame (right, forward, up), game metres, to Blender world (he faces -Y, his right is -X)."""
    return Vector((-r, -f, u)) * gs()


def D(r, f, u):
    """A direction in the character's frame."""
    return Vector((-r, -f, u)).normalized()


def rot(pitch=0.0, yaw=0.0, roll=0.0):
    """A turn in the character's frame, degrees: pitch leans forward, yaw turns to his left, roll leans to his right."""
    return (Matrix.Rotation(math.radians(yaw), 3, 'Z') @ Matrix.Rotation(math.radians(pitch), 3, 'X')
            @ Matrix.Rotation(math.radians(-roll), 3, 'Y'))


def to_game(p):
    """Blender world point -> (r, f, u) game metres"""
    q = p / gs()
    return Vector((-q.x, -q.y, q.z))


def scene():
    sc = bpy.data.scenes.get(SCENE)
    if sc is None:
        sc = bpy.data.scenes.new(SCENE)
    try:
        bpy.context.window.scene = sc
    except Exception:
        pass
    sc.render.fps = FPS
    return sc


def arm():
    return bpy.data.objects[RIG]


def pb(n):
    return arm().pose.bones["mixamorig:" + n]


def bw(n):
    return arm().matrix_world @ pb(n).matrix


def wpos(n):
    return bw(n).to_translation()


def wrot(n):
    return bw(n).to_3x3().normalized()


def upd():
    bpy.context.view_layer.update()


# ---- the rig -------------------------------------------------------------------------------------------------------

def _empty(name, size, disp):
    sc = scene()
    e = bpy.data.objects.get(name)
    if e is None:
        e = bpy.data.objects.new(name, None)
        sc.collection.objects.link(e)
    e.parent = None
    e.empty_display_type = disp
    e.empty_display_size = size
    e.rotation_mode = 'QUATERNION'
    return e


def _set(e, m):
    loc, q, _ = m.decompose()
    e.location = loc
    e.rotation_quaternion = q


FINGERS = ["Index", "Middle", "Ring", "Pinky"]


def _fists():
    """closes both hands round a shaft: each finger joint bends toward the palm (the T-pose palms face down), the thumb
    wraps over"""
    a = arm()
    for s in ["Left", "Right"]:
        palm = Vector((0, 0, -1))
        for f in FINGERS:
            for k, ang in [(1, 72), (2, 85), (3, 55)]:
                n = "%sHand%s%d" % (s, f, k)
                if "mixamorig:" + n not in a.pose.bones:
                    continue
                d = (wrot(n) @ Vector((0, 1, 0))).normalized()
                ax = d.cross(palm).normalized()
                _turn(n, Matrix.Rotation(math.radians(ang), 3, ax))
        for k, ang in [(1, 25), (2, 30), (3, 30)]:
            n = "%sHandThumb%d" % (s, k)
            if "mixamorig:" + n not in a.pose.bones:
                continue
            d = (wrot(n) @ Vector((0, 1, 0))).normalized()
            ax = d.cross(palm).normalized()
            _turn(n, Matrix.Rotation(math.radians(ang), 3, ax))


def build_rig():
    sc = scene()
    a = bpy.data.objects.get(RIG)
    if a is None:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=SRC)
        new = [o for o in bpy.data.objects if o not in before]
        a = [o for o in new if o.type == 'ARMATURE'][0]
        mw = a.matrix_world.copy()
        a.parent = None
        a.matrix_world = mw
        for o in new:
            if o.type == 'EMPTY':
                bpy.data.objects.remove(o, do_unlink=True)
            elif o.type == 'MESH' and not o.vertex_groups:
                bpy.data.objects.remove(o, do_unlink=True)
        a.name = RIG
        for o in a.children:
            o.name = "AR_" + o.name.split(".")[0]
    if a.animation_data is None:
        a.animation_data_create()
    a.animation_data.action = None
    upd()
    # game scale: the game stretches the model so its top is GAME_H
    top = max((o.matrix_world @ v.co).z for o in a.children if o.type == 'MESH' for v in o.data.vertices)
    a["gs"] = top / GAME_H
    global GS
    GS = a["gs"]
    for p in a.pose.bones:
        p.rotation_mode = 'QUATERNION'
        p.rotation_quaternion = (1, 0, 0, 0)
        p.location = (0, 0, 0)
        p.scale = (1, 1, 1)
        for c in list(p.constraints):
            p.constraints.remove(c)
    upd()
    _fists()
    a["base"] = {p.name: list(p.location) + list(p.rotation_quaternion) for p in a.pose.bones}
    reset()
    upd()
    # the fists (as the game measures them, at rest: shaft little->index knuckle, knuckles from the wrist; hand space)
    F = {}
    for s in ["Right", "Left"]:
        R = wrot(s + "Hand")
        o = wpos(s + "Hand")
        p = lambda f: R.inverted() @ (wpos(s + "Hand" + f + "1") - o)
        idx, mid, rng, lit = p("Index"), p("Middle"), p("Ring"), p("Pinky")
        sh = (idx - lit).normalized()
        kn = ((idx + mid + rng + lit) * 0.25).normalized()
        kn = (kn - sh * kn.dot(sh)).normalized()
        palm = sh.cross(kn).normalized()
        th = R.inverted() @ (wpos(s + "HandThumb2") - o) if "mixamorig:%sHandThumb2" % s in a.pose.bones else kn
        if palm.dot(th) < 0:
            palm = -palm
        ce = (idx + mid + rng + lit) * 0.25 * 0.75 + palm * (0.018 * gs())
        F[s] = [list(sh), list(kn), list(ce)]
    a["fist"] = F
    # controls
    B = {n: wpos(n) for n in ["RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm", "LeftHand",
                              "RightUpLeg", "RightLeg", "RightFoot", "LeftUpLeg", "LeftLeg", "LeftFoot", "Hips"]}
    T = {"T_HIP": (bw("Hips"), 0.12, 'CUBE'), "T_RH": (bw("RightHand"), 0.05, 'ARROWS'),
         "T_LH": (bw("LeftHand"), 0.05, 'ARROWS'), "T_RF": (bw("RightFoot"), 0.05, 'ARROWS'),
         "T_LF": (bw("LeftFoot"), 0.05, 'ARROWS')}
    for n, (m, s, d) in T.items():
        _set(_empty(n, s, d), m)
    # poles: elbows back, out and down; knees ahead (game metres from the joint)
    poles = {"P_RE": (B["RightForeArm"], V(0.35, -0.55, -0.35)), "P_LE": (B["LeftForeArm"], V(-0.35, -0.55, -0.35)),
             "P_RK": (B["RightLeg"], V(0.05, 0.7, 0.0)), "P_LK": (B["LeftLeg"], V(-0.05, 0.7, 0.0))}
    for n, (j, off) in poles.items():
        _set(_empty(n, 0.03, 'SPHERE'), Matrix.Translation(j + off))
    a["pole_base"] = {n: list(bpy.data.objects[n].location - B["Hips"]) for n in poles}
    a["hip_base"] = list(B["Hips"])
    a["hip_rot"] = [list(r) for r in wrot("Hips")]
    a["foot_rot"] = {s: [list(r) for r in wrot(s + "Foot")] for s in ["Right", "Left"]}
    a["foot_pos"] = {s: list(wpos(s + "Foot")) for s in ["Right", "Left"]}
    O = bpy.data.objects

    def con(bone, kind, target, **kw):
        c = pb(bone).constraints.new(kind)
        c.target = target
        for k, v in kw.items():
            setattr(c, k, v)
        return c
    con("Hips", 'COPY_LOCATION', O["T_HIP"])
    con("Hips", 'COPY_ROTATION', O["T_HIP"])
    for s, e, k in [("Right", "P_RE", "P_RK"), ("Left", "P_LE", "P_LK")]:
        con(s + "ForeArm", 'IK', O["T_" + s[0] + "H"], chain_count=2, pole_target=O[e])
        con(s + "Hand", 'COPY_ROTATION', O["T_" + s[0] + "H"])
        con(s + "Leg", 'IK', O["T_" + s[0] + "F"], chain_count=2, pole_target=O[k])
        con(s + "Foot", 'COPY_ROTATION', O["T_" + s[0] + "F"])
    # the pole angle that bends each elbow and knee toward its pole: fit on a bent test pose
    hip = B["Hips"]
    test = {"T_RH": hip + V(0.25, 0.35, 0.25), "T_LH": hip + V(-0.25, 0.35, 0.25),
            "T_RF": B["RightFoot"] + V(0, 0.05, 0.35), "T_LF": B["LeftFoot"] + V(0, 0.05, 0.35)}
    keep = {n: O[n].location.copy() for n in test}
    for n, p in test.items():
        O[n].location = p
    upd()
    fit = []
    for bone, joint, pole in [("RightForeArm", "RightForeArm", "P_RE"), ("LeftForeArm", "LeftForeArm", "P_LE"),
                              ("RightLeg", "RightLeg", "P_RK"), ("LeftLeg", "LeftLeg", "P_LK")]:
        c = pb(bone).constraints[0]
        best = None
        for ang in range(-180, 180, 3):
            c.pole_angle = math.radians(ang)
            upd()
            err = (wpos(joint) - O[pole].location).length
            if best is None or err < best[0]:
                best = (err, ang)
        c.pole_angle = math.radians(best[1])
        fit.append(best[1])
    for n, p in keep.items():
        O[n].location = p
    upd()
    gear()
    print("rig ready; game scale %.4f; pole fit %s" % (gs(), fit))


def _mute(v):
    for p in arm().pose.bones:
        for c in p.constraints:
            c.mute = v


def reset():
    a = arm()
    base = a["base"]
    for p in a.pose.bones:
        b = base[p.name]
        p.location = Vector(b[:3])
        p.rotation_quaternion = Quaternion(b[3:])
        p.scale = (1, 1, 1)


# ---- the gear (for looking and measuring; the game mounts its own) ---------------------------------------------------

def _grip_world(side):
    """the game's fist frame (x = knuckles, y = shaft, z = x cross y) in world, from the fist recorded at build"""
    sh, kn, ce = [Vector(v) for v in arm()["fist"][side]]
    R = wrot(side + "Hand")
    o = wpos(side + "Hand")
    x = (R @ kn).normalized()
    y = (R @ sh).normalized()
    z = x.cross(y).normalized()
    M = Matrix((x, y, z)).transposed().to_4x4()
    M.translation = o + R @ ce
    return M


def _import_gear(path, name):
    o = bpy.data.objects.get(name)
    if o is not None:
        return o
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [x for x in bpy.data.objects if x not in before]
    meshes = [x for x in new if x.type == 'MESH']
    for x in new:
        if x.type != 'MESH':
            for c in x.children:
                mw = c.matrix_world.copy()
                c.parent = None
                c.matrix_world = mw
            bpy.data.objects.remove(x, do_unlink=True)
    if len(meshes) > 1:
        bpy.ops.object.select_all(action='DESELECT')
        for m in meshes:
            m.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.object.join()
    o = meshes[0]
    o.name = name
    o.matrix_world = Matrix.Identity(4)
    return o


def gear():
    """the lance and the tower shield in his fists, placed as the game places them, riding the hand bones"""
    a = arm()
    reset()
    _mute(True)
    upd()
    g = gs()
    lance = _import_gear(LANCE, "AG_Lance")
    shield = _import_gear(SHIELD, "AG_Shield")
    # the game works in the models' glTF space (Y up, the board's painted face -Z); Blender's meshes are Z up
    Cinv = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
    vs = [v.co for v in shield.data.vertices]
    c = Vector([(min(v[i] for v in vs) + max(v[i] for v in vs)) * 0.5 for i in range(3)])
    a["shield_centre"] = [c.x, c.z, -c.y]
    a["shield_size"] = [max(v[i] for v in vs) - min(v[i] for v in vs) for i in (0, 2, 1)]
    for o, side in [(lance, "Right"), (shield, "Left")]:
        G = _grip_world(side)
        if o is lance:
            W = G @ Matrix.Translation(Vector((0, -LANCE_GRIP * g, 0))) @ Matrix.Diagonal((g, g, g, 1))
        else:
            x, y, z = G.col[0].xyz, G.col[1].xyz, G.col[2].xyz
            B = Matrix((x, y, z)).transposed()
            off = (B @ SHIELD_M @ Vector((SHIELD_AT[0], SHIELD_AT[1], -SHIELD_AT[2]))) * g
            B = B @ SHIELD_M @ Matrix.Diagonal(SHIELD_SCALE)
            W = B.to_4x4() @ Matrix.Diagonal((g, g, g, 1))
            W.translation = G.translation + off
        o.parent = a
        o.parent_type = 'BONE'
        o.parent_bone = "mixamorig:" + side + "Hand"
        upd()
        o.matrix_world = W @ Cinv
    _mute(False)
    upd()


def Euler_to_mat(e):
    from mathutils import Euler
    return Euler([math.radians(v) for v in e], 'XYZ').to_matrix()


# ---- posing --------------------------------------------------------------------------------------------------------

def _hand_rot(side, shaft_w, knuck_w):
    """The hand's world rotation that lays the fist's shaft along shaft_w with the knuckles toward knuck_w."""
    sh_l, kn_l, _ = [Vector(v) for v in arm()["fist"][side]]
    s = shaft_w.normalized()
    k = (knuck_w - s * knuck_w.dot(s)).normalized()
    Ft = Matrix((k, s, k.cross(s))).transposed()
    Fl = Matrix((kn_l, sh_l, kn_l.cross(sh_l))).transposed()
    return Ft @ Fl.inverted()


def _turn(bone, Dm):
    """Adds a world-space turn to a bone (about its head)."""
    p = pb(bone)
    M = wrot(bone)
    local = (M.inverted() @ Dm @ M).to_quaternion()
    p.rotation_quaternion = p.rotation_quaternion @ local
    upd()


def shield_fist(c, up, face):
    """the fist point and frame that put the board's centre at c, its up along `up`, its painted face toward `face`"""
    up = up.normalized()
    face = (face - up * face.dot(up)).normalized()
    # board frame: x across, y up, z = -painted; the fist's frame is that turned back through the mount
    R0 = SHIELD_M
    # the grip frame G gives the board G @ R0; we want the board's y = up and its z = -face
    by = up
    bz = -face
    bx = by.cross(bz).normalized()
    Bm = Matrix((bx, by, bz)).transposed()
    Gm = Bm @ R0.inverted()
    x, y, z = Gm.col[0], Gm.col[1], Gm.col[2]
    g = gs()
    # the board's centre in the mount: SHIELD_OFF plus the model's own centre
    cen = arm().get("shield_centre", [0, 0, 0])
    cen = Bm @ Matrix.Diagonal(SHIELD_SCALE) @ Vector(cen) * g
    off = (Bm @ Vector((SHIELD_AT[0], SHIELD_AT[1], -SHIELD_AT[2]))) * g
    grip = c - off - cen
    return grip, y, x


def _face_axes():
    """the face's forward and left in the head bone's own space (from the rest pose)"""
    a = arm()
    b = a.data.bones["mixamorig:Head"]
    inv = (a.matrix_world.to_3x3() @ b.matrix_local.to_3x3()).normalized().inverted()
    return (inv @ Vector((0, -1, 0))).normalized(), (inv @ Vector((1, 0, 0))).normalized()


def apply(P):
    a = arm()
    O = bpy.data.objects
    reset()
    upd()
    hip = P["hip"]
    HR = rot(*P.get("hr", (0, 0, 0)))
    m = Matrix.Translation(hip) @ (HR @ Matrix(a["hip_rot"])).to_4x4()
    _set(O["T_HIP"], m)
    # poles ride the hips (turned with them), nudged by the pose; a knee tracks over its foot's toes (mostly the foot's
    # turn, a little the hips')
    hy = P.get("hr", (0, 0, 0))[1]
    for n, fy in [("P_RE", None), ("P_LE", None), ("P_RK", "rfy"), ("P_LK", "lfy")]:
        off = Vector(a["pole_base"][n])
        yaw = hy if fy is None else 0.7 * P.get(fy, 0.0) + 0.3 * hy
        O[n].location = hip + Matrix.Rotation(math.radians(yaw), 3, 'Z') @ off + P.get(n, Vector())
    # feet
    for s, k in [("Right", "r"), ("Left", "l")]:
        R = rot(P.get(k + "fp", 0.0), P.get(k + "fy", 0.0), P.get(k + "fr", 0.0)) @ Matrix(a["foot_rot"][s])
        _set(O["T_" + s[0] + "F"], Matrix.Translation(P[k + "f"]) @ R.to_4x4())
    upd()
    # toes: bent up against the foot's pitch so they stay on the floor as the heel rises
    for s_, k in [("Right", "r"), ("Left", "l")]:
        tb = P.get(k + "tb", 0.0)
        if tb:
            Rz = Matrix.Rotation(math.radians(P.get(k + "fy", 0.0)), 3, 'Z')
            _turn(s_ + "ToeBase", Rz @ Matrix.Rotation(math.radians(-tb), 3, 'X') @ Rz.inverted())
    # spine, neck, head, collars: world-space turns
    for bone, key in [("Spine", "s0"), ("Spine1", "s1"), ("Spine2", "s2"), ("Neck", "nk"), ("Head", "hd"),
                      ("RightShoulder", "rc"), ("LeftShoulder", "lc")]:
        if key in P:
            _turn(bone, rot(*P[key]))
    if P.get("look", True):
        # eyes on the aim. The head bone's own axes are not the face's: the face's forward and left are measured in
        # the head's space from the rest pose (where he faces -Y with his left +X)
        FL, LL = _face_axes()
        want = P.get("look_dir", D(0, 1, 0)).normalized()
        f = wrot("Head") @ FL
        fh = Vector((f.x, f.y, 0)).normalized()
        wh = Vector((want.x, want.y, 0)).normalized()
        ang = math.atan2(fh.x * wh.y - fh.y * wh.x, fh.dot(wh)) * P.get("look_w", 1.0)
        _turn("Neck", Matrix.Rotation(ang * 0.4, 3, 'Z'))
        _turn("Head", Matrix.Rotation(ang * 0.6, 3, 'Z'))
        f = wrot("Head") @ FL
        side = Vector((0, 0, 1)).cross(f).normalized()
        pitch = math.atan2(f.z, Vector((f.x, f.y, 0)).length) - math.atan2(want.z, Vector((want.x, want.y, 0)).length)
        pitch *= P.get("look_w", 1.0)
        _turn("Neck", Matrix.Rotation(pitch * 0.35, 3, side))
        _turn("Head", Matrix.Rotation(pitch * 0.55, 3, side))
        # level the helmet: whatever list the trunk's lean and twist left on it, taken back out (neck 40%, head 60%)
        for bone, part in [("Neck", 0.4), ("Head", 1.0)]:
            R = wrot("Head")
            f = (R @ FL).normalized()
            sx = (R @ LL).normalized()
            level = Vector((0, 0, 1)).cross(f)
            if level.length < 1e-4:
                continue
            level.normalize()
            if level.dot(sx) < 0:
                level = -level
            ang = math.atan2(sx.cross(level).dot(f), sx.dot(level))
            _turn(bone, Matrix.Rotation(ang * part * P.get("level", 1.0), 3, f))
    # the lance: grip point, direction to the point, knuckles
    F = a["fist"]
    Rr = _hand_rot("Right", P["rd"], P["rk"])
    _set(O["T_RH"], Matrix.Translation(P["rg"] - Rr @ Vector(F["Right"][2])) @ Rr.to_4x4())
    # the shield: the board's centre, its up, where its painted face looks; or, with the gear stowed on his back, a
    # free left fist (lg: the grip point, ld: the way the fist's hole runs, lk: the knuckles), as rg/rd/rk the right
    if "lg" in P:
        grip, shaft, knuck = P["lg"], P["ld"], P["lk"]
    else:
        grip, shaft, knuck = shield_fist(P["sc"], P["su"], P["sf"])
        # the board goes where the arm can hold it: asked for further from the shoulder than the arm reaches, it
        # (and the fist with it) comes back along that line
        sh = wpos("LeftArm")
        d = grip - sh
        lim = SHIELD_REACH * gs()
        if d.length > lim:
            grip = sh + d.normalized() * lim
    Rl = _hand_rot("Left", shaft, knuck)
    _set(O["T_LH"], Matrix.Translation(grip - Rl @ Vector(F["Left"][2])) @ Rl.to_4x4())
    upd()


# ---- measuring -------------------------------------------------------------------------------------------------------

BODY = {"torso": ["AR_tripo_part_0", "AR_tripo_part_13", "AR_tripo_part_15"], "head": ["AR_tripo_part_7"],
        "pauldrons": ["AR_tripo_part_4", "AR_tripo_part_5"], "arms": ["AR_tripo_part_6", "AR_tripo_part_14"],
        "legs": ["AR_tripo_part_2", "AR_tripo_part_3", "AR_tripo_part_9", "AR_tripo_part_12", "AR_tripo_part_8",
                 "AR_tripo_part_10"]}


def _tree(o, dg):
    e = o.evaluated_get(dg)
    me = e.to_mesh()
    mw = o.matrix_world
    vs = [mw @ v.co for v in me.vertices]
    polys = [tuple(p.vertices) for p in me.polygons]
    cs = [sum((vs[i] for i in p), Vector()) / len(p) for p in polys]
    e.to_mesh_clear()
    return BVHTree.FromPolygons(vs, polys), cs


LANCE_GAP = 0.06       # game metres of air the shaft keeps from the board
GRIP_R = 0.15          # game metres round each grip where the gear may touch the gauntlet holding it


def clip_check(detail=False):
    """overlapping triangle pairs between the gear and the armour in the current pose (0 = clean); the gear's
    contact with the gauntlet holding it is not counted"""
    dg = bpy.context.evaluated_depsgraph_get()
    O = bpy.data.objects
    trees = {k: [_tree(O[n], dg) for n in v if n in O] for k, v in BODY.items()}
    fist = {"AG_Lance": _grip_world("Right").translation, "AG_Shield": _grip_world("Left").translation}
    r = GRIP_R * gs()
    out = {}
    where = {}
    gears = {n: _tree(O[n], dg) for n in ("AG_Shield", "AG_Lance")}
    for gname, gobj in [("shield", "AG_Shield"), ("lance", "AG_Lance")]:
        gt, gc = gears[gobj]
        for k, ts in trees.items():
            n = 0
            for t, tc in ts:
                for i, j in gt.overlap(t):
                    if k == "arms" and (gc[i] - fist[gobj]).length < r:
                        continue
                    n += 1
                    where.setdefault(gname + "/" + k, []).append(gc[i])
            if n:
                out[gname + "/" + k] = n
    n = len(gears["AG_Lance"][0].overlap(gears["AG_Shield"][0]))
    # and air between them: points down the shaft (past the fist) no nearer the board than LANCE_GAP
    L = O["AG_Lance"].matrix_world
    st = gears["AG_Shield"][0]
    lim = LANCE_GAP * gs()
    for i in range(40):
        t = 0.05 + 2.85 * i / 39.0
        q = L @ Vector((0, 0, t))
        if (q - fist["AG_Lance"]).length < r:
            continue
        hit = st.find_nearest(q, lim)
        if hit[0] is not None:
            n += 10
    if n:
        out["lance/shield"] = n
    if detail:
        for k, ps in where.items():
            m = sum(ps, Vector()) / len(ps)
            out[k + " @"] = [round(x, 2) for x in to_game(m)]
    return out


# ---- clearance -------------------------------------------------------------------------------------------------------
# The gear must never pass through the plate. resolve() nudges a pose's gear controls by the least it can: the lance
# turned (its point a little inward, so the butt swings out past the body) and pitched, the fist moved out and up;
# the board moved out and forward and turned. Costs weigh how much each nudge changes the look.

def _yaw(d, deg):
    return (Matrix.Rotation(math.radians(deg), 3, 'Z') @ d).normalized()


def _pitch(d, deg):
    ax = d.cross(Vector((0, 0, 1)))
    if ax.length < 1e-4:
        return d
    return (Matrix.Rotation(math.radians(deg), 3, ax.normalized()) @ d).normalized()


def _tries(axes):
    import itertools
    out = []
    for combo in itertools.product(*[a[0] for a in axes]):
        cost = sum(abs(v) / a[1] for v, a in zip(combo, axes))
        out.append((cost, combo))
    out.sort(key=lambda x: x[0])
    return [c for _, c in out]


# lance: yaw (deg, + = point to his left), pitch (deg, + = point down), fist out (m), fist up (m)
LANCE_TRY = _tries([([0, 6, 12, 18, 26, 34, -6], 6.0), ([0, -8, 8, -16, 16], 8.0), ([0, 0.04, 0.08, 0.12, 0.18], 0.04),
                    ([0, 0.05, -0.05, 0.1], 0.05)])
# board: out to his left (m), forward (m), up (m), face turn (deg)
SHIELD_TRY = _tries([([0, 0.05, 0.1, 0.15], 0.05), ([0, 0.05, 0.1, -0.05], 0.05), ([0, 0.05, -0.05], 0.05),
                     ([0, -10, 10, -20], 10.0)])


def nudge(P, ld=None, sd=None):
    Q = dict(P)
    if ld:
        dy, dp, dr, du = ld
        Q["rd"] = _pitch(_yaw(P["rd"], dy), dp)
        Q["rg"] = P["rg"] + V(dr, 0, du)
    if sd:
        dr, df, du, dy = sd
        Q["sc"] = P["sc"] + V(-dr, df, du)
        Q["sf"] = _yaw(P["sf"], dy)
    return Q


def _n(c, gear):
    return sum(v for k, v in c.items() if k.startswith(gear + "/")) + c.get("lance/shield", 0) * (gear == "lance")


def resolve(P, ld0=(0, 0, 0, 0), sd0=(0, 0, 0, 0), budget=200):
    """the least nudges (lance, board) that clear the pose; returns (lance nudge, board nudge, remaining clips)"""
    apply(nudge(P, ld0, sd0))
    c = clip_check()
    sd = sd0
    if _n(c, "shield"):
        best = None
        for t in SHIELD_TRY[:budget]:
            cand = tuple(a + b for a, b in zip(sd0, t))
            apply(nudge(P, ld0, cand))
            n = _n(clip_check(), "shield")
            if best is None or n < best[0]:
                best = (n, cand)
            if n == 0:
                break
        sd = best[1]
    apply(nudge(P, ld0, sd))
    c = clip_check()
    ld = ld0
    if _n(c, "lance"):
        best = None
        for t in LANCE_TRY[:budget]:
            cand = tuple(a + b for a, b in zip(ld0, t))
            apply(nudge(P, cand, sd))
            n = _n(clip_check(), "lance")
            if best is None or n < best[0]:
                best = (n, cand)
            if n == 0:
                break
        ld = best[1]
        if best[0]:
            # still through the arm: turn the fist round the shaft (the knuckles another way) and search again
            for rk in RK_TRY:
                Q = dict(P)
                Q["rk"] = D(*rk)
                for t in LANCE_TRY[:60]:
                    cand = tuple(a + b for a, b in zip(ld0, t))
                    apply(nudge(Q, cand, sd))
                    n = _n(clip_check(), "lance")
                    if n < best[0]:
                        best = (n, cand)
                        P["rk"] = Q["rk"]
                        ld = cand
                    if n == 0:
                        break
                if best[0] == 0:
                    break
    apply(nudge(P, ld, sd))
    return ld, sd, clip_check()


RK_TRY = [(1, 0, 0.3), (0.6, 0, -1), (1, 0.5, -0.3), (1, -0.5, -0.3), (0.3, 1, 0), (0, -1, -0.3)]


GEAR = ("rg", "rd", "rk", "sc", "sf")


def free(name):
    """a clip with the gear stowed on his back (l_u*): free fists, no gear to clear"""
    return name.startswith("l_u")


def fist_check():
    """for the free-fist clips: overlapping triangle pairs between the forearms/gauntlets (below the elbows' usual
    height, 1.12 game m; above it the armour's own skin meets the cuirass at the armpit) and the legs' and belt's
    plate"""
    dg = bpy.context.evaluated_depsgraph_get()
    O = bpy.data.objects
    arms = [_tree(O[n], dg) for n in BODY["arms"] if n in O]
    n = 0
    for k in ("legs", "torso"):
        for x in BODY[k]:
            if x not in O:
                continue
            t, _ = _tree(O[x], dg)
            for a, ac in arms:
                n += sum(1 for i, j in a.overlap(t) if to_game(ac[i])[2] < 1.12)
    return {"fists/plate": n} if n else {}


def _gear_diff(full, base):
    return {k: full[k] for k in GEAR if (full[k] - base[k]).length > 1e-6}


def clear_keys(keys):
    """resolves every key of an action in turn, on the pose sampled at its frame"""
    keys = [(f, dict(P), e) for f, P, e in keys]
    for i, (f, P, e) in enumerate(keys):
        base = sample_s(keys, f)
        work = dict(base)
        ld, sd, left = resolve(work)
        P.update(_gear_diff(nudge(work, ld, sd), base))
        if left:
            print("  key", f, "still", left)
    return keys


def make_clear(name, rounds=4):
    """bakes an action with every key cleared, then clears any frame between keys that still clips by adding a key
    there (as eased as its neighbours); loops get one nudge for the whole cycle"""
    edit()
    keys, loop = MOVES[name]()
    if free(name):
        # gear on his back: nothing in the hands to clear (the fists were placed clear of the tassets by measure)
        return bake(name, keys, loop)
    if loop:
        ld, sd = (0, 0, 0, 0), (0, 0, 0, 0)
        for r in range(rounds):
            worst = None
            for f, P, e in keys[:-1]:
                apply(nudge(P, ld, sd))
                c = clip_check()
                n = sum(c.values())
                if n and (worst is None or n > worst[0]):
                    worst = (n, P)
            if worst is None:
                break
            ld, sd, _ = resolve(worst[1], ld, sd)
        keys = [(f, nudge(P, ld, sd), e) for f, P, e in keys]
        print(name, "loop nudge", ld, sd)
        return bake(name, keys, loop)
    keys = clear_keys(keys)
    for r in range(rounds):
        bad = []
        f0, f1 = keys[0][0], keys[-1][0]
        for fr in range(f0, f1 + 1):
            P = sample_s(keys, fr)
            apply(P)
            if clip_check():
                bad.append((fr, P))
        if not bad:
            break
        # add the worst-spaced ones: every other bad frame (every one in the last round), keying only the gear (the
        # body is not touched)
        for fr, P in (bad if r == rounds - 1 else bad[::2]):
            work = dict(P)
            ld, sd, left = resolve(work)
            G = _gear_diff(nudge(work, ld, sd), P)
            if G:
                keys.append((fr, G, "lin"))
        keys.sort(key=lambda k: k[0])
        print(name, "round", r, "bad", len(bad))
    return bake(name, keys, loop)


# ---- moves ---------------------------------------------------------------------------------------------------------

def ease(kind, t):
    t = max(0.0, min(1.0, t))
    if kind == "lin":
        return t
    if kind == "in":
        return t * t * t
    if kind == "out":
        return 1 - (1 - t) ** 3
    if kind == "snap":
        return 1 - (1 - t) ** 5
    if kind == "hold":
        return 0.0
    return t * t * (3 - 2 * t)


def _mix(a, b, t):
    if isinstance(a, Vector):
        return a.lerp(b, t)
    if isinstance(a, (tuple, list)):
        return tuple(x + (y - x) * t for x, y in zip(a, b))
    if isinstance(a, bool):
        return a if t < 0.5 else b
    return a + (b - a) * t


DIRS = ("rd", "rk", "su", "sf", "ld", "lk", "look_dir")


def sample(keys, frame):
    """keys: [(frame, pose dict, ease into this key)]. Each channel runs between the keys that name it (as curves do
    in a dope sheet): a key naming only a foot leaves the hips gliding on between their own keys. Before a channel's
    first key it holds that key's value, after its last the last."""
    chans = {}
    for f, P, e in keys:
        for k, v in P.items():
            chans.setdefault(k, []).append((f, v, e))
    out = {}
    for k, ks in chans.items():
        if frame <= ks[0][0]:
            out[k] = ks[0][1]
            continue
        if frame >= ks[-1][0]:
            out[k] = ks[-1][1]
            continue
        for (f0, a, _), (f1, b, e) in zip(ks, ks[1:]):
            if f0 <= frame <= f1:
                t = ease(e, (frame - f0) / max(1e-6, f1 - f0))
                v = _mix(a, b, t)
                if k in DIRS:
                    v = v.normalized()
                out[k] = v
                break
    return out


# Overlap in the actions: the hips and feet lead the gear by a frame and a half, the chest follows them, the head
# trails the gear by half a frame (each group sampled at its own offset into the same keys; the gear is on time, so
# the hit frames the game counts on stay where they are).
STAGGER = {"hip": 1.5, "hr": 1.5, "lf": 1.5, "rf": 1.5, "lfp": 1.5, "rfp": 1.5, "ltb": 1.5, "rtb": 1.5, "lfy": 1.5,
           "rfy": 1.5, "s0": 1.0, "s1": 0.5, "s2": 0.5, "lc": 0.5, "rc": 0.5, "look_dir": -0.5, "look_w": -0.5}


def sample_s(keys, frame, loop=False):
    P = sample(keys, frame)
    if loop:
        return P
    P = dict(P)
    cache = {}
    for k, off in STAGGER.items():
        if k in P:
            fr = frame + off
            if fr not in cache:
                cache[fr] = sample(keys, fr)
            if k in cache[fr]:
                P[k] = cache[fr][k]
    return P


def _skip(name):
    return name.startswith("Cloth_") or name.endswith("_End") or name.endswith("4")


def bake(name, keys, loop=False):
    """Evaluates the move frame by frame and writes it as an FK action (location + rotation on the hips, rotation on
    the rest). A looping move's last key is its first again, so that frame is not baked twice."""
    a = arm()
    a.animation_data.action = None
    f0, f1 = keys[0][0], keys[-1][0]
    if name.endswith("_loop"):
        loop = True
    frames = []
    for fr in range(f0, f1 + (0 if loop else 1)):
        apply(sample_s(keys, fr, loop))
        vals = {}
        for p in a.pose.bones:
            if _skip(p.name):
                continue
            M = a.convert_space(pose_bone=p, matrix=p.matrix, from_space='POSE', to_space='LOCAL')
            loc, q, _ = M.decompose()
            vals[p.name] = (loc, q)
        frames.append((fr - f0, vals))
    if loop:
        frames.append((f1 - f0, frames[0][1]))
    act = bpy.data.actions.get(name)
    if act:
        bpy.data.actions.remove(act)
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    slot = act.slots.new(id_type='OBJECT', name=RIG)
    layer = act.layers.new("Layer")
    strip = layer.strips.new(type='KEYFRAME')
    cb = strip.channelbag(slot, ensure=True)
    for p in a.pose.bones:
        if _skip(p.name):
            continue
        prev = None
        qs = []
        for fr, vals in frames:
            q = vals[p.name][1].copy()
            if prev is not None and prev.dot(q) < 0:
                q.negate()
            qs.append(q)
            prev = q
        tracks = [("location", 3, lambda i, fr, vals, qi: vals[p.name][0][i]),
                  ("rotation_quaternion", 4, lambda i, fr, vals, qi: qs[qi][i])]
        for prop, n, get in tracks:
            if prop == "location" and p.name != "mixamorig:Hips":
                continue
            for i in range(n):
                fc = cb.fcurves.new('pose.bones["%s"].%s' % (p.name, prop), index=i)
                co = []
                for qi, (fr, vals) in enumerate(frames):
                    co += [fr, get(i, fr, vals, qi)]
                fc.keyframe_points.add(len(frames))
                fc.keyframe_points.foreach_set("co", co)
                for kp in fc.keyframe_points:
                    kp.interpolation = 'LINEAR'
                fc.update()
    reset()
    upd()
    return act


def preview(name, frame=None):
    """Shows a baked move on the rig (constraints off). edit() goes back to posing."""
    a = arm()
    act = bpy.data.actions[name]
    _mute(True)
    a.animation_data.action = act
    a.animation_data.action_slot = act.slots[0]
    sc = scene()
    sc.frame_start = 0
    sc.frame_end = int(act.frame_range[1])
    if frame is not None:
        sc.frame_set(frame)
    upd()


def edit():
    a = arm()
    a.animation_data.action = None
    _mute(False)
    reset()
    upd()


def clips(name, n=6):
    """the baked move at n frames: gear-through-armour overlaps, and where the feet are (game metres)"""
    act = bpy.data.actions[name]
    end = int(act.frame_range[1])
    out = []
    for i in range(n):
        fr = round(i * end / max(1, n - (0 if name.endswith("_loop") else 1)))
        preview(name, fr)
        out.append((fr, clip_check(), [round(x, 2) for x in to_game(wpos("LeftFoot"))], [round(x, 2) for x in to_game(wpos("RightFoot"))]))
    edit()
    return out


MOVES = {}


def move(fn):
    MOVES[fn.__name__] = fn
    return fn


def make(name):
    edit()
    keys, loop = MOVES[name]()
    return bake(name, keys, loop)


def save_lib(path=PROJ + "/tools/blender/anims_lib.blend"):
    """Writes the rig (renamed Armature for the game's import path), a one-triangle skinned stub so the GLB has a skin,
    and every l_* action into a library file."""
    a = arm()
    edit()
    stub = bpy.data.objects.get("SkinStub")
    if stub is None:
        me = bpy.data.meshes.new("SkinStub")
        me.from_pydata([(0, 0, 0), (0.01, 0, 0), (0, 0, 0.01)], [], [(0, 1, 2)])
        stub = bpy.data.objects.new("SkinStub", me)
        scene().collection.objects.link(stub)
        vg = stub.vertex_groups.new(name="mixamorig:Hips")
        vg.add([0, 1, 2], 1.0, 'REPLACE')
        mod = stub.modifiers.new("Armature", 'ARMATURE')
        mod.object = a
    acts = {x for x in bpy.data.actions if x.name.startswith("l_")}
    # a plain copy of the rig without constraints, armour or gear: the library holds FK only
    c = a.copy()
    c.data = a.data.copy()
    for p in c.pose.bones:
        for k in list(p.constraints):
            p.constraints.remove(k)
    c.animation_data_clear()
    scene().collection.objects.link(c)
    old = bpy.data.objects.get("Armature")
    if old is not None and old is not c:
        old.name = "Armature_old"
    c.name = "Armature"
    stub.parent = c
    stub.modifiers["Armature"].object = c
    base = a["base"]
    for p in c.pose.bones:
        b = base[p.name]
        p.location = Vector(b[:3])
        p.rotation_quaternion = Quaternion(b[3:])
    try:
        bpy.data.libraries.write(path, {c, stub} | acts, fake_user=True)
    finally:
        stub.parent = None
        stub.modifiers["Armature"].object = a
        d = c.data
        bpy.data.objects.remove(c, do_unlink=True)
        bpy.data.armatures.remove(d)
    print("saved", path, sorted(x.name for x in acts))


# ---- the Lancer's moves -----------------------------------------------------------------------------------------------
exec(open(PROJ + "/tools/blender/lancer_moves.py", encoding="utf-8").read())
