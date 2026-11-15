class_name SimRoute
extends RefCounted
## An enemy route: a polyline on the ground plane, parameterised by distance.
## Fixed routes come from level data; on open-field levels FlowField makes one
## per enemy and replaces it when the maze changes. `base` is the distance
## walked before this route began, so `dist` keeps counting up across reroutes
## (position_at(base) is the first point, `length` includes `base`).

var id: String
var points: PackedVector2Array
var is_air := false
var length := 0.0
var base := 0.0
var _cum: PackedFloat32Array


func _init(route_id: String, pts: Array, air := false, smooth := false) -> void:
	id = route_id
	is_air = air
	var raw := PackedVector2Array()
	for p in pts:
		raw.append(Vector2(p[0], p[1]))
	points = _round_corners(raw, 2) if smooth else raw
	_measure()


## A route straight from points (corners rounded once), starting at `start_dist`.
static func from_points(route_id: String, pts: PackedVector2Array, start_dist := 0.0, air := false) -> SimRoute:
	var r := SimRoute.new(route_id, [], air)
	r.points = _round_corners(pts, 1) if pts.size() > 2 else pts
	r.base = start_dist
	r._measure()
	return r


func _measure() -> void:
	_cum.clear()
	length = 0.0
	_cum.append(0.0)
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
		_cum.append(length)
	length += base


## Chaikin corner cutting: keeps the end points, rounds every bend.
static func _round_corners(pts: PackedVector2Array, passes: int) -> PackedVector2Array:
	for n in passes:
		var out := PackedVector2Array([pts[0]])
		for i in range(pts.size() - 1):
			out.append(pts[i].lerp(pts[i + 1], 0.25))
			out.append(pts[i].lerp(pts[i + 1], 0.75))
		out.append(pts[pts.size() - 1])
		pts = out
	return pts


func position_at(dist: float) -> Vector2:
	dist -= base
	if dist <= 0.0:
		return points[0]
	if dist >= length - base:
		return points[points.size() - 1]
	var i := _segment_index(dist)
	var seg := _cum[i + 1] - _cum[i]
	return points[i].lerp(points[i + 1], (dist - _cum[i]) / seg)


func direction_at(dist: float) -> Vector2:
	var i := _segment_index(clampf(dist - base, 0.0, length - base - 0.001))
	return (points[i + 1] - points[i]).normalized()


func distance_to_point(p: Vector2) -> float:
	var best := INF
	for i in range(points.size() - 1):
		var c := Geometry2D.get_closest_point_to_segment(p, points[i], points[i + 1])
		best = minf(best, c.distance_to(p))
	return best


func closest_point(p: Vector2) -> Vector2:
	var best := INF
	var out := points[0]
	for i in range(points.size() - 1):
		var c := Geometry2D.get_closest_point_to_segment(p, points[i], points[i + 1])
		if c.distance_to(p) < best:
			best = c.distance_to(p)
			out = c
	return out


func _segment_index(dist: float) -> int:
	var lo := 0
	var hi := _cum.size() - 2
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if _cum[mid] <= dist:
			lo = mid
		else:
			hi = mid - 1
	return lo
