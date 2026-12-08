## The Lancer the player drives. Heavy and deliberate: he turns to his road while travelling, squares up to the
## crosshair the instant he acts, plants his feet for most skills (they carry him only as far as they lunge), and walks
## slowly behind his raised shield. Out of a fight he slings lance and shield on his back; any attack draws them.
class_name Player
extends CharacterBody3D

const RUN_SPEED := 5.6
const GUARD_SPEED := 1.0          # a guarded step behind the tower board (the clips are made for it)
const GRAVITY := 24.0
const TURN_RATE := 12.0
const RADIUS := 0.42

var body: HeroBody
var cam: CamRig
var skills: Skills
var controls := false

var hp := 5200.0
var hp_max := 5200.0
var mp := 220.0
var mp_max := 300.0
var dead := false

var yaw := 0.0                    # the way he faces
var armed := 1.0                  # 0 stowed .. 1 in hand (animation blend)
var stowed := false
var guarding := false
var guard := 0.0                  # blend for the raised shield
var lock_until := 0.0             # a skill holds his feet until then (game seconds)
var acting_id := ""
var forced := Vector3.ZERO        # skill-driven ground velocity (lunges, charges)
var forced_until := 0.0
var air_vy := 0.0
var superarmor_until := 0.0
var iframes_until := 0.0
var last_combat := -100.0
var drawing := false
var guard_since := -10.0         # when the shield last came up (for the perfect block)
var _ward: Node3D               # the golden arc in front while the shield is up
var charging := false           # a shield charge: run legs, shield braced
var _t := 0.0
var _step_t := 0.0
var _hurt_flash := 0.0
var aura: Node3D
var sta := 100.0                 # the shield arm: each blow taken on the board costs some, and it comes back when lowered
var guard_broken_until := 0.0    # the board cannot come up again until then
var _sta_wait := 0.0
var _assist_dir := Vector3.ZERO  # by thumb: the way the running skill is aimed (at its foe), until _assist_until
var _assist_until := 0.0

const STA_MAX := 100.0
const STA_BLOCK := 20.0          # a blow blocked
const STA_HEAVY := 45.0          # a chieftain's
const STA_REGEN := 35.0          # per second with the board down

signal hp_changed
signal mp_changed


func setup(armor: int) -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	floor_snap_length = 0.6
	floor_max_angle = deg_to_rad(50)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = 1.9
	cs.shape = cap
	cs.position.y = 0.95
	add_child(cs)
	body = HeroBody.new()
	add_child(body)
	body.setup(armor)
	body.build_tree()
	_hero_layer()
	cam = CamRig.new()
	add_child(cam)
	cam.target = self
	skills = Skills.new()
	skills.player = self
	add_child(skills)


func set_armor(armor: int) -> void:
	var was_stowed := stowed
	body.queue_free()
	body = HeroBody.new()
	add_child(body)
	body.setup(armor)
	body.build_tree()
	_hero_layer()
	body.rotation.y = 0.0
	if was_stowed:
		body.set_stowed(true)


## The hero's meshes sit on render layer 3 alone. His own fill light (on the camera) reaches only that layer, so dark
## plate in shade keeps its shape without the light spilling onto the grass; the big blasts' lights leave it out, so
## he isn't washed the same flat colour as the foes round him; ground decals (layer 1) don't paint him.
const HERO_LAYER := 4

func _hero_layer() -> void:
	for mi in body.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).layers = HERO_LAYER


func set_controls(on: bool) -> void:
	controls = on
	cam.active = on


func face_yaw(y: float) -> void:
	yaw = y
	rotation.y = y


func now() -> float:
	return _t


# ---- the frame -------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_t += delta
	if dead:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		velocity.y -= GRAVITY * delta
		move_and_slide()
		return
	var inp := Vector2.ZERO
	if controls and not Hud.inst.book_open:
		# no dead zone here: keys are all or nothing, and the touch stick has taken its own out already
		inp = Input.get_vector("move_l", "move_r", "move_f", "move_b", 0.0)
	var cb := cam.basis_flat()
	var wish := (cb.x * inp.x + cb.z * inp.y)
	wish.y = 0.0
	var locked := _t < lock_until
	# the shield: held while its button is down and nothing else holds him
	var want_guard := controls and skills.guard_held() and not locked and _t >= guard_broken_until
	if want_guard and stowed:
		draw_gear()
	var was_guarding := guarding
	guarding = want_guard and not drawing
	if guarding and not was_guarding:
		guard_since = _t
		if not is_instance_valid(_ward):
			_ward = Fx.guard_ward(self)
	if not guarding and is_instance_valid(_ward):
		_ward.fade()
		_ward = null
	guard = move_toward(guard, 1.0 if guarding else 0.0, delta * 7.0)
	if guarding:
		_sta_wait = 0.6
	elif _sta_wait > 0.0:
		_sta_wait -= delta
	elif sta < STA_MAX:
		sta = minf(STA_MAX, sta + STA_REGEN * delta)
	var hv := Vector3(velocity.x, 0, velocity.z)
	if _t < forced_until:
		hv = forced
	elif locked:
		hv = hv.move_toward(Vector3.ZERO, 30.0 * delta)
	elif guarding:
		yaw = lerp_angle(yaw, cam.yaw + PI, minf(1.0, delta * 14.0))
		hv = hv.move_toward(wish * GUARD_SPEED, 12.0 * delta)
	else:
		var target_v := wish.normalized() * RUN_SPEED * minf(1.0, inp.length()) if wish.length() > 0.001 else Vector3.ZERO
		var acc := 26.0 if target_v.length() > hv.length() else 34.0
		hv = hv.move_toward(target_v, acc * delta)
		if wish.length() > 0.1:
			yaw = lerp_angle(yaw, atan2(-wish.x, -wish.z) + PI, minf(1.0, delta * TURN_RATE))
	rotation.y = yaw
	if is_on_floor() and air_vy <= 0.0:
		velocity.y = -1.0
	else:
		velocity.y -= GRAVITY * delta
	if air_vy > 0.0:
		velocity.y = air_vy
		air_vy = 0.0
	velocity.x = hv.x
	velocity.z = hv.z
	move_and_slide()
	_stay_in_glade()
	# animation
	var flat := Vector3(velocity.x, 0, velocity.z)
	var speed := flat.length() if not locked and _t >= forced_until else 0.0
	if charging:
		speed = flat.length()
	var local := global_basis.inverse() * flat
	var gdir := Vector2(-local.x, -local.z) / GUARD_SPEED
	gdir = Vector2(clampf(gdir.x, -1, 1), clampf(-gdir.y, -1, 1))
	armed = move_toward(armed, 0.0 if stowed else 1.0, delta * 4.0)
	body.drive(speed, armed, guard, gdir, 1.0 if charging else -1.0)
	_footsteps(delta, speed)
	# out of the fight a while: sling the gear
	if not stowed and not drawing and not guarding and not locked and _t - last_combat > 9.0 and not body.acting():
		stow_gear()
	# regeneration
	var in_fight := _t - last_combat < 6.0
	add_mp(delta * (2.0 if in_fight else 9.0))
	if not in_fight:
		heal(delta * hp_max * 0.03, false)
	if _hurt_flash > 0.0:
		_hurt_flash -= delta


func _stay_in_glade() -> void:
	var p := Vector2(global_position.x, global_position.z)
	if p.length() > World.FIGHT_R:
		p = p.normalized() * World.FIGHT_R
		global_position.x = p.x
		global_position.z = p.y


func _footsteps(delta: float, speed: float) -> void:
	if speed < 0.4 or not is_on_floor():
		_step_t = 0.0
		return
	_step_t += delta * speed / (1.0 if speed > 3.0 else 0.7)
	if _step_t > 1.55:
		_step_t = 0.0
		Sfx.play_at("step" if speed > 3.0 else "walk", global_position, -14.0 if speed > 3.0 else -18.0)


# ---- gear ----------------------------------------------------------------------------------------------------------

func stow_gear() -> void:
	if stowed or drawing:
		return
	drawing = true
	if body.has_anim("l_ustow"):
		body.act("l_ustow", 1.0, 0.0, -1.0, 0.12, 0.25)
	else:
		body.act("u_unarmed_equip_over_shoulder", 1.25, 0.2, 1.35, 0.15, 0.3)
	await get_tree().create_timer(0.38 / 1.25 + 0.05).timeout
	body.set_stowed(true)
	stowed = true
	Sfx.play_at("equip", global_position, -12.0)
	await get_tree().create_timer(0.35).timeout
	drawing = false


## Draws lance and shield over the shoulder; quick, so a skill pressed while stowed still feels immediate.
func draw_gear() -> void:
	if not stowed or drawing:
		return
	drawing = true
	last_combat = maxf(last_combat, _t - 4.0)     # drawn for five seconds at least, whatever comes of it
	if body.has_anim("l_udraw"):
		body.act("l_udraw", 1.0, 0.0, -1.0, 0.05, 0.15)
	else:
		body.act("u_unarmed_equip_over_shoulder", 2.2, 0.25, 0.95, 0.06, 0.12)
	await get_tree().create_timer(0.16).timeout
	body.set_stowed(false)
	stowed = false
	Sfx.play_at("equip", global_position, -9.0)
	await get_tree().create_timer(0.12).timeout
	drawing = false


# ---- what skills use -----------------------------------------------------------------------------------------------

## Squares him up to the crosshair and holds his feet for `sec` (unless forced motion carries him).
func commit(sec: float, id := "") -> void:
	yaw = cam.yaw + PI
	_assist_until = 0.0
	if TouchPad.active:
		# a thumb cannot aim like a mouse: he turns to the foe he is all but facing and the blow goes at it. The view
		# stays where the player put it unless the foe is well off to one side, and then only eases part of the way
		var e := assist_target()
		if e != null:
			var to := e.global_position - global_position
			to.y = 0.0
			if to.length() > 0.05:
				_assist_dir = to.normalized()
				_assist_until = _t + sec + 0.4
				yaw = atan2(_assist_dir.x, _assist_dir.z)
				cam.nudge_to(e.global_position)
	rotation.y = yaw
	lock_until = maxf(lock_until, _t + sec)
	acting_id = id
	last_combat = _t
	guarding = false


func release() -> void:
	lock_until = _t
	acting_id = ""


func locked() -> bool:
	return _t < lock_until


## Carries him along the ground: `dist` metres in `sec` along his facing (or a direction).
func lunge(dist: float, sec: float, dir := Vector3.ZERO) -> void:
	var d := dir if dir != Vector3.ZERO else forward()
	d.y = 0.0
	forced = d.normalized() * (dist / maxf(sec, 0.01))
	forced_until = _t + sec


func stop_lunge() -> void:
	forced_until = _t


func hop(vy: float) -> void:
	air_vy = vy


func forward() -> Vector3:
	return global_basis.z


func aim_dir() -> Vector3:
	if TouchPad.active and _t < _assist_until:
		return _assist_dir
	return cam.aim_dir()


## Touch aim assist: the foe a blow should go at. Near him, anything in the front half-circle (the nearest to the
## aim wins); further out, only what is close to the aim's line. Nothing behind him: he is never spun about.
func assist_target() -> Kobold:
	var best: Kobold = null
	var best_s := INF
	var f := flat_aim()
	for e in Game.inst.enemies:
		if not is_instance_valid(e) or e.dead:
			continue
		var to: Vector3 = e.global_position - global_position
		to.y = 0.0
		var dist := to.length()
		if dist > 22.0 or dist < 0.05:
			continue
		var ang := rad_to_deg(f.angle_to(to / dist))
		var cone := 80.0 if dist < 7.0 else lerpf(80.0, 18.0, clampf((dist - 7.0) / 9.0, 0.0, 1.0))
		if ang > cone:
			continue
		var s := ang + dist * 4.0
		if s < best_s:
			best_s = s
			best = e
	return best


func flat_aim() -> Vector3:
	var d := aim_dir()
	d.y = 0.0
	return d.normalized()


## The enemy nearest the crosshair within reach (TERA's lock-on for chains and charges).
func pick_target(reach: float, cone_deg := 14.0) -> Kobold:
	var best: Kobold = null
	var best_s := INF
	var o := cam.camera.global_position
	var d := aim_dir()
	if TouchPad.active:
		# by thumb: measured on the ground from where he stands, and wider
		o = global_position + Vector3(0, 0.8, 0)
		d = flat_aim()
		cone_deg *= 1.5
	for e in Game.inst.enemies:
		if not is_instance_valid(e) or e.dead:
			continue
		var c: Vector3 = e.global_position + Vector3(0, 0.8, 0)
		if c.distance_to(global_position) > reach:
			continue
		var to := (c - o)
		var ang := rad_to_deg(d.angle_to(to.normalized()))
		var slack := rad_to_deg(atan2(e.radius + 0.5, to.length()))
		if ang > cone_deg + slack:
			continue
		var s := ang + to.length() * 0.15
		if s < best_s:
			best_s = s
			best = e
	return best


func add_mp(v: float) -> void:
	mp = clampf(mp + v, 0.0, mp_max)
	mp_changed.emit()


func heal(v: float, show := true) -> void:
	if dead:
		return
	hp = minf(hp_max, hp + v)
	hp_changed.emit()
	if show and v >= 1.0:
		Game.inst.number(global_position + Vector3(0, 2.2, 0), int(v), false, Color(0.5, 1.0, 0.55))


func buff_mult(kind: String) -> float:
	return skills.buff_mult(kind)


# ---- getting hit ----------------------------------------------------------------------------------------------------

## A blow from `from` (a world position). Returns true if the shield took it.
func take_hit(dmg: float, from: Vector3, heavy := false, unblockable := false) -> bool:
	if dead:
		return false
	last_combat = _t
	if _t < iframes_until:
		return true
	var to := from - global_position
	to.y = 0.0
	var front := to.normalized().dot(forward()) > 0.2
	var broke := false
	if guarding and front and not unblockable:
		var perfect0 := _t - guard_since < 0.3
		var cost := 0.0 if perfect0 else (STA_HEAVY if heavy else STA_BLOCK)
		if sta < cost:
			# the arm is spent: the blow drives the board aside. Half of it gets through, he reels, and the board
			# will not come up again for two seconds
			broke = true
			sta = 0.0
			guarding = false
			guard_broken_until = _t + 2.0
			dmg *= 0.5
			Sfx.play_at("block", global_position + Vector3(0, 1.2, 0), 0.0, 0.7)
			Fx.sparks(body.shield_center(), to.normalized(), Color(1.0, 0.5, 0.3), 30)
			Game.inst.callout(global_position + Vector3(0, 2.5, 0), "GUARD BROKEN", Color(1.0, 0.45, 0.3), true)
			Hud.inst.tip("stamina", "Every block tires the shield arm. Lower it to recover")
		else:
			sta -= cost
			if perfect0:
				sta = minf(STA_MAX, sta + 25.0)
	if guarding and front and not unblockable and not broke:
		# the shield takes it: sparks off the face, a shove back, the counter is ready
		var perfect := _t - guard_since < 0.3
		Game.inst.count("blocks")
		if perfect:
			Game.inst.count("perfect")
		else:
			Hud.inst.tip("perfect", "Raise the shield just as a blow lands for a Perfect Block")
		Sfx.play_at("block", global_position + Vector3(0, 1.2, 0), -2.0)
		Fx.sparks(body.shield_center(), to.normalized(), Color(1.0, 0.8, 0.45), 26 if not perfect else 44)
		Fx.ring(global_position + Vector3(0, 1.2, 0) + to.normalized() * 0.6, 1.1 if not perfect else 2.0, Color(1.0, 0.85, 0.5), 0.25, to.normalized())
		if not perfect:
			lunge(0.35 if not heavy else 0.9, 0.12, -to.normalized())
		if body.has_anim("l_block_hit"):
			body.act("l_block_hit", 1.2 if not heavy else 0.9, 0.0, -1.0, 0.03, 0.15)
		else:
			body.act("block", 1.4, 0.0, -1.0, 0.04, 0.15)
		Fx.shield_flash(body.shield_center(), forward(), perfect)
		if is_instance_valid(_ward):
			_ward.pulse(perfect)
		add_mp(6.0 if not perfect else 20.0)
		if perfect:
			skills.line = mini(skills.line + 1, 5)
			skills.buffs["line"] = now() + 12.0
			Sfx.play_at("parry", global_position + Vector3(0, 1.2, 0), 0.0, 1.2)
			Fx.flash(body.shield_center(), Color(1.0, 0.92, 0.7), 8.0, 6.0, 0.25)
			Game.inst.callout(global_position + Vector3(0, 2.5, 0), "PERFECT BLOCK", Color(1.0, 0.88, 0.55), true)
			Game.inst.slowmo(0.25, 0.09)
		skills.on_blocked()
		Game.inst.shake(0.25 if not heavy else 0.6, 0.15)
		Game.inst.hitstop(0.035 if not perfect else 0.065)
		return true
	skills.line = 0
	var dr := skills.damage_taken_mult()
	var v := dmg * dr
	hp -= v
	hp_changed.emit()
	_hurt_flash = 0.3
	Hud.inst.hurt(v / hp_max)
	Game.inst.number(global_position + Vector3(0, 2.0, 0), int(v), false, Color(1.0, 0.35, 0.3))
	Sfx.play_at("hit", global_position + Vector3(0, 1.2, 0), -6.0, 0.8)
	Game.inst.shake(0.3 if not heavy else 0.8, 0.2)
	Game.inst.count("taken", v)
	if broke or unblockable:
		# a broken guard or a slam: he reels for a full second whatever he was doing
		skills.interrupt()
		body.act("l_hit" if body.has_anim("l_hit") else "impact", 0.75, 0.0, -1.0, 0.05, 0.2)
		lock_until = _t + 1.0
		lunge(1.6 if unblockable else 0.7, 0.25, -to.normalized())
	elif not locked() and _t > superarmor_until:
		if body.has_anim("l_hit"):
			body.act("l_hit", 1.3, 0.0, -1.0, 0.05, 0.2)
		else:
			body.act(["impact", "impact2", "impact3"][randi() % 3], 1.3, 0.0, -1.0, 0.05, 0.2)
		lock_until = _t + 0.35
	if hp <= 0.0:
		_die()
	return false


func _die() -> void:
	dead = true
	hp = 0.0
	hp_changed.emit()
	controls = false
	skills.interrupt()
	if body.has_anim("l_death"):
		body.act_to_end("l_death", 1.0, 0.1)
	else:
		body.act("death", 1.0, 0.0, -1.0, 0.1, 0.01)
	await get_tree().create_timer(1.6).timeout
	Game.inst.player_died()


func revive(at: Vector3) -> void:
	dead = false
	hp = hp_max
	mp = mp_max * 0.6
	global_position = at
	velocity = Vector3.ZERO
	body.stop_act(0.1)
	hp_changed.emit()
	mp_changed.emit()
	controls = true
	lock_until = 0.0
	sta = STA_MAX
	guard_broken_until = 0.0
	skills.reset_cooldowns()
