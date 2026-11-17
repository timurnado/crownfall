class_name TouchScroll
extends ScrollContainer
## Scroll area that scrolls with a finger drag that starts anywhere inside it,
## also on buttons and panels (Godot's ScrollContainer only sees drags that
## reach it, and cards and buttons stop them). Once a drag passes the dead
## zone the press on the button under the finger is cancelled, so scrolling
## never triggers a button. Releases keep a little momentum.

const DEADZONE := 10.0

var _down := false
var _dragging := false
var _start := Vector2.ZERO
var _last := Vector2.ZERO
var _velocity := 0.0
var _last_ms := 0
var _injecting := false


func _ready() -> void:
	scroll_deadzone = 1000  # our own drag handling replaces the built-in one
	set_process(true)


func _horizontal() -> bool:
	return vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED


func _input(event: InputEvent) -> void:
	if _injecting or not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var pos := _local(event.position)
		if event.pressed:
			_down = Rect2(Vector2.ZERO, size).has_point(pos)
			_dragging = false
			_start = pos
			_last = pos
			_velocity = 0.0
			_last_ms = Time.get_ticks_msec()
		elif _down:
			# The release reaches the button, which lets go without firing
			# because its last motion was outside it (see _cancel_press).
			_down = false
			_dragging = false
	elif event is InputEventMouseMotion and _down:
		var pos := _local(event.position)
		if not _dragging and pos.distance_to(_start) > DEADZONE:
			var along := absf((pos - _start).x) if _horizontal() else absf((pos - _start).y)
			if along < DEADZONE * 0.7:
				return  # mostly across the scroll direction: leave it to the content (sliders)
			_dragging = true
			_cancel_press()
		if _dragging:
			var d := (pos - _last).x if _horizontal() else (pos - _last).y
			_scroll_by(-d)
			var now := Time.get_ticks_msec()
			var dt := maxf(float(now - _last_ms) / 1000.0, 1.0 / 120.0)
			_velocity = lerpf(_velocity, -d / dt, 0.4)
			_last_ms = now
			_last = pos
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _down or absf(_velocity) < 5.0:
		if not _down:
			_velocity = 0.0
		return
	_scroll_by(_velocity * delta)
	_velocity *= exp(-5.0 * delta)


func _scroll_by(amount: float) -> void:
	if _horizontal():
		scroll_horizontal = int(scroll_horizontal + amount)
	else:
		scroll_vertical = int(scroll_vertical + amount)


func _local(viewport_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * viewport_pos


## A held motion far outside the window tells the pressed button the finger
## left it, so the coming release does not fire it.
func _cancel_press() -> void:
	_injecting = true
	var ev := InputEventMouseMotion.new()
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.position = Vector2(-10000, -10000)
	ev.global_position = ev.position
	get_viewport().push_input(ev, true)
	_injecting = false
