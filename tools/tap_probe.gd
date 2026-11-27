extends Node
## Dev tool: what one tap costs in GDScript. Builds the bot's plan on a level
## (no waves), then times select / build / upgrade / deselect through Battle
## as the player's taps run them, each step on its own frame.
##   godot --path . --resolution 1280x720 res://tools/tap_probe.tscn -- level=greenvale_meadow_03 [quality=medium]

var args := {"level": "greenvale_meadow_03", "quality": "medium"}
var battle: Battle
var rows := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var path := "user://tap_probe_save.json"
	Game.save = SaveGame.new(path)
	for k in ["slot", "build", "start", "upgrade", "air", "ability", "boss", "field"]:
		Game.save.data.seen_hints[k] = true
	Game.set_quality(args.quality)
	battle = Battle.new(args.level)
	battle.record_achievements = false
	add_child(battle)
	for i in 10:
		await get_tree().process_frame
	var sim := battle.sim
	sim.gold = 1000000
	var plan := BalanceBot.auto_plan(sim)
	for step in plan:
		if step[1] not in sim.level.towers:
			continue
		await get_tree().process_frame
		for st in [
				["  e.deselect", func(): battle.deselect()],
				["  e.again", func(): SimWorld.again_choice(battle.last_built, sim.level.towers)],
				["  e.view+sfx", func(): battle._slot = step[0]; battle.view.select_slot(step[0]); battle.sfx.play("ui_tap")],
				["  e.show_build_menu", func(): battle.hud.show_build_menu(sim, SimWorld.again_choice(battle.last_built, sim.level.towers))],
				["  e.show_range", func(): battle.view.show_range(battle.view.slot_world_pos(step[0]), 20.0)]]:
			var u := Time.get_ticks_usec()
			st[1].call()
			_add(st[0], (Time.get_ticks_usec() - u) / 1000.0)
		await _time("build", func(): battle.build_selected(step[1]))
		await _time("deselect", func(): battle.deselect())
	for round in 3:
		for slot in sim.towers.keys():
			var tw: SimTower = sim.towers[slot]
			var br := BalanceBot.branch_for(tw, {})
			if not sim.can_upgrade(slot, br):
				continue
			if args.get("settle", "0") == "1":
				for k in 40:
					await get_tree().process_frame
			await get_tree().process_frame
			var steps := [
				["  .deselect", func(): battle.deselect()],
				["  .view.select_slot", func(): battle._slot = slot; battle.view.select_slot(slot)],
				["  .sfx", func(): battle.sfx.play("ui_tap")],
				["  .show_range", func(): battle.view.show_range(battle.view.slot_world_pos(slot), float(sim.towers[slot].stats().range))],
				["  .hud.show_tower", func(): battle.hud.show_tower(sim, slot)],
				["  .noop", func(): pass],
			]
			for st in steps:
				var u := Time.get_ticks_usec()
				st[1].call()
				_add(st[0], (Time.get_ticks_usec() - u) / 1000.0)
			await _time("upgrade to tier %d" % (tw.level + 2), func(): battle.upgrade_selected(br))
			await _time("deselect", func(): battle.deselect())
	for slot in sim.towers.keys():
		var t: SimTower = sim.towers[slot]
		await _time("show_tower %s" % ("branch choice" if t.needs_branch() else "tier %d" % (t.level + 1)), func(): battle.hud.show_tower(sim, slot))
		await _time("show_build_menu", func(): battle.hud.show_build_menu(sim, t.type_id))
		await _time("_fit_panel", func(): battle.hud._fit_panel())
	var any_slot: int = sim.towers.keys()[0]
	for i in 20:
		await _time("hud.show_tower", func(): battle.hud.show_tower(sim, any_slot))
		await _time("hud.close_panel", func(): battle.hud.close_panel())
		await _time("hud.show_build_menu", func(): battle.hud.show_build_menu(sim, ""))
		await _time("view.select_slot", func(): battle.view.select_slot(any_slot))
		await _time("view.show_range", func(): battle.view.show_range(battle.view.slot_world_pos(any_slot), 20.0))
		await _time("sfx ui_tap", func(): battle.sfx.play("ui_tap"))
		await _time("battle.select tower (settled)", func(): battle.select_slot(any_slot))
		await _time("battle.deselect (settled)", func(): battle.deselect())
		await _time("view.hide_cell", func(): battle.view.hide_cell() if sim.maze else null)
	await _time("refresh_paths", func(): battle.view.refresh_paths())
	print("%s %s: %d towers" % [args.level, args.quality, sim.towers.size()])
	for k in rows:
		var v: PackedFloat32Array = rows[k]
		var s := v.duplicate()
		s.sort()
		var mean := 0.0
		for x in s:
			mean += x
		print("  %-18s n=%3d  mean %5.1f ms  median %5.1f  max %5.1f" % [k, s.size(), mean / s.size(), s[s.size() / 2], s[s.size() - 1]])
	for f in [path, path + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	get_tree().quit()


func _add(what: String, ms: float) -> void:
	if not rows.has(what):
		rows[what] = PackedFloat32Array()
	rows[what].append(ms)


func _time(what: String, f: Callable) -> void:
	await get_tree().process_frame
	var u := Time.get_ticks_usec()
	f.call()
	var ms := (Time.get_ticks_usec() - u) / 1000.0
	if not rows.has(what):
		rows[what] = PackedFloat32Array()
	rows[what].append(ms)
