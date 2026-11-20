extends Node
## Screenshot of one menu page:  tools/shot.sh res://tools/menu_shot.tscn -- page=levels out=/tmp/m.png
## (add ui_scale=1.7 safe=64,0,64,20 with --resolution 1280x591 for an iPhone look)

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	# A save with some progress so tiles show stars, open and locked states.
	Game.save = SaveGame.new("user://menu_shot_save.json")
	for id in ["greenvale_meadow_01", "greenvale_meadow_02", "greenvale_meadow_03"]:
		Game.save.data.levels[id] = {"stars": 3 if id.ends_with("1") else 2, "wins": 1}
	var menu := MenuScreen.new(args.get("page", "levels"))
	if args.has("tab"):
		menu._codex_tab = args.tab
	if args.has("locale"):
		Game.set_locale(args.locale)
	add_child(menu)
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/menu.png"))
	get_tree().quit()
