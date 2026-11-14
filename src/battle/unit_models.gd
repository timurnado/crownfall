class_name UnitModels
extends RefCounted
## Blockout enemy figures (one baked mesh per type, cached). They read clearly
## from the strategy camera and keep true proportions; rigged, animated models
## replace them via the asset pipeline without touching gameplay.

static var _cache: Dictionary = {}

const HEIGHT := {
	"goblin_runner": 1.25, "goblin_archer": 1.3, "orc_guard": 2.0, "dark_shaman": 1.9, "harpy": 1.6,
	"siege_brute": 2.7, "stone_troll": 3.2, "cursed_beast": 1.7, "warlord": 3.5,
	"cinder_colossus": 4.4, "cinder_spawn": 1.0,
}


static func height(type_id: String) -> float:
	return HEIGHT.get(type_id, 1.8)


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
	"cinder_colossus": {"hip": 0.36, "arm_x": 0.27, "stride": 0.24, "shoulder": 0.7, "sway": 0.5},
	"cinder_spawn": {"hip": 0.4, "arm_x": 0.24, "stride": 0.55, "shoulder": 0.66},
}
## Metres a unit (at true scale) covers per gait cycle, as a fraction of its height.
const STRIDE_LENGTH := 1.1
static var _mats: Dictionary = {}
static var _glb_mat: StandardMaterial3D


static func has_generated(type_id: String) -> bool:
	return ResourceLoader.exists(GLB_PATH % type_id)


## Enemies drawn by a code-built stand-in until their generated model exists
## (same vertex-colour format, so unit.gdshader animates them like the others).
const CODED := ["cinder_colossus", "cinder_spawn"]


## A model the game can draw with the unit shader: generated, or a coded stand-in.
static func has_model(type_id: String) -> bool:
	return has_generated(type_id) or type_id in CODED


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
		if glb == null and type_id in CODED:
			glb = _coded_mesh(type_id)
		_cache[type_id] = glb if glb else _build(type_id)
	return _cache[type_id]


## The low-detail mesh, or the full one when there is none (code-built figures
## are already light).
static func low_mesh(type_id: String) -> Mesh:
	var key := type_id + "|low"
	if not _cache.has(key):
		var low := _glb_mesh(type_id, true)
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
	var src := _load_glb(GLB_PATH % type_id)
	if src == null:
		return null
	var geo := _load_glb(LOD_PATH % type_id) if low else src
	if geo == null:
		return null
	_glb_mat = _vertex_colour_material(type_id)
	var aabb := src.get_aabb()
	var k := height(type_id) / maxf(aabb.size.y, 0.01)
	var turn := Basis(Vector3.UP, deg_to_rad(float(yaw_override.get(type_id, GLB_YAW.get(type_id, 0.0)))))
	var xf := Transform3D(turn.scaled(Vector3.ONE * k), turn * Vector3(-aabb.get_center().x * k, 0, -aabb.get_center().z * k) * 1.0 + Vector3(0, -aabb.position.y * k, 0))
	# No UVs in generated meshes, so no tangents: copy the surface directly.
	# Placed by the full model's bounds, so both detail levels line up exactly.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(geo, 0, xf)
	st.deindex()
	_add_weapons(st, type_id)
	var out := st.commit()
	out.surface_set_material(0, _glb_mat)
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


## Vertex alpha 0.85: body that glows (lava in cracks), see unit.gdshader.
const BASALT := Color(0.15, 0.13, 0.12, 1.0)
const ASH := Color(0.32, 0.3, 0.28, 1.0)
const LAVA := Color(1.0, 0.45, 0.1, 0.85)
const LAVA_HOT := Color(1.0, 0.75, 0.3, 0.85)


## Code-built stand-ins for enemies whose concept and generated model are still
## to come, in the generated models' format (one vertex-coloured surface, feet at
## y = 0, facing +Z) so the unit shader walks them. Crust is lumpy noise blobs
## around slightly smaller glowing cores: the lava shows wherever the crust dips.
static func _coded_mesh(type_id: String) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match type_id:
		"cinder_colossus":
			# Legs: short, thick basalt columns on broad feet.
			for side in [-1.0, 1.0]:
				var x: float = side * 0.5
				_rock(st, Vector3(x, 0.88, 0.0), Vector3(0.42, 0.6, 0.42), 11.0 + side)
				_part(st, MeshKit.blob(0.5, 0.25, 13.0 + side, 8), MeshKit.at(Vector3(x, 0.18, 0.12), Vector3.ZERO, Vector3(1.1, 0.4, 1.35)), BASALT)
			# Hips and a huge hunched torso leaning forward.
			_rock(st, Vector3(0, 1.75, 0.0), Vector3(0.85, 0.5, 0.6), 21.0)
			_rock(st, Vector3(0, 2.65, 0.15), Vector3(1.05, 0.95, 0.85), 23.0, 14)
			for side in [-1.0, 1.0]:
				# Shoulders: boulders with ash crags sticking up.
				_rock(st, Vector3(side * 1.05, 3.25, 0.1), Vector3(0.62, 0.55, 0.6), 31.0 + side)
				for k in 3:
					var p := Vector3(side * (0.75 + k * 0.28), 3.75 - k * 0.08, -0.15 + k * 0.12)
					_part(st, MeshKit.cyl(0.16, 0.0, 0.55 - k * 0.1, 5), Transform3D(Basis.from_euler(Vector3(-0.3, 0, side * -0.35 * (k + 1))), p), ASH)
				# Arms hang long and heavy; the fists are boulders near the ground.
				_rock(st, Vector3(side * 1.45, 2.45, 0.2), Vector3(0.36, 0.7, 0.38), 41.0 + side)
				_rock(st, Vector3(side * 1.55, 1.45, 0.35), Vector3(0.32, 0.55, 0.34), 43.0 + side)
				_rock(st, Vector3(side * 1.6, 0.75, 0.45), Vector3(0.48, 0.45, 0.5), 45.0 + side)
			# Head sunk between the shoulders, eyes and mouth burning.
			_rock(st, Vector3(0, 3.6, 0.65), Vector3(0.42, 0.38, 0.4), 51.0)
			# Heavy brow over two narrow slits.
			_part(st, MeshKit.blob(0.3, 0.3, 53.0, 8), MeshKit.at(Vector3(0, 3.78, 0.88), Vector3.ZERO, Vector3(1.5, 0.45, 0.7)), BASALT)
			for side in [-1.0, 1.0]:
				_part(st, MeshKit.box(Vector3(0.14, 0.04, 0.04)), MeshKit.at(Vector3(side * 0.13, 3.64, 1.0), Vector3(0, 0, side * -14)), LAVA_HOT)
			# The molten core shows through a jagged split down the chest.
			for k in 4:
				_part(st, MeshKit.box(Vector3(0.1 - k * 0.015, 0.34, 0.08)), MeshKit.at(Vector3(sin(k * 2.1) * 0.08, 3.05 - k * 0.3, 0.98 - k * 0.03), Vector3(0, 0, sin(k * 1.7) * 25.0)), LAVA)
		"cinder_spawn":
			# A small hunched imp of embers in a cracked shell.
			for side in [-1.0, 1.0]:
				_part(st, MeshKit.cyl(0.08, 0.06, 0.4, 5), MeshKit.at(Vector3(side * 0.13, 0.2, 0)), BASALT)
				_part(st, MeshKit.cyl(0.05, 0.07, 0.36, 5), MeshKit.at(Vector3(side * 0.3, 0.5, 0.08), Vector3(20, 0, side * 15)), BASALT)
			_rock(st, Vector3(0, 0.55, 0.0), Vector3(0.24, 0.22, 0.2), 61.0, 9)
			_rock(st, Vector3(0, 0.85, 0.08), Vector3(0.17, 0.16, 0.17), 63.0, 8)
			for k in 3:
				_part(st, MeshKit.cyl(0.05, 0.0, 0.22, 4), MeshKit.at(Vector3(0, 0.9 - k * 0.14, -0.12 - k * 0.04), Vector3(-50, 0, 0)), LAVA)
			for side in [-1.0, 1.0]:
				_part(st, MeshKit.sphere(0.035, 5), MeshKit.at(Vector3(side * 0.06, 0.88, 0.24)), LAVA_HOT)
	# Built in metres; lumpy feet may dip below 0, so stand the lowest point on the
	# ground and scale to the table height exactly.
	var raw := st.commit()
	var aabb := raw.get_aabb()
	var k := height(type_id) / maxf(aabb.size.y, 0.01)
	var out_st := SurfaceTool.new()
	out_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	out_st.append_from(raw, 0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), Vector3(0, -aabb.position.y * k, 0)))
	var out := out_st.commit()
	out.surface_set_material(0, _vertex_colour_material(type_id))
	return out


## A crust blob around a glowing core of the same shape, slightly smaller.
static func _rock(st: SurfaceTool, pos: Vector3, size: Vector3, seed_value: float, segs := 10) -> void:
	_part(st, MeshKit.blob(1.0, 0.08, seed_value + 100.0, segs - 2), Transform3D(Basis.IDENTITY.scaled(size * 0.9), pos), LAVA)
	_part(st, MeshKit.blob(1.0, 0.45, seed_value, segs), Transform3D(Basis.IDENTITY.scaled(size), pos), BASALT)


## Thin parts TripoSR melts (spear, staff, bow, axe head), drawn in code and baked
## into the unit mesh so they move with it. Vertex alpha tells unit.gdshader what
## a part is: 1 body, 0.5 held (swings rigidly with the arm, never as a leg),
## 0 held and glowing. Colours are sRGB like the generated vertex colours.
## Positions are in the model's frame (feet at 0, facing +Z), hands measured on the meshes.
const IRON := Color(0.33, 0.33, 0.36, 0.5)
const WOOD := Color(0.22, 0.15, 0.09, 0.5)


static func _add_weapons(st: SurfaceTool, type_id: String) -> void:
	match type_id:
		"orc_guard":
			# Spear in the right hand, butt on the ground, leaf blade above the head.
			var hand := Vector3(-0.47, 1.2, 0.12)
			_shaft(st, Vector3(hand.x, 0.05, hand.z + 0.05), Vector3(hand.x, 2.35, hand.z - 0.04), 0.035, WOOD)
			_part(st, MeshKit.cyl(0.07, 0.0, 0.42, 4), Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1, 0.35)), Vector3(hand.x, 2.55, hand.z - 0.05)), IRON)
		"dark_shaman":
			# Gnarled staff in the right hand, skull and a green light on top.
			var hand := Vector3(-0.36, 0.95, 0.1)
			_shaft(st, Vector3(hand.x + 0.04, 0.03, hand.z + 0.04), Vector3(hand.x - 0.03, 2.25, hand.z), 0.04, WOOD)
			_part(st, MeshKit.sphere(0.13, 8), MeshKit.at(Vector3(hand.x - 0.03, 2.38, hand.z)), Color(0.62, 0.58, 0.5, 0.5))
			_part(st, MeshKit.sphere(0.1, 8), MeshKit.at(Vector3(hand.x - 0.03, 2.18, hand.z + 0.02)), Color(0.25, 0.8, 0.3, 0.0))
		"goblin_archer":
			# Short bow in the left hand, held low in front; string to the tips.
			var c := Vector3(0.27, 0.66, 0.16)
			var prev := Vector3.ZERO
			for i in 9:
				var u := -1.0 + i * 0.25
				var p := c + Vector3(0.0, u * 0.48, (1.0 - u * u) * 0.16)
				if i > 0:
					_shaft(st, prev, p, 0.022, WOOD)
				prev = p
			_shaft(st, c + Vector3(0, -0.48, 0), c + Vector3(0, 0.48, 0), 0.006, Color(0.8, 0.75, 0.62, 0.5))
		"goblin_runner":
			# Knife blade out of the right fist.
			var hand := Vector3(-0.43, 0.72, -0.12)
			_part(st, MeshKit.box(Vector3(0.05, 0.34, 0.012)), Transform3D(Basis(Vector3.BACK, -0.5), hand + Vector3(-0.08, -0.14, 0.05)), IRON)
		"warlord":
			# Great axe across the body: haft through the right fist, double blade up at the left.
			var head := Vector3(-0.8, 2.05, 0.38)
			var butt := Vector3(0.95, 1.4, 0.3)
			_shaft(st, head + Vector3(0, 0.1, 0), butt, 0.05, WOOD)
			var dir := (butt - head).normalized()
			var b := Basis(dir.cross(Vector3.BACK).normalized(), dir, Vector3.BACK).orthonormalized()
			for s in [-1.0, 1.0]:
				# Blade: a flat wedge, narrow at the haft, flaring to the cutting edge.
				var out: Vector3 = b.x * s
				var blade := Basis(b.y, out, b.z).orthonormalized().scaled(Vector3(1.0, 1.0, 0.12))
				_part(st, MeshKit.cyl(0.1, 0.28, 0.36, 4), Transform3D(blade, head + out * 0.2 + b.y * 0.08), IRON)
			_part(st, MeshKit.cyl(0.05, 0.0, 0.3, 4), Transform3D(b.rotated(b.z, PI), head - dir * 0.3), IRON)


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
