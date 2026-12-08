extends SceneTree
func _init():
	for p in OS.get_cmdline_user_args():
		var ps: PackedScene = load(p)
		var n = ps.instantiate()
		print("== ", p)
		_walk(n, n, 0)
		n.free()
	quit()
func _walk(root, n, d):
	var extra := ""
	if n is Skeleton3D:
		var names := []
		for i in min(n.get_bone_count(), 6): names.append(n.get_bone_name(i))
		extra = " bones=%d %s" % [n.get_bone_count(), str(names)]
	if n is AnimationPlayer:
		var al = n.get_animation_list()
		extra = " anims=%s" % str(al)
		if al.size() > 0:
			var a: Animation = n.get_animation(al[0])
			var tr := []
			for t in min(a.get_track_count(), 4): tr.append(str(a.track_get_path(t)))
			extra += " len=%.2f tracks=%d %s" % [a.length, a.get_track_count(), str(tr)]
	if n is MeshInstance3D:
		extra = " aabb=%s" % str(n.get_aabb())
	if d < 6:
		print("  ".repeat(d), n.name, " (", n.get_class(), ") ", str(root.get_path_to(n)), extra)
	for c in n.get_children(): _walk(root, c, d + 1)
