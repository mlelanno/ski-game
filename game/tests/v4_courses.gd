extends "res://tests/ui_check.gd"
## Épreuves et stades de la V4 :
## godot --path game res://tests/v4_courses.tscn -- <station> [dossier de captures] [genre] [vues]
## Sans dossier : contrôle des départs, arrivées et règles. Avec : images du stade.


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.settings = Save.DEFAULTS.duplicate(true)
	Save.settings.presentation_tele = false
	Save.progress = {"derniere": a[0]}
	GameInput.install()
	seed(3)
	get_window().size = Vector2i(1600, 900)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	await wait(0.1)
	while not main.loaded():
		await get_tree().process_frame
	main.world.sky.auto_weather = false
	if a.size() > 1:
		await _images(a[0], a[1], a[2] if a.size() > 2 else "")
	else:
		await _controle()
	print("COURSES V4 %s : %d échec(s)" % [a[0], bad])
	get_tree().quit(1 if bad else 0)


func _garde(nom: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(nom + ".png")
	print("%s : %d appels, %d primitives" % [nom.get_file(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])


func _vue(o: Vector3, vers: Vector3) -> void:
	main.cam.look_at_from_position(o, vers)
	main.world.update_view(main.cam)
	for i in 25:
		main.world.advance(1.0 / 30.0, o)
		main.world.update_view(main.cam)
		await get_tree().process_frame


func _images(id: String, dossier: String, genre: String) -> void:
	main.start()
	await wait(3.0)
	main.world.sky.hour = 10.5
	main.world.sky.set_weather(0, true)
	var e := {}
	for j in 8:
		main.courses.composer(main.courses.jour() + j)
		for q in main.courses.liste():
			if e.is_empty() or q.genre == genre and e.genre != genre:
				e = q
		if e.genre == genre:
			break
	main.courses._jour = main.courses.jour()
	print(e.titre, " ", e.id)
	var cap: Vector2 = e.cap
	var la: Vector2 = e.get("milieu", e.depart)
	main.place(main.world.station.ground(la.x - cap.x * 9.0, la.y - cap.y * 9.0), Vector3(cap.x, 0, cap.y))
	await wait(1.2)
	await _garde("%s/%s_0_inscription" % [dossier, id])
	main.courses.lancer(e)
	await wait(1.4)
	await _garde("%s/%s_a_joueur" % [dossier, id])
	main.set_process(false)
	main.set_physics_process(false)
	main.hud.visible = false
	var s: Stade = main.courses.stade
	var b := Stade.Bout.new(s, la, cap.normalized())
	await _vue(b.lieu(5.5, 7.0) + Vector3(0, 2.4, 0), b.lieu(0, -1.5) + Vector3(0, 0.9, 0))
	await _garde("%s/%s_f_coureurs" % [dossier, id])
	s.acclamer(0.8)
	await _vue(b.lieu(-3.0, -11.0) + Vector3(0, 5.5, 0), b.lieu(0, 14))
	await _garde("%s/%s_b_depart" % [dossier, id])
	var c := Stade.Bout.new(s, Vector2(e.arrivee.x, e.arrivee.z), main.courses.sortie(e))
	s.acclamer(0.8)
	await _vue(c.lieu(-2.0, -26.0) + Vector3(0, 5.0, 0), c.lieu(0, 6) + Vector3(0, 2, 0))
	await _garde("%s/%s_c_arrivee" % [dossier, id])
	await _vue(c.lieu(16.0, 48.0) + Vector3(0, 11.0, 0), c.lieu(0, 4) + Vector3(0, 1, 0))
	await _garde("%s/%s_d_aire" % [dossier, id])
	await _vue(c.lieu(s.demi_arrivee - 2.5, 5.0) + Vector3(0, 1.9, 0), c.lieu(s.demi_arrivee + 4.0, 13) + Vector3(0, 1.6, 0))
	await _garde("%s/%s_e_public" % [dossier, id])
	main.set_process(true)
	main.set_physics_process(true)
	main.hud.visible = true
	var t := 0.0
	while t < 12.0:
		var g: Dictionary = e.portes[mini(main.courses.porte, e.portes.size() - 1)]
		var ecart := wrapf(main.skier.yaw - atan2(-(g.p.x - main.skier.pos.x), -(g.p.z - main.skier.pos.z)), -PI, PI)
		main.controls.steer = clampf(ecart * 1.4, -1.0, 1.0)
		main.controls.tuck = 0.4 if absf(ecart) < 0.3 else 0.0
		await get_tree().process_frame
		t += get_process_delta_time()
	await _garde("%s/%s_g_course" % [dossier, id])


## Sur six jours : au plus cinq épreuves variées, départs et arrivées jugés sur le terrain ; puis les règles d'une course.
func _controle() -> void:
	main.start()
	var co := main.courses
	var debut := Time.get_ticks_msec()
	co.monde()
	print("      programme en %d ms" % (Time.get_ticks_msec() - debut))
	var vues := {}
	var moins := 99
	var ecrans: Array[String] = []
	for j in 6:
		debut = Time.get_ticks_msec()
		co.composer(j)
		if Time.get_ticks_msec() - debut > 400:
			print("      jour %d en %d ms" % [j, Time.get_ticks_msec() - debut])
		var l := co.liste()
		moins = mini(moins, l.size())
		var genres := {}
		for e in l:
			genres[e.genre] = true
			vues[e.id] = e
		check(l.size() <= 5 and genres.size() >= mini(l.size(), 4) and _espace(l) >= 16.0, "jour %d : %s" % [j, ", ".join(l.map(func(e: Dictionary) -> String: return e.id))])
		ecrans.append(str(l.map(func(e: Dictionary) -> String: return e.id)))
	check(moins >= 3, "%d épreuves au moins par jour" % moins)
	check(ecrans[0] != ecrans[1] and ecrans[1] != ecrans[2], "le programme change chaque jour")
	for id: String in vues:
		_terrain(vues[id])
	co.composer(0)
	await _regles()


func _espace(l: Array) -> float:
	var d := INF
	for a in l.size():
		for b in a:
			d = minf(d, l[a].depart.distance_to(l[b].depart))
	return d


## Rien dans la zone de départ, de la pente devant, une arrivée dégagée et d'aplomb.
func _terrain(e: Dictionary) -> void:
	if e.genre in ["sauts", "slalom"]:
		return
	var w := main.world
	var st := w.station
	var o: Vector2 = e.depart
	var c: Vector2 = e.cap
	var y := st.height_at(o.x, o.y)
	var libre := Stade.degage(w, o, 1.6, 5.0) and Stade.degage(w, o + c * 10.0, 1.6, 4.0) and Stade.degage(w, o + c * 20.0, 1.6, 4.0)
	var q := o + c * 25.0
	var baisse := y - st.height_at(q.x, q.y)
	var bas := Vector2(e.arrivee.x, e.arrivee.z)
	var f := Courses.sortie(e)
	var r := f.orthogonal() * 8.0
	var travers := absf(st.height_at(bas.x + r.x, bas.y + r.y) - st.height_at(bas.x - r.x, bas.y - r.y)) / 16.0
	var ok: bool = libre and (baisse > 2.0 or e.genre == "motoneige")
	if e.genre != "vol":
		ok = ok and Stade.degage(w, bas, 2.0, 5.0) and Stade.degage(w, bas + f * 15.0, 1.6, 3.0) and travers < 0.30
	var relief := ""
	if e.genre == "freeride":
		relief = ", pente %d°, relief %.1f m" % [roundi(rad_to_deg(atan(float(e.chute) / float(e.long)))), co_relief(e)]
	check(ok, "%s : départ %s, %.1f m plus bas à 25 m, arrivée à %d %% de dévers, %d m, %d m de dénivelé%s" % [e.id, "libre" if libre else "GÊNÉ", baisse, roundi(travers * 100.0), int(e.long), int(e.chute), relief])


func co_relief(e: Dictionary) -> float:
	var s := 0.0
	for i in e.ligne.size() - 1:
		s += main.courses.sites._relief(e.ligne[i], (e.ligne[i + 1] - e.ligne[i]).normalized())
	return s / (e.ligne.size() - 1)


func _pas(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _regles() -> void:
	var co := main.courses
	var e: Dictionary = co.liste().filter(func(x: Dictionary) -> bool: return x.genre in ["course", "geant", "descente", "slalom", "parallele"])[0]
	Save.settings.difficulte_courses = 0
	co.liste()
	var facile: float = e.adversaires[0].v
	Save.settings.difficulte_courses = 2
	co.liste()
	check(facile > float(e.adversaires[0].v) * 1.05, "%s : à battre %.1f s en facile, %.1f s en difficile" % [e.id, facile, e.adversaires[0].v])
	co.lancer(e)
	check(co.stade != null and co.phase == Courses.Phase.PRET, "le stade est monté au départ")
	check(Vector2(main.skier.pos.x, main.skier.pos.z).distance_to(e.depart) < 0.3, "le joueur part de la ligne")
	check(co.interdit("machine") and co.interdit("voile") and co.interdit("remontee"), "motoneige, parapente et remontées refusés")
	var t := 0.0
	var o := main.skier.pos
	while t < 12.0 and co.phase != Courses.Phase.LIBRE:
		main.controls.tuck = 1.0
		await get_tree().process_frame
		t += get_process_delta_time()
	check(co.phase == Courses.Phase.COURSE and main.skier.pos.distance_to(o) > 25.0, "%d m parcourus en ligne droite, %d fantôme(s), %d figurants" % [int(main.skier.pos.distance_to(o)), co.fantome._corps.size(), co._figurants.size()])
	var ancien := co.stade
	co.demander()
	check(co.question > 0.0 and co.phase == Courses.Phase.COURSE, "une touche pose la question")
	co.demander()
	check(co.phase == Courses.Phase.PRET and co.stade == ancien and main.skier.pos.distance_to(o) < 0.5, "deux fois : recommence sur place, même stade")
	co.demander()
	check(co.repondre() and co.phase == Courses.Phase.LIBRE and co.epreuve.is_empty() and co.stade == null, "la touche d'action quitte")
	await wait(1.4)
	check(not is_instance_valid(ancien), "le stade a disparu")
	co.lancer(e)
	co.compte = 0.01
	await _pas(3)
	for i in 80:
		co.fantome.suivre(i * 0.2, 0.2)
	co.temps = 1.0
	co.porte = e.portes.size()
	co._finir()
	check(co.meilleur(e).get("medaille", 0) > 0 and co.stade != null, "arrivée : record gardé, le stade reste")
	Save.settings.difficulte_courses = 1
	check(co.meilleur(e).is_empty(), "le record du difficile n'est pas celui du normal")
	check(not Fantome.lire("%s/%s#difficile" % [main.world.station.id, e.id]).is_empty(), "fantôme du record gardé")
	co.arreter()
