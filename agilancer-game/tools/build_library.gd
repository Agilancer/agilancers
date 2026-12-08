## Builds assets/anims/lancer_lib.res from the Mixamo sword & shield pack (retargeted on import to the humanoid
## profile) and the custom Blender clips in assets/anims/custom. Horizontal hip travel is stripped (the game moves the
## body); the travel is printed so locomotion speeds can match the feet.
## Run: godot --headless --path . --script res://tools/build_library.gd
extends SceneTree

const MIX := "res://assets/anims/mixamo/"
# game name -> [file, loop, keep_root_xz]
const CLIPS := {
	"idle": ["sword and shield idle.fbx", true],
	"idle2": ["sword and shield idle (2).fbx", true],
	"idle3": ["sword and shield idle (3).fbx", true],
	"idle4": ["sword and shield idle (4).fbx", true],
	"walk": ["sword and shield walk.fbx", true],
	"walk2": ["sword and shield walk (2).fbx", true],
	"run": ["sword and shield run.fbx", true],
	"run2": ["sword and shield run (2).fbx", true],
	"strafe": ["sword and shield strafe.fbx", true],
	"strafe2": ["sword and shield strafe (2).fbx", true],
	"strafe3": ["sword and shield strafe (3).fbx", true],
	"strafe4": ["sword and shield strafe (4).fbx", true],
	"turn180": ["sword and shield 180 turn.fbx", false],
	"turn180b": ["sword and shield 180 turn (2).fbx", false],
	"turn": ["sword and shield turn.fbx", false],
	"turn2": ["sword and shield turn (2).fbx", false],
	"slash": ["sword and shield slash.fbx", false],
	"slash2": ["sword and shield slash (2).fbx", false],
	"slash3": ["sword and shield slash (3).fbx", false],
	"slash4": ["sword and shield slash (4).fbx", false],
	"slash5": ["sword and shield slash (5).fbx", false],
	"attack": ["sword and shield attack.fbx", false],
	"attack2": ["sword and shield attack (2).fbx", false],
	"attack3": ["sword and shield attack (3).fbx", false],
	"attack4": ["sword and shield attack (4).fbx", false],
	"block": ["sword and shield block.fbx", false],
	"block2": ["sword and shield block (2).fbx", false],
	"block_idle": ["sword and shield block idle.fbx", true],
	"impact": ["sword and shield impact.fbx", false],
	"impact2": ["sword and shield impact (2).fbx", false],
	"impact3": ["sword and shield impact (3).fbx", false],
	"crouch": ["sword and shield crouch.fbx", false],
	"crouching": ["sword and shield crouching.fbx", true],
	"crouching2": ["sword and shield crouching (2).fbx", true],
	"crouching3": ["sword and shield crouching (3).fbx", true],
	"crouch_idle": ["sword and shield crouch idle.fbx", true],
	"crouch_block": ["sword and shield crouch block.fbx", false],
	"crouch_block2": ["sword and shield crouch block (2).fbx", false],
	"crouch_block_idle": ["sword and shield crouch block idle.fbx", true],
	"kick": ["sword and shield kick.fbx", false],
	"cast": ["sword and shield casting.fbx", false],
	"cast2": ["sword and shield casting (2).fbx", false],
	"power_up": ["sword and shield power up.fbx", false],
	"death": ["sword and shield death.fbx", false],
	"death2": ["sword and shield death (2).fbx", false],
	"jump": ["sword and shield jump.fbx", false],
	"jump2": ["sword and shield jump (2).fbx", false],
	"sheath": ["sheath sword 1.fbx", false],
	"sheath2": ["sheath sword 2.fbx", false],
}

func _init() -> void:
	var lib := AnimationLibrary.new()
	var report := {}
	for name in CLIPS:
		var spec: Array = CLIPS[name]
		var a := _load_anim(MIX + spec[0])
		if a == null:
			push_error("no animation in " + spec[0])
			continue
		a.loop_mode = Animation.LOOP_LINEAR if spec[1] else Animation.LOOP_NONE
		report[name] = _strip_root(a)
		lib.add_animation(name, a)
	# the second set (unarmed locomotion, drawing from the back, shouts, leaps and heavy blows): one clip per file,
	# named after the file
	var d2 := DirAccess.open("res://assets/anims/mixamo2")
	if d2:
		for f in d2.get_files():
			if not f.ends_with(".fbx"):
				continue
			var nm := f.get_basename()
			var a := _load_anim("res://assets/anims/mixamo2/" + f)
			if a == null:
				continue
			var looping := false
			for k in ["walk", "running", "run", "jogging", "idle", "standing_pose"]:
				if nm == k or nm.begins_with(k + "_") or nm.ends_with("_" + k) or nm.contains("idle") or nm.contains("walk") or nm == "running" or nm == "run" or nm == "jogging" or nm.contains("run_forward") or nm.contains("run_back"):
					looping = true
			if nm.contains("jump") or nm.contains("attack") or nm.contains("arc"):
				looping = false
			a.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE
			report["u_" + nm] = _strip_root(a)
			lib.add_animation("u_" + nm, a)
	# custom clips authored in Blender (one action per glb, or several)
	var dir := DirAccess.open("res://assets/anims/custom")
	if dir:
		for f in dir.get_files():
			if not f.ends_with(".glb"):
				continue
			var ps: PackedScene = load("res://assets/anims/custom/" + f)
			var n := ps.instantiate()
			var ap: AnimationPlayer = n.find_child("AnimationPlayer", true, false)
			if ap:
				for an in ap.get_animation_list():
					var a: Animation = ap.get_animation(an).duplicate(true)
					_retarget_paths(a)
					var nm := String(an)
					a.loop_mode = Animation.LOOP_LINEAR if nm.ends_with("_loop") else Animation.LOOP_NONE
					# authored in place: the hips' lunges and weight shifts are part of the move (the feet stay put)
					_start_at_zero(a)
					report[nm] = "len=%.2f (hips kept)" % a.length
					lib.add_animation(nm.trim_suffix("_loop"), a)
			n.free()
	var err := ResourceSaver.save(lib, "res://assets/anims/lancer_lib.res", ResourceSaver.FLAG_COMPRESS)
	print("saved library: ", err, " clips=", lib.get_animation_list().size())
	var keys := report.keys()
	keys.sort()
	for k in keys:
		print("  %-18s %s" % [k, report[k]])
	quit()

func _load_anim(path: String) -> Animation:
	var ps: PackedScene = load(path)
	if ps == null:
		return null
	var n := ps.instantiate()
	var ap: AnimationPlayer = n.find_child("AnimationPlayer", true, false)
	var a: Animation = null
	if ap and ap.get_animation_list().size() > 0:
		var pick: StringName = ap.get_animation_list()[0]
		if ap.has_animation(&"mixamo_com"):
			pick = &"mixamo_com"
		a = ap.get_animation(pick).duplicate(true)
	n.free()
	if a:
		_retarget_paths(a)
	return a

## Track paths come out as "%GeneralSkeleton:Bone" (retargeted). Keep only bone tracks of the profile skeleton.
func _retarget_paths(a: Animation) -> void:
	for t in range(a.get_track_count() - 1, -1, -1):
		var p := String(a.track_get_path(t))
		if not p.begins_with("%GeneralSkeleton:"):
			a.remove_track(t)

## Removes horizontal hip travel; returns a description: length, travel (x, z) over the clip.
## Blender writes key times from frame 1 (1/30 s in): slide every key so the clip starts at 0 and ends on its last key
## (a loop's last key repeats its first, so the wrap has no gap).
func _start_at_zero(a: Animation) -> void:
	var t0 := INF
	var t1 := 0.0
	for t in a.get_track_count():
		var n := a.track_get_key_count(t)
		if n > 0:
			t0 = minf(t0, a.track_get_key_time(t, 0))
			t1 = maxf(t1, a.track_get_key_time(t, n - 1))
	if t0 == INF:
		return
	if t0 > 0.0001:
		for t in a.get_track_count():
			for k in a.track_get_key_count(t):
				a.track_set_key_time(t, k, a.track_get_key_time(t, k) - t0)
	a.length = t1 - t0


func _strip_root(a: Animation) -> String:
	var t := a.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D)
	if t < 0:
		return "len=%.2f (no hips pos)" % a.length
	var n := a.track_get_key_count(t)
	if n == 0:
		return "len=%.2f" % a.length
	var p0: Vector3 = a.track_get_key_value(t, 0)
	var p1: Vector3 = a.track_get_key_value(t, n - 1)
	var miny := 1e9
	var maxy := -1e9
	for k in n:
		var v: Vector3 = a.track_get_key_value(t, k)
		miny = minf(miny, v.y)
		maxy = maxf(maxy, v.y)
		a.track_set_key_value(t, k, Vector3(p0.x, v.y, p0.z))
	return "len=%.2f travel=(%.2f, %.2f) y=[%.2f..%.2f]" % [a.length, p1.x - p0.x, p1.z - p0.z, miny, maxy]
