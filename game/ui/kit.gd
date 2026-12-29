class_name UiKit
extends RefCounted
## Palette, thème et petits composants d'interface.

const INK := Color("24324a")
const INK_SOFT := Color("56657d")
const CREAM := Color("fff8ec")
const SKY := Color("dfeaf4")
const ACCENT := Color("ff8a4c")
const ACCENT_DARK := Color("b8480f")
const TEAL := Color("1f7f7c")
const LINE := Color("24324a", 0.12)

static var _theme: Theme
static var _fonts := {}


static func font(weight := 700) -> Font:
	if not _fonts.has(weight):
		var f := FontVariation.new()
		f.base_font = load("res://fonts/Nunito.ttf")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[weight] = f
	return _fonts[weight]


static func flat(color: Color, radius := 18, pad := Vector2(24, 18)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	s.anti_aliasing_size = 0.8
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font(700)
	t.default_font_size = 24
	t.set_color("font_color", "Label", INK)
	var panel := flat(CREAM, 24, Vector2(32, 28))
	panel.shadow_color = Color("24324a", 0.18)
	panel.shadow_size = 18
	panel.shadow_offset = Vector2(0, 8)
	t.set_stylebox("panel", "PanelContainer", panel)
	for type: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, flat(Color("24324a", 0.07), 16, Vector2(24, 13)))
		t.set_stylebox("hover", type, flat(Color("24324a", 0.14), 16, Vector2(24, 13)))
		t.set_stylebox("pressed", type, flat(Color("24324a", 0.22), 16, Vector2(24, 13)))
		t.set_stylebox("disabled", type, flat(Color("24324a", 0.03), 16, Vector2(24, 13)))
		var focus := flat(Color.TRANSPARENT, 18, Vector2(24, 13))
		focus.set_border_width_all(4)
		focus.border_color = ACCENT
		focus.set_expand_margin_all(3)
		t.set_stylebox("focus", type, focus)
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, type, INK)
		t.set_color("font_disabled_color", type, Color("24324a", 0.4))
		t.set_font("font", type, font(800))
	t.set_type_variation("Primary", "Button")
	t.set_stylebox("normal", "Primary", flat(ACCENT, 20, Vector2(34, 17)))
	t.set_stylebox("hover", "Primary", flat(ACCENT.lightened(0.14), 20, Vector2(34, 17)))
	t.set_stylebox("pressed", "Primary", flat(ACCENT.darkened(0.08), 20, Vector2(34, 17)))
	t.set_font_size("font_size", "Primary", 30)
	t.set_font("font", "Primary", font(900))
	var pf := flat(Color.TRANSPARENT, 22, Vector2(34, 17))
	pf.set_border_width_all(4)
	pf.border_color = INK
	pf.set_expand_margin_all(4)
	t.set_stylebox("focus", "Primary", pf)
	var track := flat(Color("24324a", 0.14), 6, Vector2(0, 5))
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", flat(ACCENT, 6, Vector2(0, 5)))
	t.set_stylebox("grabber_area_highlight", "HSlider", flat(ACCENT, 6, Vector2(0, 5)))
	t.set_icon("grabber", "HSlider", knob(INK))
	t.set_icon("grabber_highlight", "HSlider", knob(ACCENT_DARK))
	t.set_stylebox("background", "ProgressBar", flat(Color("24324a", 0.12), 7, Vector2.ZERO))
	t.set_stylebox("fill", "ProgressBar", flat(TEAL, 7, Vector2.ZERO))
	var bar := flat(Color("24324a", 0.25), 5, Vector2(5, 5))
	t.set_stylebox("grabber", "VScrollBar", bar)
	t.set_stylebox("grabber_highlight", "VScrollBar", flat(ACCENT, 5, Vector2(5, 5)))
	t.set_stylebox("grabber_pressed", "VScrollBar", flat(ACCENT, 5, Vector2(5, 5)))
	t.set_stylebox("scroll", "VScrollBar", flat(Color("24324a", 0.05), 5, Vector2(5, 5)))
	_theme = t
	return t


static func knob(color: Color) -> ImageTexture:
	var img := Image.create(30, 30, false, Image.FORMAT_RGBA8)
	for y in 30:
		for x in 30:
			var d := Vector2(x - 14.5, y - 14.5).length()
			img.set_pixel(x, y, Color(color, clampf(14.0 - d, 0.0, 1.0)) if d > 7.0 else Color(CREAM.lerp(color, clampf(d - 6.0, 0.0, 1.0)), 1.0))
	return ImageTexture.create_from_image(img)


static func text(content: String, size := 24, weight := 700, color := INK) -> Label:
	var l := Label.new()
	l.text = content
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func wrapped(content: String, size := 22, color := INK_SOFT) -> Label:
	var l := text(content, size, 600, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(content: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = content
	if primary:
		b.theme_type_variation = "Primary"
	b.pressed.connect(func() -> void:
		Sfx.play("click")
		action.call())
	b.focus_entered.connect(func() -> void: Sfx.play("hover"))
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			b.grab_focus())
	return b


static func vbox(gap := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v


static func hbox(gap := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return h


static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Symbole de difficulté : forme + couleur (jamais la couleur seule).
class DiffIcon extends Control:
	var difficulty := "bleue"

	func _init(d := "bleue", size_ := 26.0) -> void:
		difficulty = d
		custom_minimum_size = Vector2.ONE * size_
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Color = StationData.DIFF_COLORS.get(difficulty, Color.GRAY)
		var m := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		match difficulty:
			"verte":
				draw_circle(m, r, c, true, -1.0, true)
			"bleue":
				draw_rect(Rect2(m - Vector2.ONE * r * 0.86, Vector2.ONE * r * 1.72), c)
			"rouge":
				draw_colored_polygon(PackedVector2Array([m + Vector2(0, -r), m + Vector2(r, r * 0.8), m + Vector2(-r, r * 0.8)]), c)
			"noire":
				draw_colored_polygon(PackedVector2Array([m + Vector2(0, -r), m + Vector2(r, 0), m + Vector2(0, r), m + Vector2(-r, 0)]), c)
			_:
				for i in 3:
					draw_rect(Rect2(m + Vector2(-r + i * r * 0.75, -r * 0.3), Vector2(r * 0.5, r * 0.6)), c)


static func key_name(action: String, pad: bool) -> String:
	for e in InputMap.action_get_events(action):
		if pad and e is InputEventJoypadButton:
			return {0: "A", 1: "B", 2: "X", 3: "Y", 4: "Select", 6: "Start", 9: "LB", 10: "RB", 7: "L3", 8: "R3", 11: "Haut", 12: "Bas", 13: "Gauche", 14: "Droite"}.get((e as InputEventJoypadButton).button_index, "?")
		if not pad and e is InputEventKey:
			var k := e as InputEventKey
			if k.physical_keycode != 0:
				return OS.get_keycode_string(DisplayServer.keyboard_get_label_from_physical(k.physical_keycode))
			return {KEY_SPACE: "Espace", KEY_ESCAPE: "Échap", KEY_TAB: "Tab", KEY_ENTER: "Entrée"}.get(k.keycode, OS.get_keycode_string(k.keycode))
	return "?"
