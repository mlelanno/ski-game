class_name Menu
extends Control
## Menu principal : un volet d'encre à trois pages (accueil, départ, stations), le plan peint de la
## station choisie pour rêver.
## Pendant le chargement, les pistes se tracent sur le plan ; « Chausser les skis » plonge dedans.

signal chosen(id: String)
signal play(resume: bool)

const HOURS := [["Matin", 8.6], ["Midi", 12.4], ["Couchant", 16.9], ["Nuit", 21.0]]
const WIDE := 460.0
const PAUSE := 0.28              ## on parcourt la liste sans charger chaque station

var current := ""
var hour := 0
var weather := 0                 ## 0 = changeante, puis SkyCycle.Weather + 1

var _main: Node
var _signs := {}
var _side := PanelContainer.new()
var _pages := {}                 ## nom -> page
var _page := ""
var _first := {}                 ## nom -> commande qui reçoit le focus à l'ouverture
var _last: Control               ## focus à rendre quand un écran se ferme
var _resume_box := UiKit.vbox(0)
var _resume_text := UiKit.soft("")
var _resume: Button
var _stations: UiKit.Dial
var _gear: UiKit.Dial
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
var _go_resume := false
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
	_make_home(_new_page(v, "accueil"))
	_make_start(_new_page(v, "depart"))
	_make_stations(_new_page(v, "stations"))
	show_page("accueil")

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
	right.add_child(_state)

	visibility_changed.connect(_on_shown)
	_outlines = Thread.new()
	_outlines.start(_read_outlines)


# ---------------------------------------------------------------- pages

func _new_page(v: VBoxContainer, name_: String) -> VBoxContainer:
	var page := UiKit.vbox(UiKit.S2)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var s := Screens._scroller(page)
	v.add_child(s)
	_pages[name_] = s
	return page


func show_page(name_: String) -> void:
	_page = name_
	for k: String in _pages:
		(_pages[k] as Control).visible = k == name_
	if name_ == "accueil":
		_write_resume()
	_focus_page()


func _focus_page() -> void:
	if _resting or not is_visible_in_tree() or not _side.visible:
		return
	var c: Control = _first.get(_page)
	if _page == "accueil" and _resume_box.visible:
		c = _resume
	elif _page == "stations" and _signs.has(current):
		c = _signs[current]
	if c:
		c.grab_focus()


func _make_home(v: VBoxContainer) -> void:
	_resume = UiKit.button("Continuer", _continue, true)
	_resume_box.add_child(_resume)
	var m := UiKit.margins(18, 2, 0, UiKit.S2)
	m.add_child(_resume_text)
	_resume_box.add_child(m)
	v.add_child(_resume_box)
	var go := UiKit.button("Jouer", show_page.bind("depart"), false, "reprendre")
	_first["accueil"] = go
	v.add_child(go)
	for a: Array in [["Stations", show_page.bind("stations"), "stations"], ["Carnet", _open_journal, "carnet"],
			["Vestiaire", _main.open_gear, "materiel"], ["Réglages", _main.open_settings, "reglages"],
			["Crédits", _main.open_credits, "credits"], ["Quitter", _main.quit_game, "quitter"]]:
		v.add_child(UiKit.button(a[0], a[1], false, a[2]))


func _make_start(v: VBoxContainer) -> void:
	_go = UiKit.button("Chausser les skis", _want_play, true)
	_first["depart"] = _go
	v.add_child(_go)
	v.add_child(UiKit.rule())
	var ids := StationData.list_ids()
	_stations = UiKit.Dial.new("Station", 0, Array(ids).map(func(id: String) -> String: return PlanData.header(id).short_name))
	_stations.changed.connect(func(x: float) -> void:
		_wish = ids[int(x)]
		_wish_wait = PAUSE)
	v.add_child(_stations)
	var hours := UiKit.Dial.new("Heure", hour, HOURS.map(func(h: Array) -> String: return h[0]))
	hours.changed.connect(func(x: float) -> void: hour = int(x))
	v.add_child(hours)
	var skies := UiKit.Dial.new("Météo", weather, ["Changeante"] + SkyCycle.WEATHER_NAMES)
	skies.changed.connect(func(x: float) -> void: weather = int(x))
	v.add_child(skies)
	_gear = UiKit.Dial.new("Matériel", 0, ["Skis", "Snowboard"])
	_gear.changed.connect(func(x: float) -> void:
		_main.set_gear(["ski", "snowboard"][int(x)], Save.settings.outfit)
		_name_go())
	v.add_child(_gear)
	v.add_child(UiKit.rule())
	v.add_child(UiKit.button("Retour", show_page.bind("accueil")))


## Le geste du départ porte le nom du matériel choisi.
func _name_go() -> void:
	var board: bool = Save.settings.gear == "snowboard"
	_gear.value = float(board)
	_gear.queue_redraw()
	_go.text = "Chausser le snowboard" if board else "Chausser les skis"


func _make_stations(v: VBoxContainer) -> void:
	v.add_theme_constant_override("separation", UiKit.S1)
	for id in StationData.list_ids():
		var s := StationSign.new(PlanData.header(id))
		s.pressed.connect(func() -> void:
			select(id)
			show_page("depart"))
		s.focus_entered.connect(func() -> void:
			if id != current:
				_wish = id
				_wish_wait = PAUSE)
		_signs[id] = s
		v.add_child(s)
	v.add_child(UiKit.button("Retour", show_page.bind("accueil")))


func _write_resume() -> void:
	var d := Main.saved_place()
	_resume_box.visible = not d.is_empty() and d.station in StationData.list_ids()
	if _resume_box.visible:
		var h := float(d.hour)
		_resume_text.text = "%s, %d h %02d" % [PlanData.header(d.station).short_name, int(h), int(fposmod(h, 1.0) * 60.0)]


func _continue() -> void:
	select(Main.saved_place().station)
	_want_play(true)


## Échap ou B : retour à l'accueil.
func _unhandled_input(e: InputEvent) -> void:
	if visible and not _resting and not _go_later and _page != "accueil" and (e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		show_page("accueil")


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
	_stations.value = float(StationData.list_ids().find(id))
	_stations.queue_redraw()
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
	if free.size.x < 1.0 or free.size.y < 1.0:      # pas encore mis en page : _process recadrera dès que la taille arrive
		return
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
			play.emit(_go_resume)
		elif visible and get_viewport().gui_get_focus_owner() == null:
			_focus_page()


func _want_play(resume := false) -> void:
	if _wish != "":          # station choisie à l'instant sur la réglette
		select(_wish)
	if not _loading:
		play.emit(resume)
		return
	_go_resume = resume
	_go_later = true
	_panels(false)
	_state.text = "On prépare les pistes"
	_frame_plan()


func _panels(on: bool) -> void:
	_side.visible = on
	_facts.visible = on
	_tag.visible = on
	_strip.offset_left = WIDE if on else 0.0
	_strip.offset_right = 0.0
	_strip.offset_top = 0.0


## Un écran s'ouvre par-dessus : on garde le plan, on range le reste.
func rest(on: bool) -> void:
	_resting = on
	if on:
		_last = get_viewport().gui_get_focus_owner()
	_side.visible = not on
	_strip.visible = not on
	if not on:
		_name_go()             # le matériel a pu changer
		if is_instance_valid(_last) and _last.is_visible_in_tree():
			_last.grab_focus()
		else:
			_focus_page()


func _on_shown() -> void:
	get_viewport().disable_3d = visible
	if visible:
		_go_later = false
		_panels(true)
		_name_go()
		for id: String in _signs:
			(_signs[id] as StationSign).count()
		show_page("accueil")
		if current != "":
			_read_plan()
			_reveal = 1.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		_fit.call_deferred()


func _fit() -> void:
	var tall := clampf((size.y - 260.0) / maxf(_signs.size(), 1.0), 50.0, 92.0)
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
	var _done := ""

	func _init(h: Dictionary) -> void:
		head = h
		custom_minimum_size.y = 66
		tooltip_text = "%s, %s" % [h.name, h.country]
		focus_entered.connect(func() -> void: Sfx.play("hover"))
		pressed.connect(func() -> void: Sfx.play("click"))
		for s: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())

	## Pistes descendues, sur celles qui comptent dans le carnet.
	func count() -> void:
		var n := Save.items(head.id, "pistes").size()
		_done = "%d sur %d pistes" % [n, PlanData.facts(head.id).named] if n > 0 else str(head.country)
		queue_redraw()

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
			draw_string(UiKit.font(500), Vector2(UiKit.S4, base + 23.0), _done, HORIZONTAL_ALIGNMENT_LEFT, size.x - 200.0, UiKit.T_SMALL, Color(ink, 0.85))
