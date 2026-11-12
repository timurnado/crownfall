class_name TestBase
extends RefCounted

var fails := PackedStringArray()
static var _db: Dictionary


func db() -> Dictionary:
	if _db.is_empty():
		_db = DataLoader.load_all()
	return _db


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails.append(msg)


func eq(a: Variant, b: Variant, msg := "") -> void:
	if a != b:
		fails.append("%s expected %s, got %s" % [msg, b, a])


func near(a: float, b: float, msg := "", tol := 0.01) -> void:
	if absf(a - b) > tol:
		fails.append("%s expected ~%s, got %s" % [msg, b, a])


## A tiny one-route level for rule tests, independent of shipped balance.
func mini_sim(waves := [], gold := 1000) -> SimWorld:
	var level := {
		"start_gold": gold, "lives": 10, "towers": db().towers.keys(), "abilities": db().abilities.keys(),
		"routes": {"r": {"points": [[0, 0], [40, 0]]}, "air": {"points": [[0, 0], [40, 0]], "air": true}},
		"build_slots": [[10, 4], [20, 4], [30, 4]],
		"waves": waves if not waves.is_empty() else [{"groups": [{"enemy": "goblin_runner", "count": 1, "interval": 1, "route": "r"}]}, {"groups": [{"enemy": "goblin_runner", "count": 1, "interval": 1, "route": "r"}]}],
	}
	return SimWorld.new(level, db().towers, db().enemies, db().abilities, db().economy, 1)


func run(sim: SimWorld, seconds: float) -> void:
	for i in int(seconds * 30.0):
		sim.step(1.0 / 30.0)
