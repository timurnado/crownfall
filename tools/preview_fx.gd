extends Node
## Dev tool: fires battle effects at a fixed spot and saves timed frames, so
## effects can be judged by eye without playing.
##   godot --path . res://tools/preview_fx.tscn -- out=/tmp/fx [level=greenvale_02] [branches=1]
## branches=1: mortar / fire bomb hits, the four tier-3 branch towers in battle,
## and the tower panel offering the branch choice.
## Frames: hits (cannon, frost, venom) at 0.08 / 0.25 / 0.6 s, a meteor in flight,
## arrows and bolts in flight, and the boss camera shake offset.

var out := "/tmp/fx"
var level := "greenvale_01"
var branches := false
var battle: Battle


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		if a.begins_with("level="):
			level = a.substr(6)
		if a == "branches=1":
			branches = true
	DirAccess.make_dir_recursive_absolute(out)
	battle = Battle.new(level)
	battle.record_achievements = false
	add_child(battle)
	await _frames(6)
	print("toast: ", battle.hud._toast.text)
	var r: SimRoute = battle.field.ground_routes[0]
	var c := r.position_at(r.length * 0.3)
	battle.cam.distance = 60.0
	battle.cam._target_distance = 60.0
	battle.cam.jump_to(c)
	await _frames(10)
	var side := Vector2(r.direction_at(r.length * 0.3).y, -r.direction_at(r.length * 0.3).x)
	var kinds := ["mortar", "fireball", "snipe"] if branches else ["shell", "frost", "vial"]
	for i in 3:
		battle.view._on_event({"t": "hit", "kind": kinds[i], "pos": r.position_at(r.length * 0.3 + (i - 1) * 12.0), "air": false, "splash": 3.0})
	for at in [0.08, 0.25, 0.6]:
		await _wait_until(at)
		await _shot("hits_%03d" % int(at * 100))
	if not branches:
		battle.view._on_event({"t": "ability", "id": "meteor", "pos": c})
		await get_tree().create_timer(0.55).timeout
		await _shot("meteor_055")
		await get_tree().create_timer(0.25).timeout
		await _shot("meteor_080")
	await get_tree().create_timer(0.8).timeout
	# Towers next to the road, enemies walking: arrows and bolts in flight.
	var sim := battle.sim
	var slots := []
	for i in battle.field.slots.size():
		slots.append(i)
	slots.sort_custom(func(a, b): return battle.field.slots[a].distance_to(c) < battle.field.slots[b].distance_to(c))
	sim.gold = 5000
	if branches:
		var picks := [["archer", "marksman"], ["archer", "volley"], ["cannon", "mortar"], ["cannon", "firebomb"]]
		for k in picks.size():
			sim.build_tower(slots[k], picks[k][0])
			sim.upgrade_tower(slots[k])
			sim.upgrade_tower(slots[k], picks[k][1])
		sim.build_tower(slots[4], "archer")
		sim.upgrade_tower(slots[4])
	else:
		sim.build_tower(slots[0], "archer")
		sim.build_tower(slots[1], "ballista")
		sim.build_tower(slots[2], "cannon")
		sim.build_tower(slots[3], "frost")
	var mix := ["warlord", "orc_guard", "stone_troll", "orc_guard", "dark_shaman", "goblin_runner", "cursed_beast",
		"orc_guard", "goblin_archer", "goblin_runner", "siege_brute", "goblin_runner"]
	for k in mix.size():
		var e := sim.spawn_enemy(mix[k], r.id, r.length * 0.3 - 26.0 + k * 3.2)
		e.max_health *= 20.0  # stay alive for the pictures
		e.health = e.max_health
	for k in 4:
		sim.spawn_enemy("harpy", "air", sim.routes["air"].length * (0.25 + k * 0.03))
	battle.start_wave()
	for i in 40:
		await get_tree().process_frame
		if battle.view._projectiles.size() >= 3:
			break
	await _shot("arrows")
	await get_tree().create_timer(1.6).timeout
	await _shot("battle")
	if branches:
		battle.select_slot(slots[4])
		await _frames(4)
		await _shot("panel_branch_choice")
		battle.deselect()
	# Boss arrival shake.
	battle.cam.shake(0.9, 0.7)
	await _frames(3)
	print("shake offset after 3 frames: %.2f, %.2f" % [battle.cam.camera.h_offset, battle.cam.camera.v_offset])
	await get_tree().create_timer(0.9).timeout
	print("shake offset after 0.9 s: %.2f, %.2f" % [battle.cam.camera.h_offset, battle.cam.camera.v_offset])
	get_tree().quit()


var _t0 := -1.0

func _wait_until(sec: float) -> void:
	if _t0 < 0.0:
		_t0 = Time.get_ticks_msec() / 1000.0
	while Time.get_ticks_msec() / 1000.0 - _t0 < sec:
		await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot_name])
