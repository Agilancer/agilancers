## Third-person camera: an orbit over the right shoulder that follows the hero with a little lag, never goes through
## stone or trunks, kicks its field of view on charges and shakes on heavy blows.
class_name CamRig
extends Node3D

var target: Node3D
var camera: Camera3D
var arm: SpringArm3D
var pivot: Node3D
var active := false
var yaw := 0.0                  # camera looks along (-sin yaw, 0, -cos yaw)
var pitch := -0.18
var dist := 5.2
var dist_target := 5.2
var sens := 0.0026
var fov_base := 64.0
var fov_kick := 0.0
var _shake := 0.0
var _shake_t := 0.0
var _shake_dur := 0.0
var _noise := FastNoiseLite.new()
var _follow := Vector3.ZERO
var _tt := 0.0

const SHOULDER := Vector3(1.15, 0.0, 0.0)     # the hero stands left of centre, the fight ahead of him stays clear
const HEIGHT := 1.75


func _ready() -> void:
	top_level = true
	pivot = Node3D.new()
	add_child(pivot)
	arm = SpringArm3D.new()
	arm.collision_mask = 1
	arm.margin = 0.25
	var sph := SphereShape3D.new()
	sph.radius = 0.25
	arm.shape = sph
	pivot.add_child(arm)
	camera = Camera3D.new()
	camera.fov = fov_base
	camera.near = 0.08
	camera.far = 900.0
	arm.add_child(camera)
	# a soft warm fill from just above the lens that lights only the hero (his layer), so his dark plate never sinks
	# into the shade behind him
	var fill := OmniLight3D.new()
	fill.light_cull_mask = 4
	fill.light_color = Color(1.0, 0.9, 0.76)
	fill.light_energy = 0.55
	fill.light_specular = 0.6
	fill.omni_range = 11.0
	fill.omni_attenuation = 0.6
	fill.shadow_enabled = false
	fill.light_volumetric_fog_energy = 0.0
	fill.position = Vector3(-0.6, 1.2, 0.0)
	camera.add_child(fill)
	_noise.frequency = 2.5
	if target:
		_follow = target.global_position


func snap() -> void:
	if target == null:
		return
	yaw = target.rotation.y + PI if target is Player else yaw
	if target is Player:
		yaw = (target as Player).yaw - PI
	_follow = target.global_position
	_apply(0.0)


func basis_flat() -> Basis:
	return Basis(Vector3.UP, yaw)


func _unhandled_input(e: InputEvent) -> void:
	if not active:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := e as InputEventMouseMotion
		yaw -= m.relative.x * sens
		pitch = clampf(pitch - m.relative.y * sens, -1.2, 0.55)
	elif e is InputEventMouseButton and e.pressed:
		var b := e as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist_target = maxf(2.6, dist_target - 0.5)
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist_target = minf(10.0, dist_target + 0.5)


func shake(amount: float, dur: float) -> void:
	if amount >= _shake * maxf(0.0, 1.0 - _shake_t / maxf(_shake_dur, 0.001)):
		_shake = amount
		_shake_t = 0.0
		_shake_dur = dur


func kick_fov(deg: float) -> void:
	fov_kick = maxf(fov_kick, deg)


func _process(delta: float) -> void:
	_tt += delta
	if target == null:
		return
	_apply(delta)


func _apply(delta: float) -> void:
	var tp := target.global_position
	# follow: stiff vertically (no bob), a touch of lag horizontally so charges feel fast
	if delta <= 0.0:
		_follow = tp
	else:
		var k := 1.0 - exp(-delta * 14.0)
		_follow.x = lerpf(_follow.x, tp.x, k)
		_follow.z = lerpf(_follow.z, tp.z, k)
		_follow.y = lerpf(_follow.y, tp.y, 1.0 - exp(-delta * 9.0))
	dist = lerpf(dist, dist_target, 1.0 - exp(-delta * 8.0)) if delta > 0.0 else dist_target
	global_position = _follow + Vector3(0, HEIGHT, 0)
	pivot.rotation = Vector3(pitch, yaw, 0.0)
	arm.position = SHOULDER * clampf(dist / 5.2, 0.5, 1.2)
	arm.spring_length = dist
	# shake: noise, falling off over its duration
	var s := 0.0
	if _shake_dur > 0.0:
		_shake_t += delta
		s = _shake * maxf(0.0, 1.0 - _shake_t / _shake_dur)
		s *= s
	camera.h_offset = _noise.get_noise_2d(_tt * 40.0, 0.0) * s * 0.25
	camera.v_offset = _noise.get_noise_2d(0.0, _tt * 40.0) * s * 0.25
	camera.rotation.z = _noise.get_noise_2d(_tt * 30.0, 50.0) * s * 0.03
	fov_kick = move_toward(fov_kick, 0.0, delta * 30.0)
	camera.fov = lerpf(camera.fov, fov_base + fov_kick, 1.0 - exp(-delta * 10.0)) if delta > 0.0 else fov_base


## Where the crosshair points in the world (first thing hit, or `reach` metres out).
func aim_point(reach := 60.0) -> Vector3:
	var o := camera.global_position
	var d := -camera.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(o, o + d * reach, 1 | 4)
	q.exclude = [target.get_rid()] if target is CollisionObject3D else []
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if hit else o + d * reach
