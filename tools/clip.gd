extends Node
## A few seconds of close-up battle for judging animation, frame by frame
## (frame 100: upgrade of slot 10, frame 150: sale of slot `sell`, default 7):
##   xvfb-run -a godot --path . --resolution 960x540 --fixed-fps 30 --write-movie /tmp/clip.avi res://tools/clip.tscn [-- frames=240]

var battle: Battle
var _n := 0
var _frames := 240
var _sell := 7
var _leak := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("frames="):
			_frames = int(a.substr(7))
		if a.begins_with("sell="):  # the slot sold at frame 150 (10: the one in view)
			_sell = int(a.substr(5))
		if a == "leak=1":  # frame 60: what a leak does (red edges, shake)
			_leak = true
	Game.save = SaveGame.new("user://clip_save.json")
	for id in Game.db.enemies:
		Game.save.data.seen_enemies[id] = true
	for k in ["slot", "build", "start", "upgrade", "air", "ability", "boss", "field"]:
		Game.save.data.seen_hints[k] = true
	battle = Battle.new("greenvale_01")
	battle.record_achievements = false
	add_child(battle)
	battle.sim.gold = 9000
	for s in [[11, "archer"], [9, "ballista"], [10, "cannon"], [8, "frost"], [7, "cannon"]]:
		battle.sim.build_tower(s[0], s[1])
	var r: SimRoute = battle.field.ground_routes[0]
	var near := r.position_at(0.0)
	var best := INF
	var at := 0.0
	var d := 0.0
	while d < r.length:
		var q := r.position_at(d).distance_to(battle.sim.towers[10].pos)
		if q < best:
			best = q
			near = r.position_at(d)
			at = d
		d += 1.0
	battle.sim.start_wave()
	for i in 14:
		battle.sim.spawn_enemy(["goblin_runner", "orc_guard", "goblin_archer", "cursed_beast"][i % 4], r.id, maxf(0.0, at - 12.0 - i * 1.6))
	battle.cam.zoom_by(0.45)
	battle.cam.jump_to(near)


func _process(_delta: float) -> void:
	_n += 1
	if _n == 60 and _leak:
		battle.hud.hurt()
		battle.cam.shake(0.5, 0.35)
	if _n == 100:
		battle.sim.upgrade_tower(10)
	if _n == 150:
		battle.sim.sell_tower(_sell)
	if _n >= _frames:
		get_tree().quit()
