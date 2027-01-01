class_name Aujourdhui
extends PanelContainer
## Plaque « Aujourd'hui sur… » du menu : le vrai temps de la station (Open-Meteo) et les épreuves du jour,
## ou la fiche de l'épreuve choisie. Sans connexion, elle le dit et garde les épreuves.

signal choisie(epreuve: Dictionary)

const LARGE := 470.0

var _main: Main
var _titre := UiKit.title("", 38)
var _meteo := Meteo.new()
var _corps := UiKit.vbox(0)
var _station := ""
var _mode := ""                  ## "meteo", "liste" ou "detail"
var _fait := ""                  ## ce que le corps montre déjà
var _tic := 0.0


func _init(main: Main) -> void:
	_main = main
	add_theme_stylebox_override("panel", UiKit.flat(UiKit.PLATE, UiKit.RADIUS, Vector2(UiKit.S5, UiKit.S4)))
	custom_minimum_size.x = LARGE
	var v := UiKit.vbox(UiKit.S2)
	add_child(v)
	_titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_titre.custom_minimum_size.x = LARGE - UiKit.S5 * 2.0
	v.add_child(_titre)
	v.add_child(_meteo)
	v.add_child(_corps)
	minimum_size_changed.connect(reset_size, CONNECT_DEFERRED)      # se resserre quand le texte est plus court


func montrer(id: String, mode: String) -> void:
	if id != _station:
		_station = id
		_titre.text = Langue.t("Aujourd'hui sur %s", [PlanData.brief(id).short_name])
	if mode != "detail" or _mode != "detail":
		_fait = ""
	_mode = mode
	_meteo.visible = mode != "detail"
	_tic = 0.0
	_process(0.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _station != "":
		_titre.text = Langue.t("Aujourd'hui sur %s", [PlanData.brief(_station).short_name])


## Fiche d'une épreuve, sur la page des épreuves.
func detail(e: Dictionary) -> void:
	_mode = "detail"
	_vider()
	_fait = "detail"
	_meteo.hide()                # la place va à l'épreuve
	_corps.add_child(UiKit.rule())
	var v := UiKit.vbox(UiKit.S1)
	_corps.add_child(v)
	CoursesUi._detail(v, _main, e)


## Les épreuves sont celles du monde posé : il faut que ce soit cette station.
func epreuves() -> Array:
	return _main.courses.liste().slice(0, 5) if _main.pose() and _main.world.station.id == _station else []


func _vider() -> void:
	for c in _corps.get_children():
		_corps.remove_child(c)
		c.queue_free()


func _process(delta: float) -> void:
	if size.y > get_combined_minimum_size().y + 1.0:      # les textes à la ligne se mesurent après coup
		reset_size()
	_tic -= delta
	if _tic > 0.0 or not visible or _station == "":
		return
	_tic = 0.5
	_meteo.ecrire(_main.meteo, _station)
	if _mode != "liste":
		if _mode == "meteo" and _fait != "meteo":
			_vider()
			_fait = "meteo"
		return
	var l := epreuves()
	var cle := "%s %d" % [_station, l.size()] if _main.pose() else "attente"
	if cle == _fait:
		return
	_fait = cle
	_vider()
	_corps.add_child(UiKit.rule())
	var tete := UiKit.margins(0, UiKit.S2, 0, UiKit.S1)
	tete.add_child(UiKit.text("Épreuves du jour", UiKit.T_BODY, 700))
	_corps.add_child(tete)
	if l.is_empty():
		_corps.add_child(UiKit.wrapped("Aucune épreuve ici aujourd'hui." if _main.pose() else "Les pistes se préparent."))
	for e: Dictionary in l:
		var b := Ligne.new(e, _main.courses.meilleur(e))
		b.pressed.connect(func() -> void:
			Sfx.play("click")
			choisie.emit(e))
		_corps.add_child(b)


## Le temps réel : dessin, température, vent et neige.
class Meteo extends Control:
	var _icone := ""
	var _degres := ""
	var _lignes := PackedStringArray()

	func _init() -> void:
		custom_minimum_size.y = 84
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func ecrire(m: MeteoReelle, id: String) -> void:
		var r: Dictionary = m.releves.get(id, {})
		_degres = ""
		_icone = ""
		if bool(Save.settings.hors_connexion):
			_lignes = ["Le temps est celui du jeu", "Jeu hors connexion"]
		elif r.is_empty():
			_lignes = ["Météo réelle indisponible pour le moment"] if m.en_panne() else ["Lecture de la météo réelle"]
		else:
			_icone = ["soleil", "neige", "brouillard", "nuage", "neige", "nuage", "vent"][clampi(int(r.temps), 0, 6)]
			_degres = "%d\u00a0°" % roundi(r.degres)
			_lignes = [Langue.t("%s, vent %d km/h", [Langue.t(_ciel(r)), roundi(float(r.vent) * 3.6)])]
			if float(r.sol) >= 0.0:
				_lignes.append(Langue.t("%d cm de neige au sol", [roundi(float(r.sol) * 100.0)]))
			_lignes.append("En direct, Open-Meteo")
		queue_redraw()

	static func _ciel(r: Dictionary) -> String:
		match int(r.temps):
			SkyCycle.Weather.NEIGE: return "Il neige"
			SkyCycle.Weather.TEMPETE: return "Tempête de neige"
			SkyCycle.Weather.BROUILLARD: return "Brouillard"
		return "Couvert" if r.nuages > 0.7 else ("Nuageux" if r.nuages > 0.3 else "Grand ciel bleu")

	func _draw() -> void:
		var x := 0.0
		if _degres != "":
			UiKit.draw_icon(self, _icone, Vector2(0, 18), 46.0, UiKit.HERE)
			draw_string(UiKit.display(), Vector2(58, 60), _degres, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, UiKit.SNOW)
			x = 74.0 + UiKit.display().get_string_size(_degres, HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
		var y := size.y * 0.5 - _lignes.size() * 13.0 + 19.0
		for i in _lignes.size():
			UiKit.draw_fit(self, UiKit.font(600), Vector2(x, y + i * 26.0), Langue.t(_lignes[i]), size.x - x, UiKit.T_SMALL if i > 0 or _degres == "" else 22,
				UiKit.SNOW if i == 0 else UiKit.SNOW_SOFT)


## Une épreuve sur une ligne : dessin du genre, titre, heure, médaille.
class Ligne extends Button:
	var _e := {}
	var _best := {}

	func _init(e: Dictionary, best: Dictionary) -> void:
		_e = e
		_best = best
		custom_minimum_size.y = UiKit.TARGET
		tooltip_text = Langue.lieu(e.lieu)
		for s: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		mouse_entered.connect(grab_focus)
		focus_entered.connect(func() -> void: Sfx.play("hover"))

	func _draw() -> void:
		var on := has_focus()
		if on:
			draw_style_box(UiKit.Sign.new(UiKit.HERE), Rect2(Vector2(-10, 0), size + Vector2(20, 0)))
		var encre := UiKit.INK if on else UiKit.SNOW
		var mid := size.y * 0.5
		CoursesUi.draw_kind(self, _e.genre, Vector2(15, mid), 28.0, encre)
		var heure := Courses.heure_texte(_e.heure)
		var w := UiKit.font(600).get_string_size(heure, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL).x
		draw_string(UiKit.font(600), Vector2(size.x - w - 38, mid + 7), heure, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL, encre)
		CoursesUi.Medal.paint(self, Vector2(size.x - 14, mid), 10.0, int(_best.get("medaille", 0)))
		var l := TextLine.new()
		l.add_string(Langue.t(_e.titre), UiKit.font(700), 22)
		l.width = size.x - w - 94.0
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.draw(get_canvas_item(), Vector2(40, mid - 15), encre)
