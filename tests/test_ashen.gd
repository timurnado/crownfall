extends TestBase
## Ashen Lands: three volcanic levels after Greenvale, waves leaning on armour.

const LEVELS := ["ashen_01", "ashen_02", "ashen_03"]


func test_region_follows_greenvale_and_unlocks_after_greenvale_06() -> void:
	var order := []
	var ashen: Dictionary = {}
	for region in db().campaign.regions:
		order.append_array(region.levels)
		if region.id == "ashen":
			ashen = region
	eq(ashen.get("levels", []), LEVELS, "ashen region lists its three levels")
	check(not ashen.get("locked", false), "ashen region is open")
	eq(order.find("ashen_01"), order.find("greenvale_06") + 1, "ashen_01 comes right after greenvale_06")
	var p := "user://test_ashen_unlock.json"
	for f in [p, p + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	var s := SaveGame.new(p)
	var unlocked := func(id: String) -> bool:
		var i := order.find(id)
		return i == 0 or s.stars_for(order[i - 1]) > 0
	for id in order.slice(0, order.find("greenvale_06")):
		s.record_result(id, 2)
	check(not unlocked.call("ashen_01"), "locked until greenvale_06 is won")
	s.record_result("greenvale_06", 1)
	check(unlocked.call("ashen_01"), "open after greenvale_06")
	check(not unlocked.call("ashen_02"), "ashen_02 waits for ashen_01")


func test_levels_are_volcanic_and_armour_heavy() -> void:
	for id in LEVELS:
		var lv: Dictionary = db().levels[id]
		eq(lv.world.biome, "ashen", "%s uses the ashen biome" % id)
		check(WorldBuilder.BIOMES.ashen.get("lava", false), "ashen biome has lava")
		var armoured := 0.0
		var total := 0.0
		for w in lv.waves:
			for g in w.groups:
				var e: Dictionary = db().enemies[g.enemy]
				var hp := float(e.health) * int(g.count)
				total += hp
				if float(e.armor) > 0.0:
					armoured += hp
		check(armoured / total >= 0.6, "%s: %.0f %% of enemy health is armoured" % [id, armoured / total * 100.0])
		for w in lv.waves:
			for g in w.groups:
				check(UnitModels.has_generated(g.enemy), "%s uses only existing enemy models (%s)" % [id, g.enemy])


func test_each_ashen_level_winnable_and_losable() -> void:
	for id in LEVELS:
		var sim := DataLoader.new_sim(db(), id)
		var won := BalanceBot.play(sim, BalanceBot.auto_plan(sim), true)
		eq(won.state, SimWorld.STATE_VICTORY, "%s: auto plan with abilities wins (%s)" % [id, won.wave_lives])
		var lost := BalanceBot.play(DataLoader.new_sim(db(), id), [], false)
		eq(lost.state, SimWorld.STATE_DEFEAT, "%s: no defence loses" % id)


func test_ashen_world_has_lava_and_no_birds() -> void:
	var lv: Dictionary = db().levels["ashen_01"]
	var wb := WorldBuilder.new()
	var world := wb.build(lv, TerrainField.new(lv))
	check(world.find_child("Lava", true, false) != null, "lava flow instead of water")
	check(world.find_child("Water", true, false) == null, "no water")
	check(world.find_child("Birds", true, false) == null, "no birds over the ash")
	check(world.find_child("GrassTufts", true, false) == null, "no grass tufts")
	world.free()
