extends Node
## Dev tool: frame time, draw calls and triangles in a real battle, per quality preset
## and camera zoom. Vsync is switched off so the numbers are what the GPU can do.
##   godot --path . --resolution 1920x1080 res://tools/perf.tscn -- level=greenvale_01 qualities=low,medium,high [crowd=60]
## Prints one line per (quality, view) and a FAIL line when the phone budget
## from docs/TECH.md (700k triangles, 150 draw calls) is exceeded.

const VIEWS := {"far": 1.0, "default": 0.55, "near": 0.0}  # zoom fraction: 1 = widest
const FRAMES := 240
const MAX_TRIS := 700000
const MAX_DRAWS := 150

var report := PackedStringArray()


func _ready() -> void:
	var args := {"level": "greenvale_01", "qualities": "low,medium,high"}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var keep_q: String = Game.save.data.settings.get("quality", "")
	report.append("%s  %dx%d  %s" % [args.level, get_viewport().size.x, get_viewport().size.y, RenderingServer.get_video_adapter_name()])
	for q in args.qualities.split(","):
		await _measure(args.level, q, args.get("towers", "1") == "1", args.get("shadows", "1") == "1", args.get("enemies", "1") == "1", int(args.get("crowd", "0")))
	Game.save.data.settings.quality = keep_q
	print("\n".join(report))
	get_tree().quit()


func _measure(level_id: String, q: String, towers: bool, shadows: bool, enemies: bool, crowd: int) -> void:
	Game.set_quality(q)
	var battle := Battle.new(level_id)
	add_child(battle)
	battle.get_node("EnemyIntro").queue_free()
	battle.hud.visible = true
	await _frames(5)
	if not shadows:
		for sun in battle.find_children("*", "DirectionalLight3D", true, false):
			sun.shadow_enabled = false
	# A wave on the road first, then towers on every slot: the heaviest scene.
	if enemies:
		battle.start_wave()
	battle.speed = 8
	var guard := 0
	while enemies and battle.sim.enemies.size() < 8 and guard < 2000:
		guard += 1
		await get_tree().process_frame
	# crowd=N: N more enemies of every type spread along the ground routes (stress test).
	var ground_routes := []
	for id in battle.sim.routes:
		if not battle.sim.routes[id].is_air:
			ground_routes.append(id)
	for i in crowd:
		var type_id: String = battle.sim.enemy_defs.keys()[i % battle.sim.enemy_defs.size()]
		var route: SimRoute = battle.sim.routes[ground_routes[i % ground_routes.size()]]
		battle.sim.spawn_enemy(type_id, ground_routes[i % ground_routes.size()], route.length * (0.1 + 0.8 * float(i) / maxf(crowd, 1)))
	var kinds := ["archer", "cannon", "ballista", "frost", "arcane", "venom"]
	battle.sim.gold = 100000
	var i := 0
	for slot in (battle.sim.level.build_slots.size() if towers else 0):
		battle.select_slot(slot)
		battle.build_selected(kinds[i % kinds.size()])
		i += 1
	battle.deselect()
	battle.speed = 1
	await _frames(30)
	if towers:
		report.append("%-6s tower body merge %.1f ms (%d towers)" % [q, battle.view.last_merge_ms, battle.sim.towers.size()])
	for view in VIEWS:
		var cam := battle.cam
		cam._target_distance = lerpf(cam.min_distance, cam.max_distance, VIEWS[view])
		cam.distance = cam._target_distance
		cam.jump_to(Vector2(0, 0))
		await _frames(20)
		var cpu := 0.0
		var gpu := 0.0
		var worst := 0.0
		var draws := 0.0
		var tris := 0.0
		var t0 := Time.get_ticks_usec()
		var last := t0
		for f in FRAMES:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, (now - last) / 1000.0)
			last = now
			var rid := get_viewport().get_viewport_rid()
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			draws = maxf(draws, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			tris = maxf(tris, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var frame_ms := (Time.get_ticks_usec() - t0) / 1000.0 / FRAMES
		report.append("%-6s %-7s frame %5.2f ms (worst %5.2f)  render cpu %5.2f gpu %5.2f ms  draws %4d  tris %7d  enemies %d" % [
			q, view, frame_ms, worst, cpu / FRAMES, gpu / FRAMES, draws, tris, battle.sim.enemies.size()])
		if tris > MAX_TRIS or draws > MAX_DRAWS:
			report.append("FAIL  %s %s over the phone budget (%d tris, %d draws)" % [q, view, tris, draws])
	battle.queue_free()
	await _frames(3)


func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame
