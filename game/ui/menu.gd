class_name Menu
extends Control
## Accueil : un volet d'encre pour choisir, le plan peint de la station choisie pour rêver.
## Pendant le chargement, les pistes se tracent sur le plan ; « Chausser les skis » plonge dedans.

signal chosen(id: String)
signal play

const HOURS := [["Matin", 8.6], ["Midi", 12.4], ["Couchant", 16.9], ["Nuit", 21.0]]
const WIDE := 460.0
const PAUSE := 0.28              ## on parcourt la liste sans charger chaque station

var current := ""
var hour := 0
var weather := 0                 ## 0 = changeante, puis SkyCycle.Weather + 1

var _main: Node
var _signs := {}
var _side := PanelContainer.new()
var _list := UiKit.vbox(UiKit.S1)
var _strip := PanelContainer.new()
var _name := UiKit.title("", UiKit.T_SCREEN)
var _place := UiKit.soft("", UiKit.T_BODY)
var _tag := UiKit.wrapped("", UiKit.T_BODY, UiKit.SNOW)
var _facts := HFlowContainer.new()
var _state := UiKit.soft("")
var _bar := Control.new()
var _go: Button
var _plan: PlanScene
var _reader: Thread              ## lit le plan de la station
var _reading := ""
var _outlines: Thread            ## silhouettes des six montagnes
var _wish := ""                  ## station visée au clavier, pas encore chargée
var _wish_wait := 0.0
var _loading := false
var _part := 0.0
var _began := 0
var _journal_later := false
var _go_later := false           ## « Chausser les skis » demandé avant la fin du chargement
var _resting := false
var _reveal := 0.0


func _init(main: Node) -> void:
	_main = main
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	UiKit.full(self)
	var back := ColorRect.new()
	back.color = UiKit.SKY
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UiKit.full(back))

	_side.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK, 0, Vector2(UiKit.S5, UiKit.S4)))
	_side.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_side.custom_minimum_size.x = WIDE
	add_child(_side)
	var v := UiKit.vbox(UiKit.S2)
	_side.add_child(v)
	v.add_child(UiKit.title("Grand Domaine", UiKit.T_SCREEN))
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_list)
	for id in StationData.list_ids():
		var s := StationSign.new(PlanData.header(id))
		s.pressed.connect(select.bind(id))
		s.focus_entered.connect(func() -> void:
			if id != current:
				_wish = id
				_wish_wait = PAUSE)
		_signs[id] = s
		_list.add_child(s)
	v.add_child(UiKit.rule())
	var hours := UiKit.Dial.new("Départ", hour, HOURS.map(func(h: Array) -> String: return h[0]))
	hours.changed.connect(func(x: float) -> void: hour = int(x))
	v.add_child(hours)
	var skies := UiKit.Dial.new("Météo", weather, ["Changeante"] + SkyCycle.WEATHER_NAMES)
	skies.changed.connect(func(x: float) -> void: weather = int(x))
	v.add_child(skies)
	v.add_child(UiKit.rule())
	var foot := GridContainer.new()
	foot.columns = 2
	foot.add_theme_constant_override("h_separation", UiKit.S2)
	foot.add_theme_constant_override("v_separation", 0)
	v.add_child(foot)
	for a: Array in [["Carnet", _open_journal, "carnet"], ["Réglages", _main.open_settings, "reglages"], ["Crédits", _main.open_credits, "credits"], ["Quitter", _main.quit_game, "quitter"]]:
		var b := UiKit.button(a[0], a[1], false, a[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(b)

	_strip.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK, 0, Vector2(UiKit.S6, UiKit.S4)))
	_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_strip.offset_left = WIDE
	add_child(_strip)
	var row := UiKit.hbox(UiKit.S6)
	_strip.add_child(row)
	var words := UiKit.vbox(UiKit.S1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_stretch_ratio = 1.0
	row.add_child(words)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(_name)
	words.add_child(_place)
	words.add_child(_tag)
	var right := UiKit.vbox(UiKit.S3)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.15
	row.add_child(right)
	_facts.add_theme_constant_override("h_separation", UiKit.S5)
	right.add_child(_facts)
	right.add_child(UiKit.spacer())
	_bar.custom_minimum_size.y = 6
	_bar.draw.connect(_draw_bar)
	right.add_child(_bar)
	var act := UiKit.hbox(UiKit.S4)
	right.add_child(act)
	_go = UiKit.button("Chausser les skis", _want_play, true)
	act.add_child(_go)
	_state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act.add_child(_state)

	visibility_changed.connect(_on_shown)
	_outlines = Thread.new()
	_outlines.start(_read_outlines)


func _exit_tree() -> void:
	for t: Thread in [_reader, _outlines]:
		if t:
			t.wait_to_finish()


func _read_outlines() -> void:
	for id: String in _signs:
		var line := PlanData.skyline(id)
		(_signs[id] as StationSign).put_line.call_deferred(line)


## Ouvre le carnet dès que la station choisie est prête.
func _open_journal() -> void:
	if _journal_later:
		return
	_journal_later = true
	while not _main.loaded():
		await get_tree().process_frame
	_journal_later = false
	if visible and not _main.ui_open():
		_main.open_journal()


# ---------------------------------------------------------------- choix

func select(id: String) -> void:
	_wish = ""
	if not _signs.has(id):
		return
	for k: String in _signs:
		(_signs[k] as StationSign).choose(k == id)
	if id == current:
		return
	current = id
	_go_later = false
	var h := PlanData.header(id)
	_name.text = h.name
	_place.text = "%s, %s" % [h.region, h.country]
	_tag.text = h.tagline
	for c in _facts.get_children():
		_facts.remove_child(c)
		c.queue_free()
	var f := PlanData.facts(id)
	for x: Array in [[UiKit.number(f.named), "pistes nommées"], [UiKit.number(f.lifts), "remontées"], [UiKit.metres(f.low), "au plus bas"], [UiKit.metres(f.top), "au plus haut"]]:
		_facts.add_child(UiKit.figure(x[0], x[1], 40))
	_read_plan()
	chosen.emit(id)


func _read_plan() -> void:
	_reveal = 0.0
	var ready_ := PlanData.cached(current)
	if ready_:
		_show_plan(ready_)
	elif _reader == null:
		_reading = current
		_reader = Thread.new()
		_reader.start(PlanData.read.bind(current))


func _show_plan(p: PlanData) -> void:
	if not visible or _main.state != Main.State.MENU:
		PlanData.keep(p)
		return
	_plan = PlanScene.take(self)
	move_child(_plan, 1)
	_plan.show_station(p)
	_plan.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_plan.position = Vector2.ZERO
	_plan.names_max = 14
	_plan.trail = Trail.on_relief(p)
	_plan.visible = true
	_plan.ink_reveal = _reveal
	_frame_plan()
	if not UiKit.calm():
		_plan.modulate.a = 0.0
		_plan.create_tween().tween_property(_plan, "modulate:a", 1.0, UiKit.D_LONG)


## Cadre la station dans la part d'écran que les panneaux laissent libre.
func _frame_plan() -> void:
	if _plan == null or _plan.get_parent() != self or _plan.data == null:
		return
	var free := Rect2(WIDE, 0, size.x - WIDE, size.y - _strip.size.y)
	if _go_later or _resting:
		free = Rect2(0 if _go_later else WIDE, 0, size.x - (0.0 if _go_later else WIDE), size.y)
	_plan.size = free.size
	var p := _plan.home(1.06)
	_plan.size = size
	p.span *= size.y / free.size.y
	p.shift = Vector2(free.get_center().x / size.x - 0.5, 0.5 - free.get_center().y / size.y)
	_plan.put_pose(p)
	_plan.keep_out = [Rect2(0, 0, free.position.x, size.y), Rect2(0, free.end.y, size.x, size.y)]


func pose() -> Dictionary:
	return _plan.pose() if _plan and _plan.get_parent() == self else {}


# ---------------------------------------------------------------- état

func set_state(loading: bool, percent: float) -> void:
	if loading and not _loading:
		_began = Time.get_ticks_msec()
	if _loading and not loading:
		Save.progress["chargement"] = Time.get_ticks_msec() - _began
	_loading = loading
	_state.text = "" if loading else ("Pas encore explorée" if percent < 0.5 else "Explorée à %d\u00a0%%" % roundi(percent))
	_go.disabled = false
	if not loading:
		if _go_later:
			_go_later = false
			_panels(true)
			play.emit()
		elif not _resting and visible and (get_viewport().gui_get_focus_owner() == null):
			_go.grab_focus()


func _want_play() -> void:
	if not _loading:
		play.emit()
		return
	_go_later = true
	_panels(false)
	_state.text = "On prépare les pistes"
	_frame_plan()


func _panels(on: bool) -> void:
	_side.visible = on
	_go.visible = on
	_facts.visible = on
	_tag.visible = on
	_strip.offset_left = WIDE if on else 0.0
	_strip.offset_right = 0.0
	_strip.offset_top = 0.0


## Un écran s'ouvre par-dessus : on garde le plan, on range le reste.
func rest(on: bool) -> void:
	_resting = on
	_side.visible = not on
	_strip.visible = not on
	if not on:
		_go.grab_focus()


## L'heure et le temps choisis ici s'appliquent au départ.
func apply_sky(sky: SkyCycle) -> void:
	sky.hour = HOURS[hour][1]
	sky.auto_weather = weather == 0
	sky.set_weather(maxi(0, weather - 1), true)
	sky.apply()


func _on_shown() -> void:
	get_viewport().disable_3d = visible
	if visible:
		_go_later = false
		_panels(true)
		if current != "":
			_read_plan()
			_reveal = 1.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		_fit.call_deferred()


func _fit() -> void:
	var tall := clampf((size.y - 440.0) / maxf(_signs.size(), 1.0), 50.0, 92.0)
	for s: StationSign in _signs.values():
		s.custom_minimum_size.y = tall
	_tag.visible = size.y > 800.0 and not _go_later
	_frame_plan.call_deferred()


func _process(delta: float) -> void:
	if _reader and not _reader.is_alive():
		var p: PlanData = _reader.wait_to_finish()
		_reader = null
		if _reading == current:
			_show_plan(p)
		else:
			_read_plan()
	if _outlines and not _outlines.is_alive():
		_outlines.wait_to_finish()
		_outlines = null
	if not visible:
		return
	if _wish != "":
		_wish_wait -= delta
		if _wish_wait <= 0.0:
			select(_wish)
	var usual := maxf(1500.0, float(Save.progress.get("chargement", 5000)))
	_part = clampf((Time.get_ticks_msec() - _began) / usual, 0.0, 0.96) if _loading else 1.0
	_bar.queue_redraw()
	if _plan and _plan.get_parent() == self:
		_reveal = move_toward(_reveal, _part, delta / UiKit.time(1.2))
		if _plan.ink_reveal != _reveal:
			_plan.ink_reveal = _reveal
			_plan.refresh()
		if _strip.size.y != _strip_h or size != _seen:
			_strip_h = _strip.size.y
			_seen = size
			_frame_plan()


var _strip_h := 0.0
var _seen := Vector2.ZERO


func _draw_bar() -> void:
	if _loading:
		_bar.draw_rect(Rect2(0, 0, _bar.size.x, 6), UiKit.WELL)
		_bar.draw_rect(Rect2(0, 0, _bar.size.x * _part, 6), UiKit.SNOW)


## Une station dans la liste : son nom et la silhouette réelle de sa montagne, vue du sud.
class StationSign extends Button:
	var head: Dictionary
	var _line := PackedFloat32Array()
	var _on := false

	func _init(h: Dictionary) -> void:
		head = h
		custom_minimum_size.y = 66
		tooltip_text = "%s, %s" % [h.name, h.country]
		focus_entered.connect(func() -> void: Sfx.play("hover"))
		pressed.connect(func() -> void: Sfx.play("click"))
		for s: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())

	func put_line(l: PackedFloat32Array) -> void:
		_line = l
		queue_redraw()

	func choose(on: bool) -> void:
		_on = on
		queue_redraw()

	func _draw() -> void:
		var hot := has_focus()
		var ink := UiKit.INK if hot or _on else UiKit.SNOW
		if hot or _on:
			draw_style_box(UiKit.Sign.new(UiKit.HERE if hot else UiKit.SNOW, Vector2.ZERO, 20.0), Rect2(Vector2.ZERO, size))
		elif is_hovered():
			draw_style_box(UiKit.Sign.new(UiKit.WELL, Vector2.ZERO, 20.0), Rect2(Vector2.ZERO, size))
		var two := size.y >= 62.0
		var base := size.y * 0.5 + (0.0 if two else 11.0)
		if _line.size() > 1:
			var hi := -1e9
			var lo := 1e9
			for v in _line:
				hi = maxf(hi, v)
				lo = minf(lo, v)
			var area := Rect2(size.x - 176.0, 9.0, 140.0, size.y - 9.0)
			# Même échelle de hauteur pour toutes : une petite montagne reste petite.
			var k := (area.size.y - 6.0) / maxf(hi - lo, 1500.0)
			var p := PackedVector2Array()
			for i in _line.size():
				p.append(Vector2(area.position.x + area.size.x * i / (_line.size() - 1), area.end.y - 6.0 - (_line[i] - lo) * k))
			p.append(area.end)
			p.append(Vector2(area.position.x, area.end.y))
			draw_colored_polygon(p, Color(ink, 0.24))
			draw_polyline(p.slice(0, _line.size()), Color(ink, 0.8), 2.0, true)
		draw_string(UiKit.display(), Vector2(UiKit.S4, base), head.short_name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 200.0, 34, ink)
		if two:
			draw_string(UiKit.font(500), Vector2(UiKit.S4, base + 23.0), head.country, HORIZONTAL_ALIGNMENT_LEFT, size.x - 200.0, UiKit.T_SMALL, Color(ink, 0.85))
