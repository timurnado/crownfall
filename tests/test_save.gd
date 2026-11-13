extends TestBase

func test_save_roundtrip_and_backup_recovery() -> void:
	var p := "user://test_save.json"
	for f in [p, p + ".bak", p + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	var s := SaveGame.new(p)
	s.record_result("greenvale_01", 2)
	s.record_result("greenvale_01", 1)
	var again := SaveGame.new(p)
	again.load_file()
	eq(again.stars_for("greenvale_01"), 2, "best stars kept")
	eq(int(again.data.levels.greenvale_01.wins), 2, "wins")
	# Corrupt the main file: the backup must be used.
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string("{ broken")
	f.close()
	var rec := SaveGame.new(p)
	rec.load_file()
	eq(rec.stars_for("greenvale_01"), 2, "recovered from backup")
	check(rec.data.settings.has("speed"), "defaults present")


func test_levels_unlock_in_order() -> void:
	var order := []
	for region in db().campaign.regions:
		order.append_array(region.levels)
	check(order.size() >= 3, "at least three levels")
	var s := SaveGame.new("user://test_unlock.json")
	var unlocked := func(i: int) -> bool: return i == 0 or s.stars_for(order[i - 1]) > 0
	check(unlocked.call(0), "first level open")
	check(not unlocked.call(1), "second locked at start")
	s.record_result(order[0], 1)
	check(unlocked.call(1), "second opens after first win")
	check(not unlocked.call(2), "third still locked")


func test_v1_save_migrates_without_losing_progress() -> void:
	var p := "user://test_migrate.json"
	for f in [p, p + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "levels": {"greenvale_01": {"stars": 3, "wins": 2}},
		"settings": {"locale": "tr", "sfx": 0.5}}))
	f.close()
	var s := SaveGame.new(p)
	s.load_file()
	eq(int(s.data.version), SaveGame.VERSION, "upgraded to the current version")
	eq(s.stars_for("greenvale_01"), 3, "stars kept")
	eq(s.data.settings.locale, "tr", "settings kept")
	check(s.data.has("perks") and s.data.perks.is_empty(), "no perks after migration")
	eq(s.shards_free(db().perks), 3, "shards come from the stars already earned")


func test_crown_shards_earn_spend_refund() -> void:
	var p := "user://test_shards.json"
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)
	var s := SaveGame.new(p)
	var perks: Dictionary = db().perks
	eq(s.shards_free(perks), 0, "no shards at start")
	check(not s.buy_perk("war_chest", perks), "cannot buy without shards")
	s.record_result("greenvale_01", 2)
	s.record_result("greenvale_01", 3)  # replaying pays only the extra star
	eq(s.shards_earned(), 3, "one shard per best star")
	check(s.buy_perk("war_chest", perks), "rank 1 costs 1")
	check(s.buy_perk("war_chest", perks), "rank 2 costs 2")
	eq(s.shards_free(perks), 0, "all spent")
	check(not s.buy_perk("quick_casting", perks), "cannot overspend")
	var again := SaveGame.new(p)
	again.load_file()
	eq(again.perk_rank("war_chest"), 2, "ranks saved")
	again.refund_perks()
	eq(again.shards_free(perks), 3, "refund returns every shard")
	for i in 10:
		again.record_result("greenvale_0%d" % (i % 6 + 1), 3)
	for i in 10:
		again.buy_perk("salvage", perks)
	eq(again.perk_rank("salvage"), perks.salvage.ranks.size(), "ranks are capped")
