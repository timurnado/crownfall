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


static func panel(pad := 10) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(PANEL, 12, Color(1, 0.85, 0.5, 0.22), pad))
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
	b.add_theme_stylebox_override("normal", box(base, 10, edge, 8))
	b.add_theme_stylebox_override("hover", box(base.lightened(0.08), 10, edge, 8))
	b.add_theme_stylebox_override("pressed", box(base.lightened(0.18), 10, GOLD, 8))
	b.add_theme_stylebox_override("disabled", box(Color(0.08, 0.08, 0.08, 0.6), 10, Color(1, 1, 1, 0.08), 8))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_disabled_color", Color(0.5, 0.48, 0.45))
	b.add_theme_font_size_override("font_size", 18)
	b.focus_mode = Control.FOCUS_NONE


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


## Margins that respect notches / rounded corners on phones.
static func safe_margins(node: Control, base := 14.0) -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var screen := Vector2(DisplayServer.screen_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var vp := node.get_viewport().get_visible_rect().size if node.is_inside_tree() else Vector2(1280, 720)
	var k := vp.x / maxf(screen.x, 1.0)
	var l := base
	var t := base
	var r := base
	var b := base
	if OS.has_feature("mobile") and safe.size.x > 0.0:
		l += safe.position.x * k
		t += safe.position.y * k
		r += maxf(0.0, screen.x - safe.end.x) * k
		b += maxf(0.0, screen.y - safe.end.y) * k
	m.add_theme_constant_override("margin_left", int(l))
	m.add_theme_constant_override("margin_top", int(t))
	m.add_theme_constant_override("margin_right", int(r))
	m.add_theme_constant_override("margin_bottom", int(b))
	return m
