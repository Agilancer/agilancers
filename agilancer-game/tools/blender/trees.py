# Agilancer: the old wood. Run in Blender (the live session through Blender MCP):
#     exec(open(r"F:/AGILANCER GAME CLAUDE/tools/blender/trees.py", encoding="utf-8").read())
# Builds, in its own scene "AG_Trees", every tree and prop of the forest around the glade, and exports them to
# assets/trees/trees.glb. Objects are named <Kind>_<Part>: Oak1_Bark, Oak1_Leaves, Pine1_Bark, Pine1_Leaves,
# Dead1_Bark, Bush1_Leaves, Fern1_Leaves, Rock1_Stone, Log1_Bark, Stump1_Bark.
#
# Branches grow as polylines that wander, lift toward the light and sag with weight; each becomes a tube with its
# own rings (parallel transport), the trunk flares into buttress roots and is knotted with noise. Leaf cards are cut
# from the bm leaf-cluster pictures; their normals are bent out from the crown's middle so the crown shades softly.
import bpy
import bmesh
import math
import random
from mathutils import Vector, Matrix, Quaternion, noise

PROJ = r"F:/AGILANCER GAME CLAUDE"
OUT = PROJ + "/assets/trees/trees.glb"
SCENE = "AG_Trees"
UP = Vector((0, 0, 1))


def scene():
    sc = bpy.data.scenes.get(SCENE)
    if sc is None:
        sc = bpy.data.scenes.new(SCENE)
    for o in list(sc.collection.all_objects):
        bpy.data.objects.remove(o, do_unlink=True)
    return sc


def mat(name, color):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = color
    return m


class Branch:
    def __init__(self, pts, rads, level):
        self.pts = pts
        self.rads = rads
        self.level = level


def rnd_unit(rng):
    while True:
        v = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if 0.01 < v.length <= 1.0:
            return v.normalized()


def perp(d):
    a = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
    return d.cross(a).normalized()


def grow(rng, start, d, length, r0, r1, level, seg, wander, lift, sag, out, spec):
    n = max(3, int(length / seg))
    pts = [start.copy()]
    rads = [r0]
    d = d.normalized()
    for i in range(1, n + 1):
        t = i / n
        w = rnd_unit(rng) * wander
        d = (d + w + UP * lift - UP * sag * t * t).normalized()
        pts.append(pts[-1] + d * (length / n))
        rads.append(r0 + (r1 - r0) * (t ** 0.8))
    b = Branch(pts, rads, level)
    out.append(b)
    spec["children"](rng, b, out, spec)
    return b


def point_on(b, t):
    f = t * (len(b.pts) - 1)
    i = min(int(f), len(b.pts) - 2)
    u = f - i
    p = b.pts[i].lerp(b.pts[i + 1], u)
    r = b.rads[i] + (b.rads[i + 1] - b.rads[i]) * u
    d = (b.pts[i + 1] - b.pts[i]).normalized()
    return p, r, d


# ---- tubes -------------------------------------------------------------------------------------------------------------

def tube(bm, b, sides, uvl, knot=0.12, flare=None, seed=0.0, cap=True):
    """Rings along the branch (parallel transport). flare(t, ang) -> radius multiplier (buttresses)."""
    n = len(b.pts)
    rings = []
    d0 = (b.pts[1] - b.pts[0]).normalized()
    nrm = perp(d0)
    vlen = 0.0
    prev = b.pts[0]
    for i in range(n):
        if i < n - 1:
            d = (b.pts[i + 1] - b.pts[i]).normalized()
        else:
            d = (b.pts[i] - b.pts[i - 1]).normalized()
        if i > 0:
            # transport the frame
            dp = (b.pts[i] - b.pts[i - 1]).normalized()
            q = dp.rotation_difference(d)
            nrm = (q @ nrm).normalized()
            vlen += (b.pts[i] - prev).length
            prev = b.pts[i]
        bin_ = d.cross(nrm).normalized()
        nrm = bin_.cross(d).normalized()
        ring = []
        for s in range(sides):
            a = 2 * math.pi * s / sides
            off = nrm * math.cos(a) + bin_ * math.sin(a)
            r = b.rads[i]
            if flare:
                r *= flare(i / (n - 1), a)
            p = b.pts[i] + off * r
            if knot > 0:
                k = noise.noise(p * 1.3 + Vector((seed, seed * 0.7, 0))) * 0.6 + noise.noise(p * 3.7 + Vector((0, seed, 3))) * 0.4
                p += off * r * knot * k
            ring.append((bm.verts.new(p), s / sides, vlen))
        rings.append(ring)
    uv = bm.loops.layers.uv.active
    circ = max(1, round(2 * math.pi * b.rads[0] / 1.2))
    for i in range(n - 1):
        for s in range(sides):
            s2 = (s + 1) % sides
            a, ua, va = rings[i][s]
            bq, ub, vb = rings[i][s2]
            c, uc, vc = rings[i + 1][s2]
            dd, ud, vd = rings[i + 1][s]
            try:
                f = bm.faces.new((a, bq, c, dd))
            except ValueError:
                continue
            us = [ua, (ub if s2 else 1.0), (uc if s2 else 1.0), ud]
            vs = [va, vb, vc, vd]
            for li, lp in enumerate(f.loops):
                lp[uv].uv = (us[li] * circ, vs[li] / uvl)
    if cap:
        # close the tip
        tip = bm.verts.new(b.pts[-1] + (b.pts[-1] - b.pts[-2]).normalized() * b.rads[-1] * 0.8)
        for s in range(sides):
            try:
                bm.faces.new((rings[-1][s][0], rings[-1][(s + 1) % sides][0], tip))
            except ValueError:
                pass


def leaf_card(bm, center, normal_dir, w, h, rng, tilt=0.6):
    """One card facing roughly normal_dir, spun at random about it."""
    nd = (normal_dir + rnd_unit(rng) * tilt).normalized()
    x = perp(nd)
    q = Quaternion(nd, rng.uniform(0, 2 * math.pi))
    x = q @ x
    y = nd.cross(x).normalized()
    c = [center - x * w * 0.5 - y * h * 0.5, center + x * w * 0.5 - y * h * 0.5,
         center + x * w * 0.5 + y * h * 0.5, center - x * w * 0.5 + y * h * 0.5]
    vs = [bm.verts.new(p) for p in c]
    f = bm.faces.new(vs)
    return f


def finish(name, bm, material, normals_from=None, normals_mix=0.7, rand_uv2=True, sc=None, vert_normals=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material)
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = True
    if vert_normals is not None:
        loops_n = []
        for p in me.polygons:
            for li in p.loop_indices:
                out = vert_normals[me.loops[li].vertex_index]
                fnn = p.normal.copy()
                if fnn.dot(out) < 0:
                    fnn = -fnn
                loops_n.append((fnn.lerp(out, normals_mix)).normalized())
        me.normals_split_custom_set(loops_n)
    elif normals_from is not None:
        # bend card normals out from the crown's middle
        cn = []
        for lp in me.loops:
            v = me.vertices[lp.vertex_index].co
            out = (v - normals_from(v)).normalized()
            fn = me.polygons[0].normal
            cn.append(out)
        # face-aware mix
        loops_n = []
        for p in me.polygons:
            for li in p.loop_indices:
                v = me.vertices[me.loops[li].vertex_index].co
                out = (v - normals_from(v))
                out = out.normalized() if out.length > 1e-4 else Vector((0, 0, 1))
                fnn = p.normal.copy()
                if fnn.dot(out) < 0:
                    fnn = -fnn
                loops_n.append((fnn.lerp(out, normals_mix)).normalized())
        me.normals_split_custom_set(loops_n)
    if rand_uv2:
        uv2 = me.uv_layers.new(name="UV2")
        rng = random.Random(hash(name) & 0xffff)
        for p in me.polygons:
            r = rng.random()
            for li in p.loop_indices:
                uv2.data[li].uv = (r, 0.0)
    return ob


# ---- oaks --------------------------------------------------------------------------------------------------------------

def oak(kind, seed, height=1.0, spread=1.0, sc=None, leaves=True, dead=False, leaf_scale=1.0, girth=1.0):
    rng = random.Random(seed)
    branches = []

    def kids(rng, b, out, spec):
        L = b.level
        if L == 0:
            # the crown splits at the top of the bole into great limbs
            k = rng.randint(3, 5)
            base_a = rng.uniform(0, 2 * math.pi)
            for i in range(k):
                t = rng.uniform(0.72, 0.98)
                p, r, d = point_on(b, t)
                a = base_a + 2 * math.pi * i / k + rng.uniform(-0.4, 0.4)
                out_d = Vector((math.cos(a), math.sin(a), 0))
                elev = rng.uniform(0.35, 0.95)
                nd = (out_d * math.cos(elev) + UP * math.sin(elev)).normalized()
                grow(rng, p - nd * r * 0.5, nd, rng.uniform(6.5, 9.5) * spread, r * 0.62, r * 0.16, 1, 0.45, 0.22, 0.06, 0.12, out, spec)
            # a few lower limbs reaching out over the glade
            for i in range(rng.randint(1, 3)):
                t = rng.uniform(0.45, 0.7)
                p, r, d = point_on(b, t)
                a = rng.uniform(0, 2 * math.pi)
                nd = (Vector((math.cos(a), math.sin(a), 0)) * 0.9 + UP * rng.uniform(0.15, 0.45)).normalized()
                grow(rng, p - nd * r * 0.4, nd, rng.uniform(4.0, 6.0) * spread, r * 0.42, r * 0.1, 1, 0.45, 0.22, 0.08, 0.1, out, spec)
        elif L == 1:
            k = rng.randint(5, 7)
            for i in range(k):
                t = (0.25 + 0.75 * i / (k - 1)) if i else 1.0
                p, r, d = point_on(b, t)
                side = rnd_unit(rng)
                side.z *= 0.3
                nd = (d * 0.7 + side * 0.65 + UP * 0.3).normalized()
                grow(rng, p - nd * r * 0.3, nd, rng.uniform(2.8, 4.8) * spread, r * 0.7, r * 0.18, 2, 0.4, 0.3, 0.12, 0.1, out, spec)
        elif L == 2:
            k = rng.randint(3, 5)
            for i in range(k):
                t = rng.uniform(0.35, 1.0)
                p, r, d = point_on(b, t)
                side = rnd_unit(rng)
                side.z *= 0.4
                nd = (d * 0.6 + side * 0.7 + UP * 0.25).normalized()
                grow(rng, p, nd, rng.uniform(1.3, 2.4), max(0.025, r * 0.7), 0.012, 3, 0.35, 0.35, 0.1, 0.06, out, spec)

    spec = {"children": kids}
    bole_h = rng.uniform(4.2, 5.8) * height
    trunk_d = (UP + rnd_unit(rng) * 0.08).normalized()
    trunk = grow(rng, Vector((0, 0, -0.4)), trunk_d, bole_h, 0.95 * girth, 0.62 * girth, 0, 0.3, 0.05, 0.02, 0.0, branches, spec)
    # roots: from the flare, out and down into the earth
    roots = []
    nroots = rng.randint(5, 7)
    for i in range(nroots):
        a = 2 * math.pi * i / nroots + rng.uniform(-0.3, 0.3)
        out_d = Vector((math.cos(a), math.sin(a), 0))
        nd = (out_d + Vector((0, 0, -0.42))).normalized()
        r = Branch([], [], 4)
        start = Vector((0, 0, rng.uniform(0.7, 1.1))) + out_d * 0.45
        pts = [start]
        rads = [0.5]
        L = rng.uniform(2.0, 3.0)
        n = 9
        d = nd
        for k in range(1, n + 1):
            t = k / n
            d = (d + rnd_unit(rng) * 0.12 - UP * 0.1 * t).normalized()
            pts.append(pts[-1] + d * L / n)
            rads.append(0.5 * (1 - t) ** 1.1 + 0.05)
        r.pts, r.rads = pts, rads
        roots.append(r)

    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    buttress = rng.randint(5, 7)
    ph = rng.uniform(0, 6.28)

    def flare(t, a):
        h = t * bole_h
        f = 1.0 + 0.75 * math.exp(-h * 1.4) + 0.4 * math.exp(-h * 2.5) * max(0.0, math.sin(buttress * a + ph)) ** 2
        return f

    tube(bm, trunk, 22, 1.6, knot=0.16, flare=flare, seed=seed)
    for r in roots:
        tube(bm, r, 10, 1.2, knot=0.2, seed=seed + 1)
    for b in branches[1:]:
        sides = {1: 12, 2: 8, 3: 5}[b.level]
        tube(bm, b, sides, 1.2, knot=0.12 if b.level == 1 else 0.06, seed=seed + b.level)
    bark = finish(f"{kind}_Bark", bm, mat("Bark", (0.3, 0.25, 0.2, 1)), sc=sc, rand_uv2=False)
    if not leaves:
        return bark, None
    # leaves: puffy clumps at the twigs. Each clump is a handful of cards scattered over a ball, facing out of it;
    # their normals blend "out of the clump" with "out of the crown", so the crown shades as soft lumps of foliage.
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    tips = [b for b in branches if b.level >= 2]
    allp = [p for b in tips for p in b.pts]
    cen = sum(allp, Vector()) / len(allp)
    cen.z -= 1.5
    vn = []
    cards = 0
    uvs = [(0.03, 0.97), (0.97, 0.97), (0.97, 0.03), (0.03, 0.03)]
    for b in tips:
        nclu = 2
        for i in range(nclu):
            t = 1.0 if i == 0 else rng.uniform(0.45, 0.8)
            c, r, d = point_on(b, t)
            crown_out = c - cen
            crown_out.z *= 0.7
            crown_out = crown_out.normalized()
            R = rng.uniform(0.75, 1.15) * leaf_scale
            for k in range(rng.randint(5, 7)):
                s = rnd_unit(rng)
                if s.dot(crown_out) < -0.3:
                    s = -s
                pos = c + s * R * rng.uniform(0.35, 1.0)
                nd = (s * 0.55 + crown_out * 0.45 + UP * 0.35).normalized()
                w = rng.uniform(1.5, 2.2) * leaf_scale
                f = leaf_card(bm, pos, nd, w, w / 1.75, rng, tilt=0.55)
                for li, lp in enumerate(f.loops):
                    lp[uvl].uv = uvs[li]
                for v in f.verts:
                    n_clump = (v.co - c).normalized()
                    n_crown = (v.co - cen)
                    n_crown.z *= 0.6
                    vn.append((n_clump * 0.45 + n_crown.normalized() * 0.55 + UP * 0.25).normalized())
                cards += 1
    leaves_ob = finish(f"{kind}_Leaves", bm, mat("Leaves", (0.2, 0.4, 0.1, 1)), vert_normals=vn, normals_mix=0.8, sc=sc)
    print(kind, "cards", cards, "branches", len(branches))
    return bark, leaves_ob


# ---- pines -------------------------------------------------------------------------------------------------------------

def pine(kind, seed, height=22.0, sc=None):
    rng = random.Random(seed)
    trunk = Branch([], [], 0)
    n = 30
    pts, rads = [], []
    d = UP
    p = Vector((0, 0, -0.3))
    for i in range(n + 1):
        t = i / n
        pts.append(p.copy())
        rads.append(0.55 * (1 - t) ** 1.1 + 0.04)
        d = (d + rnd_unit(rng) * 0.03).normalized()
        d = (d + UP * 0.2).normalized()
        p = p + d * height / n
    trunk.pts, trunk.rads = pts, rads
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")

    def flare(t, a):
        h = t * height
        return 1.0 + 0.5 * math.exp(-h * 1.8) + 0.25 * math.exp(-h * 3) * max(0.0, math.sin(5 * a)) ** 2

    tube(bm, trunk, 14, 1.4, knot=0.06, flare=flare, seed=seed)
    # stubs of dead lower branches
    lbm = bmesh.new()
    uvl = lbm.loops.layers.uv.new("UVMap")
    whorls = 16
    for wi in range(whorls):
        t = 0.28 + 0.7 * wi / whorls
        hp, hr, hd = point_on(trunk, t)
        reach = (1 - t) ** 0.85 * 6.5 + 0.6
        k = rng.randint(4, 6)
        a0 = rng.uniform(0, 6.28)
        for i in range(k):
            a = a0 + 2 * math.pi * i / k + rng.uniform(-0.3, 0.3)
            out = Vector((math.cos(a), math.sin(a), 0))
            droop = rng.uniform(-0.35, -0.05)
            bd = (out + UP * droop).normalized()
            # a twig of bark for the limb
            br = Branch([hp, hp + bd * reach * 0.5, hp + bd * reach * 0.95 + UP * (-0.2 * reach * 0.1)], [hr * 0.25, hr * 0.12, 0.02], 2)
            tube(bm, br, 5, 1.0, knot=0.0, seed=seed)
            # needle cards along it: base at the trunk (u=0), spreading out
            for c in range(2):
                L = reach * rng.uniform(0.85, 1.05)
                Hh = L / 1.75 * 1.1
                side = bd.cross(UP).normalized()
                tilt = rng.uniform(-0.5, 0.5) + (math.pi / 2 if c else 0)
                q = Quaternion(bd, tilt)
                y = (q @ side).normalized()
                base = hp + bd * 0.1
                cs = [base - y * Hh * 0.5, base + bd * L - y * Hh * 0.5, base + bd * L + y * Hh * 0.5, base + y * Hh * 0.5]
                vs = [lbm.verts.new(v) for v in cs]
                f = lbm.faces.new(vs)
                uvs = [(0.0, 1.0), (1.0, 1.0), (1.0, 0.0), (0.0, 0.0)]
                for li, lp in enumerate(f.loops):
                    lp[uvl].uv = uvs[li]
    # the leader
    top, tr, td = point_on(trunk, 1.0)
    for c in range(3):
        a = c * math.pi / 3
        x = Vector((math.cos(a), math.sin(a), 0))
        cs = [top - x * 0.6 + UP * -1.6, top + x * 0.6 + UP * -1.6, top + x * 0.4 + UP * 0.6, top - x * 0.4 + UP * 0.6]
        vs = [lbm.verts.new(v) for v in cs]
        f = lbm.faces.new(vs)
        for li, lp in enumerate(f.loops):
            lp[uvl].uv = [(0.0, 1.0), (0.0, 0.0), (1.0, 0.0), (1.0, 1.0)][li]
    bark = finish(f"{kind}_Bark", bm, mat("Bark", (0.3, 0.25, 0.2, 1)), sc=sc, rand_uv2=False)
    axis_c = lambda v: Vector((0, 0, v.z))
    lv = finish(f"{kind}_Leaves", lbm, mat("Leaves", (0.2, 0.4, 0.1, 1)), normals_from=axis_c, normals_mix=0.6, sc=sc)
    return bark, lv


# ---- undergrowth, stones, deadwood ------------------------------------------------------------------------------------

def bush(kind, seed, size=1.6, sc=None, fern=False):
    rng = random.Random(seed)
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    n = 16 if fern else 22
    for i in range(n):
        if fern:
            a = 2 * math.pi * i / n + rng.uniform(-0.2, 0.2)
            out = Vector((math.cos(a), math.sin(a), 0))
            L = size * rng.uniform(0.8, 1.15)
            # an arching frond: base near the middle, tip out and down
            lift = rng.uniform(0.35, 0.8)
            side = out.cross(UP).normalized()
            p0 = Vector((0, 0, 0.05))
            p1 = p0 + out * L * 0.5 + UP * L * lift * 0.6
            p2 = p0 + out * L + UP * L * (lift * 0.25)
            w = L * 0.34
            segs = 4
            prev = None
            for s in range(segs + 1):
                t = s / segs
                c = (1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2
                twist = side * w * 0.5
                va = bm.verts.new(c - twist)
                vb = bm.verts.new(c + twist)
                if prev:
                    f = bm.faces.new((prev[0], prev[1], vb, va))
                    tu0, tu1 = (s - 1) / segs, t
                    for li, lp in enumerate(f.loops):
                        lp[uvl].uv = [(tu0, 1.0), (tu0, 0.0), (tu1, 0.0), (tu1, 1.0)][li]
                prev = (va, vb)
        else:
            p = Vector((rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), rng.uniform(0.3, 1.0))) * size
            out = (p - Vector((0, 0, -0.3 * size))).normalized()
            w = rng.uniform(1.0, 1.6) * size * 0.8
            f = leaf_card(bm, p, out, w, w / 1.75, rng, tilt=0.9)
            for li, lp in enumerate(f.loops):
                lp[uvl].uv = [(0.04, 0.96), (0.96, 0.96), (0.96, 0.04), (0.04, 0.04)][li]
    return finish(f"{kind}_Leaves", bm, mat("Leaves", (0.2, 0.4, 0.1, 1)),
                  normals_from=lambda v: Vector((0, 0, -0.5)), normals_mix=0.65, sc=sc)


def rock(kind, seed, size=(2.0, 1.6, 1.2), sc=None):
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    off = Vector((seed * 1.7, seed * 0.3, 0))
    for v in bm.verts:
        p = v.co.copy()
        n = noise.noise(p * 1.1 + off) * 0.28 + noise.noise(p * 2.7 + off) * 0.12 + noise.noise(p * 6.0 + off) * 0.04
        # flatten facets like split stone
        p = p * (1 + n)
        p.z = p.z if p.z > -0.2 else -0.2 + (p.z + 0.2) * 0.3
        v.co = Vector((p.x * size[0], p.y * size[1], p.z * size[2]))
    bm.normal_update()
    return finish(f"{kind}_Stone", bm, mat("Stone", (0.4, 0.4, 0.38, 1)), sc=sc, rand_uv2=False)


def log(kind, seed, length=7.0, r=0.55, sc=None):
    rng = random.Random(seed)
    b = Branch([], [], 1)
    n = 12
    pts, rads = [], []
    for i in range(n + 1):
        t = i / n
        pts.append(Vector((t * length - length / 2, math.sin(t * 2.3) * 0.25, r * 0.75 + math.sin(t * 3.1) * 0.08)))
        rads.append(r * (1.0 - 0.3 * t))
    b.pts, b.rads = pts, rads
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    tube(bm, b, 14, 1.2, knot=0.12, seed=seed)
    # broken limbs sticking up
    for k in range(3):
        p, rr, d = point_on(b, rng.uniform(0.2, 0.9))
        nd = (UP + rnd_unit(rng) * 0.4).normalized()
        br = Branch([p, p + nd * 0.9, p + nd * 1.6 + rnd_unit(rng) * 0.2], [rr * 0.3, rr * 0.18, 0.03], 2)
        tube(bm, br, 6, 1.0, knot=0.05, seed=seed)
    return finish(f"{kind}_Bark", bm, mat("Bark", (0.3, 0.25, 0.2, 1)), sc=sc, rand_uv2=False)


def stump(kind, seed, sc=None):
    rng = random.Random(seed)
    b = Branch([Vector((0, 0, -0.3)), Vector((0, 0, 0.5)), Vector((0, 0, 1.1))], [0.85, 0.72, 0.66], 0)
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    tube(bm, b, 18, 1.2, knot=0.2, seed=seed,
         flare=lambda t, a: 1.0 + 0.5 * (1 - t) * max(0.0, math.sin(5 * a)) ** 2)
    return finish(f"{kind}_Bark", bm, mat("Bark", (0.3, 0.25, 0.2, 1)), sc=sc, rand_uv2=False)


def build_all():
    sc = scene()
    made = []
    made += oak("Oak1", 11, height=1.0, spread=1.0, sc=sc)
    made += oak("Oak2", 23, height=1.15, spread=0.9, sc=sc)
    made += oak("Oak3", 37, height=0.9, spread=1.15, sc=sc)
    made += pine("Pine1", 5, height=22.0, sc=sc)
    made += pine("Pine2", 9, height=18.0, sc=sc)
    made.append(oak("Dead1", 71, height=0.95, spread=0.85, sc=sc, leaves=False)[0])
    made.append(bush("Bush1", 3, size=1.5, sc=sc))
    made.append(bush("Bush2", 4, size=2.0, sc=sc))
    made.append(bush("Fern1", 6, size=1.1, sc=sc, fern=True))
    made.append(rock("Rock1", 1, (2.2, 1.7, 1.3), sc=sc))
    made.append(rock("Rock2", 2, (1.2, 1.0, 0.8), sc=sc))
    made.append(rock("Rock3", 3, (3.2, 2.2, 1.8), sc=sc))
    made.append(log("Log1", 8, sc=sc))
    made.append(stump("Stump1", 12, sc=sc))
    made = [m for m in made if m is not None]
    # lay them out in a row for looking at; export with each at the origin
    for i, ob in enumerate(made):
        ob["at"] = i
    return sc, made


def save_lib(made, path=PROJ + "/tools/blender/trees_lib.blend"):
    """Writes just these objects (and their meshes/materials) to a .blend of their own; a background Blender then
    exports it (tools/blender/export_glb.py), so the live session never runs the exporter."""
    import os
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = set(made) | {o.data for o in made} | {m for o in made for m in o.data.materials if m}
    bpy.data.libraries.write(path, data, fake_user=True)
    print("saved", path, len(made))


if __name__ == "__main__" and globals().get("BUILD_ALL", False):
    SC, MADE = build_all()
    save_lib(MADE)
