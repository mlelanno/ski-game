class_name Hud
extends Control
## Affichage en glisse. À pleine vitesse il ne reste que la vitesse et la petite carte ;
## la piste, l'altitude et la météo reviennent à l'arrêt, sur une nouvelle piste ou à la demande.

enum Mode { AUTO, TOUJOURS, RIEN }

const SHOW := 4.5             ## secondes avant l'effacement
const MOVING := 4.0           ## m/s
const HINT_TIME := 14.0       ## un indice ignoré s'efface et reviendra une autre fois
const WEATHER_ICONS := ["soleil", "neige", "brouillard", "soleil", "neige", "brouillard", "soleil"]
## Indices, dans l'ordre : geste, texte, vitesse minimale et maximale (m/s).
const HINTS := [
	["tuck", "Prendre de la vitesse", 0.0, 99.0],
	["steer_left", "Tourner", 2.0, 99.0],
	["brake", "Freiner", 7.0, 99.0],
	["jump", "Sauter, garder pour aller plus haut", 5.0, 99.0],
	["map", "Ouvrir le plan", 0.0, 99.0],
	["skins", "Mettre les peaux pour remonter à pied", 0.0, 1.0],
	["walk", "Enlever les skis pour marcher, puis rechausser", 0.0, 0.5],
	["machine", "Appeler la motoneige", 0.0, 1.0],
	["glider", "Sortir le parapente, face à la descente", 0.0, 1.0],
	["camera", "Changer de vue", 3.0, 99.0],
	["photo", "Prendre une photo", 0.0, 0.5],
]

var _area := UiKit.margins(UiKit.S5)
var _speed := UiKit.title("0", UiKit.T_SPEED)
var _mode := UiKit.text("", UiKit.T_BODY, 700)
var _run := PanelContainer.new()
var _run_name := UiKit.title("", 38)
var _run_sub := UiKit.soft("")
var _run_icon := UiKit.DiffIcon.new("bleue", 38.0)
var _lift_icon := UiKit.Icon.new("telesiege", 38.0)
var _sky := PanelContainer.new()
var _sky_icon := UiKit.Icon.new("soleil", 28.0)
var _clock := UiKit.text("", UiKit.T_BODY, 700)
var _alt := UiKit.text("", UiKit.T_BODY, 700)
var _prompt := PanelContainer.new()
var _prompt_text := UiKit.text("", UiKit.T_BODY, 700)
var _prompt_keys := UiKit.hbox(UiKit.S1)
var _prompt_shown := ""
var _slalom := PanelContainer.new()
var _slalom_text := UiKit.title("", 40)
var _toasts := UiKit.vbox(UiKit.S2)
var _toast_queue: Array[Array] = []
var _dite := ""                ## dernière annonce, pour ne pas la répéter aussitôt
var _dite_a := -1e9
var _figure := VBoxContainer.new()
var _figure_nom := UiKit.title("", 58)
var _figure_points := UiKit.title("", 40, UiKit.HERE)
var _figure_tw: Tween
var _map := MiniMap.new()
var _but := Buts.new()
var en_epreuve := false       ## ni objectifs ni conseils pendant une épreuve
var _legende: Legendes
var _cap := Control.new()       ## fanion et distance du repère, posés sur la vue
var _cap_at := Vector3.INF
var _cap_m := 0.0

var _pad := false
var _shown := "?"
var _awake := SHOW             ## temps restant avant l'effacement
var _action := ""
var _action_text := ""
var _hint := -1
var _hint_time := 0.0
var _hint_wait := 2.5
var _skipped := {}
var _trace_wait := 0.0
var _end := PanelContainer.new()        ## écran de mort
var _end_title := UiKit.title("", UiKit.T_SCREEN)
var _end_keys := UiKit.hbox(UiKit.S3)
var _edge_said := false


func _init() -> void:
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	UiKit.full(self)
	add_child(UiKit.full(_area))
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_area.add_child(layer)

	_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cap.draw.connect(_draw_cap)
	add_child(UiKit.full(_cap))
	move_child(_cap, 0)

	_run.add_theme_stylebox_override("panel", UiKit.Sign.new(UiKit.PLATE, Vector2(UiKit.S4, UiKit.S2), 20.0))
	_run.modulate.a = 0.0
	layer.add_child(_run)
	var rh := UiKit.hbox(UiKit.S3)
	_run.add_child(rh)
	rh.add_child(_run_icon)
	rh.add_child(_lift_icon)
	var rv := UiKit.vbox(-6)
	rh.add_child(rv)
	rv.add_child(_run_name)
	rv.add_child(_run_sub)

	layer.add_child(_but)
	_but.position = Vector2(0, 108)
	_but.modulate.a = 0.0

	_plate(_sky, layer, Control.PRESET_TOP_RIGHT)
	var sh := UiKit.hbox(UiKit.S3)
	_sky.add_child(sh)
	sh.add_child(_sky_icon)
	sh.add_child(_clock)
	var bar := ColorRect.new()
	bar.color = UiKit.RULE
	bar.custom_minimum_size.x = 2
	sh.add_child(bar)
	sh.add_child(_alt)

	var left := UiKit.vbox(-14)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(left)
	left.add_child(_mode)
	var row := UiKit.hbox(UiKit.S2)
	left.add_child(row)
	row.add_child(_speed)
	var unit := UiKit.text("km/h", UiKit.T_STRONG, 700)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	unit.custom_minimum_size.y = 58
	row.add_child(unit)
	for l: Label in [_speed, unit, _mode]:   # lisible sur neige sans plaque : liseré d'encre
		l.add_theme_color_override("font_outline_color", UiKit.INK)
		l.add_theme_constant_override("outline_size", 12)

	_map.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
	layer.add_child(_map)

	_plate(_slalom, layer, Control.PRESET_CENTER_TOP)
	_slalom.add_child(_slalom_text)
	_slalom.visible = false

	_plate(_prompt, layer, Control.PRESET_CENTER_BOTTOM)
	var ph := UiKit.hbox(UiKit.S3)
	_prompt.add_child(ph)
	ph.add_child(_prompt_keys)
	ph.add_child(_prompt_text)
	_prompt.visible = false

	_figure.add_theme_constant_override("separation", -10)
	_figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_figure.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_figure.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_figure.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_figure.offset_bottom = -150        # au-dessus des invites
	_figure.offset_top = -150
	for l: Label in [_figure_nom, _figure_points]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_outline_color", UiKit.INK)
		l.add_theme_constant_override("outline_size", 14)
		_figure.add_child(l)
	_figure.visible = false
	layer.add_child(_figure)

	_plate(_end, layer, Control.PRESET_CENTER)
	_end.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end.grow_vertical = Control.GROW_DIRECTION_BOTH
	_end.add_theme_stylebox_override("panel", UiKit.flat(UiKit.PLATE, UiKit.RADIUS, Vector2(UiKit.S6, UiKit.S4)))
	var ev := UiKit.vbox(UiKit.S2)
	_end.add_child(ev)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(_end_title)
	_end_keys.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_child(_end_keys)
	_end.anchor_top = 0.26          # au-dessus du skieur : on voit ce qui s'est passé
	_end.anchor_bottom = 0.26
	_end.visible = false

	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toasts.grow_vertical = Control.GROW_DIRECTION_BOTH
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_toasts)


func _plate(p: PanelContainer, layer: Control, where: Control.LayoutPreset) -> void:
	p.add_theme_stylebox_override("panel", UiKit.flat(UiKit.PLATE, UiKit.RADIUS, Vector2(UiKit.S4, UiKit.S3)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_and_offsets_preset(where)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH if where in [Control.PRESET_CENTER_TOP, Control.PRESET_CENTER_BOTTOM] else Control.GROW_DIRECTION_BEGIN
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN if where == Control.PRESET_CENTER_BOTTOM else Control.GROW_DIRECTION_END
	layer.add_child(p)


## Clavier ou manette : les touches affichées suivent l'appareil utilisé.
func set_pad(pad: bool) -> void:
	_pad = pad
	_prompt_shown = ""


## Écran de mort : la cause, et la touche pour repartir. Texte vide : on l'enlève.
func mourn(cause: String) -> void:
	_end.visible = cause != ""
	if cause == "":
		return
	_end_title.text = cause
	for c in _end_keys.get_children():
		_end_keys.remove_child(c)
		c.queue_free()
	_end_keys.add_child(UiKit.KeyCap.new(UiKit.key_name("jump", _pad), _pad))
	_end_keys.add_child(UiKit.text("Repartir", UiKit.T_BODY, 700))
	_end.reset_size()
	_end.modulate.a = 0.0
	_end.create_tween().tween_property(_end, "modulate:a", 1.0, UiKit.time(UiKit.D_SHORT))


## Tout réafficher à la demande, indices compris.
func recall() -> void:
	_awake = SHOW * 2.0
	_skipped.clear()
	Save.settings.hints = {}
	_hint = -1
	_hint_wait = 0.0


func refresh(s: Skier, act: Activities, sky: SkyCycle, station: StationData, riding: Lift) -> void:
	var delta := get_process_delta_time()
	var pace := riding.speed if riding else s.speed()
	_speed.text = str(roundi(pace * 3.6))
	_alt.text = UiKit.metres(station.real_altitude(s.pos.y))
	_clock.text = sky.clock()
	_sky_icon.put("lune" if sky.is_night() and sky.weather == 0 else WEATHER_ICONS[sky.weather])
	_mode.text = "" if riding else (s.engin.nom if s.engin else ["", "Peaux de phoque", "À pied"][s.mode])
	_mode.visible = _mode.text != ""
	_show_run(s, act.current_run, riding)
	_slalom.visible = act.slalom >= 0
	if _slalom.visible:
		_slalom_text.text = Langue.t("Porte %d sur %d", [act.slalom_gate + 1, (station.doc.slaloms[act.slalom].gates as Array).size()])

	if riding or s.airborne:
		Trail.cut()
	else:
		Trail.add(station.id, s.pos)
	_map.show_station(station)
	_map.follow(s.pos, s.yaw)
	var pin := Repere.at(station.id)
	_legende = act.legendes if act.legendes.noeud and act.legendes._annoncee else null
	_cap.visible = (pin != Vector2.INF or _legende != null) and int(Save.settings.hud_mode) != Mode.RIEN
	if _cap.visible:
		_cap.queue_redraw()
	_cap_at = Vector3.INF
	if pin != Vector2.INF:
		_cap_at = station.ground(pin.x, pin.y)
		_cap_m = pin.distance_to(Vector2(s.pos.x, s.pos.z))
	_trace_wait -= delta
	if _trace_wait <= 0.0:
		_trace_wait = 0.25
		_map.trace(station.id)

	if pace < MOVING and riding == null:
		_awake = SHOW
	_awake -= delta
	var mode := int(Save.settings.hud_mode)
	var full := 1.0 if mode == Mode.TOUJOURS or (mode == Mode.AUTO and _awake > 0.0) else 0.0
	var rate := delta / UiKit.time(UiKit.D_LONG)
	_run.modulate.a = move_toward(_run.modulate.a, full if _shown != "" else 0.0, rate)
	_sky.modulate.a = move_toward(_sky.modulate.a, full, rate)
	_but.suivre(act.objectifs, delta, pace)
	_but.modulate.a = move_toward(_but.modulate.a, full if _but.reste > 0.0 and not en_epreuve else 0.0, rate)
	var some := 0.0 if mode == Mode.RIEN else 1.0
	_speed.get_parent().modulate.a = some
	_map.visible = some > 0.0
	var edge: Variant = s.get("edge_near")
	if edge != null and float(edge) > 0.5 and not _edge_said:
		toast("Fin du domaine", "La carte s'arrête ici, fais demi-tour.", UiKit.TEAL)
	_edge_said = edge != null and float(edge) > (0.1 if _edge_said else 0.5)
	if _end.visible:
		_prompt.visible = false
		return
	_step_hint(delta, pace, riding != null or s.engin != null)
	_show_prompt()


func _show_run(s: Skier, run: Dictionary, riding: Lift) -> void:
	var name_: String = riding.title() if riding else (run.get("name", "") if not run.is_empty() else ("Hors-piste" if not s.on_piste else ""))
	if name_ == _shown:
		return
	_shown = name_
	if name_ == "":
		return
	_awake = SHOW
	_run_icon.visible = riding == null and not run.is_empty()
	_lift_icon.visible = riding != null
	_run_name.text = name_
	if riding:
		_lift_icon.put(riding.kind)
		_run_sub.text = Langue.t("%s, %s de dénivelé", [UiKit.length_text(riding.info.length_m), UiKit.metres(riding.info.vertical_m)])
	elif run.is_empty():
		_run_sub.text = "Neige naturelle"
	else:
		_run_icon.set_difficulty(run.difficulty)
		_run_sub.text = "%s, %s" % [Langue.t(UiKit.run_label(run.difficulty)), UiKit.length_text(run.info.length_m)]
	_run.reset_size()


## Le repère dans la vue ; hors du champ, il attend au bord, du bon côté.
func _draw_cap() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _legende and is_instance_valid(_legende.noeud):
		var tete := _legende.noeud.global_position + Vector3(0, 2.5, 0)
		if not cam.is_position_behind(tete) and cam.global_position.distance_to(tete) < 140.0:
			var nom: String = _legende.fiche.nom
			var gras := UiKit.font(700)
			var ou := cam.unproject_position(tete) - Vector2(gras.get_string_size(nom, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_BODY).x * 0.5, 0)
			_cap.draw_string_outline(gras, ou, nom, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_BODY, 9, UiKit.INK)
			_cap.draw_string(gras, ou, nom, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_BODY, UiKit.SNOW)
	if not _cap_at.is_finite():
		return
	var local := cam.global_transform.affine_inverse() * _cap_at
	var zone := Rect2(Vector2(90, 150), _cap.size - Vector2(230, 440))
	var at := Vector2(zone.end.x if local.x > 0.0 else zone.position.x, zone.get_center().y)
	if local.z < -1.0:
		at = cam.unproject_position(_cap_at).clamp(zone.position, zone.end)
	UiKit.draw_pin(_cap, at, 28.0)
	var f := UiKit.font(700)
	var where := at + Vector2(24, -8)
	var t := UiKit.length_text(_cap_m)
	_cap.draw_string_outline(f, where, t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_BODY, 9, UiKit.INK)
	_cap.draw_string(f, where, t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_BODY, UiKit.SNOW)


## Les trois objectifs suivis, en petit sous la plaque de piste ; ils s'effacent avec elle.
class Buts extends Control:
	const LIGNE := 32.0
	const RESTE := 7.0           ## secondes à l'écran après un changement
	var _lignes: Array = []
	var reste := RESTE
	var _etape := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## En glisse, la plaque s'efface ; elle revient à l'arrêt ou quand un objectif avance.
	func suivre(obj: Objectifs, delta: float, allure: float) -> void:
		reste = RESTE if allure < 1.0 else reste - delta
		var neuves := obj.suivis().map(func(o: Dictionary) -> Array:
			return [o.icone, Langue.t(o.titre), obj.avancee(o), clampf(obj.valeur(o) / float(o.but), 0.0, 1.0)])
		if neuves != _lignes:
			var etape := ""                 # par dixième : le dénivelé avance sans arrêt
			for l: Array in neuves:
				etape += "%s %d " % [l[1], int(l[3] * 10.0)]
			if etape != _etape:
				_etape = etape
				reste = RESTE
			_lignes = neuves
			queue_redraw()

	func _draw() -> void:
		var f := UiKit.font(600)
		var large := 0.0
		for l: Array in _lignes:
			large = maxf(large, f.get_string_size(l[1] + "   " + l[2], HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL).x)
		if _lignes.is_empty():
			return
		draw_rect(Rect2(0, 0, large + 66, LIGNE * _lignes.size() + 14), UiKit.PLATE)
		for i in _lignes.size():
			var l: Array = _lignes[i]
			var y := 7.0 + i * LIGNE
			UiKit.draw_icon(self, l[0], Vector2(14, y + 6), 20.0, UiKit.SNOW)
			draw_string(f, Vector2(46, y + 23), l[1], HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL, UiKit.SNOW)
			if l[2] != "":
				draw_string(f, Vector2(46, y + 23), l[2], HORIZONTAL_ALIGNMENT_RIGHT, large, UiKit.T_SMALL, UiKit.SNOW_SOFT)
				draw_rect(Rect2(46, y + LIGNE - 2, large * float(l[3]), 2), UiKit.SNOW_SOFT)


# ---------------------------------------------------------------- indices et actions

func prompt(action: String, content: String) -> void:
	_action = action
	_action_text = content


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_shown = ""


func _step_hint(delta: float, pace: float, riding: bool) -> void:
	var known: Dictionary = Save.settings.hints
	for h: Array in HINTS:
		var other: String = "steer_right" if h[0] == "steer_left" else h[0]
		if (h[0] != "tuck" or not riding) and (Input.is_action_pressed(h[0]) or Input.is_action_pressed(other)):
			if not known.has(h[0]):
				known[h[0]] = true
				if _hint >= 0 and HINTS[_hint][0] == h[0]:
					_hint = -1
					_hint_wait = 3.0
	if _hint >= 0:
		_hint_time -= delta
		if _hint_time <= 0.0:
			_skipped[_hint] = true
			_hint = -1
			_hint_wait = 6.0
		return
	_hint_wait -= delta
	if _hint_wait > 0.0 or riding:
		return
	for i in HINTS.size():
		var h: Array = HINTS[i]
		if not known.has(h[0]) and not _skipped.has(i) and pace >= h[2] and pace <= h[3]:
			_hint = i
			_hint_time = HINT_TIME
			return


func _show_prompt() -> void:
	var action := _action
	var content := _action_text
	if content == "" and _hint >= 0 and not en_epreuve:
		action = HINTS[_hint][0]
		content = HINTS[_hint][1]
	_prompt.visible = content != ""
	if not _prompt.visible or _prompt_shown == action + content:
		return
	_prompt_shown = action + content
	_prompt_text.text = content
	for c in _prompt_keys.get_children():
		_prompt_keys.remove_child(c)
		c.queue_free()
	for a: String in (["steer_left", "steer_right"] if action == "steer_left" and not _pad else [action]):
		_prompt_keys.add_child(UiKit.KeyCap.new(UiKit.key_name(a, _pad), _pad))
	_prompt.reset_size()


## Nom et points d'une figure, au bas de l'écran, le temps de les lire.
func figure(f: Dictionary) -> void:
	var nom := str(f.get("nom", ""))
	var points := int(f.get("points", 0))
	if nom in ["", "Saut"] or points <= 0 or not f.get("reussie", true):
		return
	_figure_nom.text = nom
	_figure_points.text = Langue.t("%s points", [UiKit.number(points)])
	if _figure_tw:
		_figure_tw.kill()
	_figure.visible = true
	_figure.modulate.a = 1.0
	_figure.reset_size()
	_figure_tw = create_tween()
	_figure_tw.tween_interval(1.7)
	_figure_tw.tween_property(_figure, "modulate:a", 0.0, UiKit.time(UiKit.D_LONG))
	_figure_tw.tween_callback(_figure.hide)


## Une annonce à la fois. `essentiel` faux : une découverte ou une petite aide, montrée seulement si le joueur
## a choisi « Toutes ». Au plus deux attendent ; une annonce déjà dite à l'instant ne revient pas.
func toast(title: String, content: String, color: Color, essentiel := true) -> void:
	var choix := int(Save.settings.notifications)
	if choix == 2 or (choix == 1 and not essentiel):
		return
	var t := Time.get_ticks_msec() / 1000.0
	if title + content == _dite and t - _dite_a < 8.0:
		return
	_dite = title + content
	_dite_a = t
	if _toasts.get_child_count() >= 1:
		if _toast_queue.size() >= 2:
			_toast_queue.pop_front()
		_toast_queue.append([title, content, color])
		return
	_annoncer(title, content, color)


func _annoncer(title: String, content: String, color: Color) -> void:
	var p := PanelContainer.new()
	p.tree_exited.connect(_next_toast, CONNECT_DEFERRED)
	p.add_theme_stylebox_override("panel", UiKit.flat(UiKit.PLATE, UiKit.RADIUS, Vector2(UiKit.S4, UiKit.S3)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	var h := UiKit.hbox(UiKit.S3)
	p.add_child(h)
	var run := ""
	for d: String in StationData.DIFF_COLORS:
		if StationData.DIFF_COLORS[d] == color:
			run = d
	h.add_child(UiKit.DiffIcon.new(run, 34.0) if run != "" else UiKit.Icon.new("fait" if color != UiKit.ACCENT else "neige", 28.0))
	var v := UiKit.vbox(-6)
	h.add_child(v)
	v.add_child(UiKit.title(title, 32))
	var mot := UiKit.wrapped(content)
	mot.custom_minimum_size.x = minf(UiKit.font(600).get_string_size(Langue.t(content), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL).x + 6.0, 380.0)
	v.add_child(mot)
	_toasts.add_child(p)
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, UiKit.time(UiKit.D_SHORT))
	tw.tween_interval(2.6 if _toast_queue.is_empty() else 1.8)
	tw.tween_property(p, "modulate:a", 0.0, UiKit.time(UiKit.D_LONG))
	tw.tween_callback(p.queue_free)


func _next_toast() -> void:
	if is_inside_tree() and not _toast_queue.is_empty() and _toasts.get_child_count() < 1:
		var t: Array = _toast_queue.pop_front()
		_annoncer(t[0], t[1], t[2])
