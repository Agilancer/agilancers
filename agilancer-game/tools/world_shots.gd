## Windowed: builds the world, stands the hero at the start, photographs set views.
## godot --path . --script res://tools/world_shots.gd -- --out=<dir> --name=w --views=hero,glade,ruins,forest,sky
extends SceneTree

var args := {}

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()

func _run() -> void:
	DisplayServer.window_set_size(Vector2i(int(args.get("w", "1600")), int(args.get("h", "900"))))
	var W = load("res://scripts/world.gd")
	var world: Node3D = W.new()
	get_root().add_child(world)
	await world.build()
	var HB = load("res://scripts/hero_body.gd")
	var hero: Node3D = HB.new()
	world.add_child(hero)
	hero.setup(int(args.get("armor", "1")))
	var sp: Vector3 = world.START
	hero.position = Vector3(sp.x, world.height_at(sp.x, sp.z), sp.z)
	hero.rotation.y = PI   # face north (-Z)
	hero.pose_at(args.get("clip", "idle"), 0.5)
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 600
	world.add_child(cam)
	cam.make_current()
	world.follow(hero.position)
	var out: String = args.get("out", "user://review/world")
	DirAccess.make_dir_recursive_absolute(out)
	var hp: Vector3 = hero.position
	var views := {
		"hero": [hp + Vector3(1.2, 2.4, 4.8), hp + Vector3(0, 1.4, -4)],
		"glade": [Vector3(6, 6, 30), Vector3(-2, 2, -20)],
		"ruins": [hp + Vector3(-6, 2.0, -12), Vector3(-2, 4, -31)],
		"forest": [Vector3(30, 3, 22), Vector3(50, 4, 45)],
		"sky": [hp + Vector3(0, 1.7, 2), hp + Vector3(-5, 12, -20)],
		"back": [Vector3(-4, 4, -20), Vector3(0, 1, 20)],
		"top": [Vector3(0, 90, 40), Vector3(0, 0, 0)],
		"gate": [Vector3(3, 3.2, -15), Vector3(-1, 4.5, -31)],
		"court": [Vector3(4, 2.4, -28), Vector3(-6, 5, -37)],
		"castle": [Vector3(22, 12, -14), Vector3(-2, 3, -31)],
		"court2": [Vector3(4.2, 4.0, -35.6), Vector3(-4.5, 3.2, -26.5)],
		"castle2": [Vector3(-21, 8, -13), Vector3(-2, 4, -31)],
	}
	# let SDFGI, fog reprojection and the sky settle
	for k in int(args.get("settle", "90")):
		await RenderingServer.frame_post_draw
	if args.has("clips"):
		cam.position = hp + Vector3(2.6, 1.7, -2.4)
		cam.look_at(hp + Vector3(0, 1.0, 0))
		for c in args["clips"].split(","):
			hero.pose_at(c, float(args.get("t", "0.5")))
			for k in 20:
				await RenderingServer.frame_post_draw
			get_root().get_texture().get_image().save_png(out + "/%s_%s.png" % [args.get("name", "w"), c])
			print("saved ", c)
		quit()
		return
	for v in args.get("views", "hero,glade,ruins,forest").split(","):
		if not views.has(v):
			continue
		cam.position = views[v][0]
		cam.look_at(views[v][1])
		for k in 40:
			await RenderingServer.frame_post_draw
		var img := get_root().get_texture().get_image()
		img.save_png(out + "/%s_%s.png" % [args.get("name", "w"), v])
		print("saved ", v)
	quit()
