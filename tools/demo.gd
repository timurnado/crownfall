extends Node
## Automated play-through used to verify the real game loop end to end and to
## capture screenshots:  tools/shot.sh res://tools/demo.tscn -- out=/tmp/shots
## It drives the same code paths as a player: real input events for taps and
## button clicks, then the public Battle intents for the rest of the match.

var out := "/tmp/shots"
var battle: Battle
var log_lines := PackedStringArray()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	battle = Battle.new("greenvale_01")
	add_child(battle)
	battle.input.tap_max_ms = 600000  # software rendering: frames are slow, taps are not
	await _frames(6)
	await _shot("01_battlefield")

	# --- real input: tap a build slot, click a tower button twice (choose, confirm)
	await _tap(battle.cam.camera.unproject_position(battle.view.slot_world_pos(11) + Vector3(0, 1.5, 0)))
	_expect(battle._slot == 11, "tap selects slot 11")
	_expect(battle.hud._context.visible, "build menu opens")
	await _shot("02_build_menu")
	var btn: Button = battle.hud._build_btns["archer"]
	await _tap(btn.get_global_rect().get_center())
	await _shot("03_range_preview")
	await _tap(btn.get_global_rect().get_center())
	_expect(battle.sim.towers.has(11), "two clicks build an archer tower")
	_expect(battle.hud._upgrade_btn != null, "tower panel shown after build")
	await _shot("04_tower_panel")
	# one-tap "Again" on another slot, then a full refund before the first wave
	await _tap(battle.cam.camera.unproject_position(battle.view.slot_world_pos(9) + Vector3(0, 1.5, 0)))
	_expect(battle.hud.repeat_btn != null and battle.hud.repeat_btn.visible, "Again button offered on an empty slot")
	if battle.hud.repeat_btn:
		var gold_before := battle.sim.gold
		await _tap(battle.hud.repeat_btn.get_global_rect().get_center())
		_expect(battle.sim.towers.has(9) and battle.sim.towers[9].type_id == "archer", "one tap on Again builds another archer")
		battle.select_slot(9)
		battle.sell_selected()
		_expect(battle.sim.gold == gold_before, "selling before the first wave refunds every coin")
	battle.select_slot(11)
	# drag pans the camera, wheel zooms
	var f0 := battle.cam._target_focus
	await _drag(Vector2(640, 300), Vector2(520, 360))
	_expect(battle.cam._target_focus.distance_to(f0) > 2.0, "drag pans camera")
	var d0 := battle.cam._target_distance
	for i in 6:
		_wheel(MOUSE_BUTTON_WHEEL_UP)
	await _frames(20)
	_expect(battle.cam._target_distance < d0, "wheel zooms in")
	await _shot("05_zoomed_in")
	battle.cam.zoom_by(10.0)
	battle.cam.jump_to(Vector2(12, 4))
	await _tap(Vector2(640, 120))  # empty ground: deselect
	_expect(battle._slot == -1, "tap on empty ground deselects")

	# --- play the level with the mixed plan through Battle intents
	battle.speed = 12  # a fast GPU runs 60 fps, so a fixed frame budget must still finish the level
	battle.max_steps_per_frame = 60
	var plan := BalanceBot.PLAN_MIXED
	var next := 1
	var shots := {1: "06_wave1", 4: "07_wave4_air", 7: "08_wave7", 10: "09_boss"}
	var meteor_shot := false
	var guard := 0
	while not battle._ended and guard < 30000:
		guard += 1
		while next < plan.size() and battle.sim.gold >= battle.sim.build_cost(plan[next][1]):
			battle.select_slot(plan[next][0])
			battle.build_selected(plan[next][1])
			next += 1
		if next >= plan.size():
			for slot in battle.sim.towers:
				var tw: SimTower = battle.sim.towers[slot]
				var br: String = String(tw.branch_ids()[slot % 2]) if tw.needs_branch() else ""
				if battle.sim.can_upgrade(slot, br):
					battle.select_slot(slot)
					battle.upgrade_selected(br)
					break
		battle.deselect()
		if battle.sim.state == SimWorld.STATE_BUILD:
			battle.start_wave()
		var lead: SimEnemy = null
		for e in battle.sim.enemies:
			if lead == null or e.progress() > lead.progress():
				lead = e
		if lead and lead.progress() > 0.5:
			if battle.sim.can_cast("meteor"):
				battle._on_ability_pressed("meteor")
				# aim where the player can see: the leader may be off screen or under the HUD
				battle.cam.jump_to(lead.pos)
				await _frames(2)
				await _tap(battle.cam.camera.unproject_position(battle.view.enemy_world_pos(lead)))
				_expect(not battle.sim.can_cast("meteor"), "meteor cast by tapping the battlefield")
				if not meteor_shot:
					meteor_shot = true
					await _frames(2)
					await _shot("10_meteor")
			if battle.sim.can_cast("frost_nova") and lead.progress() > 0.6:
				battle.sim.cast_ability("frost_nova", lead.pos)
			if lead.progress() > 0.9:
				battle._on_ability_pressed("barrier")
		var w := battle.sim.wave_index + 1
		if shots.has(w) and battle.sim.enemies.size() >= (1 if w == 10 else 5) and lead and lead.progress() > 0.35:
			battle.cam.jump_to(lead.pos.lerp(Vector2(12, 4), 0.6))
			await _frames(2)
			await _shot(shots[w])
			shots.erase(w)
		await get_tree().process_frame
	await _frames(4)
	await _shot("11_result")
	_expect(battle.sim.state == SimWorld.STATE_VICTORY, "level won (state=%s lives=%d)" % [battle.sim.state, battle.sim.lives])
	_expect(Game.save.stars_for("greenvale_01") >= 1, "stars saved")
	_expect(Game.save.data.achievements.has("first_victory"), "First Victory achievement earned")
	var banner: Control = battle.hud.find_child("AchievementBanner", true, false)
	if banner and banner.visible:
		await _frames(30)
		await _shot("12_achievement")
	log_lines.append("final: state=%s lives=%d stars=%d kills=%d fps~%.1f" % [battle.sim.state, battle.sim.lives, battle.sim.stars(), battle.sim.stats.kills, Engine.get_frames_per_second()])
	print("\n".join(log_lines))
	get_tree().quit()


func _expect(cond: bool, what: String) -> void:
	log_lines.append(("PASS  " if cond else "FAIL  ") + what)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot_name])


func _button(pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	Input.parse_input_event(ev)


func _tap(pos: Vector2) -> void:
	_button(pos, true)
	await _frames(1)
	_button(pos, false)
	await _frames(2)


func _drag(from: Vector2, to: Vector2) -> void:
	_button(from, true)
	await _frames(1)
	for i in 6:
		var ev := InputEventMouseMotion.new()
		ev.position = from.lerp(to, (i + 1) / 6.0)
		ev.global_position = ev.position
		ev.relative = (to - from) / 6.0
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(ev)
		await _frames(1)
	_button(to, false)
	await _frames(8)


func _wheel(button: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = Vector2(640, 360)
	Input.parse_input_event(ev)
