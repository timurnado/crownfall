extends Node
## Screenshots of the Ancient Dragon in Frostpeak 3 (intro card, the dive in,
## frost breath and an iced tower, the landing, death) and checks that each
## moment happens in the real battle scene. Uses its own save file, never the player's.
##   godot --path . --resolution 1280x720 res://tools/dragon_scene.tscn -- out=/tmp/dragon

const BOSS := "ancient_dragon"

var out := "/tmp/dragon"
var battle: Battle
var log_lines := PackedStringArray()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	var path := "user://dragon_scene_save.json"
	for f in [path, path + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	Game.save = SaveGame.new(path)
	for k in ["slot", "build", "start", "upgrade", "air", "ability", "boss"]:
		Game.save.data.seen_hints[k] = true
	for id in Game.db.enemies:
		if id != BOSS:
			Game.save.data.seen_enemies[id] = true
	battle = Battle.new("frostpeak_03")
	add_child(battle)
	await _frames(6)
	var sim := battle.sim
	sim.wave_index = sim.wave_count() - 2
	sim.gold = 6000
	# Towers along the dragon's line: the three slots nearest its middle.
	var g: Dictionary = sim.level.waves[-1].groups.filter(func(x): return x.enemy == BOSS)[0]
	var line: SimRoute = sim.routes[g.route]
	var mid := line.position_at(line.length * 0.45)
	var order := range(sim.slots.size())
	order.sort_custom(func(a, b): return sim.slots[a].distance_to(mid) < sim.slots[b].distance_to(mid))
	for i in 4:
		sim.build_tower(order[i], ["ballista", "cannon", "archer", "arcane"][i])
	await _frames(10)
	await _shot("01_intro_card")
	battle.cam.jump_to(line.position_at(0.0).lerp(line.position_at(line.length), 0.12))
	battle.cam.zoom_by(0.3)
	battle.start_wave()
	var boss: SimEnemy = null
	while boss == null:
		await get_tree().process_frame
		for e in sim.enemies:
			if e.type_id == BOSS:
				boss = e
	boss.skill_timer = 99.0  # breath on cue below
	_expect(boss.flying, "the dragon flies in")
	await _wait(0.9)
	await _shot("02_dive")
	await _wait(1.6)
	await _shot("03_dive_low")
	# Fly it over the towers and let it breathe.
	var best := 0.0
	var best_d := INF
	var d := 0.0
	while d < line.length:
		boss.dist = d
		sim._place(boss)
		var dd := boss.pos.distance_to(sim.slots[order[0]])
		if dd < best_d:
			best_d = dd
			best = d
		d += 0.5
	boss.dist = maxf(0.0, best - 6.0)
	sim._place(boss)
	battle.cam.jump_to(sim.slots[order[0]])
	await _wait(1.5)
	boss.skill_timer = 0.0
	await _wait(0.25)
	var iced := sim.towers.values().filter(func(t): return t.freeze_time > 0.0)
	_expect(iced.size() == 1, "one tower iced by the breath")
	await _shot("04_breath")
	await _wait(1.0)
	await _shot("05_iced_tower")
	boss.skill_timer = 99.0
	sim.damage_enemy(boss, boss.max_health * 0.55, "true")
	await _wait(0.3)
	_expect(not boss.flying and boss.land_time > 0.0, "lands below half health")
	await _shot("06_landing")
	await _wait(1.6)
	await _shot("07_landed")
	var cannon_hit := false
	for i in 60:
		await get_tree().process_frame
		if boss.health < boss.max_health * 0.45 - 1.0:
			cannon_hit = true
	_expect(cannon_hit, "towers keep hitting it on the ground")
	await _wait(maxf(0.0, boss.land_time) + 1.0)
	_expect(boss.flying, "takes off again")
	await _shot("08_take_off")
	sim.damage_enemy(boss, boss.max_health, "true")
	await _wait(0.25)
	_expect(not boss.alive, "dragon dead")
	await _shot("09_death")
	await _wait(1.0)
	await _shot("10_after_death")
	print("\n".join(log_lines))
	for f in [path, path + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	get_tree().quit()


func _expect(cond: bool, what: String) -> void:
	log_lines.append(("PASS  " if cond else "FAIL  ") + what)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot_name])
