class_name BattleInput
extends Node
## Turns raw touch / mouse events into three intents: tap, pan, zoom.
## Gameplay and camera listen to the signals; neither reads devices directly.

signal tap(screen_pos: Vector2)
signal pan(delta: Vector2)
signal zoom(factor: float)
signal fling(velocity: Vector2)  ## pixels per second at release, for inertia
signal grab                       ## a finger went down: stop any glide
signal double_tap(screen_pos: Vector2)
signal rotate(degrees: float)     ## turn the view: two-finger twist, Q / E, right-button drag

const KEY_TURN_DEG := 15.0
const RIGHT_DRAG_DEG_PER_PX := 0.3
var _right_down := false

var double_tap_ms := 320
const DOUBLE_TAP_PX := 24.0  # the same spot: two quick taps on neighbouring cells are two taps

const DRAG_THRESHOLD := 18.0  # canvas units; finger wobble on a phone stays a tap
var tap_max_ms := 800  # a deliberate press on a phone often lasts over half a second

var _touches: Dictionary = {}
var _start := Vector2.ZERO
var _start_ms := 0
var _dragging := false
var _mouse_down := false
var _velocity := Vector2.ZERO
var _last_move_ms := 0
var _last_tap_ms := -10000
var _last_tap_pos := Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_begin(event.position)
			else:
				_dragging = true  # a second finger cancels the tap
		else:
			_touches.erase(event.index)
			if _touches.is_empty():
				_end(event.position)
	elif event is InputEventScreenDrag:
		if _touches.size() >= 2 and _touches.has(event.index):
			var other: Vector2 = Vector2.ZERO
			for i in _touches:
				if i != event.index:
					other = _touches[i]
			var before: float = (_touches[event.index] - other).length()
			var after: float = (event.position - other).length()
			if before > 1.0 and after > 1.0:
				zoom.emit(before / after)
				# twist: the turn of the line between the two fingers
				var turn := rad_to_deg((_touches[event.index] - other).angle_to(event.position - other))
				if absf(turn) > 0.05:
					rotate.emit(turn)  # the map turns with the fingers
			pan.emit(event.relative * 0.5)
			_touches[event.index] = event.position
		elif _touches.has(event.index):
			_touches[event.index] = event.position
			_move(event.position, event.relative)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_mouse_down = event.pressed
			if event.pressed:
				_begin(event.position)
			else:
				_end(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_right_down = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom.emit(0.9)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom.emit(1.1)
	elif event is InputEventMouseMotion and _right_down and event.device != InputEvent.DEVICE_ID_EMULATION:
		rotate.emit(event.relative.x * RIGHT_DRAG_DEG_PER_PX)
	elif event is InputEventMouseMotion and _mouse_down and event.device != InputEvent.DEVICE_ID_EMULATION:
		_move(event.position, event.relative)
	elif event is InputEventKey and event.pressed and (event.keycode == KEY_Q or event.keycode == KEY_E):
		rotate.emit(-KEY_TURN_DEG if event.keycode == KEY_Q else KEY_TURN_DEG)
	elif event is InputEventMagnifyGesture:
		zoom.emit(1.0 / event.factor)
	elif event is InputEventPanGesture:
		pan.emit(-event.delta * 12.0)


func _begin(pos: Vector2) -> void:
	_start = pos
	_start_ms = Time.get_ticks_msec()
	_dragging = false
	_velocity = Vector2.ZERO
	grab.emit()


func _move(pos: Vector2, relative: Vector2) -> void:
	if not _dragging and pos.distance_to(_start) > DRAG_THRESHOLD:
		_dragging = true
	if _dragging:
		pan.emit(relative)
		var now := Time.get_ticks_msec()
		var dt := maxf(float(now - _last_move_ms) / 1000.0, 1.0 / 120.0)
		_last_move_ms = now
		_velocity = _velocity.lerp(relative / dt, 0.4)


func _end(pos: Vector2) -> void:
	var now := Time.get_ticks_msec()
	if not _dragging and now - _start_ms <= tap_max_ms:
		if now - _last_tap_ms <= double_tap_ms and pos.distance_to(_last_tap_pos) <= DOUBLE_TAP_PX:
			double_tap.emit(pos)
			_last_tap_ms = -10000
		else:
			tap.emit(pos)
			_last_tap_ms = now
			_last_tap_pos = pos
	elif _dragging and now - _last_move_ms < 80:
		fling.emit(_velocity)
	_dragging = false
