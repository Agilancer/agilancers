## Windowed: the playable hero (armour, lance, shield, the real animation tree, the cloth drape) on a gridded stage,
## run through each movement state; frames across one cycle from several sides go onto one contact sheet per state,
## and the feet are measured for slide. For reviewing animation, armour clearance and how the cloth hangs.
## godot --path . --script res://tools/anim_review.gd -- --out=<dir> [--armor=1] [--states=idle,walk] [--cell=300]
extends SceneTree

var args := {}
var hero
var cam: Camera3D
var report := PackedStringArray()

# name: [speed m/s, armed, guard, guard dir, held clip (played through the action layer as the game does), clip rate,
#        seconds sampled (0 = one cycle of the state's own clip), frames]
const STATES := {
	"idle": [0.0, 1.0, 0.0, Vector2.ZERO, "", 1.0, 6.0, 6],
	"walk": [1.2, 1.0, 0.0, Vector2.ZERO, "", 1.0, 1.0, 6],
	"run": [5.6, 1.0, 0.0, Vector2.ZERO, "", 1.0, 0.667, 6],
	"guard": [0.0, 1.0, 1.0, Vector2.ZERO, "", 1.0, 2.33, 4],
	"guard_fwd": [1.0, 1.0, 1.0, Vector2(0, 1), "", 1.0, 0.667, 6],
	"guard_back": [1.0, 1.0, 1.0, Vector2(0, -1), "", 1.0, 0.667, 6],
	"guard_left": [1.0, 1.0, 1.0, Vector2(-1, 0), "", 1.0, 0.667, 6],
	"guard_right": [1.0, 1.0, 1.0, Vector2(1, 0), "", 1.0, 0.667, 6],
	"charge": [9.0, 1.0, 0.0, Vector2.ZERO, "hold:l_charge", 1.25, 0.48, 6],
	"stowed_idle": [0.0, 0.0, 0.0, Vector2.ZERO, "", 1.0, 4.0, 6],
	"stowed_walk": [1.2, 0.0, 0.0, Vector2.ZERO, "", 1.0, 1.0, 6],
	"stowed_run": [5.6, 0.0, 0.0, Vector2.ZERO, "", 1.0, 0.667, 6],
	"thrust1": [0.0, 1.0, 0.0, Vector2.ZERO, "l_thrust_1", 1.25, 0.69, 6],
	"thrust2": [0.0, 1.0, 0.0, Vector2.ZERO, "l_thrust_2", 1.25, 0.61, 6],
	"thrust3": [0.0, 1.0, 0.0, Vector2.ZERO, "l_thrust_3", 1.25, 0.9, 6],
	"shield_bash": [0.0, 1.0, 0.0, Vector2.ZERO, "l_shield_bash", 1.4, 0.74, 6],
	"block_hit": [0.0, 1.0, 1.0, Vector2.ZERO, "l_block_hit", 1.0, 0.53, 4],
	"leap_slam": [0.0, 1.0, 0.0, Vector2.ZERO, "l_leap_slam", 1.1, 1.97, 6],
	"spring": [0.0, 1.0, 0.0, Vector2.ZERO, "l_spring", 1.2, 1.14, 6],
	"wallop": [0.0, 1.0, 0.0, Vector2.ZERO, "l_wallop", 1.1, 1.36, 6],
	"lunge": [0.0, 1.0, 0.0, Vector2.ZERO, "l_lunge", 1.2, 1.14, 6],
	"backstep": [0.0, 1.0, 0.0, Vector2.ZERO, "l_backstep", 1.6, 0.768, 6],
	"shout": [0.0, 1.0, 0.0, Vector2.ZERO, "l_shout", 1.0, 1.099, 6],
	"throw": [0.0, 1.0, 0.0, Vector2.ZERO, "l_throw", 1.3, 0.696, 6],
	"chains": [0.0, 1.0, 0.0, Vector2.ZERO, "l_chains", 1.0, 1.164, 6],
	"place": [0.0, 1.0, 0.0, Vector2.ZERO, "l_place", 1.2, 0.862, 6],
	"cast": [0.0, 1.0, 0.0, Vector2.ZERO, "l_cast", 1.0, 1.164, 6],
	"plant": [0.0, 1.0, 0.0, Vector2.ZERO, "l_plant", 1.15, 1.153, 6],
	"stomp": [0.0, 1.0, 0.0, Vector2.ZERO, "l_stomp", 1.2, 0.997, 6],
	"earth": [0.0, 1.0, 0.0, Vector2.ZERO, "l_earth", 1.15, 1.181, 6],
	"nova": [0.0, 1.0, 0.0, Vector2.ZERO, "l_nova", 1.2, 1.024, 6],
	"spin": [0.0, 1.0, 0.0, Vector2.ZERO, "l_spin", 1.3, 1.244, 6],
	"hit": [0.0, 1.0, 0.0, Vector2.ZERO, "l_hit", 1.3, 0.473, 6],
	"death": [0.0, 1.0, 0.0, Vector2.ZERO, "l_death", 1.0, 1.617, 6],
}

# the hero faces +Z, so his left is +X. front: three-quarter from his front right (the lance side); side: square from
# his right; shield: square from his left; back: three-quarter from behind (the tabard and the back skirt); chase: the
# game's camera, behind and above the right shoulder
const VIEWS := {
	"front": [Vector3(-1.9, 1.45, 4.3), Vector3(0, 1.0, 0)],
	"side": [Vector3(-4.7, 1.1, 0.0), Vector3(0, 0.95, 0)],
	"shield": [Vector3(4.7, 1.1, 0.0), Vector3(0, 0.95, 0)],
	"back": [Vector3(2.2, 1.3, -4.2), Vector3(0, 0.9, 0)],
	"chase": [Vector3(-1.1, 2.4, -4.6), Vector3(-0.2, 1.2, 1.2)],
}

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()

func _stage(root: Node3D) -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.36, 0.5, 0.72)
	ps.sky_horizon_color = Color(0.74, 0.77, 0.76)
	ps.ground_bottom_color = Color(0.2, 0.2, 0.2)
	ps.ground_horizon_color = Color(0.55, 0.56, 0.54)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.1
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.ssao_enabled = true
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 28, 0)
	sun.light_energy = 1.7
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, 200, 0)
	fill.light_energy = 0.55
	fill.light_color = Color(0.75, 0.82, 1.0)
	root.add_child(fill)
	# a floor ruled every 25 cm (a line every metre heavier): feet that slide show against it
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	img.fill(Color(0.46, 0.46, 0.44))
	for i in 256:
		for k in [0, 64, 128, 192]:
			var c := Color(0.2, 0.2, 0.2) if k == 0 else Color(0.33, 0.33, 0.32)
			img.set_pixel(k, i, c)
			img.set_pixel(i, k, c)
	img.generate_mipmaps()
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = ImageTexture.create_from_image(img)
	gm.uv1_scale = Vector3(30, 30, 1)
	gm.roughness = 1.0
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	ground.material_override = gm
	root.add_child(ground)

func _run() -> void:
	var cell := int(args.get("cell", "300"))
	DisplayServer.window_set_size(Vector2i(cell * 3, cell * 3))
	var root := Node3D.new()
	get_root().add_child(root)
	_stage(root)
	hero = load("res://scripts/hero_body.gd").new()
	root.add_child(hero)
	hero.setup(int(args.get("armor", "1")), args.get("lance", ""), args.get("shield", ""))
	hero.build_tree()
	hero.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# the cloth is stepped by hand too, right after the animation, with the same clock
	var sk: Skeleton3D = hero.skel
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	cam = Camera3D.new()
	cam.fov = 34
	root.add_child(cam)
	cam.make_current()
	var out: String = args.get("out", "user://review/anim")
	DirAccess.make_dir_recursive_absolute(out)
	var names: Array = STATES.keys()
	if args.has("states"):
		names = Array(args["states"].split(","))
	var vs: PackedStringArray = args.get("views", "front,side,shield,back,chase").split(",")
	for k in 20:
		await RenderingServer.frame_post_draw
	for nm in names:
		if not STATES.has(nm):
			continue
		var s: Array = STATES[nm]
		await _state(nm, s, vs, cell, out)
	var f := FileAccess.open(out + "/report.txt", FileAccess.WRITE)
	f.store_string("\n".join(report))
	f.close()
	print("\n".join(report))
	quit()

func _step(dt: float) -> void:
	hero.tree.advance(dt)
	(hero.skel as Skeleton3D).advance(dt)

func _travel(s: Array) -> Vector3:
	var gdir: Vector2 = s[3]
	if s[2] > 0.5 and gdir.length() > 0.1:
		return Vector3(-gdir.x, 0, gdir.y).normalized()
	return Vector3(0, 0, 1)

func _drive(s: Array) -> void:
	hero.set_stowed(s[1] < 0.5)
	hero.drive(s[0], s[1], s[2], s[3], -1.0)
	# the stage holds him still: tell the cloth how fast he would be moving through the air
	if hero.drape:
		hero.drape.extra_velocity = _travel(s) * float(s[0])

## the parts of the foot that bear on the floor: the heel (under the ankle) and the ball (under the toe joint); y is
## how far each is above its height when the foot stands flat
func _foot_parts(side: String) -> Array:
	var sk: Skeleton3D = hero.skel
	var b := sk.find_bone(side + "Foot")
	var t := sk.find_bone(side + "Toes")
	var p := sk.global_transform * sk.get_bone_global_pose(b).origin
	var heel := Vector3(p.x, p.y - 0.154, p.z)
	if t < 0:
		return [heel, heel]
	var q := sk.global_transform * sk.get_bone_global_pose(t).origin
	return [heel, Vector3(q.x, q.y - 0.061, q.z)]

## whichever of them is lower
func _foot(side: String) -> Vector3:
	var h: Array = _foot_parts(side)
	return h[0] if (h[0] as Vector3).y < (h[1] as Vector3).y else h[1]

func _state(nm: String, s: Array, vs: PackedStringArray, cell: int, out: String) -> void:
	var dt := 1.0 / 60.0
	hero.stop_act(0.0)
	_drive(s)
	# settle the blends and let the cloth come to rest
	for k in 60:
		_step(dt)
	var clip: String = s[4]
	var held := clip.begins_with("hold:")
	if clip != "":
		if held:
			hero.hold(clip.trim_prefix("hold:"), s[5], 0.0, -1.0, 0.0)
		else:
			hero.act(clip, s[5], 0.0, -1.0, 0.0, 0.15)
		_step(0.0)
		if held:
			for k in 30:
				_step(dt)
	var dur: float = s[6]
	var n: int = s[7]
	var sheet := Image.create(cell * n, cell * vs.size(), false, Image.FORMAT_RGB8)
	# foot slide: during each frame where a foot is near the ground, its speed along the travel should equal the
	# body's (the body moves at `speed`, the clip plays in place, so a planted foot moves back at -speed)
	var speed: float = s[0]
	var travel := _travel(s)
	var slip := {"Left": [], "Right": []}
	var last := {"Left": _foot_parts("Left"), "Right": _foot_parts("Right")}
	var miny := {"Left": 9.0, "Right": 9.0}
	var steps := int(round(dur / dt))
	var samples := []
	var shot_at := []
	for k in n:
		shot_at.append(int(round(float(k) * steps / n)))
	for i in steps:
		if i in shot_at:
			for vi in vs.size():
				var v: Array = VIEWS.get(vs[vi], VIEWS["front"])
				cam.position = v[0]
				cam.look_at(v[1])
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var img := get_root().get_texture().get_image()
				img.convert(Image.FORMAT_RGB8)
				img.resize(cell, cell, Image.INTERPOLATE_BILINEAR)
				sheet.blit_rect(img, Rect2i(0, 0, cell, cell), Vector2i(shot_at.find(i) * cell, vi * cell))
		_step(dt)
		for side in ["Left", "Right"]:
			# the part on the floor is the one that should be pinned: of the heel and the ball, the one that is low
			# and moving with the ground (the other may be rolling up off it)
			var parts: Array = _foot_parts(side)
			var prev: Array = last[side]
			last[side] = parts
			var y := minf((parts[0] as Vector3).y, (parts[1] as Vector3).y)
			miny[side] = minf(miny[side], y)
			var best := INF
			for j in 2:
				var pj: Vector3 = parts[j]
				if pj.y > y + 0.02:
					continue
				var vj: Vector3 = (pj - (prev[j] as Vector3)) / dt
				var sl := vj.dot(travel) + speed
				if absf(sl) < absf(best):
					best = sl
			samples.append([side, y, best])
	sheet.save_png(out + "/%s.png" % nm)
	# planted-foot slip. A contact is a run of samples with the bearing part of the sole (heel or toe cap) within 1.2 cm
	# of the floor; its first and last two samples are the landing and the lift-off (the foot arriving or leaving at the
	# body's speed) and are left out. Reported: the median speed of the sole over the ground through the contacts
	# (cm/s), and the furthest the sole slides over the ground in any one contact (cm): a planted foot slides under 3 cm.
	var line := "%-12s" % nm
	if (clip == "" or held) and speed > 0.1:
		for side in ["Left", "Right"]:
			var vals := PackedFloat32Array()
			var slide := 0.0
			var contacts := 0
			var run: Array = []
			var mine: Array = []
			for smp in samples:
				if smp[0] == side:
					mine.append(smp)
			mine.append([side, 9.0, 0.0])
			for smp in mine:
				if smp[1] < 0.012:
					run.append(smp[2])
				else:
					if run.size() > 4:
						contacts += 1
						var acc := 0.0
						for k in range(2, run.size() - 2):
							vals.append(absf(run[k]))
							acc += float(run[k]) * dt
						slide = maxf(slide, absf(acc))
					run = []
			vals.sort()
			var med := vals[vals.size() / 2] if vals.size() > 0 else 0.0
			line += "  %s foot: %d contacts, slip median %.0f cm/s, worst slide in one contact %.1f cm" % [side, contacts, 100.0 * med, 100.0 * slide]
	report.append(line)
	print("saved ", nm)
