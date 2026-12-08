## The game: builds the glade behind the title, then hands the hero to the player. Owns the shared combat services:
## hit-stop, camera shake, floating numbers, the kobold packs that come out of the wood.
class_name Game
extends Node3D

static var inst: Game
## A phone, a tablet or a browser (or --lite): the cheaper world (see World: trees, grass, shadows, shaders) and a 3D
## picture drawn at a share of the screen's pixels that is tuned to the frame rate as you play (see _govern).
static var lite := false
## The frame rate over the last second of play, and the share of the screen's pixels the 3D picture is drawn at
## (shown in the pause menu).
static var fps_now := 0.0
static var scale_now := 1.0
## --perf, or ?perf on the browser build's address: a line of running costs at the top of the screen.
static var perf := false

enum Mode { LOADING, TITLE, PLAY, DEAD, WON }

## A run is ten waves. Each is cleared before the next comes; a chieftain leads the fifth, the war-chief the tenth.
const WAVES := 10
const WAVE_MELEE := [2, 4, 4, 5, 4, 6, 7, 7, 8, 6]
const WAVE_SLING := [0, 0, 1, 2, 2, 2, 3, 3, 4, 3]
const WAVE_CHIEF := [0, 0, 0, 0, 1, 0, 1, 1, 2, 2]
const BEST_FILE := "user://agilancer_best.json"
const GLYPHS_PER_WAVE := 3

var mode := Mode.LOADING
var world: World
var player: Player
var hud: Hud
var enemies: Array[Kobold] = []
var fx_root: Node3D
var armor := 1
var armor_choice := 1
var kills := 0
var wave := 0
var _hitstop_until := 0.0
var _spawn_timer := 4.0
var _queue: Array = []          # this wave's kobolds still to come out of the trees: [kind, chief, boss]
var _phase := "wait"            # wait (the next wave is coming) | fight | cleared | reward
var _phase_t := 2.5
var run_t := 0.0                # seconds of fighting this run
var stats := {}                 # kills, blocks, perfect, chains, chain (best run of chains), taken
var record := {}                # the best run on this machine: wave, time (of a won run), kills
var music: AudioStreamPlayer
var amb: Array[AudioStreamPlayer] = []
var title_cam: Camera3D
var _title_t := 0.0

const SLOT_KEYS := ["LMB", "RMB", "MMB", "Q", "E", "R", "F", "1", "2", "3", "4", "5", "Z", "X", "C"]


func _init() -> void:
	inst = self
	lite = TouchPad.on_phone() or OS.has_feature("web") or OS.get_cmdline_user_args().has("--lite")
	perf = OS.get_cmdline_user_args().has("--perf")
	if OS.has_feature("web"):
		perf = perf or str(JavaScriptBridge.eval("window.location.search")).contains("perf")


func _ready() -> void:
	_setup_input()
	if lite:
		var vp := get_viewport()
		var method := RenderingServer.get_current_rendering_method()
		if method != "forward_plus":
			vp.use_taa = false
		if method != "gl_compatibility":
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		# the hero's and the kobolds' own lower-detail meshes come in sooner
		vp.mesh_lod_threshold = 2.5
		# a slow frame must not be answered with a pile of physics steps, each of which makes the next frame slower
		Engine.max_physics_steps_per_frame = 3
		_gov_load()
	Sfx.ensure(self)
	hud = Hud.new()
	add_child(hud)
	hud.show_loading()
	fx_root = Node3D.new()
	fx_root.name = "FX"
	add_child(fx_root)
	world = World.new()
	world.name = "World"
	add_child(world)
	await get_tree().process_frame
	await world.build(func(p: float, label: String) -> void: hud.loading_progress(p, label))
	_gov_apply()
	# the hero, waiting at the head of the path
	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.setup(armor)
	var sp := World.START
	player.global_position = Vector3(sp.x, world.height_at(sp.x, sp.z) + 0.05, sp.z)
	player.face_yaw(PI)
	player.cam.snap()
	player.set_controls(false)
	world.follow(player.global_position)
	_start_audio()
	# the title over the living glade
	player.face_yaw(TITLE_YAW)
	title_cam = Camera3D.new()
	title_cam.fov = TITLE_FOV
	title_cam.far = 800.0
	add_child(title_cam)
	# portrait lighting that only the hero takes (his layer): a warm key from the camera's left, a hot rim from behind
	# on the right to cut his dark plate out of the dark grass; they go with the title camera when play begins
	var hp := player.global_position
	for spec in [[Vector3(-2.6, 2.3, 2.6), Color(1.0, 0.886, 0.69), 1.6, 9.0], [Vector3(2.2, 2.6, -2.4), Color(1.0, 0.85, 0.63), 3.0, 6.5]]:
		var l := OmniLight3D.new()
		l.light_cull_mask = Player.HERO_LAYER
		l.light_color = spec[1]
		l.light_energy = spec[2]
		l.omni_range = spec[3]
		l.omni_attenuation = 0.7
		l.shadow_enabled = false
		l.light_volumetric_fog_energy = 0.0
		l.top_level = true
		title_cam.add_child(l)
		l.global_position = hp + spec[0]
	title_cam.make_current()
	_title_t = 0.0
	_update_title_cam(0.0)
	for k in 30:
		await get_tree().process_frame
	hud.loading_progress(1.0, "")
	mode = Mode.TITLE
	hud.show_title()


func begin(armor_set: int) -> void:
	if armor_set != armor:
		armor = armor_set
		player.set_armor(armor)
	mode = Mode.PLAY
	_new_run()
	hud.show_play()
	# glide from the title view down behind the hero, who turns to face the glade as it goes
	var from := title_cam.global_transform
	player.face_yaw(PI)
	player.cam.snap()
	player.face_yaw(TITLE_YAW)
	var turn := create_tween()
	turn.tween_method(func(y: float) -> void: player.face_yaw(y), TITLE_YAW, -PI, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var to: Transform3D = player.cam.camera.global_transform
	var t := 0.0
	while t < 1.0:
		t = minf(1.0, t + get_process_delta_time() / 2.2)
		var e := t * t * (3.0 - 2.0 * t)
		title_cam.global_transform = from.interpolate_with(player.cam.camera.global_transform, e)
		title_cam.fov = lerpf(TITLE_FOV, player.cam.camera.fov, e)
		await get_tree().process_frame
	player.cam.camera.make_current()
	title_cam.queue_free()
	title_cam = null
	player.set_controls(true)
	if not TouchPad.active and not Hud.no_capture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_phase_t = 2.5
	_fade_music("action")


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _hitstop_until > 0.0 and now >= _hitstop_until:
		_hitstop_until = 0.0
		Engine.time_scale = 1.0
	if mode == Mode.TITLE and title_cam:
		_title_t += delta
		_update_title_cam(_title_t)
	if mode == Mode.PLAY:
		_spawner(delta)
	if player:
		world.follow(player.global_position)
	_update_numbers()
	if lite and mode != Mode.LOADING and not no_govern:
		_govern()
	if perf:
		_perf_tick()


var _perf_off := ""

## Browser only, with ?perf: parts of the game switched off from the page's console (window.__dbg = "trees hud"), to
## see in the line above what each costs there.
func _perf_switches(off: String) -> void:
	if off == _perf_off or world == null:
		return
	_perf_off = off
	var has := func(w: String) -> bool: return (" " + off + " ").contains(" " + w + " ")
	hud.visible = not has.call("hud")
	if hud.pad:
		hud.pad.modulate.a = 0.0 if has.call("pad") else 1.0
		for b in hud.pad.btns:
			b.process_mode = Node.PROCESS_MODE_DISABLED if has.call("pad") else Node.PROCESS_MODE_INHERIT
			b.visible = b.visible and not has.call("pad")
	for c in world.get_children():
		var nm := String(c.name)
		if c is MultiMeshInstance3D:
			c.visible = not has.call("grass" if nm.begins_with("Grass_") else "trees")
		elif c is MeshInstance3D:
			c.visible = not has.call("ground" if nm == "Terrain" else "ruins")
		elif c is GPUParticles3D:
			c.visible = not has.call("motes")
	world.sun.shadow_enabled = not has.call("shadows")
	world.env.background_mode = Environment.BG_COLOR if has.call("sky") else Environment.BG_SKY
	world.env.glow_enabled = not has.call("glow")
	if player:
		player.body.visible = not has.call("hero")
		player.body.process_mode = Node.PROCESS_MODE_DISABLED if has.call("heroanim") else Node.PROCESS_MODE_INHERIT
	for e in enemies:
		if is_instance_valid(e):
			e.visible = not has.call("foes")
	fx_root.visible = not has.call("fx")
	get_viewport().disable_3d = has.call("no3d")


var _perf_t := 0
var _perf_n := 0
var _perf_sum := [0.0, 0.0, 0.0, 0.0, 0.0]
var _perf_label: Label

## The running costs, averaged over a second: frames a second, the picture's share of the pixels, then milliseconds
## a frame in the scripts and animation, in the physics and in the renderer's own work on the processor, then the
## things drawn and the triangles in them. (For finding out what a slow phone is slow at.)
func _perf_tick() -> void:
	var vp := get_viewport().get_viewport_rid()
	if _perf_label == null:
		RenderingServer.viewport_set_measure_render_time(vp, true)
		_perf_label = Label.new()
		_perf_label.add_theme_font_size_override("font_size", 20)
		_perf_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_perf_label.add_theme_constant_override("outline_size", 6)
		_perf_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_perf_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_perf_label.position.y = 96.0
		_perf_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var layer := CanvasLayer.new()
		layer.layer = 90
		layer.add_child(_perf_label)
		add_child(layer)
		_perf_t = Time.get_ticks_msec()
	_perf_n += 1
	_perf_sum[0] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_perf_sum[1] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_perf_sum[2] += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
	_perf_sum[3] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_perf_sum[4] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var ms := Time.get_ticks_msec() - _perf_t
	if ms < 1000:
		return
	var n := float(_perf_n)
	var line := "%d fps  ·  picture %d%% (cuts %d)  ·  script %.1f  physics %.1f  render %.1f ms  ·  %d draws  %dk tris  ·  %d foes" % [
		roundi(n * 1000.0 / ms), roundi(get_viewport().scaling_3d_scale * 100.0), _gov_cut, _perf_sum[0] / n, _perf_sum[1] / n, _perf_sum[2] / n,
		int(_perf_sum[3] / n), int(_perf_sum[4] / n / 1000.0), alive()]
	_perf_label.text = line
	if OS.has_feature("web"):
		print(line)
		_perf_switches(str(JavaScriptBridge.eval("window.__dbg || ''")))
	_perf_t = Time.get_ticks_msec()
	_perf_n = 0
	_perf_sum = [0.0, 0.0, 0.0, 0.0, 0.0]


# ---- holding the frame rate (the phone and browser tier) ----------------------------------------------------------------
#
# Nobody can say beforehand what a given phone will manage, so the game watches its own frame rate and trims the
# picture until it holds: first the share of the screen's pixels the 3D picture is drawn at, a tenth at a time, then
# the cuts in GOV_CUTS in turn. Resolution comes back when there is room for it; the other cuts stay for the
# session. Where it settles is kept (GFX_FILE), so the next visit starts there instead of starting slow.
#
# If drawing fewer pixels does not make frames come faster, the pixels were never the trouble (the processor is):
# that step is undone and the next cut is tried in its place.

const GFX_FILE := "user://agilancer_gfx.json"
const GOV_LOW := 48.0           # under this for two seconds running: trim
const GOV_HIGH := 57.0          # over this for six: there is room for more pixels
## the cuts after resolution, in order: [what, value]
const GOV_CUTS := [["scale_min", 0.5], ["glow", 0.0], ["grass", 0.55], ["shadows", 0.0], ["scale_min", 0.4], ["grass", 0.3]]

static var no_govern := false   # tests: leave the picture alone
var _gov_scale := 0.75
var _gov_floor := 0.6           # resolution is not lowered past this until a cut says so
var _gov_ceil := 1.0
var _gov_cut := 0               # how many of GOV_CUTS have been made
var _gov_last := 0
var _gov_t := 0.0
var _gov_n := 0
var _gov_hitch := false
var _gov_low := 0
var _gov_high := 0
var _gov_hold := 4              # seconds to sit out (after a change, at the start)
var _gov_was := 0.0             # the frame rate before the last step down in resolution (0: nothing to judge)
var _gov_res_dead := false      # fewer pixels did not help: leave resolution be


func _gov_load() -> void:
	var phone := TouchPad.on_phone()
	_gov_ceil = 0.75 if phone else 1.0
	_gov_scale = 0.6 if phone else 0.75
	_gov_floor = _gov_scale
	if FileAccess.file_exists(GFX_FILE) and not no_govern:
		var d = JSON.parse_string(FileAccess.get_file_as_string(GFX_FILE))
		if d is Dictionary:
			_gov_cut = clampi(int(d.get("cuts", 0)), 0, GOV_CUTS.size())
			_gov_scale = clampf(float(d.get("scale", _gov_scale)), 0.4, _gov_ceil)
	_gov_apply()


## Puts the governor's state into the picture (also once the world is built: its glow, grass and sun).
func _gov_apply() -> void:
	if not lite:
		return
	var glow := not TouchPad.on_phone()
	var grass := 1.0
	var shadows := true
	_gov_floor = minf(_gov_floor, _gov_scale)
	for k in _gov_cut:
		match GOV_CUTS[k][0]:
			"scale_min": _gov_floor = minf(_gov_floor, GOV_CUTS[k][1])
			"glow": glow = false
			"grass": grass = GOV_CUTS[k][1]
			"shadows": shadows = false
	scale_now = _gov_scale
	get_viewport().scaling_3d_scale = _gov_scale
	if world and world.env:
		world.env.glow_enabled = glow
		if world.sun:
			world.sun.shadow_enabled = shadows
		if not is_equal_approx(world.grass_density, grass):
			world.set_grass_density(grass)


func _gov_save() -> void:
	var f := FileAccess.open(GFX_FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"cuts": _gov_cut, "scale": _gov_scale}))


func _govern() -> void:
	var now := Time.get_ticks_usec()
	var dt := (now - _gov_last) / 1e6
	_gov_last = now
	if dt > 1.0:
		# a pause, a hidden tab, the first frame: start the count again
		_gov_t = 0.0
		_gov_n = 0
		_gov_hitch = false
		return
	if dt > 0.2:
		_gov_hitch = true       # a shader being built or a picture loaded, not the frame rate
	_gov_t += dt
	_gov_n += 1
	if _gov_t < 1.0:
		return
	var fps := _gov_n / _gov_t
	var hitch := _gov_hitch
	_gov_t = 0.0
	_gov_n = 0
	_gov_hitch = false
	if hitch:
		return
	fps_now = fps
	if _gov_hold > 0:
		_gov_hold -= 1
		return
	if _gov_was > 0.0:
		# the last step down in resolution: did it buy anything?
		if fps < _gov_was * 1.06 and fps < GOV_LOW:
			_gov_scale = minf(_gov_ceil, _gov_scale + 0.1)
			_gov_res_dead = true
		_gov_was = 0.0
	if fps < GOV_LOW:
		_gov_high = 0
		_gov_low += 1
		if _gov_low < 2:
			return
		_gov_low = 0
		if not _gov_res_dead and _gov_scale > _gov_floor + 0.01:
			_gov_was = fps
			_gov_scale = maxf(_gov_floor, _gov_scale - 0.1)
		elif _gov_cut < GOV_CUTS.size():
			_gov_cut += 1
		else:
			return
		_gov_hold = 2
		_gov_apply()
		_gov_save()
	elif fps > GOV_HIGH:
		_gov_low = 0
		_gov_high += 1
		if _gov_high >= 6 and _gov_scale < _gov_ceil - 0.01 and not _gov_res_dead:
			_gov_high = 0
			_gov_scale = minf(_gov_ceil, _gov_scale + 0.05)
			_gov_hold = 2
			_gov_apply()
			_gov_save()
	else:
		_gov_low = 0
		_gov_high = 0


const TITLE_YAW := 0.05      # on the title the hero turns from the ruin toward us (his side-on stance reads three-quarters)
const TITLE_FOV := 33.0

func _update_title_cam(t: float) -> void:
	# the hero stands at the head of the path, the ruin behind him; the camera, low and long-lensed, creeps in on him
	# and drifts a little so the shot breathes. He holds the right third; the ruin sits in the middle.
	var h := player.global_position if player else World.START
	var e := 1.0 - exp(-t / 24.0)
	var off := Vector3(-1.95, 1.6, 7.9).lerp(Vector3(-1.7, 1.5, 6.7), e)
	off.x += sin(t * 0.13) * 0.2
	off.y += sin(t * 0.21) * 0.05
	title_cam.global_position = h + off
	title_cam.look_at(title_cam.global_position + Vector3(0.02, 0.035, -1.0))


# ---- the kobolds ---------------------------------------------------------------------------------------------------

func _new_run() -> void:
	wave = 0
	kills = 0
	run_t = 0.0
	stats = {}
	_queue.clear()
	_phase = "wait"
	_phase_t = 3.0
	_load_record()
	if player:
		player.skills.reset_run()


func count(key: String, v := 1.0) -> void:
	stats[key] = float(stats.get(key, 0.0)) + v


func best(key: String, v: float) -> void:
	stats[key] = maxf(float(stats.get(key, 0.0)), v)


func alive() -> int:
	var n := 0
	for e in enemies:
		if is_instance_valid(e) and not e.dead:
			n += 1
	return n


func _spawner(delta: float) -> void:
	enemies = enemies.filter(func(e): return is_instance_valid(e))
	var n := alive()
	match _phase:
		"wait":
			_phase_t -= delta
			if _phase_t <= 0.0:
				_start_wave(wave + 1)
		"fight":
			run_t += delta
			_spawn_timer -= delta
			if not _queue.is_empty():
				# the rest of the wave comes on in packs of four: when the field has thinned, or at once if it is empty
				if n == 0 or (_spawn_timer <= 0.0 and n < 5):
					var pack: Array = []
					while pack.size() < 4 and not _queue.is_empty():
						pack.append(_queue.pop_front())
					_spawn_pack(pack)
					_spawn_timer = 6.0
			elif n == 0:
				_phase = "cleared"
				_phase_t = 2.8
				hud.announce("Wave %d cleared" % wave if wave < WAVES else "The war-chief is fallen")
				# a breath: a third of his health back, and his mana
				player.heal(player.hp_max * 0.33, false)
				player.add_mp(player.mp_max)
		"cleared":
			_phase_t -= delta
			if _phase_t <= 0.0:
				if wave >= WAVES:
					_win()
				else:
					_offer_rewards()
		"reward":
			pass


func _start_wave(n: int) -> void:
	wave = n
	_phase = "fight"
	var i := clampi(n - 1, 0, WAVES - 1)
	_queue.clear()
	if n >= WAVES:
		_queue.append([2, true, true])
	for k in WAVE_CHIEF[i]:
		_queue.append([2, true, false])
	var rest: Array = []
	for k in WAVE_MELEE[i]:
		rest.append([randi() % 2, false, false])
	for k in WAVE_SLING[i]:
		rest.append([3, false, false])
	rest.shuffle()
	_queue.append_array(rest)
	_spawn_timer = 0.0
	hud.announce_wave(n)


## One of three skills he has not yet, offered when a wave is cleared (and three glyph points with it).
func _offer_rewards() -> void:
	var pool: Array = player.skills.locked_skills()
	pool.shuffle()
	var offer: Array = pool.slice(0, 3)
	player.skills.glyph_points += GLYPHS_PER_WAVE
	if offer.is_empty():
		rewards_done([])
		return
	_phase = "reward"
	hud.show_rewards(offer, 1, wave)


func rewards_done(picked: Array) -> void:
	var homeless := ""
	for id in picked:
		if not player.skills.unlock(id):
			homeless = id
	_phase = "wait"
	_phase_t = 3.0
	if homeless != "":
		# the bar is full: the book opens on the new skill, to be dragged onto the slot it should take
		hud.set_book(true)
		hud._select(homeless)
		hud.book_note("Your bar is full. Drag %s from the book onto the slot it should replace." % Skills.DEFS[homeless].name)
	elif not picked.is_empty():
		hud.tip("book", hud.words("The new skill is on your bar. K opens the Skill Book to arrange it and spend glyph points",
				"The new skill is on your buttons. The book button arranges them and spends glyph points"))


## The war-chief, at half his health, roars and four more kobolds come out of the trees.
func boss_call(b: Kobold) -> void:
	hud.announce("The War-Chief calls his kin!")
	Sfx.play_at("roar", b.global_position + Vector3(0, 2, 0), 2.0, 0.6)
	shake(0.5, 0.4)
	var pack: Array = []
	for k in 4:
		pack.append([randi() % 2, false, false])
	_spawn_pack(pack)


func _win() -> void:
	mode = Mode.WON
	_phase = "wait"
	player.set_controls(false)
	_save_record(true)
	hud.show_end(true)
	_fade_music("title")


func _load_record() -> void:
	record = {}
	if FileAccess.file_exists(BEST_FILE):
		var d = JSON.parse_string(FileAccess.get_file_as_string(BEST_FILE))
		if d is Dictionary:
			record = d


## Keeps the furthest wave reached, the most kobolds slain, and the fastest won run.
func _save_record(won: bool) -> void:
	var reached := wave if won else maxi(0, wave - 1)
	record["wave"] = maxi(int(record.get("wave", 0)), reached)
	record["kills"] = maxi(int(record.get("kills", 0)), kills)
	if won:
		var bt := float(record.get("time", 0.0))
		record["time"] = run_t if bt <= 0.0 else minf(bt, run_t)
	var f := FileAccess.open(BEST_FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(record))
		f.close()


## A pack out of the trees: each of `pack` is [kind, chief, boss].
func _spawn_pack(pack: Array) -> void:
	# they come out of the trees somewhere the hero is not looking straight at, at the glade's rim
	var pp := player.global_position
	var fwd := -player.cam.basis_flat().z
	var best := Vector2.ZERO
	var best_s := -INF
	for k in 14:
		var a := randf() * TAU
		var p := Vector2(cos(a), sin(a)) * randf_range(World.CLEARING_R + 3.0, World.FIGHT_R + 5.0)
		var to := Vector3(p.x, 0, p.y) - Vector3(pp.x, 0, pp.z)
		var s := -absf(to.normalized().dot(fwd) - 0.3) + randf() * 0.4
		if to.length() < 14.0:
			s -= 5.0
		if world.blocked(p, 1.5):
			s -= 10.0
		if s > best_s:
			best_s = s
			best = p
	for i in pack.size():
		var k := Kobold.new()
		k.setup(int(pack[i][0]), bool(pack[i][1]), wave, bool(pack[i][2]))
		add_child(k)
		var off := Vector2(randf_range(-3, 3), randf_range(-3, 3))
		var at := best + off
		k.global_position = Vector3(at.x, world.height_at(at.x, at.y) + 0.1, at.y)
		k.look_at_flat(pp)
		enemies.append(k)
	Sfx.play_at("roar", Vector3(best.x, world.height_at(best.x, best.y), best.y), -4.0)


func enemies_in(center: Vector3, radius: float) -> Array[Kobold]:
	var out: Array[Kobold] = []
	for e in enemies:
		if is_instance_valid(e) and not e.dead and e.global_position.distance_to(center) <= radius + e.radius:
			out.append(e)
	return out


## Enemies in a sector in front of `origin` facing `dir` (flat), reach in metres, half-angle in degrees.
func enemies_cone(origin: Vector3, dir: Vector3, reach: float, half_deg: float) -> Array[Kobold]:
	var out: Array[Kobold] = []
	var d := Vector3(dir.x, 0, dir.z).normalized()
	for e in enemies:
		if not is_instance_valid(e) or e.dead:
			continue
		var to := e.global_position - origin
		to.y = 0.0
		var dist := to.length()
		if dist > reach + e.radius:
			continue
		if dist < e.radius + 0.6:
			out.append(e)
			continue
		if rad_to_deg(d.angle_to(to.normalized())) <= half_deg + rad_to_deg(atan2(e.radius, dist)):
			out.append(e)
	return out


## Enemies along a box in front: width across, reach along.
func enemies_line(origin: Vector3, dir: Vector3, reach: float, width: float) -> Array[Kobold]:
	var out: Array[Kobold] = []
	var d := Vector3(dir.x, 0, dir.z).normalized()
	for e in enemies:
		if not is_instance_valid(e) or e.dead:
			continue
		var to := e.global_position - origin
		to.y = 0.0
		var along := to.dot(d)
		var across := absf(to.dot(d.cross(Vector3.UP)))
		if along > -e.radius and along < reach + e.radius and across < width * 0.5 + e.radius:
			out.append(e)
	return out


func on_enemy_died(e: Kobold) -> void:
	kills += 1
	count("kills")
	hud.on_kill(kills)


# ---- feel ------------------------------------------------------------------------------------------------------------

## Freezes the world for a moment on a heavy hit (real time, so it cannot stretch itself).
func hitstop(sec: float, scale := 0.04) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	Engine.time_scale = scale
	_hitstop_until = maxf(_hitstop_until, now + sec)


func shake(amount: float, dur := 0.25) -> void:
	if player and player.cam:
		player.cam.shake(amount, dur)


## Brief slow motion (a perfect block): the world at `scale` for `sec` of real time.
func slowmo(scale: float, sec: float) -> void:
	hitstop(sec, scale)


var _stacks := {}      # target id -> [time of its last number, how many are stacked]
var _num_layer: CanvasLayer
var _nums: Array = []      # {label, at, t0, ox, oy, crit, key, value, col, push, fresh}

## A floating number over a hit, drawn on the screen (so no fire, fog or bloom can muddy it) at the point over the
## target's head: it pops in big and settles, then rises and fades. Numbers on one target stack upward and spread
## sideways so a flurry stays readable; hits on one target a tenth of a second apart roll into one number; and no
## two numbers on screen ever overlap (see _update_numbers). Crits are larger, gold, and punch in harder.
func number(at: Vector3, value: int, crit := false, color := Color(1, 1, 1), small := false, target: Node3D = null) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var key := target.get_instance_id() if target != null else 0
	if key != 0 and not small:
		for n in _nums:
			if n.key == key and now - n.t0 < 0.1 and n.crit == crit and n.col == color and is_instance_valid(n.label):
				n.value += value
				n.label.text = str(n.value)
				n.t0 = now
				n.at = at
				return
	if _num_layer == null:
		_num_layer = CanvasLayer.new()
		_num_layer.layer = 5
		add_child(_num_layer)
	var ls := LabelSettings.new()
	ls.font = Hud.font_numbers()
	ls.font_size = 46 if crit else (24 if small else 33)
	ls.font_color = Color(1.0, 0.86, 0.36) if crit else color
	ls.outline_size = 11 if crit else 8
	ls.outline_color = Color(0.05, 0.02, 0.0, 1.0)
	ls.shadow_size = 4
	ls.shadow_color = Color(0, 0, 0, 0.45)
	ls.shadow_offset = Vector2(2, 3)
	var l := Label.new()
	l.text = str(value)
	l.label_settings = ls
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	_num_layer.add_child(l)
	var stack := 0
	if key != 0:
		var s: Array = _stacks.get(key, [-9.0, 0])
		stack = (s[1] + 1) % 5 if now - s[0] < 0.55 else 0
		_stacks[key] = [now, stack]
	var k := 0.75 if small else 1.0
	_nums.append({"label": l, "at": at, "t0": now, "ox": randf_range(-20.0, 20.0) * k, "oy": -(20.0 + stack * 30.0) * k,
		"crit": crit, "key": key, "value": value, "col": color, "push": Vector2.ZERO, "fresh": true,
		"tgt": weakref(target) if target != null else null})
	_update_numbers()


## Lays the numbers out each frame. Each wants its spot over its target; going oldest first, a number that would
## overlap one already placed (4 px apart at least) is pushed up clear of it, up to three tiers, and then aside.
## The push eases in, so numbers slide out of each other's way rather than jump.
func _update_numbers() -> void:
	if _nums.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	var now := Time.get_ticks_msec() / 1000.0
	var vs := get_viewport().get_visible_rect().size
	var keep: Array = []
	var placed: Array[Rect2] = []
	# the hero himself counts as placed: no number ever sits on him
	if cam and player and not cam.is_position_behind(player.global_position):
		var feet := cam.unproject_position(player.global_position)
		var head := cam.unproject_position(player.global_position + Vector3(0, 2.0, 0))
		var hw := absf(feet.y - head.y) * 0.32
		placed.append(Rect2(head.x - hw, head.y, hw * 2.0, feet.y - head.y))
	for n in _nums:
		var l: Label = n.label
		var t: float = now - n.t0
		if t > 1.05 or not is_instance_valid(l):
			if is_instance_valid(l):
				l.queue_free()
			continue
		keep.append(n)
		# no number for a foe faded out at the lens: it would hang over empty grass
		var near_foe := false
		if n.tgt != null:
			var tg = n.tgt.get_ref()
			if tg is Node3D and tg.is_inside_tree() and cam and cam.global_position.distance_to(tg.global_position) < Kobold.NEAR_FADE.y:
				near_foe = true
		if cam == null or near_foe or cam.is_position_behind(n.at) or cam.global_position.distance_to(n.at) < 2.5:
			l.visible = false
			continue
		var sp := cam.unproject_position(n.at)
		# a number never sits on the bars or off the edge: held inside the open middle of the screen
		sp.x = clampf(sp.x, 70.0, vs.x - 70.0)
		sp.y = clampf(sp.y, 80.0, vs.y * 0.74)
		var pop: float = 1.9 if n.crit else 1.6
		var settle := 0.16 if n.crit else 0.12
		var sc := 1.0
		if t < settle:
			var u := t / settle
			# overshoot a touch below 1 on the way down, like a stamp
			sc = lerpf(pop, 1.0, 1.0 - pow(1.0 - u, 3.0)) - sin(u * PI) * 0.06
		elif t > 0.35:
			sc = lerpf(1.0, 0.85, clampf((t - 0.35) / 0.3, 0.0, 1.0))
		var rise := 0.0
		if t > 0.3:
			var v := clampf((t - 0.3) / 0.65, 0.0, 1.0)
			rise = 50.0 * (1.0 - pow(1.0 - v, 3.0))
		var a := 1.0 - clampf((t - 0.38) / 0.3, 0.0, 1.0)
		l.visible = true
		l.reset_size()
		var base: Vector2 = sp + Vector2(n.ox, n.oy - rise)
		# the glyphs' box at rest (the label's own box carries the outline's margin)
		var sz := Vector2(l.size.x - 6.0, l.size.y * 0.72) * maxf(sc, 1.0) * (0.85 if t > 0.35 else 1.0)
		var r := Rect2(base - sz * 0.5, sz).grow(2.0)
		var push := Vector2.ZERO
		for tier in 6:
			var hit := -1
			for i in placed.size():
				if placed[i].intersects(r):
					hit = i
					break
			if hit < 0:
				break
			var o: Rect2 = placed[hit]
			var d := Vector2.ZERO
			if tier < 3:
				d.y = o.position.y - r.end.y
			else:
				var side := 1.0 if r.get_center().x >= o.get_center().x else -1.0
				d.x = (o.end.x - r.position.x) if side > 0.0 else (o.position.x - r.end.x)
			push += d
			r.position += d
		# and pushed or not, it stays inside the open middle of the screen
		var cx := clampf(r.get_center().x, 70.0 + r.size.x * 0.5, vs.x - 70.0 - r.size.x * 0.5)
		push.x += cx - r.get_center().x
		r.position.x += cx - r.get_center().x
		placed.append(r)
		if n.fresh:
			n.push = push
			n.fresh = false
		else:
			n.push = n.push.lerp(push, 0.35)
		l.pivot_offset = l.size * 0.5
		l.scale = Vector2.ONE * sc
		l.position = base + n.push - l.size * 0.5
		l.modulate.a = a
	_nums = keep


## Words over the fight ("Perfect Block"); `big` for the ones that matter.
func callout(at: Vector3, text: String, color := Color(1, 1, 1), big := false) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.render_priority = 11
	l.outline_render_priority = 10
	l.pixel_size = 0.0016 if big else 0.0012
	l.font_size = 56
	l.outline_size = 16
	l.modulate = color
	l.outline_modulate = Color(0.04, 0.02, 0.0, 0.95)
	l.font = Hud.spaced(Hud.font_title(), 3)
	fx_root.add_child(l)
	l.global_position = at
	l.scale = Vector3.ONE * (2.2 if big else 1.5)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.35 if big else 0.1)
	tw.tween_property(l, "offset:y", 60.0, 0.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.4)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.4).set_delay(0.4)
	tw.tween_callback(l.queue_free)


func player_died() -> void:
	mode = Mode.DEAD
	_save_record(false)
	hud.show_end(false)
	_fade_music("ambient")


func respawn() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	_new_run()
	var sp := World.START
	player.revive(Vector3(sp.x, world.height_at(sp.x, sp.z) + 0.05, sp.z))
	player.set_controls(true)
	mode = Mode.PLAY
	hud.show_play()
	_fade_music("action")


# ---- sound -------------------------------------------------------------------------------------------------------

func _start_audio() -> void:
	for a in [["res://assets/audio/amb/forest_day", -10.0], ["res://assets/audio/amb/birds", -16.0], ["res://assets/audio/amb/wind_forest", -18.0]]:
		var p := AudioStreamPlayer.new()
		var st := Sfx.load_stream(a[0])
		if st == null:
			continue
		Sfx.set_loop(st)
		p.stream = st
		p.volume_db = a[1]
		p.bus = "Master"
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		p.play()
		amb.append(p)
	music = AudioStreamPlayer.new()
	music.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(music)
	_fade_music("title")


var _music_key := ""

func _fade_music(key: String) -> void:
	if key == _music_key:
		return
	_music_key = key
	var path: String = {"title": "res://assets/audio/music/title_frozen_hearts", "ambient": "res://assets/audio/music/ambient_3",
		"action": "res://assets/audio/music/action_2"}.get(key, "")
	var st := Sfx.load_stream(path)
	if st == null:
		return
	Sfx.set_loop(st)
	var tw := create_tween()
	if music.playing:
		tw.tween_property(music, "volume_db", -40.0, 1.2)
	tw.tween_callback(func() -> void:
		music.stream = st
		music.volume_db = -40.0
		music.play())
	tw.tween_property(music, "volume_db", -9.0 if key != "action" else -11.0, 2.0)


# ---- input --------------------------------------------------------------------------------------------------------

func _setup_input() -> void:
	var keys := {
		"move_f": [KEY_W], "move_b": [KEY_S], "move_l": [KEY_A], "move_r": [KEY_D],
		"chain": [KEY_SPACE], "book": [KEY_K, KEY_TAB], "menu": [KEY_ESCAPE], "free_mouse": [KEY_ALT],
		"slot_3": [KEY_Q], "slot_4": [KEY_E], "slot_5": [KEY_R], "slot_6": [KEY_F],
		"slot_7": [KEY_1], "slot_8": [KEY_2], "slot_9": [KEY_3], "slot_10": [KEY_4], "slot_11": [KEY_5],
		"slot_12": [KEY_Z], "slot_13": [KEY_X], "slot_14": [KEY_C],
	}
	for act in keys:
		if not InputMap.has_action(act):
			InputMap.add_action(act)
		for k in keys[act]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(act, ev)
	var mouse := {"slot_0": MOUSE_BUTTON_LEFT, "slot_1": MOUSE_BUTTON_RIGHT, "slot_2": MOUSE_BUTTON_MIDDLE}
	for act in mouse:
		if not InputMap.has_action(act):
			InputMap.add_action(act)
		var ev := InputEventMouseButton.new()
		ev.button_index = mouse[act]
		InputMap.action_add_event(act, ev)
