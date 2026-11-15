extends TestBase
## The Cinder Colossus (Kül Devi), Ashen Lands boss: quench, split + heat aura,
## fire resistance, emerging from the lava, and the boss level's balance.

const BOSS := "cinder_colossus"


func _frost() -> Dictionary:
	return db().towers.frost.levels[0]


func test_frost_hits_quench_armour_down_to_the_floor() -> void:
	var sim := mini_sim()
	var e := sim.spawn_enemy(BOSS, "r", 5.0)
	near(e.armor(), 0.7, "base armour")
	sim._apply_hit(e, _frost(), "magic")
	near(e.armor(), 0.55, "one frost hit: -15 points")
	check(e.quenched(), "quenched after a frost hit")
	for i in 6:
		sim._apply_hit(e, _frost(), "magic")
	near(e.armor(), 0.15, "never below the 15 % floor")
	# Armour applies: a quenched boss takes more physical damage.
	var hp := e.health
	sim.damage_enemy(e, 100.0, "physical")
	near(hp - e.health, 85.0, "physical hit at 15 % armour")
	run(sim, 4.2)
	near(e.armor(), 0.7, "crust hardens again after 4 s")
	check(not e.quenched(), "no longer quenched")


func test_non_frost_hits_do_not_quench_and_others_ignore_it() -> void:
	var sim := mini_sim()
	var e := sim.spawn_enemy(BOSS, "r", 5.0)
	sim._apply_hit(e, db().towers.archer.levels[0], "physical")
	near(e.armor(), 0.7, "arrows do not cool the crust")
	var brute := sim.spawn_enemy("siege_brute", "r", 5.0)
	sim._apply_hit(brute, _frost(), "magic")
	near(brute.armor(), 0.7, "other enemies have no quench")


func test_frost_nova_sets_the_floor_for_four_seconds() -> void:
	var sim := mini_sim()
	var e := sim.spawn_enemy(BOSS, "r", 5.0)
	check(sim.cast_ability("frost_nova", e.pos), "cast")
	near(e.armor(), 0.15, "floor at once")
	near(e.freeze_time, 1.0, "frozen like other bosses", 0.05)
	run(sim, 3.5)
	near(e.armor(), 0.15, "still at the floor after 3.5 s")
	run(sim, 0.7)
	near(e.armor(), 0.7, "back after 4 s")


func test_splits_at_two_thirds_and_one_third() -> void:
	var sim := mini_sim()
	var e := sim.spawn_enemy(BOSS, "r", 20.0)
	var spawn := func() -> int: return sim.enemies.filter(func(o): return o.type_id == "cinder_spawn").size()
	sim.damage_enemy(e, e.max_health * 0.30, "magic")
	sim.step(1.0 / 30.0)
	eq(spawn.call(), 0, "no split above 66 %")
	sim.damage_enemy(e, e.max_health * 0.05, "magic")
	sim.step(1.0 / 30.0)
	eq(spawn.call(), 2, "two spawn at 66 %")
	check(sim.events.any(func(ev): return ev.t == "split"), "split event")
	for o in sim.enemies:
		if o.type_id == "cinder_spawn":
			check(o.dist < e.dist and o.dist > e.dist - 5.0, "spawn appear just behind the boss")
	sim.damage_enemy(e, e.max_health * 0.05, "magic")
	sim.step(1.0 / 30.0)
	eq(spawn.call(), 2, "nothing more until 33 %")
	# One big hit across the last threshold still splits once, not twice.
	sim.damage_enemy(e, e.max_health * 0.30, "magic")
	sim.step(1.0 / 30.0)
	eq(spawn.call(), 4, "two more at 33 %")
	eq(e.splits_done, 2, "both thresholds used")
	sim.damage_enemy(e, e.max_health * 0.2, "magic")
	sim.step(1.0 / 30.0)
	eq(spawn.call(), 4, "no third split")


func test_killing_blow_does_not_split() -> void:
	var sim := mini_sim()
	var e := sim.spawn_enemy(BOSS, "r", 20.0)
	sim.damage_enemy(e, e.max_health * 2.0, "magic")
	sim.step(1.0 / 30.0)
	eq(sim.enemies.size(), 0, "dead boss sheds nothing")


func test_poison_can_cross_a_threshold() -> void:
	var sim := mini_sim()
	var e := sim.spawn_enemy(BOSS, "r", 20.0)
	e.health = e.max_health * 0.67
	e.poison_dps = 200.0
	e.poison_time = 2.0
	run(sim, 1.0)
	eq(e.splits_done, 1, "damage over time splits too")


func test_heat_aura_slows_nearby_towers_for_six_seconds() -> void:
	var sim := mini_sim()
	check(sim.build_tower(0, "archer"), "near tower")   # slot (10, 4)
	check(sim.build_tower(2, "archer"), "far tower")    # slot (30, 4)
	var e := sim.spawn_enemy(BOSS, "r", 10.0)
	e.emerge_time = 0.0
	e.freeze_time = 99.0  # stand still next to the near tower
	sim.damage_enemy(e, e.max_health * 0.4, "magic")
	run(sim, 0.5)
	near(sim.towers[0].suppress_factor, 0.25, "near tower fires 25 % slower")
	near(sim.towers[2].suppress_factor, 0.0, "far tower is not affected")
	run(sim, 5.0)
	near(sim.towers[0].suppress_factor, 0.25, "aura still on at 5.5 s")
	run(sim, 1.0)
	near(sim.towers[0].suppress_factor, 0.0, "aura gone after 6 s")


func test_fire_does_little_to_the_boss_but_meteor_kills_spawn() -> void:
	var sim := mini_sim()
	var e := sim.spawn_enemy(BOSS, "r", 20.0)
	var fb: Dictionary = db().towers.cannon.branches.firebomb
	sim._apply_hit(e, fb, "physical")
	near(e.burn_dps, float(fb.burn_dps) * 0.2, "burning cut by 80 %")
	var m := sim.spawn_enemy("cinder_spawn", "r", 20.0)
	sim._apply_hit(m, fb, "physical")
	near(m.burn_time, 0.0, "spawn never burn")
	e.burn_time = 0.0
	var hp := e.health
	check(sim.cast_ability("meteor", e.pos), "meteor")
	run(sim, 1.0)
	near(hp - e.health, float(db().abilities.meteor.damage) * 0.2, "meteor cut by 80 %", 1.0)
	check(not m.alive, "meteor still kills the spawn")
	var troll := sim.spawn_enemy("stone_troll", "r", 30.0)
	var t_hp := troll.health
	sim.ability_cooldowns.meteor = 0.0
	sim.cast_ability("meteor", troll.pos)
	run(sim, 1.0)
	near(t_hp - troll.health, float(db().abilities.meteor.damage) * 0.8, "others take full meteor damage", 3.0)


func test_emerges_before_walking_and_ends_the_level_at_the_gate() -> void:
	var sim := mini_sim([{"boss": true, "groups": [{"enemy": BOSS, "count": 1, "interval": 1, "route": "r", "start": 12}]}])
	sim.start_wave()
	run(sim, 0.1)
	eq(sim.enemies.size(), 1, "boss spawned")
	var e: SimEnemy = sim.enemies[0]
	near(e.dist, 12.0, "starts at the group's start distance")
	run(sim, 2.0)
	near(e.dist, 12.0, "still rising after 2 s")
	run(sim, 1.0)
	check(e.dist > 12.0, "walks once it has climbed out")
	run(sim, 60.0)
	eq(sim.state, SimWorld.STATE_DEFEAT, "a boss through the gate ends the level")


func test_data_is_checked() -> void:
	var bad := db().duplicate(true)
	bad.enemies[BOSS].split.spawn = "goblin_runner"
	bad.enemies[BOSS].quench.floor = 0.9
	var errs := "\n".join(DataLoader.validate(bad))
	check("split spawn must be a minion" in errs, "split spawn checked")
	check("quench floor above its armour" in errs, "quench floor checked")
	bad = db().duplicate(true)
	bad.levels.ashen_01.waves[0].groups[0].enemy = "cinder_spawn"
	check("only appears through a split" in "\n".join(DataLoader.validate(bad)), "minions are not in waves")


func test_ashen_03_ends_on_the_colossus() -> void:
	var lv: Dictionary = db().levels.ashen_03
	var last: Dictionary = lv.waves[-1]
	check(last.get("boss", false), "last wave is the boss wave")
	check(last.groups.any(func(g): return g.enemy == BOSS), "the Colossus leads it")
	for w in lv.waves:
		check(not w.groups.any(func(g): return g.enemy == "warlord"), "the Warlord stays in Greenvale")


func test_boss_level_winnable_and_losable() -> void:
	var sim := DataLoader.new_sim(db(), "ashen_03")
	var won := BalanceBot.play(sim, BalanceBot.auto_plan(sim), true)
	eq(won.state, SimWorld.STATE_VICTORY, "auto plan with abilities wins (%s)" % [won.wave_lives])
	var lost := BalanceBot.play(DataLoader.new_sim(db(), "ashen_03"), [], false)
	eq(lost.state, SimWorld.STATE_DEFEAT, "no defence loses")
	var calm := BalanceBot.play(DataLoader.new_sim(db(), "ashen_03"), BalanceBot.auto_plan(DataLoader.new_sim(db(), "ashen_03")), false)
	eq(calm.state, SimWorld.STATE_VICTORY, "auto plan wins without abilities too (%s)" % [calm.wave_lives])


func test_frost_helps_against_the_boss_but_is_not_forced() -> void:
	# Same slots and order, once with the auto mix and once with every frost tower
	# left out: without quenching the boss walks further before it falls, but the
	# level is still won (balance targets in GAME_DESIGN.md).
	var with_frost := DataLoader.new_sim(db(), "ashen_03")
	BalanceBot.play(with_frost, BalanceBot.auto_plan(with_frost), false)
	var without := DataLoader.new_sim(db(), "ashen_03")
	var r := BalanceBot.play(without, BalanceBot.auto_plan(without).filter(func(p): return p[1] != "frost"), false)
	eq(r.state, SimWorld.STATE_VICTORY, "a build without frost still wins")
	check(with_frost.stats.has("boss_progress") and without.stats.has("boss_progress"), "the boss was killed both times")
	var a: float = with_frost.stats.get("boss_progress", 1.0)
	var b: float = without.stats.get("boss_progress", 0.0)
	check(b - a >= 0.05, "frost kills the boss earlier: %.0f %% vs %.0f %% of its route" % [a * 100.0, b * 100.0])
	# Without its quench rule the same frost build lets the boss walk further.
	# (The margin is small: magic carries most of the kill and the boss dies where
	# the tower clusters are. Measured 2.4 points before the tier-3 branches of
	# 2026-11-15 and 1.5 after, as the deeper Deep Freeze slow helps on its own.)
	var db2 := db().duplicate(true)
	db2.enemies[BOSS].erase("quench")
	var raw := DataLoader.new_sim(db2, "ashen_03")
	BalanceBot.play(raw, BalanceBot.auto_plan(raw), false)
	check(float(raw.stats.get("boss_progress", 1.0)) - a >= 0.01, "the quench rule is what makes frost count (%.0f %% without it)" % [float(raw.stats.get("boss_progress", 1.0)) * 100.0])
