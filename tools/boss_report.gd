extends SceneTree
## Boss level numbers for tuning:  godot --headless --path . -s tools/boss_report.gd -- [level_id] [hp,hp,...]
## Plays the level with several plans, with and without abilities, and prints the
## lives lost to the boss wave and how far along its route the boss got. With a list
## of HP values it replays everything once per value (the boss is the level's last-wave boss).

func _init() -> void:
	var db := DataLoader.load_all()
	var args := OS.get_cmdline_user_args()
	var level_id: String = args[0] if args.size() > 0 else "ashen_03"
	var boss := ""
	for g in db.levels[level_id].waves[-1].groups:
		if db.enemies[g.enemy].get("boss", false):
			boss = g.enemy
	var hps: Array = [db.enemies[boss].health]
	if args.size() > 1:
		hps = Array(args[1].split(",")).map(func(x): return float(x))
	var plans := {
		"auto": func(s): return BalanceBot.auto_plan(s),
		"armor": func(s): return BalanceBot.auto_plan(s, 11.0, BalanceBot.MIX_ARMOR),
		"swarm": func(s): return BalanceBot.auto_plan(s, 11.0, BalanceBot.MIX_SWARM),
		"no_frost": func(s): return BalanceBot.auto_plan(s).filter(func(p): return p[1] != "frost"),
	}
	for hp in hps:
		db.enemies[boss].health = hp
		print("--- %s, %s health %d" % [level_id, boss, hp])
		var plain := db.duplicate(true)
		plain.enemies[boss].erase("quench")
		for name in plans.keys() + ["auto, no quench rule"]:
			for ab in [true, false]:
				var sim := DataLoader.new_sim(plain if name.ends_with("rule") else db, level_id)
				var r := BalanceBot.play(sim, plans.get(name, plans.auto).call(sim), ab)
				var wl: Array = r.wave_lives
				var before: int = wl[-1] if wl.size() == sim.wave_count() else -1
				print("%-21s abilities=%-5s %-8s lives %2d  boss wave cost %s  boss died at %s" % [name, ab, r.state, r.lives,
					before - r.lives if before >= 0 else "-", ("%.0f %%" % (sim.stats.boss_progress * 100.0)) if sim.stats.has("boss_progress") else "-"])
	quit()
