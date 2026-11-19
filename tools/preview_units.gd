extends Node3D
## Dev tool: every enemy in a row facing the camera (+Z), under game lighting.
## tools/shot.sh res://tools/preview_units.tscn -- out=/tmp/units.png [side=1] [phase=0.25 walk=1 status=0 flash=0] [low=1]
## low=1: the low-detail meshes drawn at far zoom and in big crowds. ids=a,b,c: only these enemies.
## biome=greenvale|ashen|frostpeak: that biome's light, grade and ground (grass, ash, snow).
## cam=top: from about the game camera's angle, to judge how each reads on the ground.
## hy=1: the Hunyuan3D-2mini models where they exist (UnitModels.use_hunyuan), hy=0 forces TripoSR.

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var wb := WorldBuilder.new()
	var biome: String = args.get("biome", "greenvale")
	wb.biome = WorldBuilder.lit(WorldBuilder.BIOMES[biome], "day")
	add_child(wb._environment())
	add_child(wb._sun())
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 30)
	ground.mesh = pm
	var tex: String = wb.biome.get("textures", {}).get("grass", "grass")
	ground.material_override = MeshKit.pbr(tex, 0.15, Color(0.75, 0.85, 0.55) if tex == "grass" else Color(1, 1, 1))
	add_child(ground)
	if args.has("hy"):
		UnitModels.set_hunyuan(args.hy == "1")
	if args.has("beast_yaw"):
		UnitModels.yaw_override["cursed_beast"] = float(args.beast_yaw)
	var ids := ["goblin_runner", "goblin_archer", "orc_guard", "dark_shaman", "harpy", "siege_brute", "stone_troll", "cursed_beast", "warlord", "ancient_dragon"]
	if args.has("ids"):
		ids = Array(String(args.ids).split(","))
	for i in ids.size():
		var pos := Vector3((i - (ids.size() - 1) * 0.5) * float(args.get("gap", "3.4")), 0, 0)
		var yaw := PI * 0.5 if args.get("side", "0") == "1" else 0.0
		if args.has("phase"):
			# Animated material, frozen at one gait phase: phase=0.25 walk=1 status=0..3 flash=0..1
			var batch := UnitBatch.new(ids[i])
			add_child(batch)
			batch.set_low_detail(args.get("low", "0") == "1")
			var custom := Color(float(args.phase), float(args.get("walk", "1")), float(args.get("status", "0")), float(args.get("flash", "0")))
			batch.put(0, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * BattleView.UNIT_SCALE), pos), custom)
			batch.flush()
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = UnitModels.low_mesh(ids[i]) if args.get("low", "0") == "1" else UnitModels.mesh(ids[i])
		mi.scale = Vector3.ONE * BattleView.UNIT_SCALE
		mi.position = pos
		mi.rotation.y = yaw
		add_child(mi)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0, 9, 26)
	add_child(cam)
	cam.look_at(Vector3(0, 2.2, 0))
	if args.get("cam", "") == "top":
		cam.position = Vector3(0, 30, 20)
		cam.look_at(Vector3(0, 1.0, 0))
	if args.has("focus_x"):
		cam.position = Vector3(float(args.focus_x), 4, 9)
		cam.look_at(Vector3(float(args.focus_x), 1.2, 0))
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/units.png"))
	get_tree().quit()
