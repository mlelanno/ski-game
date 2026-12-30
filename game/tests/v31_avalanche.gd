extends "res://tests/ui_check.gd"
## Risque, coulée, sac airbag, secours, recherche au DVA :
## godot --path game res://tests/v31_avalanche.tscn -- <station> [dossier des captures]

var _ou := ""
var act: Activities
var sec: Secours
var av: Avalanche
var s: Skier
var cam: Camera3D
var _sommets := 0
var _essais := [0, 0, 0]          ## points raides, libres, au-dessus d'une descente sans piste


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.settings = Save.DEFAULTS.duplicate(true)
	var id: String = a[0] if a.size() > 0 else "tignes_val_disere"
	_ou = a[1] if a.size() > 1 else ""
	Save.progress = {"derniere": id}
	GameInput.install()
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	main.start()
	await wait(1.5)
	act = main.world.activities
	sec = act.secours
	av = sec.avalanche
	s = main.skier
	main.set_process(false)
	main.set_physics_process(false)
	cam = get_viewport().get_camera_3d()
	av.hasard.seed = 5
	av.annonce.connect(func(a: String, b: String, _c: Color) -> void: print("    « %s » %s" % [a, b]))
	_risque()
	await _panneau()
	var pente := _pente()
	if pente == Vector2.INF:
		print("  pas de pente sûre : raide %d, libre %d, loin des pistes %d" % _essais)
	else:
		_reglage(pente)
		await _coulee(pente)
		await _emporte(pente, 0.0, "enseveli")
		await _emporte(pente, 0.99, "surface")
		await _echappe(pente)
	await _exercice()
	print("V31 AVALANCHE %s : %s" % [id, "OK" if bad == 0 else "%d fautes" % bad])
	get_tree().quit(mini(bad, 1))


## Une image de jeu sans la boucle principale : le ski n'est pas simulé, seulement les secours.
func _pas(dt := 1.0 / 60.0) -> void:
	sec.update(dt, s, false)


func _photo(nom: String, de: Vector3, vers: Vector3) -> void:
	if _ou == "":
		return
	main._fade.visible = false
	main.model.visible = true
	de.y = maxf(de.y, main.world.station.height_at(de.x, de.z) + 1.6)
	for i in 6:
		cam.look_at_from_position(de, vers)
		main.world.advance(0.02, vers)
		main.world.update_view(cam)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_ou.path_join(nom + ".png"))


func _risque() -> void:
	var j := av.du_jour()
	print("  risque du jour %d (%s), versants %s" % [j.degre, Avalanche.NOMS[j.degre], ", ".join(j.versants)])
	check(j.degre >= 1 and j.degre <= 5, "un degré de 1 à 5")
	var neige: float = av.snow.loose
	var vent: Vector2 = av.snow.drift
	av.snow.loose = 0.05
	av.snow.drift = Vector2.ZERO
	var calme: int = av.du_jour().degre
	av.snow.loose = 1.0
	av.snow.drift = Vector2(0.15, 0.0)
	var charge := av.indice(Vector3(0.616, 0.788, 0), 2500.0)
	var creux := av.indice(Vector3(-0.616, 0.788, 0), 2500.0)
	check(int(av.du_jour().degre) > calme, "plus de neige fraîche : degré plus haut (%d puis %d)" % [calme, av.du_jour().degre])
	check(charge >= creux, "le versant sous le vent est au moins aussi exposé")
	av.snow.loose = neige
	av.snow.drift = vent


func _panneau() -> void:
	var b: Node3D = sec._borne
	check(sec._chiffre.text != "" and sec._nom.text in Avalanche.NOMS, "panneau du risque renseigné")
	check(Vector2(b.position.x, b.position.z).distance_to(Vector2(act.station.doc.spawn[0], act.station.doc.spawn[1])) < 110.0, "panneau près du départ")
	await _photo("1_panneau", b.position + b.basis * Vector3(0.6, 1.9, -4.6), b.position + Vector3(0, 2.3, 0))
	check(sec.parc != Vector2.INF, "un parc DVA")
	if sec.parc == Vector2.INF:
		return
	print("  parc DVA à %d m du départ" % roundi(sec.parc.distance_to(Vector2(act.station.doc.spawn[0], act.station.doc.spawn[1]))))


func _pente() -> Vector2:
	var d := act.station
	var ici: Vector3 = main.world.spawn()
	for r in range(100, 6000, 25):
		for i in 24:
			var q := Vector2(ici.x, ici.z) + Vector2.from_angle(TAU * i / 24.0) * r
			if not d.inside(q.x, q.y, 40.0):
				continue
			var p := av.pente(d.normal_at(q.x, q.y, 12.0))
			if p < 32.0 or p > 39.0 or d.normal_at(q.x, q.y, 25.0).y < 0.78:
				continue
			_essais[0] += 1
			if not av.libre(q):
				continue
			_essais[1] += 1
			if not av.descente_sure(q):
				continue
			_essais[2] += 1
			if av.declenche(q, 3):
				av._nettoie()
				return q
	return Vector2.INF


func _pose(q: Vector2) -> void:
	var n := act.station.normal_at(q.x, q.y, 10.0)
	main.place(Vector3(q.x, 0, q.y), Vector3(n.x, 0, n.z))
	s.fall_timer = 0.0
	s.vel = Vector3.ZERO


## Non dans les réglages : rien ne part, même en forçant le hasard.
func _reglage(q: Vector2) -> void:
	_pose(q)
	Save.settings.avalanches = false
	for i in 400:
		av._avant = s.pos + Vector3(15, 0, 0)
		av._surveille(s)
	check(not av.active, "réglage sur non : aucun départ")
	Save.settings.avalanches = true


func _coulee(q: Vector2) -> void:
	_pose(q + Vector2(400, 0))
	sec.chance_victime = 0.0
	var au_repos := Time.get_ticks_usec()
	var bloque := 0
	for i in 600:
		var ici := Time.get_ticks_usec()
		_pas()
		bloque = maxi(bloque, Time.get_ticks_usec() - ici)
	au_repos = Time.get_ticks_usec() - au_repos
	print("  repos, pire image %.2f ms" % (bloque / 1000.0))
	var nb := av.get_child_count()
	var part := false
	var pire := 0
	var depart := 0
	for i in 8:                      # la plaque est tirée au sort : elle peut buter sur un rocher
		if not part:
			depart = Time.get_ticks_usec()
			part = av.declenche(q, 3)
			depart = Time.get_ticks_usec() - depart
	av.tranche = 0
	check(part, "la plaque part")
	var n := act.station.normal_at(q.x, q.y, 20.0)
	var bas := Vector3(n.x, 0, n.z).normalized()
	var cote := Vector3(-bas.z, 0, bas.x)
	var o := av._sol(q)
	var debut := av._p.duplicate()
	var total := 0
	var pire_t := 0.0
	var images := 0
	var hors_sol := 0.0
	var fait := {}
	var vite := 0.0
	while av.active and images < 6000:
		var t := Time.get_ticks_usec()
		_pas()
		t = Time.get_ticks_usec() - t
		if av._prepare or not av._pret:
			await get_tree().process_frame
		if t > pire:
			pire = t
			pire_t = av._t
		total += t
		images += 1
		for i in av._p.size():
			vite = maxf(vite, av._v[i].length())
			hors_sol = maxf(hors_sol, absf(av._y[i] - act.station.height_at(av._p[i].x, av._p[i].y)))
		if av._pret and _sommets == 0:
			_sommets = (av._plaques.mesh as ArrayMesh).surface_get_array_len(0)
		for v: Array in [[0.7, "2_cassure"], [1.8, "3_plaques"], [4.0, "4_coulee"], [7.0, "5_nuage"]]:
			if av._t > float(v[0]) and not fait.has(v[1]) and _ou != "":
				fait[v[1]] = true
				var c := Vector2.ZERO
				for p in av._p:
					c += p / av._p.size()
				var m := av._sol(c)
				if v[1] == "2_cassure":
					await _photo(v[1], o + bas * 16.0 + cote * 14.0 + Vector3(0, 3, 0), o - bas * 10.0)
				else:
					await _photo(v[1], m + bas * 34.0 + cote * 26.0 + Vector3(0, 6, 0), m - bas * 6.0)
	print("  repos %.4f ms, coulée %.2f ms en moyenne, %.2f au pire, %d paquets, %.0f km/h, %.0f s" % [au_repos / 600000.0, total / 1000.0 / images, pire / 1000.0, av._p.size(), vite * 3.6, images / 60.0])
	print("  départ %.2f ms, pire image à %.1f s, pire tranche de préparation %.2f ms, %d sommets" % [depart / 1000.0, pire_t, av.tranche / 1000.0, _sommets])
	check(not av.active, "la coulée s'arrête")
	check(hors_sol < 0.01, "elle suit le relief")
	var long := 0.0
	var sur_piste := 0
	for i in av._p.size():
		long = maxf(long, av._p[i].distance_to(debut[i]))
		sur_piste += int(act.station.piste_distance(av._p[i].x, av._p[i].y) > -1.0)
	print("  parcours %.0f m" % long)
	check(long > 15.0, "elle descend")
	check(sur_piste == 0, "aucun paquet sur une piste")
	var ou := av._p[0]
	var gros := 0.0
	for p in av._p:
		if av.epaisseur(p.x, p.y) > gros:
			gros = av.epaisseur(p.x, p.y)
			ou = p
	check(gros > 0.4 and gros < 3.0, "un dépôt épais (%.1f m)" % gros)
	check(is_equal_approx(av.snow.relief_at(ou.x, ou.y) - gros, _sans(ou)), "on marche sur le dépôt")
	await get_tree().process_frame
	var apres := Time.get_ticks_usec()
	for i in 600:
		_pas()
	print("  après %.4f ms" % ((Time.get_ticks_usec() - apres) / 600000.0))
	check(av.get_child_count() <= nb + 4, "plaques et nuage libérés")
	var m := av._sol(ou)
	await _photo("6_depot", m + bas * 20.0 + cote * 14.0 + Vector3(0, 4, 0), m - bas * 8.0)
	await _photo("7_ensemble", o + bas * 60.0 + cote * 70.0 + Vector3(0, 25, 0), (o + m) * 0.5)


func _sans(q: Vector2) -> float:
	var h := av.snow.depot
	av.snow.depot = Callable()
	var r: float = av.snow.relief_at(q.x, q.y)
	av.snow.depot = h
	return r


## Le vrai jeu tourne : le skieur reste dans la plaque.
func _emporte(q: Vector2, tirage: float, nom: String) -> void:
	_pose(q)
	av.tirage = tirage
	main.set_process(true)
	main.set_physics_process(true)
	Save.settings.wear["sac"] = "mammut_pro_35"
	var vu := [false]
	av.enseveli.connect(func() -> void: vu[0] = true, CONNECT_ONE_SHOT)
	while not av.declenche(q, 3):
		pass
	var pris := false
	var loin := 0.0
	var t := 0.0
	var gonfle := false
	var photo := false
	var debout := false
	while (av.active or sec._cache >= 0.0) and t < 90.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if nom == "surface" and not gonfle and av.sac_pret(s) and t > 1.2:
			av.gonfle(s)
			gonfle = av.sac
		pris = pris or av.emporte
		# Sans joueur aux commandes il repart dans la pente et peut retomber : on retient le moment où il s'est relevé.
		debout = debout or (pris and not av.emporte and sec._cache < 0.0 and s.fall_timer <= 0.0 and s.death_time < 0.0)
		loin = maxf(loin, Vector2(s.pos.x, s.pos.z).distance_to(q))
		if pris and not photo and loin > 60.0 and _ou != "":
			photo = true
			main._fade.visible = false
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_ou.path_join("8_%s.png" % nom))
		if sec._cache > 1.5 and sec._cache < 1.6 and _ou != "":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_ou.path_join("8_voile.png"))
	await wait(2.0)
	print("  %s : emporté %s sur %.0f m, sac %s" % [nom, pris, loin, gonfle])
	check(pris, "skieur emporté (%s)" % nom)
	check(debout or (s.death_time < 0.0 and s.fall_timer <= 0.0), "il se relève (%s)" % nom)
	if nom == "enseveli" and loin > 25.0:
		check(vu[0], "enseveli puis dégagé")
	if nom == "surface":
		check(gonfle and not vu[0], "sac gonflé, resté en surface")
	main.set_process(false)
	main.set_physics_process(false)


## À vitesse de ski et de côté, on sort de la coulée.
func _echappe(q: Vector2) -> void:
	_pose(q)
	while not av.declenche(q, 3):
		pass
	var n := act.station.normal_at(q.x, q.y, 10.0)
	var cote := Vector2(-n.z, n.x).normalized()
	var pris := false
	while av.active:
		s.vel = Vector3(cote.x, 0, cote.y) * 13.0
		s.pos.x += s.vel.x / 60.0
		s.pos.z += s.vel.z / 60.0
		s.pos.y = act.station.height_at(s.pos.x, s.pos.z)
		_pas()
		pris = pris or av.emporte
		if av._prepare or not av._pret:
			await get_tree().process_frame
	check(not pris, "on s'échappe par le côté")
	s.vel = Vector3.ZERO


## La recherche entière, avec les vraies touches.
func _exercice() -> void:
	if sec.parc == Vector2.INF:
		return
	var b: Node3D = sec._depart
	_pose(Vector2(b.position.x, b.position.z) + Vector2(b.basis.z.x, b.basis.z.z) * -2.5)
	av._nettoie()
	sec._tick = 0.0
	_pas()
	await _photo("9_parc", b.position + b.basis * Vector3(3.0, 2.6, -8.0), b.position + b.basis * Vector3(0, 0.6, 6.0))
	Input.action_press("interact")
	_pas()
	Input.action_release("interact")
	if sec.etape != Secours.Etape.SIGNAL:
		print("  étape %d, coulée %s, à %.1f m, %.1f m/s, voile %.1f" % [sec.etape, av.active, sec._depart.position.distance_to(s.pos), s.speed(), sec._cache])
	check(sec.etape == Secours.Etape.SIGNAL, "l'exercice commence au panneau")
	check(sec.occupe(), "les annonces d'épreuves attendent")
	# On suit la flèche, comme avec un vrai appareil.
	var pas := 0
	while pas < 4000:
		var ici := Vector2(s.pos.x, s.pos.z)
		var lu := sec.signal_dva(ici, 0.8)
		if ici.distance_to(sec.victime) < 0.6:
			break
		var d: Vector2 = lu[1] if float(lu[0]) > 3.0 else (sec.victime - ici).normalized()
		s.yaw = atan2(-d.x, -d.y) if s.forward().dot(Vector3(d.x, 0, d.y)) < 0.98 else s.yaw
		s.pos.x += d.x * 1.3 / 60.0
		s.pos.z += d.y * 1.3 / 60.0
		s.pos.y = act.station.height_at(s.pos.x, s.pos.z)
		s.view_pos = s.pos
		_pas()
		pas += 1
		if pas == 240:
			var f := s.forward()
			await _photo("10_dva", s.pos - f * 5.0 + Vector3(0, 2.6, 0), s.pos + f * 6.0)
	check(pas < 4000, "la flèche mène à la victime (%d s)" % (pas / 60))
	_pas(0.8)
	Input.action_press("interact")
	_pas()
	check(sec.etape == Secours.Etape.PELLE, "la sonde touche")
	var avant := av.epaisseur(sec.victime.x, sec.victime.y)
	for i in 430:
		_pas()
		if i % 4 == 0:
			await get_tree().process_frame      # le trou s'ouvre sur quelques images
		if i == 240:
			await _photo("11_pelle", s.pos + Vector3(4.5, 3.2, 3.0), av._sol(sec.victime))
	Input.action_release("interact")
	for i in 60:
		await get_tree().process_frame
	var reste := av.epaisseur(sec.victime.x, sec.victime.y)
	check(reste < avant * 0.3, "le trou est ouvert (%.2f m puis %.2f)" % [avant, reste])
	check(sec.etape == Secours.Etape.FIN, "mannequin dégagé en %.1f min" % sec.minutes)
	check(int(Save.items("partout", "compteurs").get("dva", 0)) == 1, "objectif compté")
	s.pos += Vector3(6, 0, 0)
	main.model.visible = false
	await _photo("12_mannequin", av._sol(sec.victime) + Vector3(3.2, 3.0, 2.4), av._sol(sec.victime))
	# Une vraie victime, dans le même dépôt.
	sec._range()
	sec.chance_victime = 1.0
	sec._apres(av.depot, false)
	check(sec.etape == Secours.Etape.SIGNAL and not sec.exercice, "un skieur enseveli lance la recherche")
	for i in 9:
		sec.pelle(1.0)
	for i in 240:
		_pas()
		if i % 4 == 0:
			await get_tree().process_frame
	await _photo("13_sauve", av._sol(sec.victime) + Vector3(3.4, 2.4, 2.8), av._sol(sec.victime) + Vector3(0, 0.8, 0))
	check(sec._debout < 0.0 and is_instance_valid(sec._corps), "le skieur se relève")
