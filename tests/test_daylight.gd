extends TestBase
## Time of day per level (world.time: day | morning | evening) and drifting
## cloud shadows (world.clouds, default per biome).


func test_every_level_has_a_known_time_and_some_vary() -> void:
	var times := {}
	for id in db().levels:
		var t: String = db().levels[id].world.get("time", "day")
		check(WorldBuilder.TIMES.has(t), "%s: known time of day (%s)" % [id, t])
		times[t] = int(times.get(t, 0)) + 1
	check(times.get("morning", 0) >= 2, "a few levels play in the morning (%d)" % times.get("morning", 0))
	check(times.get("evening", 0) >= 2, "a few in the evening (%d)" % times.get("evening", 0))
	check(times.get("day", 0) > times.size(), "most stay at midday")


func test_bad_time_or_clouds_fail_validation() -> void:
	var data := db().duplicate(true)
	data.levels.greenvale_01.world["time"] = "midnight"
	data.levels.greenvale_02.world["clouds"] = 0.9
	var errs := Array(DataLoader.validate(data))
	check(errs.any(func(e): return "greenvale_01" in e and "time" in e), "unknown time is an error")
	check(errs.any(func(e): return "greenvale_02" in e and "clouds" in e), "too dark clouds are an error")


func test_morning_and_evening_light_stays_readable() -> void:
	for biome_id in WorldBuilder.BIOMES:
		var biome: Dictionary = WorldBuilder.BIOMES[biome_id]
		var day := WorldBuilder.lit(biome, "day")
		eq(day.sun_rot, biome.sun_rot, "%s: midday is the biome's own light" % biome_id)
		for t in ["morning", "evening"]:
			var l := WorldBuilder.lit(biome, t)
			check(l.sun_rot.x > day.sun_rot.x, "%s %s: the sun is lower" % [biome_id, t])
			check(l.sun_rot.x <= -18.0, "%s %s: but high enough for short-ish shadows (%.0f)" % [biome_id, t, l.sun_rot.x])
			check(l.sun_energy >= day.sun_energy * 0.8, "%s %s: still bright enough to read the field" % [biome_id, t])
			var warm: Color = l.sun_color
			var warm_day: Color = day.sun_color
			check(warm.r - warm.b > warm_day.r - warm_day.b, "%s %s: warmer light" % [biome_id, t])
		check(biome.sun_rot == WorldBuilder.BIOMES[biome_id].sun_rot, "%s: the shared biome table is untouched" % biome_id)


func test_built_world_uses_the_level_light_and_clouds() -> void:
	for id in ["greenvale_01", "greenvale_02", "frostpeak_03"]:
		var lv: Dictionary = db().levels[id]
		var wb := WorldBuilder.new()
		var world := wb.build(lv, TerrainField.new(lv))
		var sun := world.find_child("Sun", true, false) as DirectionalLight3D
		var want := WorldBuilder.lit(WorldBuilder.BIOMES[lv.world.get("biome", "greenvale")], lv.world.get("time", "day"))
		check(sun.rotation_degrees.is_equal_approx(want.sun_rot), "%s: sun angle from its time of day" % id)
		var clouds := float(lv.world.get("clouds", WorldBuilder.BIOMES[lv.world.get("biome", "greenvale")].get("clouds", 0.0)))
		near(wb.clouds, clouds, "%s: cloud shadow strength" % id)
		check(wb.clouds > 0.0 and wb.clouds <= 0.4, "%s: clouds on but light (%.2f)" % [id, wb.clouds])
		world.free()
