## Windowed: a short burst of frames of one skill (or a few), for tuning effects and timing.
## godot --path . --script res://tools/skill_shots.gd -- --skills=super_leap,comet_crash --times=0.3,0.8,1.2 [--out=dir]
## [--name=s] [--foes=4] [--dist=5] [--cam=behind|side|front]
extends SceneTree

var args := {}
var out := ""
var G: Node


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	img.save_png(out + "/%s_%s.png" % [args.get("name", "s"), n])
	print("shot ", n)


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func topup() -> void:
	var p = G.player
	p.hp = p.hp_max
	p.mp = p.mp_max
	p.skills.reset_cooldowns()


func clear() -> void:
	for e in G.enemies:
		if is_instance_valid(e):
			e.queue_free()
	G.enemies.clear()


func spawn(n: int, dist: float, chief := false) -> void:
	var p = G.player
	var f: Vector3 = p.forward()
	var side := f.cross(Vector3.UP)
	for i in n:
		var K = load("res://scripts/kobold.gd")
		var k = K.new()
		k.setup(i % 3, chief and i == 0)
		G.add_child(k)
		var at: Vector3 = p.global_position + f * (dist + (i % 2) * 1.2) + side * ((i - (n - 1) * 0.5) * 1.7)
		k.global_position = Vector3(at.x, G.world.height_at(at.x, at.z) + 0.1, at.z)
		k.look_at_flat(p.global_position)
		k._attack_cd = 99.0
		G.enemies.append(k)


func _run() -> void:
	DisplayServer.window_set_size(Vector2i(int(args.get("w", "1600")), int(args.get("h", "900"))))
	out = args.get("out", "user://review/skill")
	DirAccess.make_dir_recursive_absolute(out)
	var H = load("res://scripts/hud.gd")
	H.no_capture = true
	G = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	get_root().add_child(G)
	while G.mode != 1:
		await process_frame
	G.hud._on_begin()
	await wait(2.0)
	G._phase = "hold"
	G.player.skills.unlock_all()
	clear()
	var times: Array = []
	for t in args.get("times", "0.3,0.7,1.1").split(","):
		times.append(float(t))
	for id in args.get("skills", "combo").split(","):
		# once unwatched, so its shaders are compiled and the timing of the watched run is the game's own
		if not args.has("cold"):
			clear()
			spawn(int(args.get("foes", "4")), float(args.get("dist", "5.0")), args.has("chief"))
			await wait(0.6)
			topup()
			_start(id)
			await wait(times.back() + 2.0)
			Input.action_release("slot_1")
			_reset_player()
		clear()
		await wait(0.3)
		spawn(int(args.get("foes", "4")), float(args.get("dist", "5.0")), args.has("chief"))
		await wait(1.0)
		topup()
		_start(id)
		# count physics ticks: the body moves on them, so a slow frame does not put the shots ahead of the action
		var el := 0.0
		for t in times:
			for k in int(round((t - el) * Engine.physics_ticks_per_second)):
				await physics_frame
			el = t
			await shot("%s_%03d" % [id, int(t * 100)])
		Input.action_release("slot_1")
		await wait(1.5)
		_reset_player()
	quit()


func _reset_player() -> void:
	var p = G.player
	p.global_position = Vector3(0, G.world.height_at(0, 12) + 0.1, 12)
	p.yaw = PI
	p.rotation.y = PI


func _start(id: String) -> void:
	if id == "guard":
		# hold the shield up and let them come at it
		Input.action_press("slot_1")
		for e in G.enemies:
			e._attack_cd = 0.1 + randf() * 0.3
	else:
		G.player.skills.request(id, false)
