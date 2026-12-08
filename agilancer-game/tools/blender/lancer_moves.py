# The Lancer's moves (exec'd by lancer_anims.py, which supplies V, D, rot, MOVES, move ...).
# Game metres, his frame: r = right, f = forward, u = up. He faces the aim; "yaw -25" turns him 25 deg to his right
# (left shoulder leading, behind the shield). Measured on the armour rig: hips 1.10 standing, hip joints +-0.135 at
# 1.08, thigh 0.44, shin 0.49, ankle 0.154 off the floor with the foot flat, shoulders +-0.23 at 1.53, upper arm 0.25,
# forearm 0.23, breastplate front 0.25 ahead of the spine, pauldrons 1.47-1.74, helmet top 1.95.
#
# The shield is a 0.61 x 1.31 m tower board held by a grip high on its back (the forearm across the board, the fist at
# the chest), so the controls name the board itself: sc = its centre, su = its up, sf = where its painted face looks.
# The lance is gripped 0.95 m from the butt: rg = the fist, rd = toward the point, rk = the knuckles' way.
#
# He is in full plate: every move is weighted for ~35 kg of steel. Hips stay low, knees never lock, steps are placed
# rather than flung, the board rides the forearm and never swings, the lance point lags the body and settles.

ANKLE = 0.154
# the sabaton, (along from the ankle, height) in game m: it rests on its pointed toe cap; the heel rides 2 cm up
TOE_J = (0.093, 0.061)     # the toe joint the toes bend at
CAP = (0.18, 0.0)          # the back of the toe cap, the lowest point of the sole
HEEL_C = (-0.10, 0.021)    # the heel's back corner
TAU = 2.0 * math.pi


def sm(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def stance(**over):
    """Combat idle: a relaxed tank stance. Feet 42 cm apart, the left 30 cm ahead; knees soft (about 25 deg, not a
    crouch); hips turned 25 deg to his right so the shield side leads; the board in front of the left side, its face a
    little open, rim at the chin; the lance couched at the right hip, the point forward and 15 deg up beside the
    board's right edge."""
    P = {
        "hip": V(0.0, 0.03, 1.065), "hr": (8, -25, -1),
        "s0": (2, 4, 0), "s1": (2, 3, 0), "s2": (1, 3, 0), "lc": (0, 0, 0), "rc": (0, 0, 0),
        "lf": V(-0.21, 0.17, ANKLE), "lfy": -12, "lfp": 0.0, "rf": V(0.21, -0.14, ANKLE), "rfy": -50, "rfp": 0.0,
        "ltb": 0.0, "rtb": 0.0,
        "rg": V(0.30, 0.24, 1.10), "rd": D(-0.06, 1, 0.22), "rk": D(1, 0, -0.3),
        "sc": V(-0.15, 0.58, 0.80), "su": D(0, -0.09, 1), "sf": D(-0.27, 1, 0), "look_dir": D(0, 1, 0),
        "P_RE": V(0, 0, 0),
    }
    P.update(over)
    return P


def guard(**over):
    """The block: down behind the board. Hips 15 cm lower, feet 46 cm apart and 56 front to back, front knee over the
    toes, rear knee bent; trunk leaning, chest square behind the board (the spine does not turn back toward the aim);
    the board square to the aim, top tilted back 8 deg, rim at the visor; the lance couched high and level, well
    out past the board's right edge."""
    P = stance(hip=V(0.0, 0.02, 0.92), hr=(12, -28, -2), s0=(3, 0, 0), s1=(3, 0, 0), s2=(2, 0, 0),
               lf=V(-0.22, 0.27, ANKLE), lfy=-12, rf=V(0.24, -0.29, ANKLE), rfy=-55,
               sc=V(-0.05, 0.60, 0.88), su=D(0, -0.14, 1), sf=D(0.02, 1, 0),
               rg=V(0.43, 0.26, 1.10), rd=D(-0.2, 1, 0.04))
    P.update(over)
    return P


def at_rest(k, P):
    """the ground spot (r, f) of a flat foot in a pose"""
    g = to_game(P[k + "f"])
    return (g.x, g.y)


def step(f, k, frm, to, yaw, dur=6, lift=0.045):
    """keys for one foot lifted from one ground spot to another, heavily: the heel peels off the ball over two frames,
    the foot travels up and across, the heel sets down, the sole flattens. Only the foot is keyed, so whatever else
    is moving keeps moving."""
    a0 = foot_xf(frm[0], frm[1], yaw, 15)
    a1 = foot_xf(to[0], to[1], yaw, -10)
    a2 = foot_xf(to[0], to[1], yaw, 0)
    m = ((frm[0] + to[0]) * 0.5, (frm[1] + to[1]) * 0.5)
    return [(f, {k + "f": V(*foot_xf(frm[0], frm[1], yaw, 0)), k + "fp": 0.0, k + "tb": 0.0}, "io"),
            (f + 2, {k + "f": V(*a0), k + "fp": 15, k + "tb": 15}, "in"),
            (f + dur // 2 + 1, {k + "f": V(m[0], m[1], ANKLE + lift), k + "fp": -4, k + "tb": 0.0}, "lin"),
            (f + dur, {k + "f": V(*a1), k + "fp": -10}, "out"),
            (f + dur + 1, {k + "f": V(*a2), k + "fp": 0.0}, "io")]


def keys(*groups):
    """joins key lists (frame, dict, ease) into one. Keys on the same frame stay separate, each with its own ease (a
    strike snaps while a foot eases down); a channel named twice on one frame keeps the later group's value."""
    out = [(f, dict(P), e) for g in groups for f, P, e in g]
    seen = set()
    for f, P, e in reversed(out):
        for k in list(P):
            if (f, k) in seen:
                del P[k]
            else:
                seen.add((f, k))
    out = [k for k in out if k[1]]
    out.sort(key=lambda k: k[0])
    return out


# ---- feet ------------------------------------------------------------------------------------------------------------

def foot_xf(cr, cf, yaw, pitch):
    """The ankle (r, f, u) of a foot whose sole meets the floor at (cr, cf) (the point under the ankle when flat),
    turned `yaw` (deg, + to his left) and pitched `pitch` (deg; + the heel up, rolling on the ball; - the toe up,
    rocking on the heel)."""
    y = math.radians(yaw)
    fr, ff = -math.sin(y), math.cos(y)
    t = math.radians(abs(pitch))

    def turn(p, q, a):
        # q turned about p by a (rad, + the toe up) in the (along, height) plane
        dx, dh = q[0] - p[0], q[1] - p[1]
        return (p[0] + dx * math.cos(a) - dh * math.sin(a), p[1] + dx * math.sin(a) + dh * math.cos(a))

    ank = (0.0, ANKLE)
    if pitch >= 0.0:
        # the heel comes up about the toe joint; the toes bend back by the same angle, so the cap stays put
        along, h = turn(TOE_J, ank, -t)
    else:
        # the toe comes up: first about the cap until the (raised) heel corner meets the floor, then about the heel
        t0 = math.atan2(HEEL_C[1] - CAP[1], CAP[0] - HEEL_C[0])
        a1 = min(t, t0)
        along, h = turn(CAP, ank, a1)
        if t > t0:
            hc = turn(CAP, HEEL_C, t0)
            along, h = turn(hc, (along, h), t - t0)
    return (cr + fr * along, cf + ff * along, h)


def foot_cycle(s, duty, L, c, d, yaw, lift, strike, off, kick=0.0, mid=-6.0, reach=1.0, rise=0.8):
    """One foot through a gait cycle. s: phase (0 = the sole lands); c: (r, f) the sole at mid-stance; d: the unit way
    the body travels (r, f) - planted, the sole slides back along -d by L (the clip runs on the spot). strike / off:
    the foot's pitch as it lands and as it leaves (see foot_xf). reach: the share of the swing by which the foot has
    finished travelling (the rest is set straight down); rise: how early it comes up (lower = sooner).
    Returns the ankle (r, f, u), the pitch, the toe bend."""
    s %= 1.0

    def planted(u):
        k = 0.5 - u
        cr, cf = c[0] + d[0] * L * k, c[1] + d[1] * L * k
        if u < 0.2:
            p = lerp(strike, 0.0, sm(u / 0.2))
        elif u > 0.6:
            p = lerp(0.0, off, sm((u - 0.6) / 0.4))
        else:
            p = 0.0
        return foot_xf(cr, cf, yaw, p), p

    if s < duty:
        a, p = planted(s / duty)
        return a, p, max(0.0, p)
    w = (s - duty) / (1.0 - duty)
    a0, p0 = planted(1.0)
    a1, p1 = planted(0.0)
    hw = min(1.0, w / reach)
    h = sm(hw)
    if kick > 0.0:
        h = sm(hw) ** (1.0 + kick)
    r = lerp(a0[0], a1[0], h)
    f = lerp(a0[1], a1[1], h)
    u = lerp(a0[2], a1[2], w) + lift * math.sin(math.pi * (w ** rise))
    if w < 0.45:
        p = lerp(p0, mid, sm(w / 0.45))
    else:
        p = lerp(mid, p1, sm((w - 0.45) / 0.55))
    return (r, f, u), p, max(0.0, p0) * (1.0 - sm(w / 0.35))


def cyc(T, at):
    """a looping clip of T frames from a pose function of the phase"""
    return [(f, at(f / T), "lin") for f in range(T + 1)], True


def body(P, hy, chest, roll=0.0, lean=(2, 2, 1), keep=0.3):
    """spreads the turn between the hips (hy) and the chest's facing (chest) over the three spine bones, and takes
    most of the hips' list back out (keep: the share the shoulders still show)"""
    tw = chest - hy
    r = -roll * (1.0 - keep)
    P["s0"] = (lean[0], tw * 0.3, r * 0.4)
    P["s1"] = (lean[1], tw * 0.35, r * 0.3)
    P["s2"] = (lean[2], tw * 0.35, r * 0.3)
    return P


def feet(P, la, ra):
    P["lf"], P["lfp"], P["ltb"] = V(*la[0]), la[1], la[2]
    P["rf"], P["rfp"], P["rtb"] = V(*ra[0]), ra[1], ra[2]
    return P


# ---- standing ----------------------------------------------------------------------------------------------------

@move
def l_idle_loop():
    """six seconds in the stance: two slow breaths (the chest lifts, the collars rise a centimetre, the hips settle),
    and once the weight eases 3 cm onto the rear leg and back, the pelvis dropping a degree on the unloaded side; the
    lance point drifts and comes back"""
    def at(s):
        b = 0.5 - 0.5 * math.cos(2 * TAU * s)
        b2 = 0.5 - 0.5 * math.cos(2 * TAU * (s - 0.04))
        w = 0.5 - 0.5 * math.cos(TAU * s)
        sh = 0.03 * w
        fr = s * 180.0
        gl = sm((fr - 70.0) / 15.0) - sm((fr - 110.0) / 15.0)
        gc = sm((fr - 74.0) / 15.0) - sm((fr - 114.0) / 15.0)
        return stance(hip=V(0.777 * sh, 0.03 - 0.629 * sh, 1.065 - 0.01 * b - 0.006 * w), hr=(8, -25, -1 - 1.0 * w),
                      s1=(2 - 1.2 * b, 3 - 1.0 * gc, 0), s2=(1 - 0.8 * b, 3 - 1.0 * gc, 0),
                      lc=(0, 0, 3.0 * b2), rc=(0, 0, -3.0 * b2), look_dir=D(0.14 * gl, 1, -0.01 * b2),
                      sc=V(-0.15, 0.58, 0.80 - 0.008 * b2), rg=V(0.30, 0.24 - 0.006 * b2, 1.10 - 0.012 * b2),
                      rd=D(-0.06, 1, 0.22 - 0.02 * b2))
    return cyc(180, at)


@move
def l_guard_loop():
    """braced behind the board: small, tight breathing; the board does not move"""
    def at(s):
        b = 0.5 - 0.5 * math.cos(TAU * s)
        return guard(hip=V(0.0, 0.02, 0.92 - 0.01 * b), s2=(2 - 0.8 * b, 0, 0), rg=V(0.43, 0.26, 1.10 - 0.008 * b))
    return cyc(70, at)


# ---- locomotion ----------------------------------------------------------------------------------------------------
# Each cycle runs on the spot: the planted foot slides back at the clip's speed, so played at that speed (the game's
# tree time-scales it) the feet stick. Strides are kept inside the armoured legs' reach (thigh 0.44 + shin 0.49 from
# the hip joint, knees never locked); the cadences are an armoured man's, not a sprinter's.

WALK_V = 1.2
RUN_V = 5.6
GUARD_V = 1.0


@move
def l_walk_loop():
    """the armed walk: heavy and placed. 30 frames (120 steps a minute), 0.6 m steps at 1.2 m/s; heel strike, roll,
    toe-off, the stance knee straightening through mid-stance; the hips bob 5 cm (high over the planted leg), sway
    3 cm over it, turn +-5 deg with the legs and list 2.5 deg to the swing side; the chest turns 3 deg against the
    pelvis a beat late; the board and lance ride it, settling two frames after each footfall"""
    T = 30
    duty = 0.60
    L = WALK_V * duty * T / 30.0
    lag2 = 2.0 / T

    def at(s):
        la = foot_cycle(s, duty, L, (-0.15, 0.03), (0, 1), 7, 0.085, -16, 30)
        ra = foot_cycle(s + 0.5, duty, L, (0.15, 0.03), (0, 1), -7, 0.085, -16, 30)
        ph = s - duty / 2.0
        hu = 1.07 + 0.025 * math.cos(2 * TAU * ph)
        dzl = 0.025 * math.cos(2 * TAU * (ph - lag2))
        hr_ = -0.03 * math.cos(TAU * ph)
        hy = -10 - 5 * math.cos(TAU * s)
        chest = -16 + 3 * math.cos(TAU * (s - lag2))
        roll = 2.5 * math.cos(TAU * ph)
        lag = 0.015 * math.cos(2 * TAU * (ph - 0.08))
        P = stance(hip=V(hr_, 0.02, hu), hr=(6, hy, roll), lfy=7, rfy=-7,
                   sc=V(-0.17 + hr_ * 0.5, 0.52, 0.82 + dzl), su=D(0, -0.07 - 0.6 * dzl, 1), sf=D(-0.33, 1, 0),
                   rg=V(0.34 + hr_ * 0.5, 0.22, 1.10 + lag), rd=D(-0.08, 1, 0.24 + lag))
        body(P, hy, chest, roll, (2, 2, 1))
        return feet(P, la, ra)
    return cyc(T, at)


@move
def l_run_loop():
    """the armed run at 5.6 m/s: 20 frames (180 steps a minute), 1.87 m strides, a short contact (25%) and a flight;
    landing under the knee, not reached for; the hips lowest at mid-stance (the armour's weight soaked up), highest
    in the flight; trunk 12 deg forward; the pelvis turning +-9 deg about square (both feet in reach) and the chest
    bladed 18 deg to his right, 5 deg against the pelvis; the board held at
    the left side a little open so he sees past it, the lance couched with the point up, both pumping against the
    legs."""
    T = 20
    duty = 0.25
    L = RUN_V * duty * T / 30.0
    lag2 = 2.0 / T

    def at(s):
        la = foot_cycle(s, duty, L, (-0.11, -0.05), (0, 1), 5, 0.17, -8, 55, kick=0.7, mid=-12)
        ra = foot_cycle(s + 0.5, duty, L, (0.11, -0.05), (0, 1), -5, 0.17, -8, 55, kick=0.7, mid=-12)
        ph = s - duty / 2.0
        hu = 1.02 - 0.035 * math.cos(2 * TAU * ph)
        dz = hu - 1.02
        hr_ = -0.015 * math.cos(TAU * ph)
        hy = -9 * math.cos(TAU * s)
        chest = -18 + 5 * math.cos(TAU * (s - lag2))
        roll = 3 * math.cos(TAU * ph)
        pump = 0.03 * math.cos(TAU * s)
        lag = 0.02 * math.cos(2 * TAU * (ph - 0.1))
        P = stance(hip=V(hr_, 0.0, hu), hr=(12, hy, roll), lfy=5, rfy=-5,
                   sc=V(-0.22, 0.46 - pump, 0.86 + dz * 0.6 + lag * 0.5), su=D(0, -0.12, 1), sf=D(-0.45, 1, 0),
                   rg=V(0.30, 0.20 + pump, 1.07 + dz * 0.6 + lag), rd=D(-0.05, 1, 0.36 + lag * 2))
        body(P, hy, chest, roll, (3, 3, 2))
        return feet(P, la, ra)
    return cyc(T, at)


# ---- gear stowed (lance and board slung on his back): the l_u* clips. The hands are free fists. The tassets stand
# out to 0.33 m from his centre at hand height, so the arms hang about 20 deg out from the body and swing outside
# them (fists 0.42 m out at mid-swing, 0.39 m at the ends: measured clear of the plate). Same feet as the armed
# walk and run, so the draw and the stow blend step for step.

def free_hands(P, sw, z, r0=0.42, r1=0.39, f0=0.02, amp=0.13, lift=0.03, bend=0.0, shift=0.0):
    """both fists swinging against the legs: sw = -1..1 (the right fist forward at +1), the left opposite; shift: the
    hips' sway (r), which the fists ride"""
    for side, s in ((1, sw), (-1, -sw)):
        f = f0 + amp * s
        r = (r0 - (r0 - r1) * s * s) * side + shift
        u = z + lift * s * s + bend * max(0.0, s)
        P["rg" if side > 0 else "lg"] = V(r, f, u)
        d = D(0.04 * side, 1, -0.32 + 0.22 * s + bend * 2.0 * max(0.0, s))
        P["rd" if side > 0 else "ld"] = d
        P["rk" if side > 0 else "lk"] = D(side, -0.12, -0.25)
    return P


@move
def l_uidle_loop():
    """at ease with the gear on his back: square to the front, feet 36 cm apart, the left 8 cm ahead, knees soft; the
    arms hang out over the tassets, fists loosely closed; two slow breaths over the four seconds, the weight easing a
    little onto the right leg and back"""
    def at(s):
        b = 0.5 - 0.5 * math.cos(2 * TAU * s)
        b2 = 0.5 - 0.5 * math.cos(2 * TAU * (s - 0.04))
        w = 0.5 - 0.5 * math.cos(TAU * s)
        P = stance(hip=V(0.02 * w, 0.0, 1.08 - 0.008 * b - 0.004 * w), hr=(3, -4, 1.2 * w),
                   s0=(1, 2, 0), s1=(1.5 - 1.0 * b, 1, 0), s2=(1 - 0.6 * b, 1, 0),
                   lc=(0, 0, 2.0 * b2), rc=(0, 0, -2.0 * b2),
                   lf=V(-0.18, 0.05, ANKLE), lfy=6, rf=V(0.18, -0.03, ANKLE), rfy=-10, look_dir=D(0.02, 1, -0.04))
        free_hands(P, 0.08 * math.sin(TAU * s), 1.03 + 0.006 * b2, r0=0.42, r1=0.42, f0=0.03)
        return P
    return cyc(120, at)


@move
def l_uwalk_loop():
    """the walk with the gear on his back: upright and heavy, the armed walk's feet (30 frames, 1.2 m/s); the pelvis
    turns +-5 deg with the legs and the chest 3 deg against it; the arms swing 13 cm each way against the legs, two
    frames behind them, out past the tassets"""
    T = 30
    duty = 0.60
    L = WALK_V * duty * T / 30.0
    lag2 = 2.0 / T

    def at(s):
        la = foot_cycle(s, duty, L, (-0.15, 0.03), (0, 1), 7, 0.085, -16, 30)
        ra = foot_cycle(s + 0.5, duty, L, (0.15, 0.03), (0, 1), -7, 0.085, -16, 30)
        ph = s - duty / 2.0
        hu = 1.07 + 0.025 * math.cos(2 * TAU * ph)
        hr_ = -0.03 * math.cos(TAU * ph)
        hy = -5 * math.cos(TAU * s)
        chest = 3 * math.cos(TAU * (s - lag2))
        roll = 2.5 * math.cos(TAU * ph)
        P = stance(hip=V(hr_, 0.02, hu), hr=(4, hy, roll), lfy=7, rfy=-7, look_dir=D(0, 1, -0.05))
        body(P, hy, chest, roll, (2, 1, 1))
        free_hands(P, math.cos(TAU * (s - lag2)), 1.03 + 0.4 * (hu - 1.07), r0=0.43, shift=hr_)
        return feet(P, la, ra)
    return cyc(T, at)


@move
def l_urun_loop():
    """the run with the gear on his back: the armed run's feet (20 frames, 5.6 m/s), trunk 12 deg forward, the elbows
    bent near square and the fists pumping 17 cm each way against the legs, rising as they come forward"""
    T = 20
    duty = 0.25
    L = RUN_V * duty * T / 30.0
    lag2 = 2.0 / T

    def at(s):
        la = foot_cycle(s, duty, L, (-0.11, -0.05), (0, 1), 5, 0.17, -8, 55, kick=0.7, mid=-12)
        ra = foot_cycle(s + 0.5, duty, L, (0.11, -0.05), (0, 1), -5, 0.17, -8, 55, kick=0.7, mid=-12)
        ph = s - duty / 2.0
        hu = 1.02 - 0.035 * math.cos(2 * TAU * ph)
        hr_ = -0.015 * math.cos(TAU * ph)
        hy = -9 * math.cos(TAU * s)
        chest = 6 * math.cos(TAU * (s - lag2))
        roll = 3 * math.cos(TAU * ph)
        P = stance(hip=V(hr_, 0.0, hu), hr=(12, hy, roll), lfy=5, rfy=-5, look_dir=D(0, 1, -0.08))
        body(P, hy, chest, roll, (3, 3, 2))
        free_hands(P, math.cos(TAU * (s - lag2)), 1.10 + 0.6 * (hu - 1.02), r0=0.42, r1=0.40, f0=0.10, amp=0.17,
                   lift=0.0, bend=0.10, shift=hr_)
        return feet(P, la, ra)
    return cyc(T, at)


@move
def l_charge_loop():
    """the Onslaught charge: a driving, bounding sprint behind the board (the game plays it at 1.25x, 9 m/s): 18
    frames, a 23% contact, the hips bobbing 6 cm. Trunk forward, chin tucked behind the rim, the board square ahead
    at the face, top tipped a little forward; the lance couched level past its edge."""
    T = 18
    duty = 0.23
    L = 7.2 * duty * T / 30.0

    def at(s):
        la = foot_cycle(s, duty, L, (-0.12, -0.10), (0, 1), 4, 0.17, -6, 55, kick=0.6, mid=-12)
        ra = foot_cycle(s + 0.5, duty, L, (0.12, -0.10), (0, 1), -4, 0.17, -6, 55, kick=0.6, mid=-12)
        ph = s - duty / 2.0
        hu = 1.0 - 0.03 * math.cos(2 * TAU * ph)
        dz = hu - 1.0
        hy = -14 - 7 * math.cos(TAU * s)
        roll = 2 * math.cos(TAU * ph)
        P = stance(hip=V(0.0, -0.02, hu), hr=(18, hy, roll), lfy=4, rfy=-4,
                   sc=V(-0.06, 0.62, 1.00 + dz * 0.5), su=D(0, 0.03, 1), sf=D(0.0, 1, -0.03),
                   rg=V(0.38, 0.34, 1.06 + dz * 0.5), rd=D(-0.16, 1, 0.03), look_dir=D(0, 1, -0.18))
        body(P, hy, -24, roll, (3, 3, 1))
        return feet(P, la, ra)
    return cyc(T, at)


def _gwalk(d, T, duty, cl, cr, lift, strike, off, lyaw=-12, ryaw=-35, lateral=False):
    L = GUARD_V * duty * T / 30.0

    def at(s):
        kw = dict(reach=0.85, rise=0.6, mid=0.0) if lateral else dict(mid=-4)
        la = foot_cycle(s, duty, L, cl, d, lyaw, lift, strike, off, **kw)
        ra = foot_cycle(s + 0.5, duty, L, cr, d, ryaw, lift, strike, off, **kw)
        lp, rp = la[0], ra[0]
        ph = s - duty / 2.0
        if lateral:
            # side-stepping: the hips surge over the foot that has just taken the weight and lean onto it, and sink
            # as the stance opens
            w = rp[0] - lp[0]
            hu = 0.975 - 0.035 * sm((w - 0.4) / 0.5)
            sw = math.cos(TAU * (s - 0.25))
            hr_ = -0.04 * sw
            hip = V(hr_, 0.02, hu)
            hy = -26
            roll = -3 * sw
        else:
            hu = 0.98 + 0.012 * math.cos(2 * TAU * ph)
            mid_f = (lp[1] + rp[1]) * 0.5 - (cl[1] + cr[1]) * 0.5
            hr_ = -0.02 * math.cos(TAU * ph)
            hip = V(hr_, 0.02 + mid_f * 0.3, hu)
            hy = -24 - 3 * math.cos(TAU * s) * d[1]
            roll = 1.5 * math.cos(TAU * ph)
        dz = (hu - 0.92) * 0.6
        P = guard(hip=hip, hr=(12, hy, roll), lfy=lyaw, rfy=ryaw,
                  sc=V(-0.05 + hr_ * 0.4, 0.60, 0.88 + dz), rg=V(0.43 + hr_ * 0.4, 0.26, 1.10 + dz))
        body(P, hy, -27, roll, (3, 3, 2))
        return feet(P, la, ra)
    return cyc(T, at)


@move
def l_gwalk_f_loop():
    """guard, stepping forward: short, careful steps, the left foot always ahead of the right (15-80 cm)"""
    return _gwalk((0, 1), 20, 0.62, (-0.20, 0.24), (0.20, -0.24), 0.06, -8, 18)


@move
def l_gwalk_b_loop():
    """guard, backing off: the ball lands first, the heel follows; the rear foot feels its way back"""
    return _gwalk((0, -1), 20, 0.62, (-0.20, 0.24), (0.20, -0.24), 0.06, 10, -8)


@move
def l_gwalk_l_loop():
    """guard, side-stepping to his left: the left foot leads out, the right closes up to it; they never cross. Each
    foot comes straight up, travels, and is set straight down."""
    return _gwalk((-1, 0), 20, 0.70, (-0.27, 0.15), (0.27, -0.15), 0.06, 0, 8, lateral=True)


@move
def l_gwalk_r_loop():
    """guard, side-stepping to his right: the right foot leads out, the left closes"""
    return _gwalk((1, 0), 20, 0.70, (-0.27, 0.15), (0.27, -0.15), 0.06, 0, 8, lateral=True)


# ---- actions --------------------------------------------------------------------------------------------------------
# Each starts and ends in the stance (or the guard) so the game blends in and out cleanly. Frame numbers at 30 fps;
# the game's hit times (skills.gd) are noted where they are pinned. A foot is never slid back to its place: the hips
# go over the other foot first, then it is lifted and set down (step()), one foot at a time.

def _rear_heel(p, P, side="r"):
    """lifts that foot's heel by p degrees about its ball where it stands"""
    k = side
    pos = to_game(P[k + "f"])
    flat = foot_xf(0, 0, P[k + "fy"], 0)
    bent = foot_xf(0, 0, P[k + "fy"], p)
    return {k + "f": V(pos.x + bent[0] - flat[0], pos.y + bent[1] - flat[1], bent[2]), k + "fp": p, k + "tb": p}


def _flat(k, spot, yaw=None):
    d = {k + "f": V(spot[0], spot[1], ANKLE), k + "fp": 0.0, k + "tb": 0.0}
    if yaw is not None:
        d[k + "fy"] = yaw
    return d


L0 = (-0.21, 0.17)     # the stance's feet
R0 = (0.21, -0.14)


@move
def l_thrust_1():
    """a jab from the couch (hit at 0.22 s): the fist draws back already aimed, the front foot steps 10 cm, the rear
    leg drives the hips forward over it and the point goes out along the line; it overshoots a touch and settles;
    the hips come back over the rear foot and the front foot is set back"""
    a = stance()
    lf1 = (-0.21, 0.27)
    wind = dict(hip=V(0.0, 0.0, 1.05), hr=(8, -30, -1), rg=V(0.30, 0.10, 1.14), rd=D(-0.04, 1, 0.07))
    hit = dict(hip=V(0.0, 0.20, 1.04), hr=(12, -14, 0), s1=(3, 4, 0), s2=(2, 5, 0),
               rg=V(0.24, 0.74, 1.21), rd=D(-0.04, 1, 0.06), sc=V(-0.16, 0.66, 0.87), sf=D(-0.18, 1, 0))
    hit.update(_rear_heel(25, a))
    over = dict(rg=V(0.24, 0.77, 1.21), rd=D(-0.04, 1, 0.01), s1=(5.5, 4, 0))
    settle = dict(rg=V(0.25, 0.71, 1.20), rd=D(-0.04, 1, 0.06), s1=(3, 4, 0), hip=V(0.0, 0.17, 1.045))
    back = dict(hip=V(0.0, -0.02, 1.06), hr=(8, -25, -1), rg=V(0.29, 0.36, 1.12), rd=D(-0.05, 1, 0.16),
                s1=(2, 3, 0), s2=(1, 3, 0), sc=V(-0.15, 0.6, 0.80), sf=D(-0.25, 1, 0))
    back.update(_flat("r", R0))
    return keys([(0, a, "io"), (3, wind, "io"), (7, hit, "snap"), (9, over, "out"), (13, settle, "io"),
                 (17, back, "io"), (26, stance(), "io")],
                step(1, "l", L0, lf1, -12, dur=5, lift=0.035),
                step(17, "l", lf1, L0, -12, dur=5, lift=0.035)), False


@move
def l_thrust_2():
    """the second jab, higher (hit at 0.22 s): drawn back high and already aimed, driven to the throat line off the
    rear leg (the feet stay put, the rear heel comes up); overshoot, settle, back to the stance"""
    a = stance()
    wind = dict(hip=V(0.0, 0.0, 1.05), hr=(7, -32, -1), rg=V(0.36, 0.06, 1.22), rd=D(-0.12, 1, 0.10))
    hit = dict(hip=V(0.0, 0.14, 1.04), hr=(11, -12, 0), s1=(3, 5, 0), s2=(2, 5, 0),
               rg=V(0.29, 0.70, 1.30), rd=D(-0.17, 1, 0.08), sc=V(-0.17, 0.66, 0.88), sf=D(-0.2, 1, 0))
    hit.update(_rear_heel(18, a))
    over = dict(rg=V(0.29, 0.73, 1.30), rd=D(-0.17, 1, 0.03), s1=(5.5, 5, 0))
    settle = dict(rg=V(0.30, 0.66, 1.28), rd=D(-0.17, 1, 0.08), s1=(3, 5, 0), hip=V(0.0, 0.11, 1.045))
    down = dict(hip=V(0.0, 0.05, 1.06), hr=(8, -22, -1))
    down.update(_flat("r", R0))
    return keys([(0, a, "io"), (3, wind, "io"), (7, hit, "snap"), (9, over, "out"), (13, settle, "io"),
                 (17, down, "io"), (23, stance(), "io")]), False


@move
def l_thrust_3():
    """the finisher (hit at 0.33 s): a 40 cm step in with the shield foot, planted before the blow, and the whole
    weight behind the point, the rear leg driving long, the trunk no more than 18 deg over; held, then the hips go
    back over the rear foot, the front foot is lifted back, and he settles"""
    a = stance()
    lf1 = (-0.23, 0.56)
    wind = dict(hip=V(0.0, -0.03, 1.03), hr=(7, -36, -1), s2=(1, 0, 0), rg=V(0.46, 0.08, 1.12), rd=D(-0.08, 1, 0.0))
    drive = dict(hip=V(0.0, 0.30, 0.99), hr=(12, -10, 0), s0=(2, 3, 0), s1=(2, 5, 0), s2=(2, 6, 0))
    drive.update(_rear_heel(26, a))
    # the point angled a little in, so the butt runs back outside the ribs under the arm
    hit = dict(rg=V(0.38, 0.88, 1.22), rd=D(-0.08, 1, -0.02), sc=V(-0.18, 0.74, 0.82), sf=D(-0.15, 1, 0),
               P_RE=V(0.25, 0, 0.1))
    lift = dict(sc=V(-0.16, 0.80, 0.78))    # the board goes out ahead of the stepping knee
    over = dict(rg=V(0.38, 0.91, 1.22), rd=D(-0.08, 1, -0.07), s1=(4.5, 5, 0))
    hold = dict(hip=V(0.0, 0.29, 0.995), rg=V(0.39, 0.85, 1.22), rd=D(-0.08, 1, -0.02), s1=(2, 5, 0))
    back = dict(hip=V(0.0, -0.02, 1.04), hr=(9, -22, -1), s0=(2, 4, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                rg=V(0.40, 0.42, 1.12), rd=D(-0.08, 1, 0.14), sc=V(-0.14, 0.62, 0.80), sf=D(-0.22, 1, 0),
                P_RE=V(0, 0, 0))
    back.update(_flat("r", R0))
    return keys([(0, a, "io"), (5, wind, "io"), (7, lift, "io"), (9, drive, "io"), (10, hit, "snap"), (12, over, "out"),
                 (16, hold, "io"), (21, back, "io"), (34, stance(), "io")],
                step(4, "l", L0, lf1, -12, dur=5, lift=0.06),
                step(22, "l", lf1, L0, -12, dur=7, lift=0.05)), False


@move
def l_shield_bash():
    """the board driven into the foe (hit at 0.31 s): drawn in to the chest, the lance carried out wide past the
    right hip with its point angled up and away from the board, then a step with the left foot and the whole body
    behind it, the shoulder rolled in behind the board, chin down; the board square and 25 cm further out; it holds,
    the hips come back, the foot is lifted back"""
    a = stance()
    lf1 = (-0.20, 0.42)
    up = dict(rg=V(0.46, 0.24, 1.10), rd=D(0.05, 1, 0.8), rk=D(1, 0, -0.3))
    wind = dict(hip=V(0.0, -0.02, 1.03), hr=(8, -38, -2), sc=V(-0.17, 0.42, 0.86), sf=D(-0.3, 1, 0), **up)
    hit = dict(hip=V(0.0, 0.25, 0.99), hr=(16, -16, 0), s0=(1, 2, 0), s1=(1, 3, 0), s2=(0, 3, 0), lc=(0, -15, 0),
               sc=V(-0.04, 0.80, 0.92), su=D(0, -0.05, 1), sf=D(0.08, 1, 0), look_dir=D(0, 1, -0.14), **up)
    hit.update(_rear_heel(18, a))
    over = dict(sc=V(-0.04, 0.82, 0.915), s1=(3.5, 3, 0))
    hold = dict(sc=V(-0.04, 0.79, 0.91), hip=V(0.0, 0.24, 0.995), s1=(1, 3, 0), **up)
    back = dict(hip=V(0.0, -0.02, 1.045), hr=(9, -25, -1), s0=(2, 4, 0), s1=(2, 3, 0), s2=(1, 3, 0), lc=(0, 0, 0),
                look_dir=D(0, 1, 0), sc=V(-0.13, 0.62, 0.82), su=D(0, -0.09, 1), sf=D(-0.22, 1, 0))
    back.update(_flat("r", R0))
    lower = dict(rg=V(0.31, 0.22, 1.11), rd=D(-0.06, 1, 0.24), rk=D(1, 0, -0.3))
    return keys([(0, a, "io"), (4, wind, "io"), (9, hit, "snap"), (11, over, "out"), (14, hold, "io"),
                 (19, back, "io"), (23, lower, "io"), (31, stance(), "io")],
                step(5, "l", L0, lf1, -12, dur=4, lift=0.05),
                step(19, "l", lf1, L0, -12, dur=6, lift=0.05)), False


@move
def l_block_hit():
    """a blow taken on the board: it is shoved back 10 cm and tips, the hips drop and the chest rocks back, the head
    snaps back a little, the lance point kicks up; the rear foot skids, is lifted and set back; he surges forward
    behind the board a touch too far and settles exactly into the guard"""
    g = guard()
    r1 = (0.25, -0.35)
    hit = dict(hip=V(0.0, -0.04, 0.84), hr=(10, -28, -2), s0=(0, 0, 0), s1=(-1, 0, 0), s2=(-1, 0, 0),
               sc=V(-0.05, 0.50, 0.86), su=D(0, -0.24, 1), rg=V(0.43, 0.18, 1.07), rd=D(-0.2, 1, 0.12),
               look_dir=D(0, 1, 0.09), **_flat("r", r1))
    peak = dict(rd=D(-0.2, 1, 0.16), hip=V(0.0, -0.045, 0.835), look_dir=D(0, 1, 0.2))
    hold = dict(hip=V(0.0, -0.04, 0.84), sc=V(-0.05, 0.52, 0.86), su=D(0, -0.2, 1), rd=D(-0.2, 1, 0.1))
    rec = dict(look_dir=D(0, 1, 0), hip=V(0.0, -0.01, 0.88))
    over = dict(hip=V(0.0, 0.03, 0.925), sc=V(-0.05, 0.63, 0.88), su=D(0, -0.12, 1), s0=(4, 0, 0),
                rg=V(0.43, 0.28, 1.10), rd=D(-0.2, 1, 0.02))
    return keys([(0, g, "io"), (2, hit, "snap"), (4, peak, "out"), (6, hold, "io"), (9, rec, "io"),
                 (11, over, "io"), (16, guard(), "io")],
                step(6, "r", r1, (0.24, -0.29), -55, dur=4, lift=0.035)), False


def _heels(p, a):
    d = _rear_heel(p, a, "l")
    d.update(_rear_heel(p, a, "r"))
    return d


@move
def l_wallop():
    """Wallop (the game hops him at 0.15 s; he lands and the blow lands at 0.52 s): down into the legs with the lance
    swept up, a push up through both feet, the lance raised over and behind the head in the air with the chest
    arched back and the board flung out wide, then he comes down: the feet first, the point driven into the ground
    ahead, and the landing soaked up deep in the knees; he rises over the rear foot and re-steps, one foot at a time"""
    a = stance()
    crouch = dict(hip=V(0.0, -0.02, 0.90), hr=(14, -28, -2), s0=(4, 3, 0), s1=(3, 3, 0),
                  rg=V(0.54, 0.08, 1.36), rd=D(0.1, 0.5, 1), rk=D(0.2, 1, 0),
                  sc=V(-0.24, 0.5, 0.76), sf=D(-0.45, 1, 0), look_dir=D(0, 1, 0.1))
    push = dict(hip=V(0.0, 0.03, 1.10), hr=(6, -24, -1), s0=(1, 3, 0), s1=(0, 3, 0), s2=(0, 3, 0),
                rg=V(0.50, 0.04, 1.62), rd=D(-0.15, 0.2, 1), **_heels(40, a))
    air = dict(hip=V(0.0, 0.0, 1.08), hr=(2, -22, 0), s0=(-1, 3, 0), s1=(-2, 3, 0), s2=(-1, 3, 0),
               lf=V(-0.22, 0.14, 0.50), lfp=-10, ltb=0.0, rf=V(0.22, -0.14, 0.46), rfp=20, rtb=0.0,
               rg=V(0.50, -0.04, 1.80), rd=D(-0.12, -0.4, 1), rk=D(0.2, 1, 0),
               sc=V(-0.42, 0.35, 0.95), sf=D(-0.6, 1, 0.05))
    top = dict(hip=V(0.0, 0.0, 1.07), hr=(-2, -22, 0), s0=(-5, 3, 0), s1=(-7, 3, 0), s2=(-6, 3, 0),
               lf=V(-0.22, 0.16, 0.55), rf=V(0.22, -0.12, 0.50),
               rg=V(0.50, -0.08, 1.88), rd=D(-0.1, -0.7, 1), sc=V(-0.42, 0.33, 0.95), sf=D(-0.5, 1, 0),
               look_dir=D(0, 1, 0.05))
    reach = dict(hip=V(0.0, 0.06, 1.02), hr=(10, -18, 0), s0=(2, 3, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                 lf=V(-0.23, 0.27, 0.26), lfp=8, rf=V(0.23, -0.24, 0.24), rfp=10,
                 rg=V(0.42, 0.40, 1.62), rd=D(-0.3, 1, 0.6), sc=V(-0.45, 0.42, 0.86), sf=D(-0.7, 1, 0),
                 look_dir=D(0, 1, -0.2))
    slam = dict(rg=V(0.36, 0.64, 0.94), rd=D(-0.38, 1, -0.55), rk=D(1, 0, -0.3),
                sc=V(-0.42, 0.46, 0.76), su=D(-0.1, -0.05, 1), sf=D(-0.65, 1, 0), look_dir=D(0, 1, -0.35))
    lf1, rf1 = (-0.23, 0.30), (0.23, -0.28)
    contact = dict(hip=V(0.0, 0.12, 0.93), hr=(16, -14, 0), s0=(3, 3, 0), s1=(3, 3, 0), s2=(2, 3, 0),
                   **_flat("l", lf1), **_flat("r", rf1))
    sink = dict(hip=V(0.0, 0.12, 0.80), hr=(22, -14, 0), s0=(5, 3, 0), s1=(6, 3, 0), s2=(4, 3, 0),
                look_dir=D(0, 1, -0.5))
    hold = dict(hip=V(0.0, 0.11, 0.81), rg=V(0.36, 0.62, 0.93), rd=D(-0.38, 1, -0.55))
    rise = dict(hip=V(0.0, -0.08, 1.0), hr=(12, -22, -1), s0=(3, 3, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                rg=V(0.34, 0.36, 1.06), rd=D(-0.1, 1, 0.0), sc=V(-0.2, 0.56, 0.80), su=D(0, -0.09, 1),
                sf=D(-0.35, 1, 0), look_dir=D(0, 1, 0))
    fwd = dict(hip=V(0.0, 0.10, 1.04))
    # the point comes over and down through the strike: level ahead, then in the ground (not a one-frame pop)
    strike = dict(rg=V(0.40, 0.58, 1.12), rd=D(-0.36, 1, -0.2))
    return keys([(0, a, "io"), (3, crouch, "io"), (5, push, "out"), (9, air, "out"), (12, top, "io"),
                 (15, reach, "in"), (16, strike, "lin"), (17, slam, "in"), (18, contact, "in"), (21, sink, "out"), (24, hold, "lin"),
                 (29, rise, "io"), (35, fwd, "io"), (45, stance(), "io")],
                step(29, "l", lf1, L0, -12, dur=5, lift=0.04),
                step(35, "r", rf1, R0, -50, dur=5, lift=0.04)), False


@move
def l_lunge():
    """Lunge (the game carries him up to 13 m in under 0.5 s): down and forward behind the board, the rear leg
    driving long, held in the skating drive while he travels; the rear foot is brought up under him, the front foot
    plants, then the hips go back and the feet are re-stepped, one at a time"""
    a = stance()
    crouch = dict(hip=V(0.0, 0.0, 0.97), hr=(14, -26, -1), sc=V(-0.1, 0.62, 0.92), su=D(0, 0.0, 1), sf=D(-0.05, 1, 0),
                  rg=V(0.38, 0.24, 1.06), rd=D(-0.14, 1, 0.05))
    drive = dict(hip=V(0.0, 0.10, 0.94), hr=(22, -22, 0), s0=(3, 2, 0), s1=(3, 2, 0), s2=(2, 2, 0),
                 lf=V(-0.2, 0.42, ANKLE + 0.02), lfp=-6, rfy=-30,
                 sc=V(-0.06, 0.62, 1.00), su=D(0, 0.03, 1), sf=D(0.0, 1, -0.03),
                 rg=V(0.38, 0.32, 1.06), rd=D(-0.16, 1, 0.02), look_dir=D(0, 1, -0.12))
    drive.update(_rear_heel(32, dict(rf=V(0.22, -0.49, ANKLE), rfy=-30), "r"))
    drift = dict(hip=V(0.0, 0.09, 0.95), sc=V(-0.06, 0.61, 0.99))
    drift.update(_rear_heel(32, dict(rf=V(0.22, -0.49, ANKLE), rfy=-30), "r"))
    bring = dict(rf=V(0.22, -0.42, ANKLE + 0.05), rfp=-4, rtb=0.0, rfy=-40)
    lf1, rf1 = (-0.21, 0.30), (0.22, -0.30)
    plant = dict(hip=V(0.0, 0.10, 0.92), hr=(16, -24, -1), look_dir=D(0, 1, 0), rfy=-45,
                 **_flat("l", lf1), **_flat("r", rf1))
    back = dict(hip=V(0.0, -0.06, 1.0), hr=(10, -25, -1), s0=(2, 4, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                sc=V(-0.15, 0.58, 0.82), su=D(0, -0.09, 1), sf=D(-0.27, 1, 0), rg=V(0.31, 0.24, 1.10),
                rd=D(-0.06, 1, 0.2))
    fwd = dict(hip=V(0.0, 0.08, 1.05))
    return keys([(0, a, "io"), (3, crouch, "io"), (6, drive, "out"), (16, drift, "lin"), (19, bring, "io"),
                 (21, plant, "io"), (25, back, "io"), (31, fwd, "io"), (41, stance(), "io")],
                step(25, "l", lf1, L0, -12, dur=5, lift=0.04),
                step(31, "r", rf1, R0, -45, dur=5, lift=0.04), [(38, {"rfy": -50}, "io")]), False


@move
def l_leap_slam():
    """Leap (the game splits it at 0.367 s: the gather and spring, then the flight and landing; he lands at ~1.2 s):
    a deep gather, a push up through both feet, legs tucked in the air, the lance raised over and behind the head with
    the chest arched and the board flung wide, then he comes down feet first, drives the point into the ground and
    absorbs the landing deep in his knees; he rises over the rear foot and re-steps, one foot at a time"""
    a = stance()
    gather = dict(hip=V(0.0, -0.02, 0.86), hr=(18, -26, -1), s0=(4, 3, 0), s1=(4, 3, 0),
                  rg=V(0.47, -0.08, 1.0), rd=D(0.08, 1, 0.3), sc=V(-0.2, 0.5, 0.72), sf=D(-0.3, 1, 0))
    push = dict(hip=V(0.0, 0.05, 1.08), hr=(8, -22, 0), s0=(2, 3, 0), s1=(1, 3, 0),
                rg=V(0.52, 0.04, 1.30), rd=D(0.1, 0.5, 1), rk=D(0.2, 1, 0), **_heels(40, a))
    spring = dict(hip=V(0.0, 0.06, 1.1), lf=V(-0.21, 0.22, 0.24), lfp=35, ltb=30, rf=V(0.21, -0.12, 0.22), rfp=40,
                  rtb=30, rg=V(0.52, 0.06, 1.42))
    tuck = dict(hip=V(0.0, 0.02, 1.1), hr=(2, -22, 0), s0=(-1, 3, 0), s1=(-2, 3, 0), s2=(-1, 3, 0),
                lf=V(-0.22, 0.24, 0.55), lfp=-6, ltb=0.0, rf=V(0.22, -0.12, 0.50), rfp=24, rtb=0.0,
                rg=V(0.52, -0.04, 1.80), rd=D(-0.15, -0.4, 1), rk=D(0.2, 1, 0),
                sc=V(-0.42, 0.33, 0.95), sf=D(-0.6, 1, 0.05), look_dir=D(0, 1, -0.1))
    apex = dict(hip=V(0.0, 0.02, 1.1), hr=(-2, -22, 0), s0=(-5, 3, 0), s1=(-7, 3, 0), s2=(-6, 3, 0),
                rg=V(0.50, -0.08, 1.88), rd=D(-0.1, -0.7, 1), sc=V(-0.42, 0.33, 0.95), sf=D(-0.5, 1, 0),
                look_dir=D(0, 1, -0.25))
    reach = dict(hip=V(0.0, 0.06, 1.05), hr=(10, -18, 0), s0=(2, 3, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                 lf=V(-0.23, 0.30, 0.30), lfp=-4, rf=V(0.23, -0.24, 0.28), rfp=8,
                 rg=V(0.44, 0.34, 1.62), rd=D(-0.3, 1, 0.8), sc=V(-0.4, 0.44, 0.88), sf=D(-0.5, 1, 0),
                 look_dir=D(0, 1, -0.2))
    lf1, rf1 = (-0.24, 0.32), (0.24, -0.28)
    slam = dict(hip=V(0.0, 0.12, 0.96), hr=(16, -14, 0), s0=(3, 3, 0), s1=(3, 3, 0), s2=(2, 3, 0),
                rg=V(0.39, 0.68, 0.92), rd=D(-0.46, 1, -0.6), rk=D(1, 0, -0.3),
                sc=V(-0.46, 0.44, 0.78), su=D(-0.12, -0.05, 1), sf=D(-0.7, 1, 0), look_dir=D(0, 1, -0.4),
                **_flat("l", lf1), **_flat("r", rf1))
    sink = dict(hip=V(0.0, 0.13, 0.78), hr=(24, -14, 0), s0=(5, 3, 0), s1=(6, 3, 0), s2=(4, 3, 0),
                rg=V(0.40, 0.66, 0.91), rd=D(-0.48, 1, -0.58), look_dir=D(0, 1, -0.55))
    hold = dict(hip=V(0.0, 0.12, 0.79), rg=V(0.40, 0.64, 0.9), rd=D(-0.48, 1, -0.58))
    strike = dict(rg=V(0.41, 0.60, 1.12), rd=D(-0.42, 1, -0.22))
    rise = dict(hip=V(0.0, -0.08, 1.0), hr=(12, -22, -1), s0=(3, 3, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                rg=V(0.34, 0.36, 1.06), rd=D(-0.1, 1, 0.05), sc=V(-0.2, 0.56, 0.80), su=D(0, -0.09, 1),
                sf=D(-0.35, 1, 0), look_dir=D(0, 1, 0))
    fwd = dict(hip=V(0.0, 0.10, 1.04))
    return keys([(0, a, "io"), (6, gather, "io"), (9, push, "out"), (11, spring, "out"), (18, tuck, "out"),
                 (25, apex, "io"), (32, reach, "in"), (36, strike, "lin"), (37, slam, "in"), (40, sink, "out"), (44, hold, "lin"),
                 (49, rise, "io"), (55, fwd, "io"), (65, stance(), "io")],
                step(49, "l", lf1, L0, -12, dur=5, lift=0.04),
                step(55, "r", rf1, R0, -50, dur=5, lift=0.04)), False


@move
def l_spring():
    """Spring Attack (the game plays 0-0.17 s slowly as the gather, then hops him at once; the blow at 0.53 s, he
    lands just after): weight sunk on the rear leg with the point low and aimed; the push off it done in two frames,
    the front knee driving up; the lance driven up and forward into the foe from below at the top; down onto both
    feet, the landing taken in the knees, then the front foot and the rear re-stepped to the stance"""
    a = stance()
    gather = dict(hip=V(0.0, -0.04, 0.92), hr=(12, -30, -2), s0=(3, 3, 0), s1=(3, 3, 0),
                  rg=V(0.50, 0.0, 1.06), rd=D(0.0, 1, -0.05), sc=V(-0.15, 0.54, 0.76))
    push = dict(hip=V(0.0, 0.08, 1.08), hr=(14, -20, 0), lf=V(-0.21, 0.30, 0.30), lfp=-12, ltb=0.0,
                rg=V(0.48, 0.18, 1.12), rd=D(-0.04, 1, 0.18), sc=V(-0.25, 0.62, 0.83))
    push.update(_rear_heel(40, a))
    air = dict(hip=V(0.0, 0.12, 1.1), lf=V(-0.21, 0.42, 0.40), lfp=-10, rf=V(0.21, -0.26, 0.38), rfp=30, rtb=10,
               rg=V(0.32, 0.40, 1.20), rd=D(-0.14, 1, 0.3), sc=V(-0.25, 0.66, 0.87), sf=D(-0.30, 1, 0.05))
    hit = dict(hip=V(0.0, 0.16, 1.08), hr=(10, -12, 0), s1=(2, 5, 0), s2=(1, 5, 0),
               lf=V(-0.21, 0.40, 0.26), lfp=-8, rf=V(0.21, -0.24, 0.28), rfp=24,
               rg=V(0.40, 0.70, 1.40), rd=D(-0.3, 1, 0.42), sc=V(-0.14, 0.66, 0.84), sf=D(-0.15, 1, 0.05),
               look_dir=D(0, 1, 0.2), P_RE=V(0.25, 0, 0.1))
    over = dict(rg=V(0.40, 0.72, 1.40), rd=D(-0.3, 1, 0.37))
    lf1, rf1 = (-0.21, 0.36), (0.21, -0.20)
    contact = dict(hip=V(0.0, 0.12, 0.98), hr=(14, -18, -1), **_flat("l", lf1), **_flat("r", rf1))
    absorb = dict(hip=V(0.0, 0.12, 0.87), look_dir=D(0, 1, 0))
    settle = dict(rg=V(0.44, 0.40, 1.12), rd=D(-0.2, 1, 0.2), sc=V(-0.18, 0.6, 0.82), sf=D(-0.27, 1, 0),
                  P_RE=V(0, 0, 0))
    back = dict(hip=V(0.0, -0.04, 1.02), hr=(10, -24, -1))
    fwd = dict(hip=V(0.0, 0.06, 1.05))
    return keys([(0, a, "io"), (5, gather, "io"), (8, push, "out"), (12, air, "io"), (16, hit, "snap"),
                 (18, over, "out"), (19, contact, "in"), (22, absorb, "out"), (24, settle, "io"), (27, back, "io"),
                 (33, fwd, "io"), (41, stance(), "io")],
                step(27, "l", lf1, L0, -12, dur=5, lift=0.04),
                step(33, "r", rf1, R0, -50, dur=4, lift=0.03)), False


ALL = ["l_idle_loop", "l_guard_loop", "l_walk_loop", "l_run_loop", "l_charge_loop", "l_gwalk_f_loop", "l_gwalk_b_loop",
       "l_gwalk_l_loop", "l_gwalk_r_loop", "l_thrust_1", "l_thrust_2", "l_thrust_3", "l_shield_bash", "l_block_hit",
       "l_wallop", "l_lunge", "l_leap_slam", "l_spring"]
