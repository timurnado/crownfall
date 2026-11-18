extends Node
## The first meadow's ability tour, played with real input: after the first
## tower, before the first wave, a balloon sits above each ability button in
## turn (what it does, when to use it, its recharge), Next steps through, the
## last step closes it, and it is saved so the next battle does not show it.
## A second run checks Skip ends it at once, and a later level never shows it.
## godot --path . --resolution 1280x720 res://tools/ability_tour_check.tscn [-- shots=/tmp/dir]

const SAVE := "user://ability_tour_check.json"
var fails := 0
var battle: Battle


func _ready() -> void:
	var real := Game.save
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	Game.save = SaveGame.new(SAVE)
	Game.save.data.seen_hints = {"field": true, "slot": true, "build": true}
	Game.save.data.seen_enemies = {}
	for id in Game.db.enemies:
		Game.save.data.seen_enemies[id] = true
	await _walk_through()
	await _skip()
	await _not_on_later_levels()
	Game.save = real
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	get_tree().quit(fails)


func _open(level_id: String) -> void:
	if battle:
		battle.queue_free()
		await _frames(2)
	battle = Battle.new(level_id)
	add_child(battle)
	await _frames(40)


func _first_tower() -> void:
	for i in battle.field.slots.size():
		if battle.sim.can_build(i, "archer"):
			battle.select_slot(i)
			battle.build_selected("archer")
			break
	battle.deselect()
	await _frames(10)


func _walk_through() -> void:
	await _open(Game.level_order()[0])
	var hud := battle.hud
	_expect(not hud.ability_tour_visible(), "no tour before the first tower")
	await _first_tower()
	_expect(hud.ability_tour_visible(), "after the first tower the ability tour opens")
	var ids: Array = battle.sim.level.abilities
	for k in ids.size():
		var id: String = ids[k]
		await _frames(3)
		var balloon: Control = hud._tour
		var btn: Control = hud._ability_btns[id]
		var b := balloon.get_global_rect()
		var r := btn.get_global_rect()
		_expect(hud._tour_for == id, "step %d explains %s" % [k + 1, id])
		_expect(b.end.y <= r.position.y + 1.0 and b.position.x <= r.end.x and b.end.x >= r.position.x,
			"%s balloon sits above its button (%s over %s)" % [id, b, r])
		_expect(hud.panel_area().encloses(b), "%s balloon inside the safe area" % id)
		var text: String = hud._tour_label.text
		_expect(text.contains(str(int(battle.sim.ability_defs[id].cooldown))), "%s text gives its recharge (%s)" % [id, text])
		await _shot("tour_" + id)
		await _tap(hud._tour_next.get_global_rect().get_center())
	_expect(not hud.ability_tour_visible(), "the last Next closes the tour")
	_expect(Game.save.data.seen_hints.has("abilities"), "the tour is saved as seen")
	var again := SaveGame.new(SAVE)
	again.load_file()
	_expect(again.data.get("seen_hints", {}).has("abilities"), "and written to the save file")
	await _frames(10)
	_expect(battle.get_node("Tutorial")._current == "start", "then the start hint follows (%s)" % battle.get_node("Tutorial")._current)
	# A new battle on the same level: not again.
	await _open(Game.level_order()[0])
	await _first_tower()
	await _frames(10)
	_expect(not battle.hud.ability_tour_visible(), "seen once, never shown again")


func _skip() -> void:
	Game.save.data.seen_hints.erase("abilities")
	await _open(Game.level_order()[0])
	await _first_tower()
	_expect(battle.hud.ability_tour_visible(), "tour open again with a fresh save")
	var skip: Control = battle.hud._tour.find_child("Skip", true, false)
	await _tap(skip.get_global_rect().get_center())
	_expect(not battle.hud.ability_tour_visible(), "Skip closes the tour at once")
	_expect(Game.save.data.seen_hints.has("abilities"), "a skipped tour counts as seen")


func _not_on_later_levels() -> void:
	Game.save.data.seen_hints.erase("abilities")
	await _open(Game.level_order()[1])
	await _first_tower()
	await _frames(10)
	_expect(not battle.hud.ability_tour_visible(), "only the first meadow has the tour")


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
	await _frames(2)


func _shot(what: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(6).path_join(what + ".png"))
