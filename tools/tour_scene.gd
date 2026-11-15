extends Node
## Screenshot of one level in the middle of a bot game, for visual checks of
## every level (run once per level, in its own process, to keep memory low):
##   godot --path . --resolution 1280x720 res://tools/tour_scene.tscn -- level=frostpeak_03 out=/tmp/tour [at=0.6] [zoom=0.0]
## The bot (BalanceBot's mixed plan, abilities on) plays headless up to `at` of
## the waves and a little into that wave; the view is then rebuilt from the sim
## (towers, enemies, maze paths) and runs a few real seconds before the shot.
## zoom: 0 = the level's default view, 1 = widest. Uses its own save file.

var args := {"level": "greenvale_01", "out": "/tmp/tour", "at": "0.6", "zoom": "0.0"}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	DirAccess.make_dir_recursive_absolute(args.out)
	var path := "user://tour_scene_save.json"
	Game.save = SaveGame.new(path)
	for k in ["slot", "build", "start", "upgrade", "air", "ability", "boss", "field"]:
		Game.save.data.seen_hints[k] = true
	for id in Game.db.enemies:
		Game.save.data.seen_enemies[id] = true
	var level_id: String = args.level
	var battle := Battle.new(level_id)
	add_child(battle)
	await _frames(4)
	var sim := battle.sim
	var target := clampi(int(round(float(args.at) * sim.wave_count())) - 1, 0, sim.wave_count() - 1)
	var wave_start := [-1.0]
	var stop := func() -> bool:
		if sim.wave_index == target and sim.state == SimWorld.STATE_WAVE:
			if wave_start[0] < 0.0:
				wave_start[0] = sim.time
			return sim.time - wave_start[0] >= 14.0
		return false
	BalanceBot.play(sim, BalanceBot.auto_plan(sim), true, 1800.0, {}, stop)
	# Rebuild the view from the sim state.
	var view := battle.view
	for slot in sim.towers:
		view._rebuild_tower(slot)
	for e in sim.enemies:
		view._spawn_enemy(e)
		var n: Dictionary = view._enemies.get(e.uid, {})
		if not n.is_empty():
			n.pos = view.enemy_world_pos(e)
			n.dive = 0.0
	if sim.maze:
		view.refresh_paths()
	battle.hud.set_wave_preview(sim)
	var rig := battle.cam
	var z := float(args.zoom)
	if z > 0.0:
		rig.distance = lerpf(rig.distance, rig.max_distance, z)
		rig._target_distance = rig.distance
	await _wait(2.0)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args.out, level_id])
	print("%s: wave %d/%d, %d towers, %d enemies, lives %d, draws %d, tris %d" % [level_id, sim.wave_index + 1, sim.wave_count(),
		sim.towers.size(), sim.enemies.size(), sim.lives,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	for f in [path, path + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
