## Sound: named cues (each a set of variations), played flat or in 3D, with a little pitch spread so repeats never
## sound mechanical.
class_name Sfx
extends Node

static var _inst: Sfx
static var _cache := {}

const CUES := {
	"swing": ["sfx/sword_attack_1", "sfx/sword_attack_2", "sfx/sword_attack_3"],
	"hit": ["sfx/sword_impact_hit_1", "sfx/sword_impact_hit_2", "sfx/sword_impact_hit_3"],
	"block": ["sfx/sword_blocked_1", "sfx/sword_blocked_2", "sfx/sword_blocked_3"],
	"parry": ["sfx/sword_parry_1", "sfx/sword_parry_2", "sfx/sword_parry_3"],
	"crunch": ["sfx/crunch", "sfx/crunch_splat", "sfx/bone_snap"],
	"step": ["sfx/dirt_chain_run_1", "sfx/dirt_chain_run_2", "sfx/dirt_chain_run_3", "sfx/dirt_chain_run_4", "sfx/dirt_chain_run_5"],
	"walk": ["sfx/dirt_chain_walk_1", "sfx/dirt_chain_walk_2", "sfx/dirt_chain_walk_3", "sfx/dirt_chain_walk_4", "sfx/dirt_chain_walk_5"],
	"jump": ["sfx/dirt_chain_jump"],
	"land": ["sfx/dirt_chain_land"],
	"slam": ["sfx/rock_wall_1", "sfx/rock_wall_2"],
	"quake": ["sfx/rock_meteor_swarm_1", "sfx/rock_meteor_swarm_2"],
	"throw": ["sfx/rock_meteor_throw_1"],
	"boom": ["sfx/fireball_1", "sfx/fireball_2", "sfx/fireball_3"],
	"fire": ["sfx/firebuff_1", "sfx/firebuff_2"],
	"firespray": ["sfx/firespray_1"],
	"thunder": ["sfx/thunder_crack"],
	"magic": ["sfx/spell_impact_1", "sfx/spell_impact_2", "sfx/spell_impact_3"],
	"ice": ["sfx/ice_barrage_1", "sfx/ice_freeze_1"],
	"mine": ["sfx/mine_1", "sfx/mine_2"],
	"chain": ["sfx/keys_jingling"],
	"gate": ["sfx/gate_close"],
	"equip": ["sfx/weapon_equip", "sfx/item_equip"],
	"wave": ["sfx/wave_attack_1"],
	"torch": ["sfx/torch_attack_strike_1", "sfx/torch_impact_1"],
	"roar": ["sfx/crunch_splat"],
	"ui_ok": ["sfx/ui_confirm"], "ui_no": ["sfx/ui_cancel"], "ui_hover": ["sfx/ui_pointer"],
	"ui_open": ["sfx/ui_popup"], "ui_close": ["sfx/ui_popdown"],
}


static func ensure(parent: Node) -> void:
	if _inst == null or not is_instance_valid(_inst):
		_inst = Sfx.new()
		_inst.name = "Sfx"
		_inst.process_mode = Node.PROCESS_MODE_ALWAYS
		parent.add_child(_inst)


static func load_stream(path: String) -> AudioStream:
	if path == "":
		return null
	if _cache.has(path):
		return _cache[path]
	var st: AudioStream = null
	for ext in [".ogg", ".mp3", ".wav"]:
		if ResourceLoader.exists(path + ext):
			st = load(path + ext)
			break
	_cache[path] = st
	return st


static func set_loop(st: AudioStream) -> void:
	if st is AudioStreamMP3:
		(st as AudioStreamMP3).loop = true
	elif st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true


static func _pick(cue: String) -> AudioStream:
	var list: Array = CUES.get(cue, [cue])
	return load_stream("res://assets/audio/" + String(list[randi() % list.size()]))


static func play(cue: String, vol_db := 0.0, pitch := 1.0) -> void:
	if _inst == null:
		return
	var st := _pick(cue)
	if st == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.volume_db = vol_db
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	_inst.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


static func play_at(cue: String, at: Vector3, vol_db := 0.0, pitch := 1.0) -> void:
	if _inst == null:
		return
	var st := _pick(cue)
	if st == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.volume_db = vol_db
	p.unit_size = 8.0
	p.max_db = 3.0
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	p.attenuation_filter_cutoff_hz = 12000.0
	_inst.add_child(p)
	p.global_position = at
	p.play()
	p.finished.connect(p.queue_free)
