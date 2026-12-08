## Windowed: runs the real game at a phone's shape with the touch controls on, works them with synthetic fingers
## (stick, look drag, the lance, the shield, a skill, the chain, the book and the menu), checks each did what it
## should, and photographs the screens.
## godot --path . --script res://tools/touch_test.gd -- --touch --out=<dir> [--w=1600 --h=720]
extends SceneTree

var args := {}
var out := ""
var G: Node
var fails := 0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out + "/touch_%s.png" % n)
	print("shot ", n)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func check(what: String, ok: bool, detail := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])
	if not ok:
		fails += 1


## canvas point -> window pixels (what a finger reports)
func _px(p: Vector2) -> Vector2:
	return p * Vector2(DisplayServer.window_get_size()) / get_root().get_visible_rect().size


func finger(idx: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = _px(at)
	e.pressed = down
	Input.parse_input_event(e)


func drag(idx: int, from: Vector2, to: Vector2, steps := 8) -> void:
	for k in steps:
		var e := InputEventScreenDrag.new()
		e.index = idx
		e.position = _px(from.lerp(to, float(k + 1) / steps))
		e.relative = _px((to - from) / steps)
		Input.parse_input_event(e)
		await process_frame


func centre(b: Control) -> Vector2:
	return b.global_position + b.size * 0.5


func spawn(n: int, dist: float, side_off := 0.0) -> void:
	var p = G.player
	var f: Vector3 = p.forward()
	var side := f.cross(Vector3.UP)
	for i in n:
		var k = load("res://scripts/kobold.gd").new()
		k.setup(i % 2, false)
		G.add_child(k)
		var at: Vector3 = p.global_position + f * dist + side * (side_off + (i - (n - 1) * 0.5) * 1.9)
		k.global_position = Vector3(at.x, G.world.height_at(at.x, at.z) + 0.1, at.z)
		k.look_at_flat(p.global_position)
		G.enemies.append(k)


func _run() -> void:
	DisplayServer.window_set_size(Vector2i(int(args.get("w", "1600")), int(args.get("h", "720"))))
	out = args.get("out", "user://review/touch")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/hud.gd").no_tips = args.has("no_tips")
	G = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	get_root().add_child(G)
	while G.mode != 1:
		await process_frame
	await wait(4.0)
	await shot("title")
	var pad = G.hud.pad
	check("touch mode is on", load("res://scripts/touch.gd").active)
	# the title's own button, by finger (as an emulated click)
	var bb: Button = G.hud._begin_btn
	finger(0, centre(bb), true)
	await wait(0.1)
	finger(0, centre(bb), false)
	await wait(3.2)
	check("Begin by finger starts the fight", G.mode == 2)
	G._phase = "hold"
	G.player.skills.unlock_all()
	var p = G.player
	p.last_combat = -100.0
	await wait(0.3)
	await shot("start")
	var vs: Vector2 = get_root().get_visible_rect().size
	print("canvas ", vs)
	# the stick: full push forward-right
	var s0 := Vector2(260, vs.y - 260)
	var pos0: Vector3 = p.global_position
	finger(1, s0, true)
	await drag(1, s0, s0 + Vector2(90, -90))
	await wait(1.0)
	await shot("run")
	var run_speed: float = Vector3(p.velocity.x, 0, p.velocity.z).length()
	check("stick at the rim runs", run_speed > 5.0, "%.2f m/s" % run_speed)
	# a third of the way: a walk
	await drag(1, s0 + Vector2(90, -90), s0 + Vector2(0, -44))
	await wait(0.8)
	var walk_speed: float = Vector3(p.velocity.x, 0, p.velocity.z).length()
	check("stick part way walks", walk_speed > 0.8 and walk_speed < 3.5, "%.2f m/s" % walk_speed)
	await shot("walk")
	finger(1, s0, false)
	await wait(0.5)
	check("stick released stops him", Vector3(p.velocity.x, 0, p.velocity.z).length() < 0.2)
	check("he moved", p.global_position.distance_to(pos0) > 3.0)
	# look: drag on the open right side
	var yaw0: float = p.cam.yaw
	var pitch0: float = p.cam.pitch
	var l0 := Vector2(vs.x * 0.62, vs.y * 0.35)
	finger(2, l0, true)
	await drag(2, l0, l0 + Vector2(-160, 30))
	finger(2, l0, false)
	check("drag turns the camera", absf(p.cam.yaw - yaw0) > 0.4 and absf(p.cam.pitch - pitch0) > 0.05, "yaw %.2f pitch %.2f" % [p.cam.yaw - yaw0, p.cam.pitch - pitch0])
	p.cam.pitch = pitch0
	# a foe off to one side: the lance by thumb turns him and the camera to it
	p.face_yaw(p.cam.yaw + PI)
	spawn(1, 5.0, 2.0)
	await wait(0.4)
	var foe = G.enemies[0]
	var atk: Control = pad._slots[0]
	var cam_yaw0: float = p.cam.yaw
	finger(3, centre(atk), true)
	await wait(0.08)
	finger(3, centre(atk), false)
	await wait(0.12)
	check("the big button swings the lance", p.acting_id == "combo", p.acting_id)
	var to: Vector3 = foe.global_position - p.global_position
	to.y = 0
	var facing: float = rad_to_deg(p.forward().angle_to(to.normalized()))
	check("aim assist faces the foe", facing < 12.0, "%.1f deg off" % facing)
	check("and leaves the camera alone (foe within 35 deg)", absf(p.cam.yaw - cam_yaw0) < 0.01, "%.3f" % (p.cam.yaw - cam_yaw0))
	await shot("attack")
	# the chain on offer after the combo: its gold button
	for k in 2:
		await wait(0.42)
		finger(3, centre(atk), true)
		await wait(0.06)
		finger(3, centre(atk), false)
	await wait(0.5)
	var ch: Control = pad._chain
	var offered: bool = p.skills.chain_id != "" and p.skills.now() < p.skills.chain_until
	check("a chain is on offer after the combo", offered, p.skills.chain_id)
	if offered:
		await shot("chain_offer")
		var want: String = p.skills.chain_id
		p.mp = p.mp_max
		finger(3, centre(ch), true)
		await wait(0.06)
		finger(3, centre(ch), false)
		await wait(0.5)
		check("the chain button fires it", p.acting_id == want, p.acting_id)
		await shot("chain")
	await wait(2.0)
	# the shield: held, with a drag off it turning the view
	var gi := -1
	for i in 15:
		if p.skills.bar[i] == "stand_fast":
			gi = i
	var gb: Control = pad._slots[gi]
	yaw0 = p.cam.yaw
	finger(4, centre(gb), true)
	await wait(0.5)
	check("holding the shield button guards", p.guarding)
	await drag(4, centre(gb), centre(gb) + Vector2(-120, 0))
	check("dragging off a held button turns the view", absf(p.cam.yaw - yaw0) > 0.2, "%.2f" % (p.cam.yaw - yaw0))
	await shot("guard")
	finger(4, centre(gb), false)
	await wait(0.3)
	check("letting go lowers it", not p.guarding)
	# a skill from the arc
	p.mp = p.mp_max
	p.skills.reset_cooldowns()
	var si := -1
	for i in 15:
		if p.skills.bar[i] == "thunder_stomp":
			si = i
	check("the skill is on the bar's second page", not pad._slots[si].visible)
	finger(5, centre(pad._pager), true)
	await process_frame
	finger(5, centre(pad._pager), false)
	await wait(0.15)
	check("the pager turns the page", pad.page == 1 and pad._slots[si].visible)
	await shot("page2")
	finger(5, centre(pad._slots[si]), true)
	await wait(0.06)
	finger(5, centre(pad._slots[si]), false)
	await wait(0.45)
	check("a skill button casts", p.acting_id == "thunder_stomp", p.acting_id)
	await shot("skill")
	await wait(1.5)
	await shot("cooldown")
	# every button on the screen and clear of the others
	var ok := true
	var vis: Array = []
	for b in pad.btns:
		if b.visible and b.kind != "chain":
			vis.append(b)
			var c := centre(b)
			if c.x - b.size.x * 0.5 < 0 or c.y - b.size.y * 0.5 < 0 or c.x + b.size.x * 0.5 > vs.x or c.y + b.size.y * 0.5 > vs.y:
				ok = false
				print("  off screen: ", b.kind, " ", b.i)
	for a in vis.size():
		for b in range(a + 1, vis.size()):
			var gap: float = centre(vis[a]).distance_to(centre(vis[b])) - (vis[a].size.x + vis[b].size.x) * 0.5
			if gap < 2.0:
				ok = false
				print("  overlap: ", vis[a].kind, vis[a].i, " ", vis[b].kind, vis[b].i, " ", gap)
	for b in vis:
		if b.kind == "slot" and centre(b).distance_to(centre(pad._slots[0])) > 335.0:
			ok = false
			print("  out of reach: slot ", b.i)
	check("12 buttons on screen, none overlapping, all within a thumb of the lance", ok and vis.size() == 12, "%d visible" % vis.size())
	# the book and the menu
	finger(6, centre(pad._book), true)
	await process_frame
	finger(6, centre(pad._book), false)
	await wait(0.5)
	check("the book button opens the book", G.hud.book_open)
	await shot("book")
	G.hud.set_book(false)
	await wait(0.2)
	finger(6, centre(pad._menu), true)
	await process_frame
	finger(6, centre(pad._menu), false)
	await wait(0.4)
	check("the menu button pauses", G.hud.menu_open and paused)
	await shot("menu")
	G.hud.set_menu(false)
	print("FAILS ", fails)
	quit(1 if fails > 0 else 0)
