class_name MenuScreen
extends Node3D
## Title + level select over a slow fly-by of the Greenvale battlefield.

signal level_chosen(level_id: String)

var _layer: CanvasLayer
var _root: Control
var _cam: StrategyCamera
var _t := 0.0
var _page := "title"


func _init(page := "title") -> void:
	_page = page


func _ready() -> void:
	var level: Dictionary = Game.db.levels["greenvale_01"]
	add_child(WorldBuilder.new().build(level, TerrainField.new(level)))
	_cam = StrategyCamera.new()
	add_child(_cam)
	_cam.configure({"bounds": [-40, -30, 40, 30], "distance": 95.0, "pitch_deg": 38.0, "fov_deg": 36.0})
	_layer = CanvasLayer.new()
	add_child(_layer)
	Game.locale_changed.connect(_rebuild)
	_rebuild()


func _process(delta: float) -> void:
	_t += delta
	_cam.yaw_deg = 20.0 + sin(_t * 0.05) * 25.0
	_cam.jump_to(Vector2(sin(_t * 0.04) * 22.0, cos(_t * 0.033) * 14.0))


func _rebuild() -> void:
	if _root:
		_root.queue_free()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.04, 0.38)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	var margins := UiKit.safe_margins(_root, 28.0)
	_root.add_child(margins)
	if _page == "title":
		_title(margins)
	else:
		_levels(margins)


func _title(parent: Control) -> void:
	var v := UiKit.vbox(10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(v)
	var title := UiKit.label(tr("app.title"), 96, UiKit.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 14)
	v.add_child(title)
	var sub := UiKit.label(tr("app.subtitle").to_upper(), 30)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var tag := UiKit.label(tr("app.tagline"), 20, UiKit.DIM)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tag)
	var gap := Control.new()
	gap.custom_minimum_size.y = 36
	v.add_child(gap)
	var play := UiKit.button(tr("menu.play"), Vector2(280, 68), true)
	play.add_theme_font_size_override("font_size", 26)
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play.pressed.connect(func(): _page = "levels"; _rebuild())
	v.add_child(play)
	var lang := UiKit.button(tr("menu.language"), Vector2(280, 50))
	lang.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lang.pressed.connect(Game.toggle_locale)
	v.add_child(lang)


func _levels(parent: Control) -> void:
	var v := UiKit.vbox(18)
	parent.add_child(v)
	var head := UiKit.hbox(14)
	var back := UiKit.button(tr("menu.back"), Vector2(120, 50))
	back.pressed.connect(func(): _page = "title"; _rebuild())
	head.add_child(back)
	head.add_child(UiKit.label("ELDORIA", 34, UiKit.GOLD))
	v.add_child(head)
	var row := UiKit.hbox(16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	for region in Game.db.campaign.regions:
		var card := UiKit.panel(16)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var col := UiKit.vbox(10)
		card.add_child(col)
		col.add_child(UiKit.label(tr(region.name_key), 24, UiKit.GOLD if not region.get("locked", false) else UiKit.DIM))
		if region.get("locked", false) or region.levels.is_empty():
			var lock := UiKit.hbox(8)
			lock.add_child(IconRect.new("lock", 22, UiKit.DIM))
			lock.add_child(UiKit.label(tr("region.locked"), 16, UiKit.DIM))
			col.add_child(lock)
			card.modulate.a = 0.75
		for level_id in region.levels:
			var stars := Game.save.stars_for(level_id)
			var b := UiKit.button(tr(Game.db.levels[level_id].name_key), Vector2(220, 60), true)
			b.pressed.connect(func(): level_chosen.emit(level_id))
			col.add_child(b)
			var srow := UiKit.hbox(4)
			for i in 3:
				srow.add_child(IconRect.new("star", 26, UiKit.GOLD if i < stars else Color(0.3, 0.3, 0.3)))
			col.add_child(srow)
			col.add_child(UiKit.label(tr("level.best") % stars if stars > 0 else tr("level.unplayed"), 15, UiKit.DIM))
		row.add_child(card)
