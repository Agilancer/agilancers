## Windowed: stands the hero in a full fight and measures what a frame costs: the frame itself, the scripts, the
## physics, the renderer's own time on the processor and on the graphics card, draw calls and triangles. Then
## switches parts of the picture off one at a time to show what each costs.
## godot --rendering-method gl_compatibility --path . --script res://tools/perf_probe.gd -- --lite [--touch] [--foes=8]
extends SceneTree

var args := {}
var G: Node


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func measure(label: String, sec := 3.0) -> void:
	await wait(0.6)
	var vp := get_root().get_viewport_rid()
	var n := 0
	var t0 := Time.get_ticks_usec()
	var proc := 0.0
	var phys := 0.0
	var rc := 0.0
	var rg := 0.0
	var calls := 0.0
	var prims := 0.0
	while Time.get_ticks_usec() - t0 < sec * 1e6:
		await process_frame
		n += 1
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		rc += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		rg += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var dt := (Time.get_ticks_usec() - t0) / 1e3 / n
	print("%-34s frame %6.2f ms | script %5.2f | physics %5.2f | render cpu %5.2f gpu %5.2f | calls %5d | tris %7dk" % [
		label, dt, proc * 1e3 / n, phys * 1e3 / n, rc / n, rg / n, int(calls / n), int(prims / n / 1000.0)])


func _run() -> void:
	DisplayServer.window_set_size(Vector2i(int(args.get("w", "1600")), int(args.get("h", "720"))))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	load("res://scripts/hud.gd").no_tips = true
	load("res://scripts/hud.gd").no_capture = true
	load("res://scripts/game.gd").no_govern = true
	G = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	get_root().add_child(G)
	while G.mode != 1:
		await process_frame
	await wait(1.0)
	G.hud._on_begin()
	await wait(3.0)
	G._phase = "hold"
	var p = G.player
	RenderingServer.viewport_set_measure_render_time(get_root().get_viewport_rid(), true)
	print("renderer ", RenderingServer.get_current_rendering_method(), "  lite ", G.lite, "  3D scale ", get_root().scaling_3d_scale, "  window ", DisplayServer.window_get_size())
	await measure("empty glade")
	var p0 = G.player
	var w = G.world
	var hide_kind := func(prefix: String, on: bool) -> void:
		for c in w.get_children():
			if String(c.name).begins_with(prefix):
				c.visible = on
	if not args.has("quick"):
		w.sun.shadow_enabled = false
		await measure("  no sun shadows")
		w.sun.shadow_enabled = true
		hide_kind.call("Grass_", false)
		await measure("  no grass")
		hide_kind.call("Grass_", true)
		w.env.glow_enabled = not w.env.glow_enabled
		await measure("  glow switched")
		w.env.glow_enabled = not w.env.glow_enabled
		for c in w.get_children():
			if c is MultiMeshInstance3D and not String(c.name).begins_with("Grass_"):
				c.visible = false
		await measure("  no trees, bushes or stones")
		for c in w.get_children():
			if c is MultiMeshInstance3D:
				c.visible = true
		hide_kind.call("Terrain", false)
		await measure("  no ground")
		hide_kind.call("Terrain", true)
		if G.hud.pad:
			G.hud.pad.visible = false
			await measure("  no touch buttons")
			G.hud.pad.visible = true
		print("pad visible ", G.hud.pad.visible if G.hud.pad else null, "  touch ", load("res://scripts/touch.gd").active)
		for c in G.hud.get_children():
			c.process_mode = Node.PROCESS_MODE_DISABLED
		await measure("  interface drawn but not redrawn")
		for c in G.hud.get_children():
			c.process_mode = Node.PROCESS_MODE_INHERIT
		G.hud.visible = false
		await measure("  no interface at all")
		G.hud.visible = true
		p0.body.visible = false
		await measure("  no hero")
		p0.body.visible = true
		get_root().scaling_3d_scale = 0.5
		await measure("  3D at half size")
		get_root().scaling_3d_scale = 0.75
	var foes := int(args.get("foes", "8"))
	var f: Vector3 = p.forward()
	var side := f.cross(Vector3.UP)
	for i in foes:
		var k = load("res://scripts/kobold.gd").new()
		k.setup(i % 2, i == 0, 5)
		G.add_child(k)
		var at: Vector3 = p.global_position + f * (5.0 + (i % 3) * 1.5) + side * ((i - (foes - 1) * 0.5) * 1.6)
		k.global_position = Vector3(at.x, G.world.height_at(at.x, at.z) + 0.1, at.z)
		G.enemies.append(k)
	var keep := func() -> void: p.hp = p.hp_max
	process_frame.connect(keep)
	await measure("%d kobolds fighting" % foes, 5.0)
	quit()
