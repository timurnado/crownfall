class_name IconRect
extends Control
## Small vector icons drawn in code (crisp at any resolution, no texture memory).
## Final art can swap these for an atlas without changing callers.

@export var icon := "":
	set(v):
		icon = v
		queue_redraw()
@export var color := Color(0.96, 0.9, 0.78):
	set(v):
		color = v
		queue_redraw()
## "compass": radians the needle is turned (the map's north on screen).
var turn := 0.0:
	set(v):
		turn = v
		queue_redraw()


func _init(icon_id := "", min_size := 28.0, tint := Color(0.96, 0.9, 0.78)) -> void:
	icon = icon_id
	color = tint
	custom_minimum_size = Vector2(min_size, min_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	var u := s / 24.0  # icons are designed on a 24-unit grid
	var p := func(x: float, y: float) -> Vector2: return c + Vector2(x - 12.0, y - 12.0) * u
	var w := 2.0 * u
	match icon:
		"heart":
			draw_circle(p.call(8, 9), 4.5 * u, color)
			draw_circle(p.call(16, 9), 4.5 * u, color)
			draw_colored_polygon(PackedVector2Array([p.call(3.8, 11), p.call(20.2, 11), p.call(12, 21)]), color)
		"coin":
			draw_circle(c, 9 * u, color)
			draw_circle(c, 6 * u, color.darkened(0.25))
			draw_circle(c, 3 * u, color)
		"wave":
			for i in 3:
				draw_arc(p.call(12, 20), (5.0 + i * 5.0) * u, PI * 1.2, PI * 1.8, 12, color, w)
		"pause":
			draw_rect(Rect2(p.call(6, 5), Vector2(4, 14) * u), color)
			draw_rect(Rect2(p.call(14, 5), Vector2(4, 14) * u), color)
		"play":
			draw_colored_polygon(PackedVector2Array([p.call(7, 4), p.call(20, 12), p.call(7, 20)]), color)
		"fast":
			draw_colored_polygon(PackedVector2Array([p.call(3, 5), p.call(12, 12), p.call(3, 19)]), color)
			draw_colored_polygon(PackedVector2Array([p.call(12, 5), p.call(21, 12), p.call(12, 19)]), color)
		"faster":
			for i in 3:
				var x := 1.0 + i * 7.0
				draw_colored_polygon(PackedVector2Array([p.call(x, 5), p.call(x + 8, 12), p.call(x, 19)]), color)
		"compass":
			# A ring and a needle whose red end points to the map's north.
			draw_arc(c, 10 * u, 0, TAU, 32, color, w * 0.6)
			var n := Vector2(sin(turn), -cos(turn))
			var side := Vector2(-n.y, n.x) * 2.8 * u
			draw_colored_polygon(PackedVector2Array([c + n * 8 * u, c + side, c - side]), Color(0.9, 0.3, 0.25))
			draw_colored_polygon(PackedVector2Array([c - n * 8 * u, c - side, c + side]), color)
		"close":
			draw_line(p.call(6, 6), p.call(18, 18), color, w * 1.2)
			draw_line(p.call(18, 6), p.call(6, 18), color, w * 1.2)
		"up":
			draw_colored_polygon(PackedVector2Array([p.call(12, 3), p.call(21, 13), p.call(15, 13), p.call(15, 21), p.call(9, 21), p.call(9, 13), p.call(3, 13)]), color)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var r := (10.0 if i % 2 == 0 else 4.4) * u
				var a := -PI / 2 + i * PI / 5
				pts.append(c + Vector2(cos(a), sin(a)) * r)
			draw_colored_polygon(pts, color)
		"archer":
			draw_arc(p.call(7, 12), 9 * u, -PI * 0.38, PI * 0.38, 16, color, w)
			draw_line(p.call(10.4, 3.6), p.call(10.4, 20.4), color, u)
			draw_line(p.call(4, 12), p.call(20, 12), color, w)
			draw_colored_polygon(PackedVector2Array([p.call(22, 12), p.call(17, 9), p.call(17, 15)]), color)
		"ballista":
			draw_line(p.call(3, 21), p.call(19, 5), color, w * 1.3)
			draw_colored_polygon(PackedVector2Array([p.call(22, 2), p.call(14, 5), p.call(19, 10)]), color)
			draw_arc(p.call(9, 15), 8 * u, -PI * 0.95, -PI * 0.05, 14, color, w)
		"cannon":
			draw_circle(p.call(11, 13), 7.5 * u, color)
			draw_line(p.call(16, 7), p.call(20, 3), color, w)
			draw_circle(p.call(20.5, 3), 1.6 * u, Color(1.0, 0.7, 0.25))
		"frost":
			for i in 3:
				var a := i * PI / 3
				var d := Vector2(cos(a), sin(a)) * 9.5 * u
				draw_line(c - d, c + d, color, w)
				for sgn in [-1.0, 1.0]:
					var tip: Vector2 = c + d * sgn
					draw_line(tip, tip - d.rotated(0.6) * 0.3 * sgn, color, u * 1.4)
					draw_line(tip, tip - d.rotated(-0.6) * 0.3 * sgn, color, u * 1.4)
		"arcane":
			draw_arc(c, 8.5 * u, 0, TAU, 28, color, w)
			var pts := PackedVector2Array()
			for i in 8:
				var r := (7.0 if i % 2 == 0 else 2.6) * u
				var a := -PI / 2 + i * PI / 4
				pts.append(c + Vector2(cos(a), sin(a)) * r)
			draw_colored_polygon(pts, color)
		"venom":
			draw_circle(p.call(12, 15), 6.5 * u, color)
			draw_colored_polygon(PackedVector2Array([p.call(12, 2), p.call(18, 13), p.call(6, 13)]), color)
			draw_circle(p.call(10, 16), 1.8 * u, color.darkened(0.35))
		"meteor":
			draw_circle(p.call(15, 15), 6 * u, color)
			draw_colored_polygon(PackedVector2Array([p.call(2, 2), p.call(18.5, 10), p.call(10, 18.5)]), color)
		"frost_nova":
			draw_arc(c, 9.5 * u, 0, TAU, 28, color, w)
			draw_arc(c, 5 * u, 0, TAU, 20, color, w)
			draw_circle(c, 1.8 * u, color)
		"barrier":
			draw_colored_polygon(PackedVector2Array([p.call(12, 2), p.call(21, 5), p.call(20, 14), p.call(12, 22), p.call(4, 14), p.call(3, 5)]), color)
			draw_colored_polygon(PackedVector2Array([p.call(12, 5.5), p.call(17.5, 7.5), p.call(17, 13), p.call(12, 18), p.call(7, 13), p.call(6.5, 7.5)]), color.darkened(0.3))
		"lock":
			draw_rect(Rect2(p.call(5, 11), Vector2(14, 10) * u), color)
			draw_arc(p.call(12, 11), 4.5 * u, PI, TAU, 14, color, w)
