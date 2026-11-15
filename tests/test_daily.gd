extends TestBase
## Daily challenge: the date picks a won level and a modifier, the modifier
## changes the battle, a win pays one Crown Shard a day at most.

const WON := ["greenvale_meadow_01", "greenvale_01", "greenvale_02", "greenvale_03", "ashen_01"]


func _fresh_save(p: String) -> SaveGame:
	for f in [p, p + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	return SaveGame.new(p)


func test_same_date_same_challenge_and_days_vary() -> void:
	var mods: Dictionary = db().daily.modifiers
	var a := DailyChallenge.pick("2026-11-15", WON, mods)
	eq(a, DailyChallenge.pick("2026-11-15", WON.duplicate(), mods), "same date, same challenge")
	var levels := {}
	var picked_mods := {}
	for d in 30:
		var date := "2026-12-%02d" % (d + 1)
		var c := DailyChallenge.pick(date, WON, mods)
		check(c.level in WON, "only won levels (%s)" % c.level)
		check(mods.has(c.modifier), "a known modifier (%s)" % c.modifier)
		levels[c.level] = true
		picked_mods[c.modifier] = true
	check(levels.size() >= 4, "a month shows most won levels (%d)" % levels.size())
	check(picked_mods.size() >= 4, "and most modifiers (%d)" % picked_mods.size())
	eq(DailyChallenge.pick("2026-11-15", [], mods), {}, "nothing won yet: no challenge")


func test_modifiers_change_the_battle_and_leave_the_data_alone() -> void:
	var mods: Dictionary = db().daily.modifiers
	var base := DataLoader.new_sim(db(), "greenvale_02")
	var health_before := float(db().enemies.orc_guard.health)
	for id in mods:
		var m: Dictionary = mods[id]
		var sim := DailyChallenge.new_sim(db(), {"level": "greenvale_02", "modifier": id})
		if m.has("start_gold"):
			eq(sim.gold, int(round(base.gold * float(m.start_gold))), "%s: start gold" % id)
		if m.has("lives"):
			eq(sim.lives, int(m.lives), "%s: lives" % id)
		if not m.get("abilities", true):
			check(sim.ability_cooldowns.is_empty(), "%s: no abilities" % id)
		if m.has("enemy_health"):
			near(float(sim.enemy_defs.orc_guard.health), health_before * float(m.enemy_health), "%s: enemy health" % id)
		if m.has("enemy_speed"):
			near(float(sim.enemy_defs.goblin_runner.speed), float(db().enemies.goblin_runner.speed) * float(m.enemy_speed), "%s: enemy speed" % id)
		if m.has("enemy_count"):
			var n0 := 0
			var n1 := 0
			for w in db().levels.greenvale_02.waves:
				for g in w.groups:
					n0 += int(g.count)
			for w in sim.level.waves:
				for g in w.groups:
					n1 += int(g.count)
			check(n1 > n0, "%s: more enemies (%d > %d)" % [id, n1, n0])
	eq(float(db().enemies.orc_guard.health), health_before, "shared enemy data untouched")
	check(DataLoader.validate(db()).is_empty(), "data still validates")


func test_every_modifier_is_winnable_on_an_early_level() -> void:
	for id in db().daily.modifiers:
		var sim := DailyChallenge.new_sim(db(), {"level": "greenvale_01", "modifier": id})
		var r := BalanceBot.play(sim, BalanceBot.auto_plan(sim), true)
		eq(r.state, SimWorld.STATE_VICTORY, "greenvale_01 with %s: the bot wins (%s)" % [id, r.wave_lives])


func test_one_shard_a_day_at_most() -> void:
	var s := _fresh_save("user://test_daily.json")
	s.record_result("greenvale_01", 2)
	eq(s.shards_earned(), 2, "stars only")
	check(not s.daily_claimed("2026-11-15"), "not claimed yet")
	check(not s.daily_claimed(""), "no date (no challenge yet): nothing claimed")
	check(s.record_daily("2026-11-15"), "first win pays")
	check(not s.record_daily("2026-11-15"), "second win the same day does not")
	eq(s.shards_earned(), 3, "one shard added")
	check(s.daily_claimed("2026-11-15"), "claimed today")
	check(s.record_daily("2026-11-16"), "next day pays again")
	eq(s.shards_earned(), 4, "two daily shards")
	var again := SaveGame.new("user://test_daily.json")
	again.load_file()
	eq(again.shards_earned(), 4, "kept in the save file")
	eq(DailyChallenge.won_levels(again, ["greenvale_meadow_01", "greenvale_01", "greenvale_02"]), ["greenvale_01"], "won levels in order")


func test_v3_save_migrates_to_daily() -> void:
	var p := "user://test_daily_migrate.json"
	_fresh_save(p)
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 3, "levels": {"greenvale_01": {"stars": 3, "wins": 1}}, "perks": {"war_chest": 1},
		"achievements": {"first_victory": 1}, "stats": {"kills": 5, "built": {}, "branches": {}}}))
	f.close()
	var s := SaveGame.new(p)
	s.load_file()
	eq(int(s.data.version), SaveGame.VERSION, "current version")
	eq(s.stars_for("greenvale_01"), 3, "stars kept")
	eq(s.data.achievements.size(), 1, "achievements kept")
	eq(int(s.data.daily.shards), 0, "no daily shards yet")
	eq(s.shards_earned(), 3, "shards unchanged")
