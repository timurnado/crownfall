extends Control
## Checks TouchScroll with synthetic finger drags: a drag that starts on a
## button scrolls and does not press it; a short tap presses it.
## godot --path . res://tools/scroll_check.tscn   (prints PASS/FAIL, exit code = failures)

var fails := 0
var presses := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	for i in 30:
		var panel := PanelContainer.new()
		var b := Button.new()
		b.text = "Item %d" % i
		b.custom_minimum_size = Vector2(300, 60)
		b.pressed.connect(func(): presses += 1)
		panel.add_child(b)
		col.add_child(panel)
	var sc := UiKit.scroller(col)
	sc.position = Vector2(20, 20)
	sc.size = Vector2(400, 400)
	sc.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(sc)
	await _frames(3)
	var p := Vector2(150, 300)
	await _press(p, true)
	for k in 10:
		await _move(p - Vector2(0, 20 * (k + 1)))
	await _press(p - Vector2(0, 200), false)
	await _frames(2)
	_expect(sc.scroll_vertical >= 150, "drag starting on a button scrolls (%d px)" % sc.scroll_vertical)
	_expect(presses == 0, "dragging did not press a button")
	await _frames(30)
	var before := presses
	await _press(Vector2(150, 200), true)
	await _press(Vector2(150, 200), false)
	await _frames(2)
	_expect(presses == before + 1, "a tap still presses the button")
	get_tree().quit(fails)


func _expect(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _press(pos: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = pos
	ev.global_position = pos
	Input.parse_input_event(ev)
	await _frames(1)


func _move(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(ev)
	await _frames(1)
