extends TestBase

func test_data_validates() -> void:
	var errs := DataLoader.validate(db())
	check(errs.is_empty(), "\n".join(errs))


func test_six_towers_eight_enemies_and_a_boss() -> void:
	eq(db().towers.size(), 6, "towers")
	var normal := 0
	var bosses := 0
	for id in db().enemies:
		if db().enemies[id].get("boss", false):
			bosses += 1
		elif not db().enemies[id].get("minion", false):  # minions come only from a boss split
			normal += 1
	eq(normal, 8, "normal enemies")
	check(bosses >= 2, "Warlord and Cinder Colossus")


func test_every_enemy_has_a_counter() -> void:
	# Each enemy must be killable by at least one tower that can target it.
	for eid in db().enemies:
		var e: Dictionary = db().enemies[eid]
		var ok := false
		for tid in db().towers:
			var t: Dictionary = db().towers[tid]
			if e.get("flying", false) and not t.targets_air:
				continue
			ok = true
		check(ok, "no tower can target %s" % eid)


func test_locale_keys_complete() -> void:
	var en := DataLoader.load_json("res://data/locale/en.json")
	var tr := DataLoader.load_json("res://data/locale/tr.json")
	for k in en:
		check(tr.has(k), "tr missing key %s" % k)
	for coll in [db().towers, db().enemies, db().abilities, db().perks]:
		for id in coll:
			check(en.has(coll[id].name_key), "en missing %s" % coll[id].name_key)


func test_every_sound_event_has_a_file() -> void:
	# Names the game plays (see Battle._on_event); a missing file would be silent, not a crash.
	for n in ["build", "upgrade", "sell", "shot_arrow", "shot_bolt", "shot_shell", "shot_frost", "shot_beam", "shot_vial",
			"hit_shell", "death", "leak", "wave_start", "wave_clear", "boss", "victory", "defeat", "meteor",
			"meteor_impact", "frost_nova", "barrier", "ui_tap", "error"]:
		check(FileAccess.file_exists("res://assets/audio/sfx/%s.ogg" % n), "missing sound %s" % n)
