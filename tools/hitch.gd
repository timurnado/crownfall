extends Node
## Dev tool: stutter hunt. Plays a whole level in real time with the bot (the
## level's auto plan, upgrades, abilities) and times every frame, so one-off
## hitches show up that an average hides.
##   godot --path . --resolution 1280x720 res://tools/hitch.tscn -- level=greenvale_01 [speed=3] [quality=medium] [warm=1] [csv=/tmp/f.csv]
## Prints frame count, mean, 99th percentile and worst frame time, every frame
## over 33 ms with what happened in it (pipeline compilations from the
## renderer, enemy types seen for the first time, towers built, wave), and the
## load time of the battle. over=25: list frames over 25 ms instead of 33
## (the summary counts them too). compiles=1: list every frame with a pipeline compile. Vsync stays on as on a phone; max fps 60.

const HITCH_MS := 33.0
const COMPILE_MONITORS := [
	Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
	Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW,
	Performance.PIPELINE_COMPILATIONS_SPECIALIZATION,
]

var args := {"level": "greenvale_01", "speed": "3", "quality": "medium", "max_seconds": "900"}
var battle: Battle
var frames := PackedFloat32Array()
var hitches := []
var _last_us := 0
var _last_compiles := 0
var _seen_types := {}
var _towers := 0
var _running := false
var _t0 := 0.0
var _bot_ms := []  # [time, ms] of the bot's own taps (build, upgrade) over 8 ms
var _cast := []  # abilities the bot cast since the last frame
var _last_enemies := 0
var _last_lives := -1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	Engine.max_fps = 60
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var path := "user://hitch_save.json"
	Game.save = SaveGame.new(path)
	for k in ["slot", "build", "start", "upgrade", "air", "ability", "boss", "field"]:
		Game.save.data.seen_hints[k] = true
	for id in Game.db.enemies:
		Game.save.data.seen_enemies[id] = true
	Game.set_quality(args.quality)
	Battle.prewarm_enabled = args.get("warm", "1") == "1"
	var c0 := _compiles()
	var t_load := Time.get_ticks_usec()
	battle = Battle.new(args.level)
	battle.record_achievements = false
	add_child(battle)
	await RenderingServer.frame_post_draw
	var load_ms := (Time.get_ticks_usec() - t_load) / 1000.0
	var load_compiles := _compiles() - c0
	await _frames(3)
	battle.speed = int(args.speed)
	battle.max_steps_per_frame = 8 * battle.speed
	var plan := BalanceBot.auto_plan(battle.sim)
	var next := 0
	_last_us = Time.get_ticks_usec()
	_last_compiles = _compiles()
	_running = true
	_t0 = Time.get_ticks_msec() / 1000.0
	var sim := battle.sim
	while not battle._ended and Time.get_ticks_msec() / 1000.0 - _t0 < float(args.max_seconds):
		var act_us := Time.get_ticks_usec()
		var parts := {"select": 0.0, "build": 0.0, "deselect": 0.0, "n": 0, "max": 0.0, "what": ""}
		while next < plan.size() and sim.gold >= sim.build_cost(plan[next][1]):
			if plan[next][1] in sim.level.towers:
				var u := Time.get_ticks_usec()
				battle.select_slot(plan[next][0])
				parts.select += (Time.get_ticks_usec() - u) / 1000.0
				u = Time.get_ticks_usec()
				battle.build_selected(plan[next][1])
				parts.build += (Time.get_ticks_usec() - u) / 1000.0
				parts.n += 1
			next += 1
		if next >= plan.size():
			for slot in sim.towers:
				var tw: SimTower = sim.towers[slot]
				var br := BalanceBot.branch_for(tw, {})
				if sim.can_upgrade(slot, br):
					var u := Time.get_ticks_usec()
					battle.select_slot(slot)
					parts.select += (Time.get_ticks_usec() - u) / 1000.0
					u = Time.get_ticks_usec()
					battle.upgrade_selected(br)
					parts.build += (Time.get_ticks_usec() - u) / 1000.0
					parts.n += 1
					parts.what = "upgrade %s to tier %d%s" % [tw.type_id, tw.level + 1, " " + tw.branch if tw.branch != "" else ""]
					break
		var du := Time.get_ticks_usec()
		battle.deselect()
		parts.deselect = (Time.get_ticks_usec() - du) / 1000.0
		var act_ms := (Time.get_ticks_usec() - act_us) / 1000.0
		if act_ms > 8.0:
			_bot_ms.append([Time.get_ticks_msec() / 1000.0 - _t0, act_ms, parts.n, parts.select, parts.build, parts.deselect, parts.what])
		if sim.state == SimWorld.STATE_BUILD:
			battle.start_wave()
		var lead: SimEnemy = null
		for e in sim.enemies:
			if lead == null or e.progress() > lead.progress():
				lead = e
		if lead and lead.progress() > 0.45:
			for id in ["meteor", "frost_nova"]:
				if sim.cast_ability(id, lead.pos):
					_cast.append(id)
		if lead and lead.progress() > 0.85:
			if sim.cast_ability("barrier", lead.pos):
				_cast.append("barrier")
		await get_tree().process_frame
	_running = false
	_report(load_ms, load_compiles)
	for f in [path, path + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	get_tree().quit()


func _process(_delta: float) -> void:
	if not _running:
		return
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0
	_last_us = now
	frames.append(ms)
	var c := _compiles()
	var new_compiles := c - _last_compiles
	_last_compiles = c
	var new_types := []
	for e in battle.sim.enemies:
		if not _seen_types.has(e.type_id):
			_seen_types[e.type_id] = true
			new_types.append(e.type_id)
	var built := battle.sim.towers.size() - _towers
	_towers = battle.sim.towers.size()
	var gone := maxi(0, _last_enemies - battle.sim.enemies.size())
	_last_enemies = battle.sim.enemies.size()
	var cast := _cast
	_cast = []
	var lost := maxi(0, _last_lives - battle.sim.lives) if _last_lives >= 0 else 0
	_last_lives = battle.sim.lives
	if ms > float(args.get("over", HITCH_MS)) or (new_compiles > 0 and args.get("compiles", "0") == "1"):
		hitches.append({"t": Time.get_ticks_msec() / 1000.0 - _t0, "ms": ms, "compiles": new_compiles, "wave": battle.sim.wave_index + 1,
			"enemies": battle.sim.enemies.size(), "new": new_types, "built": built, "gone": gone, "cast": cast, "lost": lost,
			"process": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			"cpu": RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu(),
			"gpu": RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())})


func _compiles() -> int:
	var n := 0
	for m in COMPILE_MONITORS:
		n += int(Performance.get_monitor(m))
	return n


func _report(load_ms: float, load_compiles: int) -> void:
	var sorted := frames.duplicate()
	sorted.sort()
	var n := sorted.size()
	var mean := 0.0
	for f in sorted:
		mean += f
	mean /= maxf(1.0, n)
	var p99 := sorted[int(n * 0.99)] if n > 0 else 0.0
	var worst := sorted[n - 1] if n > 0 else 0.0
	var over50 := 0
	for h in hitches:
		if h.ms > 50.0:
			over50 += 1
	print("%s  %s  %s  speed %s: %d frames, mean %.1f ms, p99 %.1f ms, worst %.1f ms, %d over 33 ms, %d over 50 ms; load %.0f ms (%d pipeline compiles); state %s wave %d" % [
		args.level, RenderingServer.get_video_adapter_name(), args.quality, args.speed, n, mean, p99, worst, hitches.size(), over50,
		load_ms, load_compiles, battle.sim.state, battle.sim.wave_index + 1])
	for h in hitches:
		print("  hitch t=%6.1fs %6.1f ms  compiles %3d  wave %2d  enemies %3d (-%d)  new %s  built %d  cast %s  lives -%d  (last frame: process %.1f ms, render cpu %.1f, gpu %.1f)" % [
			h.t, h.ms, h.compiles, h.wave, h.enemies, h.gone, h.new, h.built, h.cast, h.lost, h.process, h.cpu, h.gpu])
	for b in _bot_ms:
		print("  bot actions t=%6.1fs took %.1f ms over %d taps (select + menu %.1f, build/upgrade + panel %.1f, deselect %.1f) %s" % b)
	if args.has("csv"):
		var f := FileAccess.open(args.csv, FileAccess.WRITE)
		for ms in frames:
			f.store_line("%.2f" % ms)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
