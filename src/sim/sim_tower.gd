class_name SimTower
extends RefCounted

const TARGET_MODES := ["first", "last", "strong", "close"]

var slot: int
var type_id: String
var def: Dictionary
var level := 0
var pos := Vector2.ZERO
var cooldown := 0.0
var invested := 0
var target_mode := "first"
var suppress_factor := 0.0
var suppress_time := 0.0
var target_uid := -1  # last target, for the view to aim at


func stats() -> Dictionary:
	return def.levels[level]


func can_upgrade() -> bool:
	return level + 1 < def.levels.size()


func upgrade_cost() -> int:
	return int(def.levels[level + 1].cost) if can_upgrade() else 0
