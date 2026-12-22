class_name UnitModels
extends RefCounted
## Blockout enemy figures (one baked mesh per type, cached). They read clearly
## from the strategy camera and keep true proportions; rigged, animated models
## replace them via the asset pipeline without touching gameplay.

static var _cache: Dictionary = {}

const HEIGHT := {
	"goblin_runner": 1.25, "goblin_archer": 1.3, "orc_guard": 2.0, "dark_shaman": 1.9, "harpy": 1.6,
	"siege_brute": 2.7, "stone_troll": 3.2, "cursed_beast": 1.7, "warlord": 3.5,
	"cinder_colossus": 4.4, "cinder_spawn": 1.0, "ancient_dragon": 4.4,
}


## Drawn larger than life where small figures would melt into the ground from
## the strategy camera (the sim and hit radii do not change). Goblins and the
## Cinder Spawn most, mid-sized units a little, the big ones not at all.
const READ_SCALE := {
	"goblin_runner": 1.4, "goblin_archer": 1.4, "cinder_spawn": 1.35, "harpy": 1.25,
	"orc_guard": 1.15, "dark_shaman": 1.15, "cursed_beast": 1.2,
}
## One colour per type for the rim light (unit.gdshader `accent`): from the
## game camera every type reads as its own colour, not as one grey crowd.
const ACCENT := {
	"goblin_runner": Color(0.95, 0.85, 0.2), "goblin_archer": Color(0.35, 0.95, 0.45),
	"orc_guard": Color(0.35, 0.6, 1.0), "dark_shaman": Color(0.75, 0.35, 1.0),
	"harpy": Color(1.0, 0.6, 0.85), "siege_brute": Color(1.0, 0.5, 0.15),
	"stone_troll": Color(0.6, 0.9, 0.95), "cursed_beast": Color(1.0, 0.2, 0.6),
	"warlord": Color(1.0, 0.2, 0.15), "cinder_colossus": Color(1.0, 0.45, 0.1),
	"cinder_spawn": Color(1.0, 0.65, 0.1), "ancient_dragon": Color(0.5, 0.85, 1.0),
}


static func height(type_id: String) -> float:
	return HEIGHT.get(type_id, 1.8) * READ_SCALE.get(type_id, 1.0)


static func accent(type_id: String) -> Color:
	return ACCENT.get(type_id, Color(0.9, 0.85, 0.7))


const GLB_PATH := "res://assets/models/enemies/%s.glb"
## Low-detail versions (25 % of the triangles, cut from the raw model with
## tools/gen3d/decimate_glb.py): drawn at far zoom and for every unit's shadow,
## so a crowd of 150 stays inside the phone triangle budget.
const LOD_PATH := "res://assets/models/enemies/lod/%s.glb"
## Generated vertex colours come out darker than the concept art. CONCEPT_RATIO
## is concept-art luminance / mean vertex-colour luminance per model (measured
## once from the crops); LIGHT scales that for the game's sun and ambient, so
## every model sits at its concept's brightness under game lighting. Tuned on a
## real GPU (software Vulkan renders vertex colours and textures darker).
const LIGHT := 0.62
const CONCEPT_RATIO := {
	"goblin_runner": 1.57, "goblin_archer": 1.43, "orc_guard": 1.84, "dark_shaman": 1.57, "harpy": 1.35,
	"siege_brute": 2.09, "stone_troll": 1.23, "cursed_beast": 1.2, "warlord": 1.87,
	"cinder_colossus": 1.7, "cinder_spawn": 1.46, "ancient_dragon": 1.26,
}
## The Cinder Spawn was drawn side-on, the beast and the dragon in three-quarter
## view (measured: body axis 63° off +Z), so they are turned to face +Z.
const GLB_YAW := {"cursed_beast": 63.0, "cinder_spawn": -90.0, "ancient_dragon": 63.0}
## Gait for unit.gdshader, from each model's proportions (width and leg gap by
## height, measured on the meshes): hip height, where the arms start, swing.
const GAIT := {
	"goblin_runner": {"hip": 0.42, "arm_x": 0.2, "stride": 0.5},
	"goblin_archer": {"hip": 0.42, "arm_x": 0.16, "stride": 0.45},
	"orc_guard": {"hip": 0.42, "arm_x": 0.18, "stride": 0.38},
	"dark_shaman": {"hip": 0.38, "stride": 0.16, "sway": 0.6},  # robe: hem shuffles
	"harpy": {"hip": 0.35, "stride": 0.0, "wings": 1.0},
	"siege_brute": {"hip": 0.4, "arm_x": 0.2, "stride": 0.32},
	"stone_troll": {"hip": 0.33, "arm_x": 0.3, "stride": 0.3, "shoulder": 0.72},
	"cursed_beast": {"hip": 0.45, "stride": 0.45, "quad": 1.0, "sway": 0.4},
	"warlord": {"hip": 0.42, "arm_x": 0.18, "stride": 0.3},
	"cinder_colossus": {"hip": 0.46, "arm_x": 0.17, "stride": 0.24, "shoulder": 0.78, "sway": 0.5},
	"cinder_spawn": {"hip": 0.5, "stride": 0.5, "quad": 1.0, "sway": 0.4},
	"ancient_dragon": {"hip": 0.2, "stride": 0.0, "wings": 1.0},
}
## Enemies with a model built in code with vertex colours, drawn with unit.gdshader
## like the generated ones. The dragon now has a generated model (2026-11-18);
## the code one is the fallback when the GLB is missing.
const CODE_MODELS := ["ancient_dragon"]
## Metres a unit (at true scale) covers per gait cycle, as a fraction of its height.
const STRIDE_LENGTH := 1.1
static var _mats: Dictionary = {}
static var _glb_mat: StandardMaterial3D

## Hunyuan3D-2mini models (tools/gen3d/hunyuan_shape.py + hunyuan_color.py), kept
## apart from the TripoSR ones because of their licence: Tencent's terms exclude
## the EU, the UK and South Korea (docs/ASSET_REGISTER.md). One project setting,
## towerward/models/hunyuan_enemies (default off), turns them on; an enemy with no
## Hunyuan file keeps its TripoSR model. Off, a build ships nothing of Hunyuan's
## on screen and can go to every store (the export may still exclude the folder).
const HY_SETTING := "towerward/models/hunyuan_enemies"
const HY_PATH := "res://assets/units_hunyuan/%s.glb"
const HY_LOD_PATH := "res://assets/units_hunyuan/lod/%s.glb"
static var use_hunyuan: bool = bool(ProjectSettings.get_setting(HY_SETTING, false))
## Brightness ratios (concept / vertex luminance) of the Hunyuan models: their
## colours are projected from the concept itself, so they sit near 1.
const HY_RATIO := {"orc_guard": 1.45, "goblin_runner": 1.47, "goblin_archer": 1.5,
	"dark_shaman": 1.2, "harpy": 1.4, "siege_brute": 1.45,
	"cursed_beast": 1.15, "warlord": 1.45, "stone_troll": 1.1,
	"ancient_dragon": 1.6}
## Milder grade than the TripoSR one: projected colours are not washed out.
const HY_GRADE_DEFAULT := {"sat": 1.2, "con": 1.25, "metal": 1.15}
const HY_GRADE := {
	"goblin_runner": {"sat": 2.0, "con": 1.3, "metal": 1.15},
	"goblin_archer": {"sat": 2.0, "con": 1.3, "metal": 1.15},
	"dark_shaman": {"sat": 1.8, "con": 1.3, "metal": 1.15},
	"cursed_beast": {"sat": 2.1, "con": 1.45, "metal": 1.0},
}
## Hunyuan drew the beast side-on (head toward -X) from its three-quarter concept;
## the dragon came out facing +Z. The Cinder Spawn and Colossus keep their TripoSR
## models (Hunyuan's were no better: a ground plate under the spawn, less lava on
## the colossus), so they have no Hunyuan file.
const HY_YAW := {"cursed_beast": 90.0}
const HY_GAIT := {}


## Switch model sets (tools, tests); clears the cached meshes.
static func set_hunyuan(on: bool) -> void:
	use_hunyuan = on
	_cache.clear()


## True when this enemy is drawn with its Hunyuan model right now.
static func is_hunyuan(type_id: String) -> bool:
	return use_hunyuan and ResourceLoader.exists(HY_PATH % type_id)


static func glb_path(type_id: String, low := false) -> String:
	if is_hunyuan(type_id):
		return (HY_LOD_PATH if low else HY_PATH) % type_id
	return (LOD_PATH if low else GLB_PATH) % type_id


static func grade(type_id: String) -> Dictionary:
	if is_hunyuan(type_id):
		return HY_GRADE.get(type_id, HY_GRADE_DEFAULT)
	return GRADE.get(type_id, {})


static func has_generated(type_id: String) -> bool:
	return type_id in CODE_MODELS or ResourceLoader.exists(GLB_PATH % type_id)


## Models whose lava is marked to glow (vertex alpha 0.85, tools/gen3d/mark_glow.py):
## the enemy card draws them with the unit shader too, so the cracks glow there.
const GLOWS := ["cinder_colossus", "cinder_spawn"]


static func gait(type_id: String) -> Dictionary:
	if is_hunyuan(type_id) and HY_GAIT.has(type_id):
		return HY_GAIT[type_id]
	return GAIT.get(type_id, {})


## Linear albedo multiplier for the unit shader (the same as the StandardMaterial
## colour, which Godot converts from sRGB).
static func brightness(type_id: String) -> float:
	return Color(_body_brightness(type_id), 0, 0).srgb_to_linear().r


static func _body_brightness(type_id: String) -> float:
	var ratio: float = HY_RATIO.get(type_id, 1.1) if is_hunyuan(type_id) else CONCEPT_RATIO.get(type_id, 1.6)
	return ratio * LIGHT


static func mesh(type_id: String) -> Mesh:
	if not _cache.has(type_id):
		var glb := _glb_mesh(type_id)
		if glb == null and type_id in CODE_MODELS:
			glb = _code_model(type_id)
		_cache[type_id] = glb if glb else _build(type_id)
	return _cache[type_id]


## The low-detail mesh, or the full one when there is none (blockout figures
## are already light).
static func low_mesh(type_id: String) -> Mesh:
	var key := type_id + "|low"
	if not _cache.has(key):
		var low := _glb_mesh(type_id, true)
		if low == null and type_id in CODE_MODELS:
			low = _code_model(type_id, true)
		_cache[key] = low if low else mesh(type_id)
	return _cache[key]


## Generated model (tools/gen3d) scaled to the unit's height, feet on y = 0,
## facing +Z. Null when there is no model for this enemy.
static var yaw_override := {}


static func _load_glb(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var scene: Node = (load(path) as PackedScene).instantiate()
	var found := scene.find_children("*", "MeshInstance3D", true, false)
	var src: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
	scene.free()
	return src


static func _glb_mesh(type_id: String, low := false) -> Mesh:
	var src := _load_glb(glb_path(type_id))
	if src == null:
		return null
	var geo := _load_glb(glb_path(type_id, true)) if low else src
	if geo == null:
		return null
	_glb_mat = _vertex_colour_material(type_id)
	var aabb := src.get_aabb()
	var k := height(type_id) / maxf(aabb.size.y, 0.01)
	var yaw: float = (HY_YAW if is_hunyuan(type_id) else GLB_YAW).get(type_id, 0.0)
	var turn := Basis(Vector3.UP, deg_to_rad(float(yaw_override.get(type_id, yaw))))
	var xf := Transform3D(turn.scaled(Vector3.ONE * k), turn * Vector3(-aabb.get_center().x * k, 0, -aabb.get_center().z * k) * 1.0 + Vector3(0, -aabb.position.y * k, 0))
	# No UVs in generated meshes, so no tangents: copy the surface directly.
	# Placed by the full model's bounds, so both detail levels line up exactly.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(geo, 0, xf)
	st.deindex()
	# The generated files carry no normals, so units had no shading of their own
	# (one constant direction, or a zero vector). Smooth ones, by shared position.
	if geo.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] == null:
		st.generate_normals()
	_add_weapons(st, type_id)
	var out := _graded(st.commit(), type_id)
	out.surface_set_material(0, _glb_mat)
	return out


## Colour grade of the generated vertex colours, per enemy, so each reads like
## its concept from the game camera instead of soft and grey: `sat` scales
## saturation (goblin green, leather brown, crystal magenta), `con` pushes each
## colour away from the model's mean brightness (dark leather and hair against
## lit skin and steel), `metal` lifts bright grey parts (blades, helmets, armour)
## so weapons and helmets stand out. Measured against the solo concepts.
const GRADE := {
	"goblin_runner": {"sat": 2.4, "con": 1.45, "metal": 1.25},
	"goblin_archer": {"sat": 2.4, "con": 1.45, "metal": 1.25},
	"orc_guard": {"sat": 1.5, "con": 1.4, "metal": 1.12},
	"dark_shaman": {"sat": 1.7, "con": 1.45, "metal": 1.2},
	"harpy": {"sat": 1.6, "con": 1.4, "metal": 1.1},
	"siege_brute": {"sat": 1.5, "con": 1.35, "metal": 1.05},
	"stone_troll": {"sat": 1.5, "con": 1.35, "metal": 1.0},
	"cursed_beast": {"sat": 1.7, "con": 1.5, "metal": 1.0},
	"warlord": {"sat": 1.6, "con": 1.4, "metal": 1.12},
	"cinder_colossus": {"sat": 1.2, "con": 1.25, "metal": 1.0},
	"cinder_spawn": {"sat": 1.2, "con": 1.25, "metal": 1.0},
	"ancient_dragon": {"sat": 1.45, "con": 1.35, "metal": 1.1},
}


static func _graded(m: ArrayMesh, type_id: String) -> ArrayMesh:
	var g := grade(type_id)
	if g.is_empty() or m.get_surface_count() == 0:
		return m
	var arrays := m.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_COLOR] == null:
		return m
	arrays[Mesh.ARRAY_COLOR] = grade_colours(arrays[Mesh.ARRAY_COLOR], g)
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## The grade itself (sRGB colours in, sRGB out, alpha kept: it marks glow and held parts).
static func grade_colours(cols: PackedColorArray, g: Dictionary) -> PackedColorArray:
	var mean := 0.0
	for c in cols:
		mean += c.get_luminance()
	mean /= maxf(cols.size(), 1)
	var sat: float = g.get("sat", 1.0)
	var con: float = g.get("con", 1.0)
	var metal: float = g.get("metal", 1.0)
	var out := PackedColorArray()
	out.resize(cols.size())
	for i in cols.size():
		var c := cols[i]
		var l := c.get_luminance()
		var grey := Color(l, l, l)
		var s := maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
		var v := grey + (c - grey) * sat
		var l2 := maxf(mean + (l - mean) * con, 0.02)
		var k := l2 / maxf(l, 0.02)
		if s < 0.1 and l > mean:
			k *= metal
		out[i] = Color(clampf(v.r * k, 0.0, 1.0), clampf(v.g * k, 0.0, 1.0), clampf(v.b * k, 0.0, 1.0), c.a)
	return out


## Plain material for vertex-coloured unit meshes outside a UnitBatch (portraits).
static func _vertex_colour_material(type_id: String) -> StandardMaterial3D:
	var b := _body_brightness(type_id)
	if not _mats.has(b):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.albedo_color = Color(b, b, b)
		m.roughness = 0.85
		_mats[b] = m
	return _mats[b]


## Thin parts TripoSR melts, drawn in code and baked
## into the unit mesh so they move with it. Vertex alpha tells unit.gdshader what
## a part is: 1 body, 0.5 held (swings rigidly with the arm, never as a leg),
## 0 held and glowing. Colours are sRGB like the generated vertex colours.
## Positions are in the model's frame (feet at 0, facing +Z), hands measured on the meshes.
## The solo-concept models (2026-11-18) keep their own weapons: the goblins'
## knife and bow, the orc's sword and shield, the shaman's staff, the brute's
## tower shield and the warlord's axe come out of TripoSR whole.
const IRON := Color(0.33, 0.33, 0.36, 0.5)
const WOOD := Color(0.22, 0.15, 0.09, 0.5)


static func _add_weapons(_st: SurfaceTool, _type_id: String) -> void:
	# Every generated enemy now carries its own weapon (see above). Kept, with
	# _shaft and _part, for the next model whose weapon melts.
	pass


## A cylinder from a to b.
static func _shaft(st: SurfaceTool, a: Vector3, b: Vector3, r: float, color: Color) -> void:
	var d := b - a
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	_part(st, MeshKit.cyl(r, r, d.length(), 5), Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5), color)


static func _part(st: SurfaceTool, mesh: Mesh, xf: Transform3D, color: Color) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var order: Array = Array(idx) if not idx.is_empty() else range(verts.size())
	var nb := xf.basis.inverse().transposed()  # correct normals under non-uniform scale (flat blades)
	for i in order:
		st.set_color(color)
		st.set_normal((nb * norms[i]).normalized())
		st.add_vertex(xf * verts[i])


static func _biped(a: MeshKit.Assembly, h: float, bulk: float, skin: Material, cloth: Material) -> void:
	var leg := h * 0.4
	for side in [-1.0, 1.0]:
		a.add(MeshKit.cyl(0.11 * bulk, 0.14 * bulk, leg, 6), MeshKit.at(Vector3(side * 0.17 * bulk, leg * 0.5, 0)), cloth)
		a.add(MeshKit.cyl(0.1 * bulk, 0.08 * bulk, h * 0.36, 6), MeshKit.at(Vector3(side * 0.42 * bulk, h * 0.6, 0.05), Vector3(12, 0, side * -8)), skin)
	a.add(MeshKit.cyl(0.3 * bulk, 0.36 * bulk, h * 0.38, 8), MeshKit.at(Vector3(0, leg + h * 0.19, 0)), cloth)
	a.add(MeshKit.sphere(h * 0.115, 8), MeshKit.at(Vector3(0, h * 0.9, 0.03)), skin)


static func _build(t: String) -> Mesh:
	var a := MeshKit.Assembly.new()
	var h: float = height(t)
	var goblin := MeshKit.plain(Color(0.42, 0.52, 0.22), 0.8)
	var orc := MeshKit.plain(Color(0.28, 0.38, 0.2), 0.8)
	var leather := MeshKit.plain(Color(0.32, 0.22, 0.14), 0.9)
	var iron := MeshKit.plain(Color(0.33, 0.34, 0.37), 0.4, 0.85)
	var dark_iron := MeshKit.plain(Color(0.12, 0.12, 0.14), 0.45, 0.8)
	var wood := MeshKit.plain(Color(0.36, 0.26, 0.16), 0.9)
	match t:
		"goblin_runner":
			_biped(a, h, 0.8, goblin, leather)
			for side in [-1.0, 1.0]:
				a.add(MeshKit.cyl(0.02, 0.07, 0.3, 4), MeshKit.at(Vector3(side * 0.2, h * 0.93, 0), Vector3(0, 0, side * -70)), goblin)
			a.add(MeshKit.box(Vector3(0.04, 0.5, 0.08)), MeshKit.at(Vector3(0.36, h * 0.55, 0.3), Vector3(60, 0, 0)), iron)
		"goblin_archer":
			_biped(a, h, 0.8, goblin, MeshKit.plain(Color(0.25, 0.3, 0.2), 0.9))
			for side in [-1.0, 1.0]:
				a.add(MeshKit.cyl(0.02, 0.07, 0.3, 4), MeshKit.at(Vector3(side * 0.2, h * 0.93, 0), Vector3(0, 0, side * -70)), goblin)
			a.add(MeshKit.box(Vector3(0.04, 1.0, 0.05)), MeshKit.at(Vector3(-0.38, h * 0.6, 0.3)), wood)
			a.add(MeshKit.box(Vector3(0.14, 0.5, 0.14)), MeshKit.at(Vector3(0.1, h * 0.62, -0.26), Vector3(0, 0, 18)), leather)
		"orc_guard":
			_biped(a, h, 1.25, orc, iron)
			a.add(MeshKit.cyl(0.26, 0.28, 0.2, 8), MeshKit.at(Vector3(0, h * 0.97, 0.03)), iron)
			a.add(MeshKit.cyl(0.55, 0.55, 0.08, 12), MeshKit.at(Vector3(-0.45, h * 0.58, 0.42), Vector3(90, 0, 0)), wood)
			a.add(MeshKit.cyl(0.14, 0.14, 0.1, 8), MeshKit.at(Vector3(-0.45, h * 0.58, 0.47), Vector3(90, 0, 0)), iron)
			a.add(MeshKit.box(Vector3(0.07, 1.1, 0.12)), MeshKit.at(Vector3(0.58, h * 0.62, 0.25), Vector3(35, 0, 0)), iron)
		"dark_shaman":
			var robe := MeshKit.plain(Color(0.2, 0.12, 0.26), 0.95)
			a.add(MeshKit.cyl(0.55, 0.22, h * 0.8, 9), MeshKit.at(Vector3(0, h * 0.4, 0)), robe)
			a.add(MeshKit.sphere(0.24, 8), MeshKit.at(Vector3(0, h * 0.86, 0)), robe)
			a.add(MeshKit.sphere(0.14, 6), MeshKit.at(Vector3(0, h * 0.84, 0.14)), MeshKit.plain(Color(0.5, 0.6, 0.45), 0.8))
			a.add(MeshKit.cyl(0.04, 0.04, h * 1.15, 5), MeshKit.at(Vector3(0.48, h * 0.57, 0.15)), wood)
			a.add(MeshKit.sphere(0.17, 8), MeshKit.at(Vector3(0.48, h * 1.2, 0.15)), MeshKit.plain(Color(0.5, 1.0, 0.5), 0.3, 0.0, 2.5))
		"harpy":
			var feather := MeshKit.plain(Color(0.46, 0.36, 0.3), 0.9)
			a.add(MeshKit.cyl(0.2, 0.28, 0.9, 7), MeshKit.at(Vector3(0, 0.75, 0), Vector3(55, 0, 0)), feather)
			a.add(MeshKit.sphere(0.2, 8), MeshKit.at(Vector3(0, 1.1, 0.45)), MeshKit.plain(Color(0.75, 0.62, 0.55), 0.8))
			for side in [-1.0, 1.0]:
				a.add(MeshKit.box(Vector3(1.5, 0.06, 0.7)), MeshKit.at(Vector3(side * 0.9, 0.95, -0.05), Vector3(0, side * -10, side * 14)), feather)
				a.add(MeshKit.box(Vector3(0.9, 0.05, 0.5)), MeshKit.at(Vector3(side * 2.0, 1.2, -0.2), Vector3(0, side * -22, side * 8)), feather)
				a.add(MeshKit.cyl(0.04, 0.03, 0.5, 4), MeshKit.at(Vector3(side * 0.14, 0.3, -0.3)), MeshKit.plain(Color(0.7, 0.6, 0.2), 0.7))
		"siege_brute":
			_biped(a, h, 1.7, orc, dark_iron)
			a.add(MeshKit.box(Vector3(1.25, 0.95, 0.75)), MeshKit.at(Vector3(0, h * 0.62, 0)), dark_iron)
			a.add(MeshKit.box(Vector3(1.2, 1.9, 0.14)), MeshKit.at(Vector3(0, h * 0.42, 0.6)), iron)
			a.add(MeshKit.cyl(0.33, 0.36, 0.3, 8), MeshKit.at(Vector3(0, h * 0.97, 0.03)), dark_iron)
			for side in [-1.0, 1.0]:
				a.add(MeshKit.cyl(0.02, 0.09, 0.5, 5), MeshKit.at(Vector3(side * 0.38, h * 1.05, 0), Vector3(0, 0, side * -40)), MeshKit.plain(Color(0.85, 0.8, 0.7), 0.6))
		"stone_troll":
			var stone := MeshKit.pbr("wall", 0.8, Color(0.62, 0.64, 0.6))
			a.add(MeshKit.blob(1.0, 0.25, 51.0, 8), MeshKit.at(Vector3(0, h * 0.55, 0), Vector3.ZERO, Vector3(0.95, 1.1, 0.8)), stone)
			a.add(MeshKit.blob(0.42, 0.25, 53.0, 7), MeshKit.at(Vector3(0, h * 0.95, 0.25)), stone)
			for side in [-1.0, 1.0]:
				a.add(MeshKit.blob(0.42, 0.3, 55.0, 7), MeshKit.at(Vector3(side * 1.1, h * 0.5, 0.15), Vector3.ZERO, Vector3(0.8, 1.9, 0.8)), stone)
				a.add(MeshKit.cyl(0.3, 0.38, h * 0.3, 7), MeshKit.at(Vector3(side * 0.45, h * 0.15, 0)), stone)
			a.add(MeshKit.blob(0.5, 0.4, 57.0, 6), MeshKit.at(Vector3(0.2, h * 0.9, -0.5)), MeshKit.plain(Color(0.3, 0.42, 0.2), 0.95))
		"cursed_beast":
			var hide := MeshKit.plain(Color(0.16, 0.1, 0.2), 0.7)
			var curse := MeshKit.plain(Color(0.95, 0.25, 0.85), 0.3, 0.0, 2.2)
			a.add(MeshKit.blob(0.62, 0.2, 61.0, 8), MeshKit.at(Vector3(0, 1.0, 0), Vector3.ZERO, Vector3(0.9, 0.85, 1.7)), hide)
			a.add(MeshKit.blob(0.4, 0.2, 63.0, 7), MeshKit.at(Vector3(0, 1.25, 1.05)), hide)
			for sx in [-1.0, 1.0]:
				for sz in [-0.6, 0.65]:
					a.add(MeshKit.cyl(0.13, 0.1, 0.9, 6), MeshKit.at(Vector3(sx * 0.4, 0.45, sz)), hide)
				a.add(MeshKit.sphere(0.07, 6), MeshKit.at(Vector3(sx * 0.16, 1.36, 1.38)), curse)
			for i in 5:
				a.add(MeshKit.cyl(0.01, 0.1, 0.55, 4), MeshKit.at(Vector3(0, 1.62, 0.7 - i * 0.38), Vector3(-18, 0, 0)), curse)
		"warlord":
			var plate := MeshKit.plain(Color(0.2, 0.19, 0.2), 0.35, 0.9)
			var red := MeshKit.plain(Color(0.6, 0.08, 0.06), 0.9)
			var gold := MeshKit.plain(Color(0.95, 0.72, 0.25), 0.3, 1.0)
			_biped(a, h, 1.8, orc, plate)
			a.add(MeshKit.box(Vector3(1.5, 1.1, 0.85)), MeshKit.at(Vector3(0, h * 0.64, 0)), plate)
			a.add(MeshKit.box(Vector3(1.5, h * 0.62, 0.08)), MeshKit.at(Vector3(0, h * 0.45, -0.48), Vector3(-8, 0, 0)), red)
			a.add(MeshKit.cyl(0.42, 0.44, 0.34, 8), MeshKit.at(Vector3(0, h * 0.97, 0.03)), plate)
			a.add(MeshKit.cyl(0.46, 0.46, 0.1, 8), MeshKit.at(Vector3(0, h * 1.02, 0.03)), gold)
			for side in [-1.0, 1.0]:
				a.add(MeshKit.cyl(0.02, 0.12, 0.8, 5), MeshKit.at(Vector3(side * 0.5, h * 1.06, 0), Vector3(0, 0, side * -35)), gold)
				a.add(MeshKit.sphere(0.36, 7), MeshKit.at(Vector3(side * 0.85, h * 0.78, 0)), plate)
			a.add(MeshKit.cyl(0.06, 0.06, h * 0.95, 5), MeshKit.at(Vector3(1.05, h * 0.55, 0.3)), wood)
			a.add(MeshKit.box(Vector3(0.08, 0.9, 1.1)), MeshKit.at(Vector3(1.05, h * 0.95, 0.5)), iron)
			a.add(MeshKit.cyl(0.04, 0.04, 2.2, 5), MeshKit.at(Vector3(-0.3, h * 1.0, -0.5)), wood)
			a.add(MeshKit.box(Vector3(0.9, 1.1, 0.05)), MeshKit.at(Vector3(-0.78, h * 1.12, -0.5)), red)
	return a.bake()


# ------------------------------------------------------------ code-built models

## A model generated from a file (tools/gen3d), as opposed to one built in code.
static func is_glb(type_id: String) -> bool:
	return ResourceLoader.exists(GLB_PATH % type_id)


## low: the far-zoom version, with fewer sides on every round part.
static func _code_model(type_id: String, low := false) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match type_id:
		"ancient_dragon":
			_dragon(st, 0.4 if low else 1.0)
	var out := st.commit()
	out.surface_set_material(0, _vertex_colour_material(type_id))
	return out


## The Ancient Dragon, a stand-in until the owner's concept is turned into a
## model: frost-blue scales, pale belly, bone horns, glowing ice eyes, long tail,
## two bat wings with bone fingers and a two-sided membrane. Laid out for the
## wing mask in unit.gdshader (h = 2.4): only the wings rise above 0.5 h away
## from the spine, so the body, neck and tail stay rigid while the wings beat
## about the spine at 0.6 h.
static func _dragon(st: SurfaceTool, detail := 1.0) -> void:
	var seg := func(n: int) -> int: return maxi(3, int(round(n * detail)))
	var fine := detail >= 1.0  # spines, eyes, finger bones and claws: too small to see at far zoom
	var scale_c := Color(0.30, 0.42, 0.55, 1.0)
	var dark := Color(0.17, 0.24, 0.33, 1.0)
	var belly := Color(0.66, 0.72, 0.76, 1.0)
	var bone := Color(0.86, 0.82, 0.70, 1.0)
	var skin := Color(0.22, 0.34, 0.48, 1.0)
	var eye := Color(0.55, 0.9, 1.0, 0.85)  # alpha 0.85: glows in unit.gdshader
	# Body and chest: a long barrel, deeper at the shoulders, with a pale belly.
	_part(st, MeshKit.blob(1.0, 0.08, 71.0, seg.call(12)), MeshKit.at(Vector3(0, 0.8, -0.1), Vector3.ZERO, Vector3(0.6, 0.4, 1.3)), scale_c)
	_part(st, MeshKit.blob(1.0, 0.06, 73.0, seg.call(10)), MeshKit.at(Vector3(0, 0.66, 0.0), Vector3.ZERO, Vector3(0.48, 0.28, 1.1)), belly)
	_part(st, MeshKit.sphere(0.44, seg.call(10)), MeshKit.at(Vector3(0, 0.88, 0.85)), scale_c)
	# Neck forward and a little up, the head low enough to stay out of the wing mask.
	var neck := PackedVector3Array([Vector3(0, 0.9, 1.0), Vector3(0, 0.98, 1.55), Vector3(0, 1.05, 2.05), Vector3(0, 1.08, 2.4)])
	_part(st, MeshKit.tube(neck, PackedFloat32Array([0.32, 0.25, 0.2, 0.18]), seg.call(8)), Transform3D.IDENTITY, scale_c)
	_part(st, MeshKit.blob(1.0, 0.05, 75.0, seg.call(10)), MeshKit.at(Vector3(0, 1.1, 2.62), Vector3.ZERO, Vector3(0.24, 0.2, 0.36)), scale_c)
	_part(st, MeshKit.box(Vector3(0.3, 0.12, 0.5)), MeshKit.at(Vector3(0, 1.0, 2.86), Vector3(8, 0, 0)), dark)  # snout and jaw
	for sx in [-1.0, 1.0]:
		if fine:
			_part(st, MeshKit.sphere(0.055, seg.call(6)), MeshKit.at(Vector3(sx * 0.15, 1.17, 2.78)), eye)
		# Swept-back horns.
		_part(st, MeshKit.tube(PackedVector3Array([Vector3(sx * 0.12, 1.22, 2.5), Vector3(sx * 0.2, 1.3, 2.2), Vector3(sx * 0.24, 1.32, 1.9)]),
			PackedFloat32Array([0.07, 0.045, 0.01]), seg.call(5)), Transform3D.IDENTITY, bone)
	# Spines along the neck and back (kept low: they must not flap).
	for i in (7 if fine else 0):
		var z := 2.2 - i * 0.48
		var y := 1.12 if z > 1.0 else 1.18 - (1.0 - z) * 0.05
		_part(st, MeshKit.cyl(0.07, 0.0, 0.2, 4), MeshKit.at(Vector3(0, y, z), Vector3(-35, 0, 0)), bone)
	# Tail: long and tapering, ending in an ice-blade spade.
	var tail := PackedVector3Array([Vector3(0, 0.82, -1.2), Vector3(0, 0.74, -1.9), Vector3(0.12, 0.62, -2.6), Vector3(0.05, 0.5, -3.3), Vector3(-0.1, 0.42, -3.9)])
	_part(st, MeshKit.tube(tail, PackedFloat32Array([0.32, 0.24, 0.16, 0.1, 0.05]), seg.call(7)), Transform3D.IDENTITY, scale_c)
	_part(st, MeshKit.prism(Vector3(0.5, 0.42, 0.06)), MeshKit.at(Vector3(-0.12, 0.42, -4.1), Vector3(-90, 0, 0)), Color(0.7, 0.9, 1.0, 0.85))
	# Legs tucked under the body, claws forward.
	for sx in [-1.0, 1.0]:
		for z in [0.65, -0.75]:
			_part(st, MeshKit.tube(PackedVector3Array([Vector3(sx * 0.36, 0.62, z), Vector3(sx * 0.42, 0.3, z + 0.12), Vector3(sx * 0.4, 0.06, z + 0.3)]),
				PackedFloat32Array([0.16, 0.1, 0.07]), seg.call(6)), Transform3D.IDENTITY, dark)
	# Wings: arm bone shoulder -> elbow -> tip, three fingers back to the trailing
	# edge, membrane between them (both faces, darker underneath).
	for sx in [-1.0, 1.0]:
		var S := Vector3(sx * 0.45, 1.1, 0.55)
		var E := Vector3(sx * 1.9, 1.62, 0.32)
		var T := Vector3(sx * 4.3, 1.95, -0.5)
		var trail := [Vector3(sx * 3.5, 1.78, -1.5), Vector3(sx * 2.5, 1.6, -1.85), Vector3(sx * 1.35, 1.38, -1.45), Vector3(sx * 0.45, 1.1, -0.55)]
		_part(st, MeshKit.tube(PackedVector3Array([S, E, T]), PackedFloat32Array([0.11, 0.07, 0.025]), seg.call(6)), Transform3D.IDENTITY, dark)
		if fine:
			_part(st, MeshKit.cyl(0.0, 0.07, 0.35, 4), Transform3D(Basis.looking_at(T - E).rotated(Basis.looking_at(T - E).x, -PI / 2), T + (T - E).normalized() * 0.12), bone)
		for f in (3 if fine else 0):
			_part(st, MeshKit.tube(PackedVector3Array([E, trail[f]]), PackedFloat32Array([0.05, 0.02]), seg.call(4)), Transform3D.IDENTITY, dark)
		var poly := [S, E, T] + trail
		var top := Color(0.24, 0.36, 0.5, 1.0)
		var under := Color(0.36, 0.5, 0.62, 1.0)  # thin membrane: the underside catches the light through it
		# Fan from the elbow over the outer panels, then the inner panel from the shoulder.
		var tris := [[E, T, poly[3]], [E, poly[3], poly[4]], [E, poly[4], poly[5]], [E, poly[5], poly[6]], [S, E, poly[6]]]
		for t in tris:
			var n: Vector3 = (t[1] - t[0]).cross(t[2] - t[0]).normalized()
			if n.y < 0.0:
				n = -n
			_tri(st, t[0], t[1], t[2], n, top)
			_tri(st, t[0], t[1], t[2], -n, under)


## One flat triangle facing `n` (wound to suit cull_back), in a vertex colour.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for v in [a, b, c]:
		st.set_color(color)
		st.set_normal(n)
		st.add_vertex(v)
