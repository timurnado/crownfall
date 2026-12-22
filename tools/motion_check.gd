extends Node
## Motion smoothness: the sim steps 30 times a second, the screen draws 60 (or
## 120). Records how far every projectile and walking enemy is drawn to move per
## frame; even motion has nearly equal steps, stepped motion alternates 0 and 2x.
##   godot --headless --path . --fixed-fps 60 res://tools/motion_check.tscn [-- speed=1]
## Reports the share of frames in which each stood still and the spread (std /
## mean) of the steps.

var battle: Battle
var _last := {}
var _steps := {"projectile": [], "enemy": []}
var _frames := 0


func _ready() -> void:
	var speed := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("speed="):
			speed = int(a.substr(6))
	Game.save = SaveGame.new("user://motion_check_save.json")
	for id in Game.db.enemies:
		Game.save.data.seen_enemies[id] = true
	battle = Battle.new("greenvale_01")
	battle.record_achievements = false
	add_child(battle)
	battle.speed = speed
	battle.sim.gold = 5000
	for s in [[11, "archer"], [9, "ballista"], [10, "cannon"], [8, "frost"]]:
		battle.sim.build_tower(s[0], s[1])
	battle.start_wave()


func _process(_delta: float) -> void:
	_frames += 1
	if _frames < 120:
		return
	var now := {}
	for uid in battle.view._projectiles:
		var r: Dictionary = battle.view._projectiles[uid]
		if battle.sim.projectiles.any(func(p): return p.uid == uid):
			now["p%d" % uid] = Vector2(r.pos.x, r.pos.z)
	for e in battle.sim.enemies:
		if battle.view._enemies.has(e.uid) and e.slow_time <= 0.0 and e.freeze_time <= 0.0:
			var q: Vector3 = battle.view._enemies[e.uid].pos
			now["e%d" % e.uid] = Vector2(q.x, q.z)
	for key in now:
		if _last.has(key):
			_steps["projectile" if key[0] == "p" else "enemy"].append([key, now[key].distance_to(_last[key])])
	_last = now
	if _frames >= 1500 or battle._ended:
		_report()


func _report() -> void:
	set_process(false)
	var ok := true
	for kind in _steps:
		var by_key := {}
		for s in _steps[kind]:
			if not by_key.has(s[0]):
				by_key[s[0]] = []
			by_key[s[0]].append(s[1])
		var still := 0
		var total := 0
		var spread := 0.0
		var n := 0
		for key in by_key:
			var v: Array = by_key[key].slice(2)
			if v.size() < 6:
				continue
			var mean := 0.0
			for x in v:
				mean += x / v.size()
				total += 1
			var dev := 0.0
			for x in v:
				dev += (x - mean) * (x - mean) / v.size()
				if x < mean * 0.1:
					still += 1
			spread += sqrt(dev) / maxf(mean, 0.0001)
			n += 1
		var share := 100.0 * still / maxi(total, 1)
		print("%s: %d tracked, standing still in %.1f %% of frames, step spread %.2f" % [kind, n, share, spread / maxi(n, 1)])
		ok = ok and n > 0 and share < 3.0
	print("PASS" if ok else "FAIL: stepped motion")
	get_tree().quit(0 if ok else 1)
