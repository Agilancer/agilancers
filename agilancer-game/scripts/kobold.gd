## A kobold of the old wood: comes out of the trees with a roar, circles, darts in to strike after a readable wind-up.
## Every blow of the Lancer moves it: flinches, staggers, knockdowns that throw it on its back, chains that drag it in,
## stuns with birds of light round its head. Chieftains are bigger, armoured and shrug off the small stuff.
class_name Kobold
extends CharacterBody3D

const MODELS := ["res://assets/kobold/kobold_1.glb", "res://assets/kobold/kobold_3.glb", "res://assets/kobold/kobold_armored_1.glb"]

enum S { SPAWN, CHASE, WINDUP, STRIKE, RECOVER, STAGGER, DOWN, PULLED, STUN, DEAD, AIRBORNE }

## Kobolds closer to the camera than this fade out (dithered), so one behind the hero never blinds the view.
const NEAR_FADE := Vector2(1.7, 3.1)

var model: Node3D
var anim: AnimationPlayer
var state := S.SPAWN
var state_t := 0.0
var hp := 900.0
var hp_max := 900.0
var dead := false
var chief := false
var radius := 0.55
var height := 1.5
var speed := 4.2
var dmg := 160.0
var poise := 1.0                 # chieftains resist flinching
var taunted_until := 0.0
var slow_until := 0.0
var slow_mult := 1.0
var burn: Array = []             # [{dps, until, src}]
var stun_fx: Node3D
var _t := 0.0
var _attack_cd := 1.5
var _strafe := 1.0
var _pull_to := Vector3.ZERO
var _pull_speed := 0.0
var _push := Vector3.ZERO
var _vy := 0.0
var _flash := 0.0
var _mats: Array[StandardMaterial3D] = []
var _flash_mats: Array[ShaderMaterial] = []
var _base_scale := 1.0
var _bar: MeshInstance3D
var _bar_mat: ShaderMaterial
var _bar_lag := 1.0
var _bar_seen := 0.0
var _faded := false
var _banner: Node3D
static var _banner_t: Texture2D
var _hit_anim_t := 0.0
var display_name := "Kobold"
var slinger := false             # keeps its distance and slings stones
var boss := false                # the war-chief of the last wave
var _glinted := false
var _cc: Array[float] = []       # when it was last thrown down, stunned or launched (for its growing resistance)
var resist_until := 0.0          # shrugging off knockdowns, stuns and launches until then
var _warn: Node3D
var _called := false             # the war-chief has called his kin (once, at half health)
var _rim_base := 0.0             # the war-chief's standing red rim

const WIND := 0.65               # a raider's wind-up, seconds; the glint comes 0.3 s before the blow
const WIND_CHIEF := 0.9
const WIND_SLAM := 1.25          # the chieftain's ground slam: cannot be blocked, only left
const SLAM_R := 3.6


## kind: 0 skulker, 1 raider, 2 brute (the chieftains' frame), 3 slinger. `wave` hardens it: +10% health and +6%
## damage for each wave past the first.
func setup(kind: int, is_chief: bool, wave := 1, is_boss := false) -> void:
	chief = is_chief or is_boss
	boss = is_boss
	slinger = kind == 3 and not chief
	if slinger:
		kind = 0
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.5
	var path: String = MODELS[clampi(kind, 0, 2)]
	model = (load(path) as PackedScene).instantiate()
	add_child(model)
	var ab := AABB()
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		ab = ab.merge(m.get_aabb())
		m.material_override = _material_of(m)
	# the Lancer is the big one here: raiders stand about two thirds his height, a chieftain towers over them
	height = (2.35 if boss else 1.95) if chief else (randf_range(1.08, 1.16) if slinger else randf_range(1.2, 1.34))
	var sc := height / maxf(ab.size.y, 0.01)
	model.scale = Vector3.ONE * sc
	_base_scale = sc
	model.rotation.y = 0.0
	radius = ((0.9 if boss else 0.75) if chief else 0.45)
	hp_max = (9500.0 if boss else 4200.0) if chief else (randf_range(520.0, 620.0) if slinger else randf_range(820.0, 1000.0))
	dmg = (400.0 if boss else 340.0) if chief else (110.0 if slinger else 150.0)
	var w := maxi(0, wave - 1)
	hp_max *= 1.0 + 0.10 * w
	dmg *= 1.0 + 0.06 * w
	hp = hp_max
	speed = 3.6 if chief else randf_range(4.0, 4.6)
	poise = 3.0 if chief else 1.0
	display_name = ("Kobold War-Chief" if boss else "Kobold Chieftain") if chief else ("Kobold Slinger" if slinger else ["Kobold Skulker", "Kobold Raider", "Kobold Brute"][kind])
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius * 0.8
	cap.height = height * 0.95
	cs.shape = cap
	cs.position.y = height * 0.48
	add_child(cs)
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	_strip_root_motion()
	_arm(kind)
	_make_bar()
	_play("roar", 0.15, 1.0)
	state = S.SPAWN
	state_t = 0.0
	_strafe = 1.0 if randf() < 0.5 else -1.0
	_attack_cd = randf_range(1.0, 2.5)


func _material_of(m: MeshInstance3D) -> Material:
	var src := m.get_active_material(0)
	if src is StandardMaterial3D:
		var d := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
		# a touch brighter and a warm rim so they read against the shadowed grass at range
		d.albedo_color = d.albedo_color * (Color(0.82, 1.0, 1.12) if slinger else (Color(0.42, 0.4, 0.44) if boss else (Color(0.95, 0.78, 0.62) if chief else Color(1.18, 1.14, 1.1))))
		if boss:
			# dark iron hide; the red is a rim of light on his outline (the flash pass below, held on), not a tint
			d.metallic = 0.35
			d.roughness = 0.55
		d.rim_enabled = true
		d.rim = 0.35
		d.rim_tint = 0.55
		# dithered distance fade by the whole object (so a kobold and the spear in its fist go together, never a
		# spear floating where the body has gone), opaque beyond a few metres: pushing it out later burns the body away
		# without switching the material to the transparent pipeline (no shader recompile when one dies)
		d.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_OBJECT_DITHER
		d.distance_fade_min_distance = NEAR_FADE.x   # dithered away when right in front of the camera
		d.distance_fade_max_distance = NEAR_FADE.y
		var fm := ShaderMaterial.new()
		fm.shader = load("res://shaders/fx/rim_flash.gdshader")
		fm.set_shader_parameter("amount", 0.0)
		if boss:
			_rim_base = 0.42
			fm.set_shader_parameter("color", Color(1.0, 0.2, 0.08))
			fm.set_shader_parameter("amount", _rim_base)
		d.next_pass = fm
		_flash_mats.append(fm)
		_mats.append(d)
		return d
	return src


## The kobold clips step about the place; the AI moves the body, so the hips stay over the feet.
func _strip_root_motion() -> void:
	for lname in anim.get_animation_library_list():
		var lib := anim.get_animation_library(lname)
		for an in lib.get_animation_list():
			var a := lib.get_animation(an)
			for ti in a.get_track_count():
				if a.track_get_type(ti) != Animation.TYPE_POSITION_3D:
					continue
				if not String(a.track_get_path(ti)).ends_with("Hips"):
					continue
				if a.track_get_key_count(ti) == 0:
					continue
				var p0: Vector3 = a.track_get_key_value(ti, 0)
				for k in a.track_get_key_count(ti):
					var p: Vector3 = a.track_get_key_value(ti, k)
					a.track_set_key_value(ti, k, Vector3(p0.x, p.y, p0.z))
			if an in ["idle", "idle2", "idle3", "walk", "walk2", "run", "run2", "run3"]:
				a.loop_mode = Animation.LOOP_LINEAR


func _play(n: String, blend := 0.15, rate := 1.0) -> void:
	if anim.has_animation(n):
		anim.play(n, blend, rate)


func look_at_flat(p: Vector3) -> void:
	var d := p - global_position
	d.y = 0.0
	if d.length() > 0.01:
		rotation.y = atan2(d.x, d.z)


func _face(p: Vector3, delta: float, rate := 8.0) -> void:
	var d := p - global_position
	d.y = 0.0
	if d.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), minf(1.0, delta * rate))


func _set_state(s: S) -> void:
	state = s
	state_t = 0.0


# ---- the frame --------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_t += delta
	state_t += delta
	var pl := Game.inst.player
	var hv := Vector3.ZERO
	var spd := speed * (slow_mult if _t < slow_until else 1.0)
	_tick_burn(delta)
	match state:
		S.SPAWN:
			_face(pl.global_position, delta)
			if state_t > 1.2:
				_set_state(S.CHASE)
				_play("run", 0.2)
		S.CHASE:
			if pl.dead:
				_play("idle", 0.3)
			else:
				var to := pl.global_position - global_position
				to.y = 0.0
				var dist := to.length()
				var dir := to / maxf(dist, 0.01)
				_attack_cd -= delta
				var reach := 1.6 + radius + Player.RADIUS
				if slinger:
					# stays 8-13 m out, backing off if he closes, and slings when it has a clear moment
					var away := 0.0
					if dist < 7.0:
						away = -1.0
					elif dist > 13.0:
						away = 1.0
					var side2 := dir.cross(Vector3.UP) * _strafe * 0.5
					hv = (dir * away + side2 + _separation()).normalized() * spd * (0.9 if away != 0.0 else 0.35)
					# never back out of the meadow into the dark of the wood
					var flat := Vector3(global_position.x, 0, global_position.z)
					if flat.length() > World.FIGHT_R - 2.0 and hv.dot(flat) > 0.0:
						hv -= flat.normalized() * hv.dot(flat.normalized())
					var want := "run" if hv.length() > 2.5 else "walk"
					if anim.current_animation != want:
						_play(want, 0.2)
					if _attack_cd <= 0.0 and dist > 3.5 and dist < 18.0:
						if _winding() >= 3:
							_attack_cd = 0.3
						else:
							hv = Vector3.ZERO
							_glinted = false
							_set_state(S.WINDUP)
							_play("atk2", 0.12, 0.7)
							_cur_attack = "sling"
				elif dist > reach + 0.2:
					# circle a little when close so a pack doesn't queue in a line
					var side := dir.cross(Vector3.UP) * _strafe * (0.6 if dist < 6.0 else 0.0)
					hv = (dir + side + _separation()).normalized() * spd * (0.55 if dist < 4.0 and _attack_cd > 0.3 else 1.0)
					var moving := hv.length() > 0.5
					if moving and anim.current_animation not in ["run", "walk"]:
						_play("run" if hv.length() > 2.5 else "walk", 0.2)
				else:
					hv = _separation() * 1.5
					if anim.current_animation not in ["idle", "idle2"]:
						_play("idle2", 0.2)
					if _attack_cd <= 0.0:
						if _winding() >= 3:
							# three already have their arms back: this one waits its turn
							_attack_cd = 0.25
						else:
							_glinted = false
							_set_state(S.WINDUP)
							var atk: String = ["atk1", "atk2", "atk3", "atk4"][randi() % 4] if not chief else ["atk3", "atk5"][randi() % 2]
							if chief and randf() < (0.45 if boss else 0.33):
								# the ground slam: a red ring marks where it will land; the shield is no use against it
								atk = "slam"
								_play("atk5", 0.2, 0.45)
								_warn = Fx.rune_circle(global_position + Vector3(0, 0.06, 0), SLAM_R, Color(1.0, 0.16, 0.08), WIND_SLAM + 0.1, 3.2)
								Sfx.play_at("roar", global_position + Vector3(0, 1.5, 0), -3.0, 0.7)
								Hud.inst.tip("slam", "A red ring cannot be blocked: get clear of it")
							else:
								_play(atk, 0.12, 0.8)
							_cur_attack = atk
							if global_position.distance_to(pl.global_position) < 5.0:
								Hud.inst.tip("guard", Hud.inst.words("Hold RMB to raise the shield", "Hold the shield button to block"))
				_face(pl.global_position, delta, 10.0)
		S.WINDUP:
			if _cur_attack != "slam":
				_face(pl.global_position, delta, 6.0)
			var wind := wind_len()
			if not _glinted and state_t >= wind - 0.3:
				# the tell: a glint off the weapon and a ring of steel, 0.3 s before the blow (the perfect block's window)
				_glinted = true
				_glint(_cur_attack == "slam")
			if state_t >= wind:
				_set_state(S.STRIKE)
				anim.speed_scale = 1.25
				if _cur_attack == "sling":
					_sling()
				elif _cur_attack == "slam":
					_slam()
				else:
					_strike()
		S.STRIKE:
			hv = global_basis.z * 2.0 * maxf(0.0, 0.25 - state_t) * 4.0
			if state_t > 0.3:
				_set_state(S.RECOVER)
		S.RECOVER:
			if state_t > 0.55:
				anim.speed_scale = 1.0
				_attack_cd = (randf_range(1.4, 2.8) if not slinger else randf_range(2.6, 4.0)) if not chief else randf_range(1.8, 3.0)
				_strafe = -_strafe if randf() < 0.4 else _strafe
				_set_state(S.CHASE)
				_play("run", 0.2)
		S.STAGGER:
			hv = _push * maxf(0.0, 1.0 - state_t * 3.0)
			if state_t > 0.45:
				_set_state(S.CHASE)
				_play("run", 0.25)
		S.STUN:
			hv = _push * maxf(0.0, 1.0 - state_t * 4.0)
			if state_t > _stun_len:
				_end_stun()
		S.DOWN:
			hv = _push * maxf(0.0, 1.0 - state_t * 1.6)
			if state_t > _down_len and not _rising:
				_rising = true
				# up again: the fall, played backwards
				_play_backwards("death", 0.6, 1.6)
			if state_t > _down_len + 0.75:
				_rising = false
				_set_state(S.CHASE)
				_play("run", 0.2)
		S.AIRBORNE:
			hv = _push
			if is_on_floor() and state_t > 0.2 and _vy <= 0.0:
				_land()
		S.PULLED:
			var to := _pull_to - global_position
			to.y = 0.0
			if to.length() < 0.4 or state_t > 1.2:
				_set_state(S.STAGGER)
				_push = Vector3.ZERO
				_play("hit2", 0.1, 1.0)
			else:
				hv = to.normalized() * minf(_pull_speed, to.length() / maxf(delta, 0.001))
		S.DEAD:
			hv = _push * maxf(0.0, 1.0 - state_t * 2.0)
			if state_t > 2.2 and not _faded:
				_faded = true
				_burn_away()
			if state_t > 3.6:
				queue_free()
	velocity.x = hv.x
	velocity.z = hv.z
	if _vy != 0.0:
		velocity.y = _vy
		_vy = 0.0
	elif is_on_floor():
		velocity.y = -1.0
	else:
		velocity.y -= 24.0 * delta
	move_and_slide()
	if global_position.y < Game.inst.world.height_at(global_position.x, global_position.z) - 1.0:
		global_position.y = Game.inst.world.height_at(global_position.x, global_position.z) + 0.2
	var p := Vector2(global_position.x, global_position.z)
	if p.length() > World.PLAY_R + 4.0:
		p = p.normalized() * (World.PLAY_R + 4.0)
		global_position.x = p.x
		global_position.z = p.y
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 11.0)
		for m in _flash_mats:
			m.set_shader_parameter("amount", maxf(_flash, _rim_base))
		model.scale = Vector3.ONE * _base_scale * (1.0 + 0.09 * _flash)
	_update_bar(delta)
	if _banner:
		_banner.rotation = Vector3(sin(_t * 3.1) * 0.06 + 0.05, sin(_t * TAU * 0.8) * 0.2, sin(_t * 2.3 + 1.0) * 0.05)


## How long this wind-up runs.
func wind_len() -> float:
	if _cur_attack == "slam":
		return WIND_SLAM
	if _cur_attack == "sling":
		return 0.85
	return WIND_CHIEF if chief else WIND


## Kobolds with an arm back or a blow in the air: no more than three at once.
static func _winding() -> int:
	var n := 0
	for e in Game.inst.enemies:
		if is_instance_valid(e) and not e.dead and (e.state == S.WINDUP or e.state == S.STRIKE):
			n += 1
	return n


func _glint(red: bool) -> void:
	var col := Color(1.0, 0.2, 0.1) if red else Color(1.0, 0.95, 0.75)
	var at := global_position + Vector3(0, height * 0.92, 0) + global_basis.z * 0.25
	var mi := MeshInstance3D.new()
	mi.mesh = Fx._quad(Vector2(1.0, 1.0))
	mi.material_override = Fx.glow_mat(col, 5.0, 0, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Fx.root().add_child(mi)
	mi.global_position = at
	mi.scale = Vector3.ONE * 0.15
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * (1.3 if red else 0.85), 0.1).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", Vector3.ONE * 0.02, 0.2).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	Fx.flash(at, col, 2.5, 3.5, 0.3)
	Sfx.play_at("equip", at, -7.0, 1.7 if not red else 1.1)


## A slung stone: flies flat and fast at where he stands; the shield stops it.
func _sling() -> void:
	var pl := Game.inst.player
	var from := global_position + Vector3(0, height * 0.85, 0) + global_basis.z * 0.3
	var at := pl.global_position + Vector3(0, 1.15, 0) + Vector3(pl.velocity.x, 0, pl.velocity.z) * 0.25
	Sfx.play_at("throw", from, -8.0, 1.5)
	var st := Stone.new()
	st.dir = (at - from).normalized()
	st.dmg = dmg
	st.src = global_position
	Fx.root().add_child(st)
	st.global_position = from


## The chieftain's ground slam: everything in the ring is struck, shield or no shield.
func _slam() -> void:
	var pl := Game.inst.player
	var at := global_position
	Sfx.play_at("slam", at, 0.0, 0.8)
	Sfx.play_at("quake", at, -4.0)
	Fx.slam_impact(at + global_basis.z * 0.8, SLAM_R * 0.8, Color(1.0, 0.35, 0.15), global_basis.z, true)
	Fx.crack(at + Vector3(0, 0.05, 0), global_basis.z, SLAM_R * 1.6, true, Color(1.0, 0.3, 0.1, 1.0))
	Game.inst.shake(0.9, 0.35)
	var to := pl.global_position - at
	to.y = 0.0
	if to.length() < SLAM_R + Player.RADIUS and pl.is_on_floor():
		pl.take_hit(dmg * 1.5, at, true, true)


var _cur_attack := "atk1"
var _stun_len := 2.0
var _down_len := 1.4
var _rising := false


func _separation() -> Vector3:
	var s := Vector3.ZERO
	for o in Game.inst.enemies:
		if o == self or not is_instance_valid(o) or o.dead:
			continue
		var d := global_position - o.global_position
		d.y = 0.0
		var l := d.length()
		if l < 1.8 and l > 0.01:
			s += d / l * (1.8 - l)
	return s


func _strike() -> void:
	var pl := Game.inst.player
	var to := pl.global_position - global_position
	to.y = 0.0
	Sfx.play_at("swing", global_position + Vector3(0, 1, 0), -8.0, 1.2)
	if to.length() < 1.9 + radius + Player.RADIUS and global_basis.z.angle_to(to.normalized()) < deg_to_rad(70):
		var blocked := pl.take_hit(dmg * randf_range(0.85, 1.15), global_position, chief)
		if blocked:
			# a blocked blow jars the arm: a short stagger, the Lancer's moment
			stagger(global_basis.z * -1.5, 0.5)


func _play_backwards(n: String, blend: float, rate: float) -> void:
	if anim.has_animation(n):
		anim.play(n, blend, -rate, true)


# ---- the Lancer's blows -----------------------------------------------------------------------------------------

## Damage with what it does to the body. kind: "flinch" | "stagger" | "knock" (down) | "launch" | "stun" | "none".
func hurt(amount: float, kind := "flinch", from := Vector3.ZERO, force := 0.0, crit := false, col := Color(1, 0.97, 0.92)) -> void:
	if dead:
		return
	hp -= amount
	_flash = 1.0
	_bar_seen = 3.5
	Game.inst.number(global_position + Vector3(0, height + (0.95 if chief else 0.62), 0), int(amount), crit, col, false, self)
	Hud.inst.set_target(self)
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else -global_basis.z
	if hp <= 0.0:
		_die(away, maxf(force, 3.0))
		return
	if boss and not _called and hp < hp_max * 0.5:
		_called = true
		Game.inst.boss_call(self)
	if chief and kind in ["flinch", "stagger"]:
		kind = "none" if kind == "flinch" else "flinch"
	match kind:
		"flinch":
			if state in [S.CHASE, S.RECOVER, S.STAGGER] and _t - _hit_anim_t > 0.25:
				_hit_anim_t = _t
				anim.play("hit" if randf() < 0.5 else "hit2", 0.05, 1.5)
				_push = away * force
				if state != S.STAGGER:
					_set_state(S.STAGGER)
					state_t = 0.25
		"stagger":
			stagger(away * force, 0.6)
		"knock":
			knockdown(away * force, 1.5)
		"launch":
			launch(away * force, 7.0)
		"stun":
			stun(2.2)


func stagger(push: Vector3, _len: float) -> void:
	if dead or state in [S.DOWN, S.AIRBORNE, S.STUN]:
		return
	if (chief or _t < resist_until) and state in [S.WINDUP, S.STRIKE]:
		# a chieftain, or a kobold that is resisting, is not knocked out of a blow it has begun: only a stun stops it
		return
	_push = push
	_set_state(S.STAGGER)
	anim.speed_scale = 1.0
	_play("hit2", 0.05, 1.2)


## Each time it is thrown down, stunned or launched within six seconds of the last, it resists more: the second
## lasts half as long, and after that it shrugs them off for four seconds ("Resist"), so a pack cannot be kept on
## its back for ever. Returns how much of the effect lands (1, 0.5 or 0).
func _cc_scale() -> float:
	if _t < resist_until:
		return 0.0
	var recent := 0
	for t in _cc:
		if _t - t < 6.0:
			recent += 1
	if recent >= 2:
		resist_until = _t + 4.0
		_cc.clear()
		Game.inst.callout(global_position + Vector3(0, height + 0.5, 0), "RESIST", Color(0.85, 0.88, 0.95))
		return 0.0
	_cc.append(_t)
	return 1.0 if recent == 0 else 0.5


func knockdown(push: Vector3, sec: float) -> void:
	if dead:
		return
	if chief:
		stagger(push * 0.5, 0.5)
		return
	var k := _cc_scale()
	if k <= 0.0:
		stagger(push * 0.4, 0.5)
		return
	sec *= k
	_drop_warn()
	_push = push
	_down_len = sec
	_rising = false
	_set_state(S.DOWN)
	anim.speed_scale = 1.0
	_play("death", 0.08, 1.7)
	_remove_stun_fx()


func launch(push: Vector3, vy: float) -> void:
	if dead:
		return
	if chief:
		stagger(push * 0.4, 0.5)
		return
	var k := _cc_scale()
	if k <= 0.0:
		stagger(push * 0.4, 0.5)
		return
	_cc_down = 1.2 * k
	_drop_warn()
	_push = push
	_vy = vy * (1.0 if k >= 1.0 else 0.75)
	_set_state(S.AIRBORNE)
	_play("death", 0.05, 1.4)
	_remove_stun_fx()


func _land() -> void:
	Fx.dust(global_position, 1.2)
	Sfx.play_at("land", global_position, -10.0)
	_push = _push * 0.3
	_down_len = _cc_down
	_set_state(S.DOWN)
	state_t = 0.2


var _cc_down := 1.2


## A wind-up cut short takes its warning ring with it.
func _drop_warn() -> void:
	if _warn and is_instance_valid(_warn):
		_warn.queue_free()
	_warn = null


func stun(sec: float) -> void:
	if dead:
		return
	var k := _cc_scale()
	if k <= 0.0:
		stagger(Vector3.ZERO, 0.4)
		return
	_drop_warn()
	_stun_len = sec * (0.5 if chief else 1.0) * k
	_push = Vector3.ZERO
	_set_state(S.STUN)
	anim.speed_scale = 1.0
	_play("hit", 0.08, 0.6)
	await get_tree().create_timer(0.35).timeout
	if state == S.STUN:
		_play("idle3", 0.3, 0.35)
	if stun_fx == null and not dead:
		stun_fx = Fx.stun_stars(self, height + 0.25)


func _end_stun() -> void:
	_remove_stun_fx()
	_set_state(S.CHASE)
	_play("run", 0.2)


func _remove_stun_fx() -> void:
	if stun_fx and is_instance_valid(stun_fx):
		stun_fx.queue_free()
	stun_fx = null


## Drag toward `to` at `spd` m/s (chains).
func pull(to: Vector3, spd: float) -> void:
	if dead:
		return
	if (chief or _t < resist_until) and state in [S.WINDUP, S.STRIKE]:
		return      # a chain does not drag a chieftain, or a kobold that is resisting, out of its blow
	_pull_to = to
	_pull_speed = spd * (0.6 if chief else 1.0)
	_set_state(S.PULLED)
	anim.speed_scale = 1.0
	_play("hit2", 0.05, 0.6)
	_remove_stun_fx()


func taunt(sec: float) -> void:
	taunted_until = _t + sec
	_attack_cd = minf(_attack_cd, 0.6)


func slow(mult: float, sec: float) -> void:
	slow_mult = mult
	slow_until = _t + sec


func ignite(dps: float, sec: float, src := "") -> void:
	for b in burn:
		if b.src == src and src != "":
			b.until = _t + sec
			b.dps = maxf(b.dps, dps)
			return
	burn.append({"dps": dps, "until": _t + sec, "src": src, "acc": 0.0})


func _tick_burn(delta: float) -> void:
	if burn.is_empty() or dead:
		return
	var keep := []
	for b in burn:
		if _t < b.until:
			b.acc += b.dps * delta
			if b.acc >= b.dps * 1.0:
				var v: float = b.acc
				b.acc = 0.0
				hp -= v
				Game.inst.number(global_position + Vector3(0, height + (0.95 if chief else 0.62), 0), int(v), false, Color(1.0, 0.58, 0.22), true, self)
				_flash = maxf(_flash, 0.25)
				_bar_seen = 3.5
				if hp <= 0.0:
					_die(Vector3.UP, 1.0)
					return
			keep.append(b)
	burn = keep


func _die(away: Vector3, force: float) -> void:
	dead = true
	hp = 0.0
	_push = away * force
	_set_state(S.DEAD)
	anim.speed_scale = 1.0
	_play("death" if randf() < 0.5 else "death2", 0.08, 1.1)
	_remove_stun_fx()
	_drop_warn()
	collision_layer = 0
	Sfx.play_at("crunch", global_position + Vector3(0, 1, 0), -6.0)
	Game.inst.on_enemy_died(self)
	Game.inst.player.add_mp(15.0)


# ---- arms, marks, the bar, the end -------------------------------------------------------------------------------

## A bone's rest frame in the kobold's own space (through the model's scale and any node between), so gear hung on
## the bone can be built in metres, the right way up.
func _rest_in_root(sk: Skeleton3D, bone: String) -> Transform3D:
	var i := sk.find_bone(bone)
	if i < 0:
		return Transform3D()
	var t := sk.get_bone_global_rest(i)
	var n: Node = sk
	while n != self and n is Node3D:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Hang a holder on a bone, posed so that in the rest pose it sits at `at` (kobold space, metres, unrotated).
func _hang(sk: Skeleton3D, bone: String, at: Transform3D) -> Node3D:
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	sk.add_child(att)
	var h := Node3D.new()
	att.add_child(h)
	h.transform = _rest_in_root(sk, bone).affine_inverse() * at
	return h


static func _mat(c: Color, metal := 0.0, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


static func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, dir := Vector3.UP) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = pos
	if not dir.is_equal_approx(Vector3.UP):
		mi.basis = Basis(Quaternion(Vector3.UP, dir.normalized()))
	return mi


static func _cyl(r0: float, r1: float, h: float, seg := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r0
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


## Crude arms in the right fist (a spear, a studded club or a long knife); a chieftain carries a great spiked club,
## wears a crown of horn and bone, and has a war banner over his back.
func _arm(kind: int) -> void:
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var wood := _mat(Color(0.32, 0.21, 0.12), 0.0, 0.85)
	var iron := _mat(Color(0.38, 0.37, 0.36), 0.75, 0.42)
	var bone := _mat(Color(0.86, 0.8, 0.66), 0.0, 0.6)
	var cm := _mat(Color(1, 1, 1), 0.0, 0.92)
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.albedo_texture = _banner_tex()
	cm.alpha_scissor_threshold = 0.5
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	cm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var band_m := _mat(Color(0.55, 0.36, 0.14), 0.7, 0.38)
	for m in [wood, iron, bone, cm, band_m]:     # gear burns away with the body
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_OBJECT_DITHER
		m.distance_fade_min_distance = NEAR_FADE.x
		m.distance_fade_max_distance = NEAR_FADE.y
		_mats.append(m)
	# the fist: centred a little short of the knuckles, its grip line running pinky -> index (the way a held haft lies)
	var wrist := _rest_in_root(sk, "mixamorig_RightHand").origin
	var idx := _rest_in_root(sk, "mixamorig_RightHandIndex1").origin
	var mid := _rest_in_root(sk, "mixamorig_RightHandMiddle1").origin
	var lit := _rest_in_root(sk, "mixamorig_RightHandPinky1").origin
	var knuck := (idx + mid + lit) / 3.0
	var along := (knuck - wrist).normalized()
	var shaft := (idx - lit).normalized()
	shaft = (shaft - along * shaft.dot(along)).normalized()
	var fist := Transform3D(Basis(along, shaft, along.cross(shaft)), wrist + (knuck - wrist) * 0.75)
	var w := _hang(sk, "mixamorig_RightHand", fist)
	if boss:
		w.scale *= 1.35      # the war-chief's club is a tree
	var pick := (kind + randi()) % 3 if not chief else 3
	match pick:
		0:      # spear: held a third of the way up, a leaf blade and a bone collar
			_part(w, _cyl(0.022, 0.02, 1.7), wood, Vector3(0, 0.3, 0))
			_part(w, _cyl(0.045, 0.0, 0.26, 6), iron, Vector3(0, 1.28, 0))
			_part(w, _cyl(0.032, 0.032, 0.06), bone, Vector3(0, 1.13, 0))
		1:      # club: a swelling log with iron studs near the end
			_part(w, _cyl(0.03, 0.075, 0.8), wood, Vector3(0, 0.3, 0))
			for k in 8:
				var a := TAU * k / 8.0
				var o := Vector3(cos(a), 0, sin(a))
				_part(w, _cyl(0.024, 0.0, 0.08, 5), iron, o * 0.068 + Vector3(0, 0.5 + (k % 2) * 0.12, 0), o)
		2:      # long knife
			_part(w, _cyl(0.018, 0.018, 0.14), wood, Vector3(0, -0.01, 0))
			var blade := PrismMesh.new()
			blade.size = Vector3(0.055, 0.46, 0.012)
			_part(w, blade, iron, Vector3(0, 0.3, 0))
			var guard := BoxMesh.new()
			guard.size = Vector3(0.14, 0.025, 0.03)
			_part(w, guard, iron, Vector3(0, 0.07, 0))
		3:      # the chieftain's great spiked club
			_part(w, _cyl(0.04, 0.1, 1.15), wood, Vector3(0, 0.42, 0))
			_part(w, _cyl(0.115, 0.115, 0.18, 10), iron, Vector3(0, 0.86, 0))
			for k in 10:
				var a := TAU * k / 10.0
				var o := Vector3(cos(a), 0, sin(a))
				_part(w, _cyl(0.034, 0.0, 0.15, 5), iron, o * 0.12 + Vector3(0, 0.86 + (k % 2 - 0.5) * 0.08, 0), o)
			_part(w, _cyl(0.04, 0.0, 0.2, 6), iron, Vector3(0, 1.05, 0))
	if not chief:
		return
	# a crown of horn and bone set on the skull
	var head := _rest_in_root(sk, "mixamorig_Head").origin
	var top := head + Vector3(0, (height - head.y) * 0.55, 0)
	var crown := _hang(sk, "mixamorig_Head", Transform3D(Basis.IDENTITY, top))
	var band := TorusMesh.new()
	band.inner_radius = 0.11
	band.outer_radius = 0.14
	band.rings = 18
	band.ring_segments = 6
	_part(crown, band, band_m, Vector3.ZERO)
	for k in 7:
		var a := TAU * k / 7.0
		var h := 0.2 if k % 2 == 0 else 0.12
		var o := Vector3(cos(a), 0, sin(a))
		_part(crown, _cyl(0.026, 0.0, h, 5), bone, o * 0.125 + Vector3(0, h * 0.45, 0), (Vector3.UP + o * 0.35))
	var gem := MeshInstance3D.new()
	gem.mesh = Fx._quad(Vector2(0.2, 0.2))
	gem.material_override = Fx.glow_mat(Color(1.0, 0.32, 0.1), 2.5, 0, true)
	crown.add_child(gem)
	gem.position = Vector3(0, 0.03, 0.15)
	# the war banner, on a pole over his back
	var spine := _rest_in_root(sk, "mixamorig_Spine2").origin
	var pole := _hang(sk, "mixamorig_Spine2", Transform3D(Basis.IDENTITY, spine + Vector3(0.08, -0.1, -0.2)))
	_part(pole, _cyl(0.022, 0.018, 1.6), wood, Vector3(0, 0.6, 0))
	_part(pole, _cyl(0.036, 0.0, 0.14, 5), bone, Vector3(0, 1.47, 0))
	var bar := _part(pole, _cyl(0.015, 0.015, 0.5), wood, Vector3(0, 1.32, 0), Vector3.RIGHT)
	bar.position.x = 0.22
	# the cloth hangs from the crossbar and swings in the wind
	_banner = Node3D.new()
	pole.add_child(_banner)
	_banner.position = Vector3(0.24, 1.31, 0)
	var cloth := QuadMesh.new()
	cloth.size = Vector2(0.46, 0.72)
	_part(_banner, cloth, cm, Vector3(0, -0.36, 0))


func _make_bar() -> void:
	_bar = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 0.15)
	_bar.mesh = q
	_bar_mat = ShaderMaterial.new()
	_bar_mat.shader = load("res://shaders/fx/hpbar.gdshader")
	_bar_mat.set_shader_parameter("fill", Color(0.92, 0.6, 0.14) if chief else Color(0.82, 0.14, 0.08))
	_bar.material_override = _bar_mat
	_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bar)
	_bar.position = Vector3(0, height + (0.75 if chief else 0.45), 0)
	_bar.visible = chief


## Shown a while after it is hurt (always over a chieftain); the part just lost trails behind in pale gold.
func _update_bar(delta: float) -> void:
	if _bar == null:
		return
	_bar_seen -= delta
	var r := clampf(hp / hp_max, 0.0, 1.0)
	_bar_lag = maxf(r, _bar_lag - delta * 0.6)
	var show := not dead and (chief or (r < 0.999 and _bar_seen > 0.0))
	# a kobold faded out right in front of the lens takes its plate with it
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(global_position) < NEAR_FADE.y:
		show = false
	_bar.visible = show
	if show:
		_bar_mat.set_shader_parameter("ratio", r)
		_bar_mat.set_shader_parameter("lag", _bar_lag)
		_bar_mat.set_shader_parameter("alpha", 1.0 if chief else clampf(_bar_seen * 2.0, 0.0, 1.0))


## The body burns away: embers and a little smoke rise off it as it dithers out and settles.
func _burn_away() -> void:
	Fx.embers_rise(global_position + Vector3(0, height * 0.3, 0), height)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		for m in _mats:
			m.distance_fade_min_distance = NEAR_FADE.x + v * 60.0
			m.distance_fade_max_distance = NEAR_FADE.y + v * 75.0, 0.0, 1.0, 1.2).set_delay(0.15)
	var t2 := create_tween()
	t2.tween_property(model, "position:y", model.position.y - 0.2, 1.3)


## The chieftain's war banner: coarse red cloth, a darker hem, a bone-white sigil of a clawed hand slashed thrice,
## the bottom edge torn ragged (cut out by its alpha).
static func _banner_tex() -> Texture2D:
	if _banner_t:
		return _banner_t
	var w := 64
	var h := 100
	var img := Image.create(w, h, true, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	var tear: Array[float] = []
	for x in w:
		tear.append(h - 4.0 - absf(sin(x * 0.55) * 7.0) - rng.randf() * 6.0 - (14.0 if (x / 9) % 2 == 0 else 0.0))
	for y in h:
		for x in w:
			var weave := 0.9 + 0.1 * sin(x * 2.7) * sin(y * 3.1) + rng.randf() * 0.06
			var c := Color(0.52, 0.07, 0.04) * weave
			var hem := x < 4 or x >= w - 4 or y < 6
			if hem:
				c = Color(0.3, 0.04, 0.02) * weave
			# the sigil: a ring and three slashes through it
			var p := Vector2(x - w * 0.5, y - h * 0.42)
			var ring := absf(p.length() - 16.0) < 2.2
			var slash := false
			for k in 3:
				var o := float(k - 1) * 8.0
				var q := p - Vector2(o, 0)
				if absf(q.x + q.y * 0.35) < 1.8 and absf(q.y) < 19.0:
					slash = true
			if ring or slash:
				c = Color(0.86, 0.8, 0.66) * (0.9 + rng.randf() * 0.1)
			c.a = 1.0 if float(y) < tear[x] else 0.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	_banner_t = ImageTexture.create_from_image(img)
	return _banner_t


## A slinger's stone in flight.
class Stone extends Node3D:
	var dir := Vector3.FORWARD
	var dmg := 100.0
	var src := Vector3.ZERO
	var _life := 0.0
	const SPEED := 19.0

	func _ready() -> void:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.085
		sm.height = 0.17
		sm.radial_segments = 8
		sm.rings = 4
		mi.mesh = sm
		mi.material_override = Kobold._mat(Color(0.34, 0.32, 0.3), 0.0, 0.9)
		add_child(mi)
		var tr := MeshInstance3D.new()
		tr.mesh = Fx._quad(Vector2(0.09, 0.9))
		tr.material_override = Fx.glow_mat(Color(0.9, 0.86, 0.78), 0.9, 0, false)
		tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tr)
		tr.position = Vector3(0, 0, 0.5)
		tr.rotation = Vector3(-PI / 2, 0, 0)

	func _physics_process(delta: float) -> void:
		_life += delta
		var step := dir * SPEED * delta
		# it drops a little as it goes
		dir = (dir + Vector3(0, -0.35, 0) * delta).normalized()
		look_at(global_position + dir, Vector3.UP)
		global_position += step
		var pl := Game.inst.player
		if pl and not pl.dead and global_position.distance_to(pl.global_position + Vector3(0, 1.1, 0)) < 0.75:
			pl.take_hit(dmg, src, false)
			queue_free()
			return
		var g := Game.inst.world.height_at(global_position.x, global_position.z)
		if global_position.y < g + 0.05 or _life > 1.8:
			Fx.dust(Vector3(global_position.x, g, global_position.z), 0.5)
			queue_free()
