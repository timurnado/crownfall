class_name Tutorial
extends Node
## First-play hints. Each hint shows once (remembered in save.seen_hints),
## one at a time, and closes by itself when the player does the thing it asks.

const SUGGESTED_SLOT := 11  # next to the junction, covers both roads

var battle: Battle
var _current := ""
var _pulse := 0.0
var _tour_step := 0


func _init(b: Battle) -> void:
	battle = b


func _seen(key: String) -> bool:
	return Game.save.data.get("seen_hints", {}).has(key)


func _mark(key: String) -> void:
	if not Game.save.data.has("seen_hints"):
		Game.save.data.seen_hints = {}
	Game.save.data.seen_hints[key] = true
	Game.save.save_file()


func dismiss() -> void:
	if _current.is_empty():
		return
	_mark(_current)
	_current = ""
	battle.hud.hide_hint()
	battle.hud.hide_ability_tour()


# ------------------------------------------------------------------ ability tour

## First meadow, before the first wave: one balloon per ability button (what it
## does, when to use it, its recharge). Next steps through, Skip ends it; either
## way it is remembered (seen_hints.abilities) and never shown again.
func _tour_ids() -> Array:
	return battle.sim.level.get("abilities", [])


func tour_text(id: String) -> String:
	return AbilityTour.fill(id, tr("tour." + id), battle.sim.ability_defs[id])


func _show_tour_step() -> void:
	var ids := _tour_ids()
	if _tour_step >= ids.size():
		dismiss()
		return
	battle.hud.hide_hint()
	battle.hud.show_ability_tour(ids[_tour_step], tour_text(ids[_tour_step]), _tour_step, ids.size())


func tour_next() -> void:
	if _current != "abilities":
		return
	_tour_step += 1
	_show_tour_step()


func tour_skip() -> void:
	if _current == "abilities":
		dismiss()


func _show(key: String) -> void:
	if _current == key:
		return
	_current = key
	if key == "abilities":
		_tour_step = 0
		_show_tour_step()
		return
	# open fields have their own wording where the road one would not fit
	var text_key := "hint.%s_field" % key if battle.sim.maze and key in ["start"] else "hint." + key
	battle.hud.show_hint(tr(text_key))


func _process(delta: float) -> void:
	var sim := battle.sim
	if battle.paused or battle._ended or battle._targeting != "":
		return
	# One message at a time: wait while a new-enemy card is open.
	var intro := battle.get_node_or_null("EnemyIntro")
	if intro and not String(intro._shown).is_empty():
		if not _current.is_empty():
			battle.hud.hide_hint()
			_current = ""
		return
	var want := _next_hint(sim)
	# Close the open hint once its job is done.
	if not _current.is_empty() and _done(_current, sim):
		dismiss()
	if _current.is_empty() and not want.is_empty():
		_show(want)
	if _current in ["slot", "field"] and sim.slots.size() > SUGGESTED_SLOT:
		_pulse -= delta
		if _pulse <= 0.0:
			_pulse = 1.1
			var at := _suggested(sim)
			battle.view.ring(battle.view.slot_world_pos(at) + Vector3(0, 0.7, 0), 3.4 if sim.maze == null else 2.2, Color(1.0, 0.85, 0.35), 1.0)


## Where the first-tower hint points: on a road level a plot by the junction;
## on an open field the free cell beside the middle of the enemies' walk.
func _suggested(sim: SimWorld) -> int:
	if sim.maze == null:
		return SUGGESTED_SLOT
	var r: SimRoute = sim.routes[sim.maze.spawns.keys()[0]]
	var mid := r.position_at(r.length * 0.45)
	var dir := r.direction_at(r.length * 0.45)
	for k in [1.0, -1.0, 2.0, -2.0]:
		var c := sim.maze.cell_at(mid + dir.orthogonal() * sim.maze.cell * k)
		if c >= 0 and sim.block_reason(c) == "":
			return c
	return maxi(0, sim.maze.cell_at(mid))


func _next_hint(sim: SimWorld) -> String:
	var building := sim.state == SimWorld.STATE_BUILD
	if building and sim.towers.is_empty() and battle._slot < 0 and sim.maze and not _seen("field"):
		return "field"
	if building and sim.towers.is_empty() and battle._slot < 0 and sim.maze == null and not _seen("slot"):
		return "slot"
	if battle._slot >= 0 and not sim.towers.has(battle._slot) and not _seen("build"):
		return "build"
	if building and sim.wave_index < 0 and not sim.towers.is_empty() and battle._slot < 0 and not _seen("abilities") and battle.level_id == Game.level_order()[0] and not _tour_ids().is_empty():
		return "abilities"
	if building and sim.wave_index < 0 and not sim.towers.is_empty() and battle._slot < 0 and not _seen("start"):
		return "start"
	if building and sim.wave_index == 0 and not _seen("upgrade"):
		return "upgrade"
	if building and _next_wave_has(sim, "air") and not _seen("air"):
		return "air"
	if sim.state == SimWorld.STATE_WAVE and sim.wave_index >= 1 and not _seen("ability"):
		return "ability"
	if building and _next_wave_has(sim, "boss") and not _seen("boss"):
		return "boss"
	return ""


func _done(key: String, sim: SimWorld) -> bool:
	match key:
		"slot", "field": return battle._slot >= 0
		"build": return not sim.towers.is_empty()
		"start": return sim.state == SimWorld.STATE_WAVE
		"abilities": return sim.state == SimWorld.STATE_WAVE  # started the wave instead: seen
		"upgrade": return sim.state == SimWorld.STATE_WAVE or _any_upgraded(sim)
		"air", "boss": return sim.state == SimWorld.STATE_WAVE
		"ability":
			for id in sim.ability_cooldowns:
				if sim.ability_cooldowns[id] > 0.0:
					return true
			return false
	return false


func _any_upgraded(sim: SimWorld) -> bool:
	for slot in sim.towers:
		if sim.towers[slot].level > 0:
			return true
	return false


func _next_wave_has(sim: SimWorld, what: String) -> bool:
	var i := sim.wave_index + 1
	if i >= sim.wave_count():
		return false
	var wave: Dictionary = sim.level.waves[i]
	if what == "boss":
		return wave.get("boss", false)
	for g in wave.groups:
		if sim.group_is_air(g):
			return true
	return false
