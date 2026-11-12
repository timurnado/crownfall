class_name MeshKit
extends RefCounted
## Procedural mesh + material helpers used for blockout structures, towers,
## props and units. Final art replaces these through the asset pipeline
## (docs/ASSET_PIPELINE.md); gameplay code never depends on what is built here.

const TEX := "res://assets/textures/polyhaven/%s_%s.jpg"

static var _mats: Dictionary = {}
static var _noise: FastNoiseLite


## Triplanar PBR material from a Poly Haven texture set (wall, wood, roof, bark, rock...).
static func pbr(tex_name: String, scale := 0.35, tint := Color.WHITE, rough := 0.9) -> ShaderMaterial:
	var key := "%s|%s|%s" % [tex_name, scale, tint]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/triplanar.gdshader")
	m.set_shader_parameter("albedo_tex", load(TEX % [tex_name, "albedo"]))
	m.set_shader_parameter("normal_tex", load(TEX % [tex_name, "normal"]))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tex_scale", scale)
	m.set_shader_parameter("roughness", rough)
	_mats[key] = m
	return m


static func plain(color: Color, rough := 0.8, metallic := 0.0, emission := 0.0) -> StandardMaterial3D:
	var key := "plain|%s|%s|%s|%s" % [color, rough, metallic, emission]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats[key] = m
	return m


static func box(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b


static func cyl(r_bottom: float, r_top: float, h: float, segs := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r_bottom
	c.top_radius = r_top
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


static func sphere(r: float, segs := 10) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = maxi(4, segs / 2)
	return s


static func prism(sz: Vector3) -> PrismMesh:
	var p := PrismMesh.new()
	p.size = sz
	return p


static func at(pos: Vector3, rot_deg := Vector3.ZERO, scl := Vector3.ONE) -> Transform3D:
	var b := Basis.from_euler(rot_deg * PI / 180.0).scaled(scl)
	return Transform3D(b, pos)


## A lumpy organic blob (tree crowns, boulders): a sphere displaced by noise.
static func blob(radius: float, lumpiness: float, seed_offset: float, segs := 10, squash := 1.0) -> ArrayMesh:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.frequency = 0.9
		_noise.fractal_octaves = 2
	var arr := sphere(1.0, segs).get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in verts.size():
		var d := verts[i].normalized()
		var n := _noise.get_noise_3dv(d * 1.6 + Vector3.ONE * seed_offset)
		var r := radius * (1.0 + n * lumpiness)
		verts[i] = Vector3(d.x * r, d.y * r * squash, d.z * r)
		norms[i] = (d + Vector3(0, 0.25, 0)).normalized()
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TANGENT] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Leaf cards scattered through an ellipsoid crown. Each card is a quad showing
## a whole branch texture; normals point away from the crown centre.
static func leaf_cards(count: int, radii: Vector3, card: float, seed_value: int, droop := 0.0) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var d := Vector3(rng.randfn(), rng.randfn() * 0.8 + 0.25, rng.randfn()).normalized()
		var shell := pow(rng.randf(), 0.45)
		var c := Vector3(d.x * radii.x, d.y * radii.y, d.z * radii.z) * shell
		# Card plane: mostly facing outward/up so it reads from a high camera.
		var facing := (d + Vector3(0, 0.9 - droop, 0) + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.35).normalized()
		var side := facing.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
		var up := side.cross(facing).normalized()
		var sz := card * rng.randf_range(0.75, 1.25)
		var nrm := (d * 0.8 + Vector3(0, 0.6, 0)).normalized()
		var ao := clampf(0.35 + shell * 0.4 + d.y * 0.35, 0.0, 1.0)
		var corners := [c - side * sz - up * sz, c + side * sz - up * sz, c + side * sz + up * sz, c - side * sz + up * sz]
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(nrm)
			st.set_uv(uvs[k])
			st.set_color(Color(ao, ao, ao))
			st.add_vertex(corners[k])
	return st.commit()


## Collects primitives and bakes them into one ArrayMesh with a surface per material.
class Assembly:
	extends RefCounted
	var _tools: Dictionary = {}
	var _order: Array = []

	func add(mesh: Mesh, xf: Transform3D, material: Material) -> Assembly:
		if not _tools.has(material):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[material] = st
			_order.append(material)
		_tools[material].append_from(mesh, 0, xf)
		return self

	func bake() -> ArrayMesh:
		var out := ArrayMesh.new()
		for material in _order:
			var st: SurfaceTool = _tools[material]
			st.generate_tangents()
			st.commit(out)
			out.surface_set_material(out.get_surface_count() - 1, material)
		return out

	func instance(shadows := true) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = bake()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi
