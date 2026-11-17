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


func test_final_level_needs_variety() -> void:
	# On the last Greenvale level every tower is unlocked: at least half of the
	# "build only one tower type" strategies (best slots, abilities on) must fail.
	var lost := 0
	for id in db().towers:
		var sim := DataLoader.new_sim(db(), "greenvale_06")
		var plan := []
		for step in BalanceBot.auto_plan(sim):
			plan.append([step[0], id])
		if BalanceBot.play(sim, plan, true).state == SimWorld.STATE_DEFEAT:
			lost += 1
	check(lost >= 3, "only %d of 6 single-type strategies lose" % lost)


func test_towers_unlock_in_campaign_order() -> void:
	var order := []
	for region in db().campaign.regions:
		order.append_array(region.levels)
	var first: Array = db().levels[order[0]].towers
	eq(first.size(), 4, "first level offers four towers")
	for id in ["archer", "cannon", "frost", "ballista"]:
		check(id in first, "the campaign starts with %s" % id)
	var prev: Array = first
	for i in range(1, order.size()):
		var cur: Array = db().levels[order[i]].towers
		for id in prev:
			check(id in cur, "%s keeps %s" % [order[i], id])
		check(cur.size() - prev.size() <= 1, "%s unlocks at most one tower" % order[i])
		prev = cur
	eq(prev.size(), db().towers.size(), "every tower unlocked by the last level")


func test_every_level_winnable_and_losable() -> void:
	for id in db().levels:
		var sim := DataLoader.new_sim(db(), id)
		var won := BalanceBot.play(sim, BalanceBot.auto_plan(sim), true)
		eq(won.state, SimWorld.STATE_VICTORY, "%s: auto plan with abilities should win (%s)" % [id, won.wave_lives])
		var lost := BalanceBot.play(DataLoader.new_sim(db(), id), [], false)
		eq(lost.state, SimWorld.STATE_DEFEAT, "%s: no defence should lose" % id)


func test_mixed_defence_beats_every_single_type() -> void:
	# Stacking one tower type must never be as good as a sensible mix (on every
	# level, scored by lives left with and without abilities; see BalanceBot.score).
	for level_id in db().levels:
		var best_mix := -1.0
		for mix in [BalanceBot.AUTO_MIX, BalanceBot.MIX_ARMOR, BalanceBot.MIX_SWARM]:
			best_mix = maxf(best_mix, BalanceBot.score(db(), level_id, func(s): return BalanceBot.auto_plan(s, 11.0, mix)))
		for id in db().levels[level_id].towers:
			# towers with tier-3 branches are tried with each branch
			var prefs: Array = [{}]
			if db().towers[id].has("branches"):
				prefs = db().towers[id].branches.keys().map(func(bid): return {id: bid})
			for pref in prefs:
				var mono := BalanceBot.score(db(), level_id, func(s): return BalanceBot.mono_plan(s, id), pref)
				check(mono < best_mix, "%s: %s only %s scores %.2f, best mix %.2f" % [level_id, id, pref, mono, best_mix])
