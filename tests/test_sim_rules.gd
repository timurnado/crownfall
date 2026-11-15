extends TestBase

func test_route_geometry() -> void:
	var r := SimRoute.new("r", [[0, 0], [10, 0], [10, 10]])
	near(r.length, 20.0, "length")
	eq(r.position_at(5.0), Vector2(5, 0), "mid first segment")
	eq(r.position_at(15.0), Vector2(10, 5), "mid second segment")
	eq(r.position_at(99.0), Vector2(10, 10), "clamped end")
	near(r.distance_to_point(Vector2(5, 3)), 3.0, "distance")


func test_build_upgrade_sell_economy() -> void:
	var s := mini_sim([], 200)
	check(s.build_tower(0, "archer"), "build")
	eq(s.gold, 200 - s.build_cost("archer"), "gold after build")
	check(not s.build_tower(0, "cannon"), "occupied slot rejected")
	check(s.upgrade_tower(0), "upgrade")
	eq(s.towers[0].level, 1, "level")
	eq(s.sell_value(0), 130, "full refund before the first wave")
	s.start_wave()
	var before := s.gold
	eq(s.sell_value(0), int(floor(130 * 0.7)), "sell value")
	check(s.sell_tower(0), "sell")
	eq(s.gold, before + 91, "refund")
	check(not s.towers.has(0), "slot freed")
	check(s.build_tower(0, "archer") or s.gold < 70, "slot reusable")


func test_cannot_afford() -> void:
	var s := mini_sim([], 50)
	check(not s.build_tower(0, "archer"), "too expensive")
	eq(s.gold, 50, "gold untouched")


func test_enemy_walks_and_leaks() -> void:
	var s := mini_sim()
	s.start_wave()
	run(s, 12.0)
	eq(s.lives, 9, "one goblin leaked")
	eq(s.state, SimWorld.STATE_BUILD, "wave cleared back to build")
	check(s.gold > 1000, "wave clear bonus paid")


func test_tower_kills_and_pays_reward() -> void:
	var s := mini_sim()
	s.build_tower(0, "archer")
	var gold := s.gold
	s.start_wave()
	run(s, 12.0)
	eq(s.lives, 10, "no leak")
	eq(s.stats.kills, 1, "kill")
	check(s.gold >= gold + 5, "reward")


func test_armor_shield_and_magic() -> void:
	var s := mini_sim()
	var orc := s.spawn_enemy("orc_guard", "r")
	s.damage_enemy(orc, 50.0, "physical")
	near(orc.shield, 20.0, "shield absorbs physical")
	near(orc.health, 120.0, "health untouched")
	s.damage_enemy(orc, 50.0, "magic")
	near(orc.health, 70.0, "magic bypasses shield")
	s.damage_enemy(orc, 120.0, "physical")  # 20 shield, 100 * (1-0.35)
	near(orc.health, 5.0, "armor reduces remainder")
	var brute := s.spawn_enemy("siege_brute", "r")
	s.damage_enemy(brute, 100.0, "physical", 0.5)
	near(brute.health, 380.0 - 65.0, "armor pierce halves armor")
	var beast := s.spawn_enemy("cursed_beast", "r")
	s.damage_enemy(beast, 100.0, "magic")
	near(beast.health, 235.0, "magic resist")


func test_flying_only_hit_by_anti_air() -> void:
	var s := mini_sim()
	s.build_tower(0, "cannon")
	s.build_tower(1, "venom")
	var h := s.spawn_enemy("harpy", "air")
	run(s, 6.0)
	near(h.health, 52.0, "ground towers ignore harpy")
	s.build_tower(2, "archer")
	run(s, 6.0)
	check(not h.alive, "archer kills harpy")


func test_frost_slows_but_not_immune() -> void:
	var s := mini_sim()
	s.build_tower(0, "frost")
	var a := s.spawn_enemy("orc_guard", "r", 8.0)
	var b := s.spawn_enemy("cursed_beast", "r", 8.0)
	run(s, 1.5)
	check(a.slow_factor > 0.0, "orc slowed")
	eq(b.slow_factor, 0.0, "beast immune")


func test_poison_ticks_and_stops_regen() -> void:
	var s := mini_sim()
	s.build_tower(0, "venom")
	var t := s.spawn_enemy("stone_troll", "r", 6.0)
	run(s, 3.0)
	check(t.poison_time > 0.0, "poisoned")
	check(t.health < 520.0 - 15.0, "took dot damage (%s)" % t.health)


func test_shaman_heals_and_archer_suppresses() -> void:
	var s := mini_sim()
	var orc := s.spawn_enemy("orc_guard", "r", 5.0)
	orc.health = 50.0
	s.spawn_enemy("dark_shaman", "r", 5.0)
	run(s, 2.5)
	check(orc.health > 50.0, "healed")
	s.build_tower(0, "ballista")
	s.spawn_enemy("goblin_archer", "r", 8.0)
	run(s, 2.0)
	var saw := false
	for i in 60:
		s.step(1.0 / 30.0)
		saw = saw or s.towers[0].suppress_factor > 0.0
	check(saw, "tower suppressed")


func test_abilities() -> void:
	var s := mini_sim()
	var e := s.spawn_enemy("orc_guard", "r", 10.0)
	check(s.cast_ability("frost_nova", e.pos), "cast nova")
	var d := e.dist
	run(s, 1.0)
	near(e.dist, d, "frozen in place")
	check(not s.cast_ability("frost_nova", e.pos), "on cooldown")
	check(s.cast_ability("meteor", e.pos), "cast meteor")
	run(s, 1.2)
	check(e.health < 120.0, "meteor damaged")
	check(s.cast_ability("barrier", Vector2.ZERO), "cast barrier")
	var g := s.spawn_enemy("goblin_runner", "r", 39.0)
	run(s, 1.0)
	eq(s.lives, 10, "barrier absorbed leak")
	check(not g.alive, "leaker removed")


func test_defeat_and_victory_states() -> void:
	var s := mini_sim()
	s.lives = 1
	s.start_wave()
	run(s, 12.0)
	eq(s.state, SimWorld.STATE_DEFEAT, "defeat")
	check(not s.build_tower(0, "archer"), "no commands after defeat")
	var v := mini_sim()
	v.build_tower(0, "archer")
	v.build_tower(1, "archer")
	v.start_wave()
	run(v, 12.0)
	v.start_wave()
	run(v, 12.0)
	eq(v.state, SimWorld.STATE_VICTORY, "victory")
	eq(v.stars(), 3, "flawless = 3 stars")


func test_determinism() -> void:
	var a := DataLoader.new_sim(db(), "greenvale_01", 42)
	var b := DataLoader.new_sim(db(), "greenvale_01", 42)
	for s in [a, b]:
		s.build_tower(0, "archer")
		s.build_tower(2, "cannon")
		s.start_wave()
		run(s, 30.0)
	eq(a.gold, b.gold, "gold")
	eq(a.lives, b.lives, "lives")
	eq(a.stats.kills, b.stats.kills, "kills")


func test_crown_shard_perks_apply_and_stay_small() -> void:
	var perks: Dictionary = db().perks
	var maxed := {}
	for id in perks:
		maxed[id] = perks[id].ranks.size()
	var base := DataLoader.new_sim(db(), "greenvale_01")
	var sim := DataLoader.new_sim(db(), "greenvale_01")
	sim.apply_perks(perks, maxed)
	check(sim.gold > base.gold, "war chest adds start gold")
	check(sim.gold <= base.gold * 1.15, "start gold bonus capped at 15 %%: %d vs %d" % [sim.gold, base.gold])
	sim.start_wave()
	sim.cast_ability("meteor", Vector2.ZERO)
	var cd: float = sim.ability_cooldowns.meteor
	check(cd < float(db().abilities.meteor.cooldown) and cd >= float(db().abilities.meteor.cooldown) * 0.8, "cooldown shorter, by 20 %% at most: %.1f" % cd)
	sim.gold += 500
	sim.build_tower(0, "archer")
	check(sim.sell_value(0) > base.economy.sell_refund * 70, "salvage raises the refund")
	# Perks never win a level on their own: no towers still loses everywhere.
	for id in db().levels:
		var s := DataLoader.new_sim(db(), id)
		s.apply_perks(perks, maxed)
		eq(BalanceBot.play(s, [], true).state, SimWorld.STATE_DEFEAT, "%s: maxed perks alone must lose" % id)
