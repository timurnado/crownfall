class_name SimEnemy
extends RefCounted
## Runtime state of one enemy. Pure data; SimWorld owns all behaviour.

var uid: int
var type_id: String
var def: Dictionary
var route: SimRoute
var dist := 0.0
var pos := Vector2.ZERO
var lateral := 0.0  # sideways offset from the route centre line, so groups do not stack
var health: float
var max_health: float
var shield := 0.0
var max_shield := 0.0
var flying := false
var alive := true
var slow_factor := 0.0
var slow_time := 0.0
var freeze_time := 0.0
var poison_dps := 0.0
var poison_time := 0.0
var burn_dps := 0.0    # fire damage over time (Fire Bomb): ignores armour, does not stop regeneration
var burn_time := 0.0
var haste := 0.0
var haste_time := 0.0
var skill_timer := 0.0


func progress() -> float:
	return dist / route.length
