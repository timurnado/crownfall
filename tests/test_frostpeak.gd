extends TestBase
## Frostpeak: three snowy mountain levels after the Ashen Lands (one open field),
## waves leaning on what frost cannot stop.

const LEVELS := ["frostpeak_01", "frostpeak_02", "frostpeak_03"]


func test_region_follows_ashen_and_unlocks_after_ashen_03() -> void:
	var order := []
	var frost: Dictionary = {}
	for region in db().campaign.regions:
		order.append_array(region.levels)
		if region.id == "frostpeak":
			frost = region
	eq(frost.get("levels", []), LEVELS, "frostpeak lists its three levels")
	check(not frost.get("locked", false), "frostpeak is open")
	eq(order.find("frostpeak_01"), order.find("ashen_03") + 1, "frostpeak_01 comes right after ashen_03")
	var p := "user://test_frostpeak_unlock.json"
	for f in [p, p + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	var s := SaveGame.new(p)
	var unlocked := func(id: String) -> bool:
		var i := order.find(id)
		return i == 0 or s.stars_for(order[i - 1]) > 0
	for id in order.slice(0, order.find("ashen_03")):
		s.record_result(id, 2)
	check(not unlocked.call("frostpeak_01"), "locked until ashen_03 is won")
	s.record_result("ashen_03", 1)
	check(unlocked.call("frostpeak_01"), "open after ashen_03")
	check(not unlocked.call("frostpeak_02"), "frostpeak_02 waits for frostpeak_01")


func test_one_open_field_and_frost_cannot_carry_the_waves() -> void:
	var modes := []
	for id in LEVELS:
		var lv: Dictionary = db().levels[id]
		eq(lv.world.biome, "frostpeak", "%s uses the frostpeak biome" % id)
		modes.append(lv.get("mode", "road"))
		# a good share of the enemy health ignores slows or flies over the roads
		var hardy := 0.0
		var total := 0.0
		for w in lv.waves:
			for g in w.groups:
				var e: Dictionary = db().enemies[g.enemy]
				var hp := float(e.health) * int(g.count)
				total += hp
				if e.get("slow_immune", false) or e.get("flying", false) or float(e.get("regen", 0.0)) > 0.0:
					hardy += hp
				check(UnitModels.has_generated(g.enemy), "%s uses only existing enemy models (%s)" % [id, g.enemy])
		check(hardy / total >= 0.3, "%s: %.0f %% of enemy health is slow-immune, flying or regenerating" % [id, hardy / total * 100.0])
	eq(modes.count("open_field"), 1, "exactly one open-field level")
	var last: Array = db().levels["frostpeak_03"].waves
	check(last[last.size() - 1].get("boss", false), "the region ends with a boss wave")


func test_each_frostpeak_level_winnable_and_losable() -> void:
	for id in LEVELS:
		var sim := DataLoader.new_sim(db(), id)
		var won := BalanceBot.play(sim, BalanceBot.auto_plan(sim), true)
		eq(won.state, SimWorld.STATE_VICTORY, "%s: auto plan with abilities wins (%s)" % [id, won.wave_lives])
		var lost := BalanceBot.play(DataLoader.new_sim(db(), id), [], false)
		eq(lost.state, SimWorld.STATE_DEFEAT, "%s: no defence loses" % id)


func test_snowy_world_has_ice_snowfall_and_no_birds() -> void:
	check(float(WorldBuilder.BIOMES.frostpeak.get("snow", 0.0)) > 0.0, "snow settles on rocks, roofs and crowns")
	for id in ["frostpeak_01", "frostpeak_02"]:
		var lv: Dictionary = db().levels[id]
		var wb := WorldBuilder.new()
		var world := wb.build(lv, TerrainField.new(lv))
		check(world.find_child("Snowfall", true, false) != null, "%s: snow falls" % id)
		check(world.find_child("Birds", true, false) == null, "%s: no birds" % id)
		check(world.find_child("GrassTufts", true, false) == null, "%s: no grass tufts in the snow" % id)
		var water := world.find_child("Water", true, false) as MeshInstance3D
		if water:
			var m := (water.mesh as PlaneMesh).material as ShaderMaterial
			eq(m.get_shader_parameter("frozen"), 1.0, "%s: the river is frozen" % id)
		world.free()
