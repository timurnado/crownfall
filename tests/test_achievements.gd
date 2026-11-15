extends TestBase
## Local achievements: each goal unlocks on the right events, once, and is kept
## in the save with its lifetime counters; old saves migrate.


func _fresh_save(p: String) -> SaveGame:
	for f in [p, p + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	return SaveGame.new(p)


func _tracker(s: SaveGame, level_id := "greenvale_01") -> Achievements:
	var a := Achievements.new(db().achievements, s, db().campaign.regions)
	a.tower_defs = db().towers
	a.begin_battle(level_id)
	return a


func test_data_has_about_ten_valid_achievements() -> void:
	var ids: Array = db().achievements.keys().filter(func(id): return not id.begins_with("_"))
	check(ids.size() >= 10, "about ten achievements (%d)" % ids.size())
	for e in DataLoader.validate(db()):
		check(not e.begins_with("achievement"), e)
	var bad := db().duplicate(true)
	bad.achievements["broken"] = {"type": "nonsense", "name_key": "x", "desc_key": "y"}
	check(DataLoader.validate(bad).size() > DataLoader.validate(db()).size(), "unknown type rejected")


func test_victory_goals() -> void:
	var s := _fresh_save("user://test_ach_win.json")
	var sim := mini_sim()
	var a := _tracker(s)
	var got := a.on_event({"t": "victory", "stars": 3}, sim)
	for id in ["first_victory", "flawless", "no_abilities"]:
		check(id in got, "%s on a clean win" % id)
	check(a.on_event({"t": "victory", "stars": 3}, sim).is_empty(), "each unlocks only once")
	# a win that cost lives and used an ability earns neither
	var s2 := _fresh_save("user://test_ach_win2.json")
	var a2 := _tracker(s2)
	sim.lives -= 1
	a2.on_event({"t": "ability", "id": "meteor"}, sim)
	var got2 := a2.on_event({"t": "victory", "stars": 2}, sim)
	check("first_victory" in got2, "any win counts")
	check("flawless" not in got2, "no flawless after losing a life")
	check("no_abilities" not in got2, "no 'without abilities' after a cast")
	check(_tracker(s2).on_event({"t": "defeat"}, sim).is_empty(), "a defeat earns nothing")


func test_wave_kills_reset_each_wave_and_warlord() -> void:
	var s := _fresh_save("user://test_ach_wave.json")
	var sim := mini_sim()
	var a := _tracker(s)
	a.on_event({"t": "wave_start", "index": 0, "boss": false}, sim)
	for i in 40:
		a.on_event({"t": "death", "uid": i, "type": "goblin_runner"}, sim)
	a.on_event({"t": "wave_start", "index": 1, "boss": false}, sim)
	var got := []
	for i in 50:
		got.append_array(a.on_event({"t": "death", "uid": 100 + i, "type": "goblin_runner"}, sim))
	eq(got, ["wave_50"], "50 kills in one wave, counted from the wave's start")
	eq(int(s.data.stats.kills), 90, "lifetime kills counted")
	check("warlord" in a.on_event({"t": "death", "uid": 999, "type": "warlord"}, sim), "Warlord kill")


func test_every_tower_and_every_branch() -> void:
	var s := _fresh_save("user://test_ach_build.json")
	var sim := mini_sim([], 100000)
	var a := _tracker(s)
	var got := []
	for id in db().towers:
		check(sim.build_tower(0, id), "build %s" % id)
		got.append_array(a.on_event({"t": "tower_built", "slot": 0}, sim))
		sim.sell_tower(0)
	check("all_towers" in got, "all_towers after the last type")
	eq(s.data.stats.built.size(), db().towers.size(), "built types remembered")
	got.clear()
	for id in db().towers:
		for b in db().towers[id].get("branches", {}):
			sim.build_tower(0, id)
			sim.upgrade_tower(0)
			check(sim.upgrade_tower(0, b), "%s -> %s" % [id, b])
			got.append_array(a.on_event({"t": "tower_upgraded", "slot": 0, "branch": b}, sim))
			sim.sell_tower(0)
	eq(got, ["all_branches"], "all_branches after the fourth branch, once")


func test_region_goals_count_this_battle() -> void:
	var s := _fresh_save("user://test_ach_region.json")
	var sim := mini_sim()
	var greenvale: Array = db().campaign.regions[0].levels
	for id in greenvale.slice(0, greenvale.size() - 1):
		s.record_result(id, 3)
	var last: String = greenvale[-1]
	check("greenvale_gold" not in _tracker(s, last).on_event({"t": "victory", "stars": 2}, sim), "two stars on the last level are not enough")
	s.record_result(last, 3)
	check("greenvale_gold" in _tracker(s, last).on_event({"t": "victory", "stars": 3}, sim), "three stars everywhere")
	s.record_result("ashen_01", 1)
	s.record_result("ashen_02", 1)
	check("ashen_cleared" in _tracker(s, "ashen_03").on_event({"t": "victory", "stars": 1}, sim), "every Ashen level won")


func test_counting_goals_and_progress() -> void:
	var s := _fresh_save("user://test_ach_count.json")
	var sim := mini_sim()
	sim.gold = 100  # mini_sim starts with 1,000, which is the treasury goal itself
	var a := _tracker(s)
	s.data.stats.kills = 998
	eq(a.progress("slayer"), [998, 1000], "kill progress")
	check(a.on_event({"t": "death", "uid": 1, "type": "goblin_runner"}, sim).is_empty(), "999 kills")
	check("slayer" in a.on_event({"t": "death", "uid": 2, "type": "goblin_runner"}, sim), "1,000 kills")
	sim.gold = 1000
	check("treasury" in a.on_event({"t": "wave_clear", "index": 0, "bonus": 0}, sim), "1,000 gold held")


func test_unlocks_and_counters_survive_a_reload() -> void:
	var p := "user://test_ach_reload.json"
	var s := _fresh_save(p)
	var sim := mini_sim()
	var a := _tracker(s)
	sim.build_tower(0, "archer")
	a.on_event({"t": "tower_built", "slot": 0}, sim)
	a.on_event({"t": "victory", "stars": 3}, sim)
	a.on_event({"t": "death", "uid": 1, "type": "goblin_runner"}, sim)
	a.end_battle()
	var again := SaveGame.new(p)
	again.load_file()
	check(again.data.achievements.has("first_victory"), "unlock kept")
	eq(int(again.data.stats.kills), 1, "kills kept")
	check(again.data.stats.built.has("archer"), "built types kept")


func test_v2_save_migrates_to_achievements() -> void:
	var p := "user://test_ach_migrate.json"
	var s0 := _fresh_save(p)
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 2, "levels": {"greenvale_01": {"stars": 2, "wins": 1}},
		"settings": {"locale": "en"}, "perks": {"war_chest": 1}}))
	f.close()
	var s := SaveGame.new(p)
	s.load_file()
	eq(int(s.data.version), SaveGame.VERSION, "upgraded to the current version (v3 added achievements)")
	eq(s.stars_for("greenvale_01"), 2, "stars kept")
	eq(int(s.data.perks.get("war_chest", 0)), 1, "perks kept")
	eq(s.data.achievements, {}, "no achievements yet")
	eq(int(s.data.stats.kills), 0, "counters start at zero")
	check(s0 != null, "")
