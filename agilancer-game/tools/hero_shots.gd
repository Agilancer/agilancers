## Windowed: the hero alone on a lit stage, posed in clips and photographed from set sides, saved as one contact sheet.
## godot --path . --script res://tools/hero_shots.gd -- --clips=l_idle@0.5,l_guard@0.5 --views=front,back,side
##     [--armor=1] [--out=<dir>] [--name=hero] [--cell=480]
extends SceneTree

var args := {}

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()

func _run() -> void:
	DisplayServer.window_set_size(Vector2i(900, 900))
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.32, 0.48, 0.72)
	ps.sky_horizon_color = Color(0.72, 0.76, 0.74)
	ps.ground_bottom_color = Color(0.16, 0.2, 0.12)
	ps.ground_horizon_color = Color(0.5, 0.55, 0.45)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.ssao_enabled = true
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 35, 0)
	sun.light_energy = 1.6
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.26, 0.32, 0.18)
	gm.roughness = 1.0
	ground.material_override = gm
	root.add_child(ground)
	var HB = load("res://scripts/hero_body.gd")
	var hero: Node3D = HB.new()
	root.add_child(hero)
	hero.setup(int(args.get("armor", "1")), args.get("lance", ""), args.get("shield", ""))
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.make_current()
	var out: String = args.get("out", "user://review/hero")
	DirAccess.make_dir_recursive_absolute(out)
	# the hero faces +Z: front looks back at him from +Z, back is the chase view from behind and above his right
	var views := {
		"front": [Vector3(1.4, 1.5, 4.6), Vector3(0, 1.0, 0)],
		"back": [Vector3(0.9, 2.3, -4.2), Vector3(0, 1.1, 1.5)],
		"side": [Vector3(4.8, 1.3, 0.6), Vector3(0, 1.0, 0.6)],
		"left": [Vector3(-4.8, 1.3, 0.6), Vector3(0, 1.0, 0.6)],
		"wide": [Vector3(2.5, 2.0, 7.5), Vector3(0, 1.2, 1.0)],
	}
	var cell := int(args.get("cell", "420"))
	var clips: PackedStringArray = args.get("clips", "l_idle@0.5").split(",")
	var vs: PackedStringArray = args.get("views", "front,back,side").split(",")
	var sheet := Image.create(cell * vs.size(), cell * clips.size(), false, Image.FORMAT_RGB8)
	for k in 30:
		await RenderingServer.frame_post_draw
	for ci in clips.size():
		var parts := clips[ci].split("@")
		hero.pose_at(parts[0], float(parts[1]) if parts.size() > 1 else 0.5)
		for vi in vs.size():
			var v: Array = views.get(vs[vi], views["front"])
			cam.position = v[0]
			cam.look_at(v[1])
			for k in 4:
				await RenderingServer.frame_post_draw
			var img := get_root().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(cell, cell, Image.INTERPOLATE_BILINEAR)
			sheet.blit_rect(img, Rect2i(0, 0, cell, cell), Vector2i(vi * cell, ci * cell))
	var path: String = out + "/%s.png" % args.get("name", "hero")
	sheet.save_png(path)
	print("saved ", path)
	quit()
