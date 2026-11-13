extends TestBase
## Proves the shipped level is solvable, losable and rewards a mixed defence.

func test_greenvale_01_is_winnable_without_abilities() -> void:
	var r := BalanceBot.play(DataLoader.new_sim(db(), "greenvale_01"), BalanceBot.PLAN_MIXED, false)
	eq(r.state, SimWorld.STATE_VICTORY, "mixed plan, no abilities: %s" % [r])


func test_greenvale_01_abilities_help() -> void:
	var a := BalanceBot.play(DataLoader.new_sim(db(), "greenvale_01"), BalanceBot.PLAN_MIXED, false)
	var b := BalanceBot.play(DataLoader.new_sim(db(), "greenvale_01"), BalanceBot.PLAN_MIXED, true)
	check(b.lives >= a.lives, "abilities should not hurt: %s vs %s" % [a.lives, b.lives])


func test_greenvale_01_is_lost_without_defence() -> void:
	var r := BalanceBot.play(DataLoader.new_sim(db(), "greenvale_01"), [], false)
	eq(r.state, SimWorld.STATE_DEFEAT, "no towers")


func test_greenvale_01_needs_variety() -> void:
	# At least half of the "build only one tower type" strategies must fail.
	var lost := 0
	for id in db().towers:
		var plan := []
		for step in BalanceBot.PLAN_MIXED:
			plan.append([step[0], id])
		if BalanceBot.play(DataLoader.new_sim(db(), "greenvale_01"), plan, false).state == SimWorld.STATE_DEFEAT:
			lost += 1
	check(lost >= 3, "only %d of 6 single-type strategies lose" % lost)


func test_every_level_winnable_and_losable() -> void:
	for id in db().levels:
		var sim := DataLoader.new_sim(db(), id)
		var won := BalanceBot.play(sim, BalanceBot.auto_plan(sim), true)
		eq(won.state, SimWorld.STATE_VICTORY, "%s: auto plan with abilities should win (%s)" % [id, won.wave_lives])
		var lost := BalanceBot.play(DataLoader.new_sim(db(), id), [], false)
		eq(lost.state, SimWorld.STATE_DEFEAT, "%s: no defence should lose" % id)
