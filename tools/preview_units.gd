extends Node3D
## Dev tool: every enemy in a row facing the camera (+Z), under game lighting.
## tools/shot.sh res://tools/preview_units.tscn -- out=/tmp/units.png [side=1]

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var wb := WorldBuilder.new()
	wb.biome = WorldBuilder.BIOMES.greenvale
	add_child(wb._environment())
	add_child(wb._sun())
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 30)
	ground.mesh = pm
	ground.material_override = MeshKit.pbr("grass", 0.15, Color(0.75, 0.85, 0.55))
	add_child(ground)
	if args.has("beast_yaw"):
		UnitModels.yaw_override["cursed_beast"] = float(args.beast_yaw)
	var ids := ["goblin_runner", "goblin_archer", "orc_guard", "dark_shaman", "harpy", "siege_brute", "stone_troll", "cursed_beast", "warlord"]
	for i in ids.size():
		var mi := MeshInstance3D.new()
		mi.mesh = UnitModels.mesh(ids[i])
		mi.scale = Vector3.ONE * BattleView.UNIT_SCALE
		mi.position = Vector3((i - 4) * 3.4, 0, 0)
		if args.get("side", "0") == "1":
			mi.rotation.y = PI * 0.5
		add_child(mi)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0, 9, 26)
	add_child(cam)
	cam.look_at(Vector3(0, 2.2, 0))
	if args.has("focus_x"):
		cam.position = Vector3(float(args.focus_x), 4, 9)
		cam.look_at(Vector3(float(args.focus_x), 1.2, 0))
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/units.png"))
	get_tree().quit()
