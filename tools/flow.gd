extends Node
## Verifies the app flow with real clicks: title -> level select -> battle, then a
## close-up of a wave with a meteor strike.  tools/shot.sh res://tools/flow.tscn -- out=/tmp/flow

var out := "/tmp/flow"
var report := PackedStringArray()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	# A fresh save of its own: the flow expects a new player (only the first meadow
	# open, every hint unseen) and must not touch the player's own save.
	Game.save = SaveGame.new("user://flow_save.json")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while main._swapping:
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	await _shot("title")
	await _click(_find_button(main, tr("menu.settings")))
	await _frames(3)
	_expect(_find_button(main, "Türkçe") != null, "settings page opens")
	await _shot("settings")
	await _click(_find_button(main, "Türkçe"))
	await _frames(3)
	_expect(TranslationServer.get_locale().begins_with("tr"), "language switches to Turkish")
	await _shot("settings_tr")
	await _click(_find_button(main, "English"))
	await _frames(2)
	await _click(_find_button(main, tr("menu.back")))
	await _frames(2)
	await _click(_find_button(main, tr("menu.credits")))
	await _frames(3)
	await _shot("credits")
	await _click(_find_button(main, tr("menu.back")))
	await _frames(2)
	await _click(_find_button(main, tr("menu.achievements")))
	await _frames(3)
	var ach_count: int = (Game.db.achievements.keys().filter(func(id): return not id.begins_with("_"))).size()
	_expect(_find_label(main, tr(Game.db.achievements.first_victory.name_key)) != null, "achievements page lists %d goals" % ach_count)
	await _shot("achievements")
	await _click(_find_button(main, tr("menu.back")))
	await _frames(2)
	_expect(Game.music.current == "menu", "menu music playing")
	Game.save.data.seen_hints = {}
	Game.save.data.seen_enemies = {}
	await _click(_find_button(main, tr("menu.play")))
	await _frames(3)
	await _shot("levels")
	_expect(_find_tile(main, "greenvale_06") != null and _find_tile(main, "greenvale_01") != null,
		"level select lists the Greenvale road levels")
	var shards_btn: Button = null
	for n in main.find_children("*", "Button", true, false):
		if n.text.begins_with(tr("menu.shards")) and n.is_visible_in_tree():
			shards_btn = n
	_expect(shards_btn != null, "campaign page has a Crown Shards button")
	if shards_btn:
		await _click(shards_btn)
		await _frames(3)
		_expect(_find_button(main, tr("shards.refund")) != null, "Crown Shards page opens")
		await _shot("shards")
		await _click(_find_button(main, tr("menu.back")))
		await _frames(3)
	# The campaign opens on the first meadow (open field): every player can start there.
	var level_btn := _find_tile(main, "greenvale_meadow_01")
	_expect(level_btn != null and not level_btn.disabled, "level select opens with Foxglove Meadow")
	await _click(level_btn)
	await _frames(2)
	while main._swapping:
		await get_tree().process_frame
	await _frames(6)
	var battle: Battle = main._screen as Battle
	_expect(battle != null, "clicking the level starts a battle")
	_expect(Game.music.current == "battle", "battle music playing")
	if battle:
		battle.input.tap_max_ms = 600000
		battle.input.double_tap_ms = 600000
		await _frames(6)
		var intro: EnemyIntro = battle.get_node("EnemyIntro")
		_expect(intro._shown == "goblin_runner", "first wave introduces the goblin runner")
		await _shot("enemy_intro")
		_expect(not battle.hud._tip.visible, "tutorial waits while the enemy card is open")
		intro._close(true)
		await _frames(3)
		_expect(battle.hud._tip.visible and battle.hud._tip_label.text == tr("hint.field"), "first hint: build anywhere on the meadow")
		await _shot("hint_field")
		var cell: int = battle.get_node("Tutorial")._suggested(battle.sim)
		battle.select_slot(cell)
		await _frames(3)
		_expect(battle.hud._tip_label.text == tr("hint.build"), "second hint: pick and build")
		await _shot("hint_build")
		_expect(battle.hud._build_btns.has("archer") and battle.hud._build_btns.has("cannon") and not battle.hud._build_btns.has("venom"),
			"build menu lists only the towers unlocked on this level")
		battle.build_selected("archer")
		_expect(battle.sim.towers.has(cell), "tower built on the meadow")
		battle.deselect()
		await _frames(3)
		# The first meadow walks through the abilities next (ability_tour_check.tscn
		# tests the tour itself); skipped here, the wave hint follows.
		_expect(battle.hud.ability_tour_visible(), "then the ability tour opens")
		battle.get_node("Tutorial").tour_skip()
		await _frames(3)
		_expect(battle.hud._tip_label.text == tr("hint.start_field"), "third hint: start the wave")
		await _shot("hint_start")
		for step in [[10, "archer"], [8, "cannon"], [9, "frost"], [7, "arcane"], [11, "ballista"], [6, "venom"]]:
			battle.select_slot(step[0])
			battle.build_selected(step[1])
		battle.sim.gold += 2000
		for step in [[10, "archer"], [8, "cannon"], [9, "frost"], [7, "arcane"], [11, "ballista"], [6, "venom"]]:
			battle.select_slot(step[0])
			battle.build_selected(step[1])
		battle.deselect()
		await _frames(10)
		await _shot("towers_game_camera")
		battle.start_wave()
		battle.cam.zoom_by(0.01)
		battle.cam.jump_to(Vector2(2, 4))
		battle.speed = 2
		battle.max_steps_per_frame = 30
		var guard := 0
		while guard < 400:
			guard += 1
			await get_tree().process_frame
			var near := 0
			for e in battle.sim.enemies:
				if e.pos.distance_to(Vector2(-2, 5)) < 9.0:
					near += 1
			if near >= 3:
				break
		await _shot("closeup_wave")
		battle.sim.cast_ability("meteor", Vector2(0, 5))
		await _frames(2)
		await _shot("closeup_meteor_falling")
		await _frames(6)
		await _shot("closeup_meteor_after")
		# double tap zooms in, a swipe keeps gliding after release
		battle.cam.zoom_by(10.0)
		await _frames(20)
		var far := battle.cam._target_distance
		# Off the meadow's grid: on a cell the first tap selects it and the second
		# one is a selection too (Battle._on_double_tap), so look for open ground.
		battle.deselect()
		var canvas := get_viewport().get_visible_rect().size * 0.5
		for p in [Vector2(0.5, 0.5), Vector2(0.1, 0.5), Vector2(0.9, 0.5), Vector2(0.5, 0.15), Vector2(0.5, 0.85), Vector2(0.1, 0.15), Vector2(0.9, 0.85)]:
			var q: Vector2 = get_viewport().get_visible_rect().size * p
			if battle._pick_cell(q) < 0 and battle.tower_at(q) < 0:
				canvas = q
				break
		var centre := get_viewport().get_final_transform() * canvas
		for k in 2:
			for pressed in [true, false]:
				var ev := InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = pressed
				ev.position = centre
				ev.global_position = centre
				Input.parse_input_event(ev)
				await _frames(1)
		await _frames(2)
		_expect(battle.cam._target_distance < far * 0.6, "double tap zooms in")
		battle.cam.fling(Vector2(1500, 0))
		var f0 := battle.cam._target_focus
		await _frames(10)
		_expect(battle.cam._target_focus.distance_to(f0) > 1.0, "a fling keeps the camera gliding")
		# the speed button goes 1x, 2x, 3x and back to 1x
		battle.speed = 1
		var seen := []
		for k in 3:
			await _click(battle.hud._speed_btn)
			await _frames(1)
			seen.append([battle.speed, (battle.hud._speed_btn.find_child("Icon", true, false) as IconRect).icon])
		_expect(seen == [[2, "fast"], [3, "faster"], [1, "play"]], "speed button cycles 1x, 2x, 3x, 1x %s" % [seen])
		battle.set_paused(true)
		await _frames(2)
		var leave := _find_button(main, tr("hud.quit"))
		await _click(leave)
		await _frames(2)
		_expect(main._screen == battle and leave.text == tr("hud.confirm_leave"), "leaving asks for a second tap")
		await _shot("pause_confirm")
		await _click(leave)
		await _frames(2)
		_expect(main._swapping and main._cover.visible, "the second tap fades out to the menu")
		while main._swapping:
			await get_tree().process_frame
		await get_tree().create_timer(0.4).timeout
		_expect(main._screen is MenuScreen and not main._cover.visible, "back on the level select, the cover gone")
		_expect(_find_tile(main, "greenvale_meadow_01") != null, "the level select lists the levels again")
		await _shot("back_to_levels")
	print("\n".join(report))
	get_tree().quit()


func _find_button(root: Node, text: String) -> Button:
	for n in root.find_children("*", "Button", true, false):
		if n.text == text and n.is_visible_in_tree():
			return n
	return null


## A level tile on the campaign page: a button without text, its name in a label inside.
func _find_tile(root: Node, level_id: String) -> Button:
	var label := _find_label(root, tr(Game.db.levels[level_id].name_key))
	var n: Node = label
	while n != null and not n is Button:
		n = n.get_parent()
	return n as Button


func _find_label(root: Node, text: String) -> Label:
	for n in root.find_children("*", "Label", true, false):
		if n.text == text and n.is_visible_in_tree():
			return n
	return null


func _expect(cond: bool, what: String) -> void:
	report.append(("PASS  " if cond else "FAIL  ") + what)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot_name])


func _click(b: Button) -> void:
	if b == null:
		report.append("FAIL  button not found")
		return
	# Control coordinates are canvas units; input events use window pixels.
	var pos := get_viewport().get_final_transform() * (b.get_global_transform_with_canvas() * (b.size * 0.5))
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		Input.parse_input_event(ev)
		await _frames(1)
