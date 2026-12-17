class_name GroundDetail
extends RefCounted
## Small ground dressing the zoomed-in camera sees: grass tufts and pebbles on
## the battlefield, and the river's flow/foam map for water.gdshader.
## All procedural (no external assets). Counts scale with WorldBuilder.quality.

const QUALITY := {
	"low": {"tufts": 0, "pebbles": 0},
	"medium": {"tufts": 3500, "pebbles": 700},
	"high": {"tufts": 7000, "pebbles": 1400},
}
## The flow map covers the battlefield plus a margin; outside it the river
## flows along `flow` uniform's default direction without foam.
const FLOW_RES := 256


## One tuft: a fan of thin bent blades, one triangle each (a tuft is a few
## pixels tall even fully zoomed in). Vertex colour R is the height along the
## blade (0 root, 1 tip) for the shader's tint and wind.
static func tuft_mesh(blades := 9) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in blades:
		var yaw := TAU * (float(i) + rng.randf() * 0.6) / float(blades)
		var out := Vector3(sin(yaw), 0, cos(yaw))
		var side := Vector3(cos(yaw), 0, -sin(yaw))
		var root := out * rng.randf_range(0.0, 0.1)
		var h := rng.randf_range(0.4, 0.75)
		var w := rng.randf_range(0.05, 0.08)
		var tip := root + out * rng.randf_range(0.1, 0.35) * h + Vector3.UP * h
		for v in [[root - side * w, 0.0], [root + side * w, 0.0], [tip, 1.0]]:
			st.set_color(Color(v[1], 0, 0))
			st.set_normal((Vector3.UP * 2.0 + out).normalized())  # soft, like a clump volume
			st.add_vertex(v[0])
	return st.commit()


static func tuft_material(biome: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/grass.gdshader")
	m.set_shader_parameter("grass_tex", load(MeshKit.TEX % ["grass", "albedo"]))
	m.set_shader_parameter("macro_noise", load("res://assets/textures/macro_noise.png"))
	m.set_shader_parameter("grass_tint", biome.grass_tint)
	return m


## Where a tuft or pebble may go: open grass, off roads, plots, water and steep ground.
static func _open_grass(field: TerrainField, p: Vector2) -> bool:
	if field.road_distance(p) < 3.2 or field.river_distance(p) < 6.5 or field.objective.distance_to(p) < 14.0:
		return false
	for s in field.plots:
		if s.distance_to(p) < 3.6:
			return false
	return field.normal(p.x, p.y).y > 0.9


static func tufts(field: TerrainField, rng: RandomNumberGenerator, count: int, houses: Array[Vector2]) -> Array:
	var out := []
	var tries := 0
	while out.size() < count and tries < count * 4:
		tries += 1
		var p := Vector2(rng.randf_range(-field.half, field.half), rng.randf_range(-field.half, field.half))
		# Patchy: tufts gather where the forest mask is between meadow and wood.
		if rng.randf() > 0.35 + field.forest_mask(p) * 0.5:
			continue
		if not _open_grass(field, p) or _near_house(p, houses):
			continue
		var s := rng.randf_range(0.7, 1.4)
		out.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.2), s)), Vector3(p.x, field.height(p.x, p.y) - 0.04, p.y)))
	return out


static func pebbles(field: TerrainField, rng: RandomNumberGenerator, count: int, houses: Array[Vector2]) -> Array:
	var out := []
	var tries := 0
	while out.size() < count and tries < count * 4:
		tries += 1
		var p := Vector2(rng.randf_range(-field.half, field.half), rng.randf_range(-field.half, field.half))
		# Stones collect along road verges and river banks, and scatter thinly elsewhere.
		var dr := field.road_distance(p)
		var dw := field.river_distance(p)
		var verge := (dr > 2.4 and dr < 4.5) or (dw > 4.0 and dw < 8.0)
		if not verge and rng.randf() > 0.25:
			continue
		if dr < 2.4 or field.objective.distance_to(p) < 12.0 or _near_house(p, houses):
			continue
		var s := rng.randf_range(0.1, 0.32)
		var b := Basis.from_euler(Vector3(rng.randf() * 0.6, rng.randf() * TAU, rng.randf() * 0.6)).scaled(Vector3(s, s * rng.randf_range(0.5, 0.8), s * rng.randf_range(0.8, 1.3)))
		out.append(Transform3D(b, Vector3(p.x, field.height(p.x, p.y) - 0.03, p.y)))
	return out


static func _near_house(p: Vector2, houses: Array[Vector2]) -> bool:
	for h in houses:
		if h.distance_to(p) < 6.5:
			return true
	return false


## River flow map over [-extent, extent]²: RG = flow direction (0.5 = still),
## B = shore foam (1 at the water line, fading over ~1 m of depth), A = 1.
static func flow_map(field: TerrainField, extent: float) -> ImageTexture:
	var img := Image.create(FLOW_RES, FLOW_RES, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 0.0, 1.0))
	if field.river == null:
		return ImageTexture.create_from_image(img)
	var pts: PackedVector2Array = field.river.points
	var texel := 2.0 * extent / FLOW_RES
	const REACH := 9.0
	# Nearest river segment per texel, visiting only texels near each segment.
	var dist := PackedFloat32Array()
	dist.resize(FLOW_RES * FLOW_RES)
	dist.fill(REACH)
	var dirs := PackedVector2Array()
	dirs.resize(FLOW_RES * FLOW_RES)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg_dir := (b - a).normalized()
		var lo := (Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * REACH + Vector2.ONE * extent) / texel
		var hi := (Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * REACH + Vector2.ONE * extent) / texel
		for y in range(maxi(0, floori(lo.y)), mini(FLOW_RES, ceili(hi.y))):
			for x in range(maxi(0, floori(lo.x)), mini(FLOW_RES, ceili(hi.x))):
				var p := Vector2(-extent + (x + 0.5) * texel, -extent + (y + 0.5) * texel)
				var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
				var k := y * FLOW_RES + x
				if d < dist[k]:
					dist[k] = d
					dirs[k] = seg_dir
	for k in dist.size():
		if dist[k] >= REACH:
			continue
		var x := k % FLOW_RES
		var y := k / FLOW_RES
		var p := Vector2(-extent + (x + 0.5) * texel, -extent + (y + 0.5) * texel)
		var depth := TerrainField.WATER_Y - field.height(p.x, p.y)
		var foam := clampf(1.0 - depth / 0.9, 0.0, 1.0) if depth > -0.3 else 0.0
		# Faster in the middle of the channel, slack at the banks.
		var speed := clampf(1.0 - dist[k] / 7.0, 0.15, 1.0)
		# A: water depth, 0 at the bank, 1 from 2.2 m down (the water shader's shallow-to-deep colour)
		img.set_pixel(x, y, Color(0.5 + dirs[k].x * 0.5 * speed, 0.5 + dirs[k].y * 0.5 * speed, foam, clampf(depth / 2.2, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)
