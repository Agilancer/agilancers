extends SceneTree
func _init():
	for p in OS.get_cmdline_user_args():
		var n = (load(p) as PackedScene).instantiate()
		var ap: AnimationPlayer = n.find_child("AnimationPlayer", true, false)
		for an in ap.get_animation_list():
			var a := ap.get_animation(an)
			var tr := []
			for t in min(6, a.get_track_count()): tr.append(str(a.track_get_path(t)))
			print(p.get_file(), " ", an, " len=", a.length, " tracks=", a.get_track_count(), " ", tr)
		var sk: Skeleton3D = n.find_child("*Skeleton*", true, false)
		if sk: print("  skel ", sk.name, " ", sk.get_bone_count(), " ", sk.get_bone_name(0), " ", sk.get_bone_name(1))
		n.free()
	quit()
