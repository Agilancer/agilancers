"""Cloth rig for the four armour sets: run inside Blender (Blender MCP: exec(open(this).read())).

The Tripo auto-rig skinned the tabards, skirts and robe hems to both thighs and both shins, so every step stretched
the cloth into a web between the legs. This gives each hanging piece its own bone chains, hung from the hips, and
moves the cloth's weights onto them; the game drapes those chains (gravity, the legs pushing them out of the way,
a little swing: scripts/cloth_drape.gd).

  pieces:  a narrow strip (a tabard) gets one chain down its middle; a wide piece (a skirt, a robe hem) shares a
           ring of chains round the waist, one every 45 degrees where there is cloth, weights blended between the
           two nearest chains by angle so the cloth folds rather than tears between them
  chains:  3 bones from the hip line (the thighs' pivot) to the hem, each joint on the cloth's own surface
  weights: down the chain by height (tent between bone centres), the top 12% eased into the hips so the waistband
           stays put; above the hip line the listed pieces lose their leg weights to the hips (belts, waistbands)

Then the original .glb is patched in place, not re-exported: new joint nodes under the hips, the skin's joints and
inverse binds extended, JOINTS_0/WEIGHTS_0 replaced on the cloth meshes only. Everything else (the bones' rest
orientations the retargeted animations depend on, materials, textures, node names) stays byte-for-byte.

  build(k)            bones + vertex groups in the Blender scene of armour set k (for looking at, posing)
  patch_glb(k, out)   writes the patched .glb
  radii(k)            the legs' collision radii (thigh, knee, shin) in model units, for the drape
"""
import bpy, bmesh, json, math, struct
import numpy as np
from mathutils import Vector, Matrix, Quaternion
from mathutils.geometry import intersect_point_line

ROOT = r"F:\AGILANCER GAME CLAUDE"
SETS = {
	1: dict(scene="Armor_Inspect", full=["tripo_part_1", "tripo_part_11"], partial=[], belt=["tripo_part_13"]),
	2: dict(scene="Armor_2", full=["tripo_part_0", "tripo_part_3", "tripo_part_9", "tripo_part_10"], partial=[], belt=[]),
	3: dict(scene="Armor_3", full=["tripo_part_0"], partial=["tripo_part_5"], belt=[]),
	4: dict(scene="Armor_4", full=["tripo_part_1", "tripo_part_2"], partial=[], belt=[]),
}
LEFT = ("LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase", "LeftToe_End")
RIGHT = ("RightUpLeg", "RightLeg", "RightFoot", "RightToeBase", "RightToe_End")
N_BONES = 3
RING = [("F", 0), ("FL", 45), ("L", 90), ("BL", 135), ("B", 180), ("BR", -135), ("R", -90), ("FR", -45)]
HIPS_EASE = 0.12


def base(n):
	return n.split(".")[0]


def scene_parts(k):
	sc = bpy.data.scenes[SETS[k]["scene"]]
	arm = next(o for o in sc.objects if o.type == 'ARMATURE')
	meshes = {base(o.name): o for o in sc.objects if o.type == 'MESH' and o.vertex_groups}
	return sc, arm, meshes


def bone_head(arm, n):
	return arm.matrix_world @ arm.data.bones["mixamorig:" + n].head_local


def frame(arm):
	hip_z = (bone_head(arm, "LeftUpLeg").z + bone_head(arm, "RightUpLeg").z) * 0.5
	c = bone_head(arm, "Hips")
	return hip_z, Vector((c.x, c.y))


def angle(p, c):
	# 0 = his front (-Y), +90 = his left (+X), +-180 = his back
	return math.degrees(math.atan2(p.x - c.x, -(p.y - c.y)))


def adiff(a, b):
	return (a - b + 180.0) % 360.0 - 180.0


def islands(o):
	bm = bmesh.new()
	bm.from_mesh(o.data)
	bm.verts.ensure_lookup_table()
	seen = set()
	out = []
	for v in bm.verts:
		if v.index in seen:
			continue
		stack = [v]
		seen.add(v.index)
		comp = []
		while stack:
			x = stack.pop()
			comp.append(x.index)
			for e in x.link_edges:
				y = e.other_vert(x)
				if y.index not in seen:
					seen.add(y.index)
					stack.append(y)
		out.append(comp)
	bm.free()
	return out


def leg_sums(o, v):
	names = {g.index: base(g.name).replace("mixamorig:", "") for g in o.vertex_groups}
	l = r = 0.0
	for g in v.groups:
		n = names[g.group]
		if n in LEFT:
			l += g.weight
		elif n in RIGHT:
			r += g.weight
	return l, r


def cloth_verts(k):
	"""{mesh base name: [vertex indices]} of the hanging cloth below the hip line"""
	sc, arm, meshes = scene_parts(k)
	hip_z, c = frame(arm)
	out = {}
	for n in SETS[k]["full"]:
		o = meshes[n]
		mw = o.matrix_world
		out[n] = [v.index for v in o.data.vertices if (mw @ v.co).z < hip_z]
	for n in SETS[k]["partial"]:
		o = meshes[n]
		mw = o.matrix_world
		sel = []
		for comp in islands(o):
			below = [i for i in comp if (mw @ o.data.vertices[i].co).z < hip_z]
			if len(below) < 20:
				continue
			both = 0
			for i in below:
				l, r = leg_sums(o, o.data.vertices[i])
				both += (l > 0.1 and r > 0.1)
			if both / len(below) > 0.3:
				sel += below
		out[n] = sel
	return out


def plan(k):
	"""the chains: [{name, piece, angle, joints:[Vector x4]}], and which piece each cloth mesh belongs to"""
	sc, arm, meshes = scene_parts(k)
	hip_z, c = frame(arm)
	cv = cloth_verts(k)
	pieces = {}
	ring_pts = []
	for n, idx in cv.items():
		if not idx:
			continue
		mw = meshes[n].matrix_world
		pts = [mw @ meshes[n].data.vertices[i].co for i in idx]
		angs = sorted(angle(p, c) for p in pts)
		# circular span: 360 minus the widest empty gap
		gaps = [angs[i + 1] - angs[i] for i in range(len(angs) - 1)] + [angs[0] + 360.0 - angs[-1]]
		span = 360.0 - max(gaps)
		if span < 100.0:
			mean = math.degrees(math.atan2(sum(math.sin(math.radians(a)) for a in angs), sum(math.cos(math.radians(a)) for a in angs)))
			pieces[n] = ("strip", mean, pts)
		else:
			pieces[n] = ("ring", None, pts)
			ring_pts += pts
	chains = []

	def chain(name, pts):
		zs = sorted(p.z for p in pts)
		z3 = zs[max(0, int(len(zs) * 0.02))]
		joints = []
		prev = None
		for kk in range(N_BONES + 1):
			z = hip_z + (z3 - hip_z) * kk / N_BONES
			if kk == 0:
				band = [p for p in pts if p.z > zs[-1] - 0.06]
			elif kk == N_BONES:
				band = [p for p in pts if p.z < z3 + 0.05]
			else:
				band = [p for p in pts if abs(p.z - z) < 0.04]
			if band:
				xy = sum((Vector((p.x, p.y)) for p in band), Vector((0.0, 0.0))) / len(band)
			else:
				xy = prev
			prev = xy
			joints.append(Vector((xy.x, xy.y, z)))
		return dict(name=name, joints=joints)

	for n, (kind, mean, pts) in pieces.items():
		if kind == "strip":
			tag = min(RING, key=lambda r: abs(adiff(mean, r[1])))[0]
			ch = chain("Tab" + tag, pts)
			ch.update(piece=n, angle=mean)
			chains.append(ch)
	for tag, a in RING:
		sec = [p for p in ring_pts if abs(adiff(angle(p, c), a)) <= 22.5]
		if len(sec) >= 60:
			ch = chain(tag, sec)
			ch.update(piece="ring", angle=a)
			chains.append(ch)
	return chains, pieces, cv


def bone_names(ch):
	return ["Cloth_%s%d" % (ch["name"], i + 1) for i in range(N_BONES)]


def weights_for(p, chains_here, hip_z, c):
	"""{bone name: weight} of a cloth vertex at world p, given the chains its piece hangs from"""
	if len(chains_here) == 1:
		cw = [(chains_here[0], 1.0)]
	else:
		a = angle(p, c)
		cw = [(ch, max(0.0, 1.0 - abs(adiff(a, ch["angle"])) / 45.0)) for ch in chains_here]
		cw = [x for x in cw if x[1] > 0.0]
		if not cw:
			cw = [(min(chains_here, key=lambda ch: abs(adiff(a, ch["angle"]))), 1.0)]
		s = sum(w for _, w in cw)
		cw = [(ch, w / s) for ch, w in cw]
	out = {}
	h_total = 0.0
	for ch, w in cw:
		j = ch["joints"]
		z0, z3 = j[0].z, j[-1].z
		u = min(1.0, max(0.0, (z0 - p.z) / max(0.01, z0 - z3)))
		t = []
		for kk in range(N_BONES):
			cc = (kk + 0.5) / N_BONES
			if (kk == 0 and u < cc) or (kk == N_BONES - 1 and u > cc):
				t.append(1.0)
			else:
				t.append(max(0.0, 1.0 - abs(u - cc) * N_BONES))
		st = sum(t)
		h = min(1.0, max(0.0, 1.0 - u / HIPS_EASE))
		h_total += h * w
		for kk, n in enumerate(bone_names(ch)):
			if t[kk] > 0.0:
				out[n] = out.get(n, 0.0) + w * (1.0 - h) * t[kk] / st
	if h_total > 0.0:
		out["mixamorig:Hips"] = h_total
	top = sorted(out.items(), key=lambda x: -x[1])[:4]
	s = sum(w for _, w in top)
	return {n: w / s for n, w in top}


def compute(k):
	"""{mesh base name: {vertex index: {group name: weight}}} for every vertex whose weights change"""
	sc, arm, meshes = scene_parts(k)
	hip_z, c = frame(arm)
	chains, pieces, cv = plan(k)
	ring = [ch for ch in chains if ch["piece"] == "ring"]
	out = {}
	for n in set(SETS[k]["full"]) | set(SETS[k]["partial"]) | set(SETS[k]["belt"]):
		o = meshes[n]
		mw = o.matrix_world
		names = {g.index: g.name for g in o.vertex_groups}
		res = {}
		cloth = set(cv.get(n, []))
		here = [ch for ch in chains if ch["piece"] == n] if n in pieces and pieces[n][0] == "strip" else ring
		for v in o.data.vertices:
			p = mw @ v.co
			if v.index in cloth and here:
				res[v.index] = weights_for(p, here, hip_z, c)
			elif p.z >= hip_z or n in SETS[k]["belt"]:
				# above the hip line (or a belt): the legs' share goes to the hips
				w = {}
				moved = False
				for g in v.groups:
					gn = names[g.group]
					if base(gn).replace("mixamorig:", "") in LEFT + RIGHT and p.z >= hip_z - 0.02:
						w["mixamorig:Hips"] = w.get("mixamorig:Hips", 0.0) + g.weight
						moved = True
					else:
						w[gn] = w.get(gn, 0.0) + g.weight
				if moved:
					top = sorted(w.items(), key=lambda x: -x[1])[:4]
					s = sum(x for _, x in top)
					res[v.index] = {a: b / s for a, b in top}
		out[n] = res
	return chains, out


def build(k):
	"""bones and vertex groups in Blender, for looking at and posing"""
	sc, arm, meshes = scene_parts(k)
	chains, out = compute(k)
	bpy.context.window.scene = sc
	for o in bpy.context.view_layer.objects:
		o.select_set(False)
	bpy.context.view_layer.objects.active = arm
	arm.hide_set(False)
	bpy.ops.object.mode_set(mode='EDIT')
	eb = arm.data.edit_bones
	for b in [b for b in eb if b.name.startswith("Cloth_")]:
		eb.remove(b)
	inv = arm.matrix_world.inverted()
	for ch in chains:
		parent = eb["mixamorig:Hips"]
		for i, n in enumerate(bone_names(ch)):
			b = eb.new(n)
			b.head = inv @ ch["joints"][i]
			b.tail = inv @ ch["joints"][i + 1]
			b.roll = 0.0
			b.parent = parent
			b.use_connect = i > 0
			b.use_deform = True
			parent = b
	bpy.ops.object.mode_set(mode='OBJECT')
	for n, res in out.items():
		o = meshes[n]
		for g in list(o.vertex_groups):
			if g.name.startswith("Cloth_"):
				o.vertex_groups.remove(g)
		for vi, w in res.items():
			for g in list(o.data.vertices[vi].groups):
				o.vertex_groups[g.group].remove([vi])
			for gn, x in w.items():
				vg = o.vertex_groups.get(gn) or o.vertex_groups.new(name=gn)
				vg.add([vi], x, 'REPLACE')
	return chains


def fresh(k, src):
	"""the set's scene re-imported from an untouched .glb (the cloth choice reads the original leg weights)"""
	name = SETS[k]["scene"]
	old = bpy.data.scenes.get(name)
	if old:
		for o in list(old.objects):
			bpy.data.objects.remove(o, do_unlink=True)
		bpy.data.scenes.remove(old)
	sc = bpy.data.scenes.new(name)
	bpy.context.window.scene = sc
	bpy.ops.import_scene.gltf(filepath=src)
	for o in sc.objects:
		if o.type == 'MESH' and not o.vertex_groups:
			o.hide_set(True)
	return sc


def run_all(orig_dir, out_dir=ROOT + r"\assets\hero"):
	"""every set: a clean import, the patched .glb, then the bones in Blender to look at; returns the leg radii"""
	rad = {}
	for k in SETS:
		src = orig_dir + r"\lancer_%d.glb" % k
		fresh(k, src)
		rad[k] = radii(k)
		patch_glb(k, out_dir + r"\lancer_%d.glb" % k, src)
		build(k)
	return rad


# ---- the leg radii for the drape ------------------------------------------------------------------------------------
def radii(k):
	"""per leg segment, the 90th percentile distance of the armour rigidly on it (model units, the glTF's own)"""
	sc, arm, meshes = scene_parts(k)
	cloth = cloth_verts(k)
	segs = {}
	for s in ("Left", "Right"):
		segs[s + "UpLeg"] = (bone_head(arm, s + "UpLeg"), bone_head(arm, s + "Leg"))
		segs[s + "Leg"] = (bone_head(arm, s + "Leg"), bone_head(arm, s + "Foot"))
	d = {"UpLeg": [], "Leg": []}
	for n, o in meshes.items():
		skip = set(cloth.get(n, []))
		names = {g.index: base(g.name).replace("mixamorig:", "") for g in o.vertex_groups}
		mw = o.matrix_world
		for v in o.data.vertices:
			if v.index in skip:
				continue
			best = max(v.groups, key=lambda g: g.weight, default=None)
			if best is None or best.weight < 0.6:
				continue
			bn = names[best.group]
			if bn not in segs:
				continue
			a, b = segs[bn]
			p = mw @ v.co
			q, t = intersect_point_line(p, a, b)
			if 0.05 < t < 0.95:
				d["UpLeg" if "Up" in bn else "Leg"].append((p - q).length)
	return {kk: float(np.percentile(v, 90)) for kk, v in d.items()}


# ---- the .glb patch ---------------------------------------------------------------------------------------------------
def _read_glb(path):
	b = open(path, "rb").read()
	n = struct.unpack_from("<I", b, 12)[0]
	j = json.loads(b[20:20 + n])
	m = struct.unpack_from("<I", b, 20 + n)[0]
	binb = bytearray(b[20 + n + 8:20 + n + 8 + m])
	return j, binb


def _write_glb(path, j, binb):
	js = json.dumps(j, separators=(",", ":")).encode()
	js += b" " * ((4 - len(js) % 4) % 4)
	binb = bytes(binb) + b"\0" * ((4 - len(binb) % 4) % 4)
	total = 12 + 8 + len(js) + 8 + len(binb)
	with open(path, "wb") as f:
		f.write(struct.pack("<III", 0x46546C67, 2, total))
		f.write(struct.pack("<II", len(js), 0x4E4F534A))
		f.write(js)
		f.write(struct.pack("<II", len(binb), 0x004E4942))
		f.write(binb)


def _acc(j, binb, i):
	a = j["accessors"][i]
	bv = j["bufferViews"][a["bufferView"]]
	dt = {5126: np.float32, 5123: np.uint16, 5121: np.uint8, 5125: np.uint32}[a["componentType"]]
	nc = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
	assert "byteStride" not in bv or bv["byteStride"] == np.dtype(dt).itemsize * nc
	off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
	return np.frombuffer(bytes(binb[off:off + a["count"] * nc * np.dtype(dt).itemsize]), dtype=dt).reshape(a["count"], nc).copy()


def _add(j, binb, arr, ctype, atype, target=None):
	while len(binb) % 4:
		binb.append(0)
	off = len(binb)
	raw = arr.tobytes()
	binb.extend(raw)
	bv = {"buffer": 0, "byteOffset": off, "byteLength": len(raw)}
	if target:
		bv["target"] = target
	j["bufferViews"].append(bv)
	a = {"bufferView": len(j["bufferViews"]) - 1, "componentType": ctype, "count": int(arr.shape[0]), "type": atype}
	j["accessors"].append(a)
	return len(j["accessors"]) - 1


def _local(nd):
	if "matrix" in nd:
		return Matrix([nd["matrix"][i::4] for i in range(4)])
	t = Vector(nd.get("translation", [0, 0, 0]))
	r = nd.get("rotation", [0, 0, 0, 1])
	s = nd.get("scale", [1, 1, 1])
	m = Quaternion((r[3], r[0], r[1], r[2])).to_matrix().to_4x4()
	for i in range(3):
		m.col[i] *= s[i]
	m.translation = t
	return m


def G(p):
	"""Blender world -> glTF (Y up, his front +Z)"""
	return Vector((p.x, p.z, -p.y))


def patch_glb(k, out_path, src_path=None):
	src_path = src_path or ROOT + r"\assets\hero\lancer_%d.glb" % k
	sc, arm, meshes = scene_parts(k)
	chains, out = compute(k)
	j, binb = _read_glb(src_path)
	nodes = j["nodes"]
	parent = {}
	for i, nd in enumerate(nodes):
		for ch in nd.get("children", []):
			parent[ch] = i
	world = {}

	def W(i):
		if i not in world:
			world[i] = (W(parent[i]) @ _local(nodes[i])) if i in parent else _local(nodes[i])
		return world[i]

	by_name = {nd.get("name"): i for i, nd in enumerate(nodes)}
	hips = by_name["mixamorig:Hips"]
	skin = j["skins"][0]
	ibm = _acc(j, binb, skin["inverseBindMatrices"])
	# the spaces: Blender's world is the glTF world (G), and the binds (and the mesh vertices) are in the armature
	# node's space, under the root's turn: ibm = world(joint)^-1 @ world(armature)
	hw = W(hips)
	WA = W(parent[hips])
	bh = bone_head(arm, "Hips")
	err = (G(bh) - hw.translation).length
	jl = skin["joints"].index(hips)
	ibm_h = Matrix([list(ibm[jl][r::4]) for r in range(4)])
	err_ibm = max(abs(x) for row in (ibm_h - hw.inverted() @ WA) for x in row)
	print("hips: blender vs glb %.2e, ibm*world - I %.2e" % (err, err_ibm))
	assert err < 1e-3 and err_ibm < 1e-3
	# new joint nodes
	new_ibm = []
	name_to_joint = {nodes[n].get("name"): i for i, n in enumerate(skin["joints"])}
	for ch in chains:
		par = hips
		for i, bn in enumerate(bone_names(ch)):
			h = G(ch["joints"][i])
			t = G(ch["joints"][i + 1])
			y = (t - h).normalized()
			x = y.cross(Vector((0, 0, 1)))
			if x.length < 1e-4:
				x = Vector((1, 0, 0))
			x.normalize()
			z = x.cross(y).normalized()
			wm = Matrix.Identity(4)
			wm.col[0][:3] = x
			wm.col[1][:3] = y
			wm.col[2][:3] = z
			wm.translation = h
			lm = W(par).inverted() @ wm
			tr, rq, scl = lm.decompose()
			nd = {"name": bn, "translation": list(tr), "rotation": [rq.x, rq.y, rq.z, rq.w]}
			if max(abs(s - 1.0) for s in scl) > 1e-4:
				nd["scale"] = list(scl)
			nodes.append(nd)
			ni = len(nodes) - 1
			nodes[par].setdefault("children", []).append(ni)
			parent[ni] = par
			world[ni] = W(par) @ lm
			skin["joints"].append(ni)
			name_to_joint[bn] = len(skin["joints"]) - 1
			iw = world[ni].inverted() @ WA
			new_ibm.append([iw[r][c] for c in range(4) for r in range(4)])
			par = ni
	all_ibm = np.vstack([ibm, np.array(new_ibm, dtype=np.float32)]).astype(np.float32)
	skin["inverseBindMatrices"] = _add(j, binb, all_ibm, 5126, "MAT4")
	# weights
	node_of_mesh = {nd.get("name"): nd for nd in nodes if "mesh" in nd}
	for n, res in out.items():
		if not res:
			continue
		nd = node_of_mesh[n]
		prim = j["meshes"][nd["mesh"]]["primitives"]
		assert len(prim) == 1
		attr = prim[0]["attributes"]
		pos = _acc(j, binb, attr["POSITION"])
		jo = _acc(j, binb, attr["JOINTS_0"]).astype(np.uint16)
		we = _acc(j, binb, attr["WEIGHTS_0"]).astype(np.float32)
		o = meshes[n]
		mw = o.matrix_world
		# the importer keeps the vertex order: check it
		vs = np.array([list(G(mw @ v.co)) for v in o.data.vertices], dtype=np.float32)
		assert vs.shape == pos.shape, (n, vs.shape, pos.shape)
		wa = np.array(WA, dtype=np.float64)
		pw = pos @ wa[:3, :3].T + wa[:3, 3]
		d = float(np.abs(vs - pw).max())
		assert d < 1e-3, (n, d)
		for vi, w in res.items():
			items = sorted(w.items(), key=lambda x: -x[1])[:4]
			jo[vi] = 0
			we[vi] = 0.0
			for s, (gn, x) in enumerate(items):
				jo[vi, s] = name_to_joint[gn]
				we[vi, s] = x
		attr["JOINTS_0"] = _add(j, binb, jo, 5123, "VEC4", 34962)
		attr["WEIGHTS_0"] = _add(j, binb, we, 5126, "VEC4", 34962)
		print("  %s: %d vertices reweighted (pos check %.1e)" % (n, len(res), d))
	j["buffers"][0]["byteLength"] = len(binb)
	_write_glb(out_path, j, binb)
	return [bn for ch in chains for bn in bone_names(ch)]
