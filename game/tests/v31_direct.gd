extends "res://tests/shots.gd"
## Concurrents, drapeaux et direct télé :
## godot res://tests/v31_direct.tscn -- <station> <dossier> [verifs,images,cadence]

var rate := 0


func check(bon: bool, texte: String) -> void:
	print("  %s  %s" % ["ok  " if bon else "RATÉ", texte])
	rate += int(not bon)


func attend(s: float) -> void:
	var t := 0.0
	while t < s:
		await get_tree().process_frame
		t += get_process_delta_time()


func garde(nom: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, nom])


func touche() -> void:
	for b: bool in [true, false]:
		var k := InputEventKey.new()
		k.keycode = KEY_K
		k.physical_keycode = KEY_K
		k.pressed = b
		Input.parse_input_event(k)
	Input.flush_buffered_events()


func pilote(vite: float) -> void:
	var co := main.courses
	var e := co.epreuve
	var s := main.skier
	var but: Vector2 = e.ligne[mini(co._k + 2, e.ligne.size() - 1)]
	if co.porte < e.portes.size():
		var p: Vector3 = e.portes[co.porte].p
		if e.genre in ["slalom", "geant", "parallele"] or Vector2(p.x - s.pos.x, p.z - s.pos.z).length() < 70.0 or co._k + 2 >= e.ligne.size():
			but = Vector2(p.x, p.z) + e.portes[co.porte].dir * 3.0
	var d := but - Vector2(s.pos.x, s.pos.z)
	var ec := wrapf(s.yaw - atan2(-d.x, -d.y), -PI, PI)
	main.controls.steer = clampf(ec * 2.5, -1.0, 1.0)
	main.controls.tuck = 1.0 if absf(ec) < 0.4 and s.speed() < vite else 0.0
	main.controls.brake = 1.0 if s.speed() > vite + 2.0 else 0.0


func epreuve(genre: String) -> Dictionary:
	for j in 6:                            # le programme tourne : on cherche sur plusieurs jours
		for e in main.courses.liste():
			if e.genre == genre:
				return e
		main.courses.composer(j)
	return {}


func haut() -> Control:
	return main._stack[-1] if main._stack else null


func _v_verifs() -> void:
	_play()
	print("Identités")
	var gens := Identites.tous()
	var pays_ := {}
	var bon := true
	for g: Dictionary in gens.values():
		pays_[g.pays] = true
		bon = bon and Drapeaux.texture(g.pays) != null and Identites.TRAITS.has(g.trait) and Identites.TERRAINS.has(g.specialite) and g.phrase != ""
		bon = bon and is_equal_approx(Identites.cumul(g.id, 0.0), 0.0) and is_equal_approx(Identites.cumul(g.id, 1.0), 1.0)
		var t := 0.0                    # la vitesse et le temps écoulé racontent la même course
		for i in 400:
			t += 1.0 / 400.0 / Identites.rythme(g.id, (i + 0.5) / 400.0)
			bon = bon and absf(t - Identites.cumul(g.id, (i + 1) / 400.0)) < 0.002
	check(bon and gens.size() >= 60 and pays_.size() >= 20, "%d concurrents, %d pays, drapeaux et allures justes" % [gens.size(), pays_.size()])
	var index := JSON.parse_string(FileAccess.get_file_as_string("res://data/concurrents.json")) as Dictionary
	check((index.pays as Dictionary).keys().all(func(c: String) -> bool: return Drapeaux.texture(c) != null), "%d pays ont leur drapeau" % index.pays.size())
	var sans := ""
	for s in DirAccess.get_directories_at("res://data/stations"):
		var f := "res://data/stations/%s/station.json" % s
		if FileAccess.file_exists(f):
			var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f))
			if Drapeaux.station(s, str(doc.get("country", ""))).is_empty() or Drapeaux.station(s, str(doc.country)).any(func(c: String) -> bool: return Drapeaux.texture(c) == null):
				sans += " %s (%s)" % [s, doc.get("country", "")]
	check(sans == "", "chaque station a son drapeau" + sans)
	check(Drapeaux.station("zermatt", "Suisse / Italie") == ["ch", "it"] and Drapeaux.station("glencoe", "Royaume-Uni")[0] == "gb-sct", "Zermatt : deux drapeaux ; Glencoe : Écosse d'abord")
	var p := Identites.pnj(41, id, "France")
	check(p == Identites.pnj(41, id, "France") and p.nom != "", "un passant garde son nom : %s, %s" % [p.nom, Identites.nom_pays(p.pays)])

	print("Engagés")
	var locaux := 0
	var courses := 0
	for e in main.courses.liste():
		var l: Array = e.get("adversaires", [])
		if l.is_empty():
			continue
		courses += 1
		var vus := {}
		bon = true
		for i in l.size():
			bon = bon and not vus.has(l[i].id) and gens.has(l[i].id) and l[i].nom == gens[l[i].id].nom
			vus[l[i].id] = true
			locaux += int(l[i].pays in Drapeaux.station(id, str(main.world.station.doc.country)))
			bon = bon and (i == 0 or (float(l[i].v) >= float(l[i - 1].v)) == Courses.moins_est_mieux(e.genre) or l[i].v == l[i - 1].v)
		check(bon, "%s : %s" % [e.titre, ", ".join(l.map(func(a: Dictionary) -> String: return "%s (%s)" % [a.nom, a.pays]))])
	check(locaux >= courses, "%d gens du pays sur %d épreuves" % [locaux, courses])

	print("Déroulé")
	var e := epreuve("descente")
	if e.is_empty():
		e = epreuve("slalom")
	main.courses.lancer(e)
	await attend(0.1)
	check(haut() is Direct.Generique and main.courses.phase == Courses.Phase.PRET, "le générique retient le décompte")
	var dos := {}
	for a: Dictionary in e.adversaires:
		dos[int(a.dossard)] = true
	check(dos.size() == e.adversaires.size() and not dos.has(Identites.joueur().dossard), "un dossard par coureur")
	touche()
	await attend(0.1)
	check(haut() == null and main.courses.phase == Courses.Phase.PRET, "une touche suffit pour passer")
	main.courses.arreter()
	main.courses.lancer(e)
	await attend(4.2)
	check(haut() == null, "la deuxième fois, générique court")
	main.courses.arreter()
	Save.settings.presentation_tele = false
	main.courses.lancer(e)
	await attend(0.1)
	check(haut() == null, "réglage coupé : pas de générique")
	main.courses.arreter()
	Save.settings.presentation_tele = true

	print("Arrivée")
	for g: String in ["slalom", "course"]:
		e = epreuve(g)
		if e.is_empty():
			continue
		await courir(e)
		await attend(Direct.APRES + 0.4)
		check(haut() is Direct.Arrivee, g + " : ralenti après la ligne")
		touche()
		await attend(0.3)
		check(haut() is Direct.Arrivee and Engine.time_scale == 1.0 and main.courses.epreuve.is_empty(), g + " : podium, plus rien de la course en piste")
		touche()
		await attend(0.3)
		check(main._stack.size() == 1 and not haut() is Direct.Arrivee and main.model.visible, g + " : écran de résultat")
		main.close_screen()
	var b := Identites.bilan(e.adversaires[0].id) if e else {}
	check(b.get("courses", 0) >= 1, "bilan gardé : %s" % b)
	Identites.noter(main.courses.classement(e, 1.0))
	check(Identites.ennemi() != "", "un rival se dégage : %s, %s" % [Identites.fiche(Identites.ennemi()).nom, Identites.duel(Identites.ennemi())])
	# Quitter pendant le ralenti rend tout en ordre.
	await courir(e)
	await attend(Direct.APRES + 0.4)
	main.close_screen()
	main.to_menu()
	await attend(0.2)
	check(Engine.time_scale == 1.0 and main.courses.epreuve.is_empty() and main.courses.rivaux.is_empty() and main.replay._scene == false, "quitter en plein ralenti : rien ne reste")
	print("%d raté" % rate)


## Court l'épreuve en simulation, sans attendre l'affichage.
func courir(e: Dictionary) -> void:
	main.courses.lancer(e)
	await attend(0.05)
	touche()
	await attend(0.05)
	var t := 0.0
	main.set_process(false)
	while main.courses.phase != Courses.Phase.LIBRE and t < 400.0:
		if main.courses.phase == Courses.Phase.COURSE:
			pilote({"slalom": 11.0, "geant": 14.0}.get(e.genre, 24.0))
		main._process(1.0 / 40.0)
		main.replay.noter(1.0 / 40.0)
		t += 1.0 / 40.0
	main.controls = Skier.Controls.new()
	main.set_process(true)


func _v_images() -> void:
	_play()
	for g: String in ["descente", "course"]:
		var e := epreuve(g)
		if e.is_empty():
			continue
		main.courses.lancer(e)
		await attend(0.1)
		if haut() is Direct.Generique:
			var gen: Direct.Generique = haut()
			for v: Array in [["1_station", 0.9], ["2_piste", 4.6], ["3_rival", 7.6]]:
				gen.t = v[1]
				await attend(0.9)
				await garde(g + "_" + v[0])
			touche()
		await attend(0.3)
		main.courses.compte = 0.05
		var t := 0.0
		var pris := false
		while main.courses.phase != Courses.Phase.LIBRE and t < 110.0:
			if main.courses.phase == Courses.Phase.COURSE:
				pilote(24.0)
			await get_tree().process_frame
			t += get_process_delta_time()
			var vu: bool = _direct()._inter.size() > 0 if g == "descente" else t > 14.0
			if vu and not pris:
				pris = true
				await attend(0.5)
				await garde(g + "_4_course")
		main.controls = Skier.Controls.new()
		if main.courses.phase != Courses.Phase.LIBRE:
			print("%s : le pilote est resté en route" % g)
			main.courses.arreter()
			continue
		await attend(0.8)
		await garde(g + "_5_arrivee")
		await attend(2.6)
		await garde(g + "_6_ralenti")
		touche()
		await attend(2.2)
		await garde(g + "_7_podium")
		touche()
		await attend(0.8)
		await garde(g + "_8_classement")
		main.close_screen()


func _direct() -> Direct:
	return main._ui.find_children("*", "Control", false, false).filter(func(c: Node) -> bool: return c is Direct)[0]


## Coût du bandeau en course : durée d'une image avec et sans.
func _v_cadence() -> void:
	_play()
	var e := epreuve("course")
	main.courses.lancer(e)
	await attend(0.1)
	touche()
	await attend(4.5)
	var d := _direct()
	for avec: bool in [true, false, true, false]:
		d.set_process(avec)
		d.visible = avec
		var t0 := Time.get_ticks_usec()
		for i in 240:
			pilote(20.0)
			await get_tree().process_frame
		print("bandeau %s : %.2f ms par image" % ["oui" if avec else "non", (Time.get_ticks_usec() - t0) / 240000.0])
	var t1 := Time.get_ticks_usec()
	for i in 1000:
		d._textes()
	print("textes : %.1f µs" % ((Time.get_ticks_usec() - t1) / 1000.0))
	d.set_process(true)
	main.courses.arreter()
