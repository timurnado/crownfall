class_name EnemyIntro
extends Node
## Before a wave that brings an enemy type the player has not met yet, shows a
## card with a turning 3D portrait, what the enemy does and what counters it.
## Seen types are remembered in save.seen_enemies.

var battle: Battle
var _card: PanelContainer
var _queue: Array[String] = []
var _shown := ""
var _checked_wave := -2


func _init(b: Battle) -> void:
	battle = b


func _seen() -> Dictionary:
	if not Game.save.data.has("seen_enemies"):
		Game.save.data.seen_enemies = {}
	return Game.save.data.seen_enemies


func _process(_delta: float) -> void:
	var sim := battle.sim
	if sim.state == SimWorld.STATE_WAVE and not _shown.is_empty():
		_close(true)
	if sim.state != SimWorld.STATE_BUILD or _checked_wave == sim.wave_index:
		return
	_checked_wave = sim.wave_index
	var i := sim.wave_index + 1
	if i >= sim.wave_count():
		return
	for g in sim.level.waves[i].groups:
		if not _seen().has(g.enemy) and g.enemy not in _queue:
			_queue.append(g.enemy)
	_next()


func _next() -> void:
	if _queue.is_empty() or not _shown.is_empty():
		return
	_show(_queue.pop_front())


func _show(id: String) -> void:
	_shown = id
	var def: Dictionary = Game.db.enemies[id]
	var boss: bool = def.get("boss", false)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiKit.box(Color(0.06, 0.06, 0.07, 0.92), 14, Color(UiKit.RED if boss else UiKit.GOLD, 0.7), 14))
	var row := UiKit.hbox(14)
	_card.add_child(row)
	row.add_child(_portrait(id))
	var col := UiKit.vbox(6)
	var w := 300.0 if UiKit.compact() else 340.0
	row.add_child(col)
	col.add_child(UiKit.label((tr("intro.boss") if boss else tr("intro.new_enemy")).to_upper(), 14, UiKit.RED if boss else UiKit.DIM))
	col.add_child(UiKit.label(tr(def.name_key), 24, UiKit.GOLD))
	var desc := UiKit.label(tr("enemy.%s.desc" % id), 16)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = w
	col.add_child(desc)
	var counter := UiKit.label("%s: %s" % [tr("intro.counter"), tr("enemy.%s.counter" % id)], 15, UiKit.GREEN)
	counter.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	counter.custom_minimum_size.x = w
	col.add_child(counter)
	var ok := UiKit.button(tr("hint.got_it"), Vector2(130, 46), true)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_END
	ok.pressed.connect(func(): Game.sfx_tap(); _close(true))
	col.add_child(ok)
	battle.hud.add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE)
	var ins := UiKit.safe_insets()
	_card.offset_left = 16 + ins.x
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.modulate.a = 0.0
	_card.position.x -= 40
	var tw := _card.create_tween().set_parallel()
	tw.tween_property(_card, "modulate:a", 1.0, 0.25)
	tw.tween_property(_card, "position:x", _card.position.x + 40, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _close(mark: bool) -> void:
	if _shown.is_empty():
		return
	if mark:
		_seen()[_shown] = true
		Game.save.save_file()
	_shown = ""
	if is_instance_valid(_card):
		_card.queue_free()
	if battle.sim.state == SimWorld.STATE_BUILD:
		_next()
	else:
		for id in _queue:
			_seen()[id] = true
		_queue.clear()
		Game.save.save_file()


## A small turning 3D view of the enemy model in its own world.
func _portrait(id: String) -> SubViewportContainer:
	var box := SubViewportContainer.new()
	box.custom_minimum_size = Vector2(130, 160)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.stretch = true
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := SubViewport.new()
	vp.size = Vector2i(130, 160)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	box.add_child(vp)
	var h := UnitModels.height(id)
	var pivot := Node3D.new()
	vp.add_child(pivot)
	var mi := MeshInstance3D.new()
	mi.mesh = UnitModels.mesh(id)
	if id in UnitModels.GLOWS:
		mi.material_override = UnitBatch.material_for(id)  # lava cracks glow in the card too
	pivot.add_child(mi)
	var cam := Camera3D.new()
	cam.fov = 30.0
	# Framed by the model's bounds: wide ones (the dragon's wings) get a longer
	# shot, centred on the body; the card turns it, so depth counts as width.
	var box3 := mi.mesh.get_aabb()
	var span := maxf(h, maxf(box3.size.x, box3.size.z) * 0.62)
	var dist := maxf(span, 1.4) * 2.9
	var mid := box3.get_center()
	mi.position = Vector3(-mid.x, 0, -mid.z)  # turns about its own middle
	cam.look_at_from_position(Vector3(0, h * 0.62 + span * 0.25, dist), Vector3(0, box3.position.y + box3.size.y * 0.5, 0))
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 35, 0)
	sun.light_energy = 1.6
	vp.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.6)
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	pivot.rotation.y = -0.6
	var tw := pivot.create_tween().set_loops()
	tw.tween_property(pivot, "rotation:y", 0.6, 2.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(pivot, "rotation:y", -0.6, 2.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return box
