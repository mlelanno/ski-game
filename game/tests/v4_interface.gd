extends Node
## Interface V4 à la souris et au clavier. godot --headless --path game res://tests/v4_interface.tscn -- <station> [<dossier de captures>]

const TAILLES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]

var main: Main
var rates := 0
var dossier := ""


func check(vrai: bool, quoi: String) -> void:
	print("  ok : " if vrai else "  ÉCHEC : ", quoi)
	if not vrai:
		rates += 1


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.settings = Save.DEFAULTS.duplicate(true)
	Save.progress = {"derniere": a[0]}
	GameInput.install()
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	await wait(0.1)
	while not main.loaded():
		await get_tree().process_frame
	main.map.instant = true
	if a.size() > 1:
		dossier = a[1]
		DirAccess.make_dir_recursive_absolute(dossier)
		for t: Vector2i in TAILLES:
			get_window().size = t
			await wait(0.6)
			await _images(str(t.y))
	else:
		await _parcours()
		await _identite()
		await _tenues()
		await _annonces()
		await _pause()
	print("INTERFACE V4 %s : %d échec(s)" % [a[0], rates])
	get_tree().quit(1 if rates else 0)


func _parcours() -> void:
	print("Accueil")
	var m := main.menu
	check(m._page == "accueil" and focus() is Button, "l'accueil s'ouvre, un bouton est choisi")
	await clic(bouton(m._home, "Jouer"))
	check(m._page == "jouer", "Jouer à la souris")
	await clic(m.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b is Menu.Facon)[1])
	check(m._page == "epreuves" and m._courses.get_child_count() in range(1, 6), "Épreuves : %d du jour" % m._courses.get_child_count())
	await touche(KEY_ESCAPE)
	check(m._page == "jouer", "Échap revient au choix")
	await touche(KEY_ESCAPE)
	check(m._page == "accueil", "Échap revient à l'accueil")


func _identite() -> void:
	print("Mon skieur")
	main.open_identite()
	await wait(0.2)
	var s: Identite = main._stack[-1]
	var nom: LineEdit = s.find_children("*", "LineEdit", true, false)[0]
	await clic(nom)
	nom.text = "Léa"
	nom.text_changed.emit("Léa")
	nom.grab_focus()
	await touche(KEY_DOWN)
	await touche(KEY_RIGHT)
	var avant := int(Save.DEFAULTS.joueur.dossard)
	check(Identites.joueur().nom == "Léa" and int(Identites.joueur().dossard) != avant, "nom et dossard gardés")
	await touche(KEY_DOWN)
	await touche(KEY_DOWN)
	await touche(KEY_RIGHT)
	check(int(Identites.joueur().peau) == int(Save.DEFAULTS.joueur.peau) + 1, "peau changée aux flèches")
	for b: Button in s._liste.get_children():
		if b.text == "Norvège":
			b.pressed.emit()
	check(s._pays.text == "Norvège", "pays choisi")
	await touche(KEY_ESCAPE)
	check(main._stack.is_empty(), "Échap referme")


func _tenues() -> void:
	print("Mes tenues")
	main.open_gear()
	await wait(0.3)
	var w: Wardrobe = main._stack[-1]
	Save.settings.wear = {"veste": "arcteryx_sabre/ciel", "ski": "rossignol_hero_st/violet"}
	(w._rail["mes"] as Control).grab_focus()
	await wait(0.2)
	await clic(w._champ)
	w._champ.text = "Dimanche"
	w._champ.text_changed.emit("Dimanche")
	await clic(bouton(w, "Enregistrer"))
	check(Save.settings.presets.has("Dimanche") and w._grid.get_child_count() == 1, "tenue enregistrée")
	main.set_gear("snowboard", 2)
	check(Save.settings.wear.is_empty() or Save.settings.gear == "snowboard", "autre tenue portée")
	w._montrer_tenues()
	await wait(0.2)
	await clic(w._grid.get_child(0))
	check(Save.settings.gear == "ski" and Save.settings.wear.get("ski") == "rossignol_hero_st/violet", "tenue rechargée d'un clic")
	(w._grid.get_child(0) as Control).grab_focus()
	await wait(0.1)
	var b := bouton(w, "Supprimer")
	await clic(b)
	check(Save.settings.presets.has("Dimanche"), "un premier appui demande confirmation")
	await clic(b)
	check(Save.settings.presets.is_empty(), "le second supprime")
	await touche(KEY_ESCAPE)
	check(main._stack.is_empty(), "Échap referme le vestiaire")


func _annonces() -> void:
	print("Annonces")
	main.start()
	await wait(1.0)
	var h := main.hud
	for c in h._toasts.get_children():
		c.free()
	h._toast_queue.clear()
	for mode in 3:
		Save.settings.notifications = mode
		h.toast("Essai %d" % mode, "Secondaire", UiKit.TEAL, false)
		h.toast("Essai %d" % mode, "Important", UiKit.TEAL)
		h.toast("Essai %d" % mode, "Important", UiKit.TEAL)
		var n := h._toasts.get_child_count() + h._toast_queue.size()
		check(n == 2 - mode and h._toasts.get_child_count() <= 1, "réglage %d : %d annonce(s), jamais deux ensemble" % [mode, n])
		h._toast_queue.clear()
		for c in h._toasts.get_children():
			c.free()
		h._toast_queue.clear()
	Save.settings.notifications = 1
	h.figure({"nom": "360 indy", "points": 420, "reussie": true})
	check(h._figure.visible and "420" in h._figure_points.text, "figure nommée avec ses points")


func _pause() -> void:
	print("Pause en épreuve")
	Save.settings.presentation_tele = false
	var e: Dictionary = main.courses.liste()[0]
	main.courses.lancer(e)
	await wait(0.5)
	await touche(KEY_ESCAPE)
	check(main._stack.size() == 1, "Échap ouvre la pause pendant une épreuve")
	await clic(bouton(main._stack[-1], "Recommencer l'épreuve"))
	await wait(0.4)
	check(main.courses.phase != Courses.Phase.LIBRE and main.courses.epreuve.id == e.id and not main.ui_open(), "Recommencer relance la même")
	await touche(KEY_ESCAPE)
	await clic(bouton(main._stack[-1], "Quitter l'épreuve"))
	await wait(0.2)
	check(main.courses.phase == Courses.Phase.LIBRE and not main.ui_open(), "Quitter rend le ski libre")
	await touche(KEY_ESCAPE)
	check(bouton(main._stack[-1], "Quitter l'épreuve") == null, "rien de plus dans la pause hors épreuve")
	main.close_screen()


# ---------------------------------------------------------------- captures

func _images(tag: String) -> void:
	Save.progress["reprise"] = {"station": main.world.station.id, "x": 0.0, "z": 0.0, "fx": 1.0, "fz": 0.0, "hour": 14.4, "weather": -1}
	Save.settings.joueur = {"nom": "Léa", "pays": "no", "dossard": 27, "silhouette": 1, "peau": 2, "cheveux": 5}
	Save.settings.presets = {"Dimanche": {"outfit": 0, "gear": "ski", "wear": {"veste": "arcteryx_sabre/ciel"}},
		"Grand froid": {"outfit": 4, "gear": "snowboard", "wear": {}}}
	main.meteo.releves[main.world.station.id] = {"temps": 1, "degres": -7.4, "vent": 3.2, "sol": 1.42, "nuages": 0.9, "rafales": 5.0}
	if main.state != Main.State.MENU:
		main.to_menu()
	for p: String in ["accueil", "jouer", "epreuves", "depart", "stations"]:
		main.menu.show_page(p)
		await garde(tag + "_menu_" + p, main.menu, 0.8)
	main.menu.show_page("depart")
	main.menu._go_later = true
	main.menu._ranger()
	main.menu._fiche.montrer(main.world.station.id)
	await garde(tag + "_chargement", main.menu._fiche, 1.2)
	main.menu._go_later = false
	main.menu.show_page("jouer")
	main.open_identite()
	await garde(tag + "_identite", main._stack[-1], 1.0)
	for n in main._stack[-1].find_children("*", "Control", true, false):
		if n is Identite.Nuancier and n.label == "Cheveux" and tag != "1080" or n is Identite.Nuancier and n.label == "Peau" and tag == "1080":
			n.grab_focus()
	await garde(tag + "_identite_cheveux", main._stack[-1], 1.0)
	main.close_screen()
	main.open_gear()
	await wait(0.8)
	for f: String in ["mes", "ski"]:
		(main._stack[-1]._rail[f] as Control).grab_focus()
		await garde("%s_vestiaire_%s" % [tag, f], main._stack[-1], 1.6)
	main.close_screen()
	main.start()
	await wait(1.5)
	main.hud.toast("Piste descendue", "Une annonce seule, courte.", UiKit.TEAL)
	main.hud.figure({"nom": "360 indy", "points": 420, "reussie": true})
	await garde(tag + "_glisse", main.hud, 0.5)
	main.courses.lancer(main.courses.liste()[0])
	await wait(0.5)
	main.open_pause()
	await garde(tag + "_pause", main._stack[-1], 0.4)
	main.courses.arreter()
	main.close_screen()
	for i in 4:
		main.open_settings()
		for c in main._stack[-1].find_children("*", "HBoxContainer", true, false):
			if c is Screens.Tabs:
				c.pick(i)
		await garde("%s_reglages_%d" % [tag, i + 1], main._stack[-1], 0.4)
		main.close_screen()
	for s: Array in [["carnet", main.open_journal], ["credits", main.open_credits], ["epreuves", main.open_courses]]:
		s[1].call()
		await garde("%s_%s" % [tag, s[0]], main._stack[-1], 0.5)
		main.close_screen()
	main.open_map()
	await garde(tag + "_plan", main.map, 1.0)
	await touche(KEY_M)


func garde(nom: String, racine: Node, attente: float) -> void:
	await wait(attente)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [dossier, nom], 0.9)
	var vue := Rect2(Vector2.ZERO, main.menu.get_viewport_rect().size).grow(1.0)
	var hors := PackedStringArray()
	for c: Control in racine.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and (c is Label or c is BaseButton or c is UiKit.Dial) and not _defile(c) and not vue.encloses(c.get_global_rect()):
			hors.append("%s « %s » %s" % [c.get_class(), c.get("text"), c.get_global_rect()])
	check(hors.is_empty(), nom + (" tient dans l'écran" if hors.is_empty() else " : dépasse " + ", ".join(hors)))


func _defile(c: Node) -> bool:
	while c:
		if c is ScrollContainer:
			return true
		c = c.get_parent()
	return false


# ---------------------------------------------------------------- gestes

func focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func bouton(racine: Node, texte: String) -> Button:
	for b: Button in racine.find_children("*", "Button", true, false):
		if b.text == texte and b.is_visible_in_tree():
			return b
	return null


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func touche(k: Key) -> void:
	for bas: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = bas
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame


func clic(c: Control) -> void:
	if c == null:
		check(false, "commande à cliquer introuvable")
		return
	var p := get_viewport().get_screen_transform() * c.get_global_rect().get_center()
	for bas: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = p
		e.global_position = p
		e.pressed = bas
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame
