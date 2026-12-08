## Windowed: a bot plays a run. It fights the first waves for real (moves in, blocks wind-ups, uses whatever is on
## the bar, takes the rewards), then is helped through the later ones (the field is struck down for it) so that the
## chieftain, the slingers, the war-chief and the victory screen are all reached. Checks the run's rules on the way
## and photographs the screens.
## godot --path . --script res://tools/run_test.gd -- --out=<dir> [--touch] [--real=2]
extends SceneTree

var args := {}
var out := ""
var G: Node
var fails := 0
var seen := {}
var far := 0.0
var logged_wave := 0
var taken0 := 0
var rescues := 0
const World_FIGHT_R := 24.0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out + "/run_%s.png" % n)
	print("shot ", n)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func check(what: String, ok: bool, detail := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])
	if not ok:
		fails += 1


func nearest() -> Node:
	var best: Node = null
	var bd := 1e9
	for e in G.enemies:
		if is_instance_valid(e) and not e.dead:
			var d: float = e.global_position.distance_to(G.player.global_position)
			if d < bd:
				bd = d
				best = e
	return best


## One tick of the bot: face the nearest foe, close with it, block a blow that is coming, else use a skill.
var _next_skill := 0.0

func bot() -> void:
	var p = G.player
	var e := nearest()
	Input.action_release("move_f")
	if e == null or p.dead:
		Input.action_release("slot_1")
		return
	var to: Vector3 = e.global_position - p.global_position
	to.y = 0.0
	p.cam.yaw = atan2(-to.x, -to.z)
	var threat := false
	for k in G.enemies:
		if is_instance_valid(k) and not k.dead and k.state == 2 and k._cur_attack != "slam" \
				and (k.global_position.distance_to(p.global_position) < 3.2 or k._cur_attack == "sling"):
			threat = true
			if k._cur_attack == "sling":
				seen["sling"] = true
		if is_instance_valid(k) and k._cur_attack == "slam" and k.state == 2:
			seen["slam"] = true
	if threat and p.sta > 25.0:
		Input.action_press("slot_1")
		return
	Input.action_release("slot_1")
	if to.length() > 2.6:
		Input.action_press("move_f")
	var now: float = p.now()
	if now >= _next_skill and to.length() < 4.5:
		_next_skill = now + 0.45
		var sk = p.skills
		if sk.chain_id != "" and sk.now() < sk.chain_until and p.mp >= 20.0:
			sk.request(sk.chain_id, true)
			return
		var opts: Array = []
		for id in sk.bar:
			if id != "" and id != "stand_fast" and id != "combo" and sk.usable(id):
				opts.append(id)
		sk.request(opts[randi() % opts.size()] if not opts.is_empty() and randf() < 0.6 else "combo")


func _run() -> void:
	DisplayServer.window_set_size(Vector2i(int(args.get("w", "1600")), int(args.get("h", "900"))))
	out = args.get("out", "user://review/run")
	DirAccess.make_dir_recursive_absolute(out)
	var H = load("res://scripts/hud.gd")
	H.no_capture = true
	G = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	get_root().add_child(G)
	while G.mode != 1:
		await process_frame
	await wait(1.0)
	G.hud._on_begin()
	await wait(3.0)
	var p = G.player
	check("a run starts with eight skills, seven on the bar", p.skills.unlocked.size() == 8 and p.skills.bar.count("") == 8)
	if args.has("fill"):
		# start with a full bar so the last pick has nowhere to go
		for id in ["shield_barrage", "onslaught", "thunder_stomp", "super_leap", "chained_leash", "spiked_bombs", "charging_lunge", "lance_tempest"]:
			p.skills.unlock(id)
	check("and no glyph points", p.skills.glyph_points == 0)
	var real := int(args.get("real", "2"))
	var t0 := Time.get_ticks_msec()
	var last_wave := 0
	var shot_fight := false
	var rewards_seen := 0
	var picked_total := 0
	while G.mode == 2 and Time.get_ticks_msec() - t0 < 900000:
		await physics_frame
		if G.hud.rewards_open:
			rewards_seen += 1
			await wait(0.4)
			if rewards_seen == 1:
				paused = false
				await shot("rewards")
				paused = true
			for c in G.hud._rw_cards.slice(0, G.hud._rw_need):
				G.hud._on_reward_pick(c)
			if rewards_seen == 1:
				paused = false
				await shot("rewards_picked")
				paused = true
			picked_total += G.hud._rw_picked.size()
			G.hud._on_reward_go()
			await process_frame
			if G.hud.book_open:
				seen["book_for_full_bar"] = true
				if not seen.has("book_shot"):
					seen["book_shot"] = true
					paused = false
					await shot("bar_full_book")
				G.hud.set_book(false)
			continue
		if G.wave != last_wave:
			last_wave = G.wave
			print("wave ", G.wave, " t=", (Time.get_ticks_msec() - t0) / 1000, " hp=", int(p.hp), " unlocked=", p.skills.unlocked.size(), " points=", p.skills.glyph_points)
			shot_fight = false
		# past the waves fought for real, the field is struck down for the bot once it has seen a little of each
		if G.wave > real and G._phase == "fight":
			p.hp = p.hp_max
			for e in G.enemies:
				if is_instance_valid(e) and not e.dead and e.state_t > 0.0 and e._t > (9.0 if e.chief else 5.0):
					e.hurt(e.hp_max * 0.6, "flinch", p.global_position)
		elif p.hp < p.hp_max * 0.25:
			p.hp = p.hp_max * 0.7      # the bot is no hero: it is kept on its feet so the run's rules can be checked
			rescues += 1
		if not shot_fight and G._phase == "fight" and G.alive() >= 2 and nearest() != null \
				and nearest().global_position.distance_to(p.global_position) < 5.0 and G.wave in [1, 3, 5, 10]:
			shot_fight = true
			await shot("wave%d" % G.wave)
		far = maxf(far, Vector2(p.global_position.x, p.global_position.z).length())
		for e in G.enemies:
			if is_instance_valid(e) and e.boss and e._called:
				seen["call"] = true
		if G.wave != logged_wave and G._phase == "cleared":
			logged_wave = G.wave
			print("  wave %d cleared at %s: took %d damage, rescued %d times" % [G.wave, "%d:%02d" % [int(G.run_t) / 60, int(G.run_t) % 60], int(G.stats.get("taken", 0)) - taken0, rescues])
			taken0 = int(G.stats.get("taken", 0))
			rescues = 0
		bot()
		if args.has("trace") and Engine.get_physics_frames() % 240 == 0:
			var e := nearest()
			print("  t=%d phase=%s alive=%d queue=%d hp=%d sta=%d paused=%s locked=%s acting=%s foe=%s" % [(Time.get_ticks_msec() - t0) / 1000, G._phase, G.alive(), G._queue.size(), int(p.hp), int(p.sta), str(paused), str(p.locked()), p.acting_id,
				("d=%.1f state=%d hp=%d" % [e.global_position.distance_to(p.global_position), e.state, int(e.hp)]) if e else "none"])
	Input.action_release("move_f")
	Input.action_release("slot_1")
	print("ended mode ", G.mode, " wave ", G.wave, " t=", (Time.get_ticks_msec() - t0) / 1000)
	check("the run was won at wave 10", G.mode == 4 and G.wave == 10)
	check("nine reward screens, one skill each", rewards_seen == 9 and picked_total == 9, "%d screens, %d skills" % [rewards_seen, picked_total])
	check("17 skills by the end, 27 glyph points", p.skills.unlocked.size() == 17 and p.skills.glyph_points == 27, "%d, %d" % [p.skills.unlocked.size(), p.skills.glyph_points])
	check("the bar filled and the last pick opened the book", seen.has("book_for_full_bar"))
	check("the fight stayed in the meadow", far < World_FIGHT_R + 0.6, "furthest %.1f m" % far)
	check("the war-chief called his kin", seen.has("call"))
	check("a slinger slung", seen.has("sling"))
	check("a chieftain slammed", seen.has("slam"))
	check("the record was saved", FileAccess.file_exists("user://agilancer_best.json"))
	await wait(1.8)
	await shot("victory")
	G.respawn()
	await wait(0.5)
	check("a new run resets it", G.wave == 0 and G.kills == 0 and p.skills.unlocked.size() == 8 and G.mode == 2)
	# and the fall: struck dead, the end screen
	await wait(4.0)
	p.take_hit(99999.0, p.global_position + p.forward())
	await wait(3.6)
	check("death ends the run", G.mode == 3)
	await shot("defeat")
	print("FAILS ", fails)
	quit(1 if fails > 0 else 0)
