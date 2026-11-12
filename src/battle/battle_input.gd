class_name BattleInput
extends Node
## Turns raw touch / mouse events into three intents: tap, pan, zoom.
## Gameplay and camera listen to the signals; neither reads devices directly.

signal tap(screen_pos: Vector2)
signal pan(delta: Vector2)
signal zoom(factor: float)

const DRAG_THRESHOLD := 12.0
var tap_max_ms := 450

var _touches: Dictionary = {}
var _start := Vector2.ZERO
var _start_ms := 0
var _dragging := false
var _mouse_down := false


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
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom.emit(0.9)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom.emit(1.1)
	elif event is InputEventMouseMotion and _mouse_down and event.device != InputEvent.DEVICE_ID_EMULATION:
		_move(event.position, event.relative)
	elif event is InputEventMagnifyGesture:
		zoom.emit(1.0 / event.factor)
	elif event is InputEventPanGesture:
		pan.emit(-event.delta * 12.0)


func _begin(pos: Vector2) -> void:
	_start = pos
	_start_ms = Time.get_ticks_msec()
	_dragging = false


func _move(pos: Vector2, relative: Vector2) -> void:
	if not _dragging and pos.distance_to(_start) > DRAG_THRESHOLD:
		_dragging = true
	if _dragging:
		pan.emit(relative)


func _end(pos: Vector2) -> void:
	if not _dragging and Time.get_ticks_msec() - _start_ms <= tap_max_ms:
		tap.emit(pos)
	_dragging = false
