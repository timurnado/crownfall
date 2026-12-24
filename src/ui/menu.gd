class_name MenuScreen
extends Node3D
## Title, level select, settings and credits over a slow cinematic orbit of
## the Greenvale castle. Pages are rebuilt on locale change.

signal level_chosen(level_id: String)
signal daily_chosen(challenge: Dictionary)

var _layer: CanvasLayer
var _root: Control
var _cam: StrategyCamera
var _t := 0.0
var _page := "title"
var _reset_armed := false
var _castle := Vector2.ZERO
var _shown_page := ""
var _codex_tab := "towers"
var _region := ""  # campaign tab on show; empty = the region of the next level to play


func _init(page := "title") -> void:
	_page = page


func _ready() -> void:
	var level: Dictionary = Game.db.levels["greenvale_01"]
	var wb := WorldBuilder.new()
	wb.menu = true
	add_child(wb.build(level, TerrainField.new(level)))
	var obj: Array = level.world.objective.pos
	_castle = Vector2(obj[0], obj[1])
	_cam = StrategyCamera.new()
	add_child(_cam)
	_cam.configure({"bounds": [-80, -80, 80, 80], "distance": 78.0, "pitch_deg": 27.0, "fov_deg": 34.0})
	_cam.smoothing = 3.0
	_layer = CanvasLayer.new()
	add_child(_layer)
	Game.locale_changed.connect(_rebuild)
	Game.music.play("menu")
	_rebuild()


func _process(delta: float) -> void:
	_t += delta
	# Slow orbit around the castle; the title sits on the left third.
	_cam.snap_yaw(150.0 + _t * 2.2)
	var yaw := deg_to_rad(_cam.yaw_deg)
	var right := Vector2(cos(yaw), -sin(yaw))
	_cam.jump_to(_castle - Vector2(0, 9) + right * -16.0)


func _rebuild() -> void:
	if _root:
		_root.queue_free()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_root)
	_root.add_child(_vignette())
	var margins := UiKit.safe_margins(_root, 16.0 if UiKit.compact() else 36.0)
	_root.add_child(margins)
	match _page:
		"levels": _levels(margins)
		"settings": _settings(margins)
		"credits": _credits(margins)
		"shards": _shards(margins)
		"daily": _daily(margins)
		"achievements": _achievements(margins)
		"codex": _codex(margins)
		_: _title(margins)
	if _shown_page != _page:  # a new page glides in; a rebuilt one (locale, tab) just changes
		_shown_page = _page
		# Only the page fades, not the vignette: with it the whole screen flashed
		# bright for a frame on every page change (RTX 4060 check, 2026-12-24).
		margins.modulate.a = 0.0
		margins.position.y = 14.0
		var tw := margins.create_tween().set_parallel()
		tw.tween_property(margins, "modulate:a", 1.0, 0.16)
		tw.tween_property(margins, "position:y", 0.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _vignette() -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.025, 0.03, 0.86))
	g.set_color(1, Color(0.02, 0.025, 0.03, 0.0))
	g.add_point(0.42, Color(0.02, 0.025, 0.03, 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(1, 0)
	if _page != "title":
		g.set_color(1, Color(0.02, 0.025, 0.03, 0.45))
	var r := TextureRect.new()
	r.texture = tex
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _spaced(size: int, spacing: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.spacing_glyph = spacing
	f.variation_embolden = 0.6 if size > 40 else 0.0
	return f


static func _ornament(width: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 18)
	c.draw.connect(func():
		var y := 9.0
		var col := Color(UiKit.GOLD, 0.8)
		c.draw_line(Vector2(0, y), Vector2(width * 0.5 - 14, y), col, 1.5)
		c.draw_line(Vector2(width * 0.5 + 14, y), Vector2(width, y), col, 1.5)
		c.draw_colored_polygon(PackedVector2Array([Vector2(width * 0.5, y - 7), Vector2(width * 0.5 + 7, y), Vector2(width * 0.5, y + 7), Vector2(width * 0.5 - 7, y)]), col))
	return c


func _menu_button(text: String, accent := false) -> Button:
	var small := UiKit.compact()
	var b := UiKit.button(text, Vector2(280 if small else 300, 48 if small else 60), accent)
	b.add_theme_font_size_override("font_size", 20 if small else 22)
	b.pressed.connect(func(): Game.sfx_tap())
	return b


func _go(page: String) -> void:
	_page = page
	_reset_armed = false
	_rebuild()


# ------------------------------------------------------------------ pages

func _title(parent: Control) -> void:
	var small := UiKit.compact()
	var col := UiKit.vbox(6 if small else 10)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(col)
	var tsize := 60 if small else 84
	var title := UiKit.label(tr("app.title"), tsize, UiKit.GOLD)
	title.add_theme_font_override("font", _spaced(tsize, 5 if small else 6))
	title.add_theme_constant_override("outline_size", 12)
	title.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.02, 0.9))
	col.add_child(title)
	col.add_child(_ornament(310 if small else 430))
	var sub := UiKit.label(tr("app.subtitle").to_upper(), 18 if small else 24)
	sub.add_theme_font_override("font", _spaced(24, 5))
	col.add_child(sub)
	if not small:
		col.add_child(UiKit.label(tr("app.tagline"), 18, UiKit.DIM))
	var gap := Control.new()
	gap.custom_minimum_size.y = 12 if small else 34
	col.add_child(gap)
	var play := _menu_button(tr("menu.play"), true)
	play.add_theme_font_size_override("font_size", 24 if small else 26)
	play.custom_minimum_size.y = 56 if small else 70
	play.pressed.connect(func(): _go("levels"))
	col.add_child(play)
	var settings := _menu_button(tr("menu.settings"))
	settings.pressed.connect(func(): _go("settings"))
	col.add_child(settings)
	var codex := _menu_button(tr("menu.codex"))
	codex.pressed.connect(func(): _go("codex"))
	col.add_child(codex)
	var ach := _menu_button(tr("menu.achievements"))
	ach.pressed.connect(func(): _go("achievements"))
	col.add_child(ach)
	var credits := _menu_button(tr("menu.credits"))
	credits.pressed.connect(func(): _go("credits"))
	col.add_child(credits)
	var version := UiKit.label("v%s" % ProjectSettings.get_setting("application/config/version"), 14, Color(1, 1, 1, 0.4))
	_root.add_child(version)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -90
	version.offset_top = -40


func _page_header(parent: VBoxContainer, title_key: String, back_to := "title") -> HBoxContainer:
	var head := UiKit.hbox(16)
	var back := UiKit.button(tr("menu.back"), Vector2(120, 48))
	back.pressed.connect(func(): Game.sfx_tap(); _go(back_to))
	head.add_child(back)
	var t := UiKit.label(tr(title_key).to_upper(), 30, UiKit.GOLD)
	t.add_theme_font_override("font", _spaced(30, 4))
	head.add_child(t)
	parent.add_child(head)
	return head


func _levels(parent: Control) -> void:
	var small := UiKit.compact()
	var v := UiKit.vbox(10 if small else 16)
	parent.add_child(v)
	var head := _page_header(v, "menu.campaign")
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var today := Game.daily_today()
	var claimed := Game.save.daily_claimed(today.get("date", ""))
	var daily := UiKit.button(tr("menu.daily") + ("  ✓" if claimed else ""), Vector2(0, 48), not today.is_empty() and not claimed)
	daily.pressed.connect(func(): Game.sfx_tap(); _go("daily"))
	head.add_child(daily)
	var free := Game.save.shards_free(Game.db.perks)
	var shards := UiKit.button("%s  ·  %d" % [tr("menu.shards"), free], Vector2(0, 48), free > 0)
	shards.pressed.connect(func(): Game.sfx_tap(); _go("shards"))
	head.add_child(shards)
	for btn in [daily, shards]:
		btn.add_theme_font_size_override("font_size", 16 if small else 18)
	# Region tabs; open on the region of the next level to play.
	if _region.is_empty():
		_region = _current_region()
	var tabs := UiKit.hbox(8)
	v.add_child(tabs)
	for region in Game.db.campaign.regions:
		var open := _region_open(region)
		var t := UiKit.button(tr(region.name_key), Vector2(0, 46), region.id == _region)
		t.add_theme_font_size_override("font_size", 16 if small else 18)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not open:
			t.disabled = true
			var lock := IconRect.new("lock", 16, UiKit.DIM)
			lock.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
			lock.position.x -= 14
			t.add_child(lock)
		var rid: String = region.id
		t.pressed.connect(func():
			Game.sfx_tap()
			_region = rid
			_rebuild())
		tabs.add_child(t)
	# Level tiles in a scrolling grid.
	var region_def: Dictionary = {}
	for region in Game.db.campaign.regions:
		if region.id == _region:
			region_def = region
	var grid := GridContainer.new()
	var avail := get_viewport().get_visible_rect().size.x - 80.0
	grid.columns = clampi(int(avail / (230.0 if small else 260.0)), 2, 5)
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	var tile_w := floorf((avail - 10.0 * (grid.columns - 1)) / grid.columns) - 4.0
	var n := 0
	for level_id in region_def.get("levels", []):
		n += 1
		grid.add_child(_level_tile(level_id, n, tile_w, small))
	if region_def.get("levels", []).is_empty():
		var soon := UiKit.label(tr("region.locked"), 20, UiKit.DIM)
		grid.add_child(soon)
	v.add_child(UiKit.scroller(grid))


## The region holding the first unlocked level without stars (else the last open one).
func _current_region() -> String:
	var last := ""
	for region in Game.db.campaign.regions:
		for level_id in region.levels:
			if Game.is_unlocked(level_id):
				last = region.id
				if Game.save.stars_for(level_id) == 0:
					return region.id
	return last if last != "" else Game.db.campaign.regions[0].id


func _region_open(region: Dictionary) -> bool:
	for level_id in region.levels:
		if Game.is_unlocked(level_id):
			return true
	return false


func _level_tile(level_id: String, number: int, width: float, small: bool) -> Button:
	var lv: Dictionary = Game.db.levels[level_id]
	var open := Game.is_unlocked(level_id)
	var stars := Game.save.stars_for(level_id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(width, 128 if small else 140)
	UiKit.style_button(b, open and stars == 0)
	b.disabled = not open
	b.pressed.connect(func(): level_chosen.emit(level_id))
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 12)
	b.add_child(m)
	var col := UiKit.vbox(4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(col)
	var top := UiKit.hbox(8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var num := UiKit.label(str(number), 28 if small else 32, UiKit.GOLD if open else UiKit.DIM)
	top.add_child(num)
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(grow)
	if open:
		for i in 3:
			top.add_child(IconRect.new("star", 20, UiKit.GOLD if i < stars else Color(0.32, 0.32, 0.32)))
	else:
		top.add_child(IconRect.new("lock", 22, UiKit.DIM))
	col.add_child(top)
	var name := UiKit.label(tr(lv.name_key), 17 if small else 18, UiKit.INK if open else UiKit.DIM)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.custom_minimum_size.x = width - 24.0
	col.add_child(name)
	var tag := ""
	if lv.get("mode", "") == "open_field":
		tag = tr("level.open_field")
	else:
		for w in lv.waves:
			if w.get("boss", false):
				for g in w.groups:
					if Game.db.enemies[g.enemy].get("boss", false):
						tag = tr("level.boss") % tr(Game.db.enemies[g.enemy].name_key)
	var info := tr("level.waves") % lv.waves.size() + (" · " + tag if tag != "" else "")
	var sub := UiKit.label(info, 13, UiKit.DIM)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size.x = width - 24.0
	col.add_child(sub)
	for c in col.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func _settings(parent: Control) -> void:
	var v := UiKit.vbox(18)
	parent.add_child(v)
	_page_header(v, "settings.title")
	var card := UiKit.panel(24)
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.custom_minimum_size = Vector2(560, 0)
	v.add_child(UiKit.scroller(card))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 12 if UiKit.compact() else 22)
	card.add_child(grid)
	var s: Dictionary = Game.save.data.settings
	grid.add_child(UiKit.label(tr("settings.sfx"), 20))
	grid.add_child(_slider(float(s.sfx), func(x: float):
		s.sfx = x
		Game.sfx_tap()))
	grid.add_child(UiKit.label(tr("settings.music"), 20))
	grid.add_child(_slider(float(s.music), func(x: float):
		s.music = x
		Game.music.refresh_volume()))
	grid.add_child(UiKit.label(tr("settings.language"), 20))
	var langs := UiKit.hbox(8)
	for code in [["en", "English"], ["tr", "Türkçe"]]:
		var b := UiKit.button(code[1], Vector2(140, 48), TranslationServer.get_locale().begins_with(code[0]))
		b.pressed.connect(func():
			Game.sfx_tap()
			Game.set_locale(code[0])
			Game.save.save_file())
		langs.add_child(b)
	grid.add_child(langs)
	grid.add_child(UiKit.label(tr("settings.quality"), 20))
	var qcol := UiKit.vbox(6)
	var qrow := UiKit.hbox(8)
	for q in Game.QUALITIES:
		var b := UiKit.button(tr("settings.quality." + q), Vector2(110, 48), s.quality == q)
		b.pressed.connect(func():
			Game.sfx_tap()
			Game.set_quality(q)
			Game.save.save_file()
			_rebuild())
		qrow.add_child(b)
	qcol.add_child(qrow)
	qcol.add_child(UiKit.label(tr("settings.quality_note"), 14, UiKit.DIM))
	grid.add_child(qcol)
	grid.add_child(Control.new())
	var reset := UiKit.button(tr("settings.reset_confirm") if _reset_armed else tr("settings.reset"), Vector2(300, 48))
	if _reset_armed:
		reset.add_theme_color_override("font_color", UiKit.RED)
	reset.pressed.connect(func():
		if _reset_armed:
			Game.save.reset_progress()
			_reset_armed = false
			_rebuild()
			return
		_reset_armed = true
		_rebuild())
	grid.add_child(reset)


func _slider(value: float, on_change: Callable) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = value
	sl.custom_minimum_size = Vector2(300, 40)
	sl.focus_mode = Control.FOCUS_NONE
	var track := UiKit.box(Color(0.1, 0.1, 0.1, 0.9), 6, Color(1, 0.85, 0.5, 0.25), 0)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	sl.add_theme_stylebox_override("slider", track)
	var fill := UiKit.box(Color(UiKit.GOLD, 0.8), 6, Color(0, 0, 0, 0), 0)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill)
	sl.value_changed.connect(on_change)
	sl.drag_ended.connect(func(_c: bool): Game.save.save_file())
	return sl


func _credits(parent: Control) -> void:
	var v := UiKit.vbox(18)
	parent.add_child(v)
	_page_header(v, "credits.title")
	var card := UiKit.panel(26)
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.custom_minimum_size = Vector2(520, 0)
	v.add_child(UiKit.scroller(card))
	var col := UiKit.vbox(2)
	card.add_child(col)
	var heading := true
	for line in tr("credits.body").split("\n"):
		if line.is_empty():
			col.add_child(Control.new())
			col.get_child(col.get_child_count() - 1).custom_minimum_size.y = 10
			heading = true
			continue
		col.add_child(UiKit.label(line, 15 if heading else 20, UiKit.DIM if heading else UiKit.INK))
		heading = false


## Crown Shards: one per best star, spent on three small capped upgrades.
## Today's challenge: the level, the modifier and what it pays.
func _daily(parent: Control) -> void:
	var v := UiKit.vbox(16)
	parent.add_child(v)
	_page_header(v, "menu.daily", "levels")
	var today := Game.daily_today()
	var card := UiKit.panel(24)
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.custom_minimum_size = Vector2(560, 0)
	v.add_child(card)
	var c := UiKit.vbox(12)
	card.add_child(c)
	if today.is_empty():
		var none := UiKit.label(tr("daily.locked"), 20, UiKit.DIM)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c.add_child(none)
		return
	var mod: Dictionary = Game.db.daily.modifiers[today.modifier]
	c.add_child(UiKit.label(today.date, 15, UiKit.DIM))
	c.add_child(UiKit.label(tr(Game.db.levels[today.level].name_key).to_upper(), 24, UiKit.GOLD))
	c.add_child(_ornament(300))
	c.add_child(UiKit.label(tr(mod.name_key), 22))
	var desc := UiKit.label(tr(mod.desc_key), 17, UiKit.DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.add_child(desc)
	var claimed := Game.save.daily_claimed(today.date)
	var reward := UiKit.hbox(10)
	reward.add_child(IconRect.new("star", 24, UiKit.GOLD if not claimed else UiKit.DIM))
	reward.add_child(UiKit.label(tr("daily.claimed") if claimed else tr("daily.reward"), 17, UiKit.DIM if claimed else UiKit.GOLD))
	c.add_child(reward)
	var play := UiKit.button(tr("daily.play"), Vector2(240, 52), true)
	play.icon = null
	play.pressed.connect(func(): Game.sfx_tap(); daily_chosen.emit(today))
	c.add_child(play)


func _shards(parent: Control) -> void:
	var v := UiKit.vbox(16)
	parent.add_child(v)
	_page_header(v, "menu.shards", "levels")
	var perks: Dictionary = Game.db.perks
	var free := Game.save.shards_free(perks)
	var top := UiKit.hbox(14)
	top.add_child(IconRect.new("star", 34, UiKit.GOLD))
	top.add_child(UiKit.label(tr("shards.available") % free, 26, UiKit.GOLD))
	v.add_child(top)
	var note := UiKit.label(tr("shards.explain"), 16, UiKit.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 640
	note.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(note)
	var row := UiKit.hbox(16)
	v.add_child(UiKit.scroller(row, true))
	for id in perks:
		var pk: Dictionary = perks[id]
		var rank := Game.save.perk_rank(id)
		var steps: Array = pk.ranks
		var card := UiKit.panel(18)
		card.custom_minimum_size = Vector2(290, 0)
		var c := UiKit.vbox(10)
		card.add_child(c)
		c.add_child(UiKit.label(tr(pk.name_key).to_upper(), 20, UiKit.GOLD))
		c.add_child(_ornament(240))
		var pips := UiKit.hbox(6)
		for i in steps.size():
			pips.add_child(IconRect.new("star", 22, UiKit.GOLD if i < rank else Color(0.3, 0.3, 0.3)))
		pips.add_child(UiKit.label(tr("shards.rank") % [rank, steps.size()], 15, UiKit.DIM))
		c.add_child(pips)
		var now := _perk_text(pk, rank)
		var next := _perk_text(pk, rank + 1) if rank < steps.size() else ""
		c.add_child(UiKit.label(now if next.is_empty() else (now + "  →  " + next if rank > 0 else next), 17))
		var b: Button
		if rank >= steps.size():
			b = UiKit.button(tr("shards.max"), Vector2(250, 48))
			b.disabled = true
		else:
			b = UiKit.button(tr("shards.buy") % int(steps[rank].cost), Vector2(250, 48), Game.save.can_buy_perk(id, perks))
			b.disabled = not Game.save.can_buy_perk(id, perks)
			b.pressed.connect(func():
				Game.sfx_tap()
				Game.save.buy_perk(id, perks)
				_rebuild())
		c.add_child(b)
		row.add_child(card)
	var refund := UiKit.button(tr("shards.refund"), Vector2(220, 48))
	refund.disabled = Game.save.data.perks.is_empty()
	refund.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	refund.pressed.connect(func():
		Game.sfx_tap()
		Game.save.refund_perks()
		_rebuild())
	v.add_child(refund)


## Every achievement as a card: gold star and date once earned, a lock and (for
## counting goals) progress until then.
func _achievements(parent: Control) -> void:
	var v := UiKit.vbox(14)
	parent.add_child(v)
	var ach := Achievements.new(Game.db.achievements, Game.save, Game.db.campaign.regions)
	ach.tower_defs = Game.db.towers
	var ids: Array = Game.db.achievements.keys().filter(func(id): return not id.begins_with("_"))
	var head := _page_header(v, "menu.achievements")
	head.add_child(UiKit.label(tr("ach.count") % [ach.unlocked_count(), ids.size()], 20, UiKit.DIM))
	var grid := GridContainer.new()
	grid.columns = 2 if UiKit.compact() else 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	v.add_child(UiKit.scroller(grid))
	for id in ids:
		var a: Dictionary = Game.db.achievements[id]
		var got := ach.unlocked(id)
		var card := UiKit.panel(12)
		card.custom_minimum_size = Vector2(360, 0)
		var row := UiKit.hbox(12)
		card.add_child(row)
		row.add_child(IconRect.new("star" if got else "lock", 30, UiKit.GOLD if got else UiKit.DIM))
		var col := UiKit.vbox(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(UiKit.label(tr(a.name_key), 19, UiKit.GOLD if got else Color(0.85, 0.85, 0.85)))
		var desc := UiKit.label(tr(a.desc_key), 14, UiKit.DIM)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size.x = 280
		col.add_child(desc)
		var p: Array = ach.progress(id)
		if got:
			col.add_child(UiKit.label(Time.get_date_string_from_unix_time(int(Game.save.data.achievements[id])), 13, UiKit.DIM))
		elif int(p[1]) > 0:
			col.add_child(UiKit.label("%d / %d" % [p[0], p[1]], 13, UiKit.DIM))
		row.add_child(col)
		if not got:
			card.modulate.a = 0.75
		grid.add_child(card)


## Codex: every tower with its tiers and specialisations, every enemy with
## its numbers, what it does and what beats it. All read from data/*.json.
func _codex(parent: Control) -> void:
	var small := UiKit.compact()
	var v := UiKit.vbox(12)
	parent.add_child(v)
	var head := _page_header(v, "menu.codex")
	for tab in ["towers", "enemies"]:
		var b := UiKit.button(tr("codex." + tab), Vector2(150 if small else 180, 44), tab == _codex_tab)
		b.pressed.connect(func():
			Game.sfx_tap()
			_codex_tab = tab
			_rebuild())
		head.add_child(b)
	var list := UiKit.vbox(10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := UiKit.scroller(list)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var db: Dictionary = Game.db.towers if _codex_tab == "towers" else Game.db.enemies
	for id in db:
		if id.begins_with("_"):
			continue
		if _codex_tab == "towers":
			list.add_child(_tower_card(id, db[id]))
		else:
			list.add_child(_enemy_card(id, db[id]))


func _codex_card() -> Array:
	var card := UiKit.panel(14)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := UiKit.hbox(14)
	card.add_child(row)
	return [card, row]


static func _wrap(text: String, size: int, color: Color) -> Label:
	var l := UiKit.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _tower_card(id: String, t: Dictionary) -> Control:
	var small := UiKit.compact()
	var cr := _codex_card()
	var row: HBoxContainer = cr[1]
	row.add_child(IconRect.new(id, 56 if small else 72, UiKit.GOLD))
	var col := UiKit.vbox(4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var title := UiKit.hbox(12)
	title.add_child(UiKit.label(tr(t.name_key), 22, UiKit.GOLD))
	var tags := "%s · %s" % [tr("dmg." + str(t.damage_type)), tr("codex.air" if t.get("targets_air", false) else "codex.ground")]
	title.add_child(UiKit.label(tags, 15, UiKit.DIM))
	col.add_child(title)
	col.add_child(_wrap(tr(t.role_key), 16, UiKit.INK))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 18 if not small else 10)
	grid.add_theme_constant_override("v_separation", 3)
	col.add_child(grid)
	for h in ["", "hud.damage", "codex.shots", "hud.range", "codex.cost", "codex.special"]:
		grid.add_child(UiKit.label(tr(h) if h != "" else "", 14, UiKit.DIM))
	var tiers: Array = []
	for i in t.levels.size():
		tiers.append([tr("codex.tier") % (i + 1), t.levels[i]])
	for b in t.get("branches", {}):
		tiers.append([tr(t.branches[b].name_key), t.branches[b]])
	for i in tiers.size():
		var st: Dictionary = tiers[i][1]
		var branch: bool = i >= t.levels.size()
		grid.add_child(UiKit.label(tiers[i][0], 15, UiKit.GOLD if branch else UiKit.INK))
		var dmg: String = str(int(st.damage))
		if int(st.get("multishot", 1)) > 1:
			dmg += "×%d" % int(st.multishot)
		grid.add_child(UiKit.label(dmg, 15))
		grid.add_child(UiKit.label("%.1f" % (1.0 / float(st.cooldown)), 15))
		grid.add_child(UiKit.label("%.1f m" % float(st.range), 15))
		grid.add_child(UiKit.label(str(int(st.cost)), 15))
		grid.add_child(UiKit.label(_tower_special(st), 14, UiKit.DIM))
	return cr[0]


static func _tower_special(s: Dictionary) -> String:
	var bits: Array[String] = []
	var T := TranslationServer
	if s.has("splash"):
		bits.append(T.translate("codex.splash") % float(s.splash))
	if s.has("slow"):
		bits.append(T.translate("codex.slow") % [int(round(float(s.slow) * 100.0)), float(s.get("slow_duration", 0.0))])
	if s.has("poison_dps"):
		bits.append(T.translate("codex.poison") % [int(s.poison_dps), float(s.get("poison_duration", 0.0))])
	if s.has("burn_dps"):
		bits.append(T.translate("codex.burn") % [int(s.burn_dps), float(s.get("burn_duration", 0.0))])
	if s.has("armor_pierce"):
		bits.append(T.translate("codex.pierce") % int(round(float(s.armor_pierce) * 100.0)))
	return ", ".join(bits) if bits.size() > 0 else "—"


func _enemy_card(id: String, e: Dictionary) -> Control:
	var small := UiKit.compact()
	var cr := _codex_card()
	var row: HBoxContainer = cr[1]
	var side := 96 if small else 128
	var pic := TextureRect.new()
	var path := "res://assets/ui/portraits/%s.jpg" % id
	if ResourceLoader.exists(path):
		pic.texture = load(path)
	pic.custom_minimum_size = Vector2(side, side)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	row.add_child(pic)
	var col := UiKit.vbox(4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var title := UiKit.hbox(12)
	title.add_child(UiKit.label(tr(e.name_key), 22, UiKit.GOLD))
	var tags: Array[String] = []
	if e.get("boss", false):
		tags.append(tr("codex.boss"))
	if e.get("flying", false):
		tags.append(tr("codex.flying"))
	if e.has("shield"):
		tags.append(tr("codex.shield") % int(e.shield))
	if e.has("regen"):
		tags.append(tr("codex.regen") % int(e.regen))
	if tags.size() > 0:
		title.add_child(UiKit.label(" · ".join(tags), 15, Color(1.0, 0.62, 0.45)))
	col.add_child(title)
	var stats := "%s %d   %s %.1f   %s %d%%   %s %d%%   %s %d   %s %d" % [
		tr("hud.health"), int(e.health), tr("hud.speed"), float(e.speed),
		tr("hud.armor"), int(round(float(e.armor) * 100.0)), tr("hud.resist"), int(round(float(e.magic_resist) * 100.0)),
		tr("codex.reward"), int(e.reward), tr("codex.leak"), int(e.leak)]
	col.add_child(_wrap(stats, 15, UiKit.INK))
	var dk: String = e.name_key + ".desc"
	if tr(dk) != dk:
		col.add_child(_wrap(tr(dk), 15, UiKit.DIM))
	var ck: String = e.name_key + ".counter"
	if tr(ck) != ck:
		col.add_child(_wrap(tr("codex.counter") % tr(ck), 15, Color(0.62, 0.86, 0.6)))
	return cr[0]


static func _perk_text(pk: Dictionary, rank: int) -> String:
	if rank <= 0:
		return "—"
	var v := float(pk.ranks[rank - 1].value)
	return TranslationServer.translate(pk.desc_key) % (int(round(v * 100.0)) if v < 1.0 else int(v))

