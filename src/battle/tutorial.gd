class_name Tutorial
extends Node
## First-play hints. Each hint shows once (remembered in save.seen_hints),
## one at a time, and closes by itself when the player does the thing it asks.

const SUGGESTED_SLOT := 11  # next to the junction, covers both roads

var battle: Battle
var _current := ""
var _pulse := 0.0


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


func _show(key: String) -> void:
	if _current == key:
		return
	_current = key
	battle.hud.show_hint(tr("hint." + key))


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
	if _current == "slot" and sim.slots.size() > SUGGESTED_SLOT:
		_pulse -= delta
		if _pulse <= 0.0:
			_pulse = 1.1
			battle.view.ring(battle.view.slot_world_pos(SUGGESTED_SLOT) + Vector3(0, 0.7, 0), 3.4, Color(1.0, 0.85, 0.35), 1.0)


func _next_hint(sim: SimWorld) -> String:
	var building := sim.state == SimWorld.STATE_BUILD
	if building and sim.towers.is_empty() and battle._slot < 0 and not _seen("slot"):
		return "slot"
	if battle._slot >= 0 and not sim.towers.has(battle._slot) and not _seen("build"):
		return "build"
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
		"slot": return battle._slot >= 0
		"build": return not sim.towers.is_empty()
		"start": return sim.state == SimWorld.STATE_WAVE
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
		if sim.routes[g.route].is_air:
			return true
	return false
