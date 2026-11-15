class_name MeshKit
extends RefCounted
## Procedural mesh + material helpers used for blockout structures, towers,
## props and units. Final art replaces these through the asset pipeline
## (docs/ASSET_PIPELINE.md); gameplay code never depends on what is built here.

const TEX := "res://assets/textures/polyhaven/%s_%s.jpg"

static var _mats: Dictionary = {}
static var _noise: FastNoiseLite
## Tinted material -> [shared untinted material, vertex colour]. Assembly bakes the
## tint into vertex colours, so every tint of one texture (stone, light stone, dark
## stone...) ends up in one surface: one draw call instead of one per tint.
static var _base: Dictionary = {}


## Triplanar PBR material from a Poly Haven texture set (wall, wood, roof, bark, rock...).
static func pbr(tex_name: String, scale := 0.35, tint := Color.WHITE, rough := 0.9) -> ShaderMaterial:
	var key := "%s|%s|%s|%s" % [tex_name, scale, tint, rough]
	if _mats.has(key):
		return _mats[key]
	if tint != Color.WHITE:
		var tinted: ShaderMaterial = pbr(tex_name, scale, Color.WHITE, rough).duplicate()
		tinted.set_shader_parameter("tint", tint)
		_mats[key] = tinted
		_base[tinted] = [pbr(tex_name, scale, Color.WHITE, rough), tint.srgb_to_linear()]  # shader tint is linear
		return tinted
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/triplanar.gdshader")
	m.set_shader_parameter("albedo_tex", load(TEX % [tex_name, "albedo"]))
	m.set_shader_parameter("normal_tex", load(TEX % [tex_name, "normal"]))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tex_scale", scale)
	m.set_shader_parameter("roughness", rough)
	_mats[key] = m
	_base[m] = [m, Color.WHITE]
	return m


## UV-mapped PBR material for meshes with metre-based UVs (roof slabs, lathe
## roofs): the texture follows the slope, which triplanar mapping cannot do.
static func pbr_uv(tex_name: String, metres_per_tile := 2.0, tint := Color.WHITE, rough := 0.9) -> ShaderMaterial:
	var key := "uv|%s|%s|%s|%s" % [tex_name, metres_per_tile, tint, rough]
	if _mats.has(key):
		return _mats[key]
	# uv_pbr.gdshader: a StandardMaterial3D's look (vertex colour as sRGB tint,
	# both sides) plus Frostpeak snow on the slopes
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/uv_pbr.gdshader")
	m.set_shader_parameter("albedo_tex", load(TEX % [tex_name, "albedo"]))
	m.set_shader_parameter("normal_tex", load(TEX % [tex_name, "normal"]))
	m.set_shader_parameter("albedo_color", tint)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("uv_scale", Vector2.ONE / metres_per_tile)
	_mats[key] = m
	if tint != Color.WHITE:
		_base[m] = [pbr_uv(tex_name, metres_per_tile, Color.WHITE, rough), tint]
	else:
		_base[m] = [m, Color.WHITE]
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
	if emission <= 0.0 and color.a >= 1.0:
		# opaque, unlit-free colours share one material per (roughness, metallic)
		var bkey := "plainbase|%s|%s" % [rough, metallic]
		if not _mats.has(bkey):
			var b := StandardMaterial3D.new()
			b.vertex_color_use_as_albedo = true
			b.vertex_color_is_srgb = true
			b.roughness = rough
			b.metallic = metallic
			_mats[bkey] = b
			_base[b] = [b, Color.WHITE]
		_base[m] = [_mats[bkey], color]
	return m


## The mesh's first surface with every vertex coloured `color` (see _base).
static func colored(mesh: Mesh, color: Color) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var n: int = arrays[Mesh.ARRAY_VERTEX].size()
	var cols := PackedColorArray()
	cols.resize(n)
	cols.fill(color)
	arrays[Mesh.ARRAY_COLOR] = cols
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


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


## Revolve a profile of (radius, y) points around +Y. With 8 or fewer segments
## the faces are flat (square, hexagonal, octagonal towers); `angle0_deg` turns
## the polygon (45 puts a square's faces on the axes). Caps close the ends.
static func lathe(profile: PackedVector2Array, segs := 16, angle0_deg := 0.0, cap_top := true, cap_bottom := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var flat := segs <= 8
	var a0 := deg_to_rad(angle0_deg)
	var along := PackedFloat32Array([0.0])
	for j in range(1, profile.size()):
		along.append(along[j - 1] + profile[j - 1].distance_to(profile[j]))
	for i in segs:
		var t0 := a0 + TAU * i / segs
		var t1 := a0 + TAU * (i + 1) / segs
		var d0 := Vector3(cos(t0), 0, sin(t0))
		var d1 := Vector3(cos(t1), 0, sin(t1))
		var dm := (d0 + d1).normalized()
		for j in profile.size() - 1:
			var p := profile[j]
			var q := profile[j + 1]
			var slope := Vector2(q.y - p.y, -(q.x - p.x)).normalized()  # outward normal in (r, y)
			var v := [d0 * p.x + Vector3.UP * p.y, d1 * p.x + Vector3.UP * p.y,
				d1 * q.x + Vector3.UP * q.y, d0 * q.x + Vector3.UP * q.y]
			var n := [d0, d1, d1, d0]
			var ua := TAU * i / segs
			var ub := TAU * (i + 1) / segs
			var uv := [Vector2(ua * p.x, -along[j]), Vector2(ub * p.x, -along[j]), Vector2(ub * q.x, -along[j + 1]), Vector2(ua * q.x, -along[j + 1])]
			for k in [0, 1, 2, 0, 2, 3]:
				var radial: Vector3 = dm if flat else n[k]
				st.set_normal((radial * slope.x + Vector3.UP * slope.y).normalized())
				st.set_uv(uv[k])
				st.add_vertex(v[k])
		if cap_top and profile[profile.size() - 1].x > 0.0:
			var e := profile[profile.size() - 1]
			for vv in [Vector3.UP * e.y, d0 * e.x + Vector3.UP * e.y, d1 * e.x + Vector3.UP * e.y]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(vv.x, vv.z))
				st.add_vertex(vv)
		if cap_bottom and profile[0].x > 0.0:
			var b := profile[0]
			for vv in [Vector3.UP * b.y, d1 * b.x + Vector3.UP * b.y, d0 * b.x + Vector3.UP * b.y]:
				st.set_normal(Vector3.DOWN)
				st.set_uv(Vector2(vv.x, vv.z))
				st.add_vertex(vv)
	st.index()  # Assembly merges per material; mixing indexed and unindexed meshes drops the unindexed ones
	return st.commit()


## Radius that makes a lathe with `segs` sides have flat faces `half` from the axis.
static func poly_r(half: float, segs: int) -> float:
	return half / cos(PI / segs)


## A tube swept along a 3D path with a radius per point (horns, pipes, bow arms).
static func tube(points: PackedVector3Array, radii: PackedFloat32Array, segs := 8) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var ref := Vector3.UP
	for i in points.size():
		var t := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		if absf(t.dot(ref)) > 0.95:
			ref = Vector3.RIGHT
		var u := t.cross(ref).normalized()
		var w := t.cross(u).normalized()
		var ring: Array = []
		for k in segs:
			var a := TAU * k / segs
			var dir := u * cos(a) + w * sin(a)
			ring.append([points[i] + dir * radii[i], dir])
		rings.append(ring)
	for i in points.size() - 1:
		for k in segs:
			var k1 := (k + 1) % segs
			var quad := [rings[i][k], rings[i][k1], rings[i + 1][k1], rings[i + 1][k]]
			for idx in [0, 2, 1, 0, 3, 2]:
				st.set_normal(quad[idx][1])
				st.set_uv(Vector2(float(k) / segs, float(i)))
				st.add_vertex(quad[idx][0])
	st.index()  # Assembly merges per material; mixing indexed and unindexed meshes drops the unindexed ones
	return st.commit()


## Adds triangle (a, b, c) facing `n` (Godot draws clockwise faces as front).
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
		var tu := ub
		ub = uc
		uc = tu
	for v in [[a, ua], [b, ub], [c, uc]]:
		st.set_normal(n)
		st.set_uv(v[1])
		st.add_vertex(v[0])


## Extrudes a simple polygon (x, y; may be concave, e.g. a wall with an arch
## cut from below) along Z, centred on z = 0. UVs are in metres.
static func extrude(poly: PackedVector2Array, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx := Geometry2D.triangulate_polygon(poly)
	var hz := depth * 0.5
	for side in [1.0, -1.0]:
		for i in range(0, idx.size(), 3):
			var p := [poly[idx[i]], poly[idx[i + 1]], poly[idx[i + 2]]]
			tri(st, Vector3(p[0].x, p[0].y, side * hz), Vector3(p[1].x, p[1].y, side * hz), Vector3(p[2].x, p[2].y, side * hz),
				Vector3(0, 0, side), p[0], p[1], p[2])
	var area := 0.0
	for i in poly.size():
		area += poly[i].cross(poly[(i + 1) % poly.size()])
	var ccw := 1.0 if area > 0.0 else -1.0
	var run := 0.0
	for i in poly.size():
		var p: Vector2 = poly[i]
		var q: Vector2 = poly[(i + 1) % poly.size()]
		var e := q - p
		var n2 := Vector2(e.y, -e.x).normalized() * ccw
		var n := Vector3(n2.x, n2.y, 0)
		var l := e.length()
		var a := Vector3(p.x, p.y, hz)
		var b := Vector3(q.x, q.y, hz)
		var c := Vector3(q.x, q.y, -hz)
		var d := Vector3(p.x, p.y, -hz)
		tri(st, a, b, c, n, Vector2(run, 0), Vector2(run + l, 0), Vector2(run + l, depth))
		tri(st, a, c, d, n, Vector2(run, 0), Vector2(run + l, depth), Vector2(run, depth))
		run += l
	st.index()
	return st.commit()


## Points on an elliptical arch from angle 180 to 0 degrees (left to right).
static func arch_points(cx: float, base_y: float, half_span: float, rise: float, steps := 12) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps + 1:
		var a := PI * (1.0 - float(i) / steps)
		pts.append(Vector2(cx + cos(a) * half_span, base_y + sin(a) * rise))
	return pts


## A roof slab hinged at its top edge: `width` along X, `length` down +Z, `thick` below.
## UVs in metres with v running down the slope.
static func slab(width: float, length: float, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var c := [Vector3(-hw, 0, 0), Vector3(hw, 0, 0), Vector3(hw, 0, length), Vector3(-hw, 0, length)]
	var uv := [Vector2(0, 0), Vector2(width, 0), Vector2(width, length), Vector2(0, length)]
	var down := Vector3(0, -thick, 0)
	tri(st, c[0], c[1], c[2], Vector3.UP, uv[0], uv[1], uv[2])
	tri(st, c[0], c[2], c[3], Vector3.UP, uv[0], uv[2], uv[3])
	tri(st, c[0] + down, c[2] + down, c[1] + down, Vector3.DOWN, uv[0], uv[2], uv[1])
	tri(st, c[0] + down, c[3] + down, c[2] + down, Vector3.DOWN, uv[0], uv[3], uv[2])
	var edges := [[c[3], c[2], Vector3.BACK], [c[0], c[3], Vector3.LEFT], [c[2], c[1], Vector3.RIGHT], [c[1], c[0], Vector3.FORWARD]]
	for e in edges:
		var a: Vector3 = e[0]
		var b: Vector3 = e[1]
		var l := a.distance_to(b)
		tri(st, a, b, b + down, e[2], Vector2(0, 0), Vector2(l, 0), Vector2(l, thick))
		tri(st, a, b + down, a + down, e[2], Vector2(0, 0), Vector2(l, thick), Vector2(0, thick))
	st.index()
	return st.commit()


## Bakes finished meshes (each surface with its own material) into one ArrayMesh
## with a surface per material, for many copies of the same few static models.
class Merge:
	extends RefCounted
	var _tools: Dictionary = {}
	var _order: Array = []

	func add(mesh: Mesh, xf: Transform3D) -> Merge:
		for s in mesh.get_surface_count():
			var material := mesh.surface_get_material(s)
			if not _tools.has(material):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				_tools[material] = st
				_order.append(material)
			_tools[material].append_from(mesh, s, xf)
		return self

	func bake() -> ArrayMesh:
		var out := ArrayMesh.new()
		for material in _order:
			_tools[material].commit(out)
			out.surface_set_material(out.get_surface_count() - 1, material)
		return out


## Collects primitives and bakes them into one ArrayMesh with a surface per material.
class Assembly:
	extends RefCounted
	var _tools: Dictionary = {}
	var _order: Array = []

	## Parts whose material is a tint of a shared one go into the shared
	## material's surface with the tint as vertex colour (MeshKit._base).
	func add(mesh: Mesh, xf: Transform3D, material: Material) -> Assembly:
		var tint: Variant = null
		if MeshKit._base.has(material):
			tint = MeshKit._base[material][1]
			material = MeshKit._base[material][0]
		if not _tools.has(material):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[material] = st
			_order.append(material)
		_tools[material].append_from(mesh if tint == null else MeshKit.colored(mesh, tint), 0, xf)
		return self

	## Copies every part of another assembly in, transformed.
	func append(other: Assembly, xf: Transform3D) -> Assembly:
		for material in other._order:
			if not _tools.has(material):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				_tools[material] = st
				_order.append(material)
			var part: SurfaceTool = other._tools[material]
			_tools[material].append_from(part.commit(), 0, xf)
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
