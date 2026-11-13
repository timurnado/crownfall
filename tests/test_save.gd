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
