## The glade: a sunlit clearing in an old, dark forest, a small ruined castle on a knoll at its north edge, the
## light falling through the canopy in shafts. Everything modelled in Blender comes from assets/trees/trees.glb and
## assets/ruins/ruins.glb; the ground, grass, sky, light and air are built here.
class_name World
extends Node3D

static var inst: World

const SIZE := 220.0
const HALF := 110.0
const GRID := 220                  # 1 m cells for heights and the field maps
const CLEARING_R := 25.0           # the meadow's radius (it frays out to ~31 m)
const PLAY_R := 46.0               # the wood's inner ring: kobolds come out of the trees between the meadow and here
const FIGHT_R := 24.0              # the hero's fence: the lit meadow, where the fight stays
const RUIN_AT := Vector2(-2.0, -31.0)
const START := Vector3(0.0, 0.0, 1.0)

## The phone and browser tier's grass: about a sixth of the blades. Long grass only round the hero's feet, each clump
## twice as wide; the far sward nearer and sparser; fewer tufts and flowers, and plainer flowers.
static var grass_layers_lite := [
	{"mesh": "GrassNear", "spacing": 0.27, "r_out": 9.0, "band_out": 3.0, "salt": 0, "thin": 1.9},
	{"mesh": "GrassFar", "spacing": 0.58, "r_in": 9.0, "band_in": 3.0, "r_out": 42.0, "band_out": 10.0, "salt": 100, "widen": 0.35, "thin": 2.0},
	{"mesh": "GrassTuft", "spacing": 1.76, "r_out": 30.0, "band_out": 8.0, "salt": 200, "size": 0.9, "patch_freq": 0.06, "patch_cover": 0.42, "patch_fill": 0.8},
	{"mesh": "Flower", "spacing": 0.96, "r_out": 26.0, "band_out": 8.0, "salt": 300, "size": 1.6, "patch_freq": 0.07, "patch_cover": 0.4, "patch_fill": 0.7, "lod": 0.4},
]

static var grass_layers := [
	{"mesh": "GrassNear", "spacing": 0.16, "r_out": 22.0, "band_out": 6.0, "salt": 0},
	{"mesh": "GrassFar", "spacing": 0.34, "r_in": 22.0, "band_in": 6.0, "r_out": 62.0, "band_out": 12.0, "salt": 100, "widen": 0.35},
	{"mesh": "GrassTuft", "spacing": 1.1, "r_out": 42.0, "band_out": 8.0, "salt": 200, "size": 0.9, "patch_freq": 0.06, "patch_cover": 0.42, "patch_fill": 0.8},
	{"mesh": "Flower", "spacing": 0.6, "r_out": 34.0, "band_out": 8.0, "salt": 300, "size": 1.6, "patch_freq": 0.07, "patch_cover": 0.4, "patch_fill": 0.7},
]

var heights := PackedFloat32Array()
var meadow := PackedFloat32Array()
var worn := PackedFloat32Array()
var ruin_ground := PackedFloat32Array()
var h_min := 0.0
var h_max := 1.0
var sun: DirectionalLight3D
var env: Environment
var world_env: WorldEnvironment
var terrain_mat: ShaderMaterial
var grass_mats: Array[ShaderMaterial] = []
var tree_spots: Array = []         # [{at: Vector3, r: trunk radius}]
var blockers: Array = []           # circles that block movement and spawning: [Vector2 at, float r]
var motes: GPUParticles3D
var tree_kinds := {}               # kind -> {part: Mesh}, from trees.glb

var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	inst = self


static var _lite_shaders := {}

## A world shader. The phone and browser tier (Game.lite) gets the same shader built with LITE defined: fewer
## pictures and far less noise a pixel (see each shader).
static func shader(path: String) -> Shader:
	var base: Shader = load(path)
	if not Game.lite:
		return base
	if not _lite_shaders.has(path):
		var code := base.code
		var nl := code.find("
", code.find("shader_type"))
		var sh := Shader.new()
		sh.code = code.substr(0, nl + 1) + "#define LITE
" + code.substr(nl + 1)
		_lite_shaders[path] = sh
	return _lite_shaders[path]


static var _lod_cache := {}

## One of a mesh's own lower-detail versions (the importer makes a ladder of them): the one whose triangle count
## is nearest to `share` of the whole. MultiMeshes never pick these for themselves, so the phone tier's trees are
## handed them outright.
static func lod_mesh(mesh: Mesh, share: float) -> Mesh:
	var key := [mesh, share]
	if _lod_cache.has(key):
		return _lod_cache[key]
	var out := ArrayMesh.new()
	var changed := false
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var d: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), si)
		var full: int = d.get("index_count", 0)
		var wide: bool = int(d.get("vertex_count", 0)) > 65535
		var best: PackedByteArray
		var best_err := absf(1.0 - share)
		for l in d.get("lods", []):
			var bytes: PackedByteArray = l.index_data
			var err := absf(float(bytes.size() / (4 if wide else 2)) / maxf(1.0, full) - share)
			if err < best_err:
				best_err = err
				best = bytes
		if not best.is_empty():
			var idx := PackedInt32Array()
			if wide:
				idx = best.to_int32_array()
			else:
				idx.resize(best.size() / 2)
				for k in idx.size():
					idx[k] = best.decode_u16(k * 2)
			arr[Mesh.ARRAY_INDEX] = idx
			changed = true
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var res: Mesh = out if changed else mesh
	_lod_cache[key] = res
	return res


## A crown of leaf cards with every other card left out and the rest drawn larger: far crowns in the phone tier.
static func thin_cards(mesh: Mesh, grow := 1.32) -> Mesh:
	var key := [mesh, "thin"]
	if _lod_cache.has(key):
		return _lod_cache[key]
	var out := ArrayMesh.new()
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		# cards are the mesh's separate pieces: join vertices that share a triangle
		var parent := PackedInt32Array()
		parent.resize(verts.size())
		for k in verts.size():
			parent[k] = k
		for t in range(0, idx.size(), 3):
			for e in 2:
				var a := idx[t + e]
				var b := idx[t + e + 1]
				while parent[a] != a:
					parent[a] = parent[parent[a]]
					a = parent[a]
				while parent[b] != b:
					parent[b] = parent[parent[b]]
					b = parent[b]
				if a != b:
					parent[maxi(a, b)] = mini(a, b)
		var root := PackedInt32Array()
		root.resize(verts.size())
		var sum := {}
		var cnt := {}
		for k in verts.size():
			var r := k
			while parent[r] != r:
				r = parent[r]
			root[k] = r
			sum[r] = sum.get(r, Vector3.ZERO) + verts[k]
			cnt[r] = cnt.get(r, 0) + 1
		var keep := {}
		var order := sum.keys()
		order.sort()
		for k in order.size():
			if k % 2 == 0:
				keep[order[k]] = sum[order[k]] / float(cnt[order[k]])
		for k in verts.size():
			if keep.has(root[k]):
				var c: Vector3 = keep[root[k]]
				verts[k] = c + (verts[k] - c) * grow
		var kept := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if keep.has(root[idx[t]]):
				kept.append(idx[t])
				kept.append(idx[t + 1])
				kept.append(idx[t + 2])
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_lod_cache[key] = out
	return out


## Builds the whole place. Yields between stages so the loading screen can draw (progress 0..1 via callback).
func build(progress: Callable = Callable()) -> void:
	_rng.seed = 20261207
	_noise.seed = 4242
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.012
	_noise.fractal_octaves = 4
	_detail.seed = 77
	_detail.frequency = 0.06
	_step(progress, 0.02, "Raising the land")
	_build_heights()
	_lap("heights")
	_build_terrain()
	_lap("terrain built")
	await _yield()
	_lap("first frames")
	_step(progress, 0.12, "Kindling the sun")
	_build_environment()
	await _yield()
	_step(progress, 0.2, "Planting the old wood")
	_build_trees()
	await _yield()
	_build_undergrowth()
	await _yield()
	_step(progress, 0.45, "Laying the fallen stones")
	_build_ruins()
	await _yield()
	_step(progress, 0.6, "Sowing the grass")
	_build_grass()
	await _yield()
	_step(progress, 0.75, "Stirring the air")
	_build_air()
	_build_fence()
	await _yield()
	_step(progress, 0.85, "")


var _step_t := 0
var _lap_t := 0

## Load timing, printed with --steptimes: where the wait goes.
func _lap(what: String) -> void:
	var now := Time.get_ticks_msec()
	if OS.get_cmdline_user_args().has("--steptimes"):
		print("  lap %s: %d ms" % [what, now - (_lap_t if _lap_t > 0 else _step_t)])
	_lap_t = now


func _step(cb: Callable, p: float, label: String) -> void:
	var now := Time.get_ticks_msec()
	if _step_t > 0 and OS.get_cmdline_user_args().has("--steptimes"):
		print("world step took %d ms, next: %s" % [now - _step_t, label])
	_step_t = now
	if cb.is_valid():
		cb.call(p, label)


func _yield() -> void:
	if is_inside_tree():
		await get_tree().process_frame


# ---- the land ----------------------------------------------------------------------------------------------------------

func _idx(i: int, j: int) -> int:
	return j * (GRID + 1) + i


## Height of the ground before smoothing, at world (x, z).
var _knoll_h := NAN

func _raw(x: float, z: float) -> float:
	var dk0 := Vector2(x, z).distance_to(RUIN_AT)
	if dk0 < 18.0:
		# the castle stands on a levelled top
		if is_nan(_knoll_h):
			_knoll_h = INF
			_knoll_h = _raw(RUIN_AT.x, RUIN_AT.y)
		if _knoll_h != INF:
			return lerpf(_raw_land(x, z), _knoll_h, 1.0 - smoothstep(13.0, 18.0, dk0))
	return _raw_land(x, z)


func _raw_land(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var h := _noise.get_noise_2d(x, z) * 1.6 + _detail.get_noise_2d(x, z) * 0.18
	# the glade is a shallow bowl; the forest floor climbs away from it, then hills close the sky's rim
	var bowl := smoothstep(CLEARING_R - 6.0, CLEARING_R + 26.0, r)
	h = lerpf(h * 0.25, h, bowl) + bowl * 2.2
	h += pow(clampf(r - 62.0, 0.0, 50.0) / 48.0, 2.0) * 16.0
	# the knoll under the ruins
	var dk := Vector2(x, z).distance_to(RUIN_AT)
	h += (1.0 - smoothstep(6.0, 22.0, dk)) * 1.5
	return h


func _build_heights() -> void:
	var n := GRID + 1
	heights.resize(n * n)
	meadow.resize(n * n)
	worn.resize(n * n)
	ruin_ground.resize(n * n)
	h_min = 1e9
	h_max = -1e9
	for j in n:
		for i in n:
			var x := -HALF + i
			var z := -HALF + j
			var h := _raw(x, z)
			heights[_idx(i, j)] = h
			h_min = minf(h_min, h)
			h_max = maxf(h_max, h)
			var r := Vector2(x, z).length()
			var wob := _detail.get_noise_2d(x * 0.6, z * 0.6) * 5.0 + _noise.get_noise_2d(z, x) * 4.0
			meadow[_idx(i, j)] = 1.0 - smoothstep(CLEARING_R - 4.0, CLEARING_R + 6.0, r + wob)
			# a worn track from the south through the glade to the castle gate
			var dp := _dist_to_path(Vector2(x, z))
			worn[_idx(i, j)] = (1.0 - smoothstep(0.8, 2.6, dp)) * 0.9
			var dr := Vector2(x, z).distance_to(RUIN_AT)
			ruin_ground[_idx(i, j)] = (1.0 - smoothstep(9.0, 15.0, dr + wob * 0.5)) * 0.85


const PATH := [Vector2(4, 70), Vector2(6, 40), Vector2(2, 22), Vector2(-1, 6), Vector2(-2, -12), Vector2(-2, -22)]

func _dist_to_path(p: Vector2) -> float:
	var best := 1e9
	for k in PATH.size() - 1:
		var a: Vector2 = PATH[k]
		var b: Vector2 = PATH[k + 1]
		var t := clampf((p - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a.lerp(b, t)))
	return best


## Height of the ground at world (x, z), bilinear over the 1 m grid.
func height_at(x: float, z: float) -> float:
	var fx := clampf(x + HALF, 0.0, GRID - 0.001)
	var fz := clampf(z + HALF, 0.0, GRID - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := lerpf(heights[_idx(i, j)], heights[_idx(i + 1, j)], tx)
	var b := lerpf(heights[_idx(i, j + 1)], heights[_idx(i + 1, j + 1)], tx)
	return lerpf(a, b, tz)


## True if a circle of radius r at p would overlap a trunk, rock, wall or the ruin.
func blocked(p: Vector2, r: float) -> bool:
	for b in blockers:
		if p.distance_to(b[0]) < r + b[1]:
			return true
	return false


func normal_at(x: float, z: float) -> Vector3:
	var e := 0.5
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()


func meadow_at(x: float, z: float) -> float:
	var i := clampi(int(round(x + HALF)), 0, GRID)
	var j := clampi(int(round(z + HALF)), 0, GRID)
	return meadow[_idx(i, j)]


## Every texture the world has asked for (tools/web_build.py leaves the rest out of the browser build).
static var tex_used := {}

func _tex(name: String) -> Texture2D:
	var p := "res://assets/tex/%s.webp" % name
	tex_used[name] = true
	return load(p) if ResourceLoader.exists(p) else null


func _build_terrain() -> void:
	var n := GRID + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n:
		for i in n:
			var x := -HALF + i
			var z := -HALF + j
			st.set_normal(normal_at(x, z))
			st.set_uv(Vector2(i, j) / GRID)
			st.add_vertex(Vector3(x, heights[_idx(i, j)], z))
	for j in GRID:
		for i in GRID:
			var a := _idx(i, j)
			var b := _idx(i + 1, j)
			var c := _idx(i, j + 1)
			var d := _idx(i + 1, j + 1)
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	_lap("terrain verts")
	st.generate_tangents()
	_lap("tangents")
	var mesh := st.commit()
	_lap("commit")
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = shader("res://shaders/terrain.gdshader")
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for j in n:
		for i in n:
			img.set_pixel(i, j, Color(meadow[_idx(i, j)], worn[_idx(i, j)], ruin_ground[_idx(i, j)], 1.0))
	terrain_mat.set_shader_parameter("field", ImageTexture.create_from_image(img))
	terrain_mat.set_shader_parameter("field_origin", Vector2(-HALF - 0.5, -HALF - 0.5))
	terrain_mat.set_shader_parameter("field_size", float(n))
	terrain_mat.set_shader_parameter("grass_a", _tex("grass_1_c"))
	terrain_mat.set_shader_parameter("grass_b", _tex("grass_3_c"))
	terrain_mat.set_shader_parameter("grass_n", _tex("grass_1_d"))
	terrain_mat.set_shader_parameter("loam", _tex("dirt_2_c"))
	terrain_mat.set_shader_parameter("loam_n", _tex("dirt_2_d"))
	terrain_mat.set_shader_parameter("moss", _tex("moss_1_c"))
	terrain_mat.set_shader_parameter("moss_n", _tex("moss_1_d"))
	terrain_mat.set_shader_parameter("litter", _tex("pinefloor_1_c"))
	terrain_mat.set_shader_parameter("litter_n", _tex("pinefloor_1_d"))
	terrain_mat.set_shader_parameter("stones", _tex("road_stones_c"))
	terrain_mat.set_shader_parameter("stones_n", _tex("road_stones_d"))
	_lap("terrain textures")
	mi.material_override = terrain_mat
	if Game.lite:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# collision: a height map the size of the land
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


# ---- sky, sun and air --------------------------------------------------------------------------------------------------

func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = shader("res://shaders/sky.gdshader")
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	# light that bounces under the canopy (the desktop renderer only: a phone's has none of it, and takes a little
	# more sky light and distance haze in its place)
	var full := RenderingServer.get_current_rendering_method() == "forward_plus"
	if not full:
		env.ambient_light_energy = 0.95
	env.sdfgi_enabled = full
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.2
	env.sdfgi_energy = 0.9
	env.sdfgi_bounce_feedback = 0.4
	env.sdfgi_read_sky_light = true
	env.ssao_enabled = full
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssil_enabled = full
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.ssr_enabled = full
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.2
	env.ssr_fade_out = 2.0
	# glow: the sun on armour, embers, runes
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.6
	env.glow_strength = 1.0
	env.glow_bloom = 0.06
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = 1.1
	env.glow_hdr_scale = 2.0
	env.glow_hdr_luminance_cap = 6.0
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 0.8)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.7)
	env.set_glow_level(5, 0.4)
	# the air: god rays come from the sun through the volumetric fog, distance haze from the depth fog
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.62, 0.7, 0.72)
	env.fog_light_energy = 0.9
	env.fog_sun_scatter = 0.35
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.15
	env.fog_height = 6.0
	env.fog_height_density = 0.008
	env.volumetric_fog_enabled = full
	if not full:
		# no volumetric haze on a phone: the depth fog carries the distance instead
		env.fog_density = 0.0075
		env.fog_light_color = Color(0.62, 0.7, 0.63)
		env.fog_sun_scatter = 0.5
	env.volumetric_fog_density = 0.0065
	env.volumetric_fog_albedo = Color(0.92, 0.95, 0.9)
	env.volumetric_fog_emission = Color(0.02, 0.03, 0.025)
	env.volumetric_fog_emission_energy = 1.0
	env.volumetric_fog_anisotropy = 0.62
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_detail_spread = 1.4
	env.volumetric_fog_gi_inject = 0.6
	env.volumetric_fog_ambient_inject = 0.1
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.92
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
	world_env.environment = env
	var attrs := CameraAttributesPractical.new()
	attrs.auto_exposure_enabled = false
	world_env.camera_attributes = attrs
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	# high in the north-west: the ruins stand against the light, the shafts fall across the glade toward the camera
	sun.rotation_degrees = Vector3(-32.0, 60.0, 0.0)
	sun.light_color = Color(1.0, 0.9, 0.74)
	sun.light_energy = 2.5
	sun.light_indirect_energy = 1.2
	sun.light_volumetric_fog_energy = 2.2
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.16
	sun.directional_shadow_split_3 = 0.4
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	if Game.lite:
		# a phone: one shadow map over the fight (every further split draws the wood again), smaller and less filtered
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 38.0
		sun.directional_shadow_fade_start = 0.75
		sun.shadow_blur = 0.8
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	add_child(sun)
	# a cool fill from the open sky opposite the sun: the shadow sides read blue, not grey-black
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation_degrees = Vector3(-35.0, 60.0 + 180.0, 0.0)
	fill.light_color = Color(0.55, 0.66, 0.9)
	fill.light_energy = 0.22
	fill.light_indirect_energy = 0.0
	fill.light_volumetric_fog_energy = 0.0
	fill.light_specular = 0.15
	fill.shadow_enabled = false
	add_child(fill)


## Dust and pollen hanging in the shafts of light, and fog pooled in the low forest.
func _build_air() -> void:
	motes = GPUParticles3D.new()
	motes.name = "Motes"
	motes.amount = 300 if Game.lite else 900
	motes.lifetime = 14.0
	motes.preprocess = 14.0
	motes.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 25, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(34, 7, 34)
	pm.direction = Vector3(0.3, 0.2, 0.1)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.25
	pm.gravity = Vector3(0.05, 0.01, 0.02)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.08
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.15, Color(1, 1, 1, 1))
	ramp.add_point(0.85, Color(1, 1, 1, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	motes.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.035)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.vertex_color_use_as_albedo = true
	mm.albedo_color = Color(1.0, 0.92, 0.7) * 1.6
	mm.albedo_texture = _soft_dot()
	# a mote drifting right past the lens would be a blinding ball: they fade out close to the eye
	mm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mm.distance_fade_min_distance = 0.8
	mm.distance_fade_max_distance = 3.0
	quad.material = mm
	motes.draw_pass_1 = quad
	motes.position = Vector3(0, height_at(0, 0) + 4.0, 0)
	add_child(motes)
	# ground mist in the forest ring (volumetric: the desktop renderer only)
	for k in (14 if RenderingServer.get_current_rendering_method() == "forward_plus" else 0):
		var a := TAU * k / 14.0 + _rng.randf() * 0.3
		var r := _rng.randf_range(34.0, 70.0)
		var fv := FogVolume.new()
		fv.size = Vector3(_rng.randf_range(16, 28), 3.0, _rng.randf_range(16, 28))
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		var fm := FogMaterial.new()
		fm.density = 0.035
		fm.albedo = Color(0.8, 0.86, 0.85)
		fm.edge_fade = 0.9
		fv.material = fm
		var x := cos(a) * r
		var z := sin(a) * r
		fv.position = Vector3(x, height_at(x, z) + 0.6, z)
		add_child(fv)


func _soft_dot() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t


var _grass_chunks: Array = []      # [{node, lo, hi}]: each chunk's reach about the hero, in metres
var _grass_at := Vector3.INF
var grass_density := 1.0
const GRASS_SLACK := 1.5           # how far the hero may walk before the chunks' bounds are moved after him

func follow(pos: Vector3) -> void:
	for m in grass_mats:
		m.set_shader_parameter("center", pos)
	if motes:
		motes.global_position = Vector3(pos.x, height_at(pos.x, pos.z) + 4.0, pos.z)
	if _grass_at == Vector3.INF or Vector2(pos.x - _grass_at.x, pos.z - _grass_at.z).length() > GRASS_SLACK:
		_grass_at = pos
		for c in _grass_chunks:
			(c.node as MultiMeshInstance3D).custom_aabb = AABB(Vector3(pos.x + c.lo.x, h_min - 1.0, pos.z + c.lo.y), Vector3(c.hi.x - c.lo.x, h_max - h_min + 4.0, c.hi.y - c.lo.y))


## Draws this share of the grass (the phone tier lowers it when the frame rate cannot be held).
func set_grass_density(share: float) -> void:
	grass_density = share
	for c in _grass_chunks:
		var mm: MultiMesh = (c.node as MultiMeshInstance3D).multimesh
		mm.visible_instance_count = -1 if share >= 0.999 else int(mm.instance_count * share)


# ---- the old wood -------------------------------------------------------------------------------------------------------

## Trees from assets/trees/trees.glb: each kind is a pair of meshes "<Kind>_Bark" and "<Kind>_Leaves" (plus optional
## "<Kind>_Moss"), drawn as MultiMeshes. Big oaks crowd the glade's rim, pines and smaller oaks fill the deep wood.
func _build_trees() -> void:
	var path := "res://assets/trees/trees.glb"
	var kinds := {}
	if ResourceLoader.exists(path):
		var glb: Node = (load(path) as PackedScene).instantiate()
		for mi in glb.find_children("*", "MeshInstance3D", true, false):
			var nm := String(mi.name)
			var parts := nm.split("_")
			if parts.size() < 2:
				continue
			var kind := parts[0]
			if not kinds.has(kind):
				kinds[kind] = {}
			kinds[kind][parts[1]] = (mi as MeshInstance3D).mesh
		glb.free()
	tree_kinds = kinds
	var placed := {}   # kind -> Array[Transform3D]
	var spots: Array = []
	# rim giants first, then the rest by darts with a minimum spacing
	var tries := 0
	while spots.size() < 420 and tries < 14000:
		tries += 1
		var p := Vector2(_rng.randf_range(-HALF, HALF), _rng.randf_range(-HALF, HALF))
		var r := p.length()
		if r < CLEARING_R + 3.0:
			continue
		if p.distance_to(RUIN_AT) < 15.0 or _dist_to_path(p) < 3.5 or absf(p.x) > HALF - 4 or absf(p.y) > HALF - 4:
			continue
		var near_rim := r < CLEARING_R + 14.0
		var kind := _pick_kind(r, kinds.keys())
		var trunk := 0.9 if kind.begins_with("Oak") else 0.45
		var sep := 7.5 if near_rim else 5.0
		var ok := true
		for s in spots:
			if p.distance_to(s.p) < sep * 0.5 + s.sep * 0.5:
				ok = false
				break
		if not ok:
			continue
		spots.append({"p": p, "sep": sep, "kind": kind, "trunk": trunk})
	for s in spots:
		var p: Vector2 = s.p
		var y := height_at(p.x, p.y) - 0.25
		var sc := _rng.randf_range(0.85, 1.25)
		if Vector2(p).length() < CLEARING_R + 12.0:
			sc *= 1.12
		var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * sc)
		# lean a little, as old trees do
		b = Basis(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf_range(0.0, 0.05)) * b
		var t := Transform3D(b, Vector3(p.x, y, p.y))
		if not placed.has(s.kind):
			placed[s.kind] = []
		placed[s.kind].append(t)
		tree_spots.append({"at": Vector3(p.x, y, p.y), "r": s.trunk * sc})
		if p.length() < PLAY_R + 6.0:
			blockers.append([p, s.trunk * sc + 0.4])
			_add_trunk_collider(Vector3(p.x, y, p.y), s.trunk * sc * 0.8)
	for kind in placed:
		var xs: Array = placed[kind]
		var meshes: Dictionary = kinds.get(kind, {})
		if meshes.is_empty():
			# no Blender trees yet: a stand-in so the place can be judged
			meshes = {"Bark": _standin_trunk(), "Leaves": _standin_crown()}
		for part in meshes:
			_place_chunked(kind, part, meshes[part], xs)


## Splits a kind's instances into 40 m cells, one MultiMesh each, so whole cells drop out of view and out of the
## shadow passes. Every instance gets two random numbers (INSTANCE_CUSTOM.rg) for tint and sway phase.
##
## The phone tier sorts them into three rings about the meadow first (the hero never leaves it, so a tree's ring
## never changes): the near ring keeps a sixth of each trunk's triangles, the further rings far fewer, half the
## leaf cards, larger cells (fewer things to draw) and no shadows.
func _place_chunked(kind: String, part: String, mesh: Mesh, xs: Array, max_dist := 0.0) -> void:
	var cells := {}
	for t in xs:
		var ring := 0
		var size := 40.0
		if Game.lite:
			var r := Vector2(t.origin.x, t.origin.z).length()
			ring = 0 if r < LITE_RINGS[0] else (1 if r < LITE_RINGS[1] else 2)
			# (small things, ferns, bushes and stones, go in large cells throughout: each cell is a thing to draw)
			size = 40.0 if ring == 0 and _tris(mesh) > 600 else 80.0
		var key := Vector3i(floori(t.origin.x / size), floori(t.origin.z / size), ring)
		if not cells.has(key):
			cells[key] = []
		cells[key].append(t)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind + part)
	for key in cells:
		var list: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh
		if Game.lite:
			if part == "Leaves":
				if key.z > 0 and _tris(mesh) > 1000:
					mm.mesh = thin_cards(mesh)
					if key.z > 1:
						mm.mesh = thin_cards(mm.mesh, 1.25)     # the furthest crowns: a quarter of the cards
			elif _tris(mesh) > 600:
				mm.mesh = lod_mesh(mesh, [0.15, 0.06, 0.03][key.z])
		mm.instance_count = list.size()
		for k in list.size():
			mm.set_instance_transform(k, list[k])
			mm.set_instance_custom_data(k, Color(rng.randf(), rng.randf(), 0, 0))
		var mmi := _add_multimesh(kind, part, mm)
		if key.z > 0 or (Game.lite and kind.begins_with("Fern")):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif Game.lite and _tris(mesh) > 1000:
			# a near tree's shadow is cast by a plainer copy of it (a shadow shows none of the detail)
			var sm := MultiMesh.new()
			sm.transform_format = MultiMesh.TRANSFORM_3D
			sm.use_custom_data = true
			sm.mesh = thin_cards(mesh) if part == "Leaves" else lod_mesh(mesh, 0.04)
			sm.instance_count = list.size()
			for k in list.size():
				sm.set_instance_transform(k, list[k])
				sm.set_instance_custom_data(k, mm.get_instance_custom_data(k))
			var shadow := _add_multimesh(kind, part, sm)
			shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if max_dist > 0.0:
			mmi.visibility_range_end = max_dist
			mmi.visibility_range_end_margin = 12.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


const LITE_RINGS := [62.0, 104.0]

var _tri_cache := {}

func _tris(mesh: Mesh) -> int:
	if not _tri_cache.has(mesh):
		var n := 0
		for si in mesh.get_surface_count():
			n += int(RenderingServer.mesh_get_surface(mesh.get_rid(), si).get("index_count", 0)) / 3
		_tri_cache[mesh] = n
	return _tri_cache[mesh]


func _add_multimesh(kind: String, part: String, mm: MultiMesh) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "%s_%s" % [kind, part]
	mmi.multimesh = mm
	mmi.material_override = _tree_material(kind, part)
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED if part == "Leaves" else GeometryInstance3D.GI_MODE_STATIC
	add_child(mmi)
	return mmi


var _mat_cache := {}

## One material per kind and part: leaf cards (oak clusters, pine sprays, bush clusters, fern fronds), bark, stone.
func _tree_material(kind: String, part: String) -> ShaderMaterial:
	var key := kind.rstrip("0123456789") + "_" + part
	if _mat_cache.has(key):
		return _mat_cache[key]
	var mat := ShaderMaterial.new()
	if part == "Leaves":
		mat.shader = shader("res://shaders/leaves.gdshader")
		var lt := "leaves_2_c"
		if kind.begins_with("Pine"):
			lt = "pine_2_c"
		elif kind.begins_with("Bush"):
			lt = "leaves_3_c"
		if kind.begins_with("Fern"):
			mat.set_shader_parameter("leaf_tex", load("res://assets/tex/fern_c.png"))
		else:
			mat.set_shader_parameter("leaf_tex", _tex(lt))
			mat.set_shader_parameter("leaf_n", _tex(lt.replace("_c", "_d")))
		mat.set_shader_parameter("is_pine", 1.0 if kind.begins_with("Pine") else 0.0)
		if kind.begins_with("Bush") or kind.begins_with("Fern"):
			mat.set_shader_parameter("shade_h", Vector2(-0.2, 1.4))
			mat.set_shader_parameter("sway", 0.5)
		if kind.begins_with("Fern"):
			mat.set_shader_parameter("tint_a", Color(0.42, 0.52, 0.34))
			mat.set_shader_parameter("tint_b", Color(0.6, 0.66, 0.42))
	elif part == "Stone":
		mat.shader = shader("res://shaders/stone.gdshader")
		mat.set_shader_parameter("stone", _tex("granite_1_c"))
		mat.set_shader_parameter("stone_n", _tex("granite_1_d"))
		mat.set_shader_parameter("moss", _tex("moss_1_c"))
		mat.set_shader_parameter("moss_n", _tex("moss_1_d"))
		mat.set_shader_parameter("mossiness", 1.0)
	else:
		mat.shader = shader("res://shaders/bark.gdshader")
		var bt := "pine_bark_2" if kind.begins_with("Pine") else "bark_2"
		mat.set_shader_parameter("bark", _tex(bt + "_c"))
		mat.set_shader_parameter("bark_n", _tex(bt + "_d"))
		mat.set_shader_parameter("moss", _tex("moss_1_c"))
		mat.set_shader_parameter("moss_n", _tex("moss_1_d"))
		mat.set_shader_parameter("mossiness", 0.35 if kind.begins_with("Pine") else 0.8)
	_mat_cache[key] = mat
	return mat


## The forest floor: ferns and bushes thick under the trees and fraying into the meadow's edge, mossy boulders, fallen
## logs and old stumps. Nothing of it stands in the fighting ground itself, save a few stones.
func _build_undergrowth() -> void:
	var plan := [
		# kind prefix, count, r_min, r_max, scale range, near trees?
		["Fern", 1400, CLEARING_R - 3.0, 100.0, Vector2(0.8, 1.5), true],
		["Bush", 260, CLEARING_R - 1.0, 100.0, Vector2(0.7, 1.3), true],
		["Rock", 70, 8.0, 100.0, Vector2(0.5, 1.4), false],
		["Log", 12, CLEARING_R + 2.0, 90.0, Vector2(0.8, 1.2), false],
		["Stump", 16, CLEARING_R, 95.0, Vector2(0.7, 1.2), false],
	]
	for row in plan:
		var prefix: String = row[0]
		var kinds: Array = tree_kinds.keys().filter(func(k): return String(k).begins_with(prefix))
		if kinds.is_empty():
			continue
		var by_kind := {}
		var made := 0
		var tries := 0
		while made < row[1] and tries < row[1] * 12:
			tries += 1
			var p: Vector2
			if row[5] and not tree_spots.is_empty() and _rng.randf() < 0.55:
				# gather round a trunk
				var ts: Dictionary = tree_spots[_rng.randi() % tree_spots.size()]
				var a := _rng.randf() * TAU
				p = Vector2(ts.at.x, ts.at.z) + Vector2(cos(a), sin(a)) * (ts.r + _rng.randf_range(0.8, 4.5))
			else:
				var a := _rng.randf() * TAU
				p = Vector2(cos(a), sin(a)) * sqrt(_rng.randf_range(row[2] * row[2], row[3] * row[3]))
			var r := p.length()
			if r < row[2] or absf(p.x) > HALF - 3 or absf(p.y) > HALF - 3:
				continue
			if _dist_to_path(p) < 2.2 or p.distance_to(RUIN_AT) < 9.0:
				continue
			# thin out toward the meadow so the edge frays instead of ending in a line
			if r < CLEARING_R + 6.0 and _rng.randf() > (r - row[2]) / (CLEARING_R + 6.0 - row[2] + 0.001):
				continue
			var blocked := false
			for ts in tree_spots:
				if Vector2(ts.at.x, ts.at.z).distance_to(p) < ts.r + 0.5:
					blocked = true
					break
			if blocked:
				continue
			var kind: String = kinds[_rng.randi() % kinds.size()]
			var sc := _rng.randf_range(row[4].x, row[4].y)
			var y := height_at(p.x, p.y)
			var n := normal_at(p.x, p.y)
			var b := Basis(Vector3.UP, _rng.randf() * TAU)
			if prefix == "Rock" or prefix == "Log":
				# sit into the slope and sink into the earth
				b = Basis(Quaternion(Vector3.UP, n)) * b
				y -= 0.25 * sc
			b = b.scaled(Vector3.ONE * sc)
			if not by_kind.has(kind):
				by_kind[kind] = []
			by_kind[kind].append(Transform3D(b, Vector3(p.x, y - 0.05, p.y)))
			made += 1
			if (prefix == "Rock" and sc > 0.9 or prefix == "Log" or prefix == "Stump") and r < PLAY_R + 4.0:
				blockers.append([p, 1.2 * sc])
		for kind in by_kind:
			var xs: Array = by_kind[kind]
			for part in tree_kinds[kind]:
				_place_chunked(kind, part, tree_kinds[kind][part], xs, 95.0 if prefix in ["Fern", "Bush"] else 0.0)


func _pick_kind(r: float, available: Array) -> String:
	var oaks := available.filter(func(k): return String(k).begins_with("Oak"))
	var pines := available.filter(func(k): return String(k).begins_with("Pine"))
	var dead := available.filter(func(k): return String(k).begins_with("Dead"))
	if oaks.is_empty():
		oaks = ["Oak1"]
	if pines.is_empty():
		pines = oaks
	var roll := _rng.randf()
	if r < CLEARING_R + 14.0:
		return oaks[_rng.randi() % oaks.size()] if roll < 0.85 or dead.is_empty() else dead[0]
	if roll < 0.45:
		return pines[_rng.randi() % pines.size()]
	if roll < 0.5 and not dead.is_empty():
		return dead[_rng.randi() % dead.size()]
	return oaks[_rng.randi() % oaks.size()]


func _add_trunk_collider(at: Vector3, r: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = 8.0
	cs.shape = cyl
	body.add_child(cs)
	body.position = at + Vector3(0, 4.0, 0)
	add_child(body)


func _standin_trunk() -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.5
	m.bottom_radius = 0.9
	m.height = 14.0
	var am := ArrayMesh.new()
	var arr := m.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		verts[i].y += 7.0
	arr[Mesh.ARRAY_VERTEX] = verts
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


func _standin_crown() -> Mesh:
	var m := SphereMesh.new()
	m.radius = 5.0
	m.height = 7.0
	var am := ArrayMesh.new()
	var arr := m.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		verts[i].y += 14.0
	arr[Mesh.ARRAY_VERTEX] = verts
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


# ---- the ruins ------------------------------------------------------------------------------------------------------------

## The castle ruins from assets/ruins/ruins.glb, set on the knoll. Its stone gets the stone shader; anything named
## *-col / *-colonly has already become collision on import.
func _build_ruins() -> void:
	var path := "res://assets/ruins/ruins.glb"
	if not ResourceLoader.exists(path):
		return
	var r: Node3D = (load(path) as PackedScene).instantiate()
	r.name = "Ruins"
	r.position = Vector3(RUIN_AT.x, height_at(RUIN_AT.x, RUIN_AT.y) - 0.15, RUIN_AT.y)
	add_child(r)
	var stone_sh: Shader = shader("res://shaders/stone.gdshader")
	# each kind of mesh: [picture, second picture, repeats per metre, picture aspect, desaturation, tint, mossiness,
	# moss on what faces the sky, wall-sized grime, stone-to-stone brightness]
	var looks := {
		"ashlar": ["limestone_1", "granite_1", 0.5, 1.0, 0.45, Color(0.78, 0.74, 0.68), 1.0, 0.5, 1.0, 0.09],
		"core": ["rubble", "rubble", 0.5, 1.75, 0.5, Color(0.7, 0.66, 0.6), 1.0, 0.62, 1.0, 0.0],
		"chunks": ["limestone_1", "granite_1", 0.5, 1.0, 0.45, Color(0.74, 0.7, 0.64), 0.9, 0.45, 0.7, 0.1],
		"mound": ["road_stones", "dirt_2", 0.55, 1.0, 0.6, Color(0.66, 0.62, 0.56), 1.0, 0.7, 0.4, 0.0],
		"flags": ["limestone_1", "granite_1", 0.5, 1.0, 0.45, Color(0.76, 0.73, 0.68), 0.8, 0.22, 0.6, 0.1],
		"ground": ["dirt_2", "dirt_1", 0.35, 1.0, 0.7, Color(0.62, 0.57, 0.5), 1.1, 0.85, 0.3, 0.0],
	}
	for mi in r.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var nm := String(m.name).to_lower()
		if "collision" in nm:
			# never drawn: walls, towers, the court floor and the heaps stop the hero
			var body := StaticBody3D.new()
			body.name = "RuinCollision"
			var cs := CollisionShape3D.new()
			cs.shape = m.mesh.create_trimesh_shape()
			body.add_child(cs)
			m.get_parent().add_child(body)
			body.transform = m.transform
			m.queue_free()
			continue
		if "leaves" in nm:
			var lm := ShaderMaterial.new()
			lm.shader = shader("res://shaders/leaves.gdshader")
			lm.set_shader_parameter("leaf_tex", _tex("leaves_4_c"))
			lm.set_shader_parameter("leaf_n", _tex("leaves_4_d"))
			lm.set_shader_parameter("shade_h", Vector2(-1.0, 6.0))
			lm.set_shader_parameter("sway", 0.02)
			lm.set_shader_parameter("tint_a", Color(0.46, 0.58, 0.36))
			lm.set_shader_parameter("tint_b", Color(0.72, 0.8, 0.5))
			m.material_override = lm
			m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			continue
		var kind := "ashlar"
		for k in ["core", "chunks", "mound", "flags", "ground"]:
			if k in nm:
				kind = k
		var look: Array = looks[kind]
		var mat := ShaderMaterial.new()
		mat.shader = stone_sh
		mat.set_shader_parameter("stone", _tex(look[0] + "_c"))
		mat.set_shader_parameter("stone_n", _tex(look[0] + "_d"))
		mat.set_shader_parameter("stone2", _tex(look[1] + "_c"))
		mat.set_shader_parameter("stone2_n", _tex(look[1] + "_d"))
		mat.set_shader_parameter("second", 0.4 if look[1] != look[0] else 0.0)
		mat.set_shader_parameter("scale", look[2])
		mat.set_shader_parameter("aspect", look[3])
		mat.set_shader_parameter("desat", look[4])
		mat.set_shader_parameter("tint", look[5])
		mat.set_shader_parameter("mossiness", look[6])
		mat.set_shader_parameter("moss_up", look[7])
		mat.set_shader_parameter("macro", look[8])
		mat.set_shader_parameter("stone_var", look[9])
		mat.set_shader_parameter("norm_lum", 1.0)
		mat.set_shader_parameter("moss", _tex("moss_1_c"))
		mat.set_shader_parameter("moss_n", _tex("moss_1_d"))
		mat.set_shader_parameter("ground_h", 0.15)
		mat.set_shader_parameter("has_data", 1.0)
		m.material_override = mat
		m.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	# the castle's footprint keeps spawns and scattered props out: circles over the keep, gatehouse, towers, walls and
	# the cluttered court (Blender x, y: Godot x, -z)
	for c in [Vector3(-5.0, 5.0, 5.4), Vector3(0.2, -6.2, 4.0), Vector3(9.0, 7.0, 3.4), Vector3(-8.6, -6.4, 3.0),
			Vector3(6.4, -6.2, 2.8), Vector3(9.0, -2.0, 3.2), Vector3(9.0, 2.6, 2.6), Vector3(-8.0, -1.6, 3.4),
			Vector3(2.4, 7.6, 3.2), Vector3(1.0, 0.5, 5.2)]:
		blockers.append([RUIN_AT + Vector2(c.x, -c.y), c.z])


# ---- grass (the vs repo's clump grass) -----------------------------------------------------------------------------

func _build_grass() -> void:
	var glb: Node = load("res://assets/grass/grass.glb").instantiate()
	var meshes := {}
	for mi in glb.find_children("*", "MeshInstance3D", true, false):
		meshes[String(mi.name)] = (mi as MeshInstance3D).mesh
	glb.free()
	var n := GRID + 1
	var img := Image.create(n, n, false, Image.FORMAT_RGBF)
	var span := maxf(0.001, h_max - h_min)
	for j in n:
		for i in n:
			var k := _idx(i, j)
			var g := clampf(meadow[k] * (1.0 - worn[k] * 0.85) * (1.0 - ruin_ground[k] * 0.7), 0.0, 1.0)
			# short sward where the fighting is
			var short := clampf(1.0 - smoothstep(10.0, 18.0, Vector2(-HALF + i, -HALF + j).length()) + worn[k], 0.0, 1.0)
			img.set_pixel(i, j, Color((heights[k] - h_min) / span, g, short))
	var field := ImageTexture.create_from_image(img)
	var grass_sh: Shader = shader("res://shaders/grass.gdshader")
	for layer in (grass_layers_lite if Game.lite else grass_layers):
		var L: Dictionary = (layer as Dictionary).duplicate()
		var mesh: Mesh = meshes.get(L.mesh)
		if mesh == null:
			continue
		if L.has("lod"):
			mesh = lod_mesh(mesh, L.lod)
		var sp: float = L.spacing
		var r_out: float = L.r_out + sp * 2.0
		var r_in: float = maxf(0.0, L.get("r_in", 0.0) - L.get("band_in", 0.0) - sp * 2.0)
		var cells := int(ceil(r_out / sp))
		var offs := PackedVector2Array()
		for j in range(-cells, cells + 1):
			for i in range(-cells, cells + 1):
				var d := Vector2(i, j).length() * sp
				if d <= r_out and d >= r_in:
					offs.append(Vector2(i, j))
		var mat := ShaderMaterial.new()
		mat.shader = grass_sh
		mat.set_shader_parameter("field", field)
		mat.set_shader_parameter("field_origin", Vector2(-HALF - 0.5, -HALF - 0.5))
		mat.set_shader_parameter("field_size", float(n))
		mat.set_shader_parameter("h_min", h_min)
		mat.set_shader_parameter("h_range", span)
		mat.set_shader_parameter("ground_a", Color(0.21, 0.26, 0.12))
		mat.set_shader_parameter("ground_b", Color(0.25, 0.29, 0.14))
		mat.set_shader_parameter("spacing", sp)
		mat.set_shader_parameter("r_in", L.get("r_in", 0.0))
		mat.set_shader_parameter("band_in", L.get("band_in", 4.0))
		mat.set_shader_parameter("r_out", L.r_out)
		mat.set_shader_parameter("band_out", L.get("band_out", 5.0))
		mat.set_shader_parameter("salt", L.get("salt", 0))
		mat.set_shader_parameter("size", L.get("size", 1.0))
		mat.set_shader_parameter("patch_freq", L.get("patch_freq", 0.0))
		mat.set_shader_parameter("patch_cover", L.get("patch_cover", 1.0))
		mat.set_shader_parameter("patch_fill", L.get("patch_fill", 1.0))
		mat.set_shader_parameter("widen", L.get("widen", 0.0))
		mat.set_shader_parameter("thin", L.get("thin", 1.0))
		# The grid goes down in square chunks, each its own MultiMesh with its own bounds about the hero, so the
		# camera draws only the chunks it can see (one MultiMesh for the lot put every blade through the vertex
		# shader every frame, most of them behind the camera). Each chunk's clumps are in a shuffled order, so
		# drawing fewer of them (grass_density) thins the field evenly.
		var across := 4 if Game.lite else 3
		var side := (2.0 * r_out + sp) / across
		var chunks := {}
		for o in offs:
			var ck := Vector2i(clampi(int((o.x * sp + r_out) / side), 0, across - 1), clampi(int((o.y * sp + r_out) / side), 0, across - 1))
			if not chunks.has(ck):
				chunks[ck] = []
			chunks[ck].append(o)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(String(L.mesh))
		for ck in chunks:
			var list: Array = chunks[ck]
			for k in range(list.size() - 1, 0, -1):
				var j := rng.randi() % (k + 1)
				var tmp = list[k]
				list[k] = list[j]
				list[j] = tmp
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = mesh
			mm.instance_count = list.size()
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for k in list.size():
				mm.set_instance_transform(k, Transform3D.IDENTITY)
				mm.set_instance_custom_data(k, Color(list[k].x, 0, list[k].y, 0))
				lo = lo.min(list[k] * sp)
				hi = hi.max(list[k] * sp)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Grass_%s_%d_%d" % [L.mesh, ck.x, ck.y]
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mmi.layers = 2          # its own layer: ground decals (cracks, scorch) must not paint the blades
			add_child(mmi)
			# a clump lies within its cell and leans less than 2 m out of it
			_grass_chunks.append({"node": mmi, "lo": lo - Vector2.ONE * (sp + GRASS_SLACK + 2.0), "hi": hi + Vector2.ONE * (2.0 * sp + GRASS_SLACK + 2.0)})
		grass_mats.append(mat)
	_grass_at = Vector3.INF
	follow(START)


# ---- the fence and the scars ------------------------------------------------------------------------------------------

func _build_fence() -> void:
	var body := StaticBody3D.new()
	body.name = "Fence"
	body.collision_layer = 1
	var segs := 48
	for k in segs:
		var a := TAU * (k + 0.5) / segs
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(PLAY_R * TAU / segs + 1.0, 30.0, 1.0)
		cs.shape = box
		var p := Vector3(cos(a), 0, sin(a)) * (PLAY_R + 0.5)
		cs.position = p + Vector3(0, height_at(p.x, p.z) + 10.0, 0)
		cs.rotation.y = -a + PI * 0.5
		body.add_child(cs)
	add_child(body)
