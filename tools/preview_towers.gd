extends Node3D
## Dev tool: renders all tower types and tiers on a strip of terrain under the
## game's lighting.  tools/shot.sh res://tools/preview_towers.tscn -- out=/tmp/t.png [raw=1] [cam=close|game]
## ids=archer,archer:marksman,... (a `:branch` suffix shows that tier-3 branch)

const IDS := ["archer", "ballista", "cannon", "frost", "arcane", "venom"]


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	TowerModels.use_glb = args.get("glb", "0") == "1"
	var wb := WorldBuilder.new()
	wb.biome = WorldBuilder.BIOMES.greenvale
	var we := wb._environment()
	if args.has("glow"):
		we.environment.glow_enabled = args.glow == "1"
	add_child(we)
	add_child(wb._sun())
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 40)
	ground.mesh = pm
	ground.material_override = MeshKit.pbr("grass", 0.15, Color(0.75, 0.85, 0.55))
	add_child(ground)
	var slot_mesh := MeshKit.Assembly.new().add(MeshKit.cyl(2.25, 2.4, 0.5, 16), MeshKit.at(Vector3(0, 0.05, 0)), MeshKit.pbr("wall", 0.5, Color(0.62, 0.61, 0.6))).bake()
	var ids: Array = Array(args.get("ids", ",".join(IDS)).split(","))
	for i in ids.size():
		var tiers := [0] if args.get("tiers", "1") == "1" else [0, 1, 2]
		for t in tiers.size():
			var x := (i - (ids.size() - 1) * 0.5) * 9.0
			var z := (t - (tiers.size() - 1) * 0.5) * 10.0
			var pad := MeshInstance3D.new()
			pad.mesh = slot_mesh
			pad.position = Vector3(x, 0, z)
			add_child(pad)
			var node: Node3D
			var spec: PackedStringArray = String(ids[i]).split(":")
			if args.get("raw", "0") == "1":
				node = load("res://assets/models/towers/%s.glb" % spec[0]).instantiate()
			elif spec.size() > 1:
				node = TowerModels.build(spec[0], 2, spec[1])
			else:
				node = TowerModels.build(spec[0], tiers[t])
			node.position = Vector3(x, 0.25, z)
			add_child(node)
	var cam := Camera3D.new()
	add_child(cam)
	if args.get("cam", "close") == "game":
		cam.fov = 30.0
		cam.position = Vector3(0, 95, 70)
	elif args.get("cam", "close") == "near":
		cam.fov = 32.0
		cam.position = Vector3(0, 11, 19)
	else:
		cam.fov = 32.0
		cam.position = Vector3(0, 30, 52)
	cam.look_at(Vector3(0, 3.5, 0))
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/towers.png"))
	get_tree().quit()
