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
