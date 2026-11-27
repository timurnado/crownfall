extends Node
## Dev tool: frame time, draw calls and triangles in a real battle, per quality preset
## and camera zoom. Vsync is switched off so the numbers are what the GPU can do.
##   godot --path . --resolution 1920x1080 res://tools/perf.tscn -- level=greenvale_01 qualities=low,medium,high [crowd=60]
## Prints one line per (quality, view) and a FAIL line when the phone budget
## from docs/TECH.md (700k triangles, 120 draw calls at every zoom) is exceeded.
## Options: towers=0 enemies=0 shadows=0 crowd=N views=far,default hide=Prefix,... list=1 shots=<dir>
## tiers=1: towers stand at tier 1, 2 and 3 in turn (to judge the tier bands)

const VIEWS := {"far": 1.0, "default": 0.55, "near": 0.0}  # zoom fraction: 1 = widest
const FRAMES := 240
const MAX_TRIS := 700000
const MAX_DRAWS := 120

var report := PackedStringArray()
var defaults := {"level": "greenvale_01", "qualities": "low,medium,high"}  # tools/crowd.gd overrides
var _args := {}
var _list := false  # list=1: print every visible geometry node at the widest zoom


func _ready() -> void:
	var args := defaults.duplicate()
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	_list = args.get("list", "0") == "1"
	_args = args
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
	battle.record_achievements = false  # debug gold and every tower would unlock them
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
	var kinds: Array = battle.sim.level.towers  # only what the level unlocks, so every slot is filled
	battle.sim.gold = 100000
	var i := 0
	# Open field: every cell is a slot, so build the bot's maze (a full, legal one).
	var slots: Array = BalanceBot.maze_cells(battle.sim) if battle.sim.maze else range(battle.sim.level.get("build_slots", []).size())
	for slot in (slots if towers else []):
		battle.select_slot(slot)
		battle.build_selected(kinds[i % kinds.size()])
		i += 1
	if _args.get("tiers", "0") == "1":
		var k := 0
		for slot in battle.sim.towers.keys():
			for n in k % 3:
				var br := BalanceBot.branch_for(battle.sim.towers[slot], {})
				battle.sim.upgrade_tower(slot, br)
			k += 1
	battle.deselect()
	battle.speed = 1
	# Wait in real time, not frames: with vsync off a frame is ~1 ms, and build
	# puffs and the tower-body bake must be over before measuring.
	await get_tree().create_timer(1.5).timeout
	if towers:
		report.append("%-6s tower body merge %.1f ms (%d towers)" % [q, battle.view.last_merge_ms, battle.sim.towers.size()])
	# hide=Trees,Ambient: hide nodes whose name starts with one of these (cost experiments)
	for prefix in String(_args.get("hide", "")).split(",", false):
		for n in battle.find_children(prefix + "*", "Node3D", true, false):
			n.visible = false
	for view in String(_args.get("views", "far,default,near")).split(","):
		var cam := battle.cam
		cam._target_distance = lerpf(cam.min_distance, cam.max_distance, VIEWS[view])
		cam.distance = cam._target_distance
		cam.jump_to(Vector2(0, 0))
		await get_tree().create_timer(0.4).timeout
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
		var drawn := 0
		for b in battle.view._batches.values():
			drawn += b.count()
		report.append("%-6s %-7s frame %5.2f ms (worst %5.2f)  render cpu %5.2f gpu %5.2f ms  draws %4d  tris %7d  enemies %d (%d drawn)" % [
			q, view, frame_ms, worst, cpu / FRAMES, gpu / FRAMES, draws, tris, battle.sim.enemies.size(), drawn])
		if _args.has("shots"):  # shots=<dir>: one PNG per quality and view, to judge by eye
			DirAccess.make_dir_recursive_absolute(_args.shots)
			get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [_args.shots, level_id, q, view])
		if view == "far" and _list:
			_list_geometry(battle)
		if tris > MAX_TRIS or draws > MAX_DRAWS:
			report.append("FAIL  %s %s over the phone budget (%d tris, %d draws)" % [q, view, tris, draws])
	battle.queue_free()
	await _frames(3)


func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame


## Every visible mesh / multimesh / particle node with its surface count and
## whether it casts shadows (each surface is a draw call, again per shadow split).
func _list_geometry(root: Node) -> void:
	var rows := []
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var surf := 0
		var kind := g.get_class()
		if g is MeshInstance3D and g.mesh:
			surf = g.mesh.get_surface_count()
		elif g is MultiMeshInstance3D and g.multimesh and g.multimesh.mesh:
			surf = g.multimesh.mesh.get_surface_count()
			kind += " x%d" % g.multimesh.visible_instance_count if g.multimesh.visible_instance_count >= 0 else " x%d" % g.multimesh.instance_count
		elif g is CPUParticles3D:
			surf = 1
		rows.append("%-60s %-28s surf %2d  shadow %s" % [str(root.get_path_to(g)).right(60), kind, surf, "yes" if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else "no"])
	rows.sort()
	for r in rows:
		print("  ", r)

