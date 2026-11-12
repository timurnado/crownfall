class_name SimRoute
extends RefCounted
## A fixed enemy route: a polyline on the ground plane, parameterised by distance.

var id: String
var points: PackedVector2Array
var is_air := false
var length := 0.0
var _cum: PackedFloat32Array


func _init(route_id: String, pts: Array, air := false) -> void:
	id = route_id
	is_air = air
	for p in pts:
		points.append(Vector2(p[0], p[1]))
	_cum.append(0.0)
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
		_cum.append(length)


func position_at(dist: float) -> Vector2:
	if dist <= 0.0:
		return points[0]
	if dist >= length:
		return points[points.size() - 1]
	var i := _segment_index(dist)
	var seg := _cum[i + 1] - _cum[i]
	return points[i].lerp(points[i + 1], (dist - _cum[i]) / seg)


func direction_at(dist: float) -> Vector2:
	var i := _segment_index(clampf(dist, 0.0, length - 0.001))
	return (points[i + 1] - points[i]).normalized()


func distance_to_point(p: Vector2) -> float:
	var best := INF
	for i in range(points.size() - 1):
		var c := Geometry2D.get_closest_point_to_segment(p, points[i], points[i + 1])
		best = minf(best, c.distance_to(p))
	return best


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
