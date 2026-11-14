extends Node
## Screenshots of the Cinder Colossus in Ashen 3 (intro card, climbing out of
## the lava, quenched, split + heat aura, death) and checks that each moment
## happens in the real battle scene. Uses its own save file, never the player's.
##   godot --path . res://tools/boss_scene.tscn -- out=/tmp/boss   (or tools/shot.sh on Linux)

var out := "/tmp/boss"
var battle: Battle
var log_lines := PackedStringArray()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	var path := "user://boss_scene_save.json"
	for f in [path, path + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	Game.save = SaveGame.new(path)
	for k in ["slot", "build", "start", "upgrade", "air", "ability", "boss"]:
		Game.save.data.seen_hints[k] = true
	for id in Game.db.enemies:
		if id != "cinder_colossus":
			Game.save.data.seen_enemies[id] = true
	battle = Battle.new("ashen_03")
	add_child(battle)
	await _frames(6)
	var sim := battle.sim
	# Skip to the build phase before the boss wave.
	sim.wave_index = sim.wave_count() - 2
	sim.gold = 3000
	await _frames(10)
	await _shot("01_intro_card")
	var boss_wave: Dictionary = sim.level.waves[-1]
	var g: Dictionary = boss_wave.groups.filter(func(x): return x.enemy == "cinder_colossus")[0]
	var r: SimRoute = sim.routes[g.route]
	battle.cam.jump_to(r.position_at(float(g.start)) + Vector2(0, -2))
	battle.cam.zoom_by(0.4)
	battle.start_wave()
	var boss: SimEnemy = null
	while boss == null:
		await get_tree().process_frame
		for e in sim.enemies:
			if e.type_id == "cinder_colossus":
				boss = e
	_expect(boss.emerge_time > 0.0, "boss spawns emerging")
	await _wait(0.5)
	await _shot("02_emerging")
	await _wait(1.2)
	await _shot("03_climbing_out")
	await _wait(1.5)
	_expect(boss.emerge_time <= 0.0 and boss.dist > float(g.start), "boss walks after climbing out")
	battle.cam.jump_to(boss.pos + Vector2(0, -2))
	sim.cast_ability("frost_nova", boss.pos)
	await _wait(0.5)
	await _shot("04_frozen")
	await _wait(0.8)  # the freeze (1 s for bosses) is over, the quench (4 s) is not
	_expect(boss.quenched() and boss.freeze_time <= 0.0, "frost nova quenches the crust")
	await _shot("04_quenched")
	await _wait(3.0)
	battle.cam.jump_to(boss.pos + Vector2(0, -2))
	sim.damage_enemy(boss, boss.max_health * 0.4, "magic")
	await _wait(0.15)
	_expect(sim.enemies.filter(func(e): return e.type_id == "cinder_spawn").size() == 2, "boss sheds two spawn")
	await _shot("05_split")
	await _wait(1.2)
	await _shot("06_heat_aura")
	sim.damage_enemy(boss, boss.max_health, "magic")
	await _wait(0.25)
	_expect(not boss.alive, "boss dead")
	await _shot("07_death")
	await _wait(1.0)
	await _shot("08_after_death")
	print("\n".join(log_lines))
	for f in [path, path + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	get_tree().quit()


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
