extends "res://tools/flow.gd"
## Daily challenge in the real app: campaign page button, today's page, a battle
## under the modifier, a win paying one Crown Shard (and not a second time).
## Uses its own save file, never the player's.
##   godot --path . --resolution 1280x720 res://tools/daily_scene.tscn -- out=/tmp/daily

const SAVE := "user://daily_scene_save.json"


func _ready() -> void:
	out = "/tmp/daily"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	_clear_save()
	var player_save := Game.save
	Game.save = SaveGame.new(SAVE)
	for id in Game.db.enemies:
		Game.save.data.seen_enemies[id] = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _swapped(main)
	main.show_menu("levels")
	await _swapped(main)
	_expect(_find_button(main, tr("menu.daily")) != null, "campaign page has a Daily Challenge button")
	await _click(_find_button(main, tr("menu.daily")))
	await _frames(3)
	_expect(_find_label(main, tr("daily.locked")) != null, "locked before the first win")
	await _shot("daily_locked")
	await _click(_find_button(main, tr("menu.back")))
	await _frames(2)
	for id in ["greenvale_meadow_01", "greenvale_meadow_02", "greenvale_01", "greenvale_02"]:
		Game.save.record_result(id, 2)
	main.show_menu("levels")
	await _swapped(main)
	await _shot("daily_campaign")
	await _click(_find_button(main, tr("menu.daily")))
	await _frames(3)
	var today := Game.daily_today()
	var mod: Dictionary = Game.db.daily.modifiers[today.modifier]
	_expect(_find_label(main, tr(mod.name_key)) != null, "today's page names the modifier (%s on %s)" % [today.modifier, today.level])
	_expect(_find_label(main, tr("daily.reward")) != null, "and the shard it pays")
	await _shot("daily_page")
	var shards := Game.save.shards_earned()
	await _click(_find_button(main, tr("daily.play")))
	await _frames(2)
	await _swapped(main)
	var battle = main._screen
	_expect(battle is Battle and battle.daily.get("modifier", "") == today.modifier, "Play starts today's battle")
	if not battle is Battle:
		print("
".join(report))
		get_tree().quit(1)
		return
	var expected: Dictionary = DailyChallenge.apply(Game.db.levels[today.level], Game.db.enemies, mod).level
	_expect(battle.sim.gold == int(expected.start_gold) and battle.sim.lives == int(expected.lives),
		"the modifier is in force (gold %d, lives %d)" % [battle.sim.gold, battle.sim.lives])
	_expect(battle.sim.level.get("abilities", []).size() == expected.get("abilities", []).size(), "abilities follow the modifier")
	await _shot("daily_battle")
	battle.sim.events.append({"t": "victory", "stars": 2})
	await _frames(20)
	_expect(Game.save.shards_earned() == shards + 1, "a win pays one Crown Shard")
	_expect(Game.save.stars_for(today.level) == 2, "the level's own stars are not touched")
	await _shot("daily_won")
	battle.finished.emit()
	await _swapped(main)
	_expect(_find_button(main, tr("menu.daily") + "  ✓") != null, "the button shows today is done")
	await _click(_find_button(main, tr("menu.daily") + "  ✓"))
	await _frames(3)
	_expect(_find_label(main, tr("daily.claimed")) != null, "today's page says the shard is claimed")
	await _shot("daily_claimed")
	_expect(not Game.save.record_daily(today.date) and Game.save.shards_earned() == shards + 1, "no second shard today")
	print("\n".join(report))
	Game.save = player_save
	_clear_save()
	get_tree().quit()


## Waits until the screen change (behind Main's cover) is over.
func _swapped(main: Node) -> void:
	while main._swapping:
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout


func _clear_save() -> void:
	for f in [SAVE, SAVE + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
