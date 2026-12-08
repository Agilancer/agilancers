# The Lancer's moves (exec'd by lancer_anims.py, which supplies V, D, rot, MOVES, move ...).
# Game metres, his frame: r = right, f = forward, u = up. He faces the aim; "yaw -25" turns him 25 deg to his right
# (left shoulder leading, behind the shield). Measured on the armour rig: hips 1.10 standing, hip joints +-0.135 at
# 1.08, thigh 0.44, shin 0.49, ankle 0.154 off the floor with the foot flat, shoulders +-0.23 at 1.53, upper arm 0.25,
# forearm 0.23, breastplate front 0.25 ahead of the spine, pauldrons 1.47-1.74, helmet top 1.95.
#
# The shield is a 0.61 x 1.31 m tower board held as a tower shield is: by one horizontal handle across the middle of
# its back, in the fist, the arm hanging nearly straight in the stance and bent in the guard. The controls name the
# board itself: sc = its centre (the fist is 4 cm above it), su = its up, sf = where its painted face looks. A board
# asked for beyond the arm's reach comes back to it (lancer_anims.apply).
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
        "sc": V(-0.15, 0.58, 0.97), "su": D(0, -0.09, 1), "sf": D(-0.27, 1, 0), "look_dir": D(0, 1, 0),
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
               sc=V(-0.13, 0.60, 0.93), su=D(0, -0.14, 1), sf=D(0.02, 1, 0),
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
                      sc=V(-0.15, 0.58, 0.97 - 0.008 * b2), rg=V(0.30, 0.24 - 0.006 * b2, 1.10 - 0.012 * b2),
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
                   sc=V(-0.17 + hr_ * 0.5, 0.52, 0.99 + dzl), su=D(0, -0.07 - 0.6 * dzl, 1), sf=D(-0.33, 1, 0),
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
                   sc=V(-0.22, 0.46 - pump, 1.03 + dz * 0.6 + lag * 0.5), su=D(0, -0.12, 1), sf=D(-0.45, 1, 0),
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
                  sc=V(-0.13 + hr_ * 0.4, 0.60, 0.93 + dz), rg=V(0.43 + hr_ * 0.4, 0.26, 1.10 + dz))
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
    """a thrust from the couch (hit at 0.22 s): the fist draws back to the hip already aimed, the front foot steps
    22 cm, the rear leg drives the hips forward over a bent front knee and the shoulder turns through behind the
    point, which runs out 90 cm along the line; it overshoots a touch and holds there;
    the hips come back over the rear foot and the front foot is set back"""
    a = stance()
    lf1 = (-0.21, 0.39)
    wind = dict(hip=V(0.0, -0.03, 1.04), hr=(8, -36, -1), rg=V(0.42, 0.06, 1.10), rd=D(0.04, 1, 0.02))
    drive = dict(hip=V(0.0, 0.30, 1.0), hr=(13, -5, 0), s1=(3, 5, 0), s2=(2, 6, 0))
    drive.update(_rear_heel(28, a))
    hit = dict(rg=V(0.25, 0.92, 1.20), rd=D(-0.04, 1, 0.05), sc=V(-0.18, 0.74, 1.02), sf=D(-0.15, 1, 0))
    over = dict(rg=V(0.25, 0.95, 1.20), rd=D(-0.04, 1, 0.0), s1=(5.5, 5, 0))
    settle = dict(rg=V(0.26, 0.90, 1.195), rd=D(-0.04, 1, 0.05), s1=(3, 5, 0), hip=V(0.0, 0.28, 1.005))
    back = dict(hip=V(0.0, -0.02, 1.06), hr=(8, -25, -1), rg=V(0.29, 0.36, 1.12), rd=D(-0.05, 1, 0.16),
                s1=(2, 3, 0), s2=(1, 3, 0), sc=V(-0.15, 0.6, 0.97), sf=D(-0.25, 1, 0))
    back.update(_flat("r", R0))
    return keys([(0, a, "io"), (3, wind, "io"), (7, drive, "io"), (7, hit, "snap"), (9, over, "out"), (13, settle, "io"),
                 (17, back, "io"), (26, stance(), "io")],
                step(1, "l", L0, lf1, -12, dur=5, lift=0.035),
                step(17, "l", lf1, L0, -12, dur=5, lift=0.035)), False


@move
def l_thrust_2():
    """the second jab, higher (hit at 0.22 s): drawn back high and already aimed, driven to the throat line off the
    rear leg (the feet stay put, the rear heel comes up); overshoot, settle, back to the stance"""
    a = stance()
    wind = dict(hip=V(0.0, -0.03, 1.04), hr=(7, -36, -1), rg=V(0.42, 0.05, 1.22), rd=D(-0.12, 1, 0.10))
    drive = dict(hip=V(0.0, 0.21, 1.02), hr=(12, -5, 0), s1=(3, 5, 0), s2=(2, 6, 0))
    drive.update(_rear_heel(24, a))
    hit = dict(rg=V(0.29, 0.81, 1.30), rd=D(-0.17, 1, 0.08), sc=V(-0.18, 0.68, 1.05), sf=D(-0.18, 1, 0))
    over = dict(rg=V(0.29, 0.84, 1.30), rd=D(-0.17, 1, 0.03), s1=(5.5, 5, 0))
    settle = dict(rg=V(0.30, 0.78, 1.285), rd=D(-0.17, 1, 0.08), s1=(3, 5, 0), hip=V(0.0, 0.19, 1.025))
    down = dict(hip=V(0.0, 0.05, 1.06), hr=(8, -22, -1))
    down.update(_flat("r", R0))
    return keys([(0, a, "io"), (3, wind, "io"), (7, drive, "io"), (7, hit, "snap"), (9, over, "out"), (13, settle, "io"),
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
    hit = dict(rg=V(0.38, 0.88, 1.22), rd=D(-0.08, 1, -0.02), sc=V(-0.18, 0.74, 0.99), sf=D(-0.15, 1, 0),
               P_RE=V(0.25, 0, 0.1))
    lift = dict(sc=V(-0.16, 0.80, 0.95))    # the board goes out ahead of the stepping knee
    over = dict(rg=V(0.38, 0.91, 1.22), rd=D(-0.08, 1, -0.07), s1=(4.5, 5, 0))
    hold = dict(hip=V(0.0, 0.29, 0.995), rg=V(0.39, 0.85, 1.22), rd=D(-0.08, 1, -0.02), s1=(2, 5, 0))
    back = dict(hip=V(0.0, -0.02, 1.04), hr=(9, -22, -1), s0=(2, 4, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                rg=V(0.40, 0.42, 1.12), rd=D(-0.08, 1, 0.14), sc=V(-0.14, 0.62, 0.97), sf=D(-0.22, 1, 0),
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
    wind = dict(hip=V(0.0, -0.02, 1.03), hr=(8, -38, -2), sc=V(-0.17, 0.42, 1.03), sf=D(-0.3, 1, 0), **up)
    hit = dict(hip=V(0.0, 0.25, 0.99), hr=(16, -16, 0), s0=(1, 2, 0), s1=(1, 3, 0), s2=(0, 3, 0), lc=(0, -15, 0),
               sc=V(-0.04, 0.80, 0.92), su=D(0, -0.05, 1), sf=D(0.08, 1, 0), look_dir=D(0, 1, -0.14), **up)
    hit.update(_rear_heel(18, a))
    over = dict(sc=V(-0.04, 0.82, 0.915), s1=(3.5, 3, 0))
    hold = dict(sc=V(-0.04, 0.79, 0.91), hip=V(0.0, 0.24, 0.995), s1=(1, 3, 0), **up)
    back = dict(hip=V(0.0, -0.02, 1.045), hr=(9, -25, -1), s0=(2, 4, 0), s1=(2, 3, 0), s2=(1, 3, 0), lc=(0, 0, 0),
                look_dir=D(0, 1, 0), sc=V(-0.13, 0.62, 0.99), su=D(0, -0.09, 1), sf=D(-0.22, 1, 0))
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
               sc=V(-0.13, 0.50, 0.91), su=D(0, -0.24, 1), rg=V(0.43, 0.18, 1.07), rd=D(-0.2, 1, 0.12),
               look_dir=D(0, 1, 0.09), **_flat("r", r1))
    peak = dict(rd=D(-0.2, 1, 0.16), hip=V(0.0, -0.045, 0.835), look_dir=D(0, 1, 0.2))
    hold = dict(hip=V(0.0, -0.04, 0.84), sc=V(-0.13, 0.52, 0.91), su=D(0, -0.2, 1), rd=D(-0.2, 1, 0.1))
    rec = dict(look_dir=D(0, 1, 0), hip=V(0.0, -0.01, 0.88))
    over = dict(hip=V(0.0, 0.03, 0.925), sc=V(-0.13, 0.63, 0.93), su=D(0, -0.12, 1), s0=(4, 0, 0),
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
                  sc=V(-0.24, 0.5, 0.93), sf=D(-0.45, 1, 0), look_dir=D(0, 1, 0.1))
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
                 rg=V(0.42, 0.40, 1.62), rd=D(-0.3, 1, 0.6), sc=V(-0.45, 0.42, 1.03), sf=D(-0.7, 1, 0),
                 look_dir=D(0, 1, -0.2))
    slam = dict(rg=V(0.36, 0.64, 0.94), rd=D(-0.38, 1, -0.55), rk=D(1, 0, -0.3),
                sc=V(-0.42, 0.46, 0.93), su=D(-0.1, -0.05, 1), sf=D(-0.65, 1, 0), look_dir=D(0, 1, -0.35))
    lf1, rf1 = (-0.23, 0.30), (0.23, -0.28)
    contact = dict(hip=V(0.0, 0.12, 0.93), hr=(16, -14, 0), s0=(3, 3, 0), s1=(3, 3, 0), s2=(2, 3, 0),
                   **_flat("l", lf1), **_flat("r", rf1))
    sink = dict(hip=V(0.0, 0.12, 0.80), hr=(22, -14, 0), s0=(5, 3, 0), s1=(6, 3, 0), s2=(4, 3, 0),
                look_dir=D(0, 1, -0.5))
    hold = dict(hip=V(0.0, 0.11, 0.81), rg=V(0.36, 0.62, 0.93), rd=D(-0.38, 1, -0.55))
    rise = dict(hip=V(0.0, -0.08, 1.0), hr=(12, -22, -1), s0=(3, 3, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                rg=V(0.34, 0.36, 1.06), rd=D(-0.1, 1, 0.0), sc=V(-0.2, 0.56, 0.97), su=D(0, -0.09, 1),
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
                sc=V(-0.15, 0.58, 0.99), su=D(0, -0.09, 1), sf=D(-0.27, 1, 0), rg=V(0.31, 0.24, 1.10),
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
                  rg=V(0.47, -0.08, 1.0), rd=D(0.08, 1, 0.3), sc=V(-0.2, 0.5, 0.89), sf=D(-0.3, 1, 0))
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
                 rg=V(0.44, 0.34, 1.62), rd=D(-0.3, 1, 0.8), sc=V(-0.4, 0.44, 1.05), sf=D(-0.5, 1, 0),
                 look_dir=D(0, 1, -0.2))
    lf1, rf1 = (-0.24, 0.32), (0.24, -0.28)
    slam = dict(hip=V(0.0, 0.12, 0.96), hr=(16, -14, 0), s0=(3, 3, 0), s1=(3, 3, 0), s2=(2, 3, 0),
                rg=V(0.39, 0.68, 0.92), rd=D(-0.46, 1, -0.6), rk=D(1, 0, -0.3),
                sc=V(-0.46, 0.44, 0.95), su=D(-0.12, -0.05, 1), sf=D(-0.7, 1, 0), look_dir=D(0, 1, -0.4),
                **_flat("l", lf1), **_flat("r", rf1))
    sink = dict(hip=V(0.0, 0.13, 0.78), hr=(24, -14, 0), s0=(5, 3, 0), s1=(6, 3, 0), s2=(4, 3, 0),
                rg=V(0.40, 0.66, 0.91), rd=D(-0.48, 1, -0.58), look_dir=D(0, 1, -0.55))
    hold = dict(hip=V(0.0, 0.12, 0.79), rg=V(0.40, 0.64, 0.9), rd=D(-0.48, 1, -0.58))
    strike = dict(rg=V(0.41, 0.60, 1.12), rd=D(-0.42, 1, -0.22))
    rise = dict(hip=V(0.0, -0.08, 1.0), hr=(12, -22, -1), s0=(3, 3, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                rg=V(0.34, 0.36, 1.06), rd=D(-0.1, 1, 0.05), sc=V(-0.2, 0.56, 0.97), su=D(0, -0.09, 1),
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
                  rg=V(0.50, 0.0, 1.06), rd=D(0.0, 1, -0.05), sc=V(-0.15, 0.54, 0.93))
    push = dict(hip=V(0.0, 0.08, 1.08), hr=(14, -20, 0), lf=V(-0.21, 0.30, 0.30), lfp=-12, ltb=0.0,
                rg=V(0.48, 0.18, 1.12), rd=D(-0.04, 1, 0.18), sc=V(-0.25, 0.62, 1.00))
    push.update(_rear_heel(40, a))
    air = dict(hip=V(0.0, 0.12, 1.1), lf=V(-0.21, 0.42, 0.40), lfp=-10, rf=V(0.21, -0.26, 0.38), rfp=30, rtb=10,
               rg=V(0.32, 0.40, 1.20), rd=D(-0.14, 1, 0.3), sc=V(-0.25, 0.66, 1.04), sf=D(-0.30, 1, 0.05))
    hit = dict(hip=V(0.0, 0.16, 1.08), hr=(10, -12, 0), s1=(2, 5, 0), s2=(1, 5, 0),
               lf=V(-0.21, 0.40, 0.26), lfp=-8, rf=V(0.21, -0.24, 0.28), rfp=24,
               rg=V(0.40, 0.70, 1.40), rd=D(-0.3, 1, 0.42), sc=V(-0.14, 0.66, 1.01), sf=D(-0.15, 1, 0.05),
               look_dir=D(0, 1, 0.2), P_RE=V(0.25, 0, 0.1))
    over = dict(rg=V(0.40, 0.72, 1.40), rd=D(-0.3, 1, 0.37))
    lf1, rf1 = (-0.21, 0.36), (0.21, -0.20)
    contact = dict(hip=V(0.0, 0.12, 0.98), hr=(14, -18, -1), **_flat("l", lf1), **_flat("r", rf1))
    absorb = dict(hip=V(0.0, 0.12, 0.87), look_dir=D(0, 1, 0))
    settle = dict(rg=V(0.44, 0.40, 1.12), rd=D(-0.2, 1, 0.2), sc=V(-0.18, 0.6, 0.99), sf=D(-0.27, 1, 0),
                  P_RE=V(0, 0, 0))
    back = dict(hip=V(0.0, -0.04, 1.02), hr=(10, -24, -1))
    fwd = dict(hip=V(0.0, 0.06, 1.05))
    return keys([(0, a, "io"), (5, gather, "io"), (8, push, "out"), (12, air, "io"), (16, hit, "snap"),
                 (18, over, "out"), (19, contact, "in"), (22, absorb, "out"), (24, settle, "io"), (27, back, "io"),
                 (33, fwd, "io"), (41, stance(), "io")],
                step(27, "l", lf1, L0, -12, dur=5, lift=0.04),
                step(33, "r", rf1, R0, -50, dur=4, lift=0.03)), False


# ---- the rest of his skills -------------------------------------------------------------------------------------------
# Until these he borrowed a pack's unarmed moves for the casts, the stomp and the rest, and lance and board flew
# about as if he wore a shirt. These are his own, made for the plate and cleared like the others. Frame numbers at
# 30 fps; the game's times (skills.gd) and the rate it plays each at are noted.

@move
def l_backstep():
    """Backstep (the game throws him back and up at once and plays this at 1.6x; he is down again at frame 18): a
    push off both feet, the knees drawn up only a little (he is heavy), the board kept between him and the foe; the
    rear foot finds the ground first, then the front, the landing taken low behind the board; he rises and re-steps"""
    a = stance()
    push = dict(hip=V(0.0, -0.05, 1.09), hr=(2, -25, -1), s0=(0, 4, 0), s1=(-1, 3, 0),
                sc=V(-0.12, 0.57, 1.03), rg=V(0.32, 0.21, 1.12), **_heels(34, a))
    air = dict(hip=V(0.0, -0.04, 1.06), hr=(-3, -24, 0), s0=(-2, 4, 0), s1=(-2, 3, 0), s2=(-1, 3, 0),
               lf=V(-0.21, 0.27, 0.34), lfp=-16, ltb=0.0, rf=V(0.22, -0.20, 0.32), rfp=10, rtb=0.0,
               sc=V(-0.10, 0.61, 0.92), su=D(0, -0.12, 1), sf=D(-0.1, 1, 0),
               rg=V(0.36, 0.22, 1.14), rd=D(-0.1, 1, 0.12), look_dir=D(0, 1, -0.06))
    reach = dict(hip=V(0.0, -0.03, 1.04), hr=(4, -25, 0), lf=V(-0.21, 0.22, 0.26), lfp=-6,
                 rf=V(0.24, -0.30, 0.22), rfp=16, rtb=8)
    lf1, rf1 = (-0.22, 0.22), (0.24, -0.30)
    contact = dict(hip=V(0.0, -0.04, 0.99), hr=(10, -26, -1), s0=(3, 3, 0), s1=(3, 3, 0), s2=(2, 3, 0),
                   **_flat("l", lf1), **_flat("r", rf1))
    sink = dict(hip=V(0.0, -0.05, 0.90), hr=(14, -27, -1), sc=V(-0.08, 0.60, 1.03), su=D(0, -0.12, 1),
                sf=D(-0.02, 1, 0), rg=V(0.40, 0.24, 1.08), rd=D(-0.14, 1, 0.06), look_dir=D(0, 1, 0))
    rise = dict(hip=V(0.0, -0.02, 1.03), hr=(9, -25, -1), s0=(2, 4, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                sc=V(-0.14, 0.58, 0.98), su=D(0, -0.09, 1), sf=D(-0.25, 1, 0), rg=V(0.31, 0.24, 1.10),
                rd=D(-0.06, 1, 0.2))
    return keys([(0, a, "io"), (2, push, "out"), (8, air, "out"), (15, reach, "lin"), (19, contact, "in"),
                 (22, sink, "out"), (28, rise, "io"), (38, stance(), "io")],
                step(28, "r", rf1, R0, -50, dur=4, lift=0.03),
                step(33, "l", lf1, L0, -12, dur=4, lift=0.03)), False


@move
def l_shout():
    """Challenging Shout (the cry at 0.35 s; Iron Will and Adrenaline Rush play it at 1.4x, their burst at 0.3 s): a
    breath taken low behind the board, then the chest thrown open, the head back, the lance thrust up and out and the
    board swept wide as he roars; it holds a moment and he gathers himself back into the stance"""
    a = stance()
    fill = dict(hip=V(0.0, 0.0, 1.02), hr=(11, -24, 0), s0=(4, 3, 0), s1=(5, 2, 0), s2=(4, 2, 0),
                rg=V(0.34, 0.17, 1.04), rd=D(-0.02, 1, 0.1), sc=V(-0.15, 0.52, 0.95), look_dir=D(0, 1, -0.28))
    roar = dict(hip=V(0.0, 0.05, 1.09), hr=(2, -12, 0), s0=(-3, 2, 0), s1=(-5, 2, 0), s2=(-5, 1, 0),
                rg=V(0.52, 0.10, 1.50), rd=D(0.3, 0.3, 1), rk=D(0.2, 1, 0),
                sc=V(-0.46, 0.34, 1.05), su=D(-0.12, -0.05, 1), sf=D(-0.75, 1, 0), look_dir=D(0, 1, 0.34))
    roar.update(_heels(10, a))
    over = dict(s1=(-7, 2, 0), rg=V(0.53, 0.10, 1.55), look_dir=D(0, 1, 0.4))
    hold = dict(hip=V(0.0, 0.05, 1.085), s1=(-5, 2, 0), rg=V(0.52, 0.10, 1.51), look_dir=D(0, 1, 0.3))
    down = dict(hip=V(0.0, 0.02, 1.05), hr=(7, -22, -1), s0=(1, 4, 0), s1=(1, 3, 0), s2=(0, 3, 0),
                rg=V(0.38, 0.20, 1.24), rd=D(0.02, 1, 0.55), rk=D(1, 0, -0.3),
                sc=V(-0.24, 0.50, 0.99), su=D(0, -0.09, 1), sf=D(-0.4, 1, 0), look_dir=D(0, 1, 0.05),
                **_flat("l", L0), **_flat("r", R0))
    return keys([(0, a, "io"), (6, fill, "io"), (11, roar, "snap"), (13, over, "out"), (20, hold, "io"),
                 (26, down, "io"), (34, stance(), "io")]), False


@move
def l_throw():
    """the chain cast from the board (Leash lets it go at 0.22 s at 1.3x, frame 9; Spiked Bombs at 0.3 s at 1.2x,
    frame 11): the board drawn back to the shoulder with the hips wound to the right, then punched out to arm's
    length and up as the hips come square; it hangs there a moment, and comes back"""
    a = stance()
    wind = dict(hip=V(0.0, -0.03, 1.04), hr=(8, -40, -2), s1=(2, 0, 0), s2=(1, -2, 0),
                sc=V(-0.20, 0.42, 1.07), sf=D(-0.4, 1, 0), rg=V(0.33, 0.19, 1.10), rd=D(-0.02, 1, 0.26))
    out = dict(hip=V(0.0, 0.14, 1.03), hr=(11, -8, 0), s0=(2, 5, 0), s1=(2, 6, 0), s2=(1, 6, 0), lc=(0, -12, 0),
               sc=V(-0.10, 0.84, 1.02), su=D(0, 0.10, 1), sf=D(0.0, 1, -0.10),
               rg=V(0.36, 0.14, 1.08), rd=D(0.02, 1, 0.3))
    out.update(_rear_heel(16, a))
    over = dict(sc=V(-0.10, 0.87, 1.03), s1=(3.5, 6, 0))
    hold = dict(sc=V(-0.10, 0.82, 1.01), hip=V(0.0, 0.13, 1.035), s1=(2, 6, 0))
    back = dict(hip=V(0.0, 0.0, 1.06), hr=(8, -25, -1), s0=(2, 4, 0), s1=(2, 3, 0), s2=(1, 3, 0), lc=(0, 0, 0),
                sc=V(-0.15, 0.60, 0.99), su=D(0, -0.09, 1), sf=D(-0.27, 1, 0), rg=V(0.30, 0.24, 1.10),
                rd=D(-0.06, 1, 0.22))
    back.update(_flat("r", R0))
    return keys([(0, a, "io"), (4, wind, "io"), (9, out, "snap"), (11, over, "out"), (15, hold, "io"),
                 (21, back, "io"), (28, stance(), "io")]), False


@move
def l_chains():
    """Chained Leash (the chains burst out at 0.4 s, frame 12, and haul at 0.54 s, frame 16): down behind the board,
    then it is thrown up and forward over his head as the chains fly; he drops his weight back and drags it down to
    his chest, hauling them all in; settles"""
    a = stance()
    gather = dict(hip=V(0.0, 0.0, 0.94), hr=(14, -26, -1), s0=(4, 2, 0), s1=(4, 2, 0),
                  sc=V(-0.10, 0.56, 1.01), su=D(0, -0.1, 1), sf=D(-0.05, 1, 0),
                  rg=V(0.38, 0.20, 1.04), rd=D(-0.1, 1, 0.1), look_dir=D(0, 1, -0.15))
    burst = dict(hip=V(0.0, 0.06, 1.08), hr=(4, -14, 0), s0=(-1, 3, 0), s1=(-3, 3, 0), s2=(-3, 2, 0),
                 sc=V(-0.16, 0.66, 1.34), su=D(0, 0.22, 1), sf=D(-0.05, 1, -0.22),
                 rg=V(0.46, 0.12, 1.16), rd=D(0.12, 1, 0.35), look_dir=D(0, 1, 0.15))
    burst.update(_heels(12, a))
    over = dict(sc=V(-0.16, 0.68, 1.37))
    haul = dict(hip=V(0.0, -0.08, 0.92), hr=(12, -30, -2), s0=(3, 2, 0), s1=(3, 1, 0), s2=(2, 1, 0),
                sc=V(-0.14, 0.46, 1.01), su=D(0, -0.16, 1), sf=D(-0.2, 1, 0),
                rg=V(0.36, 0.17, 1.02), rd=D(-0.08, 1, 0.16), look_dir=D(0, 1, -0.1),
                **_flat("l", L0), **_flat("r", R0))
    settle = dict(hip=V(0.0, -0.06, 0.95))
    return keys([(0, a, "io"), (6, gather, "io"), (12, burst, "snap"), (14, over, "out"), (20, haul, "io"),
                 (24, settle, "io"), (36, stance(), "io")]), False


@move
def l_place():
    """Caltrop Mines (they scatter at 0.35 s at 1.2x, frame 12-13): a quick duck behind the board, its foot set on
    the ground and the lance laid low, as the mines are loosed round him; and up"""
    a = stance()
    duck = dict(hip=V(0.0, 0.02, 0.80), hr=(20, -26, -1), s0=(6, 2, 0), s1=(6, 2, 0), s2=(4, 1, 0),
                sc=V(-0.10, 0.60, 0.69), su=D(0, -0.06, 1), sf=D(-0.05, 1, 0),
                rg=V(0.42, 0.22, 0.90), rd=D(-0.12, 1, -0.2), look_dir=D(0, 1, -0.4))
    duck.update(_rear_heel(22, a))
    press = dict(hip=V(0.0, 0.02, 0.78))
    hold = dict(hip=V(0.0, 0.02, 0.79), look_dir=D(0, 1, -0.2))
    up = dict(hip=V(0.0, 0.02, 1.0), hr=(11, -25, -1), s0=(3, 4, 0), s1=(3, 3, 0), s2=(2, 3, 0),
              sc=V(-0.14, 0.59, 0.95), su=D(0, -0.09, 1), sf=D(-0.22, 1, 0), rg=V(0.33, 0.24, 1.06),
              rd=D(-0.07, 1, 0.12), look_dir=D(0, 1, 0), **_flat("r", R0))
    return keys([(0, a, "io"), (10, duck, "io"), (13, press, "out"), (18, hold, "io"), (24, up, "io"),
                 (32, stance(), "io")]), False


@move
def l_cast():
    """the lance thrust at the sky (Spinning Hammers at frame 12, Lance Storm 13, Judgement): gathered low at the
    hip, then driven straight up to the full reach of the arm, the chest lifted and the eyes after it; it holds, and
    comes down the way it went"""
    a = stance()
    gather = dict(hip=V(0.0, 0.0, 1.0), hr=(12, -28, -1), s0=(4, 3, 0), s1=(4, 3, 0),
                  rg=V(0.42, 0.10, 0.98), rd=D(0.0, 1, 0.5), sc=V(-0.14, 0.54, 0.95), look_dir=D(0, 1, -0.1))
    up = dict(hip=V(0.0, 0.05, 1.10), hr=(0, -14, 0), s0=(-2, 3, 0), s1=(-4, 3, 0), s2=(-3, 2, 0),
              rg=V(0.48, 0.10, 1.90), rd=D(0.02, 0.12, 1), rk=D(0.2, 1, 0),
              sc=V(-0.22, 0.50, 1.01), su=D(0, -0.1, 1), sf=D(-0.35, 1, 0), look_dir=D(0.05, 1, 0.55))
    up.update(_heels(14, a))
    over = dict(rg=V(0.48, 0.10, 1.95), s1=(-6, 3, 0))
    hold = dict(rg=V(0.48, 0.10, 1.90), s1=(-4, 3, 0), hip=V(0.0, 0.05, 1.095))
    down = dict(hip=V(0.0, 0.03, 1.05), hr=(6, -22, -1), s0=(1, 4, 0), s1=(0, 3, 0), s2=(0, 3, 0),
                rg=V(0.38, 0.20, 1.40), rd=D(-0.03, 1, 0.7), rk=D(1, 0, -0.3),
                sc=V(-0.17, 0.56, 0.98), sf=D(-0.3, 1, 0), look_dir=D(0, 1, 0.15),
                **_flat("l", L0), **_flat("r", R0))
    return keys([(0, a, "io"), (5, gather, "io"), (12, up, "snap"), (14, over, "out"), (21, hold, "io"),
                 (28, down, "io"), (36, stance(), "io")]), False


@move
def l_plant():
    """Consecration (the fire lights at 0.45 s at 1.15x, frame 15): the lance lifted upright before him and its butt
    driven into the earth like a standard, his weight coming down behind it and his head bowed over it; he holds
    there as the ground takes fire, looks up, and draws it out"""
    a = stance()
    lift = dict(hip=V(0.0, 0.02, 1.10), hr=(4, -18, 0), s0=(0, 3, 0), s1=(-1, 3, 0), s2=(-1, 3, 0),
                rg=V(0.46, 0.30, 1.44), rd=D(0.0, 0.06, 1), rk=D(0.2, 1, 0),
                sc=V(-0.18, 0.52, 1.03), look_dir=D(0.1, 1, 0.25))
    lift.update(_heels(10, a))
    slam = dict(hip=V(0.0, 0.06, 0.94), hr=(14, -18, 0), s0=(4, 3, 0), s1=(4, 3, 0), s2=(3, 3, 0),
                rg=V(0.50, 0.38, 0.99), rd=D(0.0, 0.03, 1), sc=V(-0.14, 0.56, 0.91), su=D(0, -0.06, 1),
                look_dir=D(0.1, 1, -0.4), **_flat("l", L0), **_flat("r", R0))
    press = dict(hip=V(0.0, 0.06, 0.92), rg=V(0.50, 0.38, 0.975))
    hold = dict(hip=V(0.0, 0.06, 0.93), look_dir=D(0, 1, 0.05))
    rise = dict(hip=V(0.0, 0.03, 1.04), hr=(8, -22, -1), s0=(2, 4, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                rg=V(0.40, 0.28, 1.16), rd=D(-0.03, 0.7, 1), rk=D(1, 0.5, -0.2),
                sc=V(-0.15, 0.57, 0.96), su=D(0, -0.09, 1), look_dir=D(0, 1, 0))
    return keys([(0, a, "io"), (8, lift, "io"), (14, slam, "in"), (16, press, "out"), (25, hold, "io"),
                 (32, rise, "io"), (41, stance(), "io")]), False


@move
def l_stomp():
    """Thunder Stomp (the lightning at 0.4 s at 1.2x, frame 14): the weight goes onto the shield leg, the right knee
    is driven up high with the lance and board lifting with it, and the sabaton is stamped down ahead with the whole
    of him behind it; he sinks over it, then sets the foot back"""
    a = stance()
    r1 = (0.22, 0.14)
    shift = dict(hip=V(-0.05, 0.04, 1.05), hr=(8, -22, 1))
    up = dict(hip=V(-0.06, 0.04, 1.09), hr=(2, -16, 3), s0=(0, 3, 0), s1=(-2, 3, 0), s2=(-2, 2, 0),
              rf=V(0.20, 0.12, 0.66), rfp=-18, rtb=0.0, rfy=-25,
              rg=V(0.40, 0.14, 1.24), rd=D(-0.04, 1, 0.4), sc=V(-0.2, 0.5, 0.92), look_dir=D(0, 1, -0.2))
    hang = dict(hip=V(-0.06, 0.05, 1.095), rf=V(0.20, 0.13, 0.67))
    stamp = dict(hip=V(0.02, 0.08, 0.96), hr=(14, -18, -1), s0=(4, 3, 0), s1=(4, 3, 0), s2=(3, 3, 0),
                 rg=V(0.40, 0.22, 1.0), rd=D(-0.06, 1, 0.12), sc=V(-0.14, 0.58, 0.93), look_dir=D(0, 1, -0.3),
                 **_flat("r", r1, -25))
    sink = dict(hip=V(0.02, 0.08, 0.90))
    hold = dict(hip=V(0.02, 0.08, 0.92), look_dir=D(0, 1, 0))
    back = dict(hip=V(-0.03, 0.02, 1.03), hr=(9, -24, 0), s0=(2, 4, 0), s1=(2, 3, 0), s2=(1, 3, 0),
                rg=V(0.31, 0.24, 1.09), rd=D(-0.06, 1, 0.2), sc=V(-0.15, 0.58, 0.97))
    return keys([(0, a, "io"), (4, shift, "io"), (9, up, "io"), (11, hang, "io"), (15, stamp, "in"), (17, sink, "out"),
                 (22, hold, "io"), (27, back, "io"), (37, stance(), "io")],
                [(1, {"rf": V(R0[0], R0[1], ANKLE), "rfp": 0.0, "rtb": 0.0, "rfy": -50}, "io"),
                 (4, _rear_heel(20, a), "in")],
                step(27, "r", r1, R0, -50, dur=5, lift=0.04)), False


@move
def l_earth():
    """Earthshatter (the wedge bursts at 0.5 s at 1.15x, frame 17): a step in with the shield foot as the board is
    heaved up before his face, then its foot is driven into the ground ahead with his weight on top of it; it stands
    there as the earth breaks; he pulls it free and steps back"""
    a = stance()
    lf1 = (-0.21, 0.40)
    lift = dict(hip=V(0.0, 0.02, 1.10), hr=(0, -22, 0), s0=(-2, 3, 0), s1=(-4, 2, 0), s2=(-3, 2, 0),
                sc=V(-0.16, 0.60, 1.44), su=D(0, -0.12, 1), sf=D(-0.1, 1, 0.12),
                rg=V(0.44, 0.10, 1.14), rd=D(0.1, 1, 0.4), look_dir=D(0, 1, 0.05))
    slam = dict(hip=V(0.0, 0.18, 0.88), hr=(20, -14, 0), s0=(5, 3, 0), s1=(6, 3, 0), s2=(4, 2, 0), lc=(0, -10, 0),
                sc=V(-0.08, 0.68, 0.675), su=D(0, 0.04, 1), sf=D(0.0, 1, -0.04),
                rg=V(0.46, 0.22, 1.0), rd=D(0.06, 1, 0.25), look_dir=D(0, 1, -0.35))
    slam.update(_rear_heel(22, a))
    press = dict(hip=V(0.0, 0.18, 0.85), sc=V(-0.08, 0.68, 0.668))
    hold = dict(hip=V(0.0, 0.17, 0.86), look_dir=D(0, 1, -0.1))
    back = dict(hip=V(0.0, -0.02, 1.03), hr=(9, -24, -1), s0=(2, 4, 0), s1=(2, 3, 0), s2=(1, 3, 0), lc=(0, 0, 0),
                sc=V(-0.14, 0.62, 0.99), su=D(0, -0.09, 1), sf=D(-0.22, 1, 0),
                rg=V(0.32, 0.24, 1.09), rd=D(-0.05, 1, 0.22), look_dir=D(0, 1, 0))
    back.update(_flat("r", R0))
    return keys([(0, a, "io"), (9, lift, "io"), (16, slam, "in"), (18, press, "out"), (24, hold, "io"),
                 (31, back, "io"), (42, stance(), "io")],
                step(4, "l", L0, lf1, -12, dur=6, lift=0.05),
                step(31, "l", lf1, L0, -12, dur=6, lift=0.05)), False


@move
def l_nova():
    """Valor Nova (the burst at 0.42 s at 1.2x, frame 15): folded down small behind the board, head bowed, then
    thrown open all at once: up on his toes, chest out, the board flung wide and the lance up and out, the head back;
    it holds as the light goes out from him, and he comes back to the stance"""
    a = stance()
    gather = dict(hip=V(0.0, 0.0, 0.90), hr=(18, -24, -1), s0=(6, 2, 0), s1=(6, 2, 0), s2=(5, 1, 0),
                  sc=V(-0.06, 0.52, 0.97), su=D(0, -0.05, 1), sf=D(0.05, 1, 0),
                  rg=V(0.36, 0.20, 0.98), rd=D(-0.2, 1, 0.3), look_dir=D(0, 1, -0.45))
    burst = dict(hip=V(0.0, 0.03, 1.10), hr=(-2, -10, 0), s0=(-3, 2, 0), s1=(-6, 2, 0), s2=(-5, 1, 0),
                 sc=V(-0.52, 0.26, 0.92), su=D(-0.15, -0.05, 1), sf=D(-1, 0.45, 0),
                 rg=V(0.56, 0.06, 1.40), rd=D(0.55, 0.3, 1), rk=D(0.2, 1, 0), look_dir=D(0, 1, 0.45))
    burst.update(_heels(16, a))
    over = dict(s1=(-8, 2, 0), rg=V(0.57, 0.06, 1.44))
    hold = dict(s1=(-6, 2, 0), rg=V(0.56, 0.06, 1.41), hip=V(0.0, 0.03, 1.095))
    down = dict(hip=V(0.0, 0.02, 1.05), hr=(7, -22, -1), s0=(1, 4, 0), s1=(1, 3, 0), s2=(0, 3, 0),
                rg=V(0.40, 0.18, 1.2), rd=D(0.1, 1, 0.5), rk=D(1, 0, -0.3),
                sc=V(-0.26, 0.48, 1.00), su=D(0, -0.09, 1), sf=D(-0.45, 1, 0), look_dir=D(0, 1, 0.05),
                **_flat("l", L0), **_flat("r", R0))
    return keys([(0, a, "io"), (8, gather, "io"), (15, burst, "snap"), (17, over, "out"), (24, hold, "io"),
                 (30, down, "io"), (38, stance(), "io")]), False


def turned(P, deg, pivot):
    """a pose turned as one piece about the upright through a ground spot (r, f): deg + to his left"""
    R = Matrix.Rotation(math.radians(deg), 4, 'Z')
    o = V(pivot[0], pivot[1], 0.0)
    Q = dict(P)
    for k, v in P.items():
        if k in ("hip", "lf", "rf", "rg", "sc", "lg"):
            Q[k] = o + (R @ (v - o))
        elif k in ("rd", "rk", "su", "sf", "ld", "lk", "look_dir"):
            Q[k] = (R.to_3x3() @ v).normalized()
    hr = P.get("hr", (0, 0, 0))
    Q["hr"] = (hr[0], hr[1] + deg, hr[2])
    Q["lfy"] = P.get("lfy", 0.0) + deg
    Q["rfy"] = P.get("rfy", 0.0) + deg
    return Q


@move
def l_spin():
    """Lance Tempest (the two blows at 0.3 s and 0.7 s at 1.3x: the lance crosses his front at frames 12 and 27): he
    coils to the right, then turns twice about the ball of his shield foot, upright, the lance held out level at the
    full reach of his arm and the board drawn in tight to his chest, the free foot swinging round low; he lands the
    second turn wide and settles back into the stance"""
    a = stance()
    pivot = (-0.14, 0.06)
    # the pose that is turned: tall, feet under him, the pivot heel up, the lance out to his right and a little ahead
    whirl = stance(hip=V(-0.06, 0.02, 1.04), hr=(4, -20, 0), s0=(0, 2, 0), s1=(0, 2, 0), s2=(0, 2, 0),
                   lf=V(*foot_xf(pivot[0], pivot[1], 0, 18)), lfp=18, ltb=18, lfy=0,
                   rf=V(0.30, -0.10, ANKLE + 0.05), rfp=-4, rfy=-30,
                   rg=V(0.50, 0.16, 1.26), rd=D(1, 0.55, 0.04), rk=D(0.3, -0.4, -1),
                   sc=V(-0.16, 0.46, 0.97), su=D(0, -0.1, 1), sf=D(-0.3, 1, 0), look_dir=D(0.5, 1, 0), look_w=0.5)
    f0, f1 = 7.0, 38.0
    a0, a1 = -50.0, 670.0
    out = [(0, a, "io")]
    for f in range(7, 39):
        t = (f - f0) / (f1 - f0)
        ang = lerp(a0, a1, t)
        # he rides a little lower through each turn, the lance point dipping and rising with it
        dip = 0.5 - 0.5 * math.cos(TAU * 2.0 * t)
        P = dict(whirl)
        P["hip"] = V(-0.06, 0.02, 1.04 - 0.03 * dip)
        P["rd"] = D(1, 0.55, 0.04 - 0.1 * dip)
        P["rf"] = V(0.30 + 0.06 * dip, -0.10, ANKLE + 0.04 + 0.03 * dip)
        out.append((f, turned(P, ang, pivot), "lin" if f > 7 else "io"))
    lf1, rf1 = (-0.20, 0.14), (0.24, -0.20)
    land = dict(hip=V(0.0, 0.0, 0.98), hr=(10, -28, -1), s0=(3, 3, 0), s1=(3, 3, 0), s2=(2, 3, 0),
                rg=V(0.40, 0.22, 1.12), rd=D(0.1, 1, 0.12), rk=D(1, 0, -0.3),
                sc=V(-0.14, 0.54, 0.97), look_dir=D(0, 1, 0), look_w=1.0,
                lfy=-12, rfy=-50, **_flat("l", lf1), **_flat("r", rf1))
    end = stance(look_w=1.0)
    # two whole turns on: the keys after them carry the 720 deg, so nothing unwinds
    for P in (land, end):
        hr = P["hr"]
        P["hr"] = (hr[0], hr[1] + 720.0, hr[2])
        P["lfy"] += 720.0
        P["rfy"] += 720.0
    out += [(42, land, "io"), (50, end, "io")]
    return keys(out, step(42, "l", lf1, L0, -12, dur=4, lift=0.03), step(45, "r", rf1, R0, -50, dur=4, lift=0.03)), False


@move
def l_hit():
    """a blow taken unguarded: the chest knocked back and round, the head snapped up, the lance thrown out of line, a
    half step back with the rear foot to keep his feet; he gathers and comes back into the stance"""
    a = stance()
    r1 = (0.23, -0.27)
    hit = dict(hip=V(0.0, -0.07, 1.02), hr=(0, -32, -3), s0=(-3, 2, 0), s1=(-5, 0, 0), s2=(-5, -2, 0),
               sc=V(-0.20, 0.50, 0.95), su=D(-0.05, -0.2, 1), rg=V(0.40, 0.14, 1.12), rd=D(0.08, 1, 0.4),
               look_dir=D(0.1, 1, 0.25))
    peak = dict(hip=V(0.0, -0.09, 1.0), rd=D(0.1, 1, 0.46))
    rec = dict(hip=V(0.0, -0.03, 1.04), hr=(9, -26, -1), s0=(3, 4, 0), s1=(3, 3, 0), s2=(2, 3, 0),
               sc=V(-0.15, 0.56, 0.97), su=D(0, -0.09, 1), rg=V(0.31, 0.22, 1.10), rd=D(-0.04, 1, 0.24),
               look_dir=D(0, 1, 0))
    return keys([(0, a, "io"), (2, hit, "snap"), (4, peak, "out"), (11, rec, "io"), (19, stance(), "io")],
                step(1, "r", R0, r1, -50, dur=3, lift=0.025),
                step(11, "r", r1, R0, -50, dur=5, lift=0.03)), False


@move
def l_death():
    """he goes down: struck back a step, the legs give, he drops onto his right knee behind the board, the lance
    point falls to the ground, and he sags forward over the planted board, head down, and is still"""
    a = stance()
    r1 = (0.23, -0.40)
    hit = dict(hip=V(0.0, -0.08, 1.02), hr=(0, -30, -3), s0=(-3, 2, 0), s1=(-5, 0, 0), s2=(-4, -2, 0),
               sc=V(-0.20, 0.50, 0.95), su=D(-0.05, -0.2, 1), rg=V(0.40, 0.14, 1.12), rd=D(0.08, 1, 0.4),
               look_dir=D(0.1, 1, 0.3))
    reel = dict(hip=V(0.0, -0.14, 1.0), hr=(4, -26, -2), s0=(0, 3, 0), s1=(-1, 2, 0), s2=(-1, 1, 0),
                sc=V(-0.16, 0.48, 0.93), rg=V(0.38, 0.16, 1.04), rd=D(0.04, 1, 0.2), look_dir=D(0, 1, 0.05))
    buckle = dict(hip=V(0.0, -0.10, 0.82), hr=(14, -24, -1), s0=(5, 3, 0), s1=(5, 2, 0), s2=(4, 2, 0),
                  sc=V(-0.13, 0.52, 0.70), su=D(0, -0.06, 1), sf=D(-0.15, 1, 0),
                  rg=V(0.40, 0.20, 0.92), rd=D(0.06, 1, -0.02), look_dir=D(0, 1, -0.3))
    kneel = dict(hip=V(0.02, -0.06, 0.60), hr=(20, -20, 0), s0=(8, 3, 0), s1=(9, 2, 0), s2=(8, 2, 0),
                 sc=V(-0.12, 0.50, 0.675), su=D(0, -0.03, 1), sf=D(-0.1, 1, 0),
                 rg=V(0.42, 0.22, 0.66), rd=D(0.08, 1, -0.24), look_dir=D(0, 1, -0.6))
    kneel.update(_rear_heel(62, dict(rf=V(r1[0], r1[1], ANKLE), rfy=-40), "r"))
    sag = dict(hip=V(0.02, -0.02, 0.56), hr=(28, -18, 2), s0=(11, 3, 0), s1=(13, 2, 0), s2=(12, 2, 0),
               sc=V(-0.12, 0.55, 0.668), rg=V(0.42, 0.24, 0.52), rd=D(0.1, 1, -0.22), look_dir=D(0, 1, -1.2))
    sag.update(_rear_heel(68, dict(rf=V(r1[0], r1[1], ANKLE), rfy=-40), "r"))
    still = dict(hip=V(0.02, -0.02, 0.55), s1=(14, 2, 0), rg=V(0.42, 0.24, 0.50))
    return keys([(0, a, "io"), (3, hit, "snap"), (10, reel, "io"), (19, buckle, "in"), (27, kneel, "out"),
                 (38, sag, "io"), (50, still, "io")],
                step(3, "r", R0, r1, -50, dur=5, lift=0.03),
                [(20, {"rfy": -50}, "io"), (27, {"rfy": -40}, "io")]), False


def _free_of(P):
    """a pose's shield hand as a free fist where the board's grip would be"""
    g, shaft, knuck = shield_fist(P["sc"], P["su"], P["sf"])
    return {"lg": g, "ld": shaft, "lk": knuck}


def _at_ease():
    """the stowed idle's pose (l_uidle_loop at its start)"""
    P = stance(hip=V(0.0, 0.0, 1.08), hr=(3, -4, 0), s0=(1, 2, 0), s1=(1.5, 1, 0), s2=(1, 1, 0),
               lf=V(-0.18, 0.05, ANKLE), lfy=6, rf=V(0.18, -0.03, ANKLE), rfy=-10, look_dir=D(0.02, 1, -0.04))
    free_hands(P, 0.0, 1.03, r0=0.42, r1=0.42, f0=0.03)
    return P


@move
def l_udraw():
    """the draw (the game puts lance and board in his hands at 0.16 s, frame 5): both fists go up over the shoulders
    to the gear on his back and come forward and down with it as he drops into the stance, the right foot set back"""
    e = _at_ease()
    reach = dict(hip=V(0.0, 0.0, 1.07), hr=(2, -8, 0), s0=(0, 2, 0), s1=(-1, 1, 0), s2=(-2, 1, 0),
                 rg=V(0.30, -0.10, 1.66), rd=D(0.5, -0.2, 1), rk=D(0.3, 1, 0.3), P_RE=V(0.25, 0.25, 0.35),
                 lg=V(-0.30, -0.08, 1.60), ld=D(0.2, -0.3, 1), lk=D(-0.3, 1, 0.3), P_LE=V(-0.25, 0.25, 0.35),
                 look_dir=D(0, 1, 0))
    st = stance()
    over = dict(hip=V(0.0, 0.02, 1.07), hr=(6, -20, -1), rg=V(0.36, 0.16, 1.40), rd=D(-0.1, 0.8, 1),
                rk=D(1, 0.3, 0), P_RE=V(0.1, 0, 0), P_LE=V(-0.1, 0, 0),
                lg=V(-0.30, 0.34, 1.28), ld=D(0, -0.2, 1), lk=D(-0.6, 1, 0))
    end = dict(st)
    end.update(_free_of(st))
    end.update(P_RE=V(0, 0, 0), P_LE=V(0, 0, 0))
    for k in ("sc", "su", "sf"):
        end.pop(k)
        e.pop(k, None)
    return keys([(0, e, "io"), (5, reach, "out"), (9, over, "io"), (15, end, "io")],
                step(6, "r", (0.18, -0.03), R0, -30, dur=4, lift=0.03), [(10, {"rfy": -50}, "io")],
                step(10, "l", (-0.18, 0.05), L0, -3, dur=4, lift=0.03), [(14, {"lfy": -12}, "io")]), False


@move
def l_ustow():
    """the stow (the game hangs lance and board on his back at 0.35 s, frame 10): he straightens out of the stance,
    swings both up over his shoulders and lets them go, and his arms come down to his sides"""
    st = stance()
    begin = dict(st)
    begin.update(_free_of(st))
    for k in ("sc", "su", "sf"):
        begin.pop(k)
    up = dict(hip=V(0.0, 0.02, 1.08), hr=(4, -14, 0), s0=(0, 3, 0), s1=(0, 2, 0), s2=(-1, 2, 0),
              rg=V(0.36, 0.14, 1.42), rd=D(-0.1, 0.7, 1), rk=D(1, 0.3, 0),
              lg=V(-0.30, 0.32, 1.30), ld=D(0, -0.2, 1), lk=D(-0.6, 1, 0))
    back = dict(hip=V(0.0, 0.0, 1.08), hr=(2, -8, 0), s1=(-1, 1, 0), s2=(-2, 1, 0),
                rg=V(0.30, -0.10, 1.66), rd=D(0.5, -0.2, 1), rk=D(0.3, 1, 0.3), P_RE=V(0.25, 0.25, 0.35),
                lg=V(-0.30, -0.08, 1.60), ld=D(0.2, -0.3, 1), lk=D(-0.3, 1, 0.3), P_LE=V(-0.25, 0.25, 0.35))
    e = _at_ease()
    for k in ("sc", "su", "sf"):
        e.pop(k, None)
    e.update(P_RE=V(0, 0, 0), P_LE=V(0, 0, 0))
    mid = dict(rg=V(0.44, 0.02, 1.30), rd=D(0, 0.6, -0.4), lg=V(-0.44, 0.02, 1.28), ld=D(0, 0.6, -0.4),
               P_RE=V(0.1, 0, 0), P_LE=V(-0.1, 0, 0))
    return keys([(0, begin, "io"), (5, up, "io"), (10, back, "out"), (15, mid, "io"), (22, e, "io")],
                step(4, "l", L0, (-0.18, 0.05), -3, dur=4, lift=0.03), [(9, {"lfy": 6}, "io")],
                step(9, "r", R0, (0.18, -0.03), -30, dur=4, lift=0.03), [(14, {"rfy": -10}, "io")]), False



ALL = ["l_idle_loop", "l_guard_loop", "l_walk_loop", "l_run_loop", "l_charge_loop", "l_gwalk_f_loop", "l_gwalk_b_loop",
       "l_gwalk_l_loop", "l_gwalk_r_loop", "l_thrust_1", "l_thrust_2", "l_thrust_3", "l_shield_bash", "l_block_hit",
       "l_wallop", "l_lunge", "l_leap_slam", "l_spring"]
