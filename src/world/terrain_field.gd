class_name TerrainField
extends RefCounted
## Analytic description of a level's ground: height and surface masks derived
## from the level's `world` block (seed, routes, river, objective). Everything
## visual (mesh, props, enemy heights, picking) samples this one source.

const WATER_Y := -1.5

var size: float
var half: float
var ground_routes: Array[SimRoute] = []
var river: SimRoute
var slots: PackedVector2Array
var objective := Vector2.ZERO
var _hills := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _patch := FastNoiseLite.new()


func _init(level: Dictionary) -> void:
	var w: Dictionary = level.world
	size = float(w.size)
	half = size * 0.5
	for id in level.routes:
		var r: Dictionary = level.routes[id]
		if not r.get("air", false):
			ground_routes.append(SimRoute.new(id, r.points, false, true))
	if w.has("river"):
		river = SimRoute.new("river", w.river, false, true)
	for s in level.build_slots:
		slots.append(Vector2(s[0], s[1]))
	objective = Vector2(w.objective.pos[0], w.objective.pos[1])
	var world_seed := int(w.seed)
	_hills.seed = world_seed
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 0.014
	_hills.fractal_octaves = 3
	_detail.seed = world_seed + 11
	_detail.frequency = 0.09
	_detail.fractal_octaves = 2
	_patch.seed = world_seed + 23
	_patch.frequency = 0.03


func road_distance(p: Vector2) -> float:
	var d := INF
	for r in ground_routes:
		d = minf(d, r.distance_to_point(p))
	return d


func river_distance(p: Vector2) -> float:
	return river.distance_to_point(p) if river else INF


## Gently rolling ground the road is laid on (before the river is cut).
func _road_bed(p: Vector2) -> float:
	return 0.9 + _hills.get_noise_2dv(p * 0.5) * 1.6


func height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := _hills.get_noise_2dv(p) * 5.0 + _detail.get_noise_2dv(p) * 0.5 + 1.2
	# Hills rise toward the map edge to frame the valley.
	var edge := maxf(absf(x), absf(z)) / half
	h += smoothstep(0.62, 1.05, edge) * (9.0 + _hills.get_noise_2dv(p * 1.7) * 7.0)
	h = maxf(h, 0.2)
	# Road and building plots are levelled.
	var bed := _road_bed(p)
	h = lerpf(h, bed, smoothstep(9.0, 2.2, road_distance(p)))
	for s in slots:
		var ds := s.distance_to(p)
		if ds < 6.0:
			h = lerpf(h, _plot_height(s), smoothstep(6.0, 2.6, ds))
	var dobj := objective.distance_to(p)
	if dobj < 22.0:
		h = lerpf(h, _road_bed(objective) + 0.2, smoothstep(22.0, 12.0, dobj))
	# River channel.
	var dr := river_distance(p)
	if dr < 16.0:
		h = lerpf(h, minf(h, 1.0), smoothstep(16.0, 7.0, dr))
		h -= smoothstep(6.5, 1.5, dr) * 4.6
	return h


func _plot_height(s: Vector2) -> float:
	return lerpf(_road_bed(s), 0.9, 0.3) + 0.15


## Height units stand on: the terrain, or the bridge deck where a road crosses water.
func walk_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := height(x, z)
	if road_distance(p) < 2.6:
		h = maxf(h, _road_bed(p))
	return h


func slot_height(i: int) -> float:
	return height(slots[i].x, slots[i].y)


func road_mask(p: Vector2) -> float:
	return smoothstep(2.7, 1.2, road_distance(p))


func river_mask(p: Vector2) -> float:
	return smoothstep(7.5, 4.0, river_distance(p))


func forest_mask(p: Vector2) -> float:
	return smoothstep(-0.05, 0.35, _patch.get_noise_2dv(p))


func normal(x: float, z: float) -> Vector3:
	var e := 0.4
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()


## Intersect a ray with the terrain (for touch picking). Returns null on miss.
func raycast(origin: Vector3, dir: Vector3, max_dist := 400.0) -> Variant:
	var t := 0.0
	var step := 1.0
	var prev_t := 0.0
	while t < max_dist:
		var p := origin + dir * t
		if absf(p.x) <= half * 1.5 and absf(p.z) <= half * 1.5 and p.y <= maxf(height(p.x, p.z), WATER_Y):
			var lo := prev_t
			var hi := t
			for i in 12:
				var mid := (lo + hi) * 0.5
				var q := origin + dir * mid
				if q.y <= maxf(height(q.x, q.z), WATER_Y):
					hi = mid
				else:
					lo = mid
			return origin + dir * hi
		prev_t = t
		t += step
	return null
