class_name WorldBuilder
extends RefCounted
## Builds the 3D battlefield for a level from its data + TerrainField:
## terrain, water, vegetation, rocks, castle, bridge, village, light and sky.
## Returns a Node3D; nothing here knows about gameplay rules.

const CELLS := 176
const OUTER_CELLS := 64
const BIOMES := {
	"greenvale": {
		"grass_tint": Color(0.74, 0.88, 0.55), "leaf_tint": Color(0.6, 0.7, 0.62), "pine_tint": Color(0.6, 0.72, 0.72),
		"pine_ratio": 0.22, "trees": 620, "rocks": 90,
		"sun_color": Color(1.0, 0.94, 0.82), "sun_energy": 1.7, "sun_rot": Vector3(-52, 38, 0),
		"sky_top": Color(0.30, 0.47, 0.72), "sky_horizon": Color(0.72, 0.80, 0.86), "fog": Color(0.66, 0.76, 0.82), "fog_density": 0.00045,
		"ambient": 0.55, "clouds": 0.22, "grade": [0.98, 1.1, 1.0], "ground_vary": Color(1.1, 1.02, 0.7),
	},
	# Volcanic: ash and basalt ground, a lava flow instead of the river, burnt bare
	# trees, smoky orange light and thick fog. Optional keys (defaults = greenvale):
	# textures (terrain slot -> texture), forest/dirt/road/ground_rock tints, lava, tree_kind, shrubs, tufts,
	# birds, embers, rock_tex, rock_tint, bark_tint.
	"ashen": {
		"grass_tint": Color(0.5, 0.52, 0.56), "leaf_tint": Color(0.6, 0.7, 0.62), "pine_tint": Color(0.6, 0.72, 0.72),
		"pine_ratio": 0.0, "trees": 300, "rocks": 150, "outcrops": 52,
		"sun_color": Color(1.0, 0.8, 0.64), "sun_energy": 1.5, "sun_rot": Vector3(-40, 28, 0),
		"sky_top": Color(0.2, 0.17, 0.17), "sky_horizon": Color(0.5, 0.4, 0.36), "fog": Color(0.42, 0.36, 0.34), "fog_density": 0.0012,
		"ambient": 0.58, "clouds": 0.18, "time_strength": 0.45, "grade": [1.04, 1.08, 1.12], "ground_vary": Color(0.8, 0.78, 0.8),
		"textures": {"grass": "ash", "forest": "basalt", "rock": "basalt", "dirt": "scorched", "pebbles": "basalt"},
		"forest_tint": Color(1.2, 1.15, 1.12), "dirt_tint": Color(0.5, 0.47, 0.45), "ground_rock_tint": Color(1.25, 1.2, 1.15), "road_tint": Color(0.7, 0.66, 0.62),
		"lava": true, "house_river_clear": 13.0, "tree_kind": "burnt", "shrubs": false, "tufts": false, "birds": false, "embers": true,
		"rock_tex": "basalt", "rock_tint": Color(1.3, 1.25, 1.2), "bark_tint": Color(0.26, 0.23, 0.21),
	},
	# Snowy mountains: snow fields, snow-laden firs, grey rock, a frozen river and
	# falling snow under a pale, cold sky. snow = how much snow settles on rocks,
	# buildings and crowns (the `snow_cover` shader global); ice = frozen river.
	"frostpeak": {
		"grass_tint": Color(1.12, 1.15, 1.22), "leaf_tint": Color(0.6, 0.7, 0.62), "pine_tint": Color(0.5, 0.62, 0.62),
		"pine_ratio": 1.0, "trees": 560, "rocks": 130, "outcrops": 48,
		"sun_color": Color(0.94, 0.96, 1.0), "sun_energy": 1.45, "sun_rot": Vector3(-38, 30, 0),
		"sky_top": Color(0.42, 0.55, 0.72), "sky_horizon": Color(0.82, 0.86, 0.9), "fog": Color(0.8, 0.84, 0.9), "fog_density": 0.0011,
		"ambient": 0.65, "clouds": 0.15, "grade": [1.1, 1.14, 0.97], "ground_vary": Color(0.88, 0.93, 1.04),
		"textures": {"grass": "snow", "forest": "snowfield", "dirt": "icegravel", "pebbles": "icegravel"},
		"forest_tint": Color(1.05, 1.06, 1.1), "dirt_tint": Color(1.05, 1.07, 1.12), "ground_rock_tint": Color(0.72, 0.76, 0.86), "road_tint": Color(0.86, 0.88, 0.92),
		"ice": true, "snow": 1.0, "shrubs": false, "tufts": false, "birds": false, "snowfall": true,
		"rock_tex": "rock", "rock_tint": Color(0.8, 0.83, 0.9), "bark_tint": Color(0.42, 0.36, 0.32),
	},
}

## Time of day per level (level.world.time; default "day" = the biome's own light).
## pitch/yaw move the sun from the biome's angle (a lower sun: longer shadows),
## sun = tint on the sun colour, energy/ambient = factors, horizon/top = colour the
## sky drifts towards (and how far). Kept mild: the field must stay readable.
const TIMES := {
	"day": {},
	"morning": {"pitch": 14.0, "yaw": -70.0, "sun": Color(1.0, 0.88, 0.76), "energy": 0.92, "ambient": 0.92,
		"horizon": [Color(0.96, 0.8, 0.68), 0.45], "top": [Color(0.42, 0.52, 0.74), 0.25]},
	"evening": {"pitch": 17.0, "yaw": 65.0, "sun": Color(1.0, 0.74, 0.52), "energy": 0.88, "ambient": 0.86,
		"horizon": [Color(1.0, 0.64, 0.44), 0.55], "top": [Color(0.3, 0.32, 0.52), 0.35]},
}
## Cloud shadows: strongest allowed darkening (world.clouds / biome clouds).
const MAX_CLOUDS := 0.4

## Graphics quality (set by Game from the settings): scales vegetation density,
## shadow range and glow. "low" | "medium" | "high".
static var quality := "high"
const QUALITY := {
	# outer_shadows: trees outside the battlefield cast shadows (a shadow draw per side and species)
	# shadow_splits: 1 draws the shadow casters once (one orthogonal map), 2 twice (PSSM)
	# unit_tris: triangles the enemies on screen may cost (shadow pass included) before
	# they switch to their low-detail meshes (BattleView._update_view_lod)
	# shadow_blur: widens the shadow filter's taps (same tap count, so the same cost): softer edges
	"low": {"trees": 0.55, "shrubs": 0.5, "shadow_distance": 120.0, "glow": false, "outer_shadows": false, "shadow_splits": 2, "unit_tris": 150000, "shadow_blur": 1.0},
	"medium": {"trees": 0.8, "shrubs": 0.75, "shadow_distance": 160.0, "glow": true, "outer_shadows": false, "shadow_splits": 1, "unit_tris": 140000, "shadow_blur": 2.0},
	"high": {"trees": 1.0, "shrubs": 1.0, "shadow_distance": 190.0, "glow": true, "outer_shadows": true, "shadow_splits": 2, "unit_tris": 500000, "shadow_blur": 1.6},
}

var field: TerrainField
var level: Dictionary
var biome: Dictionary
var rng := RandomNumberGenerator.new()
var _houses: Array[Vector2] = []
var _house_boxes: Array = []  # [inverse transform, AABB] per house: its real footprint
var flow_map_ms := 0.0
## The main menu's backdrop: the camera stays ~80 m from the castle and never
## zooms, so one shadow split over a shorter distance, half the grass tufts and
## no pebbles look the same from there and cost less (MenuScreen sets it;
## measured with tools/menu_hitch.tscn).
var menu := false
## Cloud shadow strength of the last built level (the `cloud_shadow` shader global).
var clouds := 0.0


func build(level_def: Dictionary, terrain_field: TerrainField) -> Node3D:
	level = level_def
	field = terrain_field
	biome = lit(BIOMES[level.world.get("biome", "greenvale")], level.world.get("time", "day"))
	RenderingServer.global_shader_parameter_set("snow_cover", float(biome.get("snow", 0.0)))
	clouds = float(level.world.get("clouds", biome.get("clouds", 0.0)))
	RenderingServer.global_shader_parameter_set("cloud_shadow", clouds)
	RenderingServer.global_shader_parameter_set("cloud_wind", Vector2(2.6, 1.1))
	rng.seed = int(level.world.seed) * 7919
	var root := Node3D.new()
	root.name = "World"
	root.add_child(_environment())
	root.add_child(_sun())
	root.add_child(_terrain_mesh(CELLS, field.half, false))
	root.add_child(_terrain_mesh(OUTER_CELLS, field.size, true))
	root.add_child(_water())
	root.add_child(_castle())
	for b in level.world.get("bridges", []):
		root.add_child(_bridge(b))
	var ambient := Ambient.new()
	ambient.name = "Ambient"
	root.add_child(ambient)
	_village(root, ambient)
	if biome.get("birds", true):
		ambient.add_birds(Vector3(field.objective.x * 0.5, 0, field.objective.y * 0.5), 5, rng)
	if biome.get("embers", false) and field.river != null:
		ambient.add_embers(field.river.points, field.half + 20.0)
	if biome.get("snowfall", false):
		ambient.add_snowfall(field.half + 10.0)
	_vegetation(root)
	_rocks(root)
	_ground_detail(root)
	return root


# ------------------------------------------------------------ light + sky

## The biome's light at a time of day (TIMES); returns a copy, the table stays as it is.
static func lit(base: Dictionary, time: String) -> Dictionary:
	var t: Dictionary = TIMES.get(time, {})
	if t.is_empty():
		return base
	var b := base.duplicate()
	# time_strength (biome, default 1): how far the time of day moves this biome's
	# light. Ashen's sun is already low and orange, a full evening on top of it
	# drowns the road in red haze.
	var s := float(base.get("time_strength", 1.0))
	var rot: Vector3 = base.sun_rot
	b.sun_rot = Vector3(rot.x + float(t.pitch) * s, rot.y + float(t.yaw) * s, rot.z)
	b.sun_color = (base.sun_color as Color) * Color.WHITE.lerp(t.sun, s)
	b.sun_energy = float(base.sun_energy) * lerpf(1.0, float(t.energy), s)
	b.ambient = float(base.ambient) * lerpf(1.0, float(t.ambient), s)
	b.sky_horizon = (base.sky_horizon as Color).lerp(t.horizon[0], float(t.horizon[1]) * s)
	b.sky_top = (base.sky_top as Color).lerp(t.top[0], float(t.top[1]) * s)
	b.fog = (base.fog as Color).lerp(t.horizon[0], float(t.horizon[1]) * 0.5 * s)
	return b


func _environment() -> WorldEnvironment:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = biome.sky_top
	sky_mat.sky_horizon_color = biome.sky_horizon
	sky_mat.ground_horizon_color = biome.sky_horizon
	sky_mat.ground_bottom_color = biome.fog
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = biome.ambient
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.fog_enabled = true
	env.fog_light_color = biome.fog
	env.fog_density = biome.fog_density
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	# colour grading per biome (grade: saturation, contrast, brightness), tuned on a real GPU
	var grade: Array = biome.get("grade", [1.06, 1.05, 1.0])
	env.adjustment_saturation = grade[0]
	env.adjustment_contrast = grade[1]
	env.adjustment_brightness = grade[2]
	# Soft bloom only on emissive things (crystals, orb, venom, meteor): high threshold.
	env.glow_enabled = QUALITY[quality].glow
	env.glow_intensity = 0.7
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.35
	env.glow_hdr_scale = 1.5
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for i in 7:
		env.set_glow_level(i, 1.0 if i in [2, 3, 4] else 0.0)
	var we := WorldEnvironment.new()
	we.environment = env
	return we


func _sun() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = biome.sun_rot
	sun.light_color = biome.sun_color
	sun.light_energy = biome.sun_energy
	sun.shadow_enabled = true
	sun.shadow_blur = float(QUALITY[quality].get("shadow_blur", 1.0))
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = QUALITY[quality].shadow_distance
	if int(QUALITY[quality].shadow_splits) == 1:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	if menu:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = minf(sun.directional_shadow_max_distance, 120.0)
	return sun


# ----------------------------------------------------------------- ground

func _terrain_mesh(cells: int, extent: float, outer: bool) -> MeshInstance3D:
	var n := cells + 1
	var step := extent * 2.0 / cells
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	var verts := PackedVector3Array()
	verts.resize(n * n)
	var colors := PackedColorArray()
	colors.resize(n * n)
	var inner_cut := field.half - step * 1.01
	for j in n:
		for i in n:
			var x := -extent + i * step
			var z := -extent + j * step
			var h := field.height(x, z)
			var hidden := outer and absf(x) < inner_cut and absf(z) < inner_cut
			if outer:
				h -= 0.35
			heights[j * n + i] = h
			verts[j * n + i] = Vector3(x, -40.0 if hidden else h, z)
			var p := Vector2(x, z)
			colors[j * n + i] = Color(field.road_mask(p), field.forest_mask(p), field.river_mask(p), 1.0)
	var norms := PackedVector3Array()
	norms.resize(n * n)
	for j in n:
		for i in n:
			var l := heights[j * n + maxi(i - 1, 0)]
			var r := heights[j * n + mini(i + 1, cells)]
			var d := heights[maxi(j - 1, 0) * n + i]
			var u := heights[mini(j + 1, cells) * n + i]
			norms[j * n + i] = Vector3(l - r, 2.0 * step, d - u).normalized()
	var idx := PackedInt32Array()
	idx.resize(cells * cells * 6)
	var k := 0
	for j in cells:
		for i in cells:
			var a := j * n + i
			idx[k] = a; idx[k + 1] = a + 1; idx[k + 2] = a + n
			idx[k + 3] = a + 1; idx[k + 4] = a + n + 1; idx[k + 5] = a + n
			k += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, _terrain_material())
	var mi := MeshInstance3D.new()
	mi.name = "TerrainOuter" if outer else "Terrain"
	mi.mesh = mesh
	# The ground only receives shadows: a casting heightfield self-shadows low props through shadow bias.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


var _terrain_mat: ShaderMaterial

func _terrain_material() -> ShaderMaterial:
	if _terrain_mat:
		return _terrain_mat
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/terrain.gdshader")
	var tex: Dictionary = biome.get("textures", {})
	for pair in [["grass_tex", "grass"], ["forest_tex", "forest"], ["rock_tex", "rock"], ["road_tex", "road"], ["dirt_tex", "dirt"], ["pebble_tex", "pebbles"]]:
		m.set_shader_parameter(pair[0], load(MeshKit.TEX % [tex.get(pair[1], pair[1]), "albedo"]))
	for pair in [["grass_nrm", "grass"], ["rock_nrm", "rock"], ["road_nrm", "road"]]:
		m.set_shader_parameter(pair[0], load(MeshKit.TEX % [tex.get(pair[1], pair[1]), "normal"]))
	for key in ["forest_tint", "dirt_tint", "road_tint"]:
		if biome.has(key):
			m.set_shader_parameter(key, biome[key])
	if biome.has("ground_rock_tint"):
		m.set_shader_parameter("rock_tint", biome.ground_rock_tint)
	m.set_shader_parameter("lava_glow", 1.0 if biome.get("lava", false) else 0.0)
	m.set_shader_parameter("macro_noise", load("res://assets/textures/macro_noise.png"))
	m.set_shader_parameter("grass_tint", biome.grass_tint)
	m.set_shader_parameter("ground_vary", biome.get("ground_vary", Color.WHITE))
	m.set_shader_parameter("water_y", TerrainField.WATER_Y)
	_terrain_mat = m
	return m


func _water() -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(field.size * 2.0, field.size * 2.0)
	var m := ShaderMaterial.new()
	var lava: bool = biome.get("lava", false)
	m.shader = load("res://src/world/lava.gdshader" if lava else "res://src/world/water.gdshader")
	if lava:
		# seamless: the crust pattern tiles every ~10 m (macro_noise.png is not made to tile that tight)
		var nt := NoiseTexture2D.new()
		nt.width = 256
		nt.height = 256
		nt.seamless = true
		nt.generate_mipmaps = true
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = 0.012
		fn.fractal_octaves = 3
		fn.seed = int(level.world.seed)
		nt.noise = fn
		m.set_shader_parameter("noise_tex", nt)
	else:
		m.set_shader_parameter("ripple", load("res://assets/textures/water_ripple.png"))
		m.set_shader_parameter("frozen", 1.0 if biome.get("ice", false) else 0.0)
		m.set_shader_parameter("sky", biome.sky_horizon)
	var extent := field.half + 30.0
	var t0 := Time.get_ticks_usec()
	m.set_shader_parameter("flow_map", GroundDetail.flow_map(field, extent))
	m.set_shader_parameter("map_extent", extent)
	flow_map_ms = (Time.get_ticks_usec() - t0) / 1000.0
	plane.material = m
	var mi := MeshInstance3D.new()
	mi.name = "Lava" if lava else "Water"
	mi.mesh = plane
	mi.position.y = TerrainField.WATER_Y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ------------------------------------------------------------- vegetation

## Metres a house wall keeps from a build slot's centre (the stone plot is 2.4 m
## across the base, a tower stands on it).
const PLOT_CLEAR := 3.6


## Metres trees, rocks and shrubs keep from a house wall (a tree crown reaches ~3 m).
const HOUSE_CLEAR := 5.0


## Is a house of these bounds, placed at xf, at least `margin` from every build slot?
func _footprint_clear(box: AABB, xf: Transform3D, margin: float) -> bool:
	var inv := xf.affine_inverse()
	for s in field.plots:
		if _box_distance(inv, box, s) < margin:
			return false
	return true


## Is a house of these bounds at xf at least `gap` from every house placed so far?
## (Corners and edge midpoints of each footprint against the other's box.)
func _apart_from_houses(box: AABB, xf: Transform3D, gap: float) -> bool:
	var inv := xf.affine_inverse()
	for hb in _house_boxes:
		for pt in _outline(box, xf):
			if _box_distance(hb[0], hb[1], pt) < gap:
				return false
		for pt in _outline(hb[1], (hb[0] as Transform3D).affine_inverse()):
			if _box_distance(inv, box, pt) < gap:
				return false
	return true


static func _outline(box: AABB, xf: Transform3D) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var x0 := box.position.x
	var x1 := box.end.x
	var z0 := box.position.z
	var z1 := box.end.z
	for c in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1),
			Vector2((x0 + x1) * 0.5, z0), Vector2((x0 + x1) * 0.5, z1), Vector2(x0, (z0 + z1) * 0.5), Vector2(x1, (z0 + z1) * 0.5)]:
		var w := xf * Vector3(c.x, 0.0, c.y)
		out.append(Vector2(w.x, w.z))
	return out


## Ground distance from p to a house's footprint (0 inside it).
static func _box_distance(inv: Transform3D, box: AABB, p: Vector2) -> float:
	var l := inv * Vector3(p.x, 0.0, p.y)  # houses turn about Y only: height does not matter
	var dx := maxf(0.0, maxf(box.position.x - l.x, l.x - box.end.x))
	var dz := maxf(0.0, maxf(box.position.z - l.z, l.z - box.end.z))
	return Vector2(dx, dz).length()


func _clear_of_gameplay(p: Vector2, road: float, river: float, slot: float, objective: float) -> bool:
	if field.road_distance(p) < road or field.river_distance(p) < river or field.objective.distance_to(p) < objective:
		return false
	for hb in _house_boxes:
		if _box_distance(hb[0], hb[1], p) < HOUSE_CLEAR:
			return false
	for s in field.plots:
		if s.distance_to(p) < slot:
			return false
	if field.maze and (field.meadow_distance(p) < minf(slot, 3.0) or field.entry_distance(p) < road + 1.5):
		return false
	return true


func _vegetation(root: Node3D) -> void:
	var leaf_mat := _leaf_material("leafcard_broadleaf", biome.leaf_tint, 0.1)
	var pine_mat := _leaf_material("leafcard_fir_spray", biome.pine_tint, 0.05)
	var bark := MeshKit.pbr("bark", 0.5, biome.get("bark_tint", Color(0.7, 0.62, 0.55)))
	var burnt: bool = biome.get("tree_kind", "") == "burnt"
	var kinds: Array[Mesh] = []
	for v in 3:
		kinds.append(Trees.burnt(400 + v * 23, bark) if burnt else Trees.broadleaf(100 + v * 17, leaf_mat, bark))
	if not burnt:
		for v in 2:
			kinds.append(Trees.conifer(200 + v * 13, pine_mat, bark))
	var xforms: Array = [[], [], [], [], []]
	var want: int = int(float(biome.trees) * float(QUALITY[quality].trees))
	var tries := 0
	var placed := 0
	var reach := field.size * 0.82
	while placed < want and tries < want * 30:
		tries += 1
		var p := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
		var inside := absf(p.x) < field.half and absf(p.y) < field.half
		var density := field.forest_mask(p)
		if rng.randf() > lerpf(0.05, 1.0, density) * (1.0 if inside else 0.75):
			continue
		if not _clear_of_gameplay(p, 5.5, 7.0, 10.0, 23.0):
			continue
		var h := field.height(p.x, p.y)
		if h < 0.4 or h > 26.0 or field.normal(p.x, p.y).y < 0.86:
			continue
		var pine: bool = rng.randf() < float(biome.pine_ratio) + clampf((h - 6.0) * 0.06, 0.0, 0.6)
		var kind: int = (3 + rng.randi() % 2) if pine and not burnt else rng.randi() % 3
		var s := rng.randf_range(0.8, 1.35)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s)), Vector3(p.x, h - 0.15, p.y))
		xforms[kind].append(xf)
		placed += 1
	for kind in kinds.size():
		_multimesh_ring(root, kinds[kind], xforms[kind], "Trees%d" % kind)
	if not biome.get("shrubs", true):
		return
	# Low shrubs soften meadow edges and river banks.
	var shrub := Trees.shrub(300, leaf_mat)
	var shrubs := []
	for i in int(420 * float(QUALITY[quality].shrubs)):
		var p := Vector2(rng.randf_range(-field.half, field.half), rng.randf_range(-field.half, field.half))
		if not _clear_of_gameplay(p, 3.6, 4.6, 3.8, 15.0) or field.height(p.x, p.y) < 0.3:
			continue
		var s := rng.randf_range(0.5, 1.3)
		shrubs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, field.height(p.x, p.y), p.y)))
	shrubs.append_array(_shrub_cells())
	_multimesh_ring(root, shrub, shrubs, "Shrubs")


func _leaf_material(tex: String, tint: Color, wind: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/foliage.gdshader")
	m.set_shader_parameter("leaf_tex", load("res://assets/textures/polyhaven/%s.png" % tex))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("wind", wind)
	return m


func _rocks(root: Node3D) -> void:
	var mat := MeshKit.pbr(biome.get("rock_tex", "wall"), 0.55, biome.get("rock_tint", Color(0.8, 0.8, 0.78)))
	# One rock shape for all (one draw call): random tilt, spin and uneven
	# scale already make every instance look different.
	var rock := MeshKit.Assembly.new().add(MeshKit.blob(1.0, 0.55, 40.0, 7, 0.7), Transform3D.IDENTITY, mat).bake()
	var xforms: Array = []
	for i in int(biome.rocks) * 4:
		var p := Vector2(rng.randf_range(-field.half, field.half), rng.randf_range(-field.half, field.half))
		var by_river := field.river_distance(p) < 7.5
		if not _clear_of_gameplay(p, 4.2, 2.5, 4.2, 15.0):
			continue
		if not by_river and rng.randf() > 0.3:
			continue
		var s := rng.randf_range(0.35, 1.3) * (1.25 if by_river else 1.0)
		var b := Basis.from_euler(Vector3(rng.randf() * 0.5, rng.randf() * TAU, rng.randf() * 0.5)).scaled(Vector3(s, s * rng.randf_range(0.6, 1.0), s * rng.randf_range(0.8, 1.2)))
		xforms.append(Transform3D(b, Vector3(p.x, field.height(p.x, p.y) - 0.1 * s, p.y)))
	# Outcrops: clusters of big, half-buried rocks where the ground is steep,
	# tilted with the slope so they read as bedrock breaking through.
	var reach := field.size * 0.8
	var clusters := 0
	for i in 2500:
		if clusters >= int(biome.get("outcrops", 34)):
			break
		var c := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
		var n := field.normal(c.x, c.y)
		if n.y > 0.9 or not _clear_of_gameplay(c, 6.0, 6.0, 7.0, 20.0):
			continue
		clusters += 1
		var downhill := Vector2(n.x, n.z).normalized()
		for k in rng.randi_range(2, 4):
			var p := c + Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5)) + downhill * k * 0.8
			var s := rng.randf_range(1.3, 2.8) * (1.0 if k == 0 else 0.7)
			var up := field.normal(p.x, p.y).lerp(Vector3.UP, 0.4).normalized()
			var tilt := Basis(Vector3.UP.cross(up).normalized(), Vector3.UP.angle_to(up)) if up.y < 0.999 else Basis.IDENTITY
			var b := (tilt * Basis(Vector3.UP, rng.randf() * TAU)).scaled(Vector3(s * rng.randf_range(1.0, 1.5), s * rng.randf_range(0.5, 0.8), s))
			rng.randi()  # was a shape pick; kept so the rest of the world places as before
			xforms.append(Transform3D(b, Vector3(p.x, field.height(p.x, p.y) - 0.3 * s, p.y)))
	_meadow_obstacles(xforms)
	_ford_stones(xforms)
	root.add_child(_multimesh(rock, xforms, "Rocks"))
	_meadow_ruins(root)


## Open field: the cells nobody can build on or walk through get a boulder
## cluster (or a thicket for `"shrub"` cells, see _shrub_cells), filling the
## cell so the obstacle reads at the widest zoom.
func _meadow_obstacles(xforms: Array) -> void:
	if field.maze == null:
		return
	for b in level.field.get("blocked", []):
		if b.size() > 2 and b[2] in ["shrub", "water", "wall", "ruin"]:
			continue  # thickets (_shrub_cells), the creek itself, ruins (_meadow_ruins)
		var c := field.maze.centre(field.maze.index(int(b[0]), int(b[1])))
		for k in 3:
			var p := c + Vector2(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.8, 0.8))
			var s := rng.randf_range(1.5, 2.0) * (1.0 if k == 0 else 0.65)
			var bas := Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)).scaled(Vector3(s * 1.2, s * rng.randf_range(0.6, 0.85), s))
			xforms.append(Transform3D(bas, Vector3(p.x, field.height(p.x, p.y) - 0.25 * s, p.y)))


## Open field: flat stepping stones across each ford, so the crossing reads.
func _ford_stones(xforms: Array) -> void:
	if field.maze == null or field.river == null:
		return
	for f in field.fords:
		# across the creek = the way its distance grows fastest
		var e := 0.5
		var across := Vector2(field.river_distance(f + Vector2(e, 0)) - field.river_distance(f - Vector2(e, 0)),
			field.river_distance(f + Vector2(0, e)) - field.river_distance(f - Vector2(0, e))).normalized()
		if across == Vector2.ZERO:
			across = Vector2(1, 0)
		var along := Vector2(-across.y, across.x)
		for k in 7:
			var p := f + across * (k - 3) * 0.95 + along * rng.randf_range(-0.9, 0.9)
			var s := rng.randf_range(0.5, 0.75)
			var bas := Basis.from_euler(Vector3(rng.randf() * 0.15, rng.randf() * TAU, rng.randf() * 0.15)).scaled(Vector3(s * 1.3, s * 0.32, s))
			xforms.append(Transform3D(bas, Vector3(p.x, field.height(p.x, p.y) - 0.04, p.y)))


## Open field: the broken curtain wall ("wall" cells) and fallen masonry ("ruin"
## cells), baked into one mesh (a draw call per material).
func _meadow_ruins(root: Node3D) -> void:
	if field.maze == null:
		return
	var walls := {}
	var ruins := []
	for b in level.field.get("blocked", []):
		if b.size() > 2 and b[2] == "wall":
			walls[Vector2i(int(b[0]), int(b[1]))] = true
		elif b.size() > 2 and b[2] == "ruin":
			ruins.append(Vector2i(int(b[0]), int(b[1])))
	if walls.is_empty() and ruins.is_empty():
		return
	var m := Structures.mats()
	var a := MeshKit.Assembly.new()
	var mz := field.maze
	for cell in walls:
		var c := mz.centre(mz.index(cell.x, cell.y))
		var ns := walls.has(cell + Vector2i(0, 1)) or walls.has(cell - Vector2i(0, 1))
		var ew := walls.has(cell + Vector2i(1, 0)) or walls.has(cell - Vector2i(1, 0))
		var dirs: Array[Vector2i] = []
		if ns or not ew:
			dirs.append(Vector2i(0, 1))
		if ew:
			dirs.append(Vector2i(1, 0))
		for d in dirs:
			# a run of rough blocks along the wall line, crumbling toward a breach
			var end_a := not walls.has(cell - d)
			var end_b := not walls.has(cell + d)
			var steps := 5
			for k in steps:
				var t := (k + 0.5) / steps - 0.5
				var along := Vector2(d.x, d.y) * t * mz.cell
				var p := c + along
				var hgt := rng.randf_range(2.2, 3.2)
				if (end_a and t < -0.2) or (end_b and t > 0.2):
					hgt *= rng.randf_range(0.35, 0.6)
				var g := field.height(p.x, p.y)
				var sz := Vector3(1.5, hgt, mz.cell / steps + 0.08) if d.x == 0 else Vector3(mz.cell / steps + 0.08, hgt, 1.5)
				a.add(MeshKit.box(sz), MeshKit.at(Vector3(p.x, g + hgt * 0.5 - 0.3, p.y), Vector3(0, rng.randf_range(-2, 2), 0)), m.rubble)
				# coping stones left on the better-kept stretches
				if hgt > 2.6 and rng.randf() < 0.6:
					a.add(MeshKit.box(Vector3(sz.x * 0.9 + 0.15, 0.3, sz.z * 0.9 + 0.15)), MeshKit.at(Vector3(p.x, g + hgt - 0.15, p.y)), m.dressed)
			# blocks fallen off the breach ends
			for side in [[end_a, -1.0], [end_b, 1.0]]:
				if side[0]:
					for k in 3:
						var off: Vector2 = Vector2(d.x, d.y) * side[1] * rng.randf_range(0.6, 1.6) + Vector2(d.y, d.x) * rng.randf_range(-1.2, 1.2)
						var q: Vector2 = c + off
						var bs := rng.randf_range(0.45, 0.75)
						a.add(MeshKit.box(Vector3(bs * 1.4, bs, bs)), MeshKit.at(Vector3(q.x, field.height(q.x, q.y) + bs * 0.35, q.y), Vector3(rng.randf_range(-20, 20), rng.randf() * 360.0, rng.randf_range(-20, 20))), m.dressed)
	for cell in ruins:
		var c := mz.centre(mz.index(cell.x, cell.y))
		var g := field.height(c.x, c.y)
		# a broken column on a plinth, and drums and blocks tumbled beside it
		a.add(MeshKit.box(Vector3(2.0, 0.5, 2.0)), MeshKit.at(Vector3(c.x, g + 0.1, c.y), Vector3(0, rng.randf() * 90.0, 0)), m.dressed)
		var ch := rng.randf_range(1.2, 2.6)
		a.add(MeshKit.cyl(0.55, 0.5, ch, 10), MeshKit.at(Vector3(c.x, g + 0.35 + ch * 0.5, c.y), Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-4, 4))), m.castle)
		for k in 3:
			var q := c + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.9, 1.5)
			if k == 0:
				a.add(MeshKit.cyl(0.52, 0.52, 0.8, 10), MeshKit.at(Vector3(q.x, field.height(q.x, q.y) + 0.45, q.y), Vector3(90, rng.randf() * 360.0, 0)), m.castle)
			else:
				var bs := rng.randf_range(0.4, 0.7)
				a.add(MeshKit.box(Vector3(bs * 1.5, bs, bs)), MeshKit.at(Vector3(q.x, field.height(q.x, q.y) + bs * 0.35, q.y), Vector3(rng.randf_range(-15, 15), rng.randf() * 360.0, rng.randf_range(-15, 15))), m.rubble)
	var mi := a.instance()
	mi.name = "Ruins"
	root.add_child(mi)


func _shrub_cells() -> Array:
	var out := []
	if field.maze == null:
		return out
	for b in level.field.get("blocked", []):
		if b.size() > 2 and b[2] == "shrub":
			var c := field.maze.centre(field.maze.index(int(b[0]), int(b[1])))
			for k in 4:
				var p := c + Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
				var s := rng.randf_range(1.0, 1.5)
				out.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, field.height(p.x, p.y), p.y)))
	return out


## Grass tufts and pebbles on the battlefield (none on low quality). Each is one
## MultiMesh without shadows: one draw call apiece.
func _ground_detail(root: Node3D) -> void:
	var q: Dictionary = GroundDetail.QUALITY[quality]
	if q.tufts > 0 and biome.get("tufts", true):
		var tuft := GroundDetail.tuft_mesh()
		tuft.surface_set_material(0, GroundDetail.tuft_material(biome))
		var mmi := _multimesh(tuft, GroundDetail.tufts(field, rng, q.tufts / 2 if menu else q.tufts, _houses), "GrassTufts")
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)
	if q.pebbles > 0 and not menu:
		var pebble := MeshKit.Assembly.new().add(MeshKit.blob(1.0, 0.35, 77.0, 4, 0.8), Transform3D.IDENTITY, MeshKit.pbr(biome.get("rock_tex", "wall"), 0.55, biome.get("rock_tint", Color(0.72, 0.7, 0.66)))).bake()
		var mmi := _multimesh(pebble, GroundDetail.pebbles(field, rng, q.pebbles, _houses), "Pebbles")
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)


## Splits instances into a grid of MultiMeshes so off-screen parts are culled
## (one MultiMesh has one bounding box and is drawn whole).
func _multimesh_chunked(root: Node3D, mesh: Mesh, xforms: Array, node_name: String, cell := 90.0) -> void:
	var cells := {}
	for xf in xforms:
		var key := Vector2i(floori(xf.origin.x / cell), floori(xf.origin.z / cell))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(xf)
	for key in cells:
		root.add_child(_multimesh(mesh, cells[key], "%s_%d_%d" % [node_name, key.x, key.y]))


## Trees: the camera always sees most of the battlefield, so a fine grid culls
## little and costs a draw call (and a shadow draw) per species per cell. Instead
## the battlefield is one cell and the scenery around it is split into 8, of
## which the camera sees only the ones on its side.
func _multimesh_ring(root: Node3D, mesh: Mesh, xforms: Array, node_name: String) -> void:
	var cells := {}
	for xf in xforms:
		var o: Vector3 = xf.origin
		var key := Vector2i(-1 if o.x < -field.half else (1 if o.x > field.half else 0),
			-1 if o.z < -field.half else (1 if o.z > field.half else 0))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(xf)
	for key in cells:
		var mmi := _multimesh(mesh, cells[key], "%s_%d_%d" % [node_name, key.x, key.y])
		if key != Vector2i.ZERO and not QUALITY[quality].outer_shadows:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)


func _multimesh(mesh: Mesh, xforms: Array, node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	return mmi


# ------------------------------------------------------------- structures

func _gate_frame() -> Transform3D:
	# The gate sits at the end of the first ground route and faces the incoming road.
	var r: SimRoute = field.ground_routes[0]
	var end := r.points[r.points.size() - 1]
	var dir := r.direction_at(r.length - 0.01)
	var pos := Vector3(end.x, field.walk_height(end.x, end.y), end.y)
	return Transform3D(Basis.looking_at(Vector3(dir.x, 0, dir.y)), pos)


func _castle() -> Node3D:
	var mi := Structures.castle()
	mi.transform = _gate_frame()
	return mi


func _bridge(def: Dictionary) -> Node3D:
	var route: SimRoute
	for r in field.ground_routes:
		if r.id == def.route:
			route = r
	# Centre the bridge where the route crosses the river.
	var best_dist := 0.0
	var best_d := INF
	var along := 0.0
	while along < route.length:
		var d := field.river_distance(route.position_at(along))
		if d < best_d:
			best_d = d
			best_dist = along
		along += 0.5
	var c := route.position_at(best_dist)
	var dir := route.direction_at(best_dist)
	var deck_y := field.walk_height(c.x, c.y)
	var mi := Structures.bridge(19.0, 5.4, TerrainField.WATER_Y - deck_y)
	mi.transform = Transform3D(Basis.looking_at(Vector3(dir.x, 0, dir.y)), Vector3(c.x, deck_y, c.y))
	return mi


func _village(root: Node3D, ambient: Ambient) -> void:
	var kinds: Array[Mesh] = [Structures.house(0), Structures.house(1), Structures.house(2)]
	var placed: Array[Vector2] = []
	# All houses share their materials, so they bake into one mesh: a draw call
	# (and a shadow draw) per material instead of per material per house.
	var village := MeshKit.Merge.new()
	var tries := 0
	while placed.size() < 7 and tries < 4000:
		tries += 1
		var p := Vector2(rng.randf_range(-field.half + 8, field.half - 8), rng.randf_range(-field.half + 8, field.half - 8))
		var rd := field.road_distance(p)
		# Cluster the hamlet within reach of the castle, set back from the road.
		if rd < 7.5 or rd > 13.0 or field.objective.distance_to(p) > 70.0 or not _clear_of_gameplay(p, 7.5, float(biome.get("house_river_clear", 9.0)), 7.0, 0.0):
			continue
		if field.objective.distance_to(p) < 30.0 or field.normal(p.x, p.y).y < 0.97:
			continue
		var ok := true
		for q in placed:
			ok = ok and q.distance_to(p) > 9.0
		if not ok:
			continue
		var xf := Transform3D(Basis(Vector3.UP, 0.0), Vector3(p.x, field.height(p.x, p.y) - 0.05, p.y))
		# Front door faces the road, with a little irregularity.
		var e := 0.6
		var grad := Vector2(field.road_distance(p + Vector2(e, 0)) - field.road_distance(p - Vector2(e, 0)),
			field.road_distance(p + Vector2(0, e)) - field.road_distance(p - Vector2(0, e)))
		xf.basis = Basis(Vector3.UP, atan2(-grad.x, -grad.y) + rng.randf_range(-0.2, 0.2))
		var kind: Mesh = kinds[(placed.size() + 1) % kinds.size()]
		if not _footprint_clear(kind.get_aabb(), xf, PLOT_CLEAR) or not _apart_from_houses(kind.get_aabb(), xf, 1.5):
			continue  # the long barn's end would reach into a tower plot or another house
		placed.append(p)
		_houses.append(p)
		_house_boxes.append([xf.affine_inverse(), kind.get_aabb()])
		village.add(kind, xf)
		var variant := placed.size() % kinds.size()
		var top: Variant = Structures.chimney_top(variant)
		if top != null and (placed.size() % 2 == 1 or WorldBuilder.quality != "low"):
			ambient.add_chimney(xf * (top + Vector3(0, 0.2, 0)))
	var houses := MeshInstance3D.new()
	houses.name = "Village"
	houses.mesh = village.bake()
	root.add_child(houses)
