extends SceneTree
## Balance report for open-field (maze) levels: the bot's maze plan with every
## mix, with and without abilities, no defence, and how long the walk gets.
##   godot --headless --path . -s tools/maze_report.gd [-- greenvale_meadow_01,...]

func _init() -> void:
	var db := DataLoader.load_all()
	var errs := DataLoader.validate(db)
	for e in errs:
		print("DATA  ", e)
	var ids := []
	for a in OS.get_cmdline_user_args():
		ids.append_array(a.split(","))
	if ids.is_empty():
		for id in db.levels:
			if db.levels[id].get("mode", "") == "open_field":
				ids.append(id)
	for id in ids:
		var sim := DataLoader.new_sim(db, id)
		var t0 := Time.get_ticks_msec()
		var cells := BalanceBot.maze_cells(sim)
		var ff := FlowField.new(sim.level.field)
		var open_len := ff.total_path()
		for c in cells:
			ff.set_tower(c, true)
		print("%s: %dx%d cells, walk %.0f m open -> %.0f m with the bot's %d towers (plan %d ms)" % [id, ff.cols, ff.rows, open_len, ff.total_path(), cells.size(), Time.get_ticks_msec() - t0])
		for mix in [["auto", BalanceBot.AUTO_MIX], ["armor", BalanceBot.MIX_ARMOR], ["swarm", BalanceBot.MIX_SWARM]]:
			for ab in [true, false]:
				var s := DataLoader.new_sim(db, id)
				var r := BalanceBot.play(s, BalanceBot.auto_plan(s, 11.0, mix[1]), ab)
				print("  %-6s abilities=%-5s %s lives %2d stars %d wave %d/%d towers %d" % [mix[0], ab, r.state, r.lives, r.stars, r.wave, s.wave_count(), s.towers.size()])
		var best := -1.0
		for mix in [BalanceBot.AUTO_MIX, BalanceBot.MIX_ARMOR, BalanceBot.MIX_SWARM]:
			best = maxf(best, BalanceBot.score(db, id, func(s): return BalanceBot.auto_plan(s, 11.0, mix)))
		for tid in sim.level.towers:
			var mono := BalanceBot.score(db, id, func(s): return BalanceBot.mono_plan(s, tid))
			print("  only %-7s scores %.2f (best mix %.2f)%s" % [tid, mono, best, "" if mono < best else "  <-- not below the mix"])
		var s0 := DataLoader.new_sim(db, id)
		var r0 := BalanceBot.play(s0, [], false)
		print("  no defence: %s at wave %d" % [r0.state, r0.wave])
	quit()
