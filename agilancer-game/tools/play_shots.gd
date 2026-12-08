## Windowed: runs the real game, photographs the title, then plays a scripted fight and photographs the skills.
## godot --path . --script res://tools/play_shots.gd -- --out=<dir> --name=p [--only=a,b]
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
	img.save_png(out + "/%s_%s.png" % [args.get("name", "p"), n])
	print("shot ", n)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func frames(n: int) -> void:
	for k in n:
		await process_frame


func topup() -> void:
	var p = G.player
	p.hp = p.hp_max
	p.mp = p.mp_max
	p.skills.reset_cooldowns()


func spawn(n: int, dist: float, chief := false) -> void:
	var p = G.player
	var f: Vector3 = p.forward()
	var side := f.cross(Vector3.UP)
	for i in n:
		var K = load("res://scripts/kobold.gd")
		var k = K.new()
		k.setup(i % 2 if not (chief and i == 0) else 2, chief and i == 0)
		G.add_child(k)
		var at: Vector3 = p.global_position + f * (dist + randf_range(-1.0, 1.5)) + side * ((i - (n - 1) * 0.5) * 1.9)
		k.global_position = Vector3(at.x, G.world.height_at(at.x, at.z) + 0.1, at.z)
		k.look_at_flat(p.global_position)
		G.enemies.append(k)


func use(id: String, chained := false) -> void:
	topup()
	G.player.skills.request(id, chained)


func _run() -> void:
	DisplayServer.window_set_size(Vector2i(int(args.get("w", "1600")), int(args.get("h", "900"))))
	out = args.get("out", "user://review/play")
	DirAccess.make_dir_recursive_absolute(out)
	var H = load("res://scripts/hud.gd")
	H.no_capture = true
	H.no_tips = true
	var scene: PackedScene = load("res://scenes/game.tscn")
	G = scene.instantiate()
	get_root().add_child(G)
	await frames(10)
	await shot("loading")
	while G.mode != 1:
		await process_frame
	await wait(4.0)
	await shot("title")
	if args.has("title_only"):
		quit()
		return
	G.hud._on_begin()
	await wait(3.0)
	G._phase = "hold"
	G.player.skills.unlock_all()
	await shot("start")
	spawn(5, 7.0, true)
	await wait(1.4)
	await shot("kobolds")
	var only: Array = args.get("only", "").split(",", false)
	var seq := [
		["combo", 0.25, 3], ["shield_barrage", 0.47, 1], ["spring_attack", 0.8, 1], ["wallop", 0.6, 1],
		["consecration", 1.2, 1], ["spinning_hammers", 1.4, 1], ["thunder_stomp", 0.5, 1], ["chained_leash", 0.62, 1],
		["onslaught", 0.5, 1], ["leash", 0.22, 1], ["super_leap", 0.07, 1, "land"], ["spiked_bombs", 1.75, 1],
		["lance_tempest", 0.45, 1], ["judgement", 0.82, 1], ["lance_storm", 1.1, 1], ["earthshatter", 1.0, 1],
		["valor_nova", 0.5, 1], ["comet_crash", 1.45, 1], ["caltrop_mines", 1.0, 1], ["charging_lunge", 0.3, 1],
	]
	for s in seq:
		if not only.is_empty() and not only.has(s[0]):
			continue
		# each skill from the same spot at the head of the path, on a fresh pack, nothing left burning from the last
		for e in G.enemies:
			if is_instance_valid(e):
				e.queue_free()
		G.enemies.clear()
		for c in G.fx_root.get_children():
			c.queue_free()
		var p = G.player
		var sp: Vector3 = G.world.START
		p.global_position = Vector3(sp.x, G.world.height_at(sp.x, sp.z) + 0.05, sp.z)
		p.velocity = Vector3.ZERO
		p.face_yaw(PI)
		p.cam.snap()
		topup()
		spawn(4, 6.0, s[0] in ["spinning_hammers", "judgement", "comet_crash"])
		await wait(1.3)
		for k in int(s[2]):
			use(s[0])
			await wait(0.5 if k < int(s[2]) - 1 else 0.0)
		if s.size() > 3 and s[3] == "land":
			# a leap: shoot just after he comes down, however long the skill took to start
			var t0 := Time.get_ticks_msec()
			while G.player.is_on_floor() and Time.get_ticks_msec() - t0 < 1500:
				await process_frame
			while not G.player.is_on_floor() and Time.get_ticks_msec() - t0 < 3500:
				await process_frame
		await wait(s[1])
		await shot(s[0])
		await wait(1.6)
	# the shield
	topup()
	Input.action_press("slot_1")
	await wait(0.6)
	await shot("guard")
	Input.action_release("slot_1")
	await wait(0.5)
	G.hud.set_book(true)
	await wait(0.5)
	await shot("book")
	G.hud.set_book(false)
	quit()
