extends TestBase
## The Codex page: every tower and enemy gets a card in both languages, every
## enemy has a portrait, and the menu's scripted orbit sets the heading without
## fighting the camera's own easing (tools/menu_orbit_check.tscn measures it).


func test_every_codex_key_exists_in_both_languages() -> void:
	for code in ["en", "tr"]:
		var loc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/locale/%s.json" % code))
		for key in ["menu.codex", "codex.towers", "codex.enemies", "codex.tier", "codex.cost", "codex.shots",
				"codex.special", "codex.air", "codex.ground", "codex.counter", "codex.reward", "codex.leak"]:
			check(loc.has(key), "%s has %s" % [code, key])
		for t in ["physical", "magic", "poison"]:
			check(loc.has("dmg." + t), "%s has dmg.%s" % [code, t])


func test_every_enemy_has_a_portrait() -> void:
	for id in db().enemies:
		if id.begins_with("_"):
			continue
		check(ResourceLoader.exists("res://assets/ui/portraits/%s.jpg" % id), "portrait for " + id)


func test_snap_yaw_holds_against_easing() -> void:
	var cam := StrategyCamera.new()
	cam.snap_yaw(200.0)
	cam._process(0.1)
	check(absf(cam.yaw_deg - -160.0) < 0.001, "heading stays where it was set (%.2f)" % cam.yaw_deg)
	cam.free()
