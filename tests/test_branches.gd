extends TestBase
## Tier-3 branches (Archer: Marksman / Arrow Volley, Cannon: Mortar / Fire Bomb).

func test_both_branches_build_and_refund() -> void:
	for id in ["archer", "cannon"]:
		var def: Dictionary = db().towers[id]
		check(def.has("branches") and def.branches.size() == 2, "%s has two branches" % id)
		for bid in def.branches:
			var s := mini_sim([], 2000)
			check(s.build_tower(0, id), "build %s" % id)
			check(s.upgrade_tower(0), "%s tier 2" % id)
			var t: SimTower = s.towers[0]
			check(t.needs_branch(), "%s tier 3 is a choice" % id)
			check(not s.can_upgrade(0), "%s: no tier 3 without picking a branch" % id)
			check(not s.upgrade_tower(0, "nonsense"), "%s: unknown branch rejected" % id)
			var gold := s.gold
			check(s.upgrade_tower(0, bid), "%s -> %s" % [id, bid])
			eq(t.branch, bid, "branch stored")
			eq(t.level, 2, "branch is tier 3")
			eq(s.gold, gold - int(def.branches[bid].cost), "%s costs its own price" % bid)
			eq(t.stats(), def.branches[bid], "%s uses its own stats" % bid)
			check(not t.can_upgrade(), "%s is the last tier" % bid)
			s.start_wave()  # the refund rate applies once the first wave has started
			var invested := int(def.levels[0].cost) + int(def.levels[1].cost) + int(def.branches[bid].cost)
			eq(t.invested, invested, "%s invested" % bid)
			eq(s.sell_value(0), int(floor(invested * float(db().economy.sell_refund))), "%s sell value" % bid)
			gold = s.gold
			check(s.sell_tower(0), "sell %s" % bid)
			eq(s.gold, gold + int(floor(invested * float(db().economy.sell_refund))), "%s refund paid" % bid)


func test_other_towers_keep_three_plain_tiers() -> void:
	var s := mini_sim([], 2000)
	s.build_tower(0, "frost")
	check(s.upgrade_tower(0) and s.upgrade_tower(0), "frost upgrades twice without a branch")
	eq(s.towers[0].level, 2, "frost tier 3")
	check(not s.towers[0].can_upgrade(), "frost maxed")


func _branched(sim: SimWorld, slot: int, id: String, bid: String) -> SimTower:
	sim.build_tower(slot, id)
	sim.upgrade_tower(slot)
	sim.upgrade_tower(slot, bid)
	return sim.towers[slot]


func test_volley_shoots_three_targets() -> void:
	var s := mini_sim([], 2000)
	_branched(s, 1, "archer", "volley")
	for d in [14.0, 17.0, 20.0, 23.0]:
		s.spawn_enemy("orc_guard", "r", d)
	s.step(1.0 / 30.0)
	var shots := s.events.filter(func(ev): return ev.t == "shot")
	eq(shots.size(), 3, "one volley, three arrows")
	var targets := {}
	for ev in shots:
		targets[ev.target] = true
	eq(targets.size(), 3, "three different targets")


func test_marksman_outranges_and_hits_hard() -> void:
	var s := mini_sim([], 2000)
	var t := _branched(s, 0, "archer", "marksman")
	var base: Dictionary = db().towers.archer.levels[1]
	check(float(t.stats().range) > float(base.range) + 4.0, "much longer range")
	check(float(t.stats().damage) > float(base.damage) * 4.0, "much heavier shot")
	check(float(t.stats().cooldown) > float(base.cooldown) * 2.0, "slower")
	var e := s.spawn_enemy("stone_troll", "r", 26.0)  # 16 m from slot 0: only the marksman reaches
	run(s, 0.2)
	check(t.target_uid == e.uid, "marksman fires at long range")


func test_mortar_reach_and_fire_bomb_burn() -> void:
	var s := mini_sim([], 3000)
	var m := _branched(s, 0, "cannon", "mortar")
	check(float(m.stats().range) >= 16.0 and float(m.stats().splash) >= 5.0, "mortar: long range, wide blast")
	var s2 := mini_sim([], 3000)
	_branched(s2, 1, "cannon", "firebomb")
	var brute := s2.spawn_enemy("siege_brute", "r", 20.0)
	var hp := brute.health
	for i in 90:
		s2.step(1.0 / 30.0)
		if brute.burn_time > 0.0:
			break
	check(brute.burn_time > 0.0, "fire bomb sets the target burning")
	# burning ignores the brute's 70 % armour: one second of burn takes the full burn_dps
	var before := brute.health
	var b: Dictionary = db().towers.cannon.branches.firebomb
	brute.dist = 0.0  # out of the bomb's reach, so only the fire counts
	s2.towers.clear()
	s2.projectiles.clear()
	run(s2, 1.0)
	near(before - brute.health, float(b.burn_dps), "burn dps ignores armour", 1.0)
	check(brute.health < hp, "took damage")


func test_save_format_unchanged_by_branches() -> void:
	# Branches live only inside a battle; a save written before them (v2) loads as is.
	var p := "user://test_branch_save.json"
	for f in [p, p + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 2, "levels": {"greenvale_01": {"stars": 2, "wins": 1}, "greenvale_02": {"stars": 1, "wins": 1}},
		"settings": {"locale": "en"}, "seen_hints": {}, "seen_enemies": {}, "perks": {"war_chest": 1}}))
	f.close()
	var s := SaveGame.new(p)
	s.load_file()
	eq(s.stars_for("greenvale_02"), 1, "progress kept")
	eq(s.perk_rank("war_chest"), 1, "perks kept")
	eq(s.shards_free(db().perks), 2, "shards intact")


func test_bot_wins_a_level_with_every_branch() -> void:
	# A player who builds eight towers and upgrades them (instead of filling every
	# slot) reaches tier 3; every branch must carry such a run to victory somewhere.
	for id in ["archer", "cannon"]:
		for bid in db().towers[id].branches:
			var won := ""
			for level_id in db().levels:
				if id not in db().levels[level_id].towers:
					continue
				var sim := DataLoader.new_sim(db(), level_id)
				var plan := BalanceBot.auto_plan(sim, 11.0, BalanceBot.MIX_SWARM).slice(0, 8)
				var r := BalanceBot.play(sim, plan, true, 1800.0, {id: bid})
				var used := sim.towers.values().any(func(tw): return tw.branch == bid)
				if r.state == SimWorld.STATE_VICTORY and used:
					won = level_id
					break
			check(won != "", "no level won with %s / %s in play" % [id, bid])
