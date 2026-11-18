extends TestBase
## The first meadow's ability tour: every ability it offers has a balloon text
## in English and Turkish that fills in without errors and names its recharge.
## (The balloons themselves, Next / Skip and the save: tools/ability_tour_check.tscn.)


func _locale(code: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/locale/%s.json" % code))


func test_every_first_level_ability_has_a_tour_text() -> void:
	var first: String = db().campaign.regions[0].levels[0]
	var level: Dictionary = db().levels[first]
	var ids: Array = level.get("abilities", [])
	check(not ids.is_empty(), "the first level has abilities to explain")
	for code in ["en", "tr"]:
		var loc := _locale(code)
		for key in ["tour.next", "tour.skip"]:
			check(loc.has(key), "%s has %s" % [code, key])
		for id in ids:
			var key: String = "tour." + id
			check(loc.has(key), "%s has %s" % [code, key])
			if not loc.has(key):
				continue
			var d: Dictionary = db().abilities[id]
			var text := AbilityTour.fill(id, loc[key], d)
			check(not text.contains("%"), "%s %s fills every number (%s)" % [code, key, text])
			check(text.contains(str(int(d.cooldown))), "%s %s names the %d s recharge" % [code, key, int(d.cooldown)])
			check(text.length() < 260, "%s %s is short enough for a balloon (%d chars)" % [code, key, text.length()])
