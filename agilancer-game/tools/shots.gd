## Windowed render harness: contact sheets of hero clips and gear fit.
## godot --path . --script res://tools/shots.gd -- --out=<dir> --clips=idle,run --armor=1 --frames=6 --view=side|front|three
extends SceneTree

var args := {}
var cam: Camera3D
var hero: Node3D

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()

func _run() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.35, 0.4, 0.45)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.62, 0.66)
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.32, 0.28)
	ground.material_override = gm
	root.add_child(ground)
	# grid lines every metre
	for i in range(-5, 6):
		for axis in 2:
			var b := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(10, 0.005, 0.01) if axis == 0 else Vector3(0.01, 0.005, 10)
			b.mesh = bm
			b.position = Vector3(0, 0.003, i) if axis == 0 else Vector3(i, 0.003, 0)
			root.add_child(b)
	var HB = load("res://scripts/hero_body.gd")
	hero = HB.new()
	root.add_child(hero)
	hero.setup(int(args.get("armor", "1")), args.get("lance", ""), args.get("shield", ""))
	if args.has("stowed"):
		hero.set_stowed(true)
	if args.has("axes"):
		hero.debug_axes()
	cam = Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	var out: String = args.get("out", "user://review/shots")
	DirAccess.make_dir_recursive_absolute(out)
	var clips: PackedStringArray = args.get("clips", "idle").split(",")
	var frames := int(args.get("frames", "6"))
	var views: PackedStringArray = args.get("view", "three").split(",")
	for v in views:
		_place_cam(v)
		var tiles: Array[Image] = []
		for c in clips:
			for f in frames:
				var t := 0.0
				if hero.has_anim(c):
					t = hero.anim_length(c) * float(f) / float(max(1, frames - 1)) * 0.999
				hero.pose_at(c, t)
				for k in 3:
					await RenderingServer.frame_post_draw
				var img := get_root().get_texture().get_image()
				img.resize(int(args.get("tw", "426")), int(args.get("th", "240")))
				tiles.append(img)
		_sheet(tiles, frames, out + "/%s_%s.png" % [args.get("name", "sheet"), v])
	quit()

func _place_cam(v: String) -> void:
	var h: float = hero.height
	var target := Vector3(0, h * 0.55, 0)
	var dir := Vector3(1, 0.15, 1).normalized()
	match v:
		"side": dir = Vector3(1, 0.1, 0)
		"front": dir = Vector3(0, 0.1, 1)
		"back": dir = Vector3(0, 0.2, -1)
		"left": dir = Vector3(-1, 0.1, 0)
		"three": dir = Vector3(0.8, 0.25, 1).normalized()
		"top": dir = Vector3(0.01, 1, 0.3).normalized()
	var dist := float(args.get("dist", "6.5"))
	cam.position = target + dir.normalized() * dist
	cam.look_at(target)

func _sheet(tiles: Array[Image], cols: int, path: String) -> void:
	if tiles.is_empty():
		return
	var w := tiles[0].get_width()
	var h := tiles[0].get_height()
	var rows := int(ceil(tiles.size() / float(cols)))
	var sheet := Image.create(w * cols, h * rows, false, Image.FORMAT_RGBA8)
	for i in tiles.size():
		tiles[i].convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(tiles[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	sheet.save_png(path)
	print("saved ", path)
