extends SceneTree
## godot --headless --path . -s tools/balance_report.gd [-- level=greenvale_04]
## Prints how scripted strategies fare on every level, for tuning data files:
## three mixed plans (best-covering slots, different tower mixes) and "X only"
## (the same slots, one tower type) for each unlocked tower, each with and
## without abilities, plus no defence. The score (BalanceBot.score) sums lives
## left with and without abilities; the best mix must beat every single type.

func _init() -> void:
	var db := DataLoader.load_all()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("level="):
			only = a.substr(6)
	for level_id in db.levels:
		if not only.is_empty() and level_id != only:
			continue
		print("== %s  towers %s" % [level_id, db.levels[level_id].towers])
		var plans := {
			"mix": func(s): return BalanceBot.auto_plan(s),
			"mix armor": func(s): return BalanceBot.auto_plan(s, 11.0, BalanceBot.MIX_ARMOR),
			"mix swarm": func(s): return BalanceBot.auto_plan(s, 11.0, BalanceBot.MIX_SWARM),
		}
		for id in db.levels[level_id].towers:
			plans[id + " only"] = func(s): return BalanceBot.mono_plan(s, id)
		var none := BalanceBot.play(DataLoader.new_sim(db, level_id), [], false)
		print("  %-14s %s at wave %d" % ["none", none.state, none.wave])
		var best_mix := -1.0
		var best_mono := -1.0
		for name in plans:
			var line := "  %-14s" % name
			for abilities in [true, false]:
				var sim := DataLoader.new_sim(db, level_id)
				var r := BalanceBot.play(sim, plans[name].call(sim), abilities)
				line += "  %s %-8s w%2d lives %2d" % ["abil" if abilities else "none", r.state, r.wave, r.lives]
			var sc := BalanceBot.score(db, level_id, plans[name])
			line += "  score %5.2f" % sc
			print(line)
			if name.begins_with("mix"):
				best_mix = maxf(best_mix, sc)
			else:
				best_mono = maxf(best_mono, sc)
		# tier-3 branches: the default mix with each branch, and "X only" with each branch
		for id in ["archer", "cannon"]:
			if id not in db.levels[level_id].towers:
				continue
			for bid in db.towers[id].branches:
				var pref := {id: bid}
				var line := "  %-14s" % ("mix " + bid)
				for abilities in [true, false]:
					var sim := DataLoader.new_sim(db, level_id)
					var r := BalanceBot.play(sim, BalanceBot.auto_plan(sim), abilities, 1800.0, pref)
					var n := sim.towers.values().filter(func(tw): return tw.branch == bid).size()
					line += "  %s %-8s w%2d lives %2d (%d %s)" % ["abil" if abilities else "none", r.state, r.wave, r.lives, n, bid]
				print(line + "  score %5.2f" % BalanceBot.score(db, level_id, func(s): return BalanceBot.auto_plan(s), pref))
				var mono := BalanceBot.score(db, level_id, func(s): return BalanceBot.mono_plan(s, id), pref)
				print("  %-14s score %5.2f" % [id + " only " + bid, mono])
				best_mono = maxf(best_mono, mono)
		print("  best mix %.2f vs best single type %.2f  %s" % [best_mix, best_mono, "OK" if best_mix > best_mono else "SINGLE TYPE TOO STRONG"])
	quit()
