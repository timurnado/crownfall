extends Node
## Taps meadow cells with real input events and checks what gets selected:
## the cell under the finger, a built tower by its body, and quick taps on
## neighbouring cells as separate selections (not a double-tap zoom).
## xvfb-run godot --path . --resolution 1280x720 res://tools/pick_check.tscn

var fails := 0
var battle: Battle


func _ready() -> void:
	Game.save.data.seen_hints = {"slot": true, "build": true, "start": true, "upgrade": true, "air": true, "ability": true, "boss": true}
	Game.save.data.seen_enemies = {}
	for id in Game.db.enemies:
		Game.save.data.seen_enemies[id] = true
	battle = Battle.new("greenvale_meadow_01")
	add_child(battle)
	battle.input.tap_max_ms = 600000
	await _frames(8)
	battle.cam.zoom_by(0.01)
	await _frames(40)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var free: Array[int] = []
	for i in battle.field.slots.size():
		if battle.sim.can_build(i, "archer") or battle.sim.towers.has(i):
			free.append(i)
	var ok := 0
	var tried := 0
	for k in 40:
		var cell: int = free[rng.randi() % free.size()]
		var sp := _screen(battle.view.slot_world_pos(cell))
		if not get_viewport().get_visible_rect().grow(-60).has_point(sp):
			continue
		tried += 1
		battle.deselect()
		await _tap(sp)
		await _frames(31)  # let any double-tap window lapse between samples
		if battle._slot == cell:
			ok += 1
	_expect(tried >= 20 and ok == tried, "tap selects the cell under the finger (%d / %d)" % [ok, tried])
	# A built tower is picked by its body.
	var c: int = free[3]
	battle.sim.gold += 1000
	battle.select_slot(c)
	battle.build_selected("archer")
	battle.deselect()
	await _frames(10)
	await _tap(_screen(battle.view.slot_world_pos(c) + Vector3(0, 3.0, 0)))
	_expect(battle._slot == c, "tapping a tower's body selects that tower")
	# Two quick taps on neighbouring cells select both, no zoom.
	battle.deselect()
	battle.input.double_tap_ms = 600000
	var d0: float = battle.cam._target_distance
	var a: int = free[10]
	var b := -1
	for j in free:
		var dist := battle.field.slots[j].distance_to(battle.field.slots[a])
		if j != a and dist < 4.5 and not battle.sim.towers.has(j):
			b = j
			break
	await _tap(_screen(battle.view.slot_world_pos(a)))
	await _tap(_screen(battle.view.slot_world_pos(b)))
	_expect(battle._slot == b and is_equal_approx(battle.cam._target_distance, d0), "quick taps on neighbouring cells select, no zoom")
	get_tree().quit(fails)


func _screen(world: Vector3) -> Vector2:
	var canvas := battle.cam.camera.unproject_position(world)
	return get_viewport().get_final_transform() * canvas


func _expect(cond: bool, what: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + what)
	if not cond:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _tap(pos: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = pos
		ev.global_position = pos
		Input.parse_input_event(ev)
		await _frames(1)
	await _frames(1)
