class_name Hud
extends Control
## Affichage en glisse : peu d'infos, lisibles d'un coup d'œil.

var _speed := UiKit.text("0", 64, 900, UiKit.CREAM)
var _alt := UiKit.text("", 24, 700, UiKit.CREAM)
var _piste_panel := PanelContainer.new()
var _piste := UiKit.text("", 28, 800)
var _piste_sub := UiKit.text("", 19, 600, UiKit.INK_SOFT)
var _icon := UiKit.DiffIcon.new("bleue", 30.0)
var _clock := UiKit.text("", 24, 800, UiKit.CREAM)
var _prompt_panel := PanelContainer.new()
var _prompt := UiKit.text("", 24, 700)
var _prompt_key := UiKit.text("", 22, 900, UiKit.CREAM)
var _toasts := UiKit.vbox(12)
var _slalom := UiKit.text("", 34, 900, UiKit.CREAM)
var _mode := UiKit.text("", 22, 800, UiKit.CREAM)
var _help := PanelContainer.new()
var _help_box := UiKit.vbox(6)
var _shown_run := "?"
var _pad := false


func _init() -> void:
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	UiKit.full(self)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(UiKit.full(margin))
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(layer)

	# Vitesse et altitude, en bas à gauche
	var left := UiKit.vbox(-6)
	left.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(left)
	left.add_child(_mode)
	var row := UiKit.hbox(8)
	left.add_child(row)
	row.add_child(_speed)
	var unit := UiKit.text("km/h", 24, 800, UiKit.CREAM)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	unit.custom_minimum_size.y = 44
	row.add_child(unit)
	left.add_child(_alt)

	# Piste actuelle, en haut à gauche
	_piste_panel.add_theme_stylebox_override("panel", UiKit.flat(Color(UiKit.CREAM, 0.94), 18, Vector2(20, 12)))
	_piste_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	layer.add_child(_piste_panel)
	var pr := UiKit.hbox(14)
	_piste_panel.add_child(pr)
	pr.add_child(_icon)
	var pv := UiKit.vbox(-4)
	pr.add_child(pv)
	pv.add_child(_piste)
	pv.add_child(_piste_sub)
	_piste_panel.modulate.a = 0.0

	_clock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_clock.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	layer.add_child(_clock)

	_slalom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_slalom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	layer.add_child(_slalom)

	# Action possible, en bas au centre
	_prompt_panel.add_theme_stylebox_override("panel", UiKit.flat(Color(UiKit.CREAM, 0.96), 20, Vector2(16, 11)))
	_prompt_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_prompt_panel)
	var hb := UiKit.hbox(14)
	_prompt_panel.add_child(hb)
	var cap := PanelContainer.new()
	cap.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK, 10, Vector2(14, 4)))
	cap.add_child(_prompt_key)
	hb.add_child(cap)
	hb.add_child(_prompt)
	_prompt_panel.visible = false

	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toasts.grow_vertical = Control.GROW_DIRECTION_BOTH
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_toasts)

	_help.add_theme_stylebox_override("panel", UiKit.flat(Color(UiKit.CREAM, 0.94), 20, Vector2(24, 18)))
	_help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_help.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help.add_child(_help_box)
	layer.add_child(_help)
	for l: Label in [_speed, unit, _alt, _clock, _slalom, _mode]:
		l.add_theme_color_override("font_outline_color", Color(UiKit.INK, 0.72))
		l.add_theme_constant_override("outline_size", 10)
	show_help(Save.settings.map_help, false)


func show_help(on: bool, pad: bool) -> void:
	_pad = pad
	_help.visible = on
	for c in _help_box.get_children():
		c.queue_free()
	var moves := "Stick gauche" if pad else "%s / %s" % [UiKit.key_name("steer_left", false), UiKit.key_name("steer_right", false)]
	var rows := [
		[moves, "Tourner"],
		["RT" if pad else UiKit.key_name("tuck", false), "Pousser, prendre de la vitesse"],
		["LT" if pad else UiKit.key_name("brake", false), "Freiner"],
		[UiKit.key_name("jump", pad), "Sauter (garder pour plus haut)"],
		[UiKit.key_name("skins", pad), "Peaux de phoque, pour remonter"],
		[UiKit.key_name("map", pad), "Carte et téléportation"],
		[UiKit.key_name("photo", pad), "Mode photo"],
		[UiKit.key_name("respawn", pad), "Revenir sur la piste"],
		[UiKit.key_name("help", pad), "Masquer cette aide"],
	]
	for r: Array in rows:
		var h := UiKit.hbox(14)
		var k := UiKit.text(r[0], 19, 900)
		k.custom_minimum_size.x = 118
		h.add_child(k)
		h.add_child(UiKit.text(r[1], 19, 600, UiKit.INK_SOFT))
		_help_box.add_child(h)


func refresh(s: Skier, act: Activities, sky: SkyCycle, station: StationData, riding: Lift) -> void:
	_speed.text = str(roundi((riding.speed if riding else s.speed()) * 3.6))
	_alt.text = "%d m" % roundi(station.real_altitude(s.pos.y))
	_clock.text = "%s   %s" % [sky.clock(), sky.label()]
	_mode.text = "Peaux de phoque" if s.mode == Skier.Mode.PEAUX and riding == null else ""
	var run := act.current_run
	var name_: String = riding.title() if riding else (run.get("name", "") if not run.is_empty() else ("Hors-piste" if not s.on_piste else ""))
	if name_ != _shown_run:
		_shown_run = name_
		if name_ != "":
			_piste.text = name_
			if riding:
				_icon.visible = false
				_piste_sub.text = "%d m, dénivelé %d m" % [int(riding.info.length_m), int(riding.info.vertical_m)]
			elif run.is_empty():
				_icon.visible = false
				_piste_sub.text = "Neige naturelle"
			else:
				_icon.visible = true
				_icon.difficulty = run.difficulty
				_icon.queue_redraw()
				_piste_sub.text = "%s, %s" % [StationData.DIFF_LABELS[run.difficulty], length_text(run.info.length_m)]
			_piste_panel.reset_size()
		var tw := create_tween()
		tw.tween_property(_piste_panel, "modulate:a", 1.0 if name_ != "" else 0.0, 0.25)
	if act.slalom >= 0:
		_slalom.text = "Porte %d / %d" % [act.slalom_gate + 1, (station.doc.slaloms[act.slalom].gates as Array).size()]
	else:
		_slalom.text = ""


static func length_text(m: float) -> String:
	return ("%.1f km" % (m / 1000.0)).replace(".", ",") if m >= 1000.0 else "%d m" % int(m)


func prompt(action: String, content: String) -> void:
	_prompt_panel.visible = content != ""
	if content != "" and _prompt.text != content:
		_prompt.text = content
		_prompt_panel.reset_size()
	if action != "":
		_prompt_key.text = UiKit.key_name(action, _pad)


func toast(title: String, content: String, color: Color) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.flat(Color(UiKit.CREAM, 0.97), 18, Vector2(20, 13)))
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	var h := UiKit.hbox(16)
	p.add_child(h)
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(18, 18)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.add_theme_stylebox_override("panel", UiKit.flat(color, 9, Vector2.ZERO))
	h.add_child(dot)
	var v := UiKit.vbox(-2)
	h.add_child(v)
	v.add_child(UiKit.text(title, 24, 900))
	v.add_child(UiKit.text(content, 20, 600, UiKit.INK_SOFT))
	_toasts.add_child(p)
	if _toasts.get_child_count() > 4:
		_toasts.get_child(0).queue_free()
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.2)
	tw.tween_interval(4.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)
