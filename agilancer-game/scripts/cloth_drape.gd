## Hangs the armour's cloth: the tabards, skirts and robe hems that tools/blender/cloth_rig.py gave chains of bones
## (Cloth_<piece><1..3>, each chain hung from the hips). Every frame, after the animation:
##   - each joint is pulled toward where the cloth would hang: the chain's rest line carried by the hips, bent toward
##     gravity more the lower the joint (a heavy hem hangs plumb, the waistband follows the hips)
##   - it swings (Verlet, in world space: walking off, stopping, turning, the hem lags and settles), with a little drag
##     when moving through the air so a run trails it back
##   - the legs push it out of the way: thighs and shins are capsules, and a joint may never be on the wrong side of one
##     (the side its chain hangs on, out from the hips): a raised knee lifts the tabard over it, a trailing thigh
##     pushes the back skirt back; the cloth never passes between the legs
##   - each panel stays on its own side: a joint may not swing back past its chain's root (the front tabard never
##     whips back between the thighs, the back skirt never forward between the calves), and no link bends more than
##     BEND off the one above it, so a narrow strip hangs as a panel instead of curling into a rope
##   - lengths kept, the bones turned to the joints
class_name ClothDrape
extends SkeletonModifier3D

## leg capsule radii, in the model's own units (the .glb's ~1 m figure), per armour set: the 90th percentile of the
## armour riding each leg bone (cloth_rig.py radii())
const RADII := {1: [0.0785, 0.0614], 2: [0.0689, 0.066], 3: [0.0708, 0.0685], 4: [0.0807, 0.0651]}
const HANG := [0.3, 0.55, 0.75]     # per bone down the chain: how far it hangs toward gravity rather than the hips
const SETTLE := 30.0                # pull toward the hanging line, 1/s
const DAMP := 14.0                  # swing damping, 1/s (heavy wool: the hem settles in a step, it does not flutter)
const BEND := deg_to_rad(14.0)      # most a link may bend off the one above it
const BEND_ROOT := deg_to_rad(35.0) # most the top link may swing off its hanging line
const SWING := deg_to_rad(35.0)     # most any link may swing off its own hanging line (a raised knee lifts the panel,
                                    # but below the knee it falls again instead of streaming on like a blade)
const BACK := 0.02                  # how far behind its root (against its outward side) a joint may hang, model units
const DRAG := 0.06                  # how far motion through the air tips the hang back (per m/s)
const MARGIN := 0.012               # cloth thickness over the leg armour, model units
const FLOOR := 0.008                # the lowest a joint may hang above the soles' plane, model units
const LIFT := 0.6                   # how much the side a panel keeps to over a leg tips up (over the thigh's top)
## The skirts as modelled fall to the ankle all round, and from behind (where the camera lives) he was a dark column
## with no legs. The lowest link of each back and side chain is drawn shorter, so the back skirt ends at the knee and
## the sides just below it: the stride shows. 1 = as modelled.
const SHORT_BACK := 0.3
const SHORT_SIDE := 0.55

var armor := 1
## added to the measured motion of the body (m/s, world): for a body that runs on the spot (the review harness)
var extra_velocity := Vector3.ZERO

var _chains := []                   # [{bones, lens, n_local (outward, in hips space), x (world), xp (world)}]
var _hips := -1
var _legs := []                     # [[upper bone, lower bone, radius]] x4
var _ready_done := false
var _last_xf := Transform3D.IDENTITY
var _vel := Vector3.ZERO
var _hips_last := Vector3.ZERO


func _setup() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_hips = sk.find_bone("Hips")
	var r: Array = RADII.get(armor, [0.075, 0.065])
	_legs = [
		[sk.find_bone("LeftUpperLeg"), sk.find_bone("LeftLowerLeg"), r[0]],
		[sk.find_bone("LeftLowerLeg"), sk.find_bone("LeftFoot"), r[1]],
		[sk.find_bone("RightUpperLeg"), sk.find_bone("RightLowerLeg"), r[0]],
		[sk.find_bone("RightLowerLeg"), sk.find_bone("RightFoot"), r[1]],
	]
	_chains.clear()
	var hips_rest := sk.get_bone_global_rest(_hips)
	for i in sk.get_bone_count():
		if not sk.get_bone_name(i).begins_with("Cloth_") or sk.get_bone_parent(i) != _hips:
			continue
		var bones := PackedInt32Array([i])
		var b := i
		while true:
			var kids := sk.get_bone_children(b)
			if kids.is_empty():
				break
			b = kids[0]
			bones.append(b)
		var lens := PackedFloat32Array()
		for k in bones.size():
			if k + 1 < bones.size():
				lens.append(sk.get_bone_rest(bones[k + 1]).origin.length())
			else:
				lens.append(lens[k - 1] if k > 0 else 0.1)
		# out from the hips, flat: the side of the legs this chain must stay on
		var root := hips_rest.affine_inverse() * sk.get_bone_global_rest(i).origin
		var out := Vector3(root.x, 0.0, root.z)
		if out.length() < 0.01:
			out = Vector3(0, 0, 1)
		var o := out.normalized()
		var short := 1.0
		if o.z < -0.5:
			short = SHORT_BACK
		elif o.z < 0.5:
			short = SHORT_SIDE
		_chains.append({"bones": bones, "lens": lens, "out": o, "short": short, "x": PackedVector3Array(), "xp": PackedVector3Array()})
	_ready_done = true


func _skeleton_changed(_old: Skeleton3D, _new: Skeleton3D) -> void:
	_ready_done = false


## where the chain would hang this frame, in skeleton space: joint 0 rides the hips, each bone's direction is its rest
## direction (carried by the hips) turned toward gravity
func _goal(sk: Skeleton3D, c: Dictionary, down: Vector3) -> PackedVector3Array:
	var bones: PackedInt32Array = c["bones"]
	var lens: PackedFloat32Array = c["lens"]
	var hp := sk.get_bone_global_pose(_hips)
	var g := PackedVector3Array()
	var t := hp * sk.get_bone_rest(bones[0])
	g.append(t.origin)
	for k in bones.size():
		var rest_dir := (t.basis * Vector3.UP).normalized()
		var d := rest_dir.lerp(down, HANG[mini(k, HANG.size() - 1)]).normalized()
		g.append(g[k] + d * lens[k])
		if k + 1 < bones.size():
			t = t * sk.get_bone_rest(bones[k + 1])
	return g


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if not _ready_done:
		_setup()
	if _chains.is_empty():
		return
	var dt := clampf(delta, 1.0 / 240.0, 1.0 / 20.0)
	var xf := sk.global_transform
	var inv := xf.affine_inverse()
	# the body's motion through the air (world m/s), smoothed: tips the hang back
	var hp := sk.get_bone_global_pose(_hips)
	var hw := xf * hp.origin
	var teleport := not _ready_done or (hw - _hips_last).length() > 2.0
	var v := (hw - _hips_last) / dt if _hips_last != Vector3.ZERO and not teleport else Vector3.ZERO
	_hips_last = hw
	_vel = _vel.lerp(v + extra_velocity, 1.0 - exp(-8.0 * dt))
	var wind := _vel * Vector3(1, 0.3, 1)
	var down_w := (Vector3.DOWN - wind * DRAG).normalized()
	var down := (inv.basis * down_w).normalized()
	var keep := exp(-DAMP * dt)
	var pull := 1.0 - exp(-SETTLE * dt)
	var hb := hp.basis.orthonormalized()
	var legs := []
	for l in _legs:
		legs.append([sk.get_bone_global_pose(l[0]).origin, sk.get_bone_global_pose(l[1]).origin, l[2] + MARGIN])
	for c in _chains:
		var g := _goal(sk, c, down)
		var x: PackedVector3Array = c["x"]
		var xp: PackedVector3Array = c["xp"]
		if x.size() != g.size() or teleport:
			# start hanging, at rest
			x = PackedVector3Array()
			for p in g:
				x.append(xf * p)
			xp = x.duplicate()
		# the chain's outward side, kept level: the plane it may not swing back through stands upright at its root
		var n: Vector3 = hb * (c["out"] as Vector3)
		var up_s := (inv.basis * Vector3.UP).normalized()
		n = (n - up_s * n.dot(up_s)).normalized()
		var s := PackedVector3Array()   # skeleton-space positions this frame
		s.resize(g.size())
		s[0] = g[0]
		for k in range(1, g.size()):
			var cur: Vector3 = x[k]
			var nxt := cur + (cur - xp[k]) * keep
			xp[k] = cur
			var p := inv * nxt
			p = p.lerp(g[k], pull)
			s[k] = p
		# lengths, stiffness, the legs and the panel's own side, twice over
		var lens: PackedFloat32Array = c["lens"]
		for it in 2:
			for k in range(1, s.size()):
				var dir := (s[k] - s[k - 1]).normalized()
				var ref := (g[k] - g[k - 1]).normalized() if k == 1 else (s[k - 1] - s[k - 2]).normalized()
				var lim := BEND_ROOT if k == 1 else BEND
				var ang := ref.angle_to(dir)
				if ang > lim:
					dir = ref.slerp(dir, lim / ang).normalized()
				var hang := (g[k] - g[k - 1]).normalized()
				var sw := hang.angle_to(dir)
				if sw > SWING:
					dir = hang.slerp(dir, SWING / sw).normalized()
				s[k] = s[k - 1] + dir * lens[k - 1]
				s[k] = _clear_legs(s[k], n, legs, up_s)
				var mid := (s[k - 1] + s[k]) * 0.5
				var pushed := _clear_legs(mid, n, legs, up_s)
				if pushed != mid:
					s[k] += (pushed - mid) * 2.0
				var behind := (s[k] - s[0]).dot(n)
				if behind < -BACK:
					s[k] += n * (-BACK - behind)
		for k in range(1, s.size()):
			s[k] = s[k - 1] + (s[k] - s[k - 1]).normalized() * lens[k - 1]
			# the lengths pass must not pull a joint back into a leg: clear it once more and keep the link's length
			var c2 := _clear_legs(s[k], n, legs, up_s)
			if c2 != s[k]:
				s[k] = s[k - 1] + (c2 - s[k - 1]).normalized() * lens[k - 1]
			# a deep crouch would put the hem on the floor: it lies on it instead of passing through
			if s[k].y < FLOOR:
				s[k].y = FLOOR
		for k in s.size():
			x[k] = xf * s[k]
		c["x"] = x
		c["xp"] = xp
		_pose(sk, c, s)


## keeps p on its own side of every leg capsule: the side its panel hangs on (n), tipped up (up) so that a thigh raised
## toward level (a lunge, a high knee) carries the cloth over its top and lets it fall from the knee
func _clear_legs(p: Vector3, n: Vector3, legs: Array, up: Vector3) -> Vector3:
	for l in legs:
		var a: Vector3 = l[0]
		var b: Vector3 = l[1]
		var r: float = l[2]
		var ab := b - a
		var ax := ab.normalized()
		# never sideways: a panel is pushed out along its own side and up, never flipped edge-on round the leg
		var side := n.cross(up).normalized()
		var m := n + up * LIFT
		m = m - ax * m.dot(ax)
		m = m - side * m.dot(side)
		if m.length() < 0.05:
			m = up - side * up.dot(side)
		m = m.normalized()
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var q := a + ab * t
		var d := p - q
		var along := d.dot(m)
		var perp := d - m * along
		var pl := perp.length()
		if pl >= r:
			continue
		var need := sqrt(r * r - pl * pl)
		if along < need:
			p = q + perp + m * need
	return p


## turns each bone so it runs from its joint to the next
func _pose(sk: Skeleton3D, c: Dictionary, s: PackedVector3Array) -> void:
	var bones: PackedInt32Array = c["bones"]
	var parent := sk.get_bone_global_pose(_hips)
	for k in bones.size():
		var b := bones[k]
		var base := parent * sk.get_bone_rest(b)
		var cur := (base.basis * Vector3.UP).normalized()
		var want := (s[k + 1] - s[k]).normalized()
		var basis := base.basis
		if cur.dot(want) < 0.99999:
			basis = Basis(Quaternion(cur, want)) * base.basis
		var local := (parent.basis.inverse() * basis).get_rotation_quaternion()
		sk.set_bone_pose_rotation(b, local)
		if k == bones.size() - 1:
			sk.set_bone_pose_scale(b, Vector3(1.0, float(c.get("short", 1.0)), 1.0))
		parent = Transform3D(basis, base.origin)
