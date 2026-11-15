extends Node3D
## Dev tool: renders a level's world from the game camera and saves PNGs.
## xvfb-run godot --path . res://tools/preview_world.tscn -- out=/tmp/x.png dist=120 pitch=60 focus=-4,-2
## time=day|morning|evening and clouds=0..0.4 override the level's world.time / world.clouds.

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var db := DataLoader.load_all()
	var level: Dictionary = db.levels[args.get("level", "greenvale_01")].duplicate(true)
	if args.has("time"):
		level.world.time = args.time
	if args.has("clouds"):
		level.world.clouds = float(args.clouds)
	var t_build := Time.get_ticks_msec()
	var field := TerrainField.new(level)
	WorldBuilder.quality = args.get("quality", "high")
	var wb := WorldBuilder.new()
	add_child(wb.build(level, field))
	print("world built in %d ms (flow map %.0f ms)" % [Time.get_ticks_msec() - t_build, wb.flow_map_ms])
	var cam := StrategyCamera.new()
	add_child(cam)
	cam.configure(level.world.camera)
	if args.has("dist"):
		cam.distance = float(args.dist)
		cam._target_distance = cam.distance
	if args.has("pitch"):
		cam.pitch_deg = float(args.pitch)
	if args.has("yaw"):
		cam.yaw_deg = float(args.yaw)
	if args.has("fov"):
		cam.fov_deg = float(args.fov)
	if args.has("focus"):
		var f: PackedStringArray = args.focus.split(",")
		cam.jump_to(Vector2(float(f[0]), float(f[1])))
	if args.has("shadow"):
		find_child("Sun", true, false).shadow_enabled = args.shadow == "1"
	var we: WorldEnvironment = find_child("*", true, false) if false else null
	for n in find_children("*", "WorldEnvironment", true, false):
		we = n
	if args.has("tonemap"):
		we.environment.tonemap_mode = int(args.tonemap)
	if args.has("glow"):
		we.environment.glow_enabled = args.glow == "1"
	var sun: DirectionalLight3D = find_child("Sun", true, false)
	if args.has("bias"):
		sun.shadow_bias = float(args.bias)
	if args.has("nbias"):
		sun.shadow_normal_bias = float(args.nbias)
	if args.has("maxd"):
		sun.directional_shadow_max_distance = float(args.maxd)
	if args.has("splits"):
		sun.directional_shadow_mode = int(args.splits)
	if args.has("pancake"):
		sun.directional_shadow_pancake_size = float(args.pancake)
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/preview.png"))
	print("tris: ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " draws: ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()
