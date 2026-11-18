extends Node
## Taps meadow cells with real input events and checks what gets selected:
## the cell under the finger, a built tower by its body, and quick taps on
## neighbouring cells as separate selections (not a double-tap zoom). Then on a
## road level with a simulated iPhone notch (landscape safe-area insets): a
## tower is selected by a tap on its foot, body or top, by a long press and by
## a quick second tap, and its panel (also the tall branch choice) is wholly
## inside the safe area and does not cover lives / gold / wave.
## xvfb-run godot --path . --resolution 1280x720 res://tools/pick_check.tscn [-- shots=/tmp/dir]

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
	await _road_towers()
	get_tree().quit(fails)


## Road level, notch on the left, home indicator at the bottom (iPhone landscape).
func _road_towers() -> void:
	battle.queue_free()
	await _frames(2)
	UiKit.debug_insets = Vector4(59, 0, 59, 21)
	battle = Battle.new("greenvale_01")
	add_child(battle)
	battle.input.tap_max_ms = 600000
	await _frames(40)
	battle.sim.gold += 20000
	var types := ["archer", "cannon", "frost", "ballista", "arcane"]
	var built: Array[int] = []
	for i in battle.field.slots.size():
		if built.size() >= types.size():
			break
		var sp := _screen(battle.view.slot_world_pos(i))
		if not get_viewport().get_visible_rect().grow(-140).has_point(sp):
			continue
		battle.select_slot(i)
		battle.build_selected(types[built.size()])
		built.append(i)
	battle.deselect()
	await _frames(20)
	var hits := 0
	var total := 0
	for slot in built:
		var t: SimTower = battle.sim.towers[slot]
		var h := float(Battle.TOWER_HEIGHT[t.type_id])
		for f in [0.08, 0.5, 0.92]:  # foot, body, top
			battle.deselect()
			await _tap(_screen(battle.view.slot_world_pos(slot) + Vector3(0, h * f, 0)))
			await _frames(2)
			total += 1
			if battle._slot == slot and battle.hud.panel_open():
				hits += 1
			else:
				print("  missed %s at %.0f %% of its height (selected %d)" % [t.type_id, f * 100, battle._slot])
	_expect(hits == total, "foot, body and top of every tower select it and open its panel (%d / %d)" % [hits, total])
	# A slow press (over half a second) is still a tap.
	battle.input.tap_max_ms = 800
	battle.deselect()
	await _tap(_screen(battle.view.slot_world_pos(built[0]) + Vector3(0, 3, 0)), 650)
	_expect(battle._slot == built[0], "a 0.65 s press selects the tower")
	# A quick second tap on a tower with nothing selected selects it (no zoom).
	battle.deselect()
	await _frames(30)
	var p := _screen(battle.view.slot_world_pos(built[1]) + Vector3(0, 2, 0))
	battle.input.double_tap_ms = 600000
	await _tap(p)
	battle.deselect()
	await _tap(p)
	_expect(battle._slot == built[1] and battle.hud.panel_open(), "a quick second tap on a tower selects it")
	battle.input.double_tap_ms = 320
	# Panels stay whole inside the safe area, below the top bar.
	battle.select_slot(built[0])
	await _frames(3)
	await _check_panel("tower panel")
	var t0: SimTower = battle.sim.towers[built[0]]
	for k in 6:
		if t0.needs_branch() or not t0.can_upgrade():
			break
		battle.upgrade_selected("")
	battle.select_slot(built[1])
	battle.select_slot(built[0])
	await _frames(3)
	_expect(t0.needs_branch(), "tower waits for its branch choice")
	await _check_panel("branch choice panel")
	var empty := -1
	for i in battle.field.slots.size():
		if not battle.sim.towers.has(i):
			empty = i
			break
	battle.select_slot(empty)
	await _frames(3)
	await _check_panel("build menu")
	UiKit.debug_insets = Vector4.ZERO


func _check_panel(what: String) -> void:
	var hud := battle.hud
	var panel: Control = hud._context
	var r := panel.get_global_rect()
	var vp := get_viewport().get_visible_rect().size
	var ins := UiKit.safe_insets()
	var safe := Rect2(ins.x, ins.y, vp.x - ins.x - ins.z, vp.y - ins.y - ins.w)
	_expect(panel.visible and safe.encloses(r), "%s inside the safe area (%s in %s)" % [what, r, safe])
	_expect(not r.intersects(hud._res.get_global_rect()) and not r.intersects(hud._ctl.get_global_rect()),
		"%s does not cover lives / gold / wave or the pause buttons" % what)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(6).path_join(what.replace(" ", "_") + ".png"))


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


func _tap(pos: Vector2, hold_ms := 0) -> void:
	for down in [true, false]:
		if not down and hold_ms > 0:
			await get_tree().create_timer(hold_ms / 1000.0).timeout
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = pos
		ev.global_position = pos
		Input.parse_input_event(ev)
		await _frames(1)
	await _frames(1)
