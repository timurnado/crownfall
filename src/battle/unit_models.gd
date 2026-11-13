class_name UnitModels
extends RefCounted
## Blockout enemy figures (one baked mesh per type, cached). They read clearly
## from the strategy camera and keep true proportions; rigged, animated models
## replace them via the asset pipeline without touching gameplay.

static var _cache: Dictionary = {}

const HEIGHT := {
	"goblin_runner": 1.25, "goblin_archer": 1.3, "orc_guard": 2.0, "dark_shaman": 1.9, "harpy": 1.6,
	"siege_brute": 2.7, "stone_troll": 3.2, "cursed_beast": 1.7, "warlord": 3.5,
}


static func height(type_id: String) -> float:
	return HEIGHT.get(type_id, 1.8)


const GLB_PATH := "res://assets/models/enemies/%s.glb"
## Generated vertex colours come out darker than the concept art. CONCEPT_RATIO
## is concept-art luminance / mean vertex-colour luminance per model (measured
## once from the crops); LIGHT scales that for the game's sun and ambient, so
## every model sits at its concept's brightness under game lighting. Tuned on a
## real GPU (software Vulkan renders vertex colours and textures darker).
const LIGHT := 0.62
const CONCEPT_RATIO := {
	"goblin_runner": 1.56, "goblin_archer": 1.65, "orc_guard": 1.79, "dark_shaman": 2.04, "harpy": 1.63,
	"siege_brute": 2.3, "stone_troll": 1.23, "cursed_beast": 1.42, "warlord": 1.63,
}
const GLB_YAW := {"cursed_beast": 90.0}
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
}
## Metres a unit (at true scale) covers per gait cycle, as a fraction of its height.
const STRIDE_LENGTH := 1.1
static var _mats: Dictionary = {}
static var _glb_mat: StandardMaterial3D


static func has_generated(type_id: String) -> bool:
	return ResourceLoader.exists(GLB_PATH % type_id)


static func gait(type_id: String) -> Dictionary:
	return GAIT.get(type_id, {})


## Linear albedo multiplier for the unit shader (the same as the StandardMaterial
## colour, which Godot converts from sRGB).
static func brightness(type_id: String) -> float:
	return Color(_body_brightness(type_id), 0, 0).srgb_to_linear().r


static func _body_brightness(type_id: String) -> float:
	return float(CONCEPT_RATIO.get(type_id, 1.6)) * LIGHT


static func mesh(type_id: String) -> Mesh:
	if not _cache.has(type_id):
		var glb := _glb_mesh(type_id)
		_cache[type_id] = glb if glb else _build(type_id)
	return _cache[type_id]


## Generated model (tools/gen3d) scaled to the unit's height, feet on y = 0,
## facing +Z. Null when there is no model for this enemy.
static var yaw_override := {}


static func _glb_mesh(type_id: String) -> Mesh:
	var path := GLB_PATH % type_id
	if not ResourceLoader.exists(path):
		return null
	var scene: Node = (load(path) as PackedScene).instantiate()
	var found := scene.find_children("*", "MeshInstance3D", true, false)
	var src: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
	scene.free()
	if src == null:
		return null
	var b := _body_brightness(type_id)
	if not _mats.has(b):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.albedo_color = Color(b, b, b)
		m.roughness = 0.85
		_mats[b] = m
	_glb_mat = _mats[b]
	var aabb := src.get_aabb()
	var k := height(type_id) / maxf(aabb.size.y, 0.01)
	var turn := Basis(Vector3.UP, deg_to_rad(float(yaw_override.get(type_id, GLB_YAW.get(type_id, 0.0)))))
	var xf := Transform3D(turn.scaled(Vector3.ONE * k), turn * Vector3(-aabb.get_center().x * k, 0, -aabb.get_center().z * k) * 1.0 + Vector3(0, -aabb.position.y * k, 0))
	# No UVs in generated meshes, so no tangents: copy the surface directly.
	var st := SurfaceTool.new()
	st.append_from(src, 0, xf)
	var out := st.commit()
	out.surface_set_material(0, _glb_mat)
	return out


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
