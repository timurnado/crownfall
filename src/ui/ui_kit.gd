class_name UiKit
extends RefCounted
## Shared look for all screens: dark translucent panels, warm gold accents.

const INK := Color(0.96, 0.92, 0.84)
const DIM := Color(0.72, 0.69, 0.63)
const GOLD := Color(1.0, 0.82, 0.38)
const RED := Color(0.92, 0.3, 0.25)
const GREEN := Color(0.5, 0.86, 0.4)
const PANEL := Color(0.06, 0.07, 0.08, 0.8)


static func box(bg: Color, radius := 10, border := Color(1, 0.85, 0.5, 0.22), pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(1)
	s.border_color = border
	s.set_content_margin_all(pad)
	return s


static var _shared_boxes := {}

## A box shared by every caller with the same look (buttons, panels): a panel
## of ten buttons no longer makes fifty style boxes. Never change the result;
## use box() for one that is changed afterwards.
static func shared_box(bg: Color, radius := 10, border := Color(1, 0.85, 0.5, 0.22), pad := 10) -> StyleBoxFlat:
	var key := "%s|%d|%s|%d" % [bg, radius, border, pad]
	if not _shared_boxes.has(key):
		_shared_boxes[key] = box(bg, radius, border, pad)
	return _shared_boxes[key]


static var _no_focus := StyleBoxEmpty.new()


static func panel(pad := 10) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", shared_box(PANEL, 12, Color(1, 0.85, 0.5, 0.22), pad))
	return p


static func label(text: String, size := 18, color := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 4)
	return l


static func style_button(b: Button, accent := false) -> void:
	var base := Color(0.2, 0.15, 0.07, 0.92) if accent else Color(0.1, 0.11, 0.12, 0.88)
	var edge := Color(1, 0.82, 0.4, 0.75) if accent else Color(1, 0.85, 0.5, 0.25)
	b.add_theme_stylebox_override("normal", shared_box(base, 10, edge, 8))
	b.add_theme_stylebox_override("hover", shared_box(base.lightened(0.08), 10, edge, 8))
	b.add_theme_stylebox_override("pressed", shared_box(base.lightened(0.18), 10, GOLD, 8))
	b.add_theme_stylebox_override("disabled", shared_box(Color(0.08, 0.08, 0.08, 0.6), 10, Color(1, 1, 1, 0.08), 8))
	b.add_theme_stylebox_override("focus", _no_focus)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_disabled_color", Color(0.66, 0.63, 0.58))
	b.add_theme_font_size_override("font_size", 18)
	b.focus_mode = Control.FOCUS_NONE
	if not b.has_meta("springs"):  # restyled buttons connect once
		b.set_meta("springs", true)
		b.button_down.connect(_spring.bind(b, 0.94, 0.06))
		b.button_up.connect(_spring.bind(b, 1.0, 0.16))


## Buttons give under the finger and spring back.
static func _spring(b: Button, to: float, time: float) -> void:
	if not b.is_inside_tree():
		return
	b.pivot_offset = b.size * 0.5
	var old: Tween = b.get_meta("spring") if b.has_meta("spring") else null
	if old and old.is_valid():
		old.kill()
	var tw := b.create_tween().set_ignore_time_scale()
	tw.tween_property(b, "scale", Vector2(to, to), time).set_trans(Tween.TRANS_BACK if to == 1.0 else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	b.set_meta("spring", tw)


## A quick swell to draw the eye to something that changed.
static func pulse(c: Control, amount := 1.25, time := 0.25) -> void:
	c.pivot_offset = c.size * 0.5
	var old: Tween = c.get_meta("pulse") if c.has_meta("pulse") else null
	if old and old.is_valid():
		old.kill()
	c.scale = Vector2(amount, amount)
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	c.set_meta("pulse", tw)


static func button(text: String, min_size := Vector2(120, 52), accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	style_button(b, accent)
	return b


## Square button showing a vector icon, with an optional caption underneath.
static func icon_button(icon: String, side := 56.0, caption := "") -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(side, side + (18.0 if caption != "" else 0.0))
	style_button(b)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	var ic := IconRect.new(icon, side * 0.55)
	ic.name = "Icon"
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	if caption != "":
		var l := label(caption, 14, GOLD)
		l.name = "Caption"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
	b.add_child(v)
	return b


static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep := 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


## True on short screens (phones after UI scaling): layouts tighten up.
static func compact() -> bool:
	var root := (Engine.get_main_loop() as SceneTree).root
	return root.get_visible_rect().size.y < 560.0


## Wraps content in a scroll area that works with touch drags.
static func scroller(content: Control, horizontal := false) -> ScrollContainer:
	var sc := TouchScroll.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if horizontal else ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if horizontal else ScrollContainer.SCROLL_MODE_AUTO
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.scroll_deadzone = 8
	sc.add_child(content)
	return sc


## Simulated safe-area insets in canvas units (left, top, right, bottom) for
## testing phone layouts on desktop. Set from the command line by Game.
static var debug_insets := Vector4.ZERO


## Insets for notches, Dynamic Island and the home indicator, in canvas units.
static func safe_insets() -> Vector4:
	if debug_insets != Vector4.ZERO:
		return debug_insets
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var screen := Vector2(DisplayServer.screen_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if safe.size.x <= 0.0 or screen.x <= 0.0:
		return Vector4.ZERO
	var root := (Engine.get_main_loop() as SceneTree).root
	var k := root.get_visible_rect().size.x / screen.x
	return Vector4(safe.position.x * k, safe.position.y * k, maxf(0.0, screen.x - safe.end.x) * k, maxf(0.0, screen.y - safe.end.y) * k)


## Margins that respect notches / rounded corners on phones.
static func safe_margins(_node: Control, base := 14.0) -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ins := safe_insets()
	m.add_theme_constant_override("margin_left", int(base + ins.x))
	m.add_theme_constant_override("margin_top", int(base + ins.y))
	m.add_theme_constant_override("margin_right", int(base + ins.z))
	m.add_theme_constant_override("margin_bottom", int(base + ins.w))
	return m
