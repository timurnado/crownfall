extends Node
## Screenshots of the open-field (maze) levels in the real battle scene and
## checks of the build flow: the first-play hint, the grid and the enemies' walk,
## a legal cell (green ghost, preview of the new walk), a cell that would close
## the path (red, warning), the bot's maze with a wave walking it, and the
## second meadow. Uses its own save file, never the player's.
##   godot --path . res://tools/meadow_scene.tscn -- out=/tmp/meadow [only=new]
## (only=new: just the creek and ruined-wall meadows, 3 and 4)

var out := "/tmp/meadow"
var battle: Battle
var log_lines := PackedStringArray()
const SAVE := "user://meadow_scene_save.json"


func _ready() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		if a.begins_with("only="):
			only = a.substr(5)
	DirAccess.make_dir_recursive_absolute(out)
	_clear_save()
	Game.save = SaveGame.new(SAVE)
	for id in Game.db.enemies:
		Game.save.data.seen_enemies[id] = true
	if only == "":
		await _meadow_one()
		await _meadow_two()
	await _meadow_new("greenvale_meadow_03", "09_creek")
	await _meadow_new("greenvale_meadow_04", "11_ruins")
	print("\n".join(log_lines))
	_clear_save()
	get_tree().quit()


func _clear_save() -> void:
	for f in [SAVE, SAVE + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _open(level_id: String) -> void:
	if battle:
		battle.queue_free()
		await _frames(2)
	battle = Battle.new(level_id)
	battle.record_achievements = false
	add_child(battle)
	await _frames(8)


func _meadow_one() -> void:
	await _open("greenvale_meadow_01")
	var sim := battle.sim
	_expect(sim.maze != null and battle.view.get_node_or_null("FieldGrid") != null, "meadow 1 has a grid")
	_expect(battle.view.get_node_or_null("Plots") == null, "no stone plots on the meadow")
	await _wait(0.6)
	_expect(battle.hud._tip.visible, "first-play hint shows")
	await _shot("01_meadow_start")
	# Tap a legal cell beside the walk, as a player would.
	var cell := _cell_beside_path(sim)
	await _tap_cell(cell)
	_expect(battle._slot == cell, "tapping the meadow selects the cell")
	battle._on_build_chosen("archer")
	await _frames(3)
	_expect(battle.view._ghost != null and battle.view._preview_line.visible, "ghost tower and preview of the new walk")
	_expect(battle.view.walk_label_text.ends_with("+0") or battle.view.walk_label_text.contains("+"), "walk length over the preview: %s" % battle.view.walk_label_text)
	await _shot("02_ghost_ok")
	battle.build_selected("archer")
	await _frames(3)
	_expect(sim.towers.has(cell), "built by confirming")
	battle.deselect()
	# A wall across the meadow but one gap: the gap is refused with a warning.
	sim.gold = 100000
	var c := sim.maze.cols / 2
	for r in sim.maze.rows - 1:
		sim.build_tower(sim.maze.index(c, r + 1), "archer")
	var gap := sim.maze.index(c, 0)
	await _frames(3)
	await _tap_cell(gap)
	battle._on_build_chosen("cannon")
	await _frames(3)
	_expect(battle._cell_reason == "path" and not battle.view._preview_line.visible, "closing the path is refused (red)")
	await _shot("03_blocks_path")
	battle.build_selected("cannon")
	_expect(not sim.towers.has(gap), "and not built")
	battle.deselect()
	# Start over and let the bot's maze take a wave.
	await _open("greenvale_meadow_01")
	sim = battle.sim
	sim.gold = 100000
	for step in BalanceBot.maze_cells(sim).slice(0, 16):
		sim.build_tower(step, "archer" if step % 3 else "cannon")
	await _frames(4)
	battle.cam.zoom_by(1.1)
	await _wait(0.4)
	await _shot("04_maze_built")
	battle.speed = 2
	battle.start_wave()
	await _wait(5.0)
	_expect(not sim.enemies.is_empty(), "enemies walking the maze")
	await _shot("05_wave_in_maze")
	await _wait(10.0)
	sim.wave_index = sim.wave_count() - 5  # the harpy wave
	while sim.state == SimWorld.STATE_WAVE:
		await _wait(0.5)
	battle.start_wave()
	await _wait(6.0)
	_expect(sim.enemies.any(func(e): return e.flying), "harpies fly over the maze")
	await _shot("06_flyers")


func _meadow_two() -> void:
	await _open("greenvale_meadow_02")
	var sim := battle.sim
	_expect(sim.maze.spawns.size() == 2, "meadow 2 has two spawns")
	sim.gold = 100000
	for step in BalanceBot.maze_cells(sim).slice(0, 20):
		sim.build_tower(step, ["archer", "cannon", "archer"][step % 3])
	battle.cam.zoom_by(3.0)
	await _wait(0.6)
	await _shot("07_meadow2_far")
	battle.start_wave()
	await _wait(8.0)
	await _shot("08_meadow2_wave")


## Meadows 3 and 4: the empty field from afar, the "Again" build with the walk
## label, then the bot's maze with a wave crossing (the creek's fords, the wall's breaches).
func _meadow_new(level_id: String, shot: String) -> void:
	await _open(level_id)
	var sim := battle.sim
	battle.cam.zoom_by(3.0)
	await _wait(0.8)
	await _shot(shot + "_empty")
	sim.gold = 100000
	var cells := BalanceBot.maze_cells(sim)
	for step in cells.slice(0, 18):
		sim.build_tower(step, ["archer", "cannon", "archer"][step % 3])
	battle.last_built = "archer"
	var next: int = cells[18] if cells.size() > 18 else _cell_beside_path(sim)
	await _tap_cell(next)
	_expect(battle.hud.repeat_btn != null, "%s: Again offered" % level_id)
	_expect(battle.view.walk_label_text != "", "%s: walk label %s" % [level_id, battle.view.walk_label_text])
	await _shot(shot + "_again")
	battle.deselect()
	battle.cam.zoom_by(3.0)
	battle.speed = 2
	battle.start_wave()
	await _wait(4.5)
	_expect(not sim.enemies.is_empty() or sim.stats.kills > 0, "%s: enemies walking" % level_id)
	await _shot(shot + "_wave")


func _cell_beside_path(sim: SimWorld) -> int:
	return battle.get_node("Tutorial")._suggested(sim)


## Tap through the real input path: project the cell centre to the screen.
func _tap_cell(cell: int) -> void:
	var p := battle.view.slot_world_pos(cell) + Vector3(0, 0.3, 0)
	battle.cam.jump_to(Vector2(p.x, p.z))
	await _wait(0.5)
	battle._on_tap(battle.cam.camera.unproject_position(p))
	await _frames(3)


func _expect(cond: bool, what: String) -> void:
	log_lines.append(("PASS  " if cond else "FAIL  ") + what)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot_name])
