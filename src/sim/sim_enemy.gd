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
var jitter := Vector2.ZERO  # open field: a fixed offset instead (stays put when the path turns back)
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
var emerge_time := 0.0   # still rising at its spawn point (does not walk)
var quench_stacks := 0   # frost hits cooling the crust (enemy def `quench`)
var quench_time := 0.0
var quench_floor_time := 0.0  # Frost Nova: armour held at the floor
var splits_done := 0     # how many of def.split.at have been crossed
var aura_time := 0.0     # heat aura after a split
var land_time := 0.0     # def.landing: seconds left on the ground (flying is false meanwhile)
var landed := false      # def.landing: has already come down once


## Armour after quenching (see enemies.json `quench`).
func armor() -> float:
	var base := float(def.armor)
	if not def.has("quench"):
		return base
	var q: Dictionary = def.quench
	var fl := minf(base, float(q.floor))
	if quench_floor_time > 0.0:
		return fl
	return maxf(fl, base - float(q.per_hit) * quench_stacks)


func quenched() -> bool:
	return quench_floor_time > 0.0 or (quench_time > 0.0 and quench_stacks > 0)


func progress() -> float:
	return dist / route.length


## The point on the route's centre line (pos without the sideways offset).
func centre() -> Vector2:
	return route.position_at(dist)
