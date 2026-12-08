## Windowed: what each part of the interface costs in things drawn.
extends SceneTree
var G: Node
func _init() -> void:
	_run.call_deferred()
func calls() -> int:
	var n := 0.0
	for k in 20:
		await process_frame
		n += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	return int(n / 20.0)
func _run() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 720))
	load("res://scripts/hud.gd").no_tips = true
	load("res://scripts/hud.gd").no_capture = true
	load("res://scripts/game.gd").no_govern = true
	G = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	get_root().add_child(G)
	while G.mode != 1:
		await process_frame
	await create_timer(1.0).timeout
	G.hud._on_begin()
	await create_timer(3.0).timeout
	G._phase = "hold"
	var base: int = await calls()
	print("all ", base)
	var pad = G.hud.pad
	pad.process_mode = Node.PROCESS_MODE_DISABLED
	pad.visible = false
	print("touch pad ", base - await calls())
	for b in pad.btns:
		b.visible = false
	pad.visible = true
	var only_stick: int = await calls()
	print("  of which buttons ", only_stick - (base - (base - only_stick)) if false else "", " pad without buttons costs ", only_stick - (base - 0) + 0)
	pad.visible = false
	var no_pad: int = await calls()
	print("  stick alone ", only_stick - no_pad)
	for c in G.hud.play.get_children():
		if c is CanvasItem and c.visible:
			c.visible = false
			var n: int = await calls()
			c.visible = true
			if no_pad - n > 0:
				print("play/", c.name, " (", c.get_class(), ") ", no_pad - n)
	for c in G.hud.ui.get_children():
		if c is CanvasItem and c.visible and c != G.hud.play:
			c.visible = false
			var n: int = await calls()
			c.visible = true
			if no_pad - n > 0:
				print("ui/", c.name, " ", no_pad - n)
	G.hud.visible = false
	print("3D alone ", await calls())
	quit()
