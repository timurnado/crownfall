class_name Battle
extends Node3D
## Battle controller: owns the simulation clock and wires sim <-> view <-> HUD
## <-> input. All gameplay rules live in SimWorld; all rendering in BattleView.

signal finished  # player wants to leave (after result or from pause)

const DT := BattleView.SIM_STEP
const MAX_SPEED := 3  ## the speed button goes 1x, 2x, 3x, 1x
var max_steps_per_frame := 8

var level_id: String
var sim: SimWorld
var field: TerrainField
var view: BattleView
var cam: StrategyCamera
var hud: Hud
var sfx: Sfx
var achievements: Achievements
var record_achievements := true  # off in measurement tools that hand out debug gold
var input: BattleInput
var speed := 1
var paused := false

var _acc := 0.0
var _slot := -1
var _enemy_uid := -1
var _targeting := ""
var _ended := false
## Warm-up (BattleView.prewarm): a few frames that draw one of everything behind
## an opaque curtain before play starts, so no pipeline compiles in the battle.
const WARM_FRAMES := 3
static var prewarm_enabled := true  ## tools/hitch.gd warm=0 measures without it
var _warm_frames := 0
var _curtain: ColorRect
## The tower type built last, offered as a one-tap "Again" in the build menu.
var last_built := ""


## Daily challenge ({date, level, modifier}) or {} for a campaign battle.
var daily := {}


func _init(level := "greenvale_01", challenge := {}) -> void:
	level_id = level
	daily = challenge


func _ready() -> void:
	var level: Dictionary = Game.db.levels[level_id]
	sim = DailyChallenge.new_sim(Game.db, daily, randi()) if not daily.is_empty() else DataLoader.new_sim(Game.db, level_id, randi())
	sim.apply_perks(Game.db.get("perks", {}), Game.save.data.get("perks", {}))
	if record_achievements:
		achievements = Achievements.new(Game.db.get("achievements", {}), Game.save, Game.db.campaign.regions)
		achievements.tower_defs = Game.db.towers
		achievements.begin_battle(level_id)
	field = TerrainField.new(level)
	add_child(WorldBuilder.new().build(level, field))
	view = BattleView.new()
	add_child(view)
	view.setup(sim, field)
	cam = StrategyCamera.new()
	add_child(cam)
	cam.configure(level.world.get("camera", {}))
	sfx = Sfx.new()
	add_child(sfx)
	sfx.play_ambience(level.world.get("biome", "greenvale"))
	input = BattleInput.new()
	add_child(input)
	input.tap.connect(_on_tap)
	input.pan.connect(cam.pan_pixels)
	input.zoom.connect(cam.zoom_by)
	input.fling.connect(cam.fling)
	input.grab.connect(cam.stop_glide)
	input.rotate.connect(cam.rotate_by)
	input.double_tap.connect(_on_double_tap)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	layer.add_child(hud)
	hud.setup_abilities(sim.level.get("abilities", []))
	hud.set_wave_preview(sim)
	hud.start_wave.connect(start_wave)
	hud.build_chosen.connect(_on_build_chosen)
	hud.build_confirmed.connect(build_selected)
	hud.upgrade_pressed.connect(upgrade_selected)
	hud.sell_pressed.connect(sell_selected)
	hud.target_mode_pressed.connect(cycle_target_mode)
	hud.ability_pressed.connect(_on_ability_pressed)
	hud.targeting_cancelled.connect(func(): _set_targeting(""))
	hud.panel_closed.connect(deselect)
	hud.north_pressed.connect(cam.reset_north)
	hud.pause_pressed.connect(func(): set_paused(true))
	hud.resume_pressed.connect(func(): set_paused(false))
	hud.speed_pressed.connect(toggle_speed)
	hud.restart_pressed.connect(func():
		if daily.is_empty():
			get_parent().call_deferred("start_battle", level_id)
		else:
			get_parent().call_deferred("start_daily", daily))
	hud.quit_pressed.connect(func(): finished.emit())
	hud.next_pressed.connect(func(): get_parent().call_deferred("start_battle", Game.next_level(level_id)))
	var tutorial := Tutorial.new(self)
	tutorial.name = "Tutorial"
	add_child(tutorial)
	hud.hint_dismissed.connect(tutorial.dismiss)
	hud.tour_next.connect(tutorial.tour_next)
	hud.tour_skip.connect(tutorial.tour_skip)
	var intro := EnemyIntro.new(self)
	intro.name = "EnemyIntro"
	add_child(intro)
	_curtain = ColorRect.new()
	_curtain.name = "Curtain"
	_curtain.color = Color(0.05, 0.06, 0.08)
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_curtain)
	if prewarm_enabled:
		view.prewarm(view.ground(cam.focus))
	_warm_frames = WARM_FRAMES
	speed = clampi(int(Game.save.data.settings.get("speed", 1)), 1, MAX_SPEED)
	Game.music.play("battle")
	_announce_new_tower()


func _process(delta: float) -> void:
	if _warm_frames > 0:
		_warm_frames -= 1
		if _warm_frames == 0:
			view.end_prewarm()
			_curtain.queue_free()  # a cut, like the menu -> battle swap (tools shoot early frames)
		return
	hud.set_heading(cam.turned())
	if not paused and not _ended:
		_acc += delta * speed
		var steps := 0
		while _acc >= DT and steps < max_steps_per_frame:
			if _acc < DT * 2.0 or steps == max_steps_per_frame - 1:
				view.snapshot()  # the last step of this frame: motion is drawn between it and the next
			sim.step(DT)
			_drain_events()
			_acc -= DT
			steps += 1
		if steps == max_steps_per_frame:
			_acc = 0.0  # never spiral if a frame was slow
	_drain_events()
	view.sync(delta, clampf(_acc / DT, 0.0, 1.0), speed)
	hud.refresh(sim, speed)
	if _enemy_uid >= 0:
		var e := sim.enemy_by_uid(_enemy_uid)
		if e == null:
			deselect()
		else:
			hud.update_enemy(e)
			view.show_range(view.enemy_world_pos(e), float(e.def.radius) + 0.6)
	if sim.maze and _slot >= 0 and not sim.towers.has(_slot):
		# enemies walk in and out of the cell and the maze changes: keep the verdict live
		var reason := sim.block_reason(_slot)
		if reason != _cell_reason:
			_cell_reason = reason
			view.show_cell(_slot, _chosen, reason == "")


func _notification(what: int) -> void:
	# Auto-pause when the app goes to the background (phone call, home button).
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if is_inside_tree() and not _ended and sim and sim.state == SimWorld.STATE_WAVE and OS.has_feature("mobile"):
			set_paused(true)


func _drain_events() -> void:
	for ev in sim.events:
		view._on_event(ev)
		_on_event(ev)  # records the result first, so region goals see this level's stars
		if achievements:
			for id in achievements.on_event(ev, sim):
				hud.achievement(tr(Game.db.achievements[id].name_key))
				sfx.play("wave_clear", -4.0)
			if ev.t in ["victory", "defeat"]:
				achievements.end_battle()
	sim.events.clear()


func _exit_tree() -> void:
	if achievements:
		achievements.end_battle()  # keeps the lifetime kill count when leaving mid-battle


func _on_event(ev: Dictionary) -> void:
	match ev.t:
		"wave_start":
			hud.toast(tr("hud.boss_wave") if ev.boss else tr("hud.wave_incoming") % (ev.index + 1), UiKit.RED if ev.boss else UiKit.GOLD)
			sfx.play("boss" if ev.boss else "wave_start")
			if ev.boss:
				Game.music.play("boss")
		"wave_clear":
			hud.toast(tr("hud.wave_cleared") % ev.bonus)
			hud.set_wave_preview(sim)
			sfx.play("wave_clear")
		"shot": sfx.play("shot_" + ev.kind, -6.0)
		"hit":
			if ev.kind == "shell":
				sfx.play("hit_shell", -3.0)
		"spawn":
			var e: SimEnemy = sim.enemy_by_uid(ev.uid)
			if e and e.def.get("boss", false):
				cam.shake(0.9, 0.7)
		"death":
			sfx.play("death", -8.0, 0.15)
			if sim.enemy_defs[ev.type].get("boss", false):
				cam.shake(1.2, 1.1)
				sfx.play("meteor_impact")
		"split":
			cam.shake(0.6, 0.5)
			sfx.play("meteor_impact", -4.0)
		"breath": sfx.play("frost_nova", -3.0, 0.1)
		"land":
			cam.shake(0.8, 0.6)
			sfx.play("meteor_impact", -4.0)
			hud.toast(tr("hud.dragon_landed"), UiKit.GOLD)
		"leak":
			sfx.play("leak")
			if ev.lost > 0:
				hud.hurt()
				cam.shake(0.5, 0.35)
		"tower_built": sfx.play("build")
		"tower_upgraded": sfx.play("upgrade")
		"tower_sold": sfx.play("sell")
		"ability": sfx.play(ev.id)
		"strike":
			sfx.play("meteor_impact")
			cam.shake(0.8, 0.45)
		"victory":
			_ended = true
			if daily.is_empty():
				Game.save.record_result(level_id, ev.stars)
				hud.show_result(true, ev.stars, sim, Game.next_level(level_id) != "")
			else:
				# a daily win pays a Crown Shard (once a day), not stars on the level
				var paid := Game.save.record_daily(String(daily.date))
				hud.show_result(true, ev.stars, sim, false, tr("daily.shard_won") if paid else tr("daily.claimed_short"))
			Game.music.stop()
			sfx.play("victory")
		"defeat":
			_ended = true
			hud.show_result(false, 0, sim)
			Game.music.stop()
			sfx.play("defeat")


# ---------------------------------------------------------------- player intents

func start_wave() -> void:
	sim.start_wave()


func toggle_speed() -> void:
	speed = speed % MAX_SPEED + 1
	Game.save.data.settings.speed = speed
	Game.save.save_file()
	sfx.play("ui_tap")


func set_paused(value: bool) -> void:
	if _ended:
		return
	paused = value
	if paused:
		hud.show_pause()
	else:
		hud.hide_overlay()


func deselect() -> void:
	_slot = -1
	_enemy_uid = -1
	view.select_slot(-1)
	if sim.maze:
		view.hide_cell()
	view.show_range(Vector3.ZERO, 0.0)
	hud.close_panel()


func select_slot(slot: int) -> void:
	if sim.maze and not sim.towers.has(slot) and sim.block_reason(slot) == "fixed":
		deselect()
		hud.toast(_reason_text("fixed"), UiKit.RED)
		sfx.play("error")
		return
	deselect()
	_slot = slot
	view.select_slot(slot)
	sfx.play("ui_tap")
	if sim.towers.has(slot):
		view.show_range(view.slot_world_pos(slot), float(sim.towers[slot].stats().range))
		hud.show_tower(sim, slot)
	else:
		var again := SimWorld.again_choice(last_built, sim.level.towers)
		hud.show_build_menu(sim, again)
		if sim.maze:
			_show_cell(again)
		elif again != "":
			view.show_range(view.slot_world_pos(slot), float(sim.tower_defs[again].levels[0].range))


## Open field: ghost, ring and the walk it would make for the chosen cell, and a
## short warning when a tower cannot stand there.
var _chosen := ""
var _cell_reason := ""

func _show_cell(type_id: String) -> void:
	_chosen = type_id
	_cell_reason = sim.block_reason(_slot)
	view.show_cell(_slot, type_id, _cell_reason == "")
	if _cell_reason != "":
		hud.toast(_reason_text(_cell_reason), UiKit.RED)


func _reason_text(reason: String) -> String:
	return tr({"path": "hud.blocks_path", "occupied": "hud.cell_occupied"}.get(reason, "hud.cell_fixed"))


func _on_build_chosen(type_id: String) -> void:
	if _slot >= 0:
		if sim.maze:
			_show_cell(type_id)
		else:
			view.show_range(view.slot_world_pos(_slot), float(sim.tower_defs[type_id].levels[0].range))
		sfx.play("ui_tap")


func build_selected(type_id: String) -> void:
	if _slot >= 0 and sim.build_tower(_slot, type_id):
		last_built = type_id
		if sim.maze:
			view.hide_cell()
		_reselect_next_frame(_slot)
	else:
		sfx.play("error")
		if _slot >= 0 and sim.block_reason(_slot) != "":
			hud.toast(_reason_text(sim.block_reason(_slot)), UiKit.RED)


func upgrade_selected(branch := "") -> void:
	if _slot >= 0 and sim.upgrade_tower(_slot, branch):
		_reselect_next_frame(_slot)
	else:
		sfx.play("error")


## The tower panel after a build or upgrade opens on the next frame: the build
## (sim, flow field, tower model) and the new panel (a dozen controls, text
## shaping) each cost a few ms on a phone, together they missed a vsync.
## Skipped if the player chose something else in between.
func _reselect_next_frame(slot: int) -> void:
	hud.close_panel()
	view.show_range(Vector3.ZERO, 0.0)
	await get_tree().process_frame
	if _slot == slot and is_inside_tree() and sim.towers.has(slot) and not hud.panel_open():
		select_slot(slot)


func sell_selected() -> void:
	if _slot >= 0 and sim.sell_tower(_slot):
		deselect()


func cycle_target_mode() -> void:
	if _slot < 0 or not sim.towers.has(_slot):
		return
	var modes := SimTower.TARGET_MODES
	var t: SimTower = sim.towers[_slot]
	sim.set_target_mode(_slot, modes[(modes.find(t.target_mode) + 1) % modes.size()])
	hud.show_tower(sim, _slot)
	sfx.play("ui_tap")


func _on_ability_pressed(id: String) -> void:
	if not sim.can_cast(id):
		return
	if id == "barrier":
		sim.cast_ability(id, Vector2.ZERO)
	else:
		deselect()
		_set_targeting(id)


func _set_targeting(id: String) -> void:
	_targeting = id
	hud.set_targeting(id != "")
	if id != "":
		view.show_range(Vector3.ZERO, 0.0)


# ---------------------------------------------------------------- picking

func _on_double_tap(screen_pos: Vector2) -> void:
	if paused or _ended or _targeting != "":
		return
	# While placing towers a second quick tap is a selection, not a zoom.
	if _slot >= 0 or _enemy_uid >= 0 or sim.state == SimWorld.STATE_BUILD and sim.maze or tower_at(screen_pos) >= 0:
		_on_tap(screen_pos)
		return
	var ray := cam.screen_ray(screen_pos)
	var hit: Variant = field.raycast(ray[0], ray[1])
	if hit != null:
		cam.zoom_toward(Vector2(hit.x, hit.z))


func _on_tap(screen_pos: Vector2) -> void:
	if paused or _ended:
		return
	if _targeting != "":
		var ray := cam.screen_ray(screen_pos)
		var hit: Variant = field.raycast(ray[0], ray[1])
		if hit != null and sim.cast_ability(_targeting, Vector2(hit.x, hit.z)):
			_set_targeting("")
		return
	# Pick in screen space so targets stay easy to hit at any zoom level.
	var vp_scale := get_viewport().get_visible_rect().size.y / 720.0
	var best_slot := -1
	var best_d := 54.0 * vp_scale
	# A built tower is picked anywhere on it, foot to roof, and wins over
	# enemies walking past it.
	var tower := tower_at(screen_pos)
	if sim.maze:
		best_slot = tower
		var cell := _pick_cell(screen_pos)
		if best_slot < 0:
			best_slot = cell
		elif cell >= 0 and not sim.towers.has(cell):
			# an empty cell behind a tower's body: whichever centre the finger is
			# closer to, the cell's or the tower's (half its height up)
			var ground := cam.camera.unproject_position(view.slot_world_pos(cell))
			if ground.distance_to(screen_pos) < cam.camera.unproject_position(view.slot_world_pos(tower) + Vector3(0, _tower_h(tower) * 0.5, 0)).distance_to(screen_pos):
				best_slot = cell
				tower = -1
		best_d = 22.0 * vp_scale if best_slot >= 0 else best_d
	elif tower >= 0:
		best_slot = tower
		best_d = 0.0
	for i in (0 if sim.maze else field.slots.size()):
		var wp := view.slot_world_pos(i) + Vector3(0, 1.5, 0)
		if cam.camera.is_position_behind(wp):
			continue
		var d := cam.camera.unproject_position(wp).distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best_slot = i
	var best_enemy := -1
	var best_ed := 40.0 * vp_scale
	for e in sim.enemies:
		var wp := view.enemy_world_pos(e) + Vector3(0, UnitModels.height(e.type_id) * 0.5, 0)
		var d := cam.camera.unproject_position(wp).distance_to(screen_pos)
		if d < best_ed:
			best_ed = d
			best_enemy = e.uid
	if best_enemy >= 0 and tower < 0 and (best_slot < 0 or best_ed < best_d):
		deselect()
		_enemy_uid = best_enemy
		hud.show_enemy(sim, sim.enemy_by_uid(best_enemy))
	elif best_slot >= 0:
		if best_slot == _slot and hud.panel_open():
			return
		select_slot(best_slot)
	else:
		deselect()


## Open field: the meadow cell under the finger (any cell, so the player can
## see why a rock or a gate cell takes nothing), or -1 off the meadow.
func _pick_cell(screen_pos: Vector2) -> int:
	var ray := cam.screen_ray(screen_pos)
	var hit: Variant = field.raycast(ray[0], ray[1])
	if hit == null:
		return -1
	return sim.maze.cell_at(Vector2(hit.x, hit.z))


## Model heights of the towers in metres at tier 1 (TowerKit); each tier adds a little.
const TOWER_HEIGHT := {"archer": 7.5, "ballista": 4.5, "cannon": 4.2, "frost": 8.0, "arcane": 8.5, "venom": 7.0}


## The built tower under the finger, or -1. Each tower is a screen-space
## capsule from its foot to its roof, as wide as the tower, so the body, the top
## and the base all pick it at any zoom and camera angle; the nearest wins.
func tower_at(screen_pos: Vector2) -> int:
	var best := -1
	var best_d := INF
	for slot in sim.towers:
		var d := _tower_screen_distance(slot, screen_pos)
		if d <= 0.0 and (best < 0 or _tower_axis_distance(slot, screen_pos) < best_d):
			best_d = _tower_axis_distance(slot, screen_pos)
			best = slot
	return best


func _tower_h(slot: int) -> float:
	var t: SimTower = sim.towers[slot]
	return float(TOWER_HEIGHT.get(t.type_id, 7.0)) * (1.0 + 0.08 * t.level)


func _tower_axis(slot: int) -> Array:
	var base := view.slot_world_pos(slot)
	var top := base + Vector3(0, _tower_h(slot), 0)
	var right := cam.camera.global_transform.basis.x.normalized() * 1.7
	if cam.camera.is_position_behind(base) or cam.camera.is_position_behind(top):
		return []
	var a := cam.camera.unproject_position(base)
	var b := cam.camera.unproject_position(top)
	var r := maxf(cam.camera.unproject_position(base + right).distance_to(a), 26.0 * get_viewport().get_visible_rect().size.y / 720.0)
	return [a, b, r]


func _tower_axis_distance(slot: int, screen_pos: Vector2) -> float:
	var ax := _tower_axis(slot)
	if ax.is_empty():
		return INF
	return screen_pos.distance_to(Geometry2D.get_closest_point_to_segment(screen_pos, ax[0], ax[1]))


## Distance from the finger to the tower's outline on screen (<= 0: on it).
func _tower_screen_distance(slot: int, screen_pos: Vector2) -> float:
	var ax := _tower_axis(slot)
	if ax.is_empty():
		return INF
	return _tower_axis_distance(slot, screen_pos) - float(ax[2])


## The first time a level offers a tower the previous level did not, say so.
func _announce_new_tower() -> void:
	var order := Game.level_order()
	var i := order.find(level_id)
	if i <= 0:
		return
	var before: Array = Game.db.levels[order[i - 1]].towers
	for id in sim.level.towers:
		if id not in before:
			hud.toast(tr("hud.new_tower") % tr(Game.db.towers[id].name_key), UiKit.GOLD)

