# Agilancer: the ruined castle on the knoll at the glade's north edge, built of dressed stone.
# Build it in a background Blender (never the live one), with a small driver script:
#     G = {"__name__": "agruins"}; exec(open(r"F:/AGILANCER GAME CLAUDE/tools/blender/ruins.py", encoding="utf-8").read(), G)
#     made = G["build_all"](); G["save_lib"](made)
#   blender -b --factory-startup --python driver.py
# then export (tools/blender/export_glb.py) to assets/ruins/ruins.glb.
#
# Blender axes: +Y is north (Godot -Z), -Y faces the glade. z = GROUND is the knoll's level top.
#
# How it is made. Every wall is a rubble core (a strip whose top is a jagged, sloping heightfield: the break) with a skin
# of dressed stones laid over it in courses. Each stone is its own bevelled slab standing a hair proud or shy of its
# neighbours, so joints and arrises catch the light; where the skin is broken its edges show the stone's depth. The skin
# stops short of the core's broken top, so every ruined top reads as rubble with the facing robbed below it. Arches are
# rings of voussoirs; openings are cut from the core; corners are quoined. Rubble heaps lie at the wall feet, broken
# flagstones over moss fill the court, and ivy hangs from the tops.
#
# Meshes (the game picks each one's material by its name):
#   *_Ashlar        dressed stone: walls, voussoirs, trims, fallen blocks
#   *_Rubble        the rubble cores and broken chunks;  Mound_Rubble the earthy heaps
#   Court_Flags     flagstones;  Court_Ground the moss and earth under and between them
#   Ivy_Leaves      ivy leaf cards (the leaf shader)
#   Ruin_Collision  never drawn: what stops the hero
# Stone meshes carry data for the stone shader in their UVs: UV = (cavity 0..1, stone id 0..1),
# UV2 = (depth below the wall's broken top / DT, 0).
import bpy
import bmesh
import bisect
import math
import random
from mathutils import Vector, Matrix, noise

PROJ = r"F:/AGILANCER GAME CLAUDE"
SCENE = "AG_Ruins"
GROUND = 0.15        # the knoll's level top in the ruin's own space (the game sets the ruin 0.15 below the ground)
BASE = -0.45         # walls start this far down so they never float
D = 0.30             # depth of a facing stone: the rubble core stands this far back from the face
DT = 16.0            # depth below the top is stored in UV2 as metres / DT
UP = Vector((0.0, 0.0, 1.0))
TAU = math.tau
_R = random.Random(1)


def scene():
    if bpy.app.background:
        sc = bpy.context.scene
    else:
        sc = bpy.data.scenes.get(SCENE) or bpy.data.scenes.new(SCENE)
    for o in list(sc.collection.all_objects):
        bpy.data.objects.remove(o, do_unlink=True)
    return sc


def mat(name, color):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = color
    return m


def nz(x, y, z=0.0):
    return noise.noise(Vector((x, y, z)))


# ---- mesh building ---------------------------------------------------------------------------------------------------

class Acc:
    """One mesh being built: faces carry (cavity, stone id) in UV and the depth below the wall top in UV2."""

    def __init__(self, name, mname, color, smooth=32.0):
        self.name, self.mname, self.color, self.smooth = name, mname, color, smooth
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.uv2 = self.bm.loops.layers.uv.new("UV2")

    def v(self, p):
        return self.bm.verts.new(p)

    def f(self, vs, cav, sid, topz):
        try:
            face = self.bm.faces.new(vs)
        except ValueError:
            return None
        cm = {}
        if isinstance(cav, (list, tuple)):
            for vv, c in zip(vs, cav):
                cm[vv] = c
        for lp in face.loops:
            c = cm.get(lp.vert, cav if not cm else 0.0)
            lp[self.uv].uv = (c, sid)
            lp[self.uv2].uv = (min(1.0, max(0.0, (topz - lp.vert.co.z) / DT)), 0.0)
        return face

    def tris(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)


def finish(acc, sc):
    bm = acc.bm
    ngons = [f for f in bm.faces if len(f.verts) > 4]
    if ngons:
        bmesh.ops.triangulate(bm, faces=ngons, quad_method='BEAUTY', ngon_method='BEAUTY')
    me = bpy.data.meshes.new(acc.name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat(acc.mname, acc.color))
    if acc.smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.set_sharp_from_angle(angle=math.radians(acc.smooth))
    ob = bpy.data.objects.new(acc.name, me)
    sc.collection.objects.link(ob)
    return ob


# ---- frames: (u along, v up, n out) -> space --------------------------------------------------------------------------

class Flat:
    curved = False

    def __init__(self, o, d):
        self.o = Vector((o[0], o[1], 0.0))
        self.d = Vector((d[0], d[1], 0.0)).normalized()
        self.n = self.d.cross(UP)

    def P(self, u, v, n):
        return self.o + self.d * u + self.n * n + UP * v


class Cyl:
    """A round face: u is arc length at radius r; sgn +1 the outside of a tower (u runs anticlockwise), -1 the inside."""
    curved = True

    def __init__(self, c, r, a0, sgn):
        self.c, self.r, self.a0, self.sgn = Vector((c[0], c[1], 0.0)), r, a0, sgn

    def P(self, u, v, n):
        a = self.a0 + self.sgn * u / self.r
        rr = self.r + self.sgn * n
        return Vector((self.c.x + math.cos(a) * rr, self.c.y + math.sin(a) * rr, v))


class MatFrame:
    curved = False

    def __init__(self, M):
        self.M = M

    def P(self, u, v, n):
        return self.M @ Vector((u, -n, v))


class Horiz:
    """A level frame for paving: (u, v) is (x, y), n is up; tipped by (tx, ty) about (cx, cy)."""
    curved = False

    def __init__(self, z0, cx=0.0, cy=0.0, tx=0.0, ty=0.0):
        self.z0, self.cx, self.cy, self.tx, self.ty = z0, cx, cy, tx, ty

    def P(self, u, v, n):
        return Vector((u, v, self.z0 + n + (u - self.cx) * self.tx + (v - self.cy) * self.ty))


# ---- 2D polygon helpers ----------------------------------------------------------------------------------------------

def area(poly):
    n = len(poly)
    return 0.5 * sum(poly[i][0] * poly[(i + 1) % n][1] - poly[(i + 1) % n][0] * poly[i][1] for i in range(n))


def clean(poly, tags=None):
    """Drops repeated and collinear points (and their edges' tags)."""
    pts = list(poly)
    tg = list(tags) if tags else [None] * len(pts)
    changed = True
    while changed and len(pts) > 3:
        changed = False
        n = len(pts)
        for i in range(n):
            a, b, c = pts[i - 1], pts[i], pts[(i + 1) % n]
            if abs(a[0] - b[0]) + abs(a[1] - b[1]) < 1e-4:
                del pts[i]
                del tg[i]
                changed = True
                break
            cr = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
            if abs(cr) < 1e-7 and tg[i - 1] == tg[i]:
                del pts[i]
                del tg[i - 1]
                changed = True
                break
    return pts, tg


def inset(poly, ds):
    n = len(poly)
    lines = []
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        ex, ey = b[0] - a[0], b[1] - a[1]
        L = math.hypot(ex, ey) or 1e-9
        ex, ey = ex / L, ey / L
        lines.append((a[0] - ey * ds[i], a[1] + ex * ds[i], ex, ey))
    out = []
    for i in range(n):
        x0, y0, dx0, dy0 = lines[i - 1]
        x1, y1, dx1, dy1 = lines[i]
        cr = dx0 * dy1 - dy0 * dx1
        if abs(cr) < 1e-3:
            px, py = x1, y1
        else:
            t = ((x1 - x0) * dy1 - (y1 - y0) * dx1) / cr
            px, py = x0 + dx0 * t, y0 + dy0 * t
        ox, oy = px - poly[i][0], py - poly[i][1]
        m = math.hypot(ox, oy)
        lim = 2.5 * max(ds[i - 1], ds[i]) + 1e-6
        if m > lim:
            px, py = poly[i][0] + ox / m * lim, poly[i][1] + oy / m * lim
        out.append((px, py))
    return out


def good_inset(poly, bevs):
    a0 = area(poly)
    for _ in range(4):
        ins = inset(poly, bevs)
        a1 = area(ins)
        if a1 > 0.15 * a0:
            # no edge may flip
            ok = True
            n = len(poly)
            for i in range(n):
                e0 = (poly[(i + 1) % n][0] - poly[i][0], poly[(i + 1) % n][1] - poly[i][1])
                e1 = (ins[(i + 1) % n][0] - ins[i][0], ins[(i + 1) % n][1] - ins[i][1])
                if e0[0] * e1[0] + e0[1] * e1[1] < 0:
                    ok = False
                    break
            if ok:
                return ins
        bevs = [b * 0.5 for b in bevs]
    return None


def _ring(poly, ins, curved, seg):
    outl, inl, eidx = [], [], []
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        ia, ib = ins[i], ins[(i + 1) % n]
        m = max(1, math.ceil(math.hypot(b[0] - a[0], b[1] - a[1]) / seg)) if curved else 1
        for k in range(m):
            t = k / m
            outl.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
            inl.append((ia[0] + (ib[0] - ia[0]) * t, ia[1] + (ib[1] - ia[1]) * t))
            eidx.append(i)
    return outl, inl, eidx


# ---- stones ----------------------------------------------------------------------------------------------------------

def stone(acc, F, poly, proud=0.03, bev=0.035, depth=D, exposed=None, sid=0.5, topz=0.0, tilt=(0.0, 0.0),
          seg=0.42, cav=0.9):
    """One dressed stone set in a face: poly is (u, v) anticlockwise seen from outside. Its face stands `proud` out of
    the face plane with chamfered edges (bev: one size, or one per edge); edges flagged `exposed` run back `depth`."""
    n = len(poly)
    if n < 3 or area(poly) < 0.003:
        return False
    bevs = list(bev) if isinstance(bev, (list, tuple)) else [bev] * n
    ins = good_inset(poly, bevs)
    if ins is None:
        return False
    exposed = exposed or [False] * n
    cu = sum(p[0] for p in poly) / n
    cv = sum(p[1] for p in poly) / n
    outl, inl, eidx = _ring(poly, ins, F.curved, seg)
    N = len(outl)
    vo = [acc.v(F.P(u, v, 0.0)) for u, v in outl]
    vi = [acc.v(F.P(u, v, max(0.006, proud + tilt[0] * (u - cu) + tilt[1] * (v - cv)))) for u, v in inl]
    acc.f(vi, 0.0, sid, topz)
    for k in range(N):
        k2 = (k + 1) % N
        acc.f([vo[k], vo[k2], vi[k2], vi[k]], [cav, cav, 0.0, 0.0], sid, topz)
    if depth > 0:
        vb = {}
        for k in range(N):
            if exposed[eidx[k]]:
                k2 = (k + 1) % N
                for kk in (k, k2):
                    if kk not in vb:
                        vb[kk] = acc.v(F.P(outl[kk][0], outl[kk][1], -depth))
                acc.f([vb[k], vb[k2], vo[k2], vo[k]], [0.75, 0.75, 0.05, 0.05], sid, topz)
    return True


def through(acc, F, poly, n0, n1, p0=0.03, p1=0.03, bev=0.035, exposed=None, sid=0.5, topz=0.0, seg=0.42, cav=0.9):
    """A stone through the wall from face plane n0 back to n1 (< n0), bevelled at both ends; its exposed edges
    (soffits, tops) run the whole way between them. All edges exposed: a closed chamfered block."""
    n = len(poly)
    if n < 3 or area(poly) < 0.002:
        return False
    bevs = list(bev) if isinstance(bev, (list, tuple)) else [bev] * n
    ins = good_inset(poly, bevs)
    if ins is None:
        return False
    exposed = exposed or [False] * n
    outl, inl, eidx = _ring(poly, ins, F.curved, seg)
    N = len(outl)
    vf = [acc.v(F.P(u, v, n0)) for u, v in outl]
    vfi = [acc.v(F.P(u, v, n0 + p0)) for u, v in inl]
    vb = [acc.v(F.P(u, v, n1)) for u, v in outl]
    vbi = [acc.v(F.P(u, v, n1 - p1)) for u, v in inl]
    acc.f(vfi, 0.0, sid, topz)
    acc.f(list(reversed(vbi)), 0.0, sid, topz)
    for k in range(N):
        k2 = (k + 1) % N
        acc.f([vf[k], vf[k2], vfi[k2], vfi[k]], [cav, cav, 0.0, 0.0], sid, topz)
        acc.f([vb[k2], vb[k], vbi[k], vbi[k2]], [cav, cav, 0.0, 0.0], sid, topz)
        if exposed[eidx[k]]:
            acc.f([vb[k], vb[k2], vf[k2], vf[k]], 0.05, sid, topz)
    return True


def cbox(acc, M, sx, sy, sz, bev=0.035, sid=0.5, topz=0.0):
    """A closed block sx by sy by sz about M's origin, its edges chamfered."""
    b = min(bev, sx * 0.25, sy * 0.25, sz * 0.25)
    poly = [(-sx / 2, -sz / 2), (sx / 2, -sz / 2), (sx / 2, sz / 2), (-sx / 2, sz / 2)]
    return through(acc, MatFrame(M), poly, sy / 2 - b, -sy / 2 + b, b, b, b, [True] * 4, sid, topz)


def chunk(acc, M, sx, sy, sz, rng, sid=0.5, topz=0.0, cav=0.12):
    """A broken stone: the hull of a jittered box and a few loose points."""
    tb = bmesh.new()
    for cx in (-1, 1):
        for cy in (-1, 1):
            for cz in (-1, 1):
                if rng.random() < 0.25:
                    continue
                tb.verts.new(Vector((cx * sx * 0.5 * rng.uniform(0.6, 1.0), cy * sy * 0.5 * rng.uniform(0.6, 1.0),
                                     cz * sz * 0.5 * rng.uniform(0.6, 1.0))))
    for _ in range(rng.randint(3, 6)):
        tb.verts.new(Vector((rng.uniform(-0.5, 0.5) * sx, rng.uniform(-0.5, 0.5) * sy, rng.uniform(-0.5, 0.5) * sz)))
    res = bmesh.ops.convex_hull(tb, input=tb.verts[:])
    drop = list({g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)})
    if drop:
        bmesh.ops.delete(tb, geom=drop, context='VERTS')
    bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
    vm = {v: acc.v(M @ v.co) for v in tb.verts}
    for f in tb.faces:
        acc.f([vm[v] for v in f.verts], cav, sid, topz)
    tb.free()


def rot_rand(rng, tilt=0.4):
    return (Matrix.Rotation(rng.uniform(0, TAU), 4, "Z") @ Matrix.Rotation(rng.uniform(-tilt, tilt), 4, "X")
            @ Matrix.Rotation(rng.uniform(-tilt, tilt), 4, "Y"))


# ---- the work: cores, faces, openings ----------------------------------------------------------------------------------

def bite(x, y, cx, cy, depth, r, seed=0.0, p=1.1):
    dx, dy = x - cx, y - cy
    d = math.hypot(dx, dy)
    rr = r * (1.0 + 0.28 * nz(math.atan2(dy, dx) * 1.3, seed, 4.0))
    if d >= rr:
        return 0.0
    return depth * (1.0 - d / rr) ** p


def jag(x, y, seed, a1=0.32, a2=0.2, f1=0.75, f2=2.2):
    ridge = 0.5 - abs(nz(x * 3.7 + 11.0, y * 3.7 - 4.0, seed + 6.0))
    return (nz(x * f1, y * f1, seed) * a1 + nz(x * f2 + 31.7, y * f2 + 5.3, seed + 3.1) * a2 + ridge * a2 * 1.2)


def teeth(x, y, tl):
    s = 0.0
    for tx, ty, a, w in tl:
        d2 = (x - tx) ** 2 + (y - ty) ** 2
        if d2 < 9 * w * w:
            s += a * math.exp(-d2 / (w * w))
    return s


class Work:
    """One piece of masonry: H(x, y) its core's broken top, Hfull the top it was built to, zs its course joints,
    covers(x, y, z) where it stands (other work stops against it)."""

    def __init__(self, name, H, Hfull, zs, covers):
        self.name, self.H, self.Hfull, self.zs, self.covers = name, H, Hfull, zs, covers
        self.faces = []
        self.openings = []
        self.cutters = []
        self.strings = set()

    def snap(self, z):
        return min(self.zs, key=lambda q: abs(q - z))


def schedule(rng, top, strings=(), first=0.42):
    """Course joints from BASE up past top: a deep plinth course, then courses 0.36-0.56 high; thin string courses
    (0.27) at the heights asked for. Returns (joints, indices of the string courses)."""
    zs = [BASE, first]
    sidx = set()
    want = sorted(strings)
    while zs[-1] < top + 1.5:
        if want and zs[-1] + 0.5 > want[0]:
            sidx.add(len(zs) - 1)
            zs.append(zs[-1] + 0.27)
            want.pop(0)
            continue
        zs.append(zs[-1] + rng.uniform(0.36, 0.56))
    return zs, sidx


class FaceSpec:
    def __init__(self, work, F, u0, u1, start="abut", end="abut", idx=0, outer=True, plinth=False, wrap=None,
                 vrange=None, kind="wall", ivy=1.0):
        self.work, self.F, self.u0, self.u1 = work, F, u0, u1
        self.start, self.end, self.idx, self.outer, self.plinth, self.wrap = start, end, idx, outer, plinth, wrap
        self.vrange, self.kind, self.ivy = vrange, kind, ivy
        self.voids = []
        self.seed = _R.random() * 100

    def core_xy(self, u):
        p = self.F.P(u, 0.0, -D - 0.02)
        return p.x, p.y

    def topz(self, u):
        x, y = self.core_xy(u)
        return self.work.H(x, y)

    def ft(self, u):
        """Top of the facing at u: the core's top less a ragged margin where the wall is broken."""
        x, y = self.core_xy(u)
        h = self.work.H(x, y)
        broken = min(1.0, max(0.0, (self.work.Hfull(x, y) - h) / 1.0))
        m = 0.03 + broken * (0.3 + 0.55 * (0.5 + 0.5 * nz(u * 0.9, self.seed, 1.0)))
        return h - m


class Void:
    """An opening as a face sees it: jambs 2*ri apart from vb to the springing zs, a ring of voussoirs ri..re above."""

    def __init__(self, uc, vb, zs, ri, re, open_ring=False):
        self.uc, self.vb, self.zs, self.ri, self.re, self.open_ring = uc, vb, zs, ri, re, open_ring
        self.rag = None


class Block:
    __slots__ = ("a", "b", "poly", "tags", "state", "xlo", "xhi", "run")

    def __init__(self, a, b, poly, tags, state, xlo, xhi, run):
        self.a, self.b, self.poly, self.tags, self.state, self.xlo, self.xhi, self.run = a, b, poly, tags, state, xlo, xhi, run


def clip_one(a, b, za, zb, vd):
    """The part of block [a,b]x[za,zb] that the opening leaves, as (poly, tags), or None. The block lies wholly on one
    side of the opening's centre line, and wholly below or above its springing."""
    uc = vd.uc
    rect = ([(a, za), (b, za), (b, zb), (a, zb)], ["B", "R", "T", "L"])
    right = (a + b) * 0.5 > uc
    if right:
        a, b = 2 * uc - b, 2 * uc - a
    if zb <= vd.zs + 1e-6:
        e = uc - vd.ri
        if b <= e + 1e-6:
            return rect
        if a >= e - 0.07:
            return None
        poly, tags = [(a, za), (e, za), (e, zb), (a, zb)], ["B", "V", "T", "L"]
    else:
        R, c = vd.re, vd.zs

        def xl(v):
            if v >= c + R:
                return 1e9
            return uc - math.sqrt(max(0.0, R * R - (v - c) ** 2))
        if xl(za) >= b - 1e-6:
            return rect
        else:
            vs = [za + (zb - za) * i / 10.0 for i in range(11)]
            for x in (a, b):
                dx = uc - x
                if 0 <= dx < R:
                    vv = c + math.sqrt(R * R - dx * dx)
                    if za < vv < zb:
                        vs.append(vv)
            vs.sort()
            pts = []
            for v in vs:
                r = min(b, xl(v))
                if r <= a + 1e-4:
                    continue
                if not pts:
                    if v > za + 1e-6:
                        dx = uc - a
                        v0 = c + math.sqrt(max(0.0, R * R - dx * dx)) if dx < R else za
                        pts.append((a, max(za, min(v, v0))))
                    else:
                        pts.append((a, za))
                pts.append((r, v))
            if len(pts) < 2:
                return None
            pts.append((a, zb))
            pts, _ = clean(pts)
            if len(pts) < 3 or area(pts) < 0.01:
                return None
            tags = []
            n = len(pts)
            for i in range(n):
                p, q = pts[i], pts[(i + 1) % n]
                if abs(p[1] - za) < 1e-6 and abs(q[1] - za) < 1e-6:
                    tags.append("B")
                elif abs(p[0] - b) < 1e-6 and abs(q[0] - b) < 1e-6:
                    tags.append("R")
                elif abs(p[1] - zb) < 1e-6 and abs(q[1] - zb) < 1e-6:
                    tags.append("T")
                elif abs(p[0] - a) < 1e-6 and abs(q[0] - a) < 1e-6:
                    tags.append("L")
                else:
                    tags.append("A")
            poly = pts
    if right:
        n = len(poly)
        q = [(2 * uc - p[0], p[1]) for p in poly][::-1]
        sw = {"L": "R", "R": "L"}
        tg = [sw.get(tags[(n - 2 - j) % n], tags[(n - 2 - j) % n]) for j in range(n)]
        return q, tg
    return poly, tags


def clip(a, b, za, zb, voids):
    for vd in voids:
        if zb <= vd.vb + 1e-6 or za >= vd.zs + vd.re - 1e-6:
            continue
        half = vd.ri if zb <= vd.zs + 1e-6 else vd.re
        if b <= vd.uc - half - 1e-6 or a >= vd.uc + half + 1e-6:
            continue
        return clip_one(a, b, za, zb, vd)
    return [(a, za), (b, za), (b, zb), (a, zb)], ["B", "R", "T", "L"]


def free_runs(fs, v, others, rng):
    """Stretches of the face at height v not buried in other work: [(a, b, a_is_the_face_end, b_is_the_face_end)]."""
    if fs.wrap:
        lo = fs.u0 + rng.uniform(0.0, 1.0)
        hi = lo + fs.wrap
    else:
        lo, hi = fs.u0, fs.u1
    step = 0.06
    n = max(2, int(math.ceil((hi - lo) / step)))
    cov = []
    for i in range(n + 1):
        u = lo + (hi - lo) * i / n
        p = fs.F.P(u, v, -0.12)
        cov.append(any(o.covers(p.x, p.y, v) for o in others))
    if fs.wrap:
        if all(cov):
            return []
        if not any(cov):
            return [(lo, hi, False, False)]
        j = cov.index(True)
        cov = cov[j:-1] + cov[:j] + [cov[j]]
        lo = lo + (hi - lo) * j / n
        hi = lo + fs.wrap
    runs = []
    i = 0
    while i <= n:
        if cov[i]:
            i += 1
            continue
        j = i
        while j + 1 <= n and not cov[j + 1]:
            j += 1
        a = lo + (hi - lo) * i / n
        b = lo + (hi - lo) * j / n
        if i > 0:
            a -= step * 0.5
        if j < n:
            b += step * 0.5
        if b - a > 0.2:
            runs.append((a, b, i == 0 and not fs.wrap, j == n and not fs.wrap))
        i = j + 1
    return runs


def lay(fs, acc, others, rng, ivy_spots):
    """Lays the dressed stone of one face, course by course."""
    W = fs.work
    zs = W.zs
    rows = []
    kinds = []
    for k in range(len(zs) - 1):
        za, zb = zs[k], zs[k + 1]
        if fs.vrange and (za < fs.vrange[0] - 1e-6 or zb > fs.vrange[1] + 1e-6):
            rows.append([])
            kinds.append("none")
            continue
        kind = "wall"
        if k == 0 and fs.plinth:
            kind = "plinth"
        elif k in W.strings and fs.outer and fs.kind == "wall":
            kind = "string"
        kinds.append(kind)
        row = []
        runs = free_runs(fs, (za + zb) * 0.5, others, rng)
        for ri_, (ra, rb, ea, eb) in enumerate(runs):
            lo, hi, xlo, xhi = ra, rb, False, False
            for side in (0, 1):
                mode = fs.start if side == 0 else fs.end
                if not (ea if side == 0 else eb):
                    continue
                sg = 1 if side == 0 else -1
                if mode == "quoin":
                    own = (k + fs.idx) % 2 == 0 or kind == "plinth"
                    ext = 0.17 if kind == "plinth" else (0.11 if kind == "string" else 0.025)
                    if own:
                        x, ex = (lo - sg * ext, True) if side == 0 else (hi - sg * ext, True)
                    else:
                        x, ex = (lo + sg * D, False) if side == 0 else (hi + sg * D, False)
                elif mode == "free":
                    x = (lo if side == 0 else hi) + sg * rng.uniform(0.0, 0.5)
                    ex = True
                else:
                    x, ex = (lo if side == 0 else hi), False
                if side == 0:
                    lo, xlo = x, ex
                else:
                    hi, xhi = x, ex
            if hi - lo < 0.15:
                continue
            lens = (0.85, 1.5) if kind in ("string", "plinth") else (0.5, 1.25)
            cuts = [lo]
            x = lo + rng.uniform(0.25, 1.0) * lens[1]
            while x < hi - 0.25:
                cuts.append(x)
                ln = rng.uniform(*lens)
                if kind == "wall" and rng.random() < 0.12:
                    ln = rng.uniform(0.3, 0.45)
                x += ln
            cuts.append(hi)
            vds = fs.voids
            if fs.wrap:
                vds = [Void(vd.uc + m * fs.wrap, vd.vb, vd.zs, vd.ri, vd.re, vd.open_ring) for vd in fs.voids
                       for m in (-2, -1, 0, 1, 2) if lo - 3.0 < vd.uc + m * fs.wrap < hi + 3.0]
            for vd in vds:
                if zb <= vd.vb + 1e-6 or za >= vd.zs + vd.re - 1e-6:
                    continue
                if za >= vd.zs - 1e-6:
                    if lo < vd.uc < hi:
                        cuts.append(vd.uc)
                else:
                    e0, e1 = vd.uc - vd.ri, vd.uc + vd.ri
                    cuts = [c for c in cuts if not (e0 - 0.3 < c < e1 + 0.3) or c in (lo, hi)]
                    cuts += [c for c in (e0, e1) if lo + 0.05 < c < hi - 0.05]
            cuts = sorted(set(cuts))
            fixed = {lo, hi} | {vd.uc for vd in vds} | {vd.uc - vd.ri for vd in vds} | {vd.uc + vd.ri for vd in vds}
            out = [cuts[0]]
            for c in cuts[1:]:
                if c - out[-1] < 0.12:
                    if c in fixed and out[-1] not in fixed:
                        out[-1] = c
                    elif c == hi:
                        out[-1] = c
                    continue
                out.append(c)
            if out[-1] != hi and hi - out[-1] < 0.12:
                out[-1] = hi
            cuts = out
            for i in range(len(cuts) - 1):
                a, b = cuts[i], cuts[i + 1]
                if b - a < 0.06:
                    continue
                r = clip(a, b, za, zb, vds)
                if r is None:
                    continue
                poly, tags = r
                row.append(Block(a, b, poly, tags, "alive", xlo and i == 0, xhi and i == len(cuts) - 2, ri_))
        # which stones still stand
        for bl in row:
            um = (bl.a + bl.b) * 0.5
            ftm = min(fs.ft(bl.a), fs.ft(um), fs.ft(bl.b))
            if zb > ftm + 0.02:
                bl.state = "gone"
            elif zb > ftm - 0.55 and rng.random() < 0.3:
                bl.state = "gone"
            elif k >= 2 and kind == "wall" and rng.random() < (0.022 if fs.outer else 0.04):
                bl.state = "gone"
            elif (bl.xlo or bl.xhi) and fs.start == "free" and zb > 1.0 and rng.random() < 0.3:
                bl.state = "gone"
            else:
                # round a fallen arch the facing went with it, stone by stone, so no clean circle is left
                for vd in fs.voids:
                    if vd.rag is None or zb < vd.zs + 0.05:
                        continue
                    # gone wherever the core behind it was torn out, and often just beyond
                    reach = 9.0
                    pl = bl.poly
                    for p in pl + [((pl[i][0] + pl[i - 1][0]) * 0.5, (pl[i][1] + pl[i - 1][1]) * 0.5) for i in range(len(pl))]:
                        du, dv = p[0] - vd.uc, p[1] - vd.zs
                        if dv < -0.01:
                            continue
                        a = math.atan2(max(0.0, dv), du)
                        reach = min(reach, math.hypot(du, dv) - vd.rag(a))
                    if reach < 0.06 or (reach < 0.5 and rng.random() < 0.25):
                        bl.state = "gone"
        rows.append(row)

    def cover(row, a, b):
        s = 0.0
        for o in row:
            if o.state == "gone":
                continue
            s += max(0.0, min(b, o.b) - max(a, o.a))
        return s

    for k, row in enumerate(rows):
        if not row:
            continue
        za, zb = zs[k], zs[k + 1]
        kind = kinds[k]
        above = rows[k + 1] if k + 1 < len(rows) else []
        below = rows[k - 1] if k > 0 else None
        for i, bl in enumerate(row):
            if bl.state != "alive":
                continue
            left = row[i - 1] if i > 0 and abs(row[i - 1].b - bl.a) < 1e-4 and row[i - 1].run == bl.run else None
            rightn = row[i + 1] if i + 1 < len(row) and abs(row[i + 1].a - bl.b) < 1e-4 and row[i + 1].run == bl.run else None
            ex = []
            for t in bl.tags:
                if t == "V":
                    e = True
                elif t == "A":
                    e = any(vd.open_ring for vd in fs.voids)
                elif t == "L":
                    e = (left.state == "gone") if left else bl.xlo
                elif t == "R":
                    e = (rightn.state == "gone") if rightn else bl.xhi
                elif t == "T":
                    e = cover(above, bl.a, bl.b) < 0.9 * (bl.b - bl.a)
                else:
                    e = below is not None and len(below) > 0 and cover(below, bl.a, bl.b) < 0.9 * (bl.b - bl.a)
                ex.append(e)
            um = (bl.a + bl.b) * 0.5
            ftm = fs.ft(um)
            near_top = zb > ftm - 0.9
            if kind == "plinth":
                proud = 0.17 + rng.uniform(-0.01, 0.01)
                bev = [0.12 if t == "T" else 0.03 for t in bl.tags]
                tilt = (0.0, 0.0)
            elif kind == "string":
                proud = 0.11
                bev = [0.07 if t == "T" else (0.045 if t == "B" else 0.03) for t in bl.tags]
                tilt = (0.0, 0.0)
            else:
                proud = rng.uniform(0.012, 0.045)
                b0 = rng.uniform(0.025, 0.045)
                if near_top or k <= 1:
                    proud = rng.uniform(0.0, 0.07)
                    b0 = rng.uniform(0.035, 0.06)
                bev = b0
                tilt = (rng.gauss(0, 0.05 if near_top else 0.012), rng.gauss(0, 0.05 if near_top else 0.012))
            stone(acc, fs.F, bl.poly, proud, bev, D, ex, rng.random(), fs.topz(um), tilt)
    if fs.ivy > 0 and fs.kind == "wall":
        ivy_spots.append(fs)


def core_path(acc, pts, closed, tc, H, step=0.22, z0=BASE, across=None, ridge=None, sid=0.5, rough=True):
    """The rubble core: a strip along the path, tc thick, from z0 up to the jagged top H(x, y)."""
    across = across or (-1.0, -0.35, 0.35, 1.0)
    ridge = ridge or [0.0] + [0.1] * (len(across) - 2) + [0.0]
    P = [Vector((p[0], p[1])) for p in pts]
    n = len(P)
    nseg = n if closed else n - 1
    samples = []
    for i in range(nseg):
        a, b = P[i], P[(i + 1) % n]
        L = (b - a).length
        d = (b - a) / L
        nr = Vector((d.y, -d.x))
        m = max(1, math.ceil(L / step))
        for k in range(m):
            p = a + (b - a) * (k / m)
            side = nr
            if k == 0 and (closed or i > 0):
                pa = P[i - 1]
                dp = (a - pa).normalized()
                n0 = Vector((dp.y, -dp.x))
                mn = (n0 + nr).normalized()
                side = mn / max(0.35, mn.dot(nr))
            samples.append((p, side))
    if not closed:
        d = (P[-1] - P[-2]).normalized()
        samples.append((P[-1], Vector((d.y, -d.x))))
    K = len(across)
    T, BL, BR, ML, MR = [], [], [], [], []
    for p, side in samples:
        row = []
        tops = []
        for k in range(K):
            c = p + side * (tc * 0.5 * across[k])
            tops.append(max(z0 + 0.3, H(c.x, c.y) + ridge[k]))
        for k in range(K):
            ac = across[k]
            if rough and k in (0, K - 1):
                # the exposed core weathers back toward its top: its edges taper in, unevenly
                ac *= 1.0 - (0.15 + 0.25 * (0.5 + 0.5 * nz(p.x * 1.9, p.y * 1.9, 21.0 + k)))
            c = p + side * (tc * 0.5 * ac)
            lump = (nz(c.x * 4.3, c.y * 4.3, 9.0) * 0.14 + nz(c.x * 9.7, c.y * 9.7, 4.0) * 0.07) if 0 < k < K - 1 else 0.0
            row.append(acc.v(Vector((c.x, c.y, tops[k] + lump))))
        T.append(row)
        cl = p + side * (tc * 0.5 * across[0])
        cr = p + side * (tc * 0.5 * across[-1])
        BL.append(acc.v(Vector((cl.x, cl.y, z0))))
        BR.append(acc.v(Vector((cr.x, cr.y, z0))))
        if rough:
            # two rows up each side, near the top, pushed in and out: the core's flanks are rough, not sawn
            for col, k, sg, out in ((ML, 0, -1.0, cl), (MR, K - 1, 1.0, cr)):
                top = tops[k]
                za = max(z0 + 0.1, top - 1.3)
                zb = max(za + 0.05, top - 0.55)
                pair = []
                for zz, lo_, hi_ in ((za, 0.0, 0.12), (zb, -0.14, 0.1)):
                    f = 0.5 + 0.5 * nz(out.x * 2.3 + zz * 0.6, out.y * 2.3 - zz * 0.4, 33.0 + sg)
                    q = out + side * sg * (lo_ + (hi_ - lo_) * f)
                    pair.append(acc.v(Vector((q.x, q.y, zz))))
                col.append(pair)
    S = len(samples)
    rng_ = range(S) if closed else range(S - 1)
    for j in rng_:
        j2 = (j + 1) % S
        for k in range(K - 1):
            acc.f([T[j][k], T[j][k + 1], T[j2][k + 1], T[j2][k]], 0.12, sid, 0.0)
        if rough:
            acc.f([BL[j2], BL[j], ML[j][0], ML[j2][0]], 0.3, sid, 0.0)
            acc.f([ML[j2][0], ML[j][0], ML[j][1], ML[j2][1]], 0.3, sid, 0.0)
            acc.f([ML[j2][1], ML[j][1], T[j][0], T[j2][0]], 0.3, sid, 0.0)
            acc.f([BR[j], BR[j2], MR[j2][0], MR[j][0]], 0.3, sid, 0.0)
            acc.f([MR[j][0], MR[j2][0], MR[j2][1], MR[j][1]], 0.3, sid, 0.0)
            acc.f([MR[j][1], MR[j2][1], T[j2][K - 1], T[j][K - 1]], 0.3, sid, 0.0)
        else:
            acc.f([BL[j2], BL[j], T[j][0], T[j2][0]], 0.3, sid, 0.0)
            acc.f([BR[j], BR[j2], T[j2][K - 1], T[j][K - 1]], 0.3, sid, 0.0)
        acc.f([BL[j], BL[j2], BR[j2], BR[j]], 0.3, sid, 0.0)
    if not closed:
        if rough:
            acc.f([BL[0], BR[0], MR[0][0], MR[0][1]] + [T[0][k] for k in range(K - 1, -1, -1)] + [ML[0][1], ML[0][0]],
                  0.3, sid, 0.0)
            acc.f([BR[-1], BL[-1], ML[-1][0], ML[-1][1]] + [T[-1][k] for k in range(K)] + [MR[-1][1], MR[-1][0]],
                  0.3, sid, 0.0)
        else:
            acc.f([BL[0], BR[0]] + [T[0][k] for k in range(K - 1, -1, -1)], 0.3, sid, 0.0)
            acc.f([BR[-1], BL[-1]] + [T[-1][k] for k in range(K)], 0.3, sid, 0.0)


def prism(bm, F, outline, n0, n1):
    """A closed prism of the (u, v) outline from face plane n0 back to n1."""
    if area(outline) < 0:
        outline = outline[::-1]
    f = [bm.verts.new(F.P(u, v, n0)) for u, v in outline]
    b = [bm.verts.new(F.P(u, v, n1)) for u, v in outline]
    bm.faces.new(f)
    bm.faces.new(b[::-1])
    n = len(outline)
    for k in range(n):
        k2 = (k + 1) % n
        bm.faces.new([b[k], b[k2], f[k2], f[k]])


def void_outline(vd, widen=D, bottom=None, segs=40):
    vb = vd.vb if bottom is None else bottom
    pts = [(vd.uc - vd.ri - widen, vb), (vd.uc - vd.ri - widen, vd.zs)]
    for i in range(segs + 1):
        a = math.pi - math.pi * i / segs
        pts.append((vd.uc + math.cos(a) * vd.re, vd.zs + math.sin(a) * vd.re))
    pts += [(vd.uc + vd.ri + widen, vd.zs), (vd.uc + vd.ri + widen, vb)]
    pts, _ = clean(pts)
    return pts


def cut_object(ob, cutter_fns, sc):
    """Applies a boolean difference of the cutters (each a fn(bm) adding closed prisms) to ob."""
    if not cutter_fns:
        return
    cm = bmesh.new()
    for fn in cutter_fns:
        fn(cm)
    me = bpy.data.meshes.new(ob.name + "_cutter")
    cm.to_mesh(me)
    cm.free()
    co = bpy.data.objects.new(ob.name + "_cutter", me)
    sc.collection.objects.link(co)
    mod = ob.modifiers.new("cut", 'BOOLEAN')
    mod.operation = 'DIFFERENCE'
    mod.object = co
    # the Manifold solver: EXACT drops most of the keep's core when a slit's cutter meets it
    solvers = [e.identifier for e in bpy.types.BooleanModifier.bl_rna.properties['solver'].enum_items]
    mod.solver = 'MANIFOLD' if 'MANIFOLD' in solvers else 'EXACT'
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    oe = ob.evaluated_get(dg)
    nm = bpy.data.meshes.new_from_object(oe, preserve_all_data_layers=True, depsgraph=dg)
    z0 = max((v.co.z for v in ob.data.vertices), default=0.0)
    z1 = max((v.co.z for v in nm.vertices), default=0.0)
    if z1 < z0 - 0.5 or len(nm.polygons) < len(ob.data.polygons) * 0.5:
        print("WARNING: the cut lost most of", ob.name, len(ob.data.polygons), "->", len(nm.polygons))
    ob.modifiers.clear()
    old = ob.data
    ob.data = nm
    bpy.data.meshes.remove(old)
    bpy.data.objects.remove(co, do_unlink=True)
    bpy.data.meshes.remove(me)


def bm_to_object(bm, name, sc):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    return ob


def core_data(ob, H):
    """After the cut: rubble cores get their cavity and depth-below-top data from where each corner lies."""
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    uv2 = me.uv_layers.get("UV2") or me.uv_layers.new(name="UV2")
    for p in me.polygons:
        up = p.normal.z
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            h = H(co.x, co.y)
            uv.data[li].uv = (0.12 if up > 0.5 else 0.34, 0.5)
            uv2.data[li].uv = (min(1.0, max(0.0, (h - co.z) / DT)), 0.0)


class Opening:
    """An arched opening through a wall, seen from face F (n = 0 there, the far face at n = -t)."""

    def __init__(self, work, F, uc, ri, re, vb, zs, nv, t, rings=1, springers=None, sill=False, reveal=True,
                 key=0.08):
        self.work, self.F, self.uc, self.ri, self.re, self.vb, self.zs = work, F, uc, ri, re, vb, zs
        self.nv, self.t, self.rings, self.springers, self.sill, self.reveal, self.key = nv, t, rings, springers, sill, reveal, key
        self.fallen = []
        # a fallen arch tore the core out raggedly, past where its ring stood: the edge's reach beyond re, by angle
        lr = random.Random(int(abs(uc) * 1000) + int(zs * 100) + 77)
        self.rag = [lr.uniform(0.25, 0.7) if 0 < i < 10 else 0.25 for i in range(11)]

    def R(self, a):
        """How far the torn edge of a fallen arch reaches from the springing centre at angle a (0..pi)."""
        x = max(0.0, min(1.0, 1.0 - a / math.pi)) * (len(self.rag) - 1)
        i = min(len(self.rag) - 2, int(x))
        f = x - i
        return self.re + self.rag[i] * (1 - f) + self.rag[i + 1] * f

    def void(self, uc=None):
        vd = Void(self.uc if uc is None else uc, self.vb, self.zs, self.ri, self.re, self.springers is not None)
        if self.springers is not None:
            vd.rag = self.R if uc is None else (lambda a: self.R(math.pi - a))
        return vd

    def cutter(self):
        bot = self.vb if self.vb > 0.5 else BASE - 1.0
        vd = self.void()
        if self.springers is not None:
            # the fallen arch tore the core out raggedly, well past where its ring stood
            wd = D if self.reveal else 0.0
            out = [(self.uc - self.ri - wd, bot), (self.uc - self.ri - wd, self.zs)]
            for i in range(len(self.rag)):
                a = math.pi - math.pi * i / (len(self.rag) - 1)
                r = self.R(a)
                out.append((self.uc + math.cos(a) * r, self.zs + math.sin(a) * r))
            out += [(self.uc + self.ri + wd, self.zs), (self.uc + self.ri + wd, bot)]
            out, _ = clean(out)
            return lambda bm: prism(bm, self.F, out, 0.6, -self.t - 0.6)
        out = void_outline(vd, widen=D if self.reveal else 0.0, bottom=bot)
        return lambda bm: prism(bm, self.F, out, 0.6, -self.t - 0.6)

    def build(self, acc, rng):
        F, uc, ri, re, zs, t = self.F, self.uc, self.ri, self.re, self.zs, self.t
        topz = self.work.H(*F.P(uc, 0, -t / 2).xy)
        for r in range(self.rings):
            N = self.nv if r % 2 == 0 else self.nv - 1
            n0 = -t * r / self.rings
            n1 = -t * (r + 1) / self.rings
            p0 = 0.045 if r == 0 else 0.012
            p1 = 0.045 if r == self.rings - 1 else 0.012
            for k in range(N):
                th0 = math.pi - math.pi * k / N
                th1 = math.pi - math.pi * (k + 1) / N
                thm = (th0 + th1) * 0.5
                ro = re + 0.012
                if k == N // 2 and N % 2 == 1:
                    ro += self.key
                poly = [(uc + math.cos(th0) * ri, zs + math.sin(th0) * ri),
                        (uc + math.cos(thm) * ri, zs + math.sin(thm) * ri),
                        (uc + math.cos(th1) * ri, zs + math.sin(th1) * ri),
                        (uc + math.cos(th1) * ro, zs + math.sin(th1) * ro),
                        (uc + math.cos(thm) * ro, zs + math.sin(thm) * ro),
                        (uc + math.cos(th0) * ro, zs + math.sin(th0) * ro)]
                ex = [True, True, False, False, False, False]
                standing = True
                pm = F.P(uc + math.cos(thm) * (ri + re) * 0.5, 0.0, (n0 + n1) * 0.5)
                if zs + math.sin(thm) * ro > self.work.H(pm.x, pm.y) - 0.05:
                    standing = False
                if self.springers is not None:
                    ns = self.springers
                    if ns <= k < N - ns:
                        standing = False
                    elif k == ns - 1:
                        ex[2] = True
                    elif k == N - ns:
                        ex[5] = True
                if standing:
                    through(acc, F, poly, n0, n1, p0 + rng.uniform(-0.01, 0.015), p1, rng.uniform(0.03, 0.045), ex,
                            rng.random(), topz)
                elif self.springers is not None and (r == 0 or rng.random() < 0.7):
                    self.fallen.append((poly, n0 - n1, thm))
        pm = F.P(uc, 0.0, -t * 0.5)
        if self.sill and self.vb + 0.3 < self.work.H(pm.x, pm.y):
            w = ri + 0.14
            poly = [(uc - w, self.vb - 0.17), (uc + w, self.vb - 0.17), (uc + w, self.vb + 0.04), (uc - w, self.vb + 0.04)]
            through(acc, F, poly, 0.0, -t, 0.1, 0.012, [0.1, 0.03, 0.05, 0.03], [False, False, True, False],
                    rng.random(), topz)

    def reveals(self):
        """Faces for the jambs' reveals (passage walls), facing into the opening."""
        if not self.reveal or isinstance(self.F, Cyl):
            return []
        F = self.F
        o_l = F.P(self.uc - self.ri, 0, 0)
        o_r = F.P(self.uc + self.ri, 0, -self.t)
        vb = max(BASE, self.vb)
        fl = FaceSpec(self.work, Flat(o_l.xy, -F.n.xy), D, self.t - D, outer=False, vrange=(vb - 0.01, self.zs + 0.01),
                      kind="reveal", ivy=0)
        fr = FaceSpec(self.work, Flat(o_r.xy, F.n.xy), D, self.t - D, outer=False, vrange=(vb - 0.01, self.zs + 0.01),
                      kind="reveal", ivy=0)
        return [fl, fr]


def u_on(F, p):
    """Where world point p (x, y) falls along face F."""
    if isinstance(F, Flat):
        return (Vector((p[0], p[1], 0.0)) - F.o).dot(F.d)
    a = math.atan2(p[1] - F.c.y, p[0] - F.c.x)
    du = (a - F.a0) * F.sgn
    du = (du + math.pi) % TAU - math.pi
    return du * F.r


# ---- the castle ------------------------------------------------------------------------------------------------------

def rect_faces(work, pts, outer=True, plinth=True, corner="quoin"):
    """Faces round a closed loop of corners (anticlockwise from above for faces looking out, clockwise for a room)."""
    out = []
    n = len(pts)
    for i in range(n):
        a, b = Vector(pts[i]), Vector(pts[(i + 1) % n])
        L = (b - a).length
        fs = FaceSpec(work, Flat(a, (b - a) / L), 0.0, L, corner, corner, idx=i, outer=outer, plinth=plinth)
        out.append(fs)
    return out


def path_faces(work, pts, t, plinth_right=True, plinth_left=False, outer_right=True):
    """Faces down both sides of an open path wall, corners mitred: the right side runs the path's way."""
    P = [Vector(p) for p in pts]
    n = len(P)
    faces = []
    dirs = [(P[i + 1] - P[i]).normalized() for i in range(n - 1)]
    for i in range(n - 1):
        d = dirs[i]
        nr = Vector((d.y, -d.x))
        L = (P[i + 1] - P[i]).length
        # right side
        s0, s1 = 0.0, L
        m0 = m1 = "abut"
        if i > 0:
            turn = dirs[i - 1].x * d.y - dirs[i - 1].y * d.x
            ang = math.acos(max(-1.0, min(1.0, dirs[i - 1].dot(d))))
            ext = t * 0.5 * math.tan(ang * 0.5)
            s0 = -ext if turn > 0 else ext
            m0 = "quoin" if turn > 0 else "abut"
        if i < n - 2:
            turn = d.x * dirs[i + 1].y - d.y * dirs[i + 1].x
            ang = math.acos(max(-1.0, min(1.0, d.dot(dirs[i + 1]))))
            ext = t * 0.5 * math.tan(ang * 0.5)
            s1 = L + ext if turn > 0 else L - ext
            m1 = "quoin" if turn > 0 else "abut"
        o = P[i] + nr * (t * 0.5)
        faces.append(FaceSpec(work, Flat(o, d), s0, s1, m0, m1, idx=i, outer=outer_right, plinth=plinth_right))
        # left side, run backwards
        o2 = P[i + 1] - nr * (t * 0.5)
        l0, l1 = s1 - L, L + s0
        faces.append(FaceSpec(work, Flat(o2, -d), l0, l1, "abut" if m1 == "quoin" else ("quoin" if i < n - 2 else "abut"),
                              "abut" if m0 == "quoin" else ("quoin" if i > 0 else "abut"), idx=i + 1,
                              outer=not outer_right, plinth=plinth_left))
    return faces


def in_rect(x, y, x0, y0, x1, y1):
    return x0 <= x <= x1 and y0 <= y <= y1


def seg_covers(pts, t, H):
    P = [Vector(p) for p in pts]

    def cov(x, y, z):
        q = Vector((x, y))
        for i in range(len(P) - 1):
            a, b = P[i], P[i + 1]
            d = b - a
            L2 = d.length_squared
            s = max(0.0, min(1.0, (q - a).dot(d) / L2))
            if s <= 0.0 or s >= 1.0:
                # only the segment's own span, square ends
                proj = (q - a).dot(d) / L2
                if proj < -1e-3 or proj > 1 + 1e-3:
                    continue
            if (q - (a + d * s)).length <= t * 0.5 + 1e-3 and z < H(x, y) - 0.1:
                return True
        return False
    return cov


def build_all(seed=1207):
    sc = scene()
    rng = random.Random(seed)
    _R.seed(seed + 1)
    accs = {
        "ashlar": Acc("Walls_Ashlar", "Ashlar", (0.6, 0.57, 0.52, 1)),
        "core": Acc("Core_Rubble", "Rubble", (0.45, 0.42, 0.38, 1), smooth=36.0),
        "fallen": Acc("Fallen_Ashlar", "Ashlar", (0.6, 0.57, 0.52, 1)),
        "chunks": Acc("Chunks_Rubble", "Rubble", (0.45, 0.42, 0.38, 1), smooth=25.0),
        "mound": Acc("Mound_Rubble", "Mound", (0.35, 0.33, 0.28, 1), smooth=70.0),
        "flags": Acc("Court_Flags", "Flags", (0.5, 0.48, 0.44, 1)),
        "ground": Acc("Court_Ground", "Ground", (0.25, 0.3, 0.15, 1), smooth=80.0),
        "coll": Acc("Ruin_Collision", "Collision", (1, 0, 1, 1), smooth=0),
    }
    works = []
    ivy_spots = []

    # -- the keep: a tall square tower in the north-west, its south-east corner fallen in --------------------------------
    kx0, ky0, kx1, ky1, kt = -8.6, 1.4, -1.4, 8.6, 1.3
    KH = 13.3

    def keep_full(x, y):
        return KH

    ktl = [(rng.uniform(kx0, kx1), ky1 - 0.6, rng.uniform(0.4, 0.9), 0.35) for _ in range(3)]

    def keep_H(x, y):
        b = (bite(x, y, kx1 + 0.4, ky0 - 0.4, 7.2, 5.8, 1.0, 1.0) + bite(x, y, kx0, 5.2, 2.6, 2.3, 2.0)
             + bite(x, y, -3.6, ky1, 1.8, 1.8, 3.0) + bite(x, y, kx1, 6.2, 1.6, 1.6, 4.0))
        broken = min(1.0, b / 1.0)
        # where it is broken, big lumps and bays along the slope, so no long straight gable is left
        lumps = jag(x, y, 7.0, 0.75, 0.4, 0.42, 1.3) * min(1.0, b / 2.5)
        return keep_full(x, y) - b + jag(x, y, 1.0) * (0.25 + 0.75 * broken) + teeth(x, y, ktl) * broken + lumps

    kzs, kstr = schedule(rng, KH + 1.0, strings=(7.3,))
    keep = Work("keep", keep_H, keep_full, kzs,
                lambda x, y, z: (in_rect(x, y, kx0, ky0, kx1, ky1) and not in_rect(x, y, kx0 + kt, ky0 + kt, kx1 - kt, ky1 - kt)
                                 and z < keep_H(x, y) - 0.1))
    keep.strings = kstr
    kout = rect_faces(keep, [(kx0, ky0), (kx1, ky0), (kx1, ky1), (kx0, ky1)])
    kin = rect_faces(keep, [(kx0 + kt, ky0 + kt), (kx0 + kt, ky1 - kt), (kx1 - kt, ky1 - kt), (kx1 - kt, ky0 + kt)],
                     outer=False, plinth=False, corner="abut")
    keep.faces = kout + kin
    kc = kt * 0.5
    keep.path = ([(kx0 + kc, ky0 + kc), (kx1 - kc, ky0 + kc), (kx1 - kc, ky1 - kc), (kx0 + kc, ky1 - kc)], True, kt)
    # openings: the door and a window over it on the south face, slits and windows elsewhere
    fS, fE, fN, fW = kout
    keep.openings.append(Opening(keep, fS.F, u_on(fS.F, (-6.0, ky0)), 0.72, 1.12, BASE, keep.snap(2.2), 13, kt))
    keep.openings.append(Opening(keep, fS.F, u_on(fS.F, (-5.6, ky0)), 0.46, 0.8, keep.snap(8.0), keep.snap(9.3), 9, kt,
                                 sill=True))
    keep.openings.append(Opening(keep, fW.F, u_on(fW.F, (kx0, 3.6)), 0.14, 0.42, keep.snap(3.3), keep.snap(4.5), 5, kt,
                                 sill=True, key=0.05))
    keep.openings.append(Opening(keep, fW.F, u_on(fW.F, (kx0, 7.0)), 0.14, 0.42, keep.snap(7.9), keep.snap(9.1), 5, kt,
                                 sill=True, key=0.05))
    keep.openings.append(Opening(keep, fN.F, u_on(fN.F, (-5.4, ky1)), 0.46, 0.8, keep.snap(8.4), keep.snap(9.7), 9, kt,
                                 sill=True))
    keep.openings.append(Opening(keep, fE.F, u_on(fE.F, (kx1, 7.2)), 0.14, 0.42, keep.snap(5.4), keep.snap(6.6), 5, kt,
                                 sill=True, key=0.05))
    works.append(keep)

    # -- the gatehouse: a deep block across the south wall, its arch facing the glade ---------------------------------------
    gx0, gy0, gx1, gy1 = -3.1, -7.8, 3.5, -4.6
    GH = 8.4

    def gate_full(x, y):
        return GH

    gtl = [(rng.uniform(1.0, 3.4), rng.uniform(gy0, gy1), rng.uniform(0.4, 1.0), 0.3) for _ in range(4)]

    def gate_H(x, y):
        b = bite(x, y, gx1 + 0.5, -6.2, 3.6, 4.2, 5.0, 1.2) + bite(x, y, gx0 - 0.3, gy1 + 0.3, 1.6, 1.8, 6.0)
        broken = min(1.0, b / 1.0)
        return GH - b + jag(x, y, 2.0) * (0.15 + 0.85 * broken) + teeth(x, y, gtl) * broken

    gzs, gstr = schedule(rng, GH + 1.0, strings=(6.1,))
    gate = Work("gate", gate_H, gate_full, gzs, lambda x, y, z: in_rect(x, y, gx0, gy0, gx1, gy1) and z < gate_H(x, y) - 0.1)
    gate.strings = gstr
    gfaces = rect_faces(gate, [(gx0, gy0), (gx1, gy0), (gx1, gy1), (gx0, gy1)])
    gate.faces = gfaces
    gate.path = ([(gx0 + D, (gy0 + gy1) / 2), (gx1 - D, (gy0 + gy1) / 2)], False, gy1 - gy0)
    gS = gfaces[0]
    gate_arch = Opening(gate, gS.F, u_on(gS.F, (0.2, gy0)), 1.5, 2.08, BASE, gate.snap(2.8), 17, gy1 - gy0, rings=3,
                        key=0.12)
    gate.openings.append(gate_arch)
    gate.openings.append(Opening(gate, gS.F, u_on(gS.F, (-1.9, gy0)), 0.14, 0.42, gate.snap(4.6), gate.snap(5.6), 5,
                                 gy1 - gy0, sill=True, key=0.05, reveal=False))
    works.append(gate)

    # -- towers -------------------------------------------------------------------------------------------------------------
    def tower(name, c, ro, t, Hf, lo_ang, lo_depth, lo_width, seed, extra=None):
        cx, cy = c

        def full(x, y):
            return Hf + 1.2

        def H(x, y):
            a = math.atan2(y - cy, x - cx)
            dd = (a - lo_ang + math.pi) % TAU - math.pi
            b = lo_depth * max(0.0, 1.0 - abs(dd) / lo_width) ** 0.9
            if extra:
                b += extra(a)
            return Hf - b + jag(x, y, seed, 0.4, 0.24)

        zs, _ = schedule(rng, Hf + 1.0)
        ri = ro - t

        def cov(x, y, z):
            r = math.hypot(x - cx, y - cy)
            return ri - 0.02 <= r <= ro + 0.02 and z < H(x, y) - 0.1
        w = Work(name, H, full, zs, cov)
        w.faces = [FaceSpec(w, Cyl(c, ro, 0.0, 1), 0.0, 0.0, wrap=TAU * ro, plinth=True),
                   FaceSpec(w, Cyl(c, ri, 0.0, -1), 0.0, 0.0, wrap=TAU * ri, outer=False)]
        rm = ro - t * 0.5
        w.path = ([(cx + math.cos(TAU * i / 64) * rm, cy + math.sin(TAU * i / 64) * rm) for i in range(64)], True, t)
        w.c, w.ro, w.ri = c, ro, ri
        return w

    ne = tower("ne", (9.0, 7.0), 2.75, 1.1, 9.6, math.radians(215), 7.6, 1.9, 3.0,
               extra=lambda a: 1.4 * max(0.0, 1.0 - abs((a - 1.75 + math.pi) % TAU - math.pi) / 0.4))
    nef = ne.faces[0]
    for ang, sill in ((-0.45, 4.3), (1.15, 6.6)):
        ne.openings.append(Opening(ne, nef.F, ang * ne.ro, 0.13, 0.4, ne.snap(sill), ne.snap(sill + 1.1), 5,
                                   1.1, sill=True, key=0.05, reveal=False))
    works.append(ne)
    sw = tower("sw", (-8.6, -6.4), 2.2, 1.0, 5.4, math.radians(40), 3.4, 1.3, 4.0)
    works.append(sw)

    # -- curtain walls ------------------------------------------------------------------------------------------------------
    def curtain(name, pts, t, Hf, bites, seed, tl=()):
        def full(x, y):
            return Hf + 1.2

        def H(x, y):
            b = sum(bite(x, y, bx, by, bd, br, seed + i, bp) for i, (bx, by, bd, br, bp) in enumerate(bites))
            return max(GROUND + 0.3, Hf - b + jag(x, y, seed) * 1.15 + teeth(x, y, tl))

        zs, _ = schedule(rng, Hf + 1.0)
        w = Work(name, H, full, zs, None)
        w.covers = seg_covers(pts, t, H)
        w.faces = path_faces(w, pts, t)
        w.path = (pts, False, t)
        return w

    s1 = curtain("s1", [(-6.9, -6.2), (-2.7, -6.2)], 1.2, 5.6,
                 [(-5.6, -6.2, 2.6, 1.6, 1.2), (-7.4, -6.2, 1.6, 1.6, 1.0)], 11.0)
    works.append(s1)
    s2 = curtain("s2", [(3.1, -6.2), (9.0, -6.2), (9.0, 4.85)], 1.2, 5.0,
                 [(6.4, -6.2, 3.0, 2.6, 1.1), (9.0, -0.4, 4.5, 4.1, 0.9), (4.0, -6.2, 1.9, 1.3, 1.0)], 12.0,
                 tl=[(9.0, -2.6, 0.7, 0.35), (9.0, 2.3, 0.6, 0.3)])
    s2f = s2.faces[0]
    s2arch = Opening(s2, s2f.F, u_on(s2f.F, (6.4, -6.2)), 1.1, 1.52, BASE, s2.snap(2.3), 13, 1.2, springers=2)
    s2.openings.append(s2arch)
    # nothing of the wall is left hanging over the fallen arch: there the top comes down below the torn edge
    s2_tab = sorted((s2arch.R(math.pi * i / 120) * math.cos(math.pi * i / 120),
                     s2arch.R(math.pi * i / 120) * math.sin(math.pi * i / 120)) for i in range(121))
    s2_H0 = s2.H

    def s2_H(x, y):
        h = s2_H0(x, y)
        du = x - 6.4
        if not (-7.0 < y < -5.4) or du <= s2_tab[0][0] or du >= s2_tab[-1][0]:
            return h
        j = bisect.bisect_left(s2_tab, (du, -1.0))
        (u0, z0), (u1, z1) = s2_tab[max(0, j - 1)], s2_tab[min(len(s2_tab) - 1, j)]
        zh = z0 + (z1 - z0) * ((du - u0) / (u1 - u0) if u1 > u0 else 0.0)
        return min(h, s2arch.zs + 0.9 * zh)
    s2.H = s2_H
    works.append(s2)
    cw = curtain("w", [(-8.0, 2.0), (-8.0, -4.75)], 1.2, 5.2,
                 [(-8.0, -1.6, 3.4, 2.3, 1.0), (-8.0, -4.2, 1.0, 1.4, 1.0)], 13.0)
    works.append(cw)
    cn = curtain("n", [(6.85, 7.6), (-2.0, 7.6)], 1.2, 5.8, [(2.4, 7.6, 2.6, 2.1, 1.1)], 14.0)
    works.append(cn)

    # -- voids onto faces, reveals, cutters ------------------------------------------------------------------------------
    for w in works:
        extra_faces = []
        for op in w.openings:
            cpt = op.F.P(op.uc, 0.0, 0.0)
            far = op.F.P(op.uc, 0.0, -op.t)
            for fs in w.faces:
                if fs.F is op.F:
                    fs.voids.append(op.void())
                    continue
                if isinstance(fs.F, Flat) and isinstance(op.F, Flat):
                    if abs(fs.F.n.dot(op.F.n) + 1.0) < 1e-3 and abs((far - fs.F.o).dot(fs.F.n)) < 0.05:
                        fs.voids.append(op.void(u_on(fs.F, far.xy)))
                elif isinstance(fs.F, Cyl) and isinstance(op.F, Cyl) and fs.F.sgn == -1:
                    fs.voids.append(Void(u_on(fs.F, far.xy), op.vb, op.zs, op.ri * fs.F.r / op.F.r,
                                         op.re * fs.F.r / op.F.r))
            extra_faces += op.reveals()
            w.cutters.append(op.cutter())
        w.faces += extra_faces

    # -- lay the stone ----------------------------------------------------------------------------------------------------
    for w in works:
        others = [o for o in works if o is not w]
        for fs in w.faces:
            lay(fs, accs["ashlar"], others, rng, ivy_spots)
        for op in w.openings:
            op.build(accs["ashlar"], rng)
    print("ashlar tris", accs["ashlar"].tris())

    # -- the rubble cores, cut by the openings ----------------------------------------------------------------------------
    core_obs = []
    coll_obs = []
    for w in works:
        pts, closed, t = w.path
        tc = t - 2 * D
        bm = bmesh.new()
        ca = Acc.__new__(Acc)
        ca.bm = bm
        ca.uv = bm.loops.layers.uv.new("UVMap")
        ca.uv2 = bm.loops.layers.uv.new("UV2")
        across = None
        if tc > 1.5:
            across = (-1.0, -0.66, -0.33, 0.0, 0.33, 0.66, 1.0)
        core_path(ca, pts, closed, tc, w.H, across=across)
        ob = bm_to_object(bm, "core_" + w.name, sc)
        cut_object(ob, w.cutters, sc)
        core_data(ob, w.H)
        core_obs.append(ob)
        # the collision: the wall's whole thickness, coarse
        bm = bmesh.new()
        ca = Acc.__new__(Acc)
        ca.bm = bm
        ca.uv = bm.loops.layers.uv.new("UVMap")
        ca.uv2 = bm.loops.layers.uv.new("UV2")
        core_path(ca, pts, closed, t, lambda x, y, H=w.H: H(x, y) - 0.15, step=0.7, across=(-1.0, 1.0),
                  ridge=(0.0, 0.0), rough=False)
        ob = bm_to_object(bm, "coll_" + w.name, sc)
        cut_object(ob, [op.cutter() for op in w.openings if op.vb < 0.5], sc)
        coll_obs.append(ob)

    # -- rubble heaps, fallen stones, the court ---------------------------------------------------------------------------
    heaps = rubble(accs, works, rng, ivy_spots)
    court(accs, works, rng, heaps)
    for w in works:
        for op in w.openings:
            for poly, depth, thm in op.fallen:
                cu = sum(p[0] for p in poly) / len(poly)
                cv = sum(p[1] for p in poly) / len(poly)
                lp = [(p[0] - cu, p[1] - cv) for p in poly]
                side = rng.choice((-1, 1))
                p2 = op.F.P(op.uc + rng.uniform(-1.6, 1.6), 0.0, side * rng.uniform(0.6, 2.6) - (op.t / 2 if side < 0 else -0.3))
                M = (Matrix.Translation((p2.x, p2.y, GROUND + 0.1)) @ Matrix.Rotation(rng.uniform(0, TAU), 4, "Z")
                     @ Matrix.Rotation(rng.uniform(-0.25, 0.25), 4, "X") @ Matrix.Rotation(rng.uniform(0, TAU), 4, "Y"))
                through(accs["fallen"], MatFrame(M), lp, depth * 0.5, -depth * 0.5, 0.03, 0.03, 0.04, [True] * len(lp),
                        rng.random(), GROUND + 4.0)
    trims(accs, works, rng)
    crown(accs["chunks"], works, rng)

    made = []
    for key in ("ashlar", "fallen", "chunks", "mound", "flags", "ground"):
        if accs[key].bm.faces:
            made.append(finish(accs[key], sc))
        else:
            accs[key].bm.free()
    # join the cores into one mesh
    made.append(join(core_obs, "Core_Rubble", sc, mat("Rubble", (0.45, 0.42, 0.38, 1)), 36.0))
    # collision: walls, floor, heaps
    cbm = accs["coll"].bm
    floor_box(cbm)
    for (hx, hy, rx, ry, hh, rot) in heaps:
        mound_mesh(cbm, None, hx, hy, rx * 0.9, ry * 0.9, hh * 0.85, rot, None, segs=10, rings=4)
    cob = finish(accs["coll"], sc)
    made.append(join(coll_obs + [cob], "Ruin_Collision", sc, mat("Collision", (1, 0, 1, 1)), 0))
    made.append(ivy(sc, rng, ivy_spots))
    tot = 0
    for o in made:
        n = sum(len(p.vertices) - 2 for p in o.data.polygons)
        tot += n
        print("  %-18s %7d tris" % (o.name, n))
    print("TOTAL TRIS", tot, "(collision included)")
    return made


def join(obs, name, sc, material, smooth):
    bm = bmesh.new()
    for o in obs:
        bm.from_mesh(o.data)
    for o in obs:
        me = o.data
        bpy.data.objects.remove(o, do_unlink=True)
        if me.users == 0:
            bpy.data.meshes.remove(me)
    ngons = [f for f in bm.faces if len(f.verts) > 4]
    if ngons:
        bmesh.ops.triangulate(bm, faces=ngons, quad_method='BEAUTY', ngon_method='BEAUTY')
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.validate(clean_customdata=False)    # a concave end cap can triangulate into a doubled face
    me.materials.clear()
    me.materials.append(material)
    if smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.set_sharp_from_angle(angle=math.radians(smooth))
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    return ob


# ---- trims: corbel tables and merlons ----------------------------------------------------------------------------------

def merlons(acc, F, u_a, u_b, z, rng, front=0.3, back=-0.3, heights=None, width=0.85, gap=0.55, topz_fn=None):
    u = u_a
    i = 0
    while u + width <= u_b + 1e-6:
        h = heights[i % len(heights)] if heights else rng.choice((1.35, 1.1, 0.75, 0.45))
        zz = z
        top = z + h
        while zz < top - 0.12:
            ch = min(rng.uniform(0.34, 0.46), top - zz)
            if ch < 0.15:
                break
            last = zz + ch >= top - 0.12
            # one stone a course (now and then two), a weathered cap on a merlon that stands whole
            cuts = [u, u + width] if rng.random() < 0.75 else [u, u + width * rng.uniform(0.4, 0.6), u + width]
            for j in range(len(cuts) - 1):
                if last and h < 1.0 and len(cuts) > 2 and rng.random() < 0.5:
                    continue
                poly = [(cuts[j], zz), (cuts[j + 1], zz), (cuts[j + 1], zz + ch), (cuts[j], zz + ch)]
                capped = last and h >= 1.0
                bev = [0.03, 0.05, 0.13 if capped else 0.05, 0.05]
                ex = 0.04 if capped else 0.0
                through(acc, F, [(poly[0][0] - ex, poly[0][1]), (poly[1][0] + ex, poly[1][1]), (poly[2][0] + ex, poly[2][1]),
                                 (poly[3][0] - ex, poly[3][1])], front - 0.035 + ex, back + 0.035 - ex, 0.035, 0.035, bev,
                        [True] * 4, rng.random(), top + 1.5)
            zz += ch
        u += width + gap
        i += 1


def corbel_table(acc, F, u_a, u_b, z, rng, topz):
    u = u_a
    while u + 0.3 <= u_b:
        poly = [(u, z), (u + 0.3, z), (u + 0.3, z + 0.38), (u, z + 0.38)]
        stone(acc, F, poly, 0.3, [0.24, 0.03, 0.02, 0.03], D, [False, True, False, True], rng.random(), topz)
        u += 0.62
    # the oversailing course above the corbels
    u = u_a - 0.1
    while u < u_b:
        ln = min(rng.uniform(0.8, 1.3), u_b + 0.1 - u)
        if ln > 0.2:
            poly = [(u, z + 0.38), (u + ln, z + 0.38), (u + ln, z + 0.7), (u, z + 0.7)]
            stone(acc, F, poly, 0.33, [0.05, 0.03, 0.08, 0.03], D, [True, False, True, False], rng.random(), topz)
        u += ln


def trims(accs, works, rng):
    acc = accs["ashlar"]
    by = {w.name: w for w in works}
    keep = by["keep"]
    fS, fE, fN, fW = keep.faces[:4]
    # the keep's north-west corner keeps its corbel table and a few merlons
    zc = 12.6
    corbel_table(acc, fN.F, fN.u1 - 3.4, fN.u1 + 0.02, zc, rng, 13.2)
    corbel_table(acc, fW.F, -0.02, 2.6, zc, rng, 13.2)
    merlons(acc, fN.F, fN.u1 - 3.1, fN.u1 + 0.3, zc + 0.7, rng, 0.33, -0.25, heights=(1.25, 0.55, 1.4))
    merlons(acc, fW.F, 0.3, 2.4, zc + 0.7, rng, 0.33, -0.25, heights=(0.95, 1.3))
    # the gatehouse's parapet over the arch, broken toward the east
    gate = by["gate"]
    gS, gE, gN, gW = gate.faces[:4]
    corbel_table(acc, gS.F, -0.02, 3.4, 7.62, rng, 8.6)
    merlons(acc, gS.F, 0.15, 3.4, 8.32, rng, 0.33, -0.3, heights=(1.3, 0.8, 1.45))
    corbel_table(acc, gW.F, 1.9, 3.22, 7.62, rng, 8.6)
    merlons(acc, gW.F, 2.3, 3.2, 8.32, rng, 0.33, -0.3, heights=(1.1,))
    # the north-east tower's high side
    ne = by["ne"]
    nf = ne.faces[0]
    for k, ang in enumerate((0.05, 0.5, 0.95)):
        u = ang * ne.ro
        h = (1.3, 0.85, 1.2)[k]
        merlons(acc, nf.F, u, u + 0.85, 9.55 + jag(ang, 0, 9.0, 0.1, 0.05), rng, 0.05, -0.55, heights=(h,))


# ---- rubble -------------------------------------------------------------------------------------------------------------

def crown(acc, works, rng):
    """Broken stones lodged all along every broken top, so the break reads chunky against the sky."""
    for w in works:
        holes = []
        for op in w.openings:
            c = op.F.P(op.uc, 0.0, -op.t * 0.5)
            holes.append((c.x, c.y, op.re + 0.45, op.zs + op.re + 0.9))
        pts, closed, t = w.path
        tc = t - 2 * D
        P = [Vector(p) for p in pts]
        n = len(P)
        for i in range(n if closed else n - 1):
            a, b = P[i], P[(i + 1) % n]
            L = (b - a).length
            d = (b - a) / L
            nr = Vector((d.y, -d.x))
            yaw = math.atan2(d.y, d.x)
            s = rng.uniform(0.0, 0.3)
            while s < L:
                p = a + d * s
                br = w.Hfull(p.x, p.y) - w.H(p.x, p.y)
                # how steeply the break runs here: stones only lodge where it is gentle enough to hold them
                sl = (w.H(p.x + d.x * 0.35, p.y + d.y * 0.35) - w.H(p.x - d.x * 0.35, p.y - d.y * 0.35)) / 0.7
                slope = abs(sl)
                if br > 0.3 and slope < 1.7:
                    for _ in range(rng.randint(1, 2)):
                        q = p + nr * (rng.uniform(-0.35, 0.35) * tc)
                        z = w.H(q.x, q.y)
                        if any(math.hypot(q.x - hx, q.y - hy) < hr and z < hz for hx, hy, hr, hz in holes):
                            continue
                        sz = rng.uniform(0.24, 0.42) * (1.0 + 0.2 * min(1.0, br / 3.0))
                        # the lowest of the top across the wall here (along it, the stone is pitched to the slope)
                        z = min(w.H(q.x + dx, q.y + dy) for dx, dy in
                                ((0, 0), (nr.x * 0.22, nr.y * 0.22), (-nr.x * 0.22, -nr.y * 0.22)))
                        # lying along the wall, tipped a little, sunk well into the core
                        M = (Matrix.Translation((q.x, q.y, z - sz * rng.uniform(0.02, 0.18)))
                             @ Matrix.Rotation(yaw + rng.gauss(0.0, 0.2), 4, "Z")
                             @ Matrix.Rotation(rng.uniform(-0.22, 0.22), 4, "X")
                             @ Matrix.Rotation(-math.atan(sl) * 0.8 + rng.uniform(-0.18, 0.18), 4, "Y"))
                        chunk(acc, M, sz * rng.uniform(1.1, 1.6), sz * rng.uniform(0.85, 1.1), sz * rng.uniform(0.75, 0.95), rng,
                              rng.random(), z + 2.5)
                s += rng.uniform(0.3, 0.55)


def mound_h(x, y, hx, hy, rx, ry, hh, rot, seed=0.0):
    c, s = math.cos(rot), math.sin(rot)
    lx, ly = (x - hx) * c + (y - hy) * s, -(x - hx) * s + (y - hy) * c
    d = math.hypot(lx / rx, ly / ry)
    d *= 1.0 + 0.18 * nz(math.atan2(ly, lx) * 1.5, seed, 7.0)
    if d >= 1.0:
        return 0.0
    return hh * (1.0 - d * d) ** 0.85 * (1.0 + 0.12 * nz(x * 1.7, y * 1.7, seed))


def mound_mesh(bm, acc, hx, hy, rx, ry, hh, rot, seed, segs=16, rings=5):
    """An earthy heap: a dome over a ragged outline, sunk at the rim."""
    c, s = math.cos(rot), math.sin(rot)
    sd = seed or 0.0
    rows = []
    for i in range(rings + 1):
        t = i / rings
        row = []
        for j in range(segs):
            a = TAU * j / segs
            rr = 1.08 * t
            lx, ly = math.cos(a) * rr * rx, math.sin(a) * rr * ry
            x, y = hx + lx * c - ly * s, hy + lx * s + ly * c
            z = GROUND - 0.12 + mound_h(x, y, hx, hy, rx, ry, hh, rot, sd) + 0.04 * nz(x * 4.0, y * 4.0, sd + 2)
            if i == rings:
                z = GROUND - 0.15
            row.append(Vector((x, y, z)))
        rows.append(row)
    top = Vector((hx, hy, GROUND - 0.12 + mound_h(hx, hy, hx, hy, rx, ry, hh, rot, sd)))
    if acc is not None:
        vt = acc.v(top)
        vr = [[acc.v(p) for p in row] for row in rows]
        for j in range(segs):
            j2 = (j + 1) % segs
            acc.f([vt, vr[0][j], vr[0][j2]], 0.2, 0.5, GROUND)
            for i in range(rings):
                acc.f([vr[i][j], vr[i + 1][j], vr[i + 1][j2], vr[i][j2]], 0.2 + 0.2 * (i / rings), 0.5, GROUND)
    else:
        vt = bm.verts.new(top)
        vr = [[bm.verts.new(p) for p in row] for row in rows]
        for j in range(segs):
            j2 = (j + 1) % segs
            bm.faces.new([vt, vr[0][j], vr[0][j2]])
            for i in range(rings):
                bm.faces.new([vr[i][j], vr[i + 1][j], vr[i + 1][j2], vr[i][j2]])


def rubble(accs, works, rng, ivy_spots):
    """Heaps under every collapse, on both sides of the wall, and stones fallen all along the wall feet."""
    heaps = []
    by = {w.name: w for w in works}

    def heap(x, y, rx, ry, hh, rot, nstones, blockfrac=0.4):
        seed = rng.uniform(0, 50)
        heaps.append((x, y, rx, ry, hh, rot))
        mound_mesh(None, accs["mound"], x, y, rx, ry, hh, rot, seed)
        for _ in range(nstones):
            a = rng.uniform(0, TAU)
            d = math.sqrt(rng.random()) * 1.15
            c, s = math.cos(rot), math.sin(rot)
            lx, ly = math.cos(a) * d * rx, math.sin(a) * d * ry
            px, py = x + lx * c - ly * s, y + lx * s + ly * c
            zz = GROUND - 0.12 + mound_h(px, py, x, y, rx, ry, hh, rot, seed)
            sz = rng.uniform(0.22, 0.5) * (1.15 - 0.4 * d)
            M = Matrix.Translation((px, py, zz + sz * 0.15)) @ rot_rand(rng, 0.5)
            if rng.random() < blockfrac:
                cbox(accs["fallen"], M, sz * rng.uniform(1.4, 2.0), sz * rng.uniform(0.9, 1.2), sz * rng.uniform(0.8, 1.0),
                     0.035, rng.random(), zz + 4.0)
            else:
                chunk(accs["chunks"], M, sz * rng.uniform(1.0, 1.6), sz * rng.uniform(0.8, 1.3), sz * rng.uniform(0.6, 1.0),
                      rng, rng.random(), zz + 4.0)

    # the big heaps: where each wall has fallen, on both sides
    big = [
        # keep's fallen south-east corner: out into the court and inside the keep
        (-0.6, 0.4, 3.0, 2.2, 1.0, 0.5, 60), (-3.4, 0.1, 1.9, 1.3, 0.7, 0.1, 28), (-3.0, 3.6, 1.6, 1.5, 0.85, 0.3, 26),
        (-0.4, 3.4, 1.5, 2.0, 0.75, 1.3, 24),
        # the collapsed arch in the south wall: outside toward the glade and in the court
        (6.3, -7.6, 2.2, 1.2, 0.75, 0.1, 34), (6.1, -4.7, 1.8, 1.0, 0.55, -0.2, 22),
        # the east breach
        (10.3, -0.6, 1.4, 3.0, 0.8, 0.15, 32), (7.7, -0.3, 1.2, 2.6, 0.65, -0.1, 24),
        # west curtain's gap
        (-9.4, -1.6, 1.2, 2.0, 0.6, 0.0, 18), (-6.7, -1.5, 1.1, 1.8, 0.55, 0.1, 16),
        # north wall's bite
        (2.4, 8.8, 1.8, 1.0, 0.55, 0.0, 16), (2.6, 6.4, 1.6, 0.9, 0.45, 0.1, 14),
        # the north-east tower's broken courtyard side
        (6.8, 5.2, 1.4, 1.1, 0.6, 0.7, 18),
        # the gatehouse's broken east shoulder
        (4.4, -8.6, 1.4, 0.9, 0.45, 0.3, 14), (4.0, -4.2, 1.2, 0.8, 0.4, 0.0, 10),
        # south-west tower's low side and the s1 notch
        (-6.4, -4.4, 1.3, 1.0, 0.5, 0.6, 14), (-5.6, -7.5, 1.3, 0.8, 0.4, 0.0, 10),
        # a heap in the open court
        (1.6, 2.2, 1.2, 0.9, 0.35, 0.4, 10),
    ]
    for x, y, rx, ry, hh, rot, n in big:
        heap(x, y, rx, ry, hh, rot, n)
    # stones along every wall foot
    for w in works:
        for fs in w.faces:
            if fs.kind != "wall" or fs.wrap and fs.F.sgn < 0 and w.ri < 1.4:
                continue
            L = (fs.wrap or (fs.u1 - fs.u0))
            u = fs.u0
            while u < fs.u0 + L:
                u += rng.uniform(0.7, 1.6)
                p = fs.F.P(u, 0, rng.uniform(0.25, 1.1))
                if any(o.covers(p.x, p.y, 0.5) for o in works):
                    continue
                if math.hypot(p.x - 0.2, p.y + 6.2) < 2.4:      # keep the gate passage clear
                    continue
                broken = max(0.0, w.Hfull(p.x, p.y) - w.H(*fs.F.P(u, 0, -0.6).xy))
                n = rng.randint(0, 2) + (2 if broken > 2.0 else 0)
                for _ in range(n):
                    q = fs.F.P(u + rng.uniform(-0.4, 0.4), 0, rng.uniform(0.2, 1.3))
                    sz = rng.uniform(0.2, 0.42)
                    M = Matrix.Translation((q.x, q.y, GROUND + sz * 0.12)) @ rot_rand(rng, 0.35)
                    if rng.random() < 0.45:
                        cbox(accs["fallen"], M, sz * 1.7, sz * 1.1, sz * 0.9, 0.035, rng.random(), GROUND + 4.0)
                    else:
                        chunk(accs["chunks"], M, sz * 1.4, sz * 1.1, sz * 0.8, rng, rng.random(), GROUND + 4.0)
                if broken > 1.5 and rng.random() < 0.35:
                    q = fs.F.P(u, 0, rng.uniform(0.5, 0.9))
                    heap(q.x, q.y, rng.uniform(0.7, 1.1), rng.uniform(0.5, 0.8), rng.uniform(0.3, 0.45),
                         math.atan2(fs.F.d.y, fs.F.d.x) if isinstance(fs.F, Flat) else rng.uniform(0, 3), 6)
    return heaps


# ---- the court: flagstones over moss, a choked well, a fallen column ---------------------------------------------------

def in_court(x, y):
    if not (-7.35 < x < 8.35 and -5.55 < y < 6.95):
        return False
    if x < -1.35 and y > 1.35:
        return False
    if math.hypot(x - 9.0, y - 7.0) < 2.8 or math.hypot(x + 8.6, y + 6.4) < 2.25:
        return False
    if -3.15 < x < 3.55 and y < -4.55:
        return False
    return True


def in_paving(x, y):
    if in_court(x, y):
        return True
    return -1.28 < x < 1.68 and -9.0 < y < -4.4     # the gate passage and a stretch of road beyond it


def floor_box(bm):
    """Collision for the court and the passage: a thin slab at the flagstones' height."""
    for x0, y0, x1, y1 in ((-7.4, -5.6, 8.4, 7.0), (-1.3, -9.0, 1.7, -4.5), (-7.4, 1.3, -1.3, 7.0)):
        z0, z1 = GROUND - 0.2, GROUND + 0.08
        vs = [bm.verts.new(p) for p in ((x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                                        (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1))]
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            bm.faces.new([vs[i] for i in f])


def split_poly(poly, px, py, nx, ny):
    """Cuts a convex polygon by the line through (px, py) with normal (nx, ny): (front part, back part)."""
    def side(p):
        return (p[0] - px) * nx + (p[1] - py) * ny
    A, B = [], []
    n = len(poly)
    for i in range(n):
        p, q = poly[i], poly[(i + 1) % n]
        sp, sq = side(p), side(q)
        if sp >= 0:
            A.append(p)
        if sp <= 0:
            B.append(p)
        if (sp > 0 > sq) or (sp < 0 < sq):
            t = sp / (sp - sq)
            x = (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)
            A.append(x)
            B.append(x)
    return A, B


def court(accs, works, rng, heaps):
    acc = accs["flags"]
    seed = rng.uniform(0, 50)

    def near_heap(x, y):
        return max((mound_h(x, y, *h) for h in heaps), default=0.0)

    # the moss and earth beneath
    g = accs["ground"]
    cell = 0.5
    xs = [(-7.6 + i * cell) for i in range(int(16.2 / cell) + 1)]
    ys = [(-9.2 + j * cell) for j in range(int(16.4 / cell) + 1)]
    grid = {}

    def gz(x, y):
        return GROUND + 0.05 + 0.014 * nz(x * 0.9, y * 0.9, seed) + 0.008 * nz(x * 3.1, y * 3.1, seed + 1)
    for i, x in enumerate(xs):
        for j, y in enumerate(ys):
            grid[i, j] = g.v(Vector((x, y, gz(x, y))))
    for i in range(len(xs) - 1):
        for j in range(len(ys) - 1):
            cx, cy = xs[i] + cell / 2, ys[j] + cell / 2
            if not (in_paving(cx, cy) or (-7.4 < cx < -2.6 and 2.6 < cy < 7.4) or
                    any(in_paving(cx + dx, cy + dy) for dx in (-0.6, 0.6) for dy in (-0.6, 0.6))):
                continue
            g.f([grid[i, j], grid[i + 1, j], grid[i + 1, j + 1], grid[i, j + 1]], 0.3, 0.5, GROUND)

    # flagstones in rows, east-west
    y = -9.0
    while y < 6.95:
        depth = rng.uniform(0.55, 0.95)
        x = -7.4 + rng.uniform(-0.4, 0.0)
        while x < 8.4:
            w = rng.uniform(0.5, 1.2)
            gap = rng.uniform(0.025, 0.05)
            cx, cy = x + w / 2, y + depth / 2
            x += w
            if not in_paving(cx, cy) or not in_paving(cx - w * 0.4, cy) or not in_paving(cx + w * 0.4, cy):
                continue
            nh = near_heap(cx, cy)
            # missing where the heaps lie, toward the walls, and in patches
            edge = min(abs(cx + 7.4), abs(cx - 8.4), abs(cy + 5.6), abs(cy - 7.0))
            pm = 0.06 + 0.35 * max(0.0, 1.0 - edge / 1.6) + 0.3 * max(0.0, nz(cx * 0.35, cy * 0.35, seed + 4))
            if abs(cx - 0.2) < 1.5 and cy < -4.0:
                pm = 0.04
            if nh > 0.12 or rng.random() < pm:
                continue
            j = lambda: rng.uniform(-0.04, 0.04)
            h = gap / 2
            poly = [(cx - w / 2 + h + j(), cy - depth / 2 + h + j()), (cx + w / 2 - h + j(), cy - depth / 2 + h + j()),
                    (cx + w / 2 - h + j(), cy + depth / 2 - h + j()), (cx - w / 2 + h + j(), cy + depth / 2 - h + j())]
            ztop = GROUND + 0.085 + rng.uniform(-0.02, 0.02)
            pieces = [poly]
            if rng.random() < 0.22:
                a = rng.uniform(0, math.pi)
                A, B = split_poly(poly, cx + rng.uniform(-0.1, 0.1), cy + rng.uniform(-0.1, 0.1), math.cos(a), math.sin(a))
                pieces = [p for p in (A, B) if len(p) >= 3]
                pieces = [[(q[0] + math.cos(a) * 0.02 * (1 if k == 0 else -1), q[1] + math.sin(a) * 0.02 * (1 if k == 0 else -1))
                           for q in p] for k, p in enumerate(pieces)]
            for pc in pieces:
                if area(pc) < 0:
                    pc = pc[::-1]
                px = sum(q[0] for q in pc) / len(pc)
                py = sum(q[1] for q in pc) / len(pc)
                tl = 0.06 if len(pieces) > 1 else 0.025
                drop = rng.uniform(0.0, 0.05) if len(pieces) > 1 else 0.0
                F = Horiz(ztop - 0.03 - drop, px, py, rng.uniform(-tl, tl), rng.uniform(-tl, tl))
                stone(acc, F, pc, 0.03, rng.uniform(0.025, 0.045), 0.16, [True] * len(pc), rng.random(), GROUND)
        y += depth

    # the well, choked with rubble
    wx, wy = 4.4, 2.3
    wacc = accs["ashlar"]
    for k in range(3):
        z0 = GROUND - 0.25 + k * 0.32
        n = 9
        off = rng.uniform(0, TAU)
        for i in range(n):
            if k == 2 and rng.random() < 0.3:
                continue
            a0 = off + TAU * i / n
            a1 = off + TAU * (i + 1) / n
            ro, ri = (0.95, 0.62) if k < 2 else (1.0, 0.62)
            poly = []
            for a in (a0, (a0 + a1) / 2, a1):
                poly.append((wx + math.cos(a) * ro, wy + math.sin(a) * ro))
            for a in (a1, (a0 + a1) / 2, a0):
                poly.append((wx + math.cos(a) * ri, wy + math.sin(a) * ri))
            F = Horiz(z0 + 0.3 - 0.03, wx, wy, rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03))
            stone(wacc, F, poly, 0.03, 0.04, 0.3, [True, True, True, True, True, True], rng.random(), z0 + 3.0)
    mound_mesh(None, accs["mound"], wx, wy, 0.66, 0.66, 0.45, 0.0, 3.0, segs=14, rings=4)
    for _ in range(7):
        a = rng.uniform(0, TAU)
        d = rng.uniform(0, 0.4)
        M = Matrix.Translation((wx + math.cos(a) * d, wy + math.sin(a) * d, GROUND + 0.35)) @ rot_rand(rng, 0.5)
        chunk(accs["chunks"], M, rng.uniform(0.2, 0.35), rng.uniform(0.2, 0.3), rng.uniform(0.15, 0.25), rng, rng.random(), GROUND + 4.0)

    # a fallen column: its base still standing, the drums rolled away, the capital tipped on its side
    fa = accs["fallen"]
    bx, by = -4.3, -2.6
    cbox(fa, Matrix.Translation((bx, by, GROUND + 0.12)), 0.95, 0.95, 0.42, 0.05, rng.random(), GROUND + 4.0)
    drum(fa, Matrix.Translation((bx, by, GROUND + 0.33)), 0.34, 0.62, rng, broken=True)
    ang = rng.uniform(0.3, 0.6)
    for k, ln in enumerate((0.85, 0.9, 0.78)):
        dx = math.cos(ang) * (1.0 + k * 0.95) + rng.uniform(-0.1, 0.1)
        dy = math.sin(ang) * (1.0 + k * 0.95) + rng.uniform(-0.1, 0.1)
        M = (Matrix.Translation((bx + dx, by + dy, GROUND + 0.28)) @ Matrix.Rotation(ang + rng.uniform(-0.25, 0.25) - math.pi / 2, 4, "Z")
             @ Matrix.Rotation(math.pi / 2, 4, "X") @ Matrix.Translation((0, 0, -ln / 2)))
        drum(fa, M, 0.33, ln, rng)
    M = (Matrix.Translation((bx + math.cos(ang) * 4.1, by + math.sin(ang) * 4.1, GROUND + 0.3))
         @ Matrix.Rotation(rng.uniform(0, TAU), 4, "Z") @ Matrix.Rotation(1.25, 4, "X"))
    cbox(fa, M, 0.82, 0.82, 0.36, 0.06, rng.random(), GROUND + 4.0)


def drum(acc, M, r, h, rng, segs=18, broken=False):
    """A column drum: a short cylinder with chamfered ends; a broken one has a ragged top."""
    b = 0.03
    sid = rng.random()
    rings = []
    for z, rr in ((0.0, r - b), (b, r), (h - b, r), (h, r - b)):
        rings.append([(math.cos(TAU * i / segs) * rr, math.sin(TAU * i / segs) * rr, z) for i in range(segs)])
    if broken:
        rings = rings[:2] + [[(x, y, h * (0.55 + 0.45 * (0.5 + 0.5 * math.sin(i * 1.7 + 0.4))) + rng.uniform(-0.05, 0.05))
                              for i, (x, y, z) in enumerate(rings[2])]]
    vr = [[acc.v(M @ Vector(p)) for p in ring] for ring in rings]
    for i in range(len(vr) - 1):
        for j in range(segs):
            j2 = (j + 1) % segs
            acc.f([vr[i][j], vr[i][j2], vr[i + 1][j2], vr[i + 1][j]], 0.1 if i else 0.4, sid, 9.0)
    acc.f(list(reversed(vr[0])), 0.5, sid, 9.0)
    if broken:
        c = acc.v(M @ Vector((0, 0, h * 0.8)))
        for j in range(segs):
            acc.f([vr[-1][j], vr[-1][(j + 1) % segs], c], 0.1, sid, 9.0)
    else:
        acc.f(vr[-1], 0.0, sid, 9.0)


# ---- ivy --------------------------------------------------------------------------------------------------------------

def ivy(sc, rng, spots):
    """Ivy hanging in curtains from the broken tops and climbing from the wall feet: leaf cards laid on the stone,
    thick where they start and thinning out."""
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    uv2 = bm.loops.layers.uv.new("UV2")
    normals = {}

    def card(o, ax, ay, out, r):
        corners = (o - ax - ay, o + ax - ay, o + ax + ay, o - ax + ay)
        vs = [bm.verts.new(p) for p in corners]
        f = bm.faces.new(vs)
        flip = rng.random() < 0.5
        for li, lp in enumerate(f.loops):
            u, v = ((0.02, 0.98), (0.98, 0.98), (0.98, 0.02), (0.02, 0.02))[li]
            lp[uvl].uv = (1 - u if flip else u, v)
            lp[uv2].uv = (r, 0.0)
        for vv in vs:
            normals[vv] = out

    def in_hole(fs, u, z, pad=0.25):
        """True where a leaf at (u, z) on face fs would hang in an opening, not on stone."""
        for vd in fs.voids:
            for m in ((-1, 0, 1) if fs.wrap else (0,)):
                sdu = u - (vd.uc + m * (fs.wrap or 0.0))
                du = abs(sdu)
                if vd.open_ring:
                    if z > vd.vb - pad and du < vd.ri + pad:
                        return True
                    if vd.rag is not None and z > vd.zs - pad:
                        a = math.atan2(max(0.0, z - vd.zs), sdu)
                        if math.hypot(sdu, z - vd.zs) < vd.rag(a) + pad or (z > vd.zs and du < vd.re + 0.7 + pad):
                            return True
                    continue
                if du > vd.ri + pad or z < vd.vb - pad:
                    continue
                if z < vd.zs + math.sqrt(max(0.0, (vd.ri + pad) ** 2 - du * du)) + pad:
                    return True
        return False

    weights = []
    for fs in spots:
        L = fs.wrap or (fs.u1 - fs.u0)
        wt = L * (1.6 if fs.outer else 0.7) * fs.ivy
        if isinstance(fs.F, Flat):
            wt *= 1.0 + 1.5 * max(0.0, -fs.F.n.y)
        weights.append(wt)
    ncur = 46
    for _ in range(ncur):
        fs = rng.choices(spots, weights)[0]
        L = fs.wrap or (fs.u1 - fs.u0)
        u = fs.u0 + rng.uniform(0.6, max(0.7, L - 0.6))
        top = fs.ft(u) + 0.05
        if top < 1.5:
            continue
        climb = rng.random() < 0.3
        length = rng.uniform(1.6, min(6.0, top - 0.3)) if not climb else rng.uniform(1.0, min(3.5, top - 0.5))
        z = top if not climb else GROUND + 0.1
        width = rng.uniform(0.8, 1.6)
        steps = int(length / 0.32) + 1
        uu = u
        for st in range(steps):
            t = st / max(1, steps - 1)
            wd = width * ((1.0 - 0.7 * t) if not climb else (0.5 + 0.6 * t))
            per = max(1, int(wd / 0.45))
            for k in range(per):
                if rng.random() < 0.15:
                    continue
                cu = uu + (k - (per - 1) / 2) * 0.42 + rng.uniform(-0.12, 0.12)
                cz = z + rng.uniform(-0.1, 0.1)
                if in_hole(fs, cu, cz) or cz > fs.topz(cu) + 0.1:
                    continue
                size = rng.uniform(0.45, 0.78) * (1.0 - 0.35 * t if not climb else 0.8 + 0.3 * t)
                nn = rng.uniform(0.07, 0.15)
                p = fs.F.P(cu, cz, nn)
                p_u = fs.F.P(cu + 0.1, cz, nn) - p
                out = (fs.F.P(cu, cz, nn + 0.1) - p).normalized()
                tu = p_u.normalized()
                ang = rng.uniform(-0.6, 0.6)
                ax = (tu * math.cos(ang) + UP * math.sin(ang)) * size * 0.5
                ay = (UP * math.cos(ang) - tu * math.sin(ang)) * size * 0.5
                lean = out * rng.uniform(0.0, 0.14)
                o = p + lean * 0.5
                card(o, ax, ay + lean * 0.5, (out * 0.75 + UP * 0.25).normalized(), rng.random())
            uu += rng.uniform(-0.18, 0.18)
            z += (-1 if not climb else 1) * 0.32
            if z < GROUND + 0.05 or z > top:
                break
        if not climb:
            # over the broken top: a few cards lying on it
            for k in range(rng.randint(2, 4)):
                cu = u + rng.uniform(-width / 2, width / 2)
                h = fs.topz(cu) + 0.06
                if in_hole(fs, cu, h - 0.3):
                    continue
                p = fs.F.P(cu, h, -rng.uniform(0.0, 0.25))
                tu = (fs.F.P(cu + 0.1, h, 0) - fs.F.P(cu, h, 0)).normalized()
                out = (fs.F.P(cu, h, 0.1) - fs.F.P(cu, h, 0)).normalized()
                size = rng.uniform(0.5, 0.8)
                ax = tu * size * 0.5
                ay = (out * 0.8 + UP * 0.35).normalized() * size * 0.5
                card(p + out * 0.1, ax, ay, (UP * 0.8 + out * 0.2).normalized(), rng.random())
    me = bpy.data.meshes.new("Ivy_Leaves")
    bm.to_mesh(me)
    vlist = list(normals.values())
    bm.free()
    me.materials.append(mat("Leaves", (0.2, 0.4, 0.1, 1)))
    loops_n = []
    for p in me.polygons:
        for li in p.loop_indices:
            out = vlist[me.loops[li].vertex_index]
            fn = p.normal.copy()
            if fn.dot(out) < 0:
                fn = -fn
            loops_n.append(fn.lerp(out, 0.7).normalized())
    me.normals_split_custom_set(loops_n)
    ob = bpy.data.objects.new("Ivy_Leaves", me)
    sc.collection.objects.link(ob)
    print("ivy cards", len(me.polygons))
    return ob


def save_lib(made, path=PROJ + "/tools/blender/ruins_lib.blend"):
    data = set(made) | {o.data for o in made} | {m for o in made for m in o.data.materials if m}
    bpy.data.libraries.write(path, data, fake_user=True)
    print("saved", path, len(made))
