class_name Menu
extends Control
## Menu : la page d'accueil (Accueil), puis un volet d'encre à quatre pages : « jouer » choisit la station et
## Libre ou Épreuves, « depart » règle la descente libre, « epreuves » liste celles du jour, « stations » a la carte.
## Pendant le chargement, les pistes se tracent sur le plan ; partir trop tôt ouvre la fiche station (Chargement).

signal chosen(id: String)
signal play(resume: bool, epreuve: Dictionary)

const HOURS := [["Matin", 8.6], ["Midi", 12.4], ["Couchant", 16.9], ["Nuit", 21.0]]
const WIDE := 460.0
const WIDE_COURSES := 600.0      ## les noms d'épreuves demandent plus de place
const PARENTS := {"jouer": "accueil", "depart": "jouer", "epreuves": "jouer", "stations": "jouer"}
const PAUSE := 0.28              ## on parcourt la liste sans charger chaque station

var current := ""
var hour := 0
var weather := 0                 ## 0 = changeante, puis SkyCycle.Weather + 1
var reprise := false             ## ce que « partir » lancera quand tout sera prêt
var epreuve := {}

var _main: Main
var _home: Accueil
var _plaque: Aujourdhui
var _fiche := Chargement.new()
var _courses := UiKit.vbox(0)    ## lignes de la page des épreuves
var _choisie := {}
var _partir: Button
var _skies: UiKit.Dial
var _signs := {}
var _side := PanelContainer.new()
var _pages := {}                 ## nom -> page
var _page := ""
var _first := {}                 ## nom -> commande qui reçoit le focus à l'ouverture
var _last: Control               ## focus à rendre quand un écran se ferme
var _stations: UiKit.Dial
var _gear: UiKit.Dial
var _strip := PanelContainer.new()
var _volet := WIDE                ## largeur du volet de gauche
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
var _search := UiKit.champ("", "Chercher une station, un pays")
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
var _resting := false
var _reveal := 0.0


func _init(main: Main) -> void:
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
	_make_play(_new_page(v, "jouer"))
	_make_start(_new_page(v, "depart"))
	_make_courses(_new_page(v, "epreuves"))
	_make_stations(v)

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

	_plaque = Aujourdhui.new(_main)
	_plaque.choisie.connect(func(e: Dictionary) -> void:
		_choisie = e
		show_page("epreuves"))
	_plaque.resized.connect(_poser_plaque)
	add_child(_plaque)
	_home = Accueil.new(_main)
	_home.jouer.connect(show_page.bind("jouer"))
	_home.continuer.connect(_continue)
	add_child(_home)
	_fiche.annule.connect(_annuler)
	add_child(_fiche)
	show_page("accueil")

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
	if _wish != "":          # station choisie à l'instant sur la réglette
		select(_wish)
	_page = name_
	_volet = WIDE_COURSES if name_ == "epreuves" else WIDE
	_side.custom_minimum_size.x = _volet
	_side.offset_right = _volet
	_strip.offset_left = _volet
	for k: String in _pages:
		(_pages[k] as Control).visible = k == name_
	_ranger()
	if name_ == "stations":
		_search.text = ""
		_filter("")
		_map.current = current
		_map.refresh()
	else:
		_map.look("")
		_aim = ""
	_describe(current)
	if name_ == "accueil":
		_first[name_] = _home.ecrire()
	elif name_ == "epreuves":
		_ecrire_courses()
	_montrer_plaque()
	_focus_page()
	_fit.call_deferred()


func _focus_page() -> void:
	if _resting or _go_later or not is_visible_in_tree():
		return
	var c: Control = _first.get(_page)
	if _page == "stations" and _signs.has(current):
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


## Station, puis les deux façons de jouer.
func _make_play(v: VBoxContainer) -> void:
	var ids := _sorted()
	_stations = UiKit.Dial.new("Station", 0, Array(ids).map(func(id: String) -> String: return PlanData.brief(id).short_name))
	_stations.changed.connect(func(x: float) -> void:
		_wish = ids[int(x)]
		_wish_wait = PAUSE)
	v.add_child(_stations)
	v.add_child(UiKit.button("Choisir sur la carte", show_page.bind("stations"), false, "stations"))
	v.add_child(UiKit.rule())
	var libre := Facon.new("Libre", "Toute la station, à ton rythme", show_page.bind("depart"))
	_first["jouer"] = libre
	v.add_child(libre)
	v.add_child(Facon.new("Épreuves", "Courses du jour et médailles", show_page.bind("epreuves")))
	v.add_child(UiKit.rule())
	v.add_child(UiKit.button("Vestiaire", _main.open_gear, false, "materiel"))
	v.add_child(UiKit.button("Carnet", _open_journal, false, "carnet"))
	v.add_child(UiKit.button("Retour", show_page.bind("accueil")))


# ---------------------------------------------------------------- épreuves

func _make_courses(v: VBoxContainer) -> void:
	_partir = UiKit.button("Prendre le départ", func() -> void: _want_play(false, _choisie), true)
	_first["epreuves"] = _partir
	v.add_child(_partir)
	var d := UiKit.Dial.new("Niveau des rivaux", int(Save.settings.difficulte_courses), SettingsScreen.NIVEAUX)
	d.changed.connect(func(x: float) -> void:
		Save.settings.difficulte_courses = int(x)
		Save.store())
	d.visibility_changed.connect(func() -> void: d.value = float(Save.settings.difficulte_courses))
	v.add_child(d)
	if CircuitUi.circuit:
		v.add_child(UiKit.rule())
		v.add_child(Facon.new("Compétition", "Le Grand Circuit, une saison entière", _main.open_circuit))
	v.add_child(UiKit.rule())
	v.add_child(_courses)
	v.add_child(UiKit.rule())
	v.add_child(UiKit.button("Mon skieur", _main.open_identite, false, "voyageur"))
	v.add_child(UiKit.button("Retour", show_page.bind("jouer")))


func _ecrire_courses() -> void:
	for c in _courses.get_children():
		_courses.remove_child(c)
		c.queue_free()
	var l := _plaque.epreuves() if _main.pose() else []
	_partir.visible = not l.is_empty()
	if l.is_empty():
		_courses.add_child(UiKit.wrapped("Aucune piste assez longue pour une épreuve ici." if _main.pose() else "Les pistes se préparent.", UiKit.T_BODY))
		_first["epreuves"] = _pages.epreuves.find_children("*", "Button", true, false)[-1]
		return
	_first["epreuves"] = _partir
	var ids := l.map(func(e: Dictionary) -> String: return e.id)
	var suite := _main.courses.prochaine()
	if not _choisie.get("id", "") in ids:
		_choisie = suite if suite.get("id", "") in ids else l[0]
	for e: Dictionary in l:
		var r := CoursesUi.Row.new(e, _main.courses.meilleur(e), e.id == suite.get("id", ""))
		r.focus_entered.connect(_viser.bind(e))
		r.pressed.connect(func() -> void:
			Sfx.play("click")
			_viser(e)
			_partir.pressed.emit())
		_courses.add_child(r)
	_viser(_choisie)


## L'épreuve choisie, décrite sur la plaque ; le bouton la nomme.
func _viser(e: Dictionary) -> void:
	_choisie = e
	_partir.disabled = _main.courses.annulee(e) != ""
	_plaque.detail(e)


func _montrer_plaque() -> void:
	if _plaque == null:
		return
	_main.meteo.vue = current if visible and not _main.scripted else ""
	if current == "":
		return
	var pleine := _page == "epreuves" and not _courses.get_children().is_empty() and _partir.visible
	_plaque.montrer(current, "detail" if pleine else ("meteo" if _page in ["depart", "epreuves"] else "liste"))
	_poser_plaque()


func _poser_plaque() -> void:
	_plaque.position = Vector2(size.x - _plaque.size.x - UiKit.S5, UiKit.S5)


## Montre ce qui va avec la page, l'écran ouvert ou le chargement en cours.
func _ranger() -> void:
	var libre := not _resting and not _go_later
	var volet := libre and _page != "accueil"
	_home.visible = _page == "accueil" and not _go_later
	_home.reposer(_resting)
	_side.visible = volet
	_strip.visible = volet
	_plaque.visible = volet and _page != "stations"
	_map.visible = volet and _page == "stations"
	_top.visible = _map.visible
	_fiche.visible = _go_later


## Après un écran : ce qui a pu y changer.
func _relire() -> void:
	_first["accueil"] = _home.ecrire()
	_write_state()
	var n := _skies.names.size() - 1
	_skies.value = float(n if bool(Save.settings.meteo_reelle) and not bool(Save.settings.hors_connexion) else weather)
	_skies.queue_redraw()
	if _page == "epreuves":
		_ecrire_courses()


func _make_start(v: VBoxContainer) -> void:
	_go = UiKit.button("Chausser les skis", _want_play, true)
	_first["depart"] = _go
	v.add_child(_go)
	v.add_child(UiKit.rule())
	var hours := UiKit.Dial.new("Heure", hour, HOURS.map(func(h: Array) -> String: return h[0]))
	hours.changed.connect(func(x: float) -> void: hour = int(x))
	v.add_child(hours)
	_skies = meteo_dial(_main, 0)
	_skies.changed.connect(func(x: float) -> void: weather = int(x) if x <= SkyCycle.WEATHER_NAMES.size() else 0)
	v.add_child(_skies)
	_gear = UiKit.Dial.new("Matériel", 0, ["Skis", "Snowboard"])
	_gear.changed.connect(func(x: float) -> void:
		_main.set_gear(["ski", "snowboard"][int(x)], Save.settings.outfit)
		_name_go())
	v.add_child(_gear)
	v.add_child(UiKit.rule())
	v.add_child(UiKit.button("Retour", show_page.bind("jouer")))


## Réglette de météo, la vraie en dernier. Choisir la vraie la met en marche, en choisir une autre l'arrête.
static func meteo_dial(main: Main, start: int) -> UiKit.Dial:
	var noms := ["Changeante"] + SkyCycle.WEATHER_NAMES + ["Réelle"]
	var reelle := bool(Save.settings.meteo_reelle) and not bool(Save.settings.hors_connexion)
	var d := UiKit.Dial.new("Météo", noms.size() - 1 if reelle else start, noms)
	d.changed.connect(func(x: float) -> void:
		var oui := int(x) == noms.size() - 1
		if oui != bool(Save.settings.meteo_reelle):
			Save.settings.meteo_reelle = oui
			if oui:
				Save.settings.hors_connexion = false
			main.meteo.suivre())
	return d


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
	_search.clear_button_enabled = true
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
	_back = UiKit.button("Retour", show_page.bind("jouer"))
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
	show_page("jouer")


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


func _continue() -> void:
	select(Main.saved_place().station)
	_want_play(true)


## Échap ou B : une page en arrière.
func _unhandled_input(e: InputEvent) -> void:
	if not visible or _resting or not (e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause")):
		return
	if _go_later:
		_annuler()
	elif PARENTS.has(_page):
		show_page(PARENTS[_page])
	else:
		return
	get_viewport().set_input_as_handled()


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
	while not _main.pose():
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
	_montrer_plaque()


## Le bandeau du bas : la station chargée, ou celle qu'on regarde sur la carte.
func _describe(id: String) -> void:
	if id == "":
		id = current
	if id == _shown or id == "":
		return
	_shown = id
	var h := PlanData.brief(id)
	_name.text = h.name
	_place.text = "%s, %s" % [h.region, Langue.t(h.country)]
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
	var free := Rect2(_volet, 0, size.x - _volet, size.y - _strip.size.y)
	if _go_later:
		free = Rect2(0, 0, size.x, size.y - _fiche.hauteur())
	elif _resting:
		free = Rect2(_volet, 0, size.x - _volet, size.y)
	if free.size.x < 1.0 or free.size.y < 1.0:      # pas encore mis en page : _process recadrera dès que la taille arrive
		return
	_plan.size = free.size
	var p := _plan.home(1.06)
	_plan.size = size
	p.span *= size.y / free.size.y
	p.shift = Vector2(free.get_center().x / size.x - 0.5, 0.5 - free.get_center().y / size.y)
	_plan.put_pose(p)
	_plan.keep_out = [Rect2(0, 0, free.position.x, size.y), Rect2(0, free.end.y, size.x, size.y)]
	if _plaque.visible:
		_plan.keep_out.append(_plaque.get_rect())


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
			_ranger()
			play.emit(reprise, epreuve)
		elif visible and get_viewport().gui_get_focus_owner() == null:
			_focus_page()


func _write_state() -> void:
	if _shown == current:
		_state.text = "" if _loading else ("Pas encore explorée" if _percent < 0.5 else Langue.t("Explorée à %d\u00a0%%", [roundi(_percent)]))
	else:
		var n: int = Save.progress.get(_shown, {}).get("pistes", {}).size()
		_state.text = "Pas encore explorée" if n == 0 else Langue.t("%d sur %d pistes descendues", [n, PlanData.facts(_shown).named])


func _want_play(resume := false, e := {}) -> void:
	if _wish != "":
		select(_wish)
	reprise = resume
	epreuve = e
	if not _main.preparer(resume, e):
		play.emit(resume, e)
		return
	_go_later = true
	_ranger()
	_fiche.montrer(current)
	_frame_plan.call_deferred()


## Millisecondes depuis le début du chargement.
func depuis() -> float:
	return float(Time.get_ticks_msec() - _began)


func _annuler() -> void:
	_go_later = false
	reprise = false
	epreuve = {}
	show_page(_page)


## La station n'a pas pu être lue : le menu reste utilisable.
func panne() -> void:
	_go_later = false
	_loading = false
	show_page("jouer")
	_state.text = "Cette station n'a pas pu être lue. Choisis-en une autre."
	current = ""


## Un écran s'ouvre par-dessus : on garde le plan, on range le reste.
func rest(on: bool) -> void:
	_resting = on
	if on:
		_last = get_viewport().gui_get_focus_owner()
	_ranger()
	if not on:
		_name_go()             # le matériel, l'identité, la météo ont pu changer
		_relire()
		if is_instance_valid(_last) and _last.is_visible_in_tree():
			_last.grab_focus()
		else:
			_focus_page()


func _on_shown() -> void:
	_main.regler_3d()
	if not visible:
		_main.meteo.vue = ""
		_map.rest()
	else:
		_go_later = false
		reprise = false
		epreuve = {}
		_name_go()
		_relire()
		for id: String in _signs:
			(_signs[id] as StationSign).count()
		show_page("accueil")
		if current != "":
			_read_plan()
			_reveal = 1.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		_fit.call_deferred()
	elif what == NOTIFICATION_TRANSLATION_CHANGED and _shown != "":    # les unités des chiffres changent
		var id := _shown
		_shown = ""
		_describe(id)


func _fit() -> void:
	var tall := clampf((size.y - 330.0) / maxf(_signs.size(), 1.0), 62.0, 92.0)
	for s: StationSign in _signs.values():
		s.custom_minimum_size.y = tall
	_tag.visible = size.y > 800.0 and _page != "stations"
	_poser_plaque()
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
	_part = _main.avancement() if _loading or _go_later else 1.0
	_bar.queue_redraw()
	if _go_later:
		_fiche.suivre(_part, _main.etape(), _main.meteo.releves.get(current, {}), delta)
	if _plan and _plan.get_parent() == self:
		_reveal = maxf(_reveal, move_toward(_reveal, _part, delta / UiKit.time(1.2)))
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
		tooltip_text = "%s, %s" % [h.name, Langue.t(h.country)]
		focus_entered.connect(func() -> void: Sfx.play("hover"))
		pressed.connect(func() -> void: Sfx.play("click"))
		for s: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())

	## Pistes descendues, sur celles qui comptent dans le carnet.
	func count() -> void:
		var n := Save.items(head.id, "pistes").size()
		_done = Langue.t("%d sur %d pistes", [n, PlanData.facts(head.id).named]) if n > 0 else Langue.t(str(head.country))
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


## Une façon de jouer : grand panneau avec son dessin.
class Facon extends Button:
	const DESSINS := {
		"Libre": [[2, 21, 9, 6, 13, 12, 16, 8, 22, 21, 2, 21], [9, 6, 11, 11, 8, 14, 12, 17, 10, 21]],
		"Épreuves": [[5, 3, 5, 13], [5, 3, 11, 5, 5, 8], [18, 9, 18, 19], [18, 9, 12, 11, 18, 14], [12, 2, 9, 9, 15, 17, 11, 22]],
		"Compétition": [[6, 3, 18, 3, 17, 11, 12, 15, 7, 11, 6, 3], [6, 5, 2, 5, 3, 10, 7, 11], [18, 5, 22, 5, 21, 10, 17, 11], [12, 15, 12, 20], [7, 21, 17, 21]],
	}
	var _nom := ""
	var _note := ""

	func _init(nom: String, note: String, action: Callable) -> void:
		_nom = nom
		_note = note
		custom_minimum_size.y = 108
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for s: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		mouse_entered.connect(grab_focus)
		focus_entered.connect(func() -> void: Sfx.play("hover"))
		pressed.connect(func() -> void:
			Sfx.play("click")
			action.call())

	func _draw() -> void:
		var on := has_focus()
		draw_style_box(UiKit.Sign.new(UiKit.HERE if on else UiKit.WELL), Rect2(Vector2.ZERO, size))
		var encre := UiKit.INK if on else UiKit.SNOW
		for t: Array in DESSINS[_nom]:
			var p := PackedVector2Array()
			for i in range(0, t.size(), 2):
				p.append(Vector2(18, size.y * 0.5 - 30) + Vector2(t[i], t[i + 1]) * 2.5)
			draw_polyline(p, encre, 3.4, true)
		UiKit.draw_fit(self, UiKit.display(), Vector2(96, 54), Langue.t(_nom), size.x - 124, 46, encre)
		UiKit.draw_fit(self, UiKit.font(600), Vector2(96, 84), Langue.t(_note), size.x - 124, 20, UiKit.INK if on else UiKit.SNOW_SOFT)
