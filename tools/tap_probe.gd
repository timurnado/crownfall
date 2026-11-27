extends Node
## Dev tool: what one tap costs in GDScript. Builds the bot's plan on a level
## (no waves) through Battle as the player's taps do, then upgrades every tower
## twice, each step on its own frame, and prints mean / median / max per step.
## `select ...` includes opening the panel; `build` and `upgrade` include the
## sim, the flow field and the tower model (the new panel opens a frame later).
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
	for step in BalanceBot.auto_plan(sim):
		if step[1] not in sim.level.towers:
			continue
		await _time("select empty cell", func(): battle.select_slot(step[0]))
		await _time("build", func(): battle.build_selected(step[1]))
		await _time("deselect", func(): battle.deselect())
	for round in 2:
		for slot in sim.towers.keys():
			var tw: SimTower = sim.towers[slot]
			var br := BalanceBot.branch_for(tw, {})
			if not sim.can_upgrade(slot, br):
				continue
			var label := "upgrade to tier %d" % (tw.level + 2)
			await _time("select tower", func(): battle.select_slot(slot))
			await _time(label, func(): battle.upgrade_selected(br))
			await _time("deselect", func(): battle.deselect())
	print("%s %s: %d towers" % [args.level, args.quality, sim.towers.size()])
	for k in rows:
		var s: PackedFloat32Array = rows[k].duplicate()
		s.sort()
		var mean := 0.0
		for x in s:
			mean += x
		print("  %-18s n=%3d  mean %5.1f ms  median %5.1f  max %5.1f" % [k, s.size(), mean / s.size(), s[s.size() / 2], s[s.size() - 1]])
	for f in [path, path + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	get_tree().quit()


func _time(what: String, f: Callable) -> void:
	await get_tree().process_frame
	var u := Time.get_ticks_usec()
	f.call()
	if not rows.has(what):
		rows[what] = PackedFloat32Array()
	rows[what].append((Time.get_ticks_usec() - u) / 1000.0)
