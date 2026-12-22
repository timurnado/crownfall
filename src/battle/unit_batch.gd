class_name UnitBatch
extends MultiMeshInstance3D
## All enemies of one type in one MultiMesh: one draw call (and one shadow draw)
## however many are on the field. Each instance carries its gait phase, walk
## amount, status and hit flash in custom data; unit.gdshader animates them.
## Usage per frame: put() every visible unit, then flush().

const FLOATS := 20  # 12 transform + 4 colour + 4 custom

static var _mats: Dictionary = {}

var _keys: Array = []          # instance index -> key
var _index: Dictionary = {}    # key -> instance index
var _data := PackedFloat32Array()
var _capacity := 0
var _full: Mesh
var _low: Mesh
var _full_tris := 0


## type_id "" makes a batch for any other mesh (set multimesh.mesh yourself).
func _init(type_id: String) -> void:
	name = "Units_" + type_id
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	# The colour stays white, but it must be there: with custom data alone the OpenGL
	# renderer (the fallback on phones without Vulkan) multiplied units by garbage.
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	if not type_id.is_empty():
		_full = UnitModels.mesh(type_id)
		_low = UnitModels.low_mesh(type_id)
		multimesh.mesh = _full
		if UnitModels.has_generated(type_id):
			material_override = material_for(type_id)
	extra_cull_margin = 4.0
	if WorldBuilder.quality == "low":
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # half the unit triangles in a crowd
	_grow(16)


## The animated material for a generated model (shared by every batch and preview).
static func material_for(type_id: String) -> ShaderMaterial:
	if not _mats.has(type_id):
		var m := ShaderMaterial.new()
		m.shader = load("res://src/battle/unit.gdshader")
		var g: Dictionary = UnitModels.gait(type_id)
		m.set_shader_parameter("h", UnitModels.height(type_id))
		m.set_shader_parameter("brightness", UnitModels.brightness(type_id))
		m.set_shader_parameter("accent", UnitModels.accent(type_id))
		for k in g:
			m.set_shader_parameter(k, g[k])
		_mats[type_id] = m
	return _mats[type_id]


## Triangles this batch draws at full detail (main pass plus shadow pass).
func full_cost() -> int:
	if _full == null:
		return 0
	if _full_tris == 0:
		_full_tris = _full.get_faces().size() / 3
	return count() * _full_tris * (1 if WorldBuilder.quality == "low" else 2)


## Crowds over the triangle budget on medium: no unit shadows (the shadow pass
## draws every unit a second time). Low never casts them.
func set_shadow(on: bool) -> void:
	var want := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on and WorldBuilder.quality != "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if cast_shadow != want:
		cast_shadow = want


## Far zoom and big crowds: draw the low-detail mesh.
func set_low_detail(on: bool) -> void:
	if _full == null:
		return
	var want := _low if on else _full
	if multimesh.mesh != want:
		multimesh.mesh = want


func count() -> int:
	return _keys.size()


func has(key: Variant) -> bool:
	return _index.has(key)


## Adds or updates one instance. custom: r phase (cycles), g walk, b status, a flash.
func put(key: Variant, xf: Transform3D, custom: Color) -> void:
	var i: int = _index.get(key, -1)
	if i < 0:
		i = _keys.size()
		if i >= _capacity:
			_grow(_capacity * 2)
		_keys.append(key)
		_index[key] = i
	var o := i * FLOATS
	var b := xf.basis
	_data[o] = b.x.x
	_data[o + 1] = b.y.x
	_data[o + 2] = b.z.x
	_data[o + 3] = xf.origin.x
	_data[o + 4] = b.x.y
	_data[o + 5] = b.y.y
	_data[o + 6] = b.z.y
	_data[o + 7] = xf.origin.y
	_data[o + 8] = b.x.z
	_data[o + 9] = b.y.z
	_data[o + 10] = b.z.z
	_data[o + 11] = xf.origin.z
	_data[o + 12] = 1.0
	_data[o + 13] = 1.0
	_data[o + 14] = 1.0
	_data[o + 15] = 1.0
	_data[o + 16] = custom.r
	_data[o + 17] = custom.g
	_data[o + 18] = custom.b
	_data[o + 19] = custom.a


## Removes an instance; the last one takes its place.
func drop(key: Variant) -> void:
	var i: int = _index.get(key, -1)
	if i < 0:
		return
	var last := _keys.size() - 1
	if i != last:
		var moved: Variant = _keys[last]
		for k in FLOATS:
			_data[i * FLOATS + k] = _data[last * FLOATS + k]
		_keys[i] = moved
		_index[moved] = i
	_keys.pop_back()
	_index.erase(key)


func flush() -> void:
	multimesh.buffer = _data
	multimesh.visible_instance_count = _keys.size()


func _grow(cap: int) -> void:
	_capacity = cap
	_data.resize(cap * FLOATS)
	multimesh.instance_count = cap
