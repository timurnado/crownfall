class_name Trees
extends RefCounted
## Procedural trees: a bark trunk with curving branches (tubes) and alpha-tested
## leaf cards in clusters at the branch tips; conifers get whorls of drooping
## branch sprays. Vertex colour: R = baked occlusion, GBA = the card's own
## facing (the shading normal points out of the crown), so the foliage shader
## can fade cards seen edge-on instead of showing them as sticks.


static func _card(st: SurfaceTool, c: Vector3, side: Vector3, up: Vector3, hw: float, hh: float, shade_n: Vector3, ao: float, flip_v := false) -> void:
	var facing := side.cross(up).normalized()
	var col := Color(ao, facing.x * 0.5 + 0.5, facing.y * 0.5 + 0.5, facing.z * 0.5 + 0.5)
	var corners := [c - side * hw - up * hh, c + side * hw - up * hh, c + side * hw + up * hh, c - side * hw + up * hh]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	if flip_v:
		uvs = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(shade_n)
		st.set_uv(uvs[k])
		st.set_color(col)
		st.add_vertex(corners[k])


static func _cluster(st: SurfaceTool, rng: RandomNumberGenerator, centre: Vector3, r: float, crown_centre: Vector3, crown_h: float, count: int, card: float) -> void:
	for i in count:
		var d := Vector3(rng.randfn(), rng.randfn() * 0.7 + 0.35, rng.randfn()).normalized()
		var p := centre + Vector3(d.x, d.y * 0.75, d.z) * r * pow(rng.randf(), 0.5)
		var facing := (d + Vector3(0, 0.8, 0) + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.35).normalized()
		var side := facing.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
		var up := side.cross(facing).normalized()
		var shade := ((p - crown_centre).normalized() * 0.75 + Vector3(0, 0.55, 0)).normalized()
		var height := clampf((p.y - (crown_centre.y - crown_h * 0.5)) / crown_h, 0.0, 1.0)
		var ao := clampf(0.42 + height * 0.4 + p.distance_to(centre) / r * 0.25, 0.0, 1.0)
		var s := card * rng.randf_range(0.8, 1.2)
		_card(st, p, side, up, s, s, shade, ao)


static func broadleaf(seed_value: int, leaf_mat: Material, bark: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var a := MeshKit.Assembly.new()
	var trunk_h := rng.randf_range(3.0, 4.2)
	var lean := Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
	var trunk := PackedVector3Array([Vector3.ZERO, lean * 0.25 + Vector3.UP * trunk_h * 0.4, lean * 0.65 + Vector3.UP * trunk_h * 0.8, lean + Vector3.UP * trunk_h])
	a.add(MeshKit.tube(trunk, PackedFloat32Array([0.5, 0.33, 0.27, 0.22]), 8), Transform3D.IDENTITY, bark)
	var clusters: Array = []
	var n := rng.randi_range(3, 5)
	var phase := rng.randf() * TAU
	for i in n:
		var ang := phase + i * TAU / n + rng.randf_range(-0.35, 0.35)
		var out := Vector3(cos(ang), 0, sin(ang))
		var f := rng.randf_range(0.6, 1.0)
		var start := lean * f + Vector3.UP * trunk_h * f
		var l := rng.randf_range(2.2, 3.4)
		var p1 := start + out * l * 0.35 + Vector3.UP * l * 0.4
		var p2 := start + out * l * 0.75 + Vector3.UP * l * 0.75
		var p3 := start + out * l * 0.95 + Vector3.UP * l * 1.1
		a.add(MeshKit.tube(PackedVector3Array([start, p1, p2, p3]), PackedFloat32Array([0.17, 0.12, 0.08, 0.04]), 6), Transform3D.IDENTITY, bark)
		clusters.append([p3 + Vector3.UP * 0.2, rng.randf_range(1.35, 1.8)])
		clusters.append([p1.lerp(p2, 0.5) + out * 0.35, rng.randf_range(0.95, 1.25)])
	clusters.append([trunk[3] + Vector3.UP * 1.9, rng.randf_range(1.5, 1.9)])
	var centre := Vector3.ZERO
	var top := 0.0
	var bottom := INF
	for c in clusters:
		centre += c[0]
		top = maxf(top, c[0].y + c[1])
		bottom = minf(bottom, c[0].y - c[1])
	centre /= clusters.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in clusters:
		var r: float = c[1]
		_cluster(st, rng, c[0], r, centre, top - bottom, int(10.5 * r * r), 0.68)
	st.index()
	a.add(st.commit(), Transform3D.IDENTITY, leaf_mat)
	return a.bake()


static func conifer(seed_value: int, needle_mat: Material, bark: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var a := MeshKit.Assembly.new()
	var h := rng.randf_range(10.0, 13.0)
	a.add(MeshKit.tube(PackedVector3Array([Vector3.ZERO, Vector3.UP * h * 0.5, Vector3.UP * h]), PackedFloat32Array([0.38, 0.22, 0.03]), 7), Transform3D.IDENTITY, bark)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 1.6
	var tier := 0
	while y < h - 0.6:
		var t := (y - 1.6) / (h - 2.2)
		var r := lerpf(2.8, 0.45, pow(t, 0.85)) * rng.randf_range(0.88, 1.08)
		var count := int(lerpf(7.0, 4.0, t))
		var phase := tier * 0.9
		for k in count:
			var ang := phase + k * TAU / count + rng.randf_range(-0.3, 0.3)
			var out := Vector3(cos(ang), 0, sin(ang))
			var root := Vector3(0, y + 0.05, 0)
			var tip := root + out * r + Vector3(0, -r * (0.3 + 0.12 * t), 0)
			var along := (tip - root).normalized()
			var across := out.cross(Vector3.UP).normalized()
			var shade := (out * 0.75 + Vector3(0, 0.6, 0)).normalized()
			var ao := clampf(0.45 + t * 0.4 + rng.randf_range(-0.06, 0.06), 0.0, 1.0)
			for tilt in [0.0, 0.75, -0.75]:
				var side := across.rotated(along, tilt)
				_card(st, root.lerp(tip, 0.52), side, along, r * 0.42, root.distance_to(tip) * 0.55, shade, ao, true)
		y += rng.randf_range(0.62, 0.78)
		tier += 1
	# leader at the top
	for k in 3:
		var side := Vector3(cos(k * PI / 3.0), 0, sin(k * PI / 3.0))
		_card(st, Vector3(0, h - 0.2, 0), side, Vector3.UP, 0.35, 0.7, Vector3.UP, 1.0, true)
	st.index()
	a.add(st.commit(), Transform3D.IDENTITY, needle_mat)
	return a.bake()


static func shrub(seed_value: int, leaf_mat: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre := Vector3(0, 0.55, 0)
	for i in 3:
		var c := Vector3(rng.randf_range(-0.45, 0.45), rng.randf_range(0.35, 0.65), rng.randf_range(-0.45, 0.45))
		_cluster(st, rng, c, 0.7, centre, 1.2, 9, 0.4)
	st.index()
	return MeshKit.Assembly.new().add(st.commit(), Transform3D.IDENTITY, leaf_mat).bake()


## A fire-killed tree for the Ashen Lands: charred trunk, bare forked branches,
## sometimes a snapped top. No leaf cards, so it is cheap and casts thin shadows.
static func burnt(seed_value: int, bark: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var a := MeshKit.Assembly.new()
	var trunk_h := rng.randf_range(4.0, 6.0)
	var snapped := rng.randf() < 0.35
	if snapped:
		trunk_h *= 0.6
	var lean := Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4))
	var trunk := PackedVector3Array([Vector3.ZERO, lean * 0.2 + Vector3.UP * trunk_h * 0.35, lean * 0.6 + Vector3.UP * trunk_h * 0.75, lean + Vector3.UP * trunk_h])
	a.add(MeshKit.tube(trunk, PackedFloat32Array([0.42, 0.28, 0.2, 0.08 if not snapped else 0.17]), 7), Transform3D.IDENTITY, bark)
	var n := rng.randi_range(4, 6) if not snapped else rng.randi_range(1, 3)
	var phase := rng.randf() * TAU
	for i in n:
		var ang := phase + i * TAU / n + rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(ang), 0, sin(ang))
		var f := rng.randf_range(0.45, 0.9)
		var start := lean * f + Vector3.UP * trunk_h * f
		var l := rng.randf_range(1.6, 2.8)
		var p1 := start + out * l * 0.4 + Vector3.UP * l * 0.3
		var p2 := start + out * l * 0.8 + Vector3.UP * l * 0.6
		var p3 := start + out * l + Vector3.UP * l * 0.95
		a.add(MeshKit.tube(PackedVector3Array([start, p1, p2, p3]), PackedFloat32Array([0.13, 0.09, 0.06, 0.02]), 5), Transform3D.IDENTITY, bark)
		# one twig forking off each branch
		var side := out.cross(Vector3.UP).normalized() * (1.0 if rng.randf() < 0.5 else -1.0)
		var q := p1.lerp(p2, 0.5)
		a.add(MeshKit.tube(PackedVector3Array([q, q + (side * 0.5 + out * 0.3 + Vector3.UP * 0.5) * l * 0.5]), PackedFloat32Array([0.05, 0.015]), 4), Transform3D.IDENTITY, bark)
	return a.bake()
