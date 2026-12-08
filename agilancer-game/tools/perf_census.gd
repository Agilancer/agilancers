## Windowed: what the world is made of, by triangle count, as the camera sees it at the start.
extends SceneTree
func _init() -> void:
	_run.call_deferred()
func tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		n += (idx.size() if idx != null and idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n
func _run() -> void:
	var G = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	get_root().add_child(G)
	while G.mode != 1:
		await process_frame
	var w = G.world
	var sums := {}
	var cache := {}
	for c in w.get_children():
		var key := String(c.name).rstrip("0123456789")
		var t := 0
		var inst := 1
		if c is MultiMeshInstance3D:
			var mm: MultiMesh = c.multimesh
			if not cache.has(mm.mesh):
				cache[mm.mesh] = tris(mm.mesh)
			inst = mm.instance_count
			t = cache[mm.mesh] * inst
			key += "  (mesh %d tris)" % cache[mm.mesh]
		elif c is MeshInstance3D:
			t = tris(c.mesh)
		else:
			continue
		if not sums.has(key):
			sums[key] = [0, 0, 0, c.cast_shadow]
		sums[key][0] += t
		sums[key][1] += inst
		sums[key][2] += 1
	var keys := sums.keys()
	keys.sort_custom(func(a, b): return sums[a][0] > sums[b][0])
	var total := 0
	for k in keys:
		total += sums[k][0]
		print("%9d tris  %6d inst  %4d nodes  shadow %d  %s" % [sums[k][0], sums[k][1], sums[k][2], sums[k][3], k])
	print("total ", total)
	# trees by distance from the middle
	var rings := {}
	for s in w.tree_spots:
		var r := int(Vector2(s.at.x, s.at.z).length() / 20.0) * 20
		rings[r] = rings.get(r, 0) + 1
	var rk := rings.keys()
	rk.sort()
	for r in rk:
		print("trees %3d-%3d m: %d" % [r, r + 20, rings[r]])
	# the hero and a kobold
	var cnt := func(root: Node) -> Array:
		var n := 0
		var parts := 0
		var st := [root]
		while not st.is_empty():
			var x = st.pop_back()
			for ch in x.get_children():
				st.append(ch)
			if x is MeshInstance3D and x.mesh != null:
				n += tris(x.mesh)
				parts += x.mesh.get_surface_count()
		return [n, parts]
	print("hero ", cnt.call(G.player))
	var k = load("res://scripts/kobold.gd").new()
	k.setup(0, false, 1)
	G.add_child(k)
	await process_frame
	print("kobold ", cnt.call(k))
	print("hud nodes ", G.hud.get_child_count())
	quit()
