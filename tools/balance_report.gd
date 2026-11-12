extends SceneTree
## godot --headless --path . -s tools/balance_report.gd
## Prints how scripted strategies fare on every level, for tuning data files.

func _init() -> void:
	var db := DataLoader.load_all()
	var single := {}
	for id in db.towers:
		var plan := []
		for step in BalanceBot.PLAN_MIXED:
			plan.append([step[0], id])
		single[id + " only"] = plan
	for level_id in db.levels:
		print("== %s" % level_id)
		var plans := {"mixed": BalanceBot.PLAN_MIXED, "mixed+abilities": BalanceBot.PLAN_MIXED, "none": []}
		plans.merge(single)
		for name in plans:
			var r := BalanceBot.play(DataLoader.new_sim(db, level_id), plans[name], name.ends_with("abilities"))
			print("  %-18s %-8s wave %2d  lives %2d  stars %d  %4.0fs  lives/wave %s" % [name, r.state, r.wave, r.lives, r.stars, r.time, r.wave_lives])
	quit()
