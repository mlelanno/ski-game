extends "res://tests/shots.gd"
## Mêmes écrans dans plusieurs langues :
## godot --path game res://tests/langues_vues.tscn -- <station> <dossier> langues <vue,vue…> [ru,zh…]
## Les écrans sont rouverts dans chaque langue ; dans la neige, la langue change à chaud.

const A_CHAUD := ["depart", "glisse", "slalom", "o_panneau", "o_plan", "o_depart", "concours", "course", "direct"]

var _essai: RefCounted = load("res://tests/v4_circuit_ecrans.gd").Essai.new()


func _v_langues() -> void:
	var a := OS.get_cmdline_user_args()
	var codes: Array = Array(a[4].split(",")) if a.size() > 4 else Langue.NOMS.keys()
	main.meteo.releves[id] = {"temps": 1, "degres": -7.4, "vent": 3.2, "sol": 1.42, "nuages": 0.9, "rafales": 5.0}
	Save.progress["reprise"] = {"station": id, "x": 0.0, "z": 0.0, "fx": 1.0, "fz": 0.0, "hour": 14.4, "weather": -1}
	for v in a[3].split(","):
		for c: String in codes:
			Langue.poser(c)
			if c == codes[0] or not v in A_CHAUD:
				await call("_v_" + v)
			await frames(6)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out, id, v, c])


func _attendre(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _page(nom: String) -> void:
	main.close_screen()
	if main.state != Main.State.MENU:
		main.to_menu()
	main.menu.show_page(nom)
	await _attendre(0.8)


func _v_accueil() -> void: await _page("accueil")
func _v_jouer() -> void: await _page("jouer")
func _v_libre() -> void: await _page("depart")
func _v_menu_epreuves() -> void: await _page("epreuves")
func _v_stations() -> void: await _page("stations")


func _v_chargement() -> void:
	await _page("depart")
	main.menu._go_later = true
	main.menu._ranger()
	Chargement._dernier = -1
	seed(5)
	main.menu._fiche.montrer(id)
	await _attendre(1.2)
	main.menu._go_later = false


func _ouvrir(ecran: Callable) -> void:
	_play()
	ecran.call()
	await _attendre(0.5)


func _v_identite() -> void: await _ouvrir(main.open_identite)
func _v_epreuves() -> void: await _ouvrir(main.open_courses)
func _v_objectifs() -> void: await _ouvrir(main.open_objectifs)
func _v_collection() -> void: await _ouvrir(main.open_collection)
func _v_langue() -> void: await _ouvrir(func() -> void: main._push(ChoixLangue.new()))


func _reglage(i: int) -> void:
	await _ouvrir(main.open_settings)
	for c in main._stack[-1].find_children("*", "HBoxContainer", true, false):
		if c is Screens.Tabs:
			c.pick(i)
	await _attendre(0.3)


func _v_reglages_0() -> void: await _reglage(0)
func _v_reglages_1() -> void: await _reglage(1)
func _v_reglages_2() -> void: await _reglage(2)
func _v_figures() -> void:
	await _reglage(2)
	await _defiler(0.3)


func _v_reglages_3() -> void: await _reglage(3)
func _v_reglages_4() -> void: await _reglage(4)


func _circuit(nom: String, fin := false, cas := "") -> void:
	CircuitUi.circuit = _essai
	_essai.en_cours = nom != "vide"
	_essai.fin_etape = fin
	_essai.cas = cas
	_essai.finie = nom == "saison"
	await _ouvrir(main.open_circuit if nom in ["vide", "calendrier"] else main.open_ecran_circuit.bind(nom))


func _v_circuit_vide() -> void: await _circuit("vide")
func _v_circuit() -> void: await _circuit("calendrier")
func _v_manche() -> void: await _circuit("manche")
func _v_manche_fin() -> void: await _circuit("manche", true)
func _v_repeche() -> void: await _circuit("manche", false, "repeche")
func _v_elimine() -> void: await _circuit("manche", true, "elimine")
func _v_disqualifie() -> void: await _circuit("manche", false, "disqualifie")
func _v_tableau() -> void: await _circuit("tableau")
func _v_globe() -> void: await _circuit("saison")


func _v_resultat() -> void:
	var e: Dictionary = main.courses.liste()[0]
	var l := []
	for i in 8:
		l.append({"place": i + 1, "nom": "Toi" if i == 2 else "Maëlle Fontvieille", "pays": "fr", "v": 61.2 + i * 0.4, "moi": i == 2, "passages": [], "dossard": 4 + i * 3, "ecart": i * 0.4})
	await _ouvrir(func() -> void: main._push(CoursesUi.resultat(main, {"epreuve": e, "valeur": 62.0, "avant": 63.1, "record": true, "medaille": 1, "manquees": 2, "tableau": l, "detail": []})))


## Présentation télévisée puis course, avec la pause.
func _v_course() -> void:
	_play()
	main.courses.lancer(main.courses.liste()[0])
	await _attendre(3.0)


func _v_pause_course() -> void:
	if main.courses.phase == Courses.Phase.LIBRE:
		await _v_course()
	main.close_screen()
	main.open_pause()
	await _attendre(0.4)


## Bandeau de la course, départ donné.
func _v_direct() -> void:
	_play()
	main.courses.arreter()
	Save.settings.presentation_tele = false
	main.courses.lancer(main.courses.liste()[0])
	await _attendre(7.0)


## Bandeau à l'arrivée d'une manche du circuit, en tête alors que d'autres doivent encore passer.
func _v_arrivee() -> void:
	_play()
	main.courses.arreter()
	var e: Dictionary = main.courses.liste()[0].merged({"circuit": true, "genre": "slalom"}, true)
	main.courses.epreuve = e
	for d in main.find_children("*", "Control", true, false):
		if d is Direct:
			d._arrivee({"epreuve": e, "valeur": 62.0, "tableau": [{"place": 1, "nom": "Toi", "v": 62.0, "moi": true, "ecart": 0.0}]})
	await _attendre(0.5)


func _defiler(part: float) -> void:
	for s: ScrollContainer in main.find_children("*", "ScrollContainer", true, false):
		if s.is_visible_in_tree():
			s.scroll_vertical = int((s.get_v_scroll_bar().max_value - s.size.y) * part)
	await _attendre(0.3)


func _credits(part: float) -> void:
	await call("_v_credits")
	await _attendre(0.5)
	await _defiler(part)


func _v_credits_milieu() -> void: await _credits(0.9)
func _v_credits_fin() -> void: await _credits(1.0)


## Table des juges du concours, avec des notes posées à la main.
func _v_concours() -> void:
	_play()
	main.courses.arreter()
	Save.settings.presentation_tele = false
	var l := []
	for jour in 3:
		if l.is_empty():
			main.courses.composer(jour)
			l = main.courses.liste().filter(func(x: Dictionary) -> bool: return x.genre == "sauts")
	main.courses.lancer(l[0])
	await _attendre(1.5)
	main.set_process(false)
	main.set_physics_process(false)
	var c: Concours = main.courses.concours
	c.figures.assign([{"nom": "360 indy", "hauteur": 2.4, "reussie": true, "redite": false, "proprete": 0.9}, {"nom": "Backflip", "hauteur": 3.1, "reussie": true, "redite": false, "proprete": 0.8}])
	c.notes.assign([78, 81, 74])
	c.totaux.assign([78])
	c._compte = 1.0
	c.phase = Concours.Phase.NOTES
	for n in main.find_children("*", "Control", true, false):
		if n is Concours.Affiche:
			n.queue_redraw()
