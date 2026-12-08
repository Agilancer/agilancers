## Every effect the Lancer's skills leave in the world. Built from a handful of shaders (shaders/fx): additive glow
## sprites and ribbons, torn shockwave rings, the fire disc, beams and rune circles; GPU particles for sparks, dust,
## embers and debris; short-lived lights so each blow actually lights the glade.
class_name Fx
extends RefCounted

static var _mats := {}
static var _meshes := {}


static func root() -> Node3D:
	return Game.inst.fx_root


static func _sh(path: String) -> Shader:
	if not _mats.has(path):
		_mats[path] = load(path)
	return _mats[path]


static func glow_mat(col: Color, energy := 3.0, mode := 0, billboard := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _sh("res://shaders/fx/glow.gdshader")
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("billboard", billboard)
	return m


static func _quad(size: Vector2) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	return q


static func _free_after(n: Node, sec: float) -> void:
	n.get_tree().create_timer(sec, false).timeout.connect(func() -> void:
		if is_instance_valid(n):
			n.queue_free())


## spare_hero: the hero sits on his own render layer, so a big blast can light the glade and the foes in it without
## washing him to the same flat colour as everything else.
static func flash(at: Vector3, col: Color, energy := 6.0, rng := 8.0, dur := 0.25, spare_hero := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	if spare_hero:
		l.light_cull_mask = 0xFFFFF & ~Player.HERO_LAYER
	l.light_volumetric_fog_energy = 0.0
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	root().add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, dur).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)
	return l


## A one-shot burst of particles.
static func burst(at: Vector3, amount: int, life: float, mat: Material, mesh: Mesh, setup: Callable) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	setup.call(pm)
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.material_override = mat
	p.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	root().add_child(p)
	p.global_position = at
	p.emitting = true
	_free_after(p, life + 0.5)
	return p


static func _fade_ramp(a0 := 1.0) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, a0))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _ramp(cols: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array()
	g.colors = PackedColorArray()
	for i in cols.size():
		g.add_point(float(i) / maxf(1, cols.size() - 1), cols[i])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t


# ---- small hits ---------------------------------------------------------------------------------------------------

static func sparks(at: Vector3, dir: Vector3, col: Color, n := 20) -> void:
	burst(at, n, 0.45, glow_mat(col, 6.0, 0, true), _quad(Vector2(0.06, 0.06)), func(pm: ParticleProcessMaterial) -> void:
		pm.direction = dir.normalized() if dir.length() > 0.01 else Vector3.UP
		pm.spread = 55.0
		pm.initial_velocity_min = 4.0
		pm.initial_velocity_max = 11.0
		pm.gravity = Vector3(0, -14, 0)
		pm.damping_min = 2.0
		pm.damping_max = 4.0
		pm.scale_min = 0.6
		pm.scale_max = 1.6
		pm.color_ramp = _fade_ramp())


static func impact(at: Vector3, dir: Vector3, crit := false) -> void:
	var col := Color(1.0, 0.85, 0.55) if not crit else Color(1.0, 0.7, 0.3)
	sparks(at, -dir + Vector3(0, 0.4, 0), col, 14 if not crit else 30)
	var s := MeshInstance3D.new()
	s.mesh = _quad(Vector2(0.8, 0.8) * (1.5 if crit else 1.0))
	s.material_override = glow_mat(col, 2.2, 0, true)
	root().add_child(s)
	s.global_position = at
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector3.ONE * 0.2, 0.12)
	tw.tween_callback(s.queue_free)
	flash(at, col, 1.5 if not crit else 3.0, 5.0, 0.15)


static func dust(at: Vector3, r: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = _sh("res://shaders/fx/smoke.gdshader")
	m.set_shader_parameter("color", Color(0.5, 0.45, 0.36, 0.7))
	burst(at + Vector3(0, 0.25, 0), int(10 + r * 8), 1.4, m, _quad(Vector2(1.2, 1.2)), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = r * 0.35
		pm.emission_ring_inner_radius = 0.0
		pm.emission_ring_height = 0.1
		pm.direction = Vector3(0, 0.25, 0)
		pm.spread = 180.0
		pm.flatness = 0.8
		pm.radial_velocity_min = r * 2.0
		pm.radial_velocity_max = r * 3.5
		pm.damping_min = r * 2.0
		pm.damping_max = r * 3.0
		pm.gravity = Vector3(0, 0.4, 0)
		pm.scale_min = 0.8 + r * 0.25
		pm.scale_max = 1.6 + r * 0.45
		pm.scale_curve = _curve([Vector2(0, 0.4), Vector2(1, 1.0)])
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.color_ramp = _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.0)]))


## A torn ring of light growing to radius r; lies flat unless given a facing.
static func ring(at: Vector3, r: float, col: Color, dur := 0.4, facing := Vector3.ZERO, energy := 4.0, fill := 0.25) -> void:
	var mi := MeshInstance3D.new()
	var q := _quad(Vector2(2, 2) * r)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = _sh("res://shaders/fx/ring.gdshader")
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("fill", fill)
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("width", clampf(0.5 / r, 0.04, 0.18))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root().add_child(mi)
	mi.global_position = at
	if facing == Vector3.ZERO:
		mi.rotation = Vector3(-PI / 2, 0, 0)
	else:
		mi.look_at(at + facing, Vector3.UP if absf(facing.y) < 0.9 else Vector3.FORWARD)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("progress", v), 0.05, 1.0, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tw.tween_callback(mi.queue_free)
	flash(at + Vector3(0, 0.6, 0), col, 1.2 + r * 0.12, r * 1.6, dur, r > 3.0)


static func _cam() -> Camera3D:
	return root().get_viewport().get_camera_3d()


## A band of light from a (bright) to b (fading), turned to face the camera; it narrows and fades in `dur`.
static func streak(a: Vector3, b: Vector3, width: float, col: Color, energy: float, dur: float) -> void:
	var mi := MeshInstance3D.new()
	var length := a.distance_to(b)
	if length < 0.05:
		return
	mi.mesh = _quad(Vector2(length, width))
	var m := glow_mat(col, energy, 1)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root().add_child(mi)
	mi.global_position = (a + b) * 0.5
	var x := (b - a).normalized()
	var cam := _cam()
	var to_cam := (cam.global_position - mi.global_position).normalized() if cam else Vector3.UP
	var nrm := to_cam - x * to_cam.dot(x)
	nrm = nrm.normalized() if nrm.length() > 0.01 else x.cross(Vector3.UP).normalized()
	mi.global_basis = Basis(x, nrm.cross(x).normalized(), nrm)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.1, 0.15, 1.0), dur).set_ease(Tween.EASE_IN)
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("fade", v), 1.0, 0.0, dur)
	tw.chain().tween_callback(mi.queue_free)


## The lance's thrust: a streak of light down the line the lance actually drives along, from the fist to past the
## point, a hot white core in it; at the point a burst, a small ring thrown forward and a few sparks.
static func thrust(p: Player, reach: float, col: Color) -> void:
	var f := p.forward()
	var start := p.global_position + Vector3(0, 1.3, 0) + f * 0.5
	var dir := f
	var lance: Node3D = p.body.lance
	if lance and lance.is_inside_tree():
		var grip: Vector3 = lance.global_position
		var ld: Vector3 = (p.body.lance_tip() - grip).normalized()
		dir = (ld * 0.55 + f * 0.45).normalized()
		dir.y = clampf(dir.y, -0.22, 0.3)
		dir = dir.normalized()
		start = grip + dir * 0.35
	var tip := start + dir * reach
	streak(tip, start, 0.8, col, 3.0, 0.18)
	streak(tip - dir * 0.15, start + dir * 0.7, 0.2, Color(1, 0.98, 0.94, col.a), 4.5, 0.12)
	var s := MeshInstance3D.new()
	s.mesh = _quad(Vector2(0.95, 0.95))
	s.material_override = glow_mat(col, 3.2, 0, true)
	root().add_child(s)
	s.global_position = tip
	var t2 := s.create_tween()
	t2.tween_property(s, "scale", Vector3.ONE * 0.1, 0.14)
	t2.tween_callback(s.queue_free)
	ring(tip - dir * 0.25, 0.6, col, 0.15, dir)
	streaks(tip, 7, col.lerp(Color.WHITE, 0.4), 8.0, 0.4, 35.0, 0.22, 0.0, dir)


## A crescent of light in the plane of (x_axis, y_axis) about `center`, swept from angle a0 to a1 (degrees) with its
## leading edge brightest; it flares out a little and fades in `dur`.
static func crescent(center: Vector3, x_axis: Vector3, y_axis: Vector3, r: float, a0: float, a1: float, col: Color, width := 0.4, dur := 0.26, energy := 2.6) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 32
	for i in seg:
		var us := [float(i) / seg, float(i + 1) / seg]
		var o: Array[Vector3] = []
		for u in us:
			var b := deg_to_rad(lerpf(a0, a1, u))
			o.append(x_axis * cos(b) + y_axis * sin(b))
		var pts := [o[0] * r * (1.0 - width), o[0] * r, o[1] * r, o[1] * r * (1.0 - width)]
		var uvs := [Vector2(us[0], 1), Vector2(us[0], 0), Vector2(us[1], 0), Vector2(us[1], 1)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(1, 1, 1, pow(uvs[k].x, 1.4)))
			st.set_uv(uvs[k])
			st.add_vertex(pts[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := glow_mat(col, energy, 2)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root().add_child(mi)
	mi.global_position = center
	mi.scale = Vector3.ONE * 0.9
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.06, dur).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("fade", v), 1.0, 0.0, dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## A sweep of the lance all the way round: a flat ribbon arc turning about the hero.
static func sweep(p: Player, r: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 40
	for i in seg:
		var a0 := PI * 1.6 * i / seg
		var a1 := PI * 1.6 * (i + 1) / seg
		var u0 := float(i) / seg
		var u1 := float(i + 1) / seg
		var pts := [Vector3(sin(a0) * r * 0.35, 0, cos(a0) * r * 0.35), Vector3(sin(a0) * r, 0, cos(a0) * r),
			Vector3(sin(a1) * r, 0, cos(a1) * r), Vector3(sin(a1) * r * 0.35, 0, cos(a1) * r * 0.35)]
		var uvs := [Vector2(u0, 1), Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(1, 1, 1, u0))
			st.set_uv(uvs[k])
			st.add_vertex(pts[k])
	mi.mesh = st.commit()
	mi.material_override = glow_mat(col, 2.5, 2)
	root().add_child(mi)
	mi.global_position = p.global_position + Vector3(0, 1.1, 0)
	mi.rotation.y = p.yaw
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "rotation:y", p.yaw - TAU, 0.32)
	tw.tween_method(func(v: float) -> void: (mi.material_override as ShaderMaterial).set_shader_parameter("fade", v), 1.0, 0.0, 0.34)
	tw.chain().tween_callback(mi.queue_free)


# ---- ground marks ---------------------------------------------------------------------------------------------------

static var _crack_tex: Texture2D
static var _crack_glow: Texture2D
static var _scorch_tex: Texture2D


static func _make_crack_tex() -> Texture2D:
	if _crack_tex:
		return _crack_tex
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var glow := Image.create(n, n, false, Image.FORMAT_RGBA8)
	glow.fill(Color(0, 0, 0, 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# cracks: random walks from the middle that fork as they run out
	var stack := []
	for k in 9:
		stack.append([Vector2(n / 2.0, n / 2.0), TAU * k / 9.0 + rng.randf_range(-0.2, 0.2), 5.0, 0])
	while not stack.is_empty():
		var s: Array = stack.pop_back()
		var p: Vector2 = s[0]
		var a: float = s[1]
		var w: float = s[2]
		var depth: int = s[3]
		var steps := rng.randi_range(18, 34)
		for i in steps:
			a += rng.randf_range(-0.35, 0.35)
			p += Vector2(cos(a), sin(a)) * 2.6
			if p.x < 2 or p.y < 2 or p.x > n - 3 or p.y > n - 3:
				break
			var rad := int(ceil(w))
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					var q := Vector2(dx, dy).length()
					if q <= w:
						var c := img.get_pixel(int(p.x) + dx, int(p.y) + dy)
						var v := clampf(1.0 - q / (w + 0.01), 0.0, 1.0)
						img.set_pixel(int(p.x) + dx, int(p.y) + dy, Color(0.05, 0.035, 0.02, maxf(c.a, 0.6 + v * 0.4)))
						var e := glow.get_pixel(int(p.x) + dx, int(p.y) + dy)
						var gv := maxf(e.r, pow(v, 1.5))
						glow.set_pixel(int(p.x) + dx, int(p.y) + dy, Color(gv, gv, gv, 1))
			w = maxf(0.6, w * 0.965)
			if depth < 3 and rng.randf() < 0.07:
				stack.append([p, a + rng.randf_range(0.5, 1.0) * (1 if rng.randf() < 0.5 else -1), w * 0.8, depth + 1])
	img.generate_mipmaps()
	glow.generate_mipmaps()
	_crack_tex = ImageTexture.create_from_image(img)
	_crack_glow = ImageTexture.create_from_image(glow)
	return _crack_tex


static func _make_scorch_tex() -> Texture2D:
	if _scorch_tex:
		return _scorch_tex
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.05
	for y in n:
		for x in n:
			var d := Vector2(x - n / 2.0, y - n / 2.0).length() / (n / 2.0)
			var v := noise.get_noise_2d(x, y) * 0.35
			var a := clampf((1.0 - d + v) * 1.6, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.04, 0.03, 0.025, a * 0.9))
	img.generate_mipmaps()
	_scorch_tex = ImageTexture.create_from_image(img)
	return _scorch_tex


## Cracks in the earth (a decal), fading after a while; given a colour, they glow with it for a moment first.
static func crack(at: Vector3, dir: Vector3, size: float, round := false, glow := Color(0, 0, 0, 0)) -> void:
	var d := Decal.new()
	d.texture_albedo = _make_crack_tex()
	if glow.a > 0.0:
		d.texture_emission = _crack_glow
		d.modulate = glow
		d.emission_energy = 0.0
		var tg := d.create_tween()
		tg.tween_property(d, "emission_energy", 2.6, 0.06)
		tg.tween_property(d, "emission_energy", 0.0, 1.2).set_ease(Tween.EASE_IN)
	d.size = Vector3(size * 2.0, 1.4, size * (2.0 if round else 1.2) * (1.0 if round else 1.6))
	d.cull_mask = 1
	d.upper_fade = 0.3
	d.lower_fade = 0.3
	root().add_child(d)
	d.global_position = at
	if dir.length() > 0.01:
		d.rotation.y = atan2(dir.x, dir.z) + (randf() * TAU if round else 0.0)
	var tw := d.create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(d, "albedo_mix", 0.0, 2.0)
	tw.tween_callback(d.queue_free)


static func crater(at: Vector3, r: float) -> void:
	var d := Decal.new()
	d.texture_albedo = _make_scorch_tex()
	d.size = Vector3(r * 2.4, 1.6, r * 2.4)
	d.cull_mask = 1
	root().add_child(d)
	d.global_position = at
	var tw := d.create_tween()
	tw.tween_interval(9.0)
	tw.tween_property(d, "albedo_mix", 0.0, 3.0)
	tw.tween_callback(d.queue_free)
	crack(at, Vector3.FORWARD, r, true)


# ---- marks on foes ------------------------------------------------------------------------------------------------

## Little stars of light wheeling round a stunned head.
class StunStars extends Node3D:
	var t := 0.0
	var stars: Array[MeshInstance3D] = []
	func _ready() -> void:
		for i in 3:
			var s := MeshInstance3D.new()
			s.mesh = Fx._quad(Vector2(0.28, 0.28))
			s.material_override = Fx.glow_mat(Color(1.0, 0.9, 0.5), 4.0, 0, true)
			add_child(s)
			stars.append(s)
	func _process(delta: float) -> void:
		t += delta
		for i in stars.size():
			var a := t * 5.0 + TAU * i / stars.size()
			stars[i].position = Vector3(cos(a) * 0.45, sin(t * 7.0 + i) * 0.05, sin(a) * 0.45)


## The guard's ward: a curved wall of faint golden light a pace in front of the raised shield. It follows the hero,
## brightens when a blow lands on it, and fades out when the guard drops.
class GuardWard extends Node3D:
	var p: Player
	var mat: ShaderMaterial
	var a := 0.0
	var hit := 0.0
	var going := false

	func _ready() -> void:
		var mi := MeshInstance3D.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var seg := 28
		var rows := 6
		var r := 1.05
		var span := deg_to_rad(118.0)
		for j in rows:
			for i in seg:
				var pts := []
				for c in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
					var u := float(c[0]) / seg
					var v := float(c[1]) / rows
					var ang := (u - 0.5) * span
					var rr := r * (1.0 + 0.07 * sin(PI * v))       # bellied a little, like the face of a shield wall
					st.set_uv(Vector2(u, v))
					st.set_normal(Vector3(sin(ang), 0, cos(ang)))
					st.add_vertex(Vector3(sin(ang) * rr, v * 1.85 - 0.95, cos(ang) * rr))
		mi.mesh = st.commit()
		mat = ShaderMaterial.new()
		mat.shader = Fx._sh("res://shaders/fx/ward.gdshader")
		mat.set_shader_parameter("alpha", 0.0)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

	func _process(delta: float) -> void:
		if not is_instance_valid(p):
			queue_free()
			return
		a = move_toward(a, 0.0 if going else 1.0, delta * (3.0 if going else 7.0))
		hit = maxf(0.0, hit - delta * 4.5)
		mat.set_shader_parameter("alpha", a)
		mat.set_shader_parameter("hit", hit)
		mat.set_shader_parameter("sta", clampf(p.sta / Player.STA_MAX, 0.0, 1.0))
		var f := p.forward()
		global_position = p.global_position + Vector3(0, 1.0, 0)
		global_basis = Basis.looking_at(-f, Vector3.UP)
		if going and a <= 0.0:
			queue_free()

	func fade() -> void:
		going = true

	func pulse(perfect := false) -> void:
		hit = 1.6 if perfect else 1.0
		if perfect:
			mat.set_shader_parameter("color", Color(1.0, 0.93, 0.72))


static func guard_ward(p: Player) -> Node3D:
	var w := GuardWard.new()
	w.p = p
	root().add_child(w)
	w.global_position = p.global_position + Vector3(0, 1.0, 0)
	return w


## A blow turned on the shield: a burst of light on its face, a ring thrown off it, and on a perfect block a white-gold
## flare and a spray of hot sparks.
static func shield_flash(at: Vector3, dir: Vector3, perfect := false) -> void:
	var col := Color(1.0, 0.94, 0.78) if perfect else Color(1.0, 0.76, 0.4)
	var s := MeshInstance3D.new()
	s.mesh = _quad(Vector2(1.5, 1.5) * (1.3 if perfect else 1.0))
	var m := glow_mat(col, 2.0 if perfect else 1.6, 0, true)
	s.material_override = m
	root().add_child(s)
	s.global_position = at + dir * 0.15
	s.scale = Vector3.ONE * 0.35
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector3.ONE, 0.07).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("fade", v), 1.0, 0.0, 0.2)
	tw.tween_callback(s.queue_free)
	ring(at + dir * 0.2, 1.5 if perfect else 1.0, col, 0.26 if perfect else 0.2, dir)
	flash(at + dir * 0.4, col, 3.5 if perfect else 2.0, 7.0, 0.2)
	if perfect:
		sparks(at + dir * 0.2, dir + Vector3(0, 0.5, 0), Color(1.0, 0.9, 0.6), 36)


## A burned-away body: embers lifting off and turning in the air, a breath of dark smoke.
static func embers_rise(at: Vector3, h: float) -> void:
	var p := burst(at, 46, 1.8, glow_mat(Color(1.0, 0.5, 0.16), 5.0, 0, true), _quad(Vector2(0.07, 0.07)), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(0.3, h * 0.35, 0.3)
		pm.direction = Vector3.UP
		pm.spread = 30.0
		pm.initial_velocity_min = 0.4
		pm.initial_velocity_max = 1.6
		pm.gravity = Vector3(0, 1.1, 0)
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.2
		pm.turbulence_noise_scale = 2.5
		pm.turbulence_influence_min = 0.05
		pm.turbulence_influence_max = 0.15
		pm.scale_min = 0.5
		pm.scale_max = 1.4
		pm.color_ramp = _ramp([Color(1, 1, 1, 0.0), Color(1, 0.95, 0.85, 1.0), Color(1, 0.55, 0.3, 0.6), Color(1, 0.3, 0.1, 0.0)]))
	p.explosiveness = 0.25
	var sm := ShaderMaterial.new()
	sm.shader = _sh("res://shaders/fx/smoke.gdshader")
	sm.set_shader_parameter("color", Color(0.16, 0.13, 0.11, 0.55))
	burst(at, 8, 1.6, sm, _quad(Vector2(0.9, 0.9)), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(0.25, h * 0.25, 0.25)
		pm.direction = Vector3.UP
		pm.spread = 20.0
		pm.initial_velocity_min = 0.5
		pm.initial_velocity_max = 1.0
		pm.gravity = Vector3(0, 0.3, 0)
		pm.scale_min = 0.7
		pm.scale_max = 1.3
		pm.scale_curve = _curve([Vector2(0, 0.5), Vector2(1, 1.0)])
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.color_ramp = _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)]))


static func stun_stars(k: Node3D, h: float) -> Node3D:
	var s := StunStars.new()
	k.add_child(s)
	s.position = Vector3(0, h, 0)
	return s


static func taunt_mark(k: Kobold) -> void:
	var l := Label3D.new()
	l.text = "!"
	l.font_size = 96
	l.outline_size = 18
	l.modulate = Color(1.0, 0.35, 0.25)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.006
	k.add_child(l)
	l.position = Vector3(0, k.height + 0.6, 0)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE * 1.4, 0.1)
	tw.tween_property(l, "scale", Vector3.ONE, 0.15)
	tw.tween_interval(1.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)


static func frost_mark(k: Kobold) -> void:
	ring(k.global_position + Vector3(0, 0.15, 0), 1.4, Color(0.5, 0.85, 1.0), 0.5)
	burst(k.global_position + Vector3(0, 0.8, 0), 18, 1.0, glow_mat(Color(0.6, 0.9, 1.0), 3.0, 0, true), _quad(Vector2(0.1, 0.1)), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.6
		pm.gravity = Vector3(0, 1.0, 0)
		pm.color_ramp = Fx._fade_ramp())


# ---- motion --------------------------------------------------------------------------------------------------------

## Streaks and dust behind a charging hero; freed by the caller.
static func charge_trail(p: Player, col: Color, bright := false) -> Node3D:
	var n := Node3D.new()
	p.add_child(n)
	var g := GPUParticles3D.new()
	g.amount = 60 if bright else 40
	g.lifetime = 0.35
	g.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.5, 0.9, 0.3)
	pm.direction = Vector3(0, 0, -1)
	pm.spread = 8.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.35
	pm.scale_max = 0.7
	pm.particle_flag_align_y = true
	pm.color_ramp = _fade_ramp(0.8)
	g.process_material = pm
	g.draw_pass_1 = streak_mesh()
	g.material_override = glow_mat(col, 3.0 if bright else 1.8, 3, false)
	g.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	n.add_child(g)
	g.position = Vector3(0, 1.0, 0)
	if bright:
		var l := OmniLight3D.new()
		l.light_volumetric_fog_energy = 0.0
		l.light_color = col
		l.light_energy = 3.0
		l.omni_range = 5.0
		n.add_child(l)
		l.position = Vector3(0, 1.2, 0)
	return n


## Onslaught's charge: a wedge of golden light driven ahead of the shield, lines of speed rushing past, dust kicked up
## from the skidding feet, the old golden motes streaming behind. Free it when the charge ends.
static func ram(p: Player, col: Color) -> Node3D:
	var n := charge_trail(p, col)
	var halo := MeshInstance3D.new()
	halo.mesh = _quad(Vector2(2.2, 2.2))
	halo.material_override = glow_mat(col, 0.7, 0, true)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(halo)
	halo.position = Vector3(0, 1.15, 0.9)
	var bow := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 20
	for i in seg:
		var us := [float(i) / seg, float(i + 1) / seg]
		var ring_pts: Array[Vector3] = []
		for u in us:
			var a0 := lerpf(-1.25, 1.25, u)
			ring_pts.append(Vector3(sin(a0) * 1.15, 0.0, cos(a0) * 0.55 - 0.15))
		var hgt := 1.0
		var q := [ring_pts[0] - Vector3(0, hgt, 0), ring_pts[0] + Vector3(0, hgt, 0), ring_pts[1] + Vector3(0, hgt, 0), ring_pts[1] - Vector3(0, hgt, 0)]
		var qu := [Vector2(us[0], 1), Vector2(us[0], 0), Vector2(us[1], 0), Vector2(us[1], 1)]
		for k in [0, 1, 2, 0, 2, 3]:
			var e: float = sin(qu[k].x * PI)
			st.set_color(Color(1, 1, 1, e * e))
			st.set_uv(qu[k])
			st.add_vertex(q[k])
	bow.mesh = st.commit()
	bow.material_override = glow_mat(col.lerp(Color.WHITE, 0.3), 0.9, 2, false)
	bow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(bow)
	bow.position = Vector3(0, 1.05, 1.25)
	# lines of speed: streaks in a ring about the line of the charge, thrown back past him
	var sl := GPUParticles3D.new()
	sl.amount = 36
	sl.lifetime = 0.28
	sl.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 0, 1)
	pm.emission_ring_radius = 1.9
	pm.emission_ring_inner_radius = 1.1
	pm.emission_ring_height = 1.0
	pm.direction = Vector3(0, 0, -1)
	pm.spread = 2.0
	pm.initial_velocity_min = 7.0
	pm.initial_velocity_max = 11.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.9
	pm.scale_max = 1.6
	pm.particle_flag_align_y = true
	pm.color_ramp = _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.0)])
	sl.process_material = pm
	sl.draw_pass_1 = streak_mesh()
	sl.material_override = glow_mat(col.lerp(Color.WHITE, 0.5), 2.2, 3, false)
	sl.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	n.add_child(sl)
	sl.position = Vector3(0, 0.2, 1.6)
	# dust off the feet
	var sm := ShaderMaterial.new()
	sm.shader = _sh("res://shaders/fx/smoke.gdshader")
	sm.set_shader_parameter("color", Color(0.46, 0.4, 0.32, 0.7))
	var dg := GPUParticles3D.new()
	dg.amount = 26
	dg.lifetime = 0.9
	dg.local_coords = false
	var dm := ParticleProcessMaterial.new()
	dm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dm.emission_box_extents = Vector3(0.35, 0.05, 0.2)
	dm.direction = Vector3(0, 0.4, -1)
	dm.spread = 25.0
	dm.initial_velocity_min = 1.0
	dm.initial_velocity_max = 2.5
	dm.damping_min = 2.0
	dm.damping_max = 3.0
	dm.gravity = Vector3(0, 0.3, 0)
	dm.scale_min = 0.5
	dm.scale_max = 1.0
	dm.scale_curve = _curve([Vector2(0, 0.4), Vector2(1, 1.3)])
	dm.angle_min = -180.0
	dm.angle_max = 180.0
	dm.color_ramp = _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0)])
	dg.process_material = dm
	dg.draw_pass_1 = _quad(Vector2(0.9, 0.9))
	dg.material_override = sm
	dg.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	n.add_child(dg)
	dg.position = Vector3(0, -0.9, -0.2)
	return n


static func afterimage(p: Player, col: Color) -> void:
	flash(p.global_position + Vector3(0, 1.2, 0), col, 4.0, 6.0, 0.3)
	burst(p.global_position + Vector3(0, 1.0, 0), 30, 0.5, glow_mat(col, 3.0, 0, true), _quad(Vector2(0.12, 0.12)), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(0.4, 0.9, 0.4)
		pm.gravity = Vector3(0, 0.5, 0)
		pm.initial_velocity_max = 0.5
		pm.color_ramp = Fx._fade_ramp())


# ---- chains ----------------------------------------------------------------------------------------------------------

## A chain of iron links from the hero's shield hand (or another foe) to a foe, following both as they move, for `life`
## seconds: it shoots out, bites, and is hauled in.
class ChainFx extends Node3D:
	var src: Node3D
	var dst: Node3D
	var dst_point := Vector3.ZERO
	var life := 0.8
	var t := 0.0
	var mm: MultiMeshInstance3D
	var col := Color(0.85, 0.85, 0.95)
	var glow: MeshInstance3D
	const LINK := 0.2
	func _ready() -> void:
		mm = MultiMeshInstance3D.new()
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		var torus := TorusMesh.new()
		torus.inner_radius = 0.05
		torus.outer_radius = 0.12
		torus.rings = 10
		torus.ring_segments = 6
		m.mesh = torus
		m.instance_count = 200
		m.visible_instance_count = 0
		mm.multimesh = m
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.32, 0.32, 0.35)
		mat.metallic = 0.95
		mat.roughness = 0.3
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 0.9
		mm.material_override = mat
		add_child(mm)
		glow = MeshInstance3D.new()
		glow.material_override = Fx.glow_mat(col, 1.6, 2)
		add_child(glow)
	func _ends() -> Array:
		var a: Vector3
		if src is Player:
			a = (src as Player).body.shield_center()
		elif is_instance_valid(src):
			a = src.global_position + Vector3(0, 1.0, 0)
		else:
			a = global_position
		var b: Vector3 = dst_point
		if dst != null and is_instance_valid(dst):
			b = dst.global_position + Vector3(0, (dst as Kobold).height * 0.6 if dst is Kobold else 1.0, 0)
		return [a, b]
	func _process(delta: float) -> void:
		t += delta
		if t > life:
			queue_free()
			return
		var e := _ends()
		var a: Vector3 = e[0]
		var b: Vector3 = e[1]
		# out fast (first 25%), then taut; at the end it whips back
		var reach := clampf(t / (life * 0.22), 0.0, 1.0)
		if t > life * 0.85:
			reach = clampf((life - t) / (life * 0.15), 0.0, 1.0)
		var full := a.distance_to(b)
		var length := full * reach
		var dir := (b - a).normalized() if full > 0.01 else Vector3.FORWARD
		var n := clampi(int(length / LINK), 0, 200)
		var m := mm.multimesh
		m.visible_instance_count = n
		var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
		var side := dir.cross(up).normalized()
		var sag := sin(clampf(reach, 0, 1) * PI) * 0.25 * (1.0 - clampf((t - life * 0.22) * 6.0, 0.0, 1.0))
		for i in n:
			var u := float(i) / maxf(1, n)
			var p := a + dir * (i * LINK) + Vector3(0, -sin(u * PI) * sag, 0)
			var basis := Basis(side, dir, side.cross(dir)).orthonormalized()
			if i % 2 == 1:
				basis = basis.rotated(dir, PI / 2)
			m.set_instance_transform(i, Transform3D(basis, p))
		global_position = Vector3.ZERO
		# a faint light along it
		var q := QuadMesh.new()
		q.size = Vector2(maxf(0.01, length), 0.35)
		glow.mesh = q
		glow.global_position = a + dir * length * 0.5
		var cam := get_viewport().get_camera_3d()
		if cam and length > 0.01:
			var to_cam := (cam.global_position - glow.global_position).normalized()
			var nrm := (to_cam - dir * to_cam.dot(dir)).normalized()
			glow.global_basis = Basis(dir, nrm.cross(dir).normalized(), nrm)


static func chain(src: Node3D, dst: Node3D, life := 0.8, col := Color(0.85, 0.85, 0.95)) -> void:
	var c := ChainFx.new()
	c.src = src
	c.dst = dst
	c.life = life
	c.col = col
	root().add_child(c)


static func chain_shot(p: Player, at: Vector3, life := 0.45) -> void:
	var c := ChainFx.new()
	c.src = p
	c.dst = null
	c.dst_point = at
	c.life = life
	root().add_child(c)


# ---- blessed hammers ---------------------------------------------------------------------------------------------

## Hammers that spiral out from the hero to 4 m and wheel round him wherever he goes, striking what they pass.
class Hammers extends Node3D:
	var owner_p: Player
	var skills: Skills
	var n := 3
	var life := 7.0
	var t := 0.0
	var a0 := 0.0
	var heads: Array[Node3D] = []
	var hit_t := {}
	var light: OmniLight3D
	func _ready() -> void:
		a0 = randf() * TAU
		for i in n:
			var h := Fx.hammer_mesh()
			add_child(h)
			heads.append(h)
			Fx.ribbon(h.get_node("Head"), Color(1.0, 0.8, 0.42), 0.4, 16, 1.4)
		light = OmniLight3D.new()
		light.light_volumetric_fog_energy = 0.0
		light.light_color = Color(1.0, 0.85, 0.5)
		light.light_energy = 2.5
		light.omni_range = 7.0
		add_child(light)
	func _process(delta: float) -> void:
		t += delta
		if t > life or owner_p == null or owner_p.dead:
			for h in heads:
				Fx.flash(h.global_position, Color(1.0, 0.85, 0.5), 3.0, 4.0, 0.3)
			skills.hammers_up = false
			queue_free()
			return
		var o := owner_p.global_position
		global_position = o
		var r := minf(4.0, 0.5 + t * 2.6)
		var fade := minf(1.0, (life - t) * 2.0)
		light.position = Vector3(0, 1.2, 0)
		light.light_energy = 2.5 * fade
		for i in heads.size():
			var a := a0 + TAU * i / heads.size() + t * 4.6
			var h := heads[i]
			h.position = Vector3(sin(a) * r, 1.15 + sin(t * 3.0 + i) * 0.12, cos(a) * r)
			# the hammer wheels end over end as it flies its circle
			h.rotation = Vector3(t * 9.0 + i * 2.1, a + PI / 2, 0.25)
			h.scale = Vector3.ONE * fade * 1.5
			for e in Game.inst.enemies:
				if not is_instance_valid(e) or e.dead:
					continue
				var d := Vector2(e.global_position.x - h.global_position.x, e.global_position.z - h.global_position.z).length()
				if d < e.radius + 0.75:
					var key := str(e.get_instance_id()) + "_" + str(i)
					if t - hit_t.get(key, -9.0) > 0.5:
						hit_t[key] = t
						skills.strike([e], 165.0, "flinch", 2.0, o, 1.5, "hit")
						Fx.flash(h.global_position, Color(1.0, 0.85, 0.5), 5.0, 5.0, 0.2)
						Fx.sparks(h.global_position, Vector3.UP, Color(1.0, 0.9, 0.55), 12)


## A ribbon of light drawn behind a moving node: the last few spots it passed, as a band standing upright, fading
## toward its tail.
class Ribbon extends MeshInstance3D:
	var src: Node3D
	var pts: Array[Vector3] = []
	var max_n := 16
	var width := 0.45
	var im := ImmediateMesh.new()
	func _ready() -> void:
		mesh = im
		top_level = true
		global_transform = Transform3D.IDENTITY
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	func _process(_delta: float) -> void:
		if not is_instance_valid(src) or not src.is_inside_tree():
			queue_free()
			return
		pts.push_front(src.global_position)
		if pts.size() > max_n:
			pts.pop_back()
		im.clear_surfaces()
		if pts.size() < 3:
			return
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var sc := src.global_basis.get_scale().x
		for i in pts.size():
			var u := float(i) / (pts.size() - 1)
			var w := width * sc * (1.0 - u * 0.55)
			var c := Color(1, 1, 1, pow(1.0 - u, 1.6))
			im.surface_set_color(c)
			im.surface_set_uv(Vector2(u, 0))
			im.surface_add_vertex(pts[i] + Vector3.UP * w * 0.5)
			im.surface_set_color(c)
			im.surface_set_uv(Vector2(u, 1))
			im.surface_add_vertex(pts[i] - Vector3.UP * w * 0.5)
		im.surface_end()


static func ribbon(src: Node3D, col: Color, width := 0.45, n := 16, energy := 1.8) -> Ribbon:
	var r := Ribbon.new()
	r.src = src
	r.width = width
	r.max_n = n
	r.material_override = glow_mat(col, energy, 2)
	root().add_child(r)
	return r


## A blessed warhammer about 1.2 m long: a gilded double-faced head with a spike crowning it, langets running down
## a dark haft bound in gold and leather, a pommel; a soft halo about the head. "Head" marks the head's centre.
static func hammer_mesh() -> Node3D:
	var n := Node3D.new()
	# a hammer of light: gold fresnel glass, bright at its edges and faint through the body, so where the head's
	# pieces overlap they still add up to gold, never to white; etched bands run round the head
	var spec := func(col: Color, energy: float, core: float, etch := 0.0) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = _sh("res://shaders/fx/spectral.gdshader")
		m.set_shader_parameter("color", col)
		m.set_shader_parameter("energy", energy)
		m.set_shader_parameter("core", core)
		m.set_shader_parameter("shimmer", 0.8)
		m.set_shader_parameter("etch", etch)
		m.set_shader_parameter("near_fade", Vector2(1.6, 4.6))     # they orbit wide: gone well before the lens
		return m
	var gold: ShaderMaterial = spec.call(Color(1.0, 0.74, 0.3), 0.85, 0.16, 0.6)
	var steel: ShaderMaterial = spec.call(Color(1.0, 0.8, 0.45), 0.7, 0.2, 0.8)
	var dark: ShaderMaterial = spec.call(Color(1.0, 0.6, 0.24), 0.55, 0.1)
	var leather: ShaderMaterial = spec.call(Color(1.0, 0.56, 0.22), 0.5, 0.08)
	var head_y := 0.5
	var add := func(mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		mi.position = pos
		mi.rotation = rot
		n.add_child(mi)
		return mi
	var block := BoxMesh.new()
	block.size = Vector3(0.38, 0.17, 0.17)
	add.call(block, steel, Vector3(0, head_y, 0))
	var band := BoxMesh.new()
	band.size = Vector3(0.06, 0.19, 0.19)
	add.call(band, gold, Vector3(0, head_y, 0))
	for sx in [-1.0, 1.0]:
		var face := CylinderMesh.new()
		face.top_radius = 0.105
		face.bottom_radius = 0.12
		face.height = 0.08
		face.radial_segments = 8
		add.call(face, gold, Vector3(sx * 0.21, head_y, 0), Vector3(0, 0, -sx * PI / 2))
		var cap := BoxMesh.new()
		cap.size = Vector3(0.03, 0.2, 0.2)
		add.call(cap, steel, Vector3(sx * 0.255, head_y, 0))
	var spike := CylinderMesh.new()
	spike.top_radius = 0.0
	spike.bottom_radius = 0.05
	spike.height = 0.2
	spike.radial_segments = 6
	add.call(spike, gold, Vector3(0, head_y + 0.18, 0))
	var haft := CylinderMesh.new()
	haft.top_radius = 0.026
	haft.bottom_radius = 0.032
	haft.height = 1.12
	haft.radial_segments = 8
	add.call(haft, dark, Vector3(0, -0.06, 0))
	for sz in [-1.0, 1.0]:
		var langet := BoxMesh.new()
		langet.size = Vector3(0.024, 0.32, 0.012)
		add.call(langet, gold, Vector3(0, head_y - 0.24, sz * 0.03))
	var grip := CylinderMesh.new()
	grip.top_radius = 0.036
	grip.bottom_radius = 0.036
	grip.height = 0.3
	grip.radial_segments = 8
	add.call(grip, leather, Vector3(0, -0.42, 0))
	for y in [-0.27, -0.57, 0.12]:
		var ring := CylinderMesh.new()
		ring.top_radius = 0.04
		ring.bottom_radius = 0.04
		ring.height = 0.03
		ring.radial_segments = 8
		add.call(ring, gold, Vector3(0, y, 0))
	var ps := SphereMesh.new()
	ps.radius = 0.05
	ps.height = 0.1
	add.call(ps, gold, Vector3(0, -0.64, 0))
	var head := Node3D.new()
	head.name = "Head"
	n.add_child(head)
	head.position = Vector3(0, head_y, 0)
	var halo := MeshInstance3D.new()
	halo.mesh = _quad(Vector2(1.1, 1.1))
	halo.material_override = glow_mat(Color(1.0, 0.74, 0.32), 0.3, 0, true)
	head.add_child(halo)
	var g := GPUParticles3D.new()
	g.amount = 24
	g.lifetime = 0.4
	g.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.2
	pm.gravity = Vector3(0, -1.0, 0)
	pm.initial_velocity_max = 0.3
	pm.scale_min = 0.5
	pm.scale_max = 1.1
	pm.color_ramp = _fade_ramp()
	g.process_material = pm
	g.draw_pass_1 = _quad(Vector2(0.08, 0.08))
	g.material_override = glow_mat(Color(1.0, 0.8, 0.42), 1.6, 0, true)
	g.visibility_aabb = AABB(Vector3(-10, -10, -10), Vector3(20, 20, 20))
	head.add_child(g)
	return n


## A spectral lance, about 3 m: a shaft, the flared vamplate, a long point; made of the fresnel light shader.
static func spectral_lance(col: Color) -> Node3D:
	var n := Node3D.new()
	var m := ShaderMaterial.new()
	m.shader = _sh("res://shaders/fx/spectral.gdshader")
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("energy", 1.7)
	m.set_shader_parameter("core", 0.3)
	# [bottom radius, top radius, height, centre]: grip, the vamplate, the long body; +Y is the point
	var parts := [[0.035, 0.04, 0.75, 0.375], [0.2, 0.15, 0.22, 0.86], [0.15, 0.0, 2.45, 2.195], [0.21, 0.21, 0.03, 0.75]]
	for pr in parts:
		var c := CylinderMesh.new()
		c.bottom_radius = pr[0]
		c.top_radius = pr[1]
		c.height = pr[2]
		c.radial_segments = 10
		c.rings = 2
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0, pr[3], 0)
		n.add_child(mi)
	n.set_meta("mat", m)
	return n


static func hammers(skills: Skills, p: Player, n: int, life: float) -> void:
	var h := Hammers.new()
	h.owner_p = p
	h.skills = skills
	h.n = n
	h.life = life
	skills.hammers_up = true
	root().add_child(h)


# ---- fire ------------------------------------------------------------------------------------------------------------

## Holy fire on the ground: the fire disc, a wall of flame tongues round its rim, embers, a flickering light; foes
## inside burn while they stand in it.
class FireField extends Node3D:
	var r := 7.0
	var life := 9.0
	var dps := 170.0
	var src := "consecration"
	var t := 0.0
	var mat: ShaderMaterial
	var light: OmniLight3D
	var flames: GPUParticles3D
	var embers: GPUParticles3D
	var tick := 0.0
	var snd: AudioStreamPlayer3D
	var grand := true
	var haze: ShaderMaterial
	var veil_mat: ShaderMaterial
	var extra: Array[GPUParticles3D] = []
	func _flames(fm: Material, r0: float, r1: float, amount: int, life_s: float, size: Vector2, vel: float) -> GPUParticles3D:
		var g := GPUParticles3D.new()
		g.amount = maxi(8, amount)
		g.lifetime = life_s
		g.local_coords = false
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = r1
		pm.emission_ring_inner_radius = r0
		pm.emission_ring_height = 0.1
		pm.direction = Vector3.UP
		pm.spread = 6.0
		pm.initial_velocity_min = vel * 0.6
		pm.initial_velocity_max = vel * 1.4
		pm.gravity = Vector3(0, 1.2, 0)
		pm.scale_min = 0.45
		pm.scale_max = 1.3
		pm.scale_curve = Fx._curve([Vector2(0, 0.45), Vector2(0.3, 1.0), Vector2(1, 0.35)])
		pm.color_ramp = Fx._ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0)])
		g.process_material = pm
		g.draw_pass_1 = Fx._quad(size)
		g.material_override = fm
		g.visibility_aabb = AABB(Vector3(-r - 2, -2, -r - 2), Vector3(r * 2 + 4, 8, r * 2 + 4))
		add_child(g)
		extra.append(g)
		return g
	func _ready() -> void:
		var disc := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(r * 2.0, r * 2.0)
		disc.mesh = q
		disc.rotation.x = -PI / 2
		disc.position.y = 0.1
		mat = ShaderMaterial.new()
		mat.shader = Fx._sh("res://shaders/fx/fire.gdshader")
		mat.set_shader_parameter("radius", r)
		mat.set_shader_parameter("life", 0.0)
		disc.material_override = mat
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(disc)
		var holy := src == "consecration"
		if holy:
			# holy fire: white-gold at the root, burning to azure at the tips; the ground runes white
			# holy fire: gold, the runes white-gold; azure only where the tongues end
			mat.set_shader_parameter("hot", Color(1.0, 0.8, 0.4))
			mat.set_shader_parameter("deep", Color(0.95, 0.42, 0.1))
			mat.set_shader_parameter("holy", Color(1.0, 0.88, 0.58))
			mat.set_shader_parameter("energy", 0.95)
			mat.set_shader_parameter("inner", 0.4)
		# the same fire again, faint, at the height of the grass tops, so the blades stand in the glow, not over it
		var veil := MeshInstance3D.new()
		veil.mesh = q
		veil.rotation.x = -PI / 2
		veil.position.y = 0.42
		veil_mat = mat.duplicate()
		veil_mat.set_shader_parameter("energy", 0.12 if holy else 0.9)
		veil_mat.set_shader_parameter("inner", 0.0)
		veil.material_override = veil_mat
		veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(veil)
		var fmat := ShaderMaterial.new()
		fmat.shader = Fx._sh("res://shaders/fx/holy_flame.gdshader")
		if not holy:
			fmat.set_shader_parameter("base_col", Color(1.0, 0.5, 0.12))
			fmat.set_shader_parameter("mid_col", Color(1.0, 0.72, 0.3))
			fmat.set_shader_parameter("tip_col", Color(1.0, 0.3, 0.06))
		fmat.set_shader_parameter("energy", 1.3)
		# a ragged wall of tongues round the rim, short and tall, staggered in depth; inside, only the ground burns
		flames = _flames(fmat, r * 0.8, r * 1.0, int(r * (17 if grand else 10)), 0.95, Vector2(0.95, 1.5), 1.0)
		# heat shimmer over it all
		var hz := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = r * 0.92
		cyl.bottom_radius = r * 0.96
		cyl.height = 2.6
		cyl.cap_top = false
		cyl.cap_bottom = false
		cyl.radial_segments = 32
		hz.mesh = cyl
		haze = ShaderMaterial.new()
		haze.shader = Fx._sh("res://shaders/fx/haze.gdshader")
		haze.render_priority = -10
		hz.material_override = haze
		hz.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(hz)
		hz.position.y = 1.3
		embers = GPUParticles3D.new()
		embers.amount = int(r * 14)
		embers.lifetime = 2.2
		embers.local_coords = false
		var em := ParticleProcessMaterial.new()
		em.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		em.emission_ring_axis = Vector3.UP
		em.emission_ring_radius = r
		em.emission_ring_inner_radius = 0.0
		em.emission_ring_height = 0.2
		em.direction = Vector3.UP
		em.spread = 25.0
		em.initial_velocity_min = 1.5
		em.initial_velocity_max = 4.0
		em.gravity = Vector3(0, 0.6, 0)
		em.turbulence_enabled = true
		em.turbulence_noise_strength = 2.0
		em.scale_min = 0.4
		em.scale_max = 1.0
		em.color_ramp = Fx._ramp([Color(1, 0.95, 0.75, 1), Color(1.0, 0.78, 0.35, 1), Color(1.0, 0.5, 0.15, 0)]) if holy else Fx._ramp([Color(1, 0.9, 0.6, 1), Color(1, 0.5, 0.15, 1), Color(1, 0.3, 0.05, 0)])
		embers.process_material = em
		embers.draw_pass_1 = Fx._quad(Vector2(0.07, 0.07))
		embers.material_override = Fx.glow_mat(Color(1, 1, 1), 4.0, 3, true)
		embers.visibility_aabb = flames.visibility_aabb
		add_child(embers)
		light = OmniLight3D.new()
		light.light_volumetric_fog_energy = 0.0
		light.light_color = Color(1.0, 0.82, 0.55) if holy else Color(1.0, 0.6, 0.25)
		light.omni_range = r * 2.2
		light.light_energy = 0.0
		light.shadow_enabled = true
		light.position = Vector3(0, 2.2, 0)
		add_child(light)
		snd = AudioStreamPlayer3D.new()
		snd.stream = Sfx.load_stream("res://assets/audio/amb/fire_medium")
		if snd.stream:
			Sfx.set_loop(snd.stream)
			snd.volume_db = 0.0
			snd.unit_size = 10.0
			add_child(snd)
			snd.play()
		# the burst as it catches
		Fx.ring(global_position + Vector3(0, 0.3, 0), r, Color(1.0, 0.88, 0.6) if holy else Color(1.0, 0.6, 0.2), 0.5)
		Fx.burst(global_position + Vector3(0, 0.3, 0), 60, 1.0, Fx.glow_mat(Color(1.0, 0.86, 0.55) if holy else Color(1, 0.7, 0.3), 4.0, 0, true), Fx._quad(Vector2(0.4, 0.4)), func(p: ParticleProcessMaterial) -> void:
			p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
			p.emission_ring_axis = Vector3.UP
			p.emission_ring_radius = 0.5
			p.emission_ring_inner_radius = 0.0
			p.emission_ring_height = 0.1
			p.radial_velocity_min = r * 2.0
			p.radial_velocity_max = r * 3.0
			p.direction = Vector3.UP
			p.initial_velocity_max = 2.0
			p.gravity = Vector3(0, 2, 0)
			p.damping_min = r * 2.0
			p.damping_max = r * 2.5
			p.color_ramp = Fx._fade_ramp())
	func _process(delta: float) -> void:
		t += delta
		var k := clampf(t / 0.4, 0.0, 1.0) * clampf((life - t) / 0.8, 0.0, 1.0)
		mat.set_shader_parameter("life", k)
		veil_mat.set_shader_parameter("life", k)
		light.light_energy = (3.2 + sin(t * 23.0) * 0.5 + sin(t * 9.0) * 0.8) * k
		for g in extra:
			g.emitting = t < life - 0.6
		haze.set_shader_parameter("life", k)
		embers.emitting = t < life - 0.4
		if snd and is_instance_valid(snd):
			snd.volume_db = linear_to_db(maxf(0.001, k))
		tick -= delta
		if tick <= 0.0 and t < life:
			tick = 0.5
			for e in Game.inst.enemies_in(global_position, r):
				e.ignite(dps, 1.6, src)
			var pl := Game.inst.player
			if src == "consecration" and pl and pl.global_position.distance_to(global_position) < r:
				pl.skills.buffs["hallowed"] = pl.now() + 0.7
				pl.skills.set_meta("hallowed_end", pl.now() + (life - t))     # for the buff's countdown
		if t > life + 1.5:
			queue_free()


static func fire_field(at: Vector3, r: float, life: float, dps: float, src := "", grand := false) -> void:
	var f := FireField.new()
	f.r = r
	f.life = life
	f.dps = dps
	f.src = src
	f.grand = grand
	root().add_child(f)
	f.global_position = at


static func explosion(at: Vector3, r: float, col: Color) -> void:
	# the instant: one white-gold flare, gone in a tenth of a second
	var s := MeshInstance3D.new()
	s.mesh = _quad(Vector2(r, r) * 0.85)
	var sm0 := glow_mat(Color(1.0, 0.86, 0.58), 1.1, 0, true)
	s.material_override = sm0
	root().add_child(s)
	s.global_position = at + Vector3(0, 0.9, 0)
	s.scale = Vector3.ONE * 0.4
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector3.ONE, 0.05)
	tw.tween_method(func(v: float) -> void: sm0.set_shader_parameter("fade", v), 1.0, 0.0, 0.12)
	tw.tween_callback(s.queue_free)
	flash(at + Vector3(0, 1.0, 0), col, minf(3.4, 1.6 + r * 0.35), r * 3.0, 0.45, true)
	ring(at + Vector3(0, 0.25, 0), r * 1.1, col, 0.32, Vector3.ZERO, 2.6, 0.1)
	# the fireball: few, big, cooling quickly from yellow through orange to a dull red
	burst(at + Vector3(0, 0.7, 0), 12, 0.6, glow_mat(Color(1, 1, 1), 0.75, 0, true), _quad(Vector2(1.3, 1.3)), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = r * 0.2
		pm.direction = Vector3.UP
		pm.spread = 180.0
		pm.initial_velocity_min = r * 0.6
		pm.initial_velocity_max = r * 1.5
		pm.damping_min = r * 2.0
		pm.damping_max = r * 3.0
		pm.gravity = Vector3(0, 3.0, 0)
		pm.scale_min = r * 0.28
		pm.scale_max = r * 0.5
		pm.scale_curve = Fx._curve([Vector2(0, 0.35), Vector2(0.35, 1.0), Vector2(1, 0.7)])
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.color_ramp = Fx._ramp([Color(1, 0.86, 0.55, 1), Color(1, 0.5, 0.14, 0.9), Color(0.6, 0.14, 0.03, 0.45), Color(0.1, 0.02, 0.0, 0.0)]))
	# black smoke rolling up after it
	var sm := ShaderMaterial.new()
	sm.shader = _sh("res://shaders/fx/smoke.gdshader")
	sm.set_shader_parameter("color", Color(0.085, 0.075, 0.07, 0.9))
	burst(at + Vector3(0, 1.0, 0), 16, 3.0, sm, _quad(Vector2(1.6, 1.6)), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = r * 0.35
		pm.direction = Vector3.UP
		pm.spread = 45.0
		pm.initial_velocity_min = 1.2
		pm.initial_velocity_max = 3.2
		pm.damping_min = 1.0
		pm.damping_max = 2.0
		pm.gravity = Vector3(0, 0.9, 0)
		pm.scale_min = r * 0.45
		pm.scale_max = r * 0.85
		pm.scale_curve = Fx._curve([Vector2(0, 0.4), Vector2(1, 1.2)])
		pm.angle_min = -180
		pm.angle_max = 180
		pm.color_ramp = Fx._ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)]))
	# shrapnel and burning bits
	streaks(at + Vector3(0, 0.6, 0), 26, Color(1.0, 0.7, 0.35), r * 3.5, 0.55, 85.0, 0.5, -10.0)
	burst(at + Vector3(0, 0.4, 0), 20, 1.3, glow_mat(Color(1.0, 0.55, 0.2), 4.0, 0, true), _quad(Vector2(0.1, 0.1)), func(pm: ParticleProcessMaterial) -> void:
		pm.direction = Vector3.UP
		pm.spread = 70.0
		pm.initial_velocity_min = r * 1.5
		pm.initial_velocity_max = r * 3.0
		pm.gravity = Vector3(0, -18, 0)
		pm.color_ramp = Fx._fade_ramp())
	debris(at + Vector3(0, 0.3, 0), 8, r * 2.2, 0.08, 0.2)
	dust(at, r * 0.8)
	var d := Decal.new()
	d.texture_albedo = _make_scorch_tex()
	d.size = Vector3(r * 1.6, 1.6, r * 1.6)
	d.cull_mask = 1
	root().add_child(d)
	d.global_position = at
	d.rotation.y = randf() * TAU
	var t2 := d.create_tween()
	t2.tween_interval(9.0)
	t2.tween_property(d, "albedo_mix", 0.0, 3.0)
	t2.tween_callback(d.queue_free)
	crack(at, Vector3(randf() - 0.5, 0, randf() - 0.5), r * 0.7, true, Color(1.0, 0.45, 0.15))


## The comet's fall: fire streaming off the hero, smoke behind it, sparks shed; a hot orange light going with him.
static func meteor_trail(p: Player, col: Color) -> Node3D:
	var n := Node3D.new()
	p.add_child(n)
	n.position = Vector3(0, 1.0, 0)
	var fire := GPUParticles3D.new()
	fire.amount = 40
	fire.lifetime = 0.45
	fire.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.45
	pm.direction = Vector3.UP
	pm.spread = 30.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.5
	pm.gravity = Vector3(0, 1.5, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	pm.scale_curve = _curve([Vector2(0, 1.0), Vector2(1, 0.3)])
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.color_ramp = _ramp([Color(1, 0.72, 0.38, 0.8), Color(1, 0.38, 0.1, 0.6), Color(0.35, 0.06, 0.02, 0.0)])
	fire.process_material = pm
	fire.draw_pass_1 = _quad(Vector2(0.9, 0.9))
	fire.material_override = glow_mat(Color(1, 1, 1), 0.5, 0, true)
	fire.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	n.add_child(fire)
	var smoke := GPUParticles3D.new()
	smoke.amount = 26
	smoke.lifetime = 1.3
	smoke.local_coords = false
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	spm.emission_sphere_radius = 0.4
	spm.gravity = Vector3(0, 0.6, 0)
	spm.scale_min = 0.8
	spm.scale_max = 1.4
	spm.scale_curve = _curve([Vector2(0, 0.5), Vector2(1, 1.4)])
	spm.angle_min = -180.0
	spm.angle_max = 180.0
	spm.color_ramp = _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])
	smoke.process_material = spm
	smoke.draw_pass_1 = _quad(Vector2(1.3, 1.3))
	var sm := ShaderMaterial.new()
	sm.shader = _sh("res://shaders/fx/smoke.gdshader")
	sm.set_shader_parameter("color", Color(0.12, 0.1, 0.09, 0.8))
	smoke.material_override = sm
	smoke.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	n.add_child(smoke)
	var sp := GPUParticles3D.new()
	sp.amount = 30
	sp.lifetime = 0.5
	sp.local_coords = false
	var xpm := ParticleProcessMaterial.new()
	xpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	xpm.emission_sphere_radius = 0.5
	xpm.direction = Vector3.UP
	xpm.spread = 60.0
	xpm.initial_velocity_min = 2.0
	xpm.initial_velocity_max = 5.0
	xpm.gravity = Vector3(0, -8, 0)
	xpm.scale_min = 0.25
	xpm.scale_max = 0.5
	xpm.particle_flag_align_y = true
	xpm.color_ramp = _fade_ramp()
	sp.process_material = xpm
	sp.draw_pass_1 = streak_mesh()
	sp.material_override = glow_mat(Color(1.0, 0.72, 0.35), 4.0, 3, false)
	sp.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	n.add_child(sp)
	var l := OmniLight3D.new()
	l.light_volumetric_fog_energy = 0.0
	l.light_color = col
	l.light_energy = 2.2
	l.omni_range = 6.0
	n.add_child(l)
	return n


# ---- bombs and mines ------------------------------------------------------------------------------------------------

static func spiked_ball(r := 0.28) -> Node3D:
	var n := Node3D.new()
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.16, 0.15, 0.15)
	iron.metallic = 0.85
	iron.roughness = 0.45
	# a mine or bomb right in front of the lens dithers away, as a kobold does, and never fills the corner of the view
	iron.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_OBJECT_DITHER
	iron.distance_fade_min_distance = 0.8
	iron.distance_fade_max_distance = 3.2
	var core := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	core.mesh = s
	core.material_override = iron
	n.add_child(core)
	var spike := CylinderMesh.new()
	spike.top_radius = 0.0
	spike.bottom_radius = r * 0.32
	spike.height = r * 0.9
	spike.radial_segments = 6
	var golden := (sqrt(5.0) - 1.0) * PI
	for i in 14:
		var y := 1.0 - (i + 0.5) / 14.0 * 2.0
		var rr := sqrt(1.0 - y * y)
		var a := golden * i
		var d := Vector3(cos(a) * rr, y, sin(a) * rr)
		var m := MeshInstance3D.new()
		m.mesh = spike
		m.material_override = iron
		var up := d
		var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
		m.basis = Basis(side, up, side.cross(up))
		m.position = d * (r + r * 0.35)
		n.add_child(m)
	# the fuse's glow, a red heart in the iron
	var g := MeshInstance3D.new()
	g.mesh = _quad(Vector2(r * 3.0, r * 3.0))
	g.material_override = glow_mat(Color(1.0, 0.3, 0.1), 2.5, 0, true)
	g.name = "Glow"
	n.add_child(g)
	return n


class Bomb extends RigidBody3D:
	var skills: Skills
	var fuse := 1.3
	var t := 0.0
	var glow: MeshInstance3D
	var light: OmniLight3D
	func _ready() -> void:
		collision_layer = 0
		collision_mask = 1
		mass = 4.0
		physics_material_override = PhysicsMaterial.new()
		physics_material_override.bounce = 0.45
		physics_material_override.friction = 0.8
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 0.5
		cs.shape = sp
		add_child(cs)
		var vis := Fx.spiked_ball(0.38)
		add_child(vis)
		glow = vis.get_node("Glow")
		# the fuse, spitting sparks as it burns down
		var fuse_m := MeshInstance3D.new()
		var fc := CylinderMesh.new()
		fc.top_radius = 0.035
		fc.bottom_radius = 0.05
		fc.height = 0.22
		fuse_m.mesh = fc
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(0.25, 0.2, 0.15)
		fuse_m.material_override = fmat
		vis.add_child(fuse_m)
		fuse_m.position = Vector3(0, 0.46, 0)
		var sp_fx := GPUParticles3D.new()
		sp_fx.amount = 40
		sp_fx.lifetime = 0.4
		sp_fx.local_coords = false
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.UP
		pm.spread = 70.0
		pm.initial_velocity_min = 1.5
		pm.initial_velocity_max = 4.0
		pm.gravity = Vector3(0, -9, 0)
		pm.scale_min = 0.15
		pm.scale_max = 0.35
		pm.particle_flag_align_y = true
		pm.color_ramp = Fx._fade_ramp()
		sp_fx.process_material = pm
		sp_fx.draw_pass_1 = Fx.streak_mesh()
		sp_fx.material_override = Fx.glow_mat(Color(1.0, 0.75, 0.35), 5.0, 3, false)
		sp_fx.visibility_aabb = AABB(Vector3(-10, -10, -10), Vector3(20, 20, 20))
		vis.add_child(sp_fx)
		sp_fx.position = Vector3(0, 0.58, 0)
		light = OmniLight3D.new()
		light.light_volumetric_fog_energy = 0.0
		light.light_color = Color(1.0, 0.35, 0.1)
		light.omni_range = 3.0
		add_child(light)
		contact_monitor = true
		max_contacts_reported = 2
		body_entered.connect(func(_b: Node) -> void: Sfx.play_at("land", global_position, -14.0, 1.6))
	func _physics_process(delta: float) -> void:
		t += delta
		var blink := 0.5 + 0.5 * sin(t * (10.0 + t * 25.0))
		light.light_energy = 1.0 + blink * 3.0
		glow.scale = Vector3.ONE * (0.6 + blink * 0.8)
		if t >= fuse:
			skills.detonate(global_position, 3.4, 470.0, "knock")
			queue_free()


static func bomb(skills: Skills, from: Vector3, dir: Vector3, dist: float) -> void:
	var b := Bomb.new()
	b.skills = skills
	b.fuse = 1.1 + randf() * 0.35
	root().add_child(b)
	b.global_position = from
	# a lob that lands about `dist` away
	var t := 0.75
	var v := dir.normalized() * (dist / t)
	v.y = 0.5 * 24.0 * t * 0.75
	b.gravity_scale = 24.0 / 9.8
	b.linear_velocity = v
	b.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))


class Mine extends Node3D:
	var skills: Skills
	var t := 0.0
	var armed := false
	var light: OmniLight3D
	var glow: MeshInstance3D
	var target := Vector3.ZERO
	var from := Vector3.ZERO
	var life := 30.0
	func _ready() -> void:
		var vis := Fx.spiked_ball(0.22)
		add_child(vis)
		glow = vis.get_node("Glow")
		light = OmniLight3D.new()
		light.light_volumetric_fog_energy = 0.0
		light.light_color = Color(1.0, 0.25, 0.1)
		light.omni_range = 2.5
		add_child(light)
	func _process(delta: float) -> void:
		t += delta
		if t < 0.45:
			var u := t / 0.45
			global_position = from.lerp(target, u) + Vector3(0, sin(u * PI) * 1.6, 0)
			rotation = Vector3(t * 9.0, t * 7.0, 0)
			return
		if not armed:
			armed = true
			global_position = target + Vector3(0, 0.15, 0)
			rotation = Vector3.ZERO
			Fx.dust(target, 0.4)
			Sfx.play_at("land", target, -14.0, 1.8)
		var blink := 0.5 + 0.5 * sin(t * 6.0)
		light.light_energy = 0.4 + blink * 1.6
		glow.scale = Vector3.ONE * (0.4 + blink * 0.6)
		if t > 0.9:
			for e in Game.inst.enemies_in(global_position, 1.3):
				_boom()
				return
		if t > life:
			_boom()
	func _boom() -> void:
		skills.detonate(global_position, 3.0, 520.0, "launch")
		queue_free()


static func mine(skills: Skills, from: Vector3, at: Vector3) -> void:
	var m := Mine.new()
	m.skills = skills
	m.from = from
	m.target = Vector3(at.x, Game.inst.world.height_at(at.x, at.z), at.z)
	root().add_child(m)
	m.global_position = from


# ---- lightning ------------------------------------------------------------------------------------------------------

## A bolt between two points: a jagged ribbon facing the camera that re-forks a few times, with a light.
class Bolt extends MeshInstance3D:
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	var col := Color(0.45, 0.6, 1.0)
	var life := 0.28
	var t := 0.0
	var regen := 0.0
	var width := 0.35
	var mat: ShaderMaterial
	func _ready() -> void:
		mat = ShaderMaterial.new()
		mat.shader = Fx._sh("res://shaders/fx/beam.gdshader")
		mat.set_shader_parameter("color", col)
		mat.set_shader_parameter("energy", 3.2)
		material_override = mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_build()
	func _build() -> void:
		var cam := get_viewport().get_camera_3d()
		var eye := cam.global_position if cam else a + Vector3(0, 5, 5)
		var pts: Array[Vector3] = []
		var n := maxi(8, int(a.distance_to(b) / 0.35))     # a kink every 35 cm, however long the bolt
		var dir := (b - a)
		var side := dir.cross(Vector3.UP).normalized()
		if side.length() < 0.1:
			side = Vector3.RIGHT
		var up := side.cross(dir).normalized()
		# two octaves of kinks: big turns every 1.2 m or so, small jags every 35 cm between them
		var L0 := a.distance_to(b)
		var nb := maxi(2, int(L0 / 1.2))
		var big: Array[Vector3] = []
		for i in nb + 1:
			var off := (side * randf_range(-1, 1) + up * randf_range(-1, 1)) * minf(0.4, L0 * 0.08)
			big.append(Vector3.ZERO if i == 0 or i == nb else off)
		for i in n + 1:
			var u := float(i) / n
			var bu := u * nb
			var bi := mini(int(bu), nb - 1)
			var major := big[bi].lerp(big[bi + 1], bu - bi) * sin(u * PI) * 1.4
			var minor := (side * randf_range(-1, 1) + up * randf_range(-1, 1)) * minf(0.1, L0 * 0.03)
			pts.append(a + dir * u + (major + minor) * (0.0 if i == 0 or i == n else 1.0))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# the main stroke tapers from its root to its end; one or two forks split off it, thinner and shorter
		_strip(st, pts, eye, width, 0.32)
		var L := a.distance_to(b)
		if L > 2.5:
			for f in (2 if L > 6.0 else 1):
				var k0 := randi_range(n / 4, (3 * n) / 4)
				var from := pts[k0]
				var fd := (dir.normalized() + (side * randf_range(-1, 1) + up * randf_range(-0.6, 0.6)) * 0.9).normalized()
				var fl := L * randf_range(0.18, 0.32)
				var fp: Array[Vector3] = [from]
				var m := 4
				for i in m:
					var u := float(i + 1) / m
					fp.append(from + fd * fl * u + (side * randf_range(-1, 1) + up * randf_range(-1, 1)) * fl * 0.12 * (1.0 - u * 0.5))
				var wk := width * lerpf(1.0, 0.32, float(k0) / n) * 0.6
				_strip(st, fp, eye, wk, 0.15)
		mesh = st.commit()
	func _strip(st: SurfaceTool, pts: Array[Vector3], eye: Vector3, w0: float, taper: float) -> void:
		var n := pts.size() - 1
		for i in n:
			var p0 := pts[i] - global_position
			var p1 := pts[i + 1] - global_position
			var d := (p1 - p0).normalized()
			var to_eye := (eye - pts[i]).normalized()
			var nrm := d.cross(to_eye)
			if nrm.length() < 0.05:
				continue
			nrm = nrm.normalized()
			var u0 := float(i) / n
			var u1 := float(i + 1) / n
			var wa := nrm * w0 * lerpf(1.0, taper, u0)
			var wb := nrm * w0 * lerpf(1.0, taper, u1)
			var quad := [[p0 - wa, Vector2(u0, 0)], [p0 + wa, Vector2(u0, 1)], [p1 + wb, Vector2(u1, 1)], [p1 - wb, Vector2(u1, 0)]]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(1, 1, 1, 1))
				st.set_uv(quad[k][1])
				st.add_vertex(quad[k][0])
	func _process(delta: float) -> void:
		t += delta
		regen -= delta
		if regen <= 0.0:
			regen = 0.06
			_build()
		mat.set_shader_parameter("fade", clampf(1.0 - t / life, 0.0, 1.0) * (0.6 + randf() * 0.4))
		if t > life:
			queue_free()


static func lightning(a: Vector3, b: Vector3, col := Color(0.45, 0.6, 1.0), life := 0.3) -> void:
	var bolt := Bolt.new()
	bolt.a = a
	bolt.b = b
	bolt.col = col
	bolt.life = life
	root().add_child(bolt)
	bolt.global_position = Vector3.ZERO
	flash(b, col, 3.0, 7.0, 0.25)
	sparks(b, Vector3.UP, col, 14)


## Lightning running out along the ground from `at` in a direction, as a string of short bolts that reach further
## each frame.
static func ground_bolt(at: Vector3, dir: Vector3, reach: float) -> void:
	var steps := 6
	var prev := at + Vector3(0, 0.15, 0)
	for i in steps:
		var u := float(i + 1) / steps
		var p := at + dir * reach * u + dir.cross(Vector3.UP) * randf_range(-0.8, 0.8)
		p.y = Game.inst.world.height_at(p.x, p.z) + 0.15
		var a := prev
		Game.inst.get_tree().create_timer(i * 0.03, false).timeout.connect(func() -> void:
			var bolt := Bolt.new()
			bolt.a = a
			bolt.b = p
			bolt.width = 0.22
			bolt.life = 0.35
			root().add_child(bolt)
			bolt.global_position = Vector3.ZERO)
		prev = p
	flash(at + dir * reach * 0.6 + Vector3(0, 0.5, 0), Color(0.6, 0.75, 1.0), 3.0, 6.0, 0.3)


# ---- earth ----------------------------------------------------------------------------------------------------------

# ---- stone: shards, chunks, debris ---------------------------------------------------------------------------------

static var _stone: StandardMaterial3D
static var _shards: Array[Mesh] = []
static var _chunks: Array[Mesh] = []
static var _streak_m: Mesh


static func stone_mat() -> StandardMaterial3D:
	if _stone == null:
		_stone = StandardMaterial3D.new()
		_stone.albedo_texture = load("res://assets/tex/stone_c.webp")
		_stone.normal_enabled = true
		_stone.normal_texture = load("res://assets/tex/stone_d.webp")
		_stone.uv1_triplanar = true
		_stone.uv1_scale = Vector3(0.9, 0.9, 0.9)
		_stone.albedo_color = Color(0.95, 0.9, 0.84)
		_stone.roughness = 0.92
	return _stone


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## One jagged spike of rock: an uneven ring at its foot (sunk below the ground), a narrower twisted ring part way
## up, and a crooked point, all flat-faced.
static func _spike(st: SurfaceTool, base: Vector3, r: float, h: float, lean: Vector3, rng: RandomNumberGenerator) -> void:
	var n := rng.randi_range(5, 7)
	var tip := base + Vector3(rng.randf_range(-0.12, 0.12) * r, h, rng.randf_range(-0.12, 0.12) * r) + lean * h
	var tw := rng.randf_range(-0.45, 0.45)
	var mid_h := h * rng.randf_range(0.38, 0.55)
	var r0: Array[Vector3] = []
	var r1: Array[Vector3] = []
	for i in n:
		var a := TAU * (i + rng.randf_range(-0.25, 0.25)) / n
		var rr := r * rng.randf_range(0.7, 1.05)
		r0.append(base + Vector3(cos(a) * rr, -0.3 * h, sin(a) * rr))
		var r_mid := rr * rng.randf_range(0.42, 0.66)
		r1.append(base + Vector3(cos(a + tw) * r_mid, mid_h * rng.randf_range(0.85, 1.15), sin(a + tw) * r_mid) + lean * mid_h)
	for i in n:
		var j := (i + 1) % n
		_tri(st, r0[i], r0[j], r1[i])
		_tri(st, r0[j], r1[j], r1[i])
		_tri(st, r1[i], r1[j], tip)


## A cluster: a big spike and two or three smaller ones leaning out from its foot. Unit size: about 1 high.
static func shard_mesh() -> Mesh:
	if _shards.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = 4021
		for v in 6:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_smooth_group(-1)
			_spike(st, Vector3.ZERO, 0.42, 1.0, Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12)), rng)
			for k in rng.randi_range(2, 3):
				var a := rng.randf() * TAU
				var o := Vector3(cos(a), 0, sin(a))
				_spike(st, o * rng.randf_range(0.32, 0.45), rng.randf_range(0.16, 0.24), rng.randf_range(0.38, 0.62), o * rng.randf_range(0.25, 0.5), rng)
			st.generate_normals()
			_shards.append(st.commit())
	return _shards[randi() % _shards.size()]


## A broken lump of stone about a unit across.
static func chunk_mesh() -> Mesh:
	if _chunks.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = 991
		for v in 3:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_smooth_group(-1)
			var n := 5
			var ring: Array[Vector3] = []
			for i in n:
				var a := TAU * (i + rng.randf_range(-0.2, 0.2)) / n
				var rr := rng.randf_range(0.36, 0.5)
				ring.append(Vector3(cos(a) * rr, rng.randf_range(-0.08, 0.08), sin(a) * rr))
			var top := Vector3(rng.randf_range(-0.1, 0.1), rng.randf_range(0.28, 0.4), rng.randf_range(-0.1, 0.1))
			var bot := Vector3(rng.randf_range(-0.1, 0.1), -rng.randf_range(0.24, 0.34), rng.randf_range(-0.1, 0.1))
			for i in n:
				var j := (i + 1) % n
				_tri(st, ring[i], ring[j], top)
				_tri(st, ring[j], ring[i], bot)
			st.generate_normals()
			_chunks.append(st.commit())
	return _chunks[randi() % _chunks.size()]


## Two crossed quads along +Y, their UV.x running along it: a streak that can be turned to its own velocity.
static func streak_mesh() -> Mesh:
	if _streak_m == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for ax in [Vector3.RIGHT, Vector3.BACK]:
			var w: Vector3 = ax * 0.1
			var pts := [Vector3(0, -0.5, 0) - w, Vector3(0, 0.5, 0) - w, Vector3(0, 0.5, 0) + w, Vector3(0, -0.5, 0) + w]
			var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_uv(uvs[k])
				st.add_vertex(pts[k])
		_streak_m = st.commit()
	return _streak_m


## Stones thrown up and falling back (lit, solid, turned along their flight).
static func debris(at: Vector3, n: int, spd: float, s0: float, s1: float, spread := 55.0) -> void:
	var g := burst(at, n, 1.15, stone_mat(), chunk_mesh(), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.35
		pm.direction = Vector3.UP
		pm.spread = spread
		pm.initial_velocity_min = spd * 0.55
		pm.initial_velocity_max = spd
		pm.gravity = Vector3(0, -22, 0)
		pm.scale_min = s0
		pm.scale_max = s1
		pm.scale_curve = _curve([Vector2(0, 1), Vector2(0.75, 1), Vector2(1, 0)])
		pm.particle_flag_align_y = true)
	g.layers = 2


## Hot streaks flung out (sparks, shrapnel), each drawn along its own flight.
static func streaks(at: Vector3, n: int, col: Color, spd: float, length: float, spread := 80.0, life := 0.5, grav := -12.0, dir := Vector3.UP) -> void:
	burst(at, n, life, glow_mat(col, 4.0, 3, false), streak_mesh(), func(pm: ParticleProcessMaterial) -> void:
		pm.direction = dir
		pm.spread = spread
		pm.initial_velocity_min = spd * 0.5
		pm.initial_velocity_max = spd
		pm.gravity = Vector3(0, grav, 0)
		pm.damping_min = 1.0
		pm.damping_max = 3.0
		pm.scale_min = length * 0.6
		pm.scale_max = length
		pm.particle_flag_align_y = true
		pm.color_ramp = _fade_ramp())


## A column of dust heaving up from a heavy blow.
static func plume(at: Vector3, r: float, col := Color(0.44, 0.39, 0.32, 0.85)) -> void:
	var m := ShaderMaterial.new()
	m.shader = _sh("res://shaders/fx/smoke.gdshader")
	m.set_shader_parameter("color", col)
	burst(at + Vector3(0, 0.4, 0), 10 + int(r * 2.0), 2.0, m, _quad(Vector2(1.5, 1.5)), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = r * 0.25
		pm.direction = Vector3.UP
		pm.spread = 18.0
		pm.initial_velocity_min = 2.0 + r * 0.3
		pm.initial_velocity_max = 3.5 + r * 0.5
		pm.damping_min = 2.0
		pm.damping_max = 3.0
		pm.gravity = Vector3(0, 0.2, 0)
		pm.scale_min = 0.7 + r * 0.15
		pm.scale_max = 1.2 + r * 0.25
		pm.scale_curve = _curve([Vector2(0, 0.35), Vector2(1, 1.3)])
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.color_ramp = _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.0)]))


## A flat flash on the ground where a blow lands.
static func ground_flash(at: Vector3, size: float, col: Color, energy := 2.0, dur := 0.2) -> void:
	var f := MeshInstance3D.new()
	f.mesh = _quad(Vector2(size, size))
	var fm := glow_mat(col, energy, 0)
	f.material_override = fm
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root().add_child(f)
	f.global_position = at + Vector3(0, 0.12, 0)
	f.rotation = Vector3(-PI / 2, 0, 0)
	f.scale = Vector3.ONE * 0.35
	var tw := f.create_tween()
	tw.tween_property(f, "scale", Vector3.ONE, 0.07).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: fm.set_shader_parameter("fade", v), 1.0, 0.0, dur)
	tw.tween_callback(f.queue_free)


## The landing of a heavy blow on the ground: a flash, a fast shockwave and a wall of dust thrown out, a scorched
## crater with cracks glowing for a moment, stones flung up, a column of dust.
static func slam_impact(at: Vector3, r: float, col: Color, dir: Vector3, huge := false) -> void:
	ground_flash(at, r * 1.3, col.lerp(Color.WHITE, 0.35), 2.2 if huge else 1.8, 0.22)
	flash(at + Vector3(0, 1.4, 0), col, 3.2 if huge else 2.4, r * 2.2, 0.3, huge)
	ring(at + Vector3(0, 0.14, 0), r, col, 0.25, Vector3.ZERO, 2.6 if huge else 3.4, 0.12 if huge else 0.25)
	dust(at, r * 0.75)
	plume(at, r)
	debris(at + Vector3(0, 0.25, 0), 20 if huge else 12, 10.0 if huge else 8.0, 0.14, 0.34)
	debris(at + Vector3(0, 0.2, 0), 18, 6.5, 0.05, 0.1, 70.0)
	var d := Decal.new()
	d.texture_albedo = _make_scorch_tex()
	d.size = Vector3(r * 1.25, 1.6, r * 1.25)
	d.cull_mask = 1
	d.modulate = Color(0.55, 0.45, 0.38)
	root().add_child(d)
	d.global_position = at
	var tw := d.create_tween()
	tw.tween_interval(8.0)
	tw.tween_property(d, "albedo_mix", 0.0, 2.5)
	tw.tween_callback(d.queue_free)
	crack(at, dir, r * 0.85, true, col)


# ---- the earth breaking -------------------------------------------------------------------------------------------

static var _fissure: Array[Texture2D] = []


## A long crack (and its glow), drawn as a decal down a 128 x 512 strip: a main split wandering end to end, forks.
static func _make_fissure_tex() -> Array[Texture2D]:
	if not _fissure.is_empty():
		return _fissure
	var w := 128
	var h := 512
	var a_img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var e_img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	a_img.fill(Color(0, 0, 0, 0))
	e_img.fill(Color(0, 0, 0, 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 313
	var stack := [[Vector2(w / 2.0, h - 4.0), -PI / 2.0, 6.0, 0]]
	while not stack.is_empty():
		var s: Array = stack.pop_back()
		var p: Vector2 = s[0]
		var a: float = s[1]
		var wd: float = s[2]
		var depth: int = s[3]
		for i in (240 if depth == 0 else rng.randi_range(14, 40)):
			a += rng.randf_range(-0.3, 0.3)
			if depth == 0:
				a = lerp_angle(a, -PI / 2.0, 0.25)
			p += Vector2(cos(a), sin(a)) * 2.2
			if p.x < 3 or p.y < 3 or p.x > w - 4 or p.y > h - 4:
				break
			var rad := int(ceil(wd))
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					var q := Vector2(dx, dy).length()
					if q <= wd:
						var v := clampf(1.0 - q / (wd + 0.01), 0.0, 1.0)
						var x := int(p.x) + dx
						var y := int(p.y) + dy
						var c := a_img.get_pixel(x, y)
						a_img.set_pixel(x, y, Color(0.05, 0.035, 0.02, maxf(c.a, 0.65 + v * 0.35)))
						var e := e_img.get_pixel(x, y)
						var g := maxf(e.r, pow(v, 1.5))
						e_img.set_pixel(x, y, Color(g, g, g, 1))
			wd = maxf(0.7, wd * (0.996 if depth == 0 else 0.95))
			if depth < 2 and rng.randf() < (0.06 if depth == 0 else 0.04):
				stack.append([p, a + rng.randf_range(0.6, 1.1) * (1 if rng.randf() < 0.5 else -1), wd * 0.6, depth + 1])
	a_img.generate_mipmaps()
	e_img.generate_mipmaps()
	_fissure = [ImageTexture.create_from_image(a_img), ImageTexture.create_from_image(e_img)]
	return _fissure


## A glowing split in the ground from `at` along `dir`, `length` long; it cools over a second and a half.
static func fissure(at: Vector3, dir: Vector3, length: float, col := Color(1.0, 0.45, 0.15), width := 1.6) -> void:
	var tex := _make_fissure_tex()
	var d := Decal.new()
	d.texture_albedo = tex[0]
	d.texture_emission = tex[1]
	d.emission_energy = 0.0
	d.modulate = col
	d.size = Vector3(width, 2.0, length)
	d.cull_mask = 1
	d.upper_fade = 0.3
	d.lower_fade = 0.3
	root().add_child(d)
	d.global_position = at + dir * (length * 0.5)
	d.rotation.y = atan2(dir.x, dir.z) + PI
	var tw := d.create_tween()
	tw.tween_property(d, "emission_energy", 3.2, 0.08)
	tw.tween_property(d, "emission_energy", 0.0, 1.6).set_ease(Tween.EASE_IN)
	tw.tween_interval(4.5)
	tw.tween_property(d, "albedo_mix", 0.0, 1.5)
	tw.tween_callback(d.queue_free)


## A shard of rock bursting from the ground at p, `size` across: it shoots up, stands, and sinks back.
static var _spike_m: StandardMaterial3D

## The bedrock the shards are torn from: the same stone, darker and colder than the weathered ruin.
static func spike_mat() -> StandardMaterial3D:
	if _spike_m == null:
		_spike_m = stone_mat().duplicate()
		_spike_m.albedo_color = Color(0.5, 0.45, 0.4)
		_spike_m.roughness = 0.88
		_spike_m.rim_enabled = true
		_spike_m.rim = 0.35
		_spike_m.rim_tint = 0.2
	return _spike_m


static func rock_spike(p: Vector3, size: float, lean_dir: Vector3, stand := 1.0) -> void:
	var spike := MeshInstance3D.new()
	spike.mesh = shard_mesh()
	spike.material_override = spike_mat()
	spike.layers = 2
	root().add_child(spike)
	var h := size * randf_range(1.6, 2.1)
	var sc := Vector3(size * 1.55, h, size * 1.55)
	var side := lean_dir.cross(Vector3.UP).normalized()
	var rot := Basis(side, randf_range(0.18, 0.42)) * Basis(Vector3.UP, randf() * TAU)
	spike.basis = rot * Basis.from_scale(sc * 0.55)
	spike.global_position = p + Vector3(0, -h * 0.9, 0)
	# it bursts up, overshoots a little and settles: 0.55 -> 1.15 -> 1.0 of its size
	var tw := spike.create_tween()
	tw.set_parallel(true)
	tw.tween_property(spike, "global_position:y", p.y, 0.09).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_method(func(k: float) -> void: spike.basis = rot * Basis.from_scale(sc * k), 0.55, 1.15, 0.08)
	tw.chain().tween_method(func(k: float) -> void: spike.basis = rot * Basis.from_scale(sc * k), 1.15, 1.0, 0.12)
	tw.set_parallel(false)
	tw.tween_interval(stand)
	tw.tween_property(spike, "global_position:y", p.y - h * 1.1, 0.6).set_ease(Tween.EASE_IN)
	tw.tween_callback(spike.queue_free)


## Earthshatter: the ground splits from the hero toward where he aims; a line of rock shards bursts up along it one
## after another (with lesser ones at the flanks of the cone), throwing gravel and dust, the split glowing orange.
static func earth_wave(at: Vector3, dir: Vector3, reach: float, half_deg: float) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	fissure(at - dir * 0.3, dir, reach + 0.8, Color(1.0, 0.42, 0.12), 1.8)
	var n := 10
	var tree := Game.inst.get_tree()
	for i in n:
		var d := 0.9 + reach * float(i) / (n - 1) * 0.92
		var size := lerpf(0.75, 1.45, float(i) / (n - 1))
		var spots := [[d, 0.0, size]]
		if i >= 2 and i % 2 == 0:
			var w := tan(deg_to_rad(half_deg) * 0.62) * d
			spots.append([d - 0.4, -w, size * 0.55])
			spots.append([d - 0.4, w, size * 0.55])
		for s in spots:
			var p: Vector3 = at + dir * float(s[0]) + side * (float(s[1]) + randf_range(-0.25, 0.25))
			p.y = Game.inst.world.height_at(p.x, p.z)
			var sz: float = s[2]
			var is_main: bool = s[1] == 0.0
			tree.create_timer(d / 22.0, false).timeout.connect(func() -> void:
				Fx.rock_spike(p, sz, dir, 0.9)
				Fx.debris(p + Vector3(0, 0.2, 0), 7 if is_main else 4, 7.0, 0.05, 0.13, 40.0)
				if is_main:
					Fx.dust(p, sz * 1.1)
				if is_main and randf() < 0.5:
					Fx.flash(p + Vector3(0, 0.6, 0), Color(1.0, 0.5, 0.2), 1.2, 4.0, 0.2))


# ---- light from above ---------------------------------------------------------------------------------------------

static func rune_circle(at: Vector3, r: float, col: Color, life: float, energy := 2.5) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad(Vector2(r * 2.0, r * 2.0))
	var m := ShaderMaterial.new()
	m.shader = _sh("res://shaders/fx/rune.gdshader")
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("life", 0.0)
	m.set_shader_parameter("energy", energy)
	mi.material_override = m
	mi.rotation.x = -PI / 2
	root().add_child(mi)
	mi.global_position = at + Vector3(0, 0.15, 0)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("life", v), 0.0, 1.0, 0.2)
	tw.tween_interval(maxf(0.0, life - 0.5))
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("life", v), 1.0, 0.0, 0.3)
	tw.tween_callback(mi.queue_free)
	return mi


## A pillar of sunlight slamming down: a beam that narrows to nothing, a blinding flash, a ring and motes rising.
## A shaft of judgement from the sky: a hard core of light 1.2 m across inside a wider sleeve that only lights at its
## edges, so the column has depth instead of reading as a flat bar. It strikes at full force for a tenth of a second,
## settles to 40%, then narrows away; motes drift down it and a ring runs out along the ground.
static func pillar(at: Vector3, r: float, col: Color) -> void:
	var layers := [[0.6, 0.5, 1, 1.5], [1.35, 1.1, 2, 0.75]]     # radius top, bottom, profile, energy
	for ly in layers:
		var mi := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = ly[0]
		c.bottom_radius = ly[1]
		c.height = 40.0
		c.radial_segments = 24
		c.cap_top = false
		c.cap_bottom = false
		mi.mesh = c
		var m := ShaderMaterial.new()
		m.shader = _sh("res://shaders/fx/beam.gdshader")
		m.set_shader_parameter("color", col)
		m.set_shader_parameter("energy", ly[3])
		m.set_shader_parameter("cylinder", ly[2])
		m.set_shader_parameter("scroll", -2.0)
		m.set_shader_parameter("fade", 0.0)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root().add_child(mi)
		mi.global_position = at + Vector3(0, 20.0, 0)
		mi.scale = Vector3(0.3, 1, 0.3)
		var fade := func(v: float) -> void: m.set_shader_parameter("fade", v)
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "scale", Vector3(1.0, 1, 1.0), 0.1).set_ease(Tween.EASE_OUT)
		tw.tween_method(fade, 0.0, 1.0, 0.1)
		tw.chain().tween_method(fade, 1.0, 0.4, 0.25).set_ease(Tween.EASE_OUT)
		tw.chain().tween_interval(0.2)
		tw.chain().tween_property(mi, "scale", Vector3(0.05, 1, 0.05), 0.45).set_ease(Tween.EASE_IN)
		tw.tween_method(fade, 0.4, 0.0, 0.45)
		tw.chain().tween_callback(mi.queue_free)
	# motes sinking down the shaft
	burst(at + Vector3(0, 7.0, 0), 40, 1.3, glow_mat(col.lerp(Color.WHITE, 0.3), 1.8, 0, true), _quad(Vector2(0.09, 0.09)), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = 0.9
		pm.emission_ring_inner_radius = 0.0
		pm.emission_ring_height = 6.0
		pm.direction = Vector3.DOWN
		pm.spread = 8.0
		pm.initial_velocity_min = 3.0
		pm.initial_velocity_max = 6.0
		pm.gravity = Vector3(0, -2, 0)
		pm.color_ramp = Fx._fade_ramp())
	flash(at + Vector3(0, 3, 0), col, 2.0, r * 3.0, 0.6, true)
	ring(at + Vector3(0, 0.2, 0), r * 0.75, col, 0.5, Vector3.ZERO, 2.2, 0.1)
	dust(at, r)
	crack(at, Vector3.FORWARD, r, true, col)
	burst(at + Vector3(0, 0.5, 0), 60, 1.6, glow_mat(col, 2.5, 0, true), _quad(Vector2(0.15, 0.15)), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = r
		pm.emission_ring_inner_radius = 0.0
		pm.emission_ring_height = 0.1
		pm.direction = Vector3.UP
		pm.spread = 10.0
		pm.initial_velocity_min = 3.0
		pm.initial_velocity_max = 9.0
		pm.gravity = Vector3(0, -1, 0)
		pm.color_ramp = Fx._fade_ramp())


## A spectral lance falling from the sky to stand in the earth, then fading.
static func falling_lance(at: Vector3, col: Color, on_hit: Callable) -> void:
	var l := spectral_lance(col)
	var m: ShaderMaterial = l.get_meta("mat")
	root().add_child(l)
	var ta := randf() * TAU
	var tilt := Vector3(cos(ta), 0, sin(ta)) * randf_range(0.15, 0.27)     # each leans 8-15 degrees
	var top := at + Vector3(0, 16, 0) - tilt * 16.0
	var down := (at - top).normalized()
	# the point (local +Y end, 3.25 m out) drives a hand's breadth into the ground
	var end := at - down * 3.0
	var b := Basis(Quaternion(Vector3.UP, down))
	l.global_basis = b
	l.global_position = top
	var tw := l.create_tween()
	tw.tween_property(l, "global_position", end, 0.2).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		on_hit.call()
		Fx.streak(at + Vector3(0, 0.3, 0), top.lerp(at, 0.55), 0.5, col, 2.2, 0.22)
		Fx.flash(at + Vector3(0, 0.8, 0), col, 3.0, 5.0, 0.25)
		Fx.ring(at + Vector3(0, 0.15, 0), 1.6, col, 0.28)
		Fx.streaks(at + Vector3(0, 0.2, 0), 10, col.lerp(Color.WHITE, 0.5), 7.0, 0.35, 60.0, 0.35, -14.0)
		Fx.crack(at, -down, 1.2, true, col)
		Fx.debris(at + Vector3(0, 0.15, 0), 5, 5.0, 0.05, 0.1, 45.0))
	tw.tween_interval(0.7)
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("fade", v), 1.0, 0.0, 0.45)
	tw.tween_callback(l.queue_free)


## Valor Nova: a thin gold shockwave running out along the grass and a tight halo at the hero's chest; motes thrown
## out flat. Kept under the glow threshold: it should gild the glade, not bleach it.
static func nova(at: Vector3, r: float, col: Color) -> void:
	ring(at + Vector3(0, 0.25, 0), r, col, 0.45, Vector3.ZERO, 1.5, 0.06)
	ring(at + Vector3(0, 1.1, 0), r * 0.4, col.lerp(Color.WHITE, 0.25), 0.3, Vector3.ZERO, 1.8, 0.0)
	flash(at + Vector3(0, 1.5, 0), col, 2.2, r * 2.0, 0.5, true)
	burst(at + Vector3(0, 1.0, 0), 60, 1.0, glow_mat(col, 2.2, 0, true), _quad(Vector2(0.14, 0.14)), func(pm: ParticleProcessMaterial) -> void:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.6
		pm.direction = Vector3.UP
		pm.spread = 180.0
		pm.flatness = 0.6
		pm.initial_velocity_min = r * 1.5
		pm.initial_velocity_max = r * 2.5
		pm.damping_min = r * 1.5
		pm.damping_max = r * 2.0
		pm.color_ramp = Fx._fade_ramp())
	dust(at, r * 0.6)


## A glow round the hero for a buff: rising motes and a light, for `dur` seconds.
static func aura(p: Player, col: Color, dur: float) -> void:
	var n := Node3D.new()
	p.add_child(n)
	var g := GPUParticles3D.new()
	g.amount = 70
	g.lifetime = 1.2
	g.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 0.7
	pm.emission_ring_inner_radius = 0.4
	pm.emission_ring_height = 1.6
	pm.direction = Vector3.UP
	pm.spread = 10.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.5
	pm.gravity = Vector3.ZERO
	pm.color_ramp = _ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	g.process_material = pm
	g.draw_pass_1 = _quad(Vector2(0.08, 0.22))
	g.material_override = glow_mat(col, 3.0, 0, true)
	n.add_child(g)
	g.position = Vector3(0, 0.9, 0)
	var l := OmniLight3D.new()
	l.light_volumetric_fog_energy = 0.0
	l.light_color = col
	l.light_energy = 1.5
	l.omni_range = 4.0
	n.add_child(l)
	l.position = Vector3(0, 1.4, 0)
	var tw := n.create_tween()
	tw.tween_interval(maxf(0.0, dur - 0.5))
	tw.tween_property(l, "light_energy", 0.0, 0.5)
	tw.tween_callback(n.queue_free)
