class_name SimTower
extends RefCounted

const TARGET_MODES := ["first", "last", "strong", "close"]

var slot: int
var type_id: String
var def: Dictionary
var level := 0       # tier index; a chosen branch is the tier after the last of `levels`
var branch := ""     # id in def.branches once chosen ("" before, or for towers without branches)
var pos := Vector2.ZERO
var cooldown := 0.0
var invested := 0
var target_mode := "first"
var suppress_factor := 0.0
var suppress_time := 0.0
var freeze_time := 0.0  # iced over by a breath (enemy def `breath`): does not shoot
var target_uid := -1  # last target, for the view to aim at


func stats() -> Dictionary:
	return def.branches[branch] if branch != "" else def.levels[level]


func projectile() -> String:
	return String(stats().get("projectile", def.projectile))


## Ids of the branches this tower offers (empty if it has none).
func branch_ids() -> Array:
	return def.get("branches", {}).keys()


## True when the next upgrade is a choice between branches.
func needs_branch() -> bool:
	return branch == "" and def.has("branches") and level == def.levels.size() - 1


func can_upgrade() -> bool:
	return level + 1 < def.levels.size() or needs_branch()


func upgrade_cost(branch_id := "") -> int:
	if level + 1 < def.levels.size():
		return int(def.levels[level + 1].cost)
	if needs_branch():
		var id: String = branch_id if branch_id != "" else String(branch_ids()[0])
		return int(def.branches[id].cost) if def.branches.has(id) else 0
	return 0
