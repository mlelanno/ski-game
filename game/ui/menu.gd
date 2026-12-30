class_name Menu
extends Control
## Menu principal : un volet d'encre à trois pages (accueil, départ, stations), le plan peint de la
## station choisie pour rêver, ou la carte du monde sur la page des stations.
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
var _flags := UiKit.hbox(UiKit.S1)
var _tag := UiKit.wrapped("", UiKit.T_BODY, UiKit.SNOW)
var _facts := HFlowContainer.new()
var _state := UiKit.soft("")
var _bar := Control.new()
var _go: Button
var _plan: PlanScene
var _map: WorldMap
var _top := PanelContainer.new()  ## boutons des régions, sur la carte
var _search := LineEdit.new()
var _none := UiKit.wrapped("Aucune station de ce nom.")
var _back: Button                ## « Retour » de la page des stations
var _shown := ""                 ## station décrite dans le bandeau
var _aim := ""                   ## station de la liste vers laquelle la carte va partir
var _aim_wait := 0.0
var _reader: Thread              ## lit le plan de la station
var _reading := ""
var _outlines: Thread            ## silhouettes des six montagnes
var _wish := ""                  ## station visée au clavier, pas encore chargée
var _wish_wait := 0.0
var _loading := false
var _percent := 0.0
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
	_map = WorldMap.new()
	_map.visible = false
	add_child(UiKit.full(_map))
	move_child(_map, 1)
	_map.looked.connect(_describe)
	_map.picked.connect(_choose)
	_make_home(_new_page(v, "accueil"))
	_make_start(_new_page(v, "depart"))
	_make_stations(v)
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
	var where := UiKit.hbox(UiKit.S2)
	where.add_child(_flags)
	where.add_child(_place)
	words.add_child(where)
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
	var world_ := name_ == "stations"
	_map.visible = world_
	_top.visible = world_
	if world_:
		_search.text = ""
		_filter("")
		_map.current = current
		_map.refresh()
	else:
		_map.look("")
		_aim = ""
	_describe(current)
	if name_ == "accueil":
		_write_resume()
	_focus_page()
	_fit.call_deferred()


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
	if _page == "stations" and c:         # la liste vient d'apparaître : elle défile une fois mise en page
		await get_tree().process_frame
		await get_tree().process_frame
		var s := c.get_parent()
		while s and not s is ScrollContainer:
			s = s.get_parent()
		if s and _page == "stations":
			(s as ScrollContainer).ensure_control_visible(c)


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
	for a: Array in [["Carte du monde", show_page.bind("stations"), "stations"], ["Carnet", _open_journal, "carnet"],
			["Vestiaire", _main.open_gear, "materiel"], ["Réglages", _main.open_settings, "reglages"],
			["Crédits", _main.open_credits, "credits"], ["Quitter", _main.quit_game, "quitter"]]:
		v.add_child(UiKit.button(a[0], a[1], false, a[2]))
	v.add_child(UpdateBox.new(_main, false))


func _make_start(v: VBoxContainer) -> void:
	_go = UiKit.button("Chausser les skis", _want_play, true)
	_first["depart"] = _go
	v.add_child(_go)
	v.add_child(UiKit.rule())
	var ids := _sorted()
	_stations = UiKit.Dial.new("Station", 0, Array(ids).map(func(id: String) -> String: return PlanData.brief(id).short_name))
	_stations.changed.connect(func(x: float) -> void:
		_wish = ids[int(x)]
		_wish_wait = PAUSE)
	v.add_child(_stations)
	v.add_child(UiKit.button("Choisir sur la carte", show_page.bind("stations"), false, "stations"))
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


## Stations par ordre alphabétique.
static func _sorted() -> Array[String]:
	var ids := PlanData.ids()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return _plain(PlanData.brief(a).short_name) < _plain(PlanData.brief(b).short_name))
	return ids


## Minuscules sans accents, pour chercher et trier.
static func _plain(s: String) -> String:
	s = s.to_lower()
	for pair: Array in [["àâäáãåă", "a"], ["éèêëě", "e"], ["îïíì", "i"], ["ôöóòõø", "o"], ["ùûüúů", "u"], ["çčć", "c"], ["ñń", "n"], ["šșş", "s"], ["žż", "z"], ["țť", "t"], ["řŕ", "r"], ["ýÿ", "y"], ["-–'’", " "]]:
		for c: String in pair[0]:
			s = s.replace(c, pair[1])
	return s


## Recherche, liste alphabétique et boutons des régions ; la carte du monde occupe le reste.
func _make_stations(side: VBoxContainer) -> void:
	var all := UiKit.vbox(UiKit.S2)
	all.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(all)
	_pages["stations"] = all
	_search.placeholder_text = "Chercher une station, un pays"
	_search.custom_minimum_size.y = UiKit.TARGET
	_search.clear_button_enabled = true
	for s: String in ["normal", "focus"]:
		var box := UiKit.flat(UiKit.WELL, UiKit.RADIUS, Vector2(18, 8))
		if s == "focus":
			box.bg_color = Color.TRANSPARENT
			box.border_color = UiKit.HERE
			box.set_border_width_all(3)
		_search.add_theme_stylebox_override(s, box)
	_search.add_theme_color_override("font_color", UiKit.SNOW)
	_search.add_theme_color_override("font_placeholder_color", UiKit.SNOW_SOFT)
	_search.add_theme_color_override("caret_color", UiKit.HERE)
	_search.text_changed.connect(_filter)
	_search.text_submitted.connect(func(_t: String) -> void:
		for s: StationSign in _signs.values():
			if s.visible:
				s.grab_focus()
				return)
	all.add_child(_search)
	var v := UiKit.vbox(UiKit.S1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	all.add_child(Screens._scroller(v))
	for id in _sorted():
		var s := StationSign.new(PlanData.brief(id))
		s.pressed.connect(_choose.bind(id))
		s.focus_entered.connect(_aim_at.bind(id))
		s.mouse_entered.connect(_aim_at.bind(id))
		_signs[id] = s
		v.add_child(s)
	_none.visible = false
	v.add_child(_none)
	_back = UiKit.button("Retour", show_page.bind("accueil"))
	all.add_child(_back)

	_top.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK, 0, Vector2(UiKit.S3, UiKit.S1)))
	_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top.offset_left = WIDE + 2.0
	add_child(_top)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 0)
	row.add_theme_constant_override("v_separation", 0)
	_top.add_child(row)
	for r in _map.regions():
		var b := UiKit.button(r, _map.show_region.bind(r))
		b.add_theme_font_size_override("font_size", UiKit.T_SMALL)
		for st: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, UiKit.flat(Color.TRANSPARENT, 0, Vector2(14, 6)))
		b.add_theme_stylebox_override("focus", UiKit.Sign.new(UiKit.HERE, Vector2(14, 6), 0.0))
		b.custom_minimum_size.y = 42
		row.add_child(b)


func _filter(what: String) -> void:
	var w := _plain(what.strip_edges())
	var any := false
	for id: String in _signs:
		var b := PlanData.brief(id)
		var on := w == "" or w in _plain(" ".join([b.name, b.short_name, b.get("country", ""), b.get("region", ""), WorldMap.continent(b)]))
		(_signs[id] as StationSign).visible = on
		any = any or on
	_none.visible = not any


## La carte part vers la station quand on s'arrête sur son nom.
func _aim_at(id: String) -> void:
	_describe(id)
	_aim = id
	_aim_wait = 0.16


func _choose(id: String) -> void:
	select(id)
	show_page("depart")


## Carte au clavier (touches de déplacement, page haut et bas) et à la manette (stick droit, gâchettes).
func _drive_map(delta: float) -> void:
	if _aim != "":
		_aim_wait -= delta
		if _aim_wait <= 0.0:
			_map.aim(_aim)
			_aim = ""
	var move := Vector2.ZERO
	var zoom := 0.0
	if not _search.has_focus():
		move = Vector2(GameInput.held("steer_right") - GameInput.held("steer_left"), GameInput.held("brake") - GameInput.held("tuck"))
		zoom = float(Input.is_physical_key_pressed(KEY_PAGEUP) or Input.is_physical_key_pressed(KEY_KP_ADD)) - float(Input.is_physical_key_pressed(KEY_PAGEDOWN) or Input.is_physical_key_pressed(KEY_KP_SUBTRACT))
	var stick := false
	for pad in Input.get_connected_joypads():
		var s := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
		if s.length() > 0.2:
			move += s
			stick = true
		zoom += Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT)
	if move.length() > 0.1:
		_map.pan(-move.limit_length(1.0) * delta * size.y * 0.8)
	if absf(zoom) > 0.1:
		_map.zoom_by(_map.free.get_center(), exp(zoom * delta * 1.7))
	if stick:                              # la station du milieu devient celle de la liste
		var id := _map.central()
		if id != "" and id != _shown:
			_map.look(id)
			if (_signs[id] as Control).visible:
				(_signs[id] as Control).grab_focus()
				_aim = ""


func _write_resume() -> void:
	var d := Main.saved_place()
	_resume_box.visible = not d.is_empty() and d.station in PlanData.ids()
	if _resume_box.visible:
		var h := float(d.hour)
		_resume_text.text = "%s, %d h %02d" % [PlanData.brief(d.station).short_name, int(h), int(fposmod(h, 1.0) * 60.0)]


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
	for id: String in PlanData.ids():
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
	_stations.value = float(_sorted().find(id))
	_stations.queue_redraw()
	_describe(id)
	_read_plan()
	chosen.emit(id)


## Le bandeau du bas : la station chargée, ou celle qu'on regarde sur la carte.
func _describe(id: String) -> void:
	if id == "":
		id = current
	if id == _shown or id == "":
		return
	_shown = id
	var h := PlanData.brief(id)
	_name.text = h.name
	_place.text = "%s, %s" % [h.region, h.country]
	_tag.text = h.tagline
	for c in _flags.get_children():
		_flags.remove_child(c)
		c.queue_free()
	for c in Drapeaux.station(id, h.country):
		_flags.add_child(Drapeaux.image(c, 22))
	for c in _facts.get_children():
		_facts.remove_child(c)
		c.queue_free()
	var f := PlanData.facts(id)
	for x: Array in [[UiKit.number(f.named), "pistes nommées"], [UiKit.number(f.km), "km de pistes"], [UiKit.number(f.lifts), "remontées"], [UiKit.metres(f.low), "au plus bas"], [UiKit.metres(f.top), "au plus haut"]]:
		_facts.add_child(UiKit.figure(x[0], x[1], 40))
	_write_state()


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
	_percent = percent
	_write_state()
	_go.disabled = false
	if not loading:
		if _go_later:
			_go_later = false
			_panels(true)
			play.emit(_go_resume)
		elif visible and get_viewport().gui_get_focus_owner() == null:
			_focus_page()


func _write_state() -> void:
	if _shown == current:
		_state.text = "" if _loading else ("Pas encore explorée" if _percent < 0.5 else "Explorée à %d\u00a0%%" % roundi(_percent))
	else:
		var n: int = Save.progress.get(_shown, {}).get("pistes", {}).size()
		_state.text = "Pas encore explorée" if n == 0 else "%d sur %d pistes descendues" % [n, PlanData.facts(_shown).named]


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
	_map.visible = not on and _page == "stations"
	_top.visible = _map.visible
	if not on:
		_name_go()             # le matériel a pu changer
		if is_instance_valid(_last) and _last.is_visible_in_tree():
			_last.grab_focus()
		else:
			_focus_page()


func _on_shown() -> void:
	get_viewport().disable_3d = visible
	if not visible:
		_map.rest()
	else:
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
	var tall := clampf((size.y - 330.0) / maxf(_signs.size(), 1.0), 62.0, 92.0)
	for s: StationSign in _signs.values():
		s.custom_minimum_size.y = tall
	_tag.visible = size.y > 800.0 and not _go_later and _page != "stations"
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
	if _map.visible:
		_map.put_free(Rect2(WIDE, _top.size.y, size.x - WIDE, size.y - _strip.size.y - _top.size.y))
		_drive_map(delta)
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
	if _loading and _shown == current:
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
			var x := float(UiKit.S4)
			for c in Drapeaux.station(head.id, head.country):
				x += Drapeaux.peindre(self, c, Vector2(x, base + 7.0), 18.0) + 6.0
			draw_string(UiKit.font(500), Vector2(x, base + 23.0), _done, HORIZONTAL_ALIGNMENT_LEFT, size.x - 184.0 - x, UiKit.T_SMALL, Color(ink, 0.85))
