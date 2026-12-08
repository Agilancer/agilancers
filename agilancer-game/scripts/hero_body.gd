## The Lancer's body: one of the four armour sets on the shared humanoid skeleton, lance in the right hand and tower
## shield on the left, and the animation layers (locomotion, actions, upper-body guard).
class_name HeroBody
extends Node3D

const ARMOR := ["res://assets/hero/lancer_1.glb", "res://assets/hero/lancer_2.glb", "res://assets/hero/lancer_3.glb", "res://assets/hero/lancer_4.glb"]
const TARGET_HEIGHT := 1.95

var model: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var height := TARGET_HEIGHT
var lance: Node3D
var shield: Node3D
var hand_r: BoneAttachment3D
var hand_l: BoneAttachment3D
## hangs the tabards and skirts (bones made by tools/blender/cloth_rig.py) over the legs as he moves
var drape: ClothDrape

func setup(armor: int, lance_name := "", shield_name := "") -> void:
	var ps: PackedScene = load(ARMOR[clampi(armor - 1, 0, 3)])
	model = ps.instantiate()
	add_child(model)
	skel = model.get_node("%GeneralSkeleton")
	# measure: head top from the rest pose, scale the whole model to the target height
	var top := 0.0
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var ab: AABB = (mi as MeshInstance3D).get_aabb()
		top = maxf(top, ab.end.y)
	var sc := TARGET_HEIGHT / maxf(top, 0.01)
	model.scale = Vector3.ONE * sc
	height = TARGET_HEIGHT
	anim = AnimationPlayer.new()
	model.add_child(anim)
	anim.root_node = NodePath("..")
	anim.add_animation_library("", load("res://assets/anims/lancer_lib.res"))
	hand_r = BoneAttachment3D.new()
	hand_r.bone_name = "RightHand"
	skel.add_child(hand_r)
	hand_l = BoneAttachment3D.new()
	hand_l.bone_name = "LeftHand"
	skel.add_child(hand_l)
	drape = ClothDrape.new()
	drape.armor = clampi(armor, 1, 4)
	skel.add_child(drape)
	var own: Array = SET_GEAR.get(armor, SET_GEAR[1])
	set_gear(lance_name if lance_name != "" else own[0], shield_name if shield_name != "" else own[1])

## Each armour set carries its own lance and board (the blue fleur-de-lis is the Gilded Vanguard's alone).
const SET_GEAR := {1: ["silver_lance", "tower_lancer"], 2: ["blood_lance", "tower_dragon"],
	3: ["shadow_lance", "tower_iron"], 4: ["black_dragon_lance", "tower_white_griffin"]}

func set_gear(lance_name: String, shield_name: String) -> void:
	if lance:
		lance.queue_free()
	if shield:
		shield.queue_free()
	lance = (load("res://assets/gear/lances/%s.glb" % lance_name) as PackedScene).instantiate()
	hand_r.add_child(lance)
	lance_len = 0.0
	for mi in lance.find_children("*", "MeshInstance3D", true, false):
		lance_len = maxf(lance_len, ((mi as MeshInstance3D).transform * (mi as MeshInstance3D).get_aabb()).end.y)
	shield = (load("res://assets/gear/shields/%s.glb" % shield_name) as PackedScene).instantiate()
	hand_l.add_child(shield)
	_dress_gear()
	_fit_gear()


## The shield's back gets planks, straps and a rim (its own back is a bare dark board), and the lance's steel is roughed
## a little and kept neutral so the green of the glade does not turn it olive.
func _dress_gear() -> void:
	var sh: Shader = load("res://shaders/shield.gdshader")
	for mi in shield.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var src := m.mesh.surface_get_material(0) as StandardMaterial3D
		if src == null:
			continue
		var ab := m.get_aabb()
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("albedo_tex", src.albedo_texture)
		mat.set_shader_parameter("normal_tex", src.normal_texture)
		mat.set_shader_parameter("rm_tex", src.roughness_texture if src.roughness_texture else src.metallic_texture)
		mat.set_shader_parameter("wood_tex", load("res://assets/tex/wood_c.webp"))
		mat.set_shader_parameter("wood_n", load("res://assets/tex/wood_d.webp"))
		mat.set_shader_parameter("box_min", ab.position)
		mat.set_shader_parameter("box_max", ab.end)
		m.material_override = mat
	for mi in lance.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var src := m.mesh.surface_get_material(0) as StandardMaterial3D
		if src == null:
			continue
		var mat := src.duplicate() as StandardMaterial3D
		mat.metallic = 0.72
		mat.albedo_color = Color(1.1, 1.08, 1.04)
		mat.metallic_specular = 0.6
		m.material_override = mat

## Gear placement. The fist's frame comes from the knuckles in the rest pose (they never move relative to the hand):
## the shaft runs from the little finger's knuckle to the index's (it leaves the fist on the thumb side), the
## knuckles point along the hand's Y. All offsets are in metres of the real world.
var lance_grip := 0.95          # metres from the lance's butt to the hand (as authored: tools/blender/lancer_anims.py)
var lance_len := 3.0
var lance_tilt := Vector3.ZERO  # degrees, fine turn of the lance in the fist frame
var shield_off := Vector3(0.0, 0.0, 0.0)
var shield_rot := Vector3.ZERO
## the pack's tower shields are 0.44 x 1.14 m: broadened and lengthened to a Lancer's board (~0.62 x 1.3 m)
const SHIELD_SCALE := Vector3(1.4, 1.15, 1.15)
## the board's own axes (x across, y up, z out of its back) in the fist's frame (x knuckles, y shaft, z x cross y)
const SHIELD_M := Basis(Vector3(0, 1, 0), Vector3(-0.70710678, 0, -0.70710678), Vector3(-0.70710678, 0, 0.70710678))
## where the board model's origin sits from the fist, metres, in the board's axes (across, up, toward its painted
## face): the fist is 4 cm above the board's middle, close behind its back
const SHIELD_AT := Vector3(0.0, 0.026, 0.10)

func _grip_frame(side: String) -> Transform3D:
	var hb := skel.find_bone(side + "Hand")
	var inv := skel.get_bone_global_rest(hb).affine_inverse()
	var p := func(b: String) -> Vector3:
		var i := skel.find_bone(side + b)
		return inv * skel.get_bone_global_rest(i).origin if i >= 0 else Vector3.ZERO
	var idx: Vector3 = p.call("IndexProximal")
	var mid: Vector3 = p.call("MiddleProximal")
	var rng: Vector3 = p.call("RingProximal")
	var lit: Vector3 = p.call("LittleProximal")
	var thb: Vector3 = p.call("ThumbProximal")
	var shaft := (idx - lit).normalized()
	var knuck := ((idx + mid + rng + lit) * 0.25).normalized()
	knuck = (knuck - shaft * knuck.dot(shaft)).normalized()
	var palm := shaft.cross(knuck).normalized()
	if palm.dot(thb) < 0.0:
		palm = -palm
	var center := (idx + mid + rng + lit) * 0.25 * 0.75 + palm * (0.018 / model.scale.x)
	# basis: x = knuckle direction, y = shaft, z = palm normal
	return Transform3D(Basis(knuck, shaft, knuck.cross(shaft)), center)

func _fit_gear() -> void:
	var inv := 1.0 / model.scale.x
	var gr := _grip_frame("Right")
	var lt := Transform3D(Basis.from_euler(lance_tilt * PI / 180.0), Vector3.ZERO)
	lance.transform = gr * lt * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * inv), Vector3(0, -lance_grip * inv, 0))
	if lance.get_parent() != hand_r:
		lance.reparent(hand_r, false)
	if shield.get_parent() != hand_l:
		shield.reparent(hand_l, false)
	var gl := _grip_frame("Left")
	# the tower board is held as a tower shield is: by one horizontal handle across the middle of its back, in the
	# fist, the arm hanging nearly straight. The handle runs along the fist's shaft line; the knuckles point 45 deg
	# down and forward of the board's face, which leaves the wrist near straight with the arm hanging or raised.
	# The same mount the moves were authored with (SHIELD_M and SHIELD_AT in tools/blender/lancer_anims.py).
	var sb := gl.basis.orthonormalized() * SHIELD_M
	var at := sb * Vector3(SHIELD_AT.x, SHIELD_AT.y, -SHIELD_AT.z)
	sb = sb * Basis.from_euler(shield_rot * PI / 180.0) * Basis.from_scale(SHIELD_SCALE)
	shield_hand_xf = Transform3D(sb.scaled(Vector3.ONE * inv), gl.origin + at * inv)
	lance_hand_xf = lance.transform
	_back_frames()
	_apply_stow()


## Where the gear hangs when stowed: the shield flat on the back, face out, and the lance slung across it, the point
## up over the right shoulder. Worked out in skeleton space (Y up, facing +Z) from the rest pose, then carried into
## the chest bone's space so it rides the torso.
var shield_hand_xf := Transform3D.IDENTITY
var lance_hand_xf := Transform3D.IDENTITY
var shield_back_xf := Transform3D.IDENTITY
var lance_back_xf := Transform3D.IDENTITY
var stowed := false
var back: Node3D
## metres behind the chest bone to the stowed board's origin: the board rests 2-4 cm off the pauldrons and 4-9 cm off
## the back plate, nothing passing through over the stowed idle and run (measured, skinned, at 0.41)
var back_off := 0.41

func _back_frames() -> void:
	var inv := 1.0 / model.scale.x
	var cb := skel.find_bone("UpperChest")
	var crest := skel.get_bone_global_rest(cb)
	var c := crest.origin
	var to_local := crest.affine_inverse()
	var sb := Basis.IDENTITY.rotated(Vector3(0, 0, 1), deg_to_rad(-4.0)) * Basis.from_scale(SHIELD_SCALE)   # painted face (model -z) looks back
	var s_at := c + Vector3(0.0, -0.22, -back_off) * inv
	shield_back_xf = to_local * Transform3D(sb.scaled(Vector3.ONE * inv), s_at)
	# the lance slung over the board's face, 40 deg off upright: the point high over the right shoulder, the butt out
	# past the left hip and clear of the ground (0.67 m) so it does not drag or cut through the legs
	var dir := Vector3(-0.643, 0.766, 0.0).normalized()
	var side := Vector3(0, 0, -1).cross(dir).normalized()
	var lb := Basis(side, dir, side.cross(dir).normalized())
	var l_center := c + Vector3(0.0, 0.22, -back_off - 0.17) * inv
	var l_at := l_center - dir * 1.2 * inv
	lance_back_xf = to_local * Transform3D(lb.scaled(Vector3.ONE * inv), l_at)

func _apply_stow() -> void:
	if back == null:
		back = Node3D.new()
		back.name = "Back"
		skel.add_child(back)
		skel.skeleton_updated.connect(_pin_back)
		_pin_back()
	var lp := back if stowed else hand_r
	var sp := back if stowed else hand_l
	if lance.get_parent() != lp:
		lance.reparent(lp, false)
	if shield.get_parent() != sp:
		shield.reparent(sp, false)
	lance.transform = lance_back_xf if stowed else lance_hand_xf
	shield.transform = shield_back_xf if stowed else shield_hand_xf

## The stowed gear rides the upper chest, but only a quarter of its turn about the vertical: the pack's walk and run
## swing the torso +-30 deg, and a board and lance strapped to the back would not whip round with it.
func _pin_back() -> void:
	if back == null:
		return
	var cb := skel.find_bone("UpperChest")
	var cp := skel.get_bone_global_pose(cb)
	var cr := skel.get_bone_global_rest(cb)
	var q := (cp.basis.orthonormalized() * cr.basis.orthonormalized().inverse()).get_rotation_quaternion()
	var tw := Quaternion(0.0, q.y, 0.0, q.w)
	if tw.length() < 1e-6:
		tw = Quaternion.IDENTITY
	tw = tw.normalized()
	var sw := q * tw.inverse()
	back.transform = Transform3D(Basis(sw * Quaternion.IDENTITY.slerp(tw, 0.25)) * cr.basis, cp.origin)

func set_stowed(on: bool) -> void:
	stowed = on
	_apply_stow()

func has_anim(n: String) -> bool:
	return anim.has_animation(n)

func anim_length(n: String) -> float:
	return anim.get_animation(n).length

func pose_at(n: String, t: float) -> void:
	if not anim.has_animation(n):
		return
	anim.play(n, 0.0)
	anim.seek(t, true)

## ---- the animation tree (the playable hero) ---------------------------------------------------------------------
## Layers, bottom to top: locomotion (armed and unarmed, blended by `armed`), guard walking (blended by `guard`), then
## two action slots that cross-fade into each other so one skill can cut into the next. The armed clips are the
## Lancer's own (tools/blender/lancer_moves.py), whole-body, made for the plate he wears; each cycle runs on the spot at
## a known speed and plays at the rate that keeps its feet on the ground.
const WALK_V := 1.2        # m/s the Lancer's walk covers
const L_RUN_V := 5.6       # and his run
const GUARD_V := 1.0       # and each guard step (forward, back, either side)
const RUN_V := 5.2         # the pack's run (no Lancer clips)
const UWALK_V := 1.5
const URUN_V := 5.0
var walk_v := WALK_V
var run_v := RUN_V
var uwalk_v := UWALK_V
var urun_v := URUN_V
var tree: AnimationTree
var _slot := "b"
var _act_end := {"a": 0.0, "b": 0.0}
var action_name := ""

func _loop(n: String) -> String:
	anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	return n

func build_tree() -> void:
	anim.active = false
	var lib: AnimationLibrary = load("res://assets/anims/lancer_lib.res")
	tree = AnimationTree.new()
	model.add_child(tree)
	tree.root_node = NodePath("..")
	tree.add_animation_library("", lib)
	var own := anim.has_animation("l_walk") and anim.has_animation("l_run")
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	if own:
		walk_v = WALK_V
		run_v = L_RUN_V
		loco.add_blend_point(_an(_loop("l_idle")), 0.0, -1, &"rest")
		loco.add_blend_point(_an(_loop("l_walk")), walk_v, -1, &"walk")
		loco.add_blend_point(_an(_loop("l_run")), run_v, -1, &"run")
	else:
		walk_v = 1.6
		run_v = RUN_V
		loco.add_blend_point(_an(_loop("idle3")), 0.0, -1, &"rest")
		loco.add_blend_point(_an(_loop("walk")), walk_v, -1, &"walk")
		loco.add_blend_point(_an(_loop("run")), run_v, -1, &"run")
	loco.min_space = 0.0
	loco.max_space = 8.0
	bt.add_node("loco", loco, Vector2(0, 0))
	# gear stowed: his own at-ease, walk and run (lancer_moves.py l_u*), on the armed clips' feet so a draw or a stow
	# blends step for step, the arms out past the tassets; the pack's when the library lacks them
	var uloco := AnimationNodeBlendSpace1D.new()
	if own and anim.has_animation("l_uwalk") and anim.has_animation("l_urun"):
		uwalk_v = WALK_V
		urun_v = L_RUN_V
		uloco.add_blend_point(_an(_loop("l_uidle")), 0.0, -1, &"idle")
		uloco.add_blend_point(_an(_loop("l_uwalk")), uwalk_v, -1, &"walk")
		uloco.add_blend_point(_an(_loop("l_urun")), urun_v, -1, &"run")
	else:
		uloco.add_blend_point(_an("u_standing_idle_looking_ver_2"), 0.0, -1, &"idle")
		uloco.add_blend_point(_an("u_walking"), uwalk_v, -1, &"walk")
		uloco.add_blend_point(_an("u_running"), urun_v, -1, &"run")
	uloco.min_space = 0.0
	uloco.max_space = 8.0
	bt.add_node("uloco", uloco, Vector2(0, 200))
	bt.add_node("loco_ts", AnimationNodeTimeScale.new(), Vector2(200, 0))
	bt.add_node("uloco_ts", AnimationNodeTimeScale.new(), Vector2(200, 200))
	bt.connect_node("loco_ts", 0, "loco")
	bt.connect_node("uloco_ts", 0, "uloco")
	var armed_mix := AnimationNodeBlend2.new()
	armed_mix.sync = true       # both layers keep stepping, so a draw or a stow lands in phase
	bt.add_node("armed", armed_mix, Vector2(400, 100))
	bt.connect_node("armed", 0, "uloco_ts")
	bt.connect_node("armed", 1, "loco_ts")
	# guard walking: behind the board, stepping in any direction while facing the aim (x: -1 = to his left)
	var gw := AnimationNodeBlendSpace2D.new()
	if own and anim.has_animation("l_gwalk_f"):
		gw.add_blend_point(_an(_loop("l_guard")), Vector2(0, 0), -1, &"guard")
		gw.add_blend_point(_an(_loop("l_gwalk_f")), Vector2(0, 1), -1, &"fwd")
		gw.add_blend_point(_an(_loop("l_gwalk_b")), Vector2(0, -1), -1, &"back")
		gw.add_blend_point(_an(_loop("l_gwalk_l")), Vector2(-1, 0), -1, &"left")
		gw.add_blend_point(_an(_loop("l_gwalk_r")), Vector2(1, 0), -1, &"right")
	else:
		gw.add_blend_point(_an(_loop("block_idle")), Vector2(0, 0), -1, &"guard")
		gw.add_blend_point(_an("walk"), Vector2(0, 1), -1, &"fwd")
		gw.add_blend_point(_an("walk2"), Vector2(0, -1), -1, &"back")
		gw.add_blend_point(_an("strafe"), Vector2(-1, 0), -1, &"left")
		gw.add_blend_point(_an("strafe2"), Vector2(1, 0), -1, &"right")
	gw.min_space = Vector2(-1, -1)
	gw.max_space = Vector2(1, 1)
	bt.add_node("gwalk", gw, Vector2(400, 300))
	bt.add_node("gwalk_ts", AnimationNodeTimeScale.new(), Vector2(500, 300))
	bt.connect_node("gwalk_ts", 0, "gwalk")
	bt.add_node("guard_move", AnimationNodeBlend2.new(), Vector2(600, 100))
	bt.connect_node("guard_move", 0, "armed")
	bt.connect_node("guard_move", 1, "gwalk_ts")
	var last := "guard_move"
	for s in ["a", "b"]:
		var an := AnimationNodeAnimation.new()
		an.animation = &"idle"
		bt.add_node("act_" + s, an, Vector2(800, 300 + (0 if s == "a" else 200)))
		bt.add_node("ts_" + s, AnimationNodeTimeScale.new(), Vector2(1000, 300))
		bt.connect_node("ts_" + s, 0, "act_" + s)
		var os := AnimationNodeOneShot.new()
		os.fadein_time = 0.1
		os.fadeout_time = 0.22
		bt.add_node("shot_" + s, os, Vector2(1200, 100))
		bt.connect_node("shot_" + s, 0, last)
		bt.connect_node("shot_" + s, 1, "ts_" + s)
		last = "shot_" + s
	bt.connect_node("output", 0, last)
	tree.tree_root = bt
	tree.active = true
	tree.set("parameters/armed/blend_amount", 1.0)
	tree.set("parameters/guard_move/blend_amount", 0.0)
	tree.set("parameters/ts_a/scale", 1.0)
	tree.set("parameters/ts_b/scale", 1.0)

func _an(n: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = StringName(n)
	return a

## The locomotion rate that keeps planted feet still: below the walk the walk plays slower (down to 60%, mixed with
## the stance), between walk and run the blend's own speed matches, past the run it plays faster.
func _loco_rate(speed: float, v_walk: float, v_run: float) -> float:
	if speed < v_walk:
		return clampf(speed / v_walk, 0.6, 1.0)
	return maxf(1.0, speed / v_run)

## Drives the base layers each frame: speed in m/s along the ground, armed 0..1, guard 0..1, guard step direction
## (x: -1 = stepping to his left, y: 1 = forward; 1 = at the guard's full speed).
func drive(speed: float, armed: float, guard: float, guard_dir: Vector2, shield_up := -1.0) -> void:
	if tree == null:
		return
	if drape:
		drape.extra_velocity = Vector3.ZERO
	if shield_up >= 0.0:
		# charging: the hold on l_charge (skills) does the body; underneath, legs at a dead run
		tree.set("parameters/loco/blend_position", run_v)
		tree.set("parameters/loco_ts/scale", maxf(1.0, speed / run_v))
		tree.set("parameters/armed/blend_amount", armed)
		tree.set("parameters/guard_move/blend_amount", 0.0)
		return
	tree.set("parameters/loco/blend_position", minf(speed, run_v))
	tree.set("parameters/uloco/blend_position", minf(speed, urun_v))
	tree.set("parameters/loco_ts/scale", _loco_rate(speed, walk_v, run_v))
	tree.set("parameters/uloco_ts/scale", _loco_rate(speed, uwalk_v, urun_v))
	tree.set("parameters/armed/blend_amount", armed)
	tree.set("parameters/guard_move/blend_amount", guard)
	var gl := guard_dir.length()
	tree.set("parameters/gwalk/blend_position", guard_dir / maxf(gl, 1.0))
	tree.set("parameters/gwalk_ts/scale", clampf(maxf(gl, 1.0), 1.0, 1.6) if gl > 0.05 else 1.0)

## Plays a clip in the action layer (optionally only [from, to] seconds of it, at a rate), cutting into whatever action
## is playing. Returns the seconds it will take.
func act(n: String, rate := 1.0, from := 0.0, to := -1.0, fade_in := 0.08, fade_out := 0.2) -> float:
	if tree == null or not anim.has_animation(n):
		return 0.0
	var a_on: bool = tree.get("parameters/shot_a/active")
	var b_on: bool = tree.get("parameters/shot_b/active")
	var s := "a" if b_on or not a_on else "b"
	var other := "b" if s == "a" else "a"
	var bt := tree.tree_root as AnimationNodeBlendTree
	var node := bt.get_node("act_" + s) as AnimationNodeAnimation
	var full := anim.get_animation(n).length
	var end := full if to < 0.0 else minf(to, full)
	node.animation = StringName(n)
	node.use_custom_timeline = true
	node.timeline_length = maxf(0.05, end - from)
	node.start_offset = from
	node.stretch_time_scale = false
	node.loop_mode = Animation.LOOP_NONE
	var os := bt.get_node("shot_" + s) as AnimationNodeOneShot
	os.fadein_time = fade_in
	os.fadeout_time = fade_out
	tree.set("parameters/ts_" + s + "/scale", rate)
	tree.set("parameters/shot_" + s + "/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	if s == "a" and b_on:
		tree.set("parameters/shot_b/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	action_name = n
	_slot = s
	return (end - from) / maxf(rate, 0.01)

## Plays a clip through and stays on its last frame (his fall) until stop_act().
func act_to_end(n: String, rate := 1.0, fade_in := 0.1) -> void:
	var dur := act(n, rate, 0.0, -1.0, fade_in, 0.3)
	var slot := _slot
	await get_tree().create_timer(maxf(0.05, dur - 0.06), false).timeout
	if action_name == n and _slot == slot and tree != null:
		tree.set("parameters/ts_" + slot + "/scale", 0.0)


## A held pose in the action layer: loops [from, to] of a clip until stop_act().
func hold(n: String, rate := 1.0, from := 0.0, to := -1.0, fade_in := 0.1) -> void:
	act(n, rate, from, to, fade_in, 0.2)
	var bt := tree.tree_root as AnimationNodeBlendTree
	(bt.get_node("act_" + _slot) as AnimationNodeAnimation).loop_mode = Animation.LOOP_LINEAR

func stop_act(fade := 0.2) -> void:
	if tree == null:
		return
	var bt := tree.tree_root as AnimationNodeBlendTree
	for s in ["a", "b"]:
		(bt.get_node("shot_" + s) as AnimationNodeOneShot).fadeout_time = fade
		if tree.get("parameters/shot_" + s + "/active"):
			tree.set("parameters/shot_" + s + "/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	action_name = ""

func acting() -> bool:
	return tree != null and (tree.get("parameters/shot_a/active") or tree.get("parameters/shot_b/active"))

## Bone position in world space (for effects: the lance tip, the shield's face, the feet).
func lance_tip() -> Vector3:
	if lance == null:
		return global_position + Vector3.UP
	return lance.global_transform * Vector3(0, lance_len, 0)

func shield_center() -> Vector3:
	if shield == null:
		return global_position + Vector3.UP
	return shield.global_transform * Vector3(0, 0.0, 0)

func debug_axes() -> void:
	for att in [hand_r, hand_l]:
		for i in 3:
			var m := MeshInstance3D.new()
			var b := BoxMesh.new()
			var len := 0.25 / model.scale.x
			b.size = Vector3(0.01 / model.scale.x, 0.01 / model.scale.x, 0.01 / model.scale.x)
			b.size[i] = len
			m.mesh = b
			m.position[i] = len * 0.5
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = [Color.RED, Color.GREEN, Color.BLUE][i]
			mat.no_depth_test = true
			m.material_override = mat
			att.add_child(m)
