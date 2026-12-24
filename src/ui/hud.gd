class_name Hud
extends Control
## Battle HUD. Compact corner widgets keep the battlefield clear; the context
## panel only appears for the thing the player tapped. Emits intents; the
## battle controller decides what they do.

signal start_wave
signal build_chosen(type_id: String)
signal build_confirmed(type_id: String)
signal upgrade_pressed(branch: String)  # "" for a plain tier, else the chosen branch id
signal sell_pressed
signal target_mode_pressed
signal ability_pressed(id: String)
signal targeting_cancelled
signal pause_pressed
signal speed_pressed
signal resume_pressed
signal restart_pressed
signal quit_pressed
signal panel_closed
signal hint_dismissed
signal next_pressed
signal north_pressed
signal tour_next
signal tour_skip

var _lives: Label
var _gold: Label
var _wave: Label
var _speed_btn: Button
var _start_btn: Button
var _preview: Label
var _context: PanelContainer
var _context_body: VBoxContainer
var _toast: Label
var _hint: PanelContainer
var _overlay: ColorRect
var _ability_btns: Dictionary = {}
var _build_btns: Dictionary = {}
var _pending_build := ""
var _upgrade_btn: Button          # first upgrade button of the open tower panel (tools/demo checks it)
var _upgrade_btns: Array[Button] = []
var repeat_btn: Button            # "Again: <last tower>" in the build menu (tests, tools/demo)
## The build menu and the tower panel are made once and refilled on every tap:
## making ~30 controls and putting them in the tree cost 6-12 ms a tap on a
## desktop CPU (theme caches, text shaping), several times that on a phone.
## Each is a child of _context_body, shown only while it is the open panel.
var _menu_box: VBoxContainer
var _menu_btns := {}
var _menu_info: Label
var _menu_repeat: Button
var _tower_box: VBoxContainer
var _tw := {}  # the tower panel's controls by role
var _toast_tween: Tween
var _wave_box: VBoxContainer
var _tip: PanelContainer
var _tip_label: Label
var _res: Control      # lives / gold / wave, top-left
var _ctl: Control      # speed / pause, top-right
var _tour: PanelContainer     # ability tour balloon, above the ability it explains
var _tour_title: Label
var _tour_label: Label
var _tour_next: Button
var _tour_for := ""
var north_btn: Button  # compass: back to the map's own heading; shown while the view is turned


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margins := UiKit.safe_margins(self)
	add_child(margins)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margins.add_child(root)

	# top-left: resources
	var res := UiKit.panel(8)
	var row := UiKit.hbox(14)
	res.add_child(row)
	_lives = _stat(row, "heart", UiKit.RED)
	_gold = _stat(row, "coin", UiKit.GOLD)
	_wave = _stat(row, "wave", UiKit.INK)
	root.add_child(res)
	res.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_res = res

	# top-right: speed + pause
	var ctl := UiKit.hbox(8)
	north_btn = UiKit.icon_button("compass", 52)
	north_btn.name = "North"
	north_btn.tooltip_text = tr("hud.north")
	north_btn.pressed.connect(func(): north_pressed.emit())
	north_btn.visible = false
	ctl.add_child(north_btn)
	_speed_btn = UiKit.icon_button("play", 52)
	_speed_btn.pressed.connect(func(): speed_pressed.emit())
	ctl.add_child(_speed_btn)
	var pause := UiKit.icon_button("pause", 52)
	pause.pressed.connect(func(): pause_pressed.emit())
	ctl.add_child(pause)
	root.add_child(ctl)
	ctl.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	ctl.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_ctl = ctl

	# bottom-left: abilities
	var abil := UiKit.hbox(8)
	abil.name = "Abilities"
	root.add_child(abil)
	abil.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	abil.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ability_btns["_box"] = abil

	# bottom-right: next wave
	var wave_box := UiKit.vbox(6)
	_wave_box = wave_box
	wave_box.alignment = BoxContainer.ALIGNMENT_END
	_preview = UiKit.label("", 15, UiKit.DIM)
	_preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wave_box.add_child(_preview)
	_start_btn = UiKit.button("", Vector2(190, 58), true)
	_start_btn.pressed.connect(func(): start_wave.emit())
	wave_box.add_child(_start_btn)
	root.add_child(wave_box)
	wave_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	wave_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	wave_box.grow_vertical = Control.GROW_DIRECTION_BEGIN

	# bottom-centre: context panel, placed by _fit_panel (inside the safe area,
	# below the top bar, scaled down if it would not fit)
	_context = UiKit.panel(10)
	_context.name = "Context"
	_context_body = UiKit.vbox(8)
	_context.add_child(_context_body)
	_context.visible = false
	add_child(_context)
	_context.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	get_viewport().size_changed.connect(_fit_panel)

	# top-centre: toast + targeting hint
	_toast = UiKit.label("", 26, UiKit.GOLD)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# A dark backing, outline and shadow keep it readable over snow and bright roofs.
	var back := UiKit.box(Color(0.06, 0.06, 0.07, 0.62), 12, Color(1, 0.85, 0.5, 0.18), 10)
	back.content_margin_left = 22
	back.content_margin_right = 22
	_toast.add_theme_stylebox_override("normal", back)
	_toast.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.04, 0.9))
	_toast.add_theme_constant_override("outline_size", 9)
	_toast.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	_toast.add_theme_constant_override("shadow_offset_x", 0)
	_toast.add_theme_constant_override("shadow_offset_y", 3)
	_toast.modulate.a = 0.0
	root.add_child(_toast)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 150
	_hint = UiKit.panel(8)
	var hint_row := UiKit.hbox(12)
	var hint_label := UiKit.label(tr("hud.pick_target"), 18)
	hint_row.add_child(hint_label)
	var cancel := UiKit.button(tr("hud.cancel"), Vector2(100, 44))
	cancel.pressed.connect(func(): targeting_cancelled.emit())
	hint_row.add_child(cancel)
	_hint.add_child(hint_row)
	_hint.visible = false
	root.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH

	# tutorial tip: top-centre, compact, never covers the bottom controls
	_tip = PanelContainer.new()
	_tip.add_theme_stylebox_override("panel", UiKit.box(Color(0.08, 0.07, 0.04, 0.9), 12, Color(1, 0.82, 0.4, 0.7), 12))
	var tip_row := UiKit.hbox(14)
	var small := UiKit.compact()
	_tip_label = UiKit.label("", 16 if small else 18)
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.custom_minimum_size.x = 330 if small else 420
	_tip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tip_row.add_child(_tip_label)
	var ok := UiKit.button(tr("hint.got_it"), Vector2(110, 44))
	ok.pressed.connect(func(): hint_dismissed.emit())
	tip_row.add_child(ok)
	_tip.add_child(tip_row)
	_tip.visible = false
	root.add_child(_tip)
	_tip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_tip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tip.offset_top = 56 if small else 64

	# ability tour: a balloon over one ability button at a time (first meadow)
	_tour = PanelContainer.new()
	_tour.name = "AbilityTour"
	_tour.add_theme_stylebox_override("panel", UiKit.box(Color(0.08, 0.07, 0.04, 0.94), 12, Color(1, 0.82, 0.4, 0.8), 12))
	var tv := UiKit.vbox(8)
	_tour_title = UiKit.label("", 18, UiKit.GOLD)
	tv.add_child(_tour_title)
	_tour_label = UiKit.label("", 16)
	_tour_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tour_label.custom_minimum_size.x = 360
	tv.add_child(_tour_label)
	var tour_row := UiKit.hbox(10)
	tour_row.alignment = BoxContainer.ALIGNMENT_END
	var skip := UiKit.button(tr("tour.skip"), Vector2(110, 44))
	skip.name = "Skip"
	skip.pressed.connect(func(): tour_skip.emit())
	tour_row.add_child(skip)
	_tour_next = UiKit.button(tr("tour.next"), Vector2(130, 44), true)
	_tour_next.name = "Next"
	_tour_next.pressed.connect(func(): tour_next.emit())
	tour_row.add_child(_tour_next)
	tv.add_child(tour_row)
	_tour.add_child(tv)
	_tour.visible = false
	add_child(_tour)
	_tour.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)

	# full-screen overlay (pause / result)
	_overlay = ColorRect.new()
	_overlay.color = Color(0, 0, 0, 0.55)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	add_child(_overlay)


func _stat(row: HBoxContainer, icon: String, tint: Color) -> Label:
	var h := UiKit.hbox(6)
	h.add_child(IconRect.new(icon, 26, tint))
	var l := UiKit.label("0", 22)
	h.add_child(l)
	row.add_child(h)
	return l


func setup_abilities(ids: Array) -> void:
	var box: HBoxContainer = _ability_btns["_box"]
	for id in ids:
		var b := UiKit.icon_button(id, 62)
		var cd := ProgressBar.new()
		cd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cd.show_percentage = false
		cd.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
		cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd.add_theme_stylebox_override("background", StyleBoxEmpty.new())
		cd.add_theme_stylebox_override("fill", UiKit.box(Color(0, 0, 0, 0.62), 10, Color(0, 0, 0, 0), 0))
		cd.name = "Cooldown"
		b.add_child(cd)
		b.pressed.connect(func(): ability_pressed.emit(id))
		box.add_child(b)
		_ability_btns[id] = b


# ---------------------------------------------------------------- per-frame

func refresh(sim: SimWorld, speed: int) -> void:
	_lives.text = str(sim.lives)
	_roll_gold(sim.gold)
	_wave.text = tr("hud.wave") % [maxi(sim.wave_index + 1, 1) if sim.wave_index >= 0 else 0, sim.wave_count()]
	var icon: IconRect = _speed_btn.find_child("Icon", true, false)
	icon.icon = ["play", "fast", "faster"][clampi(speed, 1, 3) - 1]
	icon.color = UiKit.GOLD if speed > 1 else UiKit.INK
	var building := sim.state == SimWorld.STATE_BUILD
	_start_btn.visible = building
	_preview.visible = building
	for id in _ability_btns:
		if id == "_box":
			continue
		var b: Button = _ability_btns[id]
		var cd: ProgressBar = b.get_node("Cooldown")
		cd.max_value = float(sim.ability_defs[id].cooldown)
		cd.value = sim.ability_cooldowns[id]
		b.disabled = sim.ability_cooldowns[id] > 0.0
	for id in _build_btns:
		var b: Button = _build_btns[id]
		if is_instance_valid(b):
			b.disabled = sim.gold < sim.build_cost(id)
	if is_instance_valid(repeat_btn):
		repeat_btn.disabled = sim.gold < sim.build_cost(repeat_btn.get_meta("type"))
	for b in _upgrade_btns:
		if is_instance_valid(b) and b.has_meta("slot"):
			b.disabled = not sim.can_upgrade(b.get_meta("slot"), b.get_meta("branch", ""))


## Gold rolls to its new value (a third of the way each frame, so within ~0.2 s).
var _gold_shown := -1

func _roll_gold(gold: int) -> void:
	if _gold_shown == gold:
		return
	if _gold_shown < 0:
		_gold_shown = gold
	else:
		var gap := gold - _gold_shown
		_gold_shown += gap if absi(gap) < 3 else int(gap * 0.34) + signi(gap)
	_gold.text = str(_gold_shown)


## Lives lost: the counter jumps and the screen edges flash red.
var _hurt: TextureRect

func hurt() -> void:
	UiKit.pulse(_lives, 1.6, 0.4)
	if _hurt == null:
		var g := Gradient.new()
		# A rim, not a wash: from 0.55 at 0.6 alpha it tinted most of a wide screen
		# red, on every leak (RTX 4060 check, 2026-12-24).
		g.set_color(0, Color(0.8, 0.05, 0.02, 0.0))
		g.set_color(1, Color(0.8, 0.05, 0.02, 0.42))
		g.set_offset(0, 0.72)
		var tex := GradientTexture2D.new()
		tex.width = 64
		tex.height = 64
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 1.0)
		_hurt = TextureRect.new()
		_hurt.name = "Hurt"
		_hurt.texture = tex
		_hurt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_hurt.stretch_mode = TextureRect.STRETCH_SCALE
		_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_hurt)
		move_child(_hurt, 0)
		_hurt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hurt.visible = true
	_hurt.modulate.a = 1.0
	var old: Tween = _hurt.get_meta("tw") if _hurt.has_meta("tw") else null
	if old and old.is_valid():
		old.kill()
	var tw := _hurt.create_tween()
	tw.tween_property(_hurt, "modulate:a", 0.0, 0.5)
	tw.tween_callback(_hurt.hide)
	_hurt.set_meta("tw", tw)


func set_wave_preview(sim: SimWorld) -> void:
	var next := sim.wave_index + 1
	if next >= sim.wave_count():
		return
	var wave: Dictionary = sim.level.waves[next]
	var counts := {}
	for g in wave.groups:
		counts[g.enemy] = int(counts.get(g.enemy, 0)) + int(g.count)
	var lines := PackedStringArray()
	for id in counts:
		lines.append("%d × %s" % [counts[id], tr(sim.enemy_defs[id].name_key)])
	_preview.text = "\n".join(lines)
	_start_btn.text = tr("hud.boss_wave") if wave.get("boss", false) else (tr("hud.start_wave") if next == 0 else tr("hud.next_wave"))


func toast(text: String, color := UiKit.GOLD) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	# below a first-play hint if one is open, so a warning is never hidden by it
	_toast.offset_top = maxf(150.0, _tip.offset_top + _tip.size.y + 12.0) if _tip.visible else 150.0
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast.reset_size()
	UiKit.pulse(_toast, 1.18, 0.22)
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)


## Achievement unlocked: a small banner under the top bar, queued if several
## arrive together (each shows ~2.5 s).
var _ach_queue: Array[String] = []
var _ach_banner: PanelContainer


func achievement(title: String) -> void:
	_ach_queue.append(title)
	if _ach_queue.size() == 1:
		_show_next_achievement()


func _show_next_achievement() -> void:
	if _ach_queue.is_empty():
		return
	if _ach_banner == null:
		_ach_banner = UiKit.panel(10)
		_ach_banner.name = "AchievementBanner"
		var row := UiKit.hbox(12)
		row.add_child(IconRect.new("star", 34, UiKit.GOLD))
		var col := UiKit.vbox(0)
		col.add_child(UiKit.label(tr("ach.unlocked"), 14, UiKit.DIM))
		var name_label := UiKit.label("", 21, UiKit.GOLD)
		name_label.name = "Title"
		col.add_child(name_label)
		row.add_child(col)
		_ach_banner.add_child(row)
		_ach_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_ach_banner)
		_ach_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_ach_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_ach_banner.offset_top = 70
	(_ach_banner.find_child("Title", true, false) as Label).text = _ach_queue[0]
	_ach_banner.reset_size()
	_ach_banner.modulate.a = 0.0
	_ach_banner.visible = true
	var tw := _ach_banner.create_tween()
	tw.tween_property(_ach_banner, "modulate:a", 1.0, 0.25)
	tw.tween_interval(2.5)
	tw.tween_property(_ach_banner, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func():
		_ach_banner.visible = false
		_ach_queue.pop_front()
		_show_next_achievement())


func show_hint(text: String) -> void:
	_tip_label.text = text
	_tip.visible = true
	_tip.reset_size()
	_tip.modulate.a = 0.0
	create_tween().tween_property(_tip, "modulate:a", 1.0, 0.3)


## One step of the ability tour: a balloon over ability `id`'s button.
func show_ability_tour(id: String, text: String, step: int, count: int) -> void:
	_tour_for = id
	_tour_title.text = "%s  (%d / %d)" % [tr("ability." + id), step + 1, count]
	_tour_label.text = text
	_tour_next.text = tr("tour.next") if step + 1 < count else tr("hint.got_it")
	_tour.visible = true
	_place_tour.call_deferred()
	_place_tour_next_frame()
	for other in _ability_btns:
		if other != "_box":
			(_ability_btns[other] as Control).modulate = Color(1.35, 1.25, 0.9) if other == id else Color.WHITE


func hide_ability_tour() -> void:
	_tour.visible = false
	_tour_for = ""
	for other in _ability_btns:
		if other != "_box":
			(_ability_btns[other] as Control).modulate = Color.WHITE


func ability_tour_visible() -> bool:
	return _tour.visible


func _place_tour_next_frame() -> void:
	await get_tree().process_frame
	_place_tour()


## Above the button it explains, its arrow side lined up with the button,
## kept inside the safe area.
func _place_tour() -> void:
	if not _tour.visible or not _ability_btns.has(_tour_for):
		return
	_tour.reset_size()
	var sz := _tour.get_combined_minimum_size()
	_tour.size = sz
	var btn: Control = _ability_btns[_tour_for]
	var r := btn.get_global_rect()
	var area := panel_area()
	var x := clampf(r.position.x, area.position.x, area.end.x - sz.x)
	var y := clampf(r.position.y - sz.y - 12.0, area.position.y, area.end.y - sz.y)
	_tour.position = Vector2(x, y)


func hide_hint() -> void:
	_tip.visible = false


## The compass shows while the view is turned; its needle points to the map's north.
func set_heading(turned_deg: float) -> void:
	var show := absf(turned_deg) > 0.5
	if north_btn.visible != show:
		north_btn.visible = show
	if show:
		(north_btn.find_child("Icon", true, false) as IconRect).turn = deg_to_rad(turned_deg)


func set_targeting(active: bool) -> void:
	_hint.visible = active
	if active:
		close_panel()
		_tip.visible = false


# ---------------------------------------------------------------- context panel

## `keep`: the cached panel (build menu or tower panel) to show; any other
## content (enemy info) is freed, the cached panels are hidden.
func _open_panel(keep: Control = null) -> void:
	for c in _context_body.get_children():
		if c == _menu_box or c == _tower_box:
			c.visible = c == keep
			continue
		_context_body.remove_child(c)  # now, so the old content does not size the new panel
		c.queue_free()
	_build_btns = {}
	_upgrade_btn = null
	_upgrade_btns.clear()
	if not _context.visible:  # a fresh panel fades in; switching towers does not blink
		_context.modulate.a = 0.0
		_context.create_tween().tween_property(_context, "modulate:a", 1.0, 0.12)
	_context.visible = true
	_set_bottom_bar(false)
	_fit_panel.call_deferred()
	_refit_next_frame()


func panel_open() -> bool:
	return _context.visible


## Wrapped labels report their real height only after a layout pass: fit again then.
func _refit_next_frame() -> void:
	await get_tree().process_frame
	_fit_panel()


## The rect the context panel may use: inside the notch / home-indicator insets
## and below the top bar (lives, gold, wave, speed, pause), in HUD coordinates.
func panel_area() -> Rect2:
	var vp := get_viewport_rect().size
	var ins := UiKit.safe_insets()
	var top := ins.y + 10.0
	for c in [_res, _ctl]:
		if c and c.is_visible_in_tree():
			top = maxf(top, c.get_global_rect().end.y + 8.0)
	var left := ins.x + 8.0
	var bottom := vp.y - ins.w - 8.0
	return Rect2(left, top, vp.x - ins.z - 8.0 - left, bottom - top)


## Bottom centre of the safe area, always whole: shrunk to fit when it is
## taller or wider than the room left under the top bar.
func _fit_panel() -> void:
	if not _context.visible:
		return
	_context.scale = Vector2.ONE
	_context.reset_size()
	var sz := _context.get_combined_minimum_size()
	_context.size = sz
	var area := panel_area()
	var k := minf(1.0, minf(area.size.x / maxf(sz.x, 1.0), area.size.y / maxf(sz.y, 1.0)))
	_context.scale = Vector2(k, k)
	_context.position = Vector2(area.position.x + (area.size.x - sz.x * k) * 0.5, area.end.y - sz.y * k)


## The context panel sits where the ability bar and wave button live on narrow
## screens, so they step aside while it is open.
var _bottom_shown := true

func _set_bottom_bar(show: bool) -> void:
	if show == _bottom_shown:
		return  # every tap deselects first: no relayout of the bar for nothing
	_bottom_shown = show
	_ability_btns["_box"].visible = show
	_wave_box.modulate.a = 1.0 if show else 0.0
	_wave_box.mouse_filter = Control.MOUSE_FILTER_PASS if show else Control.MOUSE_FILTER_IGNORE
	_start_btn.disabled = not show


func close_panel() -> void:
	_context.visible = false
	_set_bottom_bar(true)
	_pending_build = ""


func _panel_header(title: String, subtitle := "") -> void:
	_context_body.add_child(_header_row(title, subtitle))


## Title, optional subtitle (named "Subtitle") and a close button; the labels
## are in the row's "title" / "subtitle" metas.
func _header_row(title: String, subtitle := "") -> HBoxContainer:
	var head := UiKit.hbox(10)
	var titles := UiKit.vbox(0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title_label := UiKit.label(title, 20, UiKit.GOLD)
	titles.add_child(title_label)
	head.set_meta("title", title_label)
	if subtitle != "":
		var sub := UiKit.label(subtitle, 15, UiKit.DIM)
		sub.name = "Subtitle"
		titles.add_child(sub)
		head.set_meta("subtitle", sub)
	head.add_child(titles)
	var x := UiKit.icon_button("close", 48)
	x.pressed.connect(func(): panel_closed.emit())
	head.add_child(x)
	return head


## `repeat`: the type built last in this battle; when set (and affordable or
## not), a one-tap "Again" button builds it straight away on this cell.
func show_build_menu(sim: SimWorld, repeat := "") -> void:
	if _menu_box == null:
		_make_build_menu(sim)
	_open_panel(_menu_box)
	_pending_build = ""
	repeat_btn = null
	_menu_repeat.visible = repeat != "" and repeat in sim.level.towers
	if _menu_repeat.visible:
		repeat_btn = _menu_repeat
		repeat_btn.text = "      " + tr("hud.repeat_build") % ("%s  %d" % [tr(sim.tower_defs[repeat].name_key), sim.build_cost(repeat)])
		(repeat_btn.get_node("Icon") as IconRect).icon = repeat
		repeat_btn.disabled = sim.gold < sim.build_cost(repeat)
		repeat_btn.set_meta("type", repeat)
	_menu_info.text = tr("hud.build_help")
	_build_btns = _menu_btns.duplicate()
	for id in _build_btns:
		UiKit.style_button(_build_btns[id], false)
		_build_btns[id].disabled = sim.gold < sim.build_cost(id)


## The build menu's controls, once per battle (the level's tower list is fixed).
func _make_build_menu(sim: SimWorld) -> void:
	_menu_box = UiKit.vbox(8)
	_menu_box.name = "BuildMenu"
	_menu_repeat = UiKit.button("", Vector2(260, 52), true)
	_menu_repeat.name = "RepeatBuild"
	var ic := IconRect.new("archer", 26)
	ic.name = "Icon"
	ic.position = Vector2(14, 13)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_repeat.add_child(ic)
	_menu_repeat.pressed.connect(func(): build_confirmed.emit(_menu_repeat.get_meta("type")))
	_menu_box.add_child(_menu_repeat)
	var info := UiKit.label(tr("hud.build_help"), 15, UiKit.DIM)
	info.custom_minimum_size.x = 420
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu_info = info
	var row := UiKit.hbox(6)
	for id in sim.level.towers:
		var b := _build_button(id, sim.build_cost(id))
		b.pressed.connect(func():
			if _pending_build == id:
				build_confirmed.emit(id)
				return
			_pending_build = id
			var st: Dictionary = sim.tower_defs[id].levels[0]
			info.text = "%s — %s\n%s %d   %s %.0f   %s %.1f/s" % [tr(sim.tower_defs[id].name_key), tr(sim.tower_defs[id].role_key),
				tr("hud.damage"), int(st.damage), tr("hud.range"), float(st.range), tr("hud.rate"), 1.0 / float(st.cooldown)]
			for other in _build_btns:
				UiKit.style_button(_build_btns[other], other == id)
			build_chosen.emit(id))
		row.add_child(b)
		_menu_btns[id] = b
	var x := UiKit.icon_button("close", 58)
	x.custom_minimum_size = Vector2(58, 84)
	x.pressed.connect(func(): panel_closed.emit())
	row.add_child(x)
	_menu_box.add_child(info)
	_menu_box.add_child(row)
	_menu_box.visible = false
	_context_body.add_child(_menu_box)


## Tower choice: icon, short name and price.
func _build_button(id: String, cost: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(68, 84)
	UiKit.style_button(b)
	var v := UiKit.vbox(0)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := IconRect.new(id, 30)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	for t in [[tr("tower.%s.short" % id), 13, UiKit.INK], [str(cost), 14, UiKit.GOLD]]:
		var l := UiKit.label(t[0], t[1], t[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
	b.add_child(v)
	return b


func show_tower(sim: SimWorld, slot: int) -> void:
	if _tower_box == null:
		_make_tower_panel()
	_open_panel(_tower_box)
	var t: SimTower = sim.towers[slot]
	var s := t.stats()
	var title := tr(t.def.name_key)
	if t.branch != "":
		title += "  ·  " + tr(t.def.branches[t.branch].name_key)
	_tw.title.text = title
	_tw.subtitle.text = "%s   %s %d%s   %s %.0f   %s %.1f/s" % [tr("hud.level") % (t.level + 1),
		tr("hud.damage"), int(s.damage), " ×%d" % int(s.multishot) if s.has("multishot") else "",
		tr("hud.range"), float(s.range), tr("hud.rate"), 1.0 / float(s.cooldown)]
	# Tier 3 is a choice: one card per branch with its price and what it does.
	var choosing := t.needs_branch()
	_tw.choose.visible = choosing
	_tw.cards.visible = choosing
	var bids: Array = t.branch_ids() if choosing else []
	for k in _tw.card_btns.size():
		var b: Button = _tw.card_btns[k]
		var col: Control = b.get_parent()
		col.visible = k < bids.size()
		if not col.visible:
			continue
		var bid: String = bids[k]
		var bd: Dictionary = t.def.branches[bid]
		b.text = "%s  %d" % [tr(bd.name_key), int(bd.cost)]
		b.set_meta("slot", slot)
		b.set_meta("branch", bid)
		b.disabled = not sim.can_upgrade(slot, bid)
		(_tw.card_descs[k] as Label).text = tr(bd.desc_key)
		_upgrade_btns.append(b)
	var up: Button = _tw.upgrade
	up.visible = not choosing
	if choosing:
		_upgrade_btn = _upgrade_btns[0]
	else:
		_upgrade_btn = up
		if t.can_upgrade():
			up.text = "%s  %d" % [tr("hud.upgrade"), t.upgrade_cost()]
			up.set_meta("slot", slot)
			up.disabled = not sim.can_upgrade(slot)
		else:
			up.text = tr("hud.max")
			up.remove_meta("slot")
			up.disabled = true
		_upgrade_btns.append(up)
	_tw.mode.text = "%s: %s" % [tr("hud.target"), tr("hud.target." + t.target_mode)]
	_tw.sell.text = "%s  +%d" % [tr("hud.sell"), sim.sell_value(slot)]
	_tw.refund.visible = sim.full_refund()


## The tower panel's controls, once per battle; show_tower fills them in.
func _make_tower_panel() -> void:
	_tower_box = UiKit.vbox(8)
	_tower_box.name = "TowerPanel"
	var head := _header_row("", " ")
	_tw.title = head.get_meta("title")
	_tw.subtitle = head.get_meta("subtitle")
	_tower_box.add_child(head)
	_tw.choose = UiKit.label(tr("hud.choose_branch"), 15, UiKit.GOLD)
	_tower_box.add_child(_tw.choose)
	_tw.cards = UiKit.hbox(10)
	_tw.card_btns = []
	_tw.card_descs = []
	for k in 2:
		var col := UiKit.vbox(4)
		var b := UiKit.button("", Vector2(236, 52), true)
		b.pressed.connect(func(): upgrade_pressed.emit(b.get_meta("branch")))
		col.add_child(b)
		var d := UiKit.label("", 14, UiKit.DIM)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size.x = 236
		col.add_child(d)
		_tw.cards.add_child(col)
		_tw.card_btns.append(b)
		_tw.card_descs.append(d)
	_tower_box.add_child(_tw.cards)
	var row := UiKit.hbox(8)
	_tw.upgrade = UiKit.button("", Vector2(170, 52), true)
	_tw.upgrade.pressed.connect(func(): upgrade_pressed.emit(""))
	row.add_child(_tw.upgrade)
	_tw.mode = UiKit.button("", Vector2(170, 52))
	_tw.mode.pressed.connect(func(): target_mode_pressed.emit())
	row.add_child(_tw.mode)
	_tw.sell = UiKit.button("", Vector2(130, 52))
	_tw.sell.pressed.connect(func(): sell_pressed.emit())
	row.add_child(_tw.sell)
	_tower_box.add_child(row)
	_tw.refund = UiKit.label(tr("hud.full_refund"), 14, UiKit.DIM)
	_tower_box.add_child(_tw.refund)
	_tower_box.visible = false
	_context_body.add_child(_tower_box)


func show_enemy(sim: SimWorld, e: SimEnemy) -> void:
	_open_panel()
	var d := e.def
	_panel_header(tr(d.name_key), "%s %d / %d   %s %d%%   %s %d%%   %s %.1f" % [tr("hud.health"), ceili(e.health), int(e.max_health),
		tr("hud.armor"), int(float(d.armor) * 100), tr("hud.resist"), int(float(d.magic_resist) * 100), tr("hud.speed"), float(d.speed)])


func update_enemy(e: SimEnemy) -> void:
	var sub: Label = null
	for c in _context_body.get_children():
		if c != _menu_box and c != _tower_box:
			sub = c.find_child("Subtitle", true, false)
			if sub:
				break
	if sub and e:
		var d := e.def
		sub.text = "%s %d / %d   %s %d%%   %s %d%%   %s %.1f" % [tr("hud.health"), ceili(e.health), int(e.max_health),
			tr("hud.armor"), int(float(d.armor) * 100), tr("hud.resist"), int(float(d.magic_resist) * 100), tr("hud.speed"), float(d.speed)]


# ---------------------------------------------------------------- overlays

func _overlay_card(title: String, title_color: Color) -> VBoxContainer:
	for c in _overlay.get_children():
		c.queue_free()
	_overlay.visible = true
	_overlay.modulate.a = 0.0
	_overlay.create_tween().tween_property(_overlay, "modulate:a", 1.0, 0.18)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var card := UiKit.panel(26)
	center.add_child(card)
	var v := UiKit.vbox(14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(v)
	var t := UiKit.label(title, 40, title_color)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	return v


func _overlay_button(v: VBoxContainer, text: String, sig: Signal, accent := false, confirm_text := "") -> void:
	var b := UiKit.button(text, Vector2(260, 56), accent)
	b.pressed.connect(func():
		# Destructive choices need a second tap.
		if confirm_text != "" and b.text != confirm_text:
			b.text = confirm_text
			for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				b.add_theme_color_override(c, UiKit.RED)
			return
		sig.emit())
	v.add_child(b)


func show_pause() -> void:
	var v := _overlay_card(tr("hud.paused"), UiKit.INK)
	_overlay_button(v, tr("hud.resume"), resume_pressed, true)
	_overlay_button(v, tr("hud.restart"), restart_pressed, false, tr("hud.confirm_restart"))
	_overlay_button(v, tr("hud.quit"), quit_pressed, false, tr("hud.confirm_leave"))


func hide_overlay() -> void:
	_overlay.visible = false


## `note`: an extra gold line under the stars (the daily challenge's shard).
func show_result(victory: bool, stars: int, sim: SimWorld = null, has_next := false, note := "") -> void:
	close_panel()
	hide_hint()
	var v := _overlay_card(tr("hud.victory") if victory else tr("hud.defeat"), UiKit.GOLD if victory else UiKit.RED)
	if victory:
		var row := UiKit.hbox(10)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		for i in 3:
			var star := IconRect.new("star", 54, UiKit.GOLD if i < stars else Color(0.3, 0.3, 0.3))
			row.add_child(star)
			if i < stars:
				star.pivot_offset = Vector2(27, 27)
				star.scale = Vector2.ZERO
				var tw := create_tween()
				tw.tween_interval(0.25 + i * 0.25)
				tw.tween_property(star, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		v.add_child(row)
	if note != "":
		var n := UiKit.label(note, 18, UiKit.GOLD)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(n)
	if sim:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 30)
		grid.add_theme_constant_override("v_separation", 4)
		var secs := int(sim.time)
		var rows := [[tr("result.kills"), str(sim.stats.kills)], [tr("result.gold"), str(sim.stats.gold_earned)],
			[tr("result.time"), "%d:%02d" % [secs / 60, secs % 60]]]
		if victory:
			rows.insert(0, [tr("result.lives"), "%d / %d" % [sim.lives, sim.max_lives]])
		else:
			rows.insert(0, [tr("result.wave"), "%d / %d" % [sim.wave_index + 1, sim.wave_count()]])
		for r in rows:
			grid.add_child(UiKit.label(r[0], 17, UiKit.DIM))
			var val := UiKit.label(r[1], 17, UiKit.INK)
			val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(val)
		var cc := CenterContainer.new()
		cc.add_child(grid)
		v.add_child(cc)
	if victory and has_next:
		_overlay_button(v, tr("hud.next_battle"), next_pressed, true)
		_overlay_button(v, tr("hud.continue"), quit_pressed)
	elif victory:
		_overlay_button(v, tr("hud.continue"), quit_pressed, true)
		_overlay_button(v, tr("hud.retry"), restart_pressed)
	else:
		_overlay_button(v, tr("hud.retry"), restart_pressed, true)
		_overlay_button(v, tr("hud.quit"), quit_pressed)
