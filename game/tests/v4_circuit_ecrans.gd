extends "res://tests/v4_interface.gd"
## Écrans du Grand Circuit et du choix de langue, sur des données d'essai.
## godot --headless --path game res://tests/v4_circuit_ecrans.tscn -- <station> [<dossier de captures>]


## Ce que doit offrir activities/circuit.gd.
class Essai extends RefCounted:
	signal ecran(nom: String)
	var appels: Array[String] = []
	var en_cours := false
	var finie := false
	var tour := 1
	var fin_etape := false
	var cas := ""          ## manche : "", "repeche", "elimine" ou "disqualifie"
	const NOMS := [["Reto Brunnschweiler", "ch"], ["Maëlle Fontvieille", "fr"], ["Aigerim Sarsenova", "kz"], ["Toi", "no"], ["Florian Unterkoglauer", "at"],
		["Lucía Robledano", "es"], ["Eirik Hallingstad", "no"], ["Ren Kurosaka", "jp"], ["Tommaso Prugnoli", "it"], ["Savannah Whitlock", "us"]]

	func _gens(n: int) -> Array:
		return range(n).map(func(i: int) -> Dictionary:
			var g: Array = NOMS[i % 10]
			return {"nom": g[0] if i < 10 or i % 10 == 3 else "%s %d" % [g[0], i / 10], "pays": g[1], "dossard": i + 1, "moi": i == 3, "points": maxi(620 - i * 27, 0)})

	func etat() -> Dictionary:
		var genres := ["descente", "slalom", "geant", "skicross", "parallele"]
		var ids := ["zermatt", "val_thorens", "kitzbuhel", "chamonix", "tignes_val_disere"].filter(func(x: String) -> bool: return x in PlanData.ids())
		var l := range(12).map(func(i: int) -> Dictionary: return {"station": ids[i % ids.size()], "genre": genres[i % 5], "lieu": "", "faite": i < 4 or finie, "place": [4, 1, 0, 12][i % 4]})
		var d := {}
		for g: String in genres:
			d[g] = _gens(12)
		return {"saison": 1, "en_cours": en_cours, "finie": finie, "etape": 12 if finie else 4, "etapes": l, "general": _gens(30), "disciplines": d}

	func manche() -> Dictionary:
		var l := _gens(30)
		for i in l.size():
			l[i].merge({"valeur": 98.42 + i * 0.37, "ecart": i * 0.37, "sorti": i > 27, "points": maxi(100 - i * 9, 0) if fin_etape else 0}, true)
		if cas:
			l.insert(24, l.pop_at(3))
			for i in range(24 if cas != "repeche" else 25, 30):
				l[i].merge({"sorti": true, "elimine": cas != "disqualifie" or i > 24, "points": 0}, true)
		return {"genre": "slalom", "lieu": "Slalom Ventina Ghiacciaio", "numero": 2 if fin_etape else 1, "manches": 2, "unite": "temps", "lignes": l, "refaire": true, "derniere": fin_etape}.merged({"repeche": true} if cas == "repeche" else ({"motif": "Disqualifié, porte manquée"} if cas == "disqualifie" else {}))

	func tableau() -> Dictionary:
		var g := _gens(32)
		var tours := []
		for t in 4:
			var series := []
			for s: int in [8, 4, 2, 2][t]:
				var c := []
				for k in 4:
					if t <= tour:
						var p: Dictionary = g[(s * 4 + k) * [1, 2, 4, 4][t] % 32].duplicate() if t > 0 else g[s * 4 + k].duplicate()
						p.moi = s == 0 and k == 3
						if p.moi:
							p.nom = "Toi"
						p.rang = [2, 3, 4, 1][k] if t < tour else 0
						p.qualifie = p.rang in [1, 2]
						c.append(p)
					else:
						c.append({})
				series.append({"petite": t == 3 and s == 0, "finie": t < tour, "coureurs": c})
			tours.append({"cle": ["huitiemes", "quarts", "demies", "finales"][t], "series": series})
		return {"tour": mini(tour, 3), "serie": 0, "tours": tours}

	func commencer() -> void:
		en_cours = true
		finie = false
		appels.append("commencer")

	func partir() -> void: appels.append("partir")
	func refaire() -> void: appels.append("refaire")
	func abandonner() -> void:
		en_cours = false
		appels.append("abandonner")


## Une langue 40 % plus longue que le français : les cadres doivent tenir.
class Longue extends Translation:
	func _get_message(texte: StringName, _c: StringName) -> StringName:
		var s := String(texte)
		return s + " " + "ötzüngen ".repeat(ceili(s.length() * 0.4 / 9.0)).left(maxi(int(s.length() * 0.4) - 1, 1))

	func _get_plural_message(_un: StringName, plusieurs: StringName, _n: int, c: StringName) -> StringName:
		return _get_message(plusieurs, c)


var essai := Essai.new()


func _ready() -> void:
	CircuitUi.circuit = essai
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.settings = Save.DEFAULTS.duplicate(true)
	Save.progress = {"derniere": a[0]}
	GameInput.install()
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	CircuitUi.circuit = essai          # à la place de la vraie saison
	essai.ecran.connect(main.open_ecran_circuit)
	if a.size() > 1:
		dossier = a[1]
		DirAccess.make_dir_recursive_absolute(dossier)
		for t: Vector2i in TAILLES:
			get_window().size = t
			await wait(0.6)
			await _vues(str(t.y))
		await wait(0.1)
		get_window().size = TAILLES[0]
		await wait(0.2)
		var l := Longue.new()
		l.locale = "de"
		TranslationServer.add_translation(l)
		TranslationServer.set_locale("de")
		Langue.actuelle = "de"
		await wait(0.6)
		check(tr("Continuer") != "Continuer", "les textes longs sont en place (%s)" % TranslationServer.get_locale())
		await _vues("long")
	else:
		await _clics()
	print("CIRCUIT V4 %s : %d échec(s)" % [a[0], rates])
	get_tree().quit(1 if rates else 0)


func _clics() -> void:
	main.menu.show_page("epreuves")
	await wait(0.2)
	var f: Control
	for c in main.menu.find_children("*", "Button", true, false):
		if c is Menu.Facon and c._nom == "Compétition":
			f = c
	await clic(f)
	check(main._stack.size() == 1, "Compétition s'ouvre depuis Épreuves")
	await clic(bouton(main._stack[-1], "Commencer la saison"))
	check(essai.en_cours and main._stack.size() == 1 and bouton(main._stack[-1], "Prendre le départ") != null, "la saison commence, le calendrier suit")
	await touche(KEY_ENTER)
	check(essai.appels[-1] == "partir" and main._stack.is_empty(), "Entrée prend le départ")
	essai.ecran.emit("manche")
	await wait(0.2)
	await touche(KEY_ENTER)
	check(essai.appels.count("partir") == 2 and main._stack.is_empty(), "entre deux manches, une seule touche")
	essai.ecran.emit("manche")
	await wait(0.2)
	await clic(bouton(main._stack[-1], "Refaire la manche"))
	check(essai.appels[-1] == "refaire" and main._stack.is_empty(), "Refaire la manche")
	essai.ecran.emit("tableau")
	await wait(0.2)
	await touche(KEY_ENTER)
	check(essai.appels.count("partir") == 3, "Continuer après le tableau")
	essai.fin_etape = true
	essai.ecran.emit("manche")
	await wait(0.2)
	await touche(KEY_ENTER)
	await wait(0.2)
	check(main._stack.size() == 1 and bouton(main._stack[-1], "Prendre le départ") != null, "l'étape finie rend le calendrier")
	await touche(KEY_ESCAPE)
	check(main._stack.is_empty(), "Échap ferme le calendrier")
	main.open_circuit()
	await wait(0.2)
	var b := bouton(main._stack[-1], "Abandonner la saison")
	await clic(b)
	check(essai.en_cours, "abandonner demande confirmation")
	await clic(b)
	check(not essai.en_cours, "puis abandonne")
	var l := ChoixLangue.new()
	l.fini.connect(main.back)
	main._push(l)
	await wait(0.2)
	await touche(KEY_ENTER)
	check(main._stack.is_empty() and Save.settings.get("langue", "") == Langue.actuelle, "la langue choisie est gardée")


func _vues(tag: String) -> void:
	Save.settings["langue"] = "fr"
	essai.finie = false
	essai.fin_etape = false
	main.menu.show_page("epreuves")
	await garde(tag + "_circuit_menu", main.menu, 0.5)
	for v: Array in [["vide", false, false, false], ["calendrier", true, false, false], ["manche", true, false, false], ["manche_fin", true, true, false], ["tableau", true, false, false], ["tableau_fin", true, false, false], ["globe", true, false, true]]:
		essai.en_cours = v[1]
		essai.fin_etape = v[2]
		essai.finie = v[3]
		essai.tour = 4 if v[0] == "tableau_fin" else (2 if tag == "1080" else 1)
		if v[0] in ["vide", "calendrier"]:
			main.open_circuit()
		else:
			main.open_ecran_circuit({"manche_fin": "manche", "tableau_fin": "tableau", "globe": "saison"}.get(v[0], v[0]))
		await garde("%s_circuit_%s" % [tag, v[0]], main._stack[-1], 0.5)
		main.close_screen()
	if tag != "long":
		var l := ChoixLangue.new()
		main._push(l)
		await garde(tag + "_langue", l, 0.4)
		main.close_screen()
