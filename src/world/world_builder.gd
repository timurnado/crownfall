class_name WorldBuilder
extends RefCounted
## Builds the 3D battlefield for a level from its data + TerrainField:
## terrain, water, vegetation, rocks, castle, bridge, village, light and sky.
## Returns a Node3D; nothing here knows about gameplay rules.

const CELLS := 176
const OUTER_CELLS := 64
const BIOMES := {
	"greenvale": {
		"grass_tint": Color(0.74, 0.88, 0.55), "leaf_tint": Color(0.62, 0.78, 0.5), "pine_tint": Color(0.5, 0.66, 0.5),
		"pine_ratio": 0.22, "trees": 620, "rocks": 90,
		"sun_color": Color(1.0, 0.94, 0.82), "sun_energy": 1.7, "sun_rot": Vector3(-52, 38, 0),
		"sky_top": Color(0.30, 0.47, 0.72), "sky_horizon": Color(0.72, 0.80, 0.86), "fog": Color(0.66, 0.76, 0.82), "fog_density": 0.00045,
		"ambient": 0.55,
	},
}

var field: TerrainField
var level: Dictionary
var biome: Dictionary
var rng := RandomNumberGenerator.new()
var _houses: Array[Vector2] = []


func build(level_def: Dictionary, terrain_field: TerrainField) -> Node3D:
	level = level_def
	field = terrain_field
	biome = BIOMES[level.world.get("biome", "greenvale")]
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
	_village(root)
	_vegetation(root)
	_rocks(root)
	return root


# ------------------------------------------------------------ light + sky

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
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.05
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
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 190.0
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
	for pair in [["grass_tex", "grass"], ["forest_tex", "forest"], ["rock_tex", "rock"], ["road_tex", "road"], ["dirt_tex", "dirt"], ["pebble_tex", "pebbles"]]:
		m.set_shader_parameter(pair[0], load(MeshKit.TEX % [pair[1], "albedo"]))
	for pair in [["grass_nrm", "grass"], ["rock_nrm", "rock"], ["road_nrm", "road"]]:
		m.set_shader_parameter(pair[0], load(MeshKit.TEX % [pair[1], "normal"]))
	m.set_shader_parameter("macro_noise", load("res://assets/textures/macro_noise.png"))
	m.set_shader_parameter("grass_tint", biome.grass_tint)
	m.set_shader_parameter("water_y", TerrainField.WATER_Y)
	_terrain_mat = m
	return m


func _water() -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(field.size * 2.0, field.size * 2.0)
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/water.gdshader")
	m.set_shader_parameter("ripple", load("res://assets/textures/water_ripple.png"))
	plane.material = m
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = plane
	mi.position.y = TerrainField.WATER_Y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ------------------------------------------------------------- vegetation

func _clear_of_gameplay(p: Vector2, road: float, river: float, slot: float, objective: float) -> bool:
	if field.road_distance(p) < road or field.river_distance(p) < river or field.objective.distance_to(p) < objective:
		return false
	for h in _houses:
		if h.distance_to(p) < 6.5:
			return false
	for s in field.slots:
		if s.distance_to(p) < slot:
			return false
	return true


func _vegetation(root: Node3D) -> void:
	var leaf_mat := _leaf_material("leafcard_broadleaf", biome.leaf_tint, 0.1)
	var pine_mat := _leaf_material("leafcard_fir", biome.pine_tint, 0.05)
	var core := MeshKit.plain(Color(0.07, 0.11, 0.06), 1.0)
	var bark := MeshKit.pbr("bark", 0.5, Color(0.7, 0.62, 0.55))
	var kinds: Array[Mesh] = []
	for v in 3:  # broadleaf variants
		var a := MeshKit.Assembly.new()
		var trunk_h := 3.4 + v * 0.6
		var crown := Vector3(3.0 + v * 0.3, 2.3, 3.0 + v * 0.3)
		a.add(MeshKit.cyl(0.36, 0.2, trunk_h + 1.0, 6), MeshKit.at(Vector3(0, (trunk_h + 1.0) * 0.5, 0)), bark)
		a.add(MeshKit.blob(1.0, 0.3, 3.1 + v, 7), MeshKit.at(Vector3(0, trunk_h + 1.6, 0), Vector3.ZERO, crown * 0.62), core)
		a.add(MeshKit.leaf_cards(150, crown, 0.5, 100 + v), MeshKit.at(Vector3(0, trunk_h + 1.6, 0)), leaf_mat)
		kinds.append(a.bake())
	for v in 2:  # conifers
		var a := MeshKit.Assembly.new()
		var h := 10.0 + v * 1.5
		a.add(MeshKit.cyl(0.28, 0.08, h, 6), MeshKit.at(Vector3(0, h * 0.5, 0)), bark)
		a.add(MeshKit.cyl(1.7, 0.05, h * 0.8, 8), MeshKit.at(Vector3(0, h * 0.58, 0)), MeshKit.plain(Color(0.09, 0.15, 0.09), 1.0))
		for tier in 6:
			var t := tier / 5.0
			var r := lerpf(2.5, 0.7, t)
			a.add(MeshKit.leaf_cards(22, Vector3(r, 0.45, r), lerpf(0.7, 0.4, t), 200 + v * 10 + tier, 0.55), MeshKit.at(Vector3(0, lerpf(2.6, h - 0.6, t), 0)), pine_mat)
		kinds.append(a.bake())
	var xforms: Array = [[], [], [], [], []]
	var want: int = biome.trees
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
		if not _clear_of_gameplay(p, 5.5, 7.0, 7.5, 23.0):
			continue
		var h := field.height(p.x, p.y)
		if h < 0.4 or h > 26.0 or field.normal(p.x, p.y).y < 0.86:
			continue
		var pine: bool = rng.randf() < float(biome.pine_ratio) + clampf((h - 6.0) * 0.06, 0.0, 0.6)
		var kind: int = (3 + rng.randi() % 2) if pine else rng.randi() % 3
		var s := rng.randf_range(0.8, 1.35)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s)), Vector3(p.x, h - 0.15, p.y))
		xforms[kind].append(xf)
		placed += 1
	for kind in kinds.size():
		root.add_child(_multimesh(kinds[kind], xforms[kind], "Trees%d" % kind))
	# Low shrubs soften meadow edges and river banks.
	var shrub := MeshKit.Assembly.new().add(MeshKit.blob(0.55, 0.4, 21.0, 6, 0.6), MeshKit.at(Vector3(0, 0.3, 0)), core) \
		.add(MeshKit.leaf_cards(9, Vector3(0.9, 0.55, 0.9), 0.6, 300), MeshKit.at(Vector3(0, 0.45, 0)), leaf_mat).bake()
	var shrubs := []
	for i in 420:
		var p := Vector2(rng.randf_range(-field.half, field.half), rng.randf_range(-field.half, field.half))
		if not _clear_of_gameplay(p, 3.6, 4.6, 3.8, 15.0) or field.height(p.x, p.y) < 0.3:
			continue
		var s := rng.randf_range(0.5, 1.3)
		shrubs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, field.height(p.x, p.y), p.y)))
	root.add_child(_multimesh(shrub, shrubs, "Shrubs"))


func _leaf_material(tex: String, tint: Color, wind: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/foliage.gdshader")
	m.set_shader_parameter("leaf_tex", load("res://assets/textures/polyhaven/%s.png" % tex))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("wind", wind)
	return m


func _rocks(root: Node3D) -> void:
	var mat := MeshKit.pbr("wall", 0.55, Color(0.8, 0.8, 0.78))
	var kinds: Array[Mesh] = []
	for v in 3:
		kinds.append(MeshKit.Assembly.new().add(MeshKit.blob(1.0, 0.55, 40.0 + v * 3.7, 7, 0.7), Transform3D.IDENTITY, mat).bake())
	var xforms: Array = [[], [], []]
	for i in int(biome.rocks) * 4:
		var p := Vector2(rng.randf_range(-field.half, field.half), rng.randf_range(-field.half, field.half))
		var by_river := field.river_distance(p) < 7.5
		if not _clear_of_gameplay(p, 4.2, 2.5, 4.2, 15.0):
			continue
		if not by_river and rng.randf() > 0.3:
			continue
		var s := rng.randf_range(0.35, 1.3) * (1.25 if by_river else 1.0)
		var b := Basis.from_euler(Vector3(rng.randf() * 0.5, rng.randf() * TAU, rng.randf() * 0.5)).scaled(Vector3(s, s * rng.randf_range(0.6, 1.0), s * rng.randf_range(0.8, 1.2)))
		xforms[i % 3].append(Transform3D(b, Vector3(p.x, field.height(p.x, p.y) - 0.1 * s, p.y)))
	for v in 3:
		root.add_child(_multimesh(kinds[v], xforms[v], "Rocks%d" % v))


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
	var wall := MeshKit.pbr("wall", 0.3, Color(0.93, 0.9, 0.86))
	var roof := MeshKit.pbr("roof", 0.45, Color(0.5, 0.5, 0.54))
	var wood := MeshKit.pbr("wood", 0.5, Color(0.55, 0.45, 0.36))
	var cloth := MeshKit.plain(Color(0.55, 0.1, 0.1), 0.85)
	var a := MeshKit.Assembly.new()
	# Local frame: +Z points out of the gate toward the road, the bailey extends to -Z.
	var wall_h := 6.5
	var half_w := 15.0
	var depth := 24.0
	for side in [-1.0, 1.0]:
		a.add(MeshKit.box(Vector3(half_w - 2.6, wall_h, 1.8)), MeshKit.at(Vector3(side * (half_w + 2.6) * 0.5, wall_h * 0.5 - 1.0, -1.0)), wall)
		a.add(MeshKit.box(Vector3(1.8, wall_h, depth)), MeshKit.at(Vector3(side * half_w, wall_h * 0.5 - 1.0, -1.0 - depth * 0.5)), wall)
		a.add(MeshKit.cyl(2.7, 2.5, 10.5, 14), MeshKit.at(Vector3(side * 4.4, 4.2, -0.6)), wall)
		a.add(MeshKit.cyl(3.0, 0.1, 4.2, 14), MeshKit.at(Vector3(side * 4.4, 11.5, -0.6)), roof)
		for cz in [-1.0, -1.0 - depth]:
			a.add(MeshKit.cyl(2.5, 2.3, 9.0, 12), MeshKit.at(Vector3(side * half_w, 3.5, cz)), wall)
			a.add(MeshKit.cyl(2.8, 0.1, 3.6, 12), MeshKit.at(Vector3(side * half_w, 9.8, cz)), roof)
		# crenellations
		var x := 7.6
		while x < half_w - 2.4:
			a.add(MeshKit.box(Vector3(0.9, 0.9, 0.5)), MeshKit.at(Vector3(side * x, wall_h - 0.55, -0.35)), wall)
			x += 1.7
		var z := -3.5
		while z > -depth + 1.0:
			a.add(MeshKit.box(Vector3(0.5, 0.9, 0.9)), MeshKit.at(Vector3(side * (half_w + 0.65), wall_h - 0.55, z)), wall)
			z -= 1.7
	a.add(MeshKit.box(Vector3(half_w * 2.0, wall_h, 1.8)), MeshKit.at(Vector3(0, wall_h * 0.5 - 1.0, -1.0 - depth)), wall)
	# gatehouse lintel + doors
	a.add(MeshKit.box(Vector3(4.6, 3.2, 2.6)), MeshKit.at(Vector3(0, 6.2, -0.8)), wall)
	a.add(MeshKit.box(Vector3(3.6, 4.6, 0.35)), MeshKit.at(Vector3(0, 2.3, -1.3)), wood)
	# keep
	a.add(MeshKit.box(Vector3(11.0, 13.0, 9.5)), MeshKit.at(Vector3(0, 5.5, -15.0)), wall)
	a.add(MeshKit.prism(Vector3(12.0, 4.5, 10.5)), MeshKit.at(Vector3(0, 14.2, -15.0)), roof)
	for cx in [-5.5, 5.5]:
		for cz in [-10.4, -19.6]:
			a.add(MeshKit.cyl(1.3, 1.3, 15.0, 10), MeshKit.at(Vector3(cx, 6.5, cz)), wall)
			a.add(MeshKit.cyl(1.6, 0.05, 2.8, 10), MeshKit.at(Vector3(cx, 15.4, cz)), roof)
	# inner buildings
	a.add(MeshKit.box(Vector3(6.0, 3.6, 5.0)), MeshKit.at(Vector3(-9.5, 0.8, -7.0)), wall)
	a.add(MeshKit.prism(Vector3(6.6, 2.6, 5.6)), MeshKit.at(Vector3(-9.5, 3.9, -7.0)), roof)
	a.add(MeshKit.box(Vector3(5.0, 3.2, 6.0)), MeshKit.at(Vector3(9.5, 0.6, -8.0)), wall)
	a.add(MeshKit.prism(Vector3(5.6, 2.4, 6.6)), MeshKit.at(Vector3(9.5, 3.4, -8.0), Vector3(0, 90, 0)), roof)
	# banners
	for side in [-1.0, 1.0]:
		a.add(MeshKit.box(Vector3(1.1, 3.0, 0.08)), MeshKit.at(Vector3(side * 4.4, 6.0, 2.05)), cloth)
	var mi := a.instance()
	mi.name = "Castle"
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
	var stone := MeshKit.pbr("wall", 0.32, Color(0.85, 0.83, 0.8))
	var deck_mat := MeshKit.pbr("road", 0.24, Color(0.9, 0.87, 0.82))
	var asm := MeshKit.Assembly.new()
	var length := 19.0
	var width := 5.4
	asm.add(MeshKit.box(Vector3(width, 0.5, length)), MeshKit.at(Vector3(0, -0.22, 0)), deck_mat)
	for side in [-1.0, 1.0]:
		asm.add(MeshKit.box(Vector3(0.45, 1.0, length)), MeshKit.at(Vector3(side * (width * 0.5 - 0.1), 0.45, 0)), stone)
		asm.add(MeshKit.box(Vector3(0.5, 1.6, length + 0.4)), MeshKit.at(Vector3(side * (width * 0.5 - 0.1), -1.2, 0)), stone)
	for pz in [-5.2, 0.0, 5.2]:
		asm.add(MeshKit.box(Vector3(width + 0.8, 5.5, 1.5)), MeshKit.at(Vector3(0, -3.0, pz)), stone)
	for ez in [-length * 0.5, length * 0.5]:
		asm.add(MeshKit.box(Vector3(width + 1.2, 4.0, 1.6)), MeshKit.at(Vector3(0, -2.2, ez)), stone)
	var mi := asm.instance()
	mi.name = "Bridge"
	mi.transform = Transform3D(Basis.looking_at(Vector3(dir.x, 0, dir.y)), Vector3(c.x, deck_y, c.y))
	return mi


func _village(root: Node3D) -> void:
	var plaster := MeshKit.pbr("wall", 0.4, Color(1.0, 0.95, 0.85))
	var timber := MeshKit.pbr("wood", 0.5, Color(0.5, 0.4, 0.32))
	var roof := MeshKit.pbr("roof", 0.5, Color(0.72, 0.56, 0.48))
	var kinds: Array[Mesh] = []
	for v in 2:
		var w := 5.0 + v * 1.5
		var a := MeshKit.Assembly.new()
		a.add(MeshKit.box(Vector3(w, 3.0, 4.2)), MeshKit.at(Vector3(0, 1.3, 0)), plaster)
		a.add(MeshKit.prism(Vector3(4.9, 2.6, w + 0.7)), MeshKit.at(Vector3(0, 4.1, 0), Vector3(0, 90, 0)), roof)
		a.add(MeshKit.box(Vector3(0.7, 2.2, 0.7)), MeshKit.at(Vector3(w * 0.3, 4.6, 0.8)), plaster)
		a.add(MeshKit.box(Vector3(1.0, 1.9, 0.12)), MeshKit.at(Vector3(-w * 0.15, 0.85, 2.12)), timber)
		for bx in [-w * 0.5, w * 0.5]:
			a.add(MeshKit.box(Vector3(0.22, 3.0, 4.3)), MeshKit.at(Vector3(bx, 1.3, 0)), timber)
		kinds.append(a.bake())
	var placed: Array[Vector2] = []
	var tries := 0
	while placed.size() < 7 and tries < 4000:
		tries += 1
		var p := Vector2(rng.randf_range(-field.half + 8, field.half - 8), rng.randf_range(-field.half + 8, field.half - 8))
		var rd := field.road_distance(p)
		# Cluster the hamlet on the castle side of the river, set back from the road.
		if rd < 7.5 or rd > 13.0 or p.x < 12.0 or not _clear_of_gameplay(p, 7.5, 9.0, 7.0, 0.0):
			continue
		if field.objective.distance_to(p) < 30.0 or field.normal(p.x, p.y).y < 0.97:
			continue
		var ok := true
		for q in placed:
			ok = ok and q.distance_to(p) > 9.0
		if not ok:
			continue
		placed.append(p)
		_houses.append(p)
		var mi := MeshInstance3D.new()
		mi.mesh = kinds[placed.size() % 2]
		mi.position = Vector3(p.x, field.height(p.x, p.y), p.y)
		mi.rotation.y = rng.randf() * TAU
		mi.name = "House%d" % placed.size()
		root.add_child(mi)
