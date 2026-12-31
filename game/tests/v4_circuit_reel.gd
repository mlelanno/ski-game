extends "res://tests/v4_interface.gd"
## Une vraie saison du Grand Circuit à travers les écrans, au clavier. À lancer avec l'affichage.
## godot --path game res://tests/v4_circuit_reel.tscn -- zermatt [<dossier de captures>]

var ci: Circuit


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.settings = Save.DEFAULTS.duplicate(true)
	Save.progress = {"derniere": a[0]}
	dossier = a[1] if a.size() > 1 else ""
	GameInput.install()
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	ci = main.courses.circuit
	await _saison(a[0])
	print("CIRCUIT RÉEL V4 %s : %d échec(s)" % [a[0], rates])
	get_tree().quit(1 if rates else 0)


func _ecran(nom: String) -> void:
	var t := Time.get_ticks_msec()
	while main._stack.is_empty() and Time.get_ticks_msec() - t < 8000:
		await get_tree().process_frame
	await wait(0.4)
	check(main._stack.size() == 1, "%s : l'écran arrive" % nom)
	if dossier and not main._stack.is_empty():
		await garde("reel_circuit_" + nom, main._stack[-1], 0.3)


## Rend un résultat à la manche en cours, comme à l'arrivée.
func _arriver() -> void:
	var e: Dictionary = main.courses.epreuve
	var but := 60.0
	for x: Dictionary in e.adversaires:
		but = minf(but, float(x.v))
	ci._recevoir({"epreuve": e, "valeur": but + 0.4, "tableau": []})


## Une touche pour partir, une autre pour passer la présentation.
func _depart(quoi: String) -> void:
	var t := Time.get_ticks_msec()
	await touche(KEY_ENTER)
	while not ci.en_piste and Time.get_ticks_msec() - t < 10000:
		await get_tree().process_frame
	await wait(0.5)
	if not main._stack.is_empty():
		await touche(KEY_SPACE)
	while not main._stack.is_empty() and Time.get_ticks_msec() - t < 10000:
		await get_tree().process_frame
	check(ci.en_piste and main._stack.is_empty(), "%s : au départ en %.1f s" % [quoi, (Time.get_ticks_msec() - t) / 1000.0])

func _saison(station: String) -> void:
	main.open_circuit()
	await wait(0.3)
	await touche(KEY_ENTER)
	check(ci.etat().en_cours, "la saison commence")
	for i in Circuit.CALENDRIER.size():
		if Circuit.CALENDRIER[i][0] == station:
			ci.s.etape = i
	main.close_screen()
	main.open_circuit()
	await _ecran("calendrier")
	await _depart("première manche")
	await wait(1.0)
	_arriver()
	await _ecran("manche")
	await _depart("manche suivante")
	await wait(1.0)
	_arriver()
	await _ecran("suite")
	if ci.s.get("vue", "") == "tableau":
		return
	await touche(KEY_ENTER)
	await _ecran("apres_etape")
	if ci.finie():
		check(bouton(main._stack[-1], "Nouvelle saison") != null, "le globe est remis")
