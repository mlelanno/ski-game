extends "res://tests/glide_tests.gd"
## Motoneige et parapente, joués avec des touches tout ou rien (jamais de valeur analogique).
## godot --headless --path game res://tests/v3_engins.tscn [-- station|aucune]


func _ready() -> void:
	Save.persistent = false
	_accelere()
	_grimpe()
	_devers()
	_guidon()
	_recul()
	_vol_simple()
	_pose()
	_touches()
	var a := OS.get_cmdline_user_args()
	var id := a[0] if not a.is_empty() else "tignes_val_disere"
	if id != "aucune":
		await _jeu(id)
	print("%d vérifications réussies, %d échecs" % [passed, failed])
	for n in _keep:
		n.free()
	await get_tree().process_frame
	get_tree().quit(1 if failed else 0)


func _touche(avance := false, frein := false, cote := 0.0) -> Skier.Controls:
	var c := Skier.Controls.new()
	c.tuck = 1.0 if avance else 0.0
	c.brake = 1.0 if frein else 0.0
	c.steer = cote
	return c


func _dure(s: Skier, secondes: float, c: Skier.Controls) -> void:
	for i in int(secondes * 120.0):
		s.step(1.0 / 120.0, c)


## Pente de `deg`, machine tournée de `cap` par rapport à la descente.
func _moto(deg: float, neige: String, kmh := 0.0, cap := 0.0) -> Skier:
	var s := _on(deg, neige)
	s.yaw += cap
	var m := Motoneige.new()
	_keep.append(m)
	m.position = s.pos
	m.rotation.y = s.yaw
	m.prendre(s)
	s.engin = m
	var f := s.forward()
	s.vel = (f - s.normal * f.dot(s.normal)).normalized() * kmh / 3.6
	m.bande = kmh / 3.6
	return s


func _accelere() -> void:
	for neige: String in ["damée", "plume"]:
		var s := _moto(0.0, neige)
		_dure(s, 0.5, _touche(true))
		var v0 := s.speed()
		_dure(s, 1.0, _touche(true))
		var g := (s.speed() - v0) / 9.81
		_dure(s, 40.0, _touche(true))
		var pointe := s.speed() * 3.6
		var d := s.distance
		var t := 0.0
		while s.speed() > 1.0 and t < 12.0:
			_dure(s, 0.1, _touche(false, true))
			t += 0.1
		var moyen := pointe / 3.6 / maxf(t, 0.1) / 9.81
		print("  plat, %s : %.2f g au départ, pointe %.0f km/h, arrêt en %.1f s et %.0f m (%.2f g)" % [neige, g, pointe, t, s.distance - d, moyen])
		check(g > 0.55 and g < 0.90, "%s : accélération de départ (%.2f g)" % [neige, g])
		check(pointe > (125.0 if neige == "damée" else 80.0) and pointe < 165.0, "%s : pointe crédible (%.0f km/h)" % [neige, pointe])
		check(moyen > 0.55 and moyen < 1.1, "%s : freinage (%.2f g)" % [neige, moyen])


func _grimpe() -> void:
	for cas: Array in [["damée", 25.0], ["plume", 25.0], ["plume", 32.0], ["plume", 40.0]]:
		var s := _moto(cas[1], cas[0], 50.0, PI)
		var y0 := s.pos.y
		_dure(s, 8.0, _touche(true))
		print("  montée %.0f°, %s, lancée à 50 : %.0f km/h après 8 s, +%.0f m, trou %.2f m" % [cas[1], cas[0], s.speed() * 3.6, s.pos.y - y0, s.engin.trou])
		if cas[1] < 30.0:
			check(s.speed() * 3.6 > 30.0 and s.pos.y > y0 + 25.0, "%s, %.0f° : elle monte" % cas.slice(0, 2))
	var s := _moto(36.0, "plume", 0.0, PI)       # à l'arrêt dans le raide : elle creuse
	_dure(s, 3.5, _touche(true))
	var trou: float = s.engin.trou
	check(trou > 0.15 and s.speed() < 5.0, "arrêtée dans 36° de poudreuse, elle s'enlise (%.2f m, %.0f km/h)" % [trou, s.speed() * 3.6])
	_dure(s, 5.0, _touche(false, true))
	check(s.engin.trou < trou * 0.5, "la marche arrière la sort du trou (%.2f m)" % s.engin.trou)


func _devers() -> void:
	for deg: float in [20.0, 32.0, 46.0]:
		var bilan := {}
		for cote: float in [1.0, -1.0]:     # contre-poids vers l'amont, puis vers l'aval
			var s := _moto(deg, "damée", 20.0, PI * 0.5)
			var amont := s.forward().cross(Vector3.UP).dot(Vector3(s.normal.x, 0, s.normal.z)) < 0.0
			var tombe := [0]
			s.crashed.connect(func(_r: String) -> void: tombe[0] += 1)
			_dure(s, 1.5, _touche(true, false, (1.0 if amont else -1.0) * cote))
			bilan[cote] = tombe[0]
		print("  dévers %.0f° : poids amont %s, poids aval %s" % [deg, "renversée" if bilan[1.0] else "tient", "renversée" if bilan[-1.0] else "tient"])
		if deg < 25.0:
			check(bilan[1.0] == 0 and bilan[-1.0] == 0, "dévers de %.0f° : elle tient" % deg)


## Appui bref = petite correction ; touche gardée = vrai virage, sans à-coup.
func _guidon() -> void:
	for neige: String in ["damée", "plume"]:
		var taux := []
		for tenu: float in [0.08, 1.5]:
			var s := _moto(0.0, neige, 50.0)
			var cap := s.yaw
			_dure(s, tenu, _touche(true, false, 1.0))
			_dure(s, 0.6, _touche(true))
			taux.append(rad_to_deg(absf(wrapf(s.yaw - cap, -PI, PI))))
		print("  barre à 50 km/h, %s : appui de 0,08 s = %.1f°, 1,5 s = %.0f°" % [neige, taux[0], taux[1]])
		check(taux[0] > 0.1 and taux[0] < 6.0, "%s : un appui bref corrige peu (%.1f°)" % [neige, taux[0]])
		check(taux[1] > 22.0, "%s : la touche gardée tourne (%.0f°)" % [neige, taux[1]])


# ---------------------------------------------------------------- voile

## Marche arrière : immédiate à l'arrêt, seule après un freinage, braquage d'une voiture.
func _recul() -> void:
	for neige: String in ["damée", "plume"]:
		var s := _moto(0.0, neige)
		_dure(s, 0.5, _touche())
		var o := s.pos
		var avant := s.forward()
		_dure(s, 0.25, _touche(false, true))
		var tot := -s.vel.dot(avant)
		_dure(s, 1.75, _touche(false, true))
		print("  marche arrière, %s : %.1f m/s après 0,25 s, %.1f m en 2 s, %s" % [neige, tot, (o - s.pos).dot(avant), s.engin.nom])
		check(tot > 0.4 and (o - s.pos).dot(avant) > 4.0 and s.engin.recule, "elle recule tout de suite (%s)" % neige)
		var cap := s.yaw
		_dure(s, 1.5, _touche(false, true, 1.0))
		check(wrapf(s.yaw - cap, -PI, PI) > 0.3, "à droite en reculant : l'arrière part à droite (%.0f°)" % rad_to_deg(wrapf(s.yaw - cap, -PI, PI)))
		_dure(s, 0.8, _touche(true))
		check(s.vel.dot(s.forward()) > 1.0 and not s.engin.recule, "les gaz la font repartir devant")
	var s := _moto(0.0, "damée", 40.0)
	_dure(s, 3.5, _touche(false, true))
	check(s.vel.dot(s.forward()) < -1.0, "frein gardé : elle s'arrête puis recule")
	s = _moto(15.0, "damée")
	_dure(s, 2.0, _touche(false, true))
	print("  recul en montée de 15° : %.1f m/s" % -s.vel.dot(s.forward()))
	check(s.vel.dot(s.forward()) < -1.0, "elle recule aussi vers l'amont")
	if not s.engin.is_inside_tree():
		add_child(s.engin)
	s.engin.sons(s)
	check(s.engin._bip.playing, "elle bipe en reculant")


func _vol(haut: float, frein_garde := 0.0) -> Skier:
	var s := _on(0.0, "damée", 10.4)
	s.station.doc = {"exaggeration": 1.0, "base_alt": 0.0}
	var v := Parapente.new()
	_keep.append(v)
	v.deployer()
	v.gonfle = 1.0
	s.engin = v
	s.pos.y += haut
	s.airborne = true
	v.frein = frein_garde
	return s


## Planer, piquer, freiner : chaque touche fait ce qu'elle annonce, et la hauteur se paie toujours.
func _vol_simple() -> void:
	var s := _vol(600.0)
	_dure(s, 15.0, _touche())
	var plane := Vector2(s.speed() * 3.6, s.vel.y)
	print("  voile, mains hautes : %.0f km/h, %.2f m/s, finesse %.1f" % [plane.x, plane.y, s.engin.finesse])
	check(plane.x > 38.0 and plane.x < 48.0 and s.engin.finesse > 7.0 and s.engin.finesse < 11.0, "elle plane droit, seule")
	_dure(s, 8.0, _touche(true))
	print("  avancer tenu : %.0f km/h, %.1f m/s" % [s.speed() * 3.6, s.vel.y])
	check(s.speed() * 3.6 > plane.x + 20.0 and s.vel.y < -4.0, "avancer : elle pique et prend de la vitesse")
	# Frein après le piqué : la ressource, puis le retour à une descente lente, jamais de décrochage.
	var y := s.pos.y
	var haut := y
	var pire := 0.0
	for i in 60:
		_dure(s, 0.5, _touche(false, true))
		haut = maxf(haut, s.pos.y)
		pire = minf(pire, s.vel.y)
	print("  frein gardé 30 s : %.0f m regagnés, puis %.2f m/s à %.0f km/h, pire chute %.1f m/s" % [haut - y, s.vel.y, s.speed() * 3.6, pire])
	check(haut - y > 8.0 and haut - y < 35.0, "freiner : elle monte, payé en vitesse")
	check(pire > -3.0 and s.vel.y < -0.7 and s.speed() > 5.0 and s.fall_timer <= 0.0, "frein gardé : pas de décrochage, elle redescend doucement")
	# Piquer et freiner en boucle ne fait jamais gagner de hauteur.
	s = _vol(600.0)
	_dure(s, 5.0, _touche())
	y = s.pos.y
	for i in 6:
		_dure(s, 3.0, _touche(true))
		_dure(s, 3.0, _touche(false, true))
	print("  six montagnes russes : %.0f m perdus en 36 s" % (y - s.pos.y))
	check(y - s.pos.y > 25.0, "on ne remonte pas à l'infini")
	s = _vol(400.0)
	_dure(s, 5.0, _touche())
	var cap := s.yaw
	_dure(s, 0.25, _touche(false, false, 1.0))
	var tot: float = s.engin.gite
	var tour := 0.0
	for i in 40:
		_dure(s, 0.1, _touche(false, false, 1.0))
		tour += absf(wrapf(s.yaw - cap, -PI, PI))
		cap = s.yaw
	print("  virage tenu 4 s : %.0f°, gîte %.0f°, %.1f m/s ; gîte %.0f° après 0,25 s" % [rad_to_deg(tour), rad_to_deg(s.engin.gite), s.vel.y, rad_to_deg(tot)])
	check(tour > 1.5 and absf(tot) > 0.15, "virage : la gîte vient tout de suite")


## Se poser sans rien faire, au frein, ou touche avancer enfoncée : toujours debout.
func _pose() -> void:
	for geste: String in ["mains hautes", "frein", "avancer"]:
		var s := _vol(12.0)
		var tombe := [0]
		s.crashed.connect(func(_r: String) -> void: tombe[0] += 1)
		var chute := 0.0
		var vite := 0.0
		for i in 120 * 25:
			if not s.airborne:
				break
			chute = -s.vel.y
			vite = s.speed()
			s.step(1.0 / 120.0, _touche(geste == "avancer", geste == "frein"))
		print("  posé %s : -%.2f m/s à %.0f km/h" % [geste, chute, vite * 3.6])
		check(not s.airborne and tombe[0] == 0 and chute < 2.5, "atterrissage doux (%s)" % geste)
	# Décollage : skis dans la pente, une seule touche.
	var s := _on(18.0, "damée", 4.5)
	s.station.doc = {"exaggeration": 1.0, "base_alt": 0.0}
	var v := Parapente.new()
	_keep.append(v)
	v.deployer()
	s.engin = v
	var t := 0.0
	while not v.a_vole and t < 25.0:
		_dure(s, 0.1, _touche(true))
		t += 0.1
	_dure(s, 6.0, _touche())
	var haut := s.pos.y - s.ground(s.pos.x, s.pos.z)
	print("  décollage en %.1f s et %.0f m, %.0f m au-dessus de la pente 6 s plus tard" % [t, s.distance, haut])
	check(v.a_vole and haut > 3.0, "elle décolle en skiant")


## Les commandes montent et descendent dans les délais annoncés.
func _touches() -> void:
	var t := 0.0
	var x := 0.0
	while x < 1.0:
		x = Engin.doux(x, 1.0, 0.32, 1.0 / 120.0)
		t += 1.0 / 120.0
	check(t > 0.25 and t < 0.4, "les gaz montent en %.2f s" % t)


# ---------------------------------------------------------------- dans une vraie station

func _jeu(id: String) -> void:
	Save.progress = {"derniere": id}
	seed(3)
	var main: Main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	main.set_process(false)
	main.start()
	main.close_screen()
	main.world.sky.auto_weather = false
	main.world.sky.hour = 12.0
	main.world.sky.set_weather(0, true)
	var s := main.skier
	var w := main.world
	var fine := [true]
	var dessous := [0.0]
	var pas := func(secondes: float, c: Skier.Controls) -> void:
		for i in int(secondes * 60.0):
			for t: Array in [["tuck", c.tuck > 0.0], ["brake", c.brake > 0.0], ["steer_left", c.steer < 0.0], ["steer_right", c.steer > 0.0]]:
				if t[1]:
					Input.action_press(t[0])
				else:
					Input.action_release(t[0])
			main._read_controls()
			main._glide_step(1.0 / 60.0)
			fine[0] = fine[0] and s.pos.is_finite() and s.vel.is_finite() and is_finite(s.yaw)
			if s.ground(s.pos.x, s.pos.z) - s.pos.y > dessous[0]:
				dessous.assign([s.ground(s.pos.x, s.pos.z) - s.pos.y, s.engin, s.airborne, s.fall_timer])
	s.vel = Vector3.ZERO
	pas.call(0.2, _touche(false, true))
	# Appeler, monter, descendre
	main.engins._appeler()
	check(main.engins._posee and main.engins.moto.position.distance_to(s.pos) < 10.0, "la motoneige arrive à côté")
	main.engins._monter()
	check(s.engin == main.engins.moto, "on monte dessus")
	pas.call(4.0, _touche(true))
	print("  %s : %.0f km/h après 4 s de gaz" % [id, s.speed() * 3.6])
	main.engins.bascule()
	check(s.engin != null or s.speed() < 1.5, "on n'en descend pas en marche")
	if s.engin:
		pas.call(5.0, _touche(false, true))
		s.vel = Vector3.ZERO
		main.engins._descendre()
	check(s.engin == null and absf(s.pos.y - s.ground(s.pos.x, s.pos.z)) < 0.3, "on en descend sur la neige")
	# Murs et arbres, de face, aux deux engins
	var chocs := {"mur": Vector3.INF, "arbre": Vector3.INF}
	for r in range(5, 1500, 15):
		for k in 24:
			var p := s.pos + Vector3(cos(k * TAU / 24), 0, sin(k * TAU / 24)) * r
			for t: Vector3 in w.station.trees_near(p.x, p.z):
				if chocs.arbre == Vector3.INF and w.station.normal_at(t.x, t.y, 6.0).y > 0.93 and w.solids.touch(w.station.ground(t.x, t.y), 4.0) == null:
					chocs.arbre = Vector3(t.x, 0, t.y)
	for x in w.solids.near(s.pos.x, s.pos.z, 400.0):
		if chocs.mur == Vector3.INF and x.half.x > 3.0 and x.half.y > 3.0 and x.top - x.bottom > 4.0:
			chocs.mur = Vector3(x.center.x, 0, x.center.y)
	for quoi: String in chocs:
		var q: Vector3 = chocs[quoi]
		if q == Vector3.INF:
			print("  pas de %s à portée" % quoi)
			continue
		for vole: bool in [false, true]:
			var n := w.station.normal_at(q.x, q.z, 6.0)
			var d := Vector3(n.x, 0, n.z).normalized() if n.y < 0.999 else Vector3.RIGHT
			main.place(Vector3(q.x, 0, q.z) - d * 30.0, d)
			s.revive()
			s.place(q.x - d.x * 30.0, q.z - d.z * 30.0, d)
			if vole:
				main.engins._deployer()
				if s.engin == null:
					continue
				s.engin.gonfle = 1.0
				s.pos.y += 3.0
				s.airborne = true
				s.vel = d * 10.0
			else:
				main.engins._garer(w.station.ground(s.pos.x, s.pos.z), s.yaw)
				main.engins._monter()
				s.vel = d * 12.0
			var pres := INF
			var dedans := 0
			for i in 60 * 5:
				pas.call(1.0 / 60.0, _touche(not vole))
				pres = minf(pres, Vector2(s.pos.x - q.x, s.pos.z - q.z).length())
				dedans += int(w.solids.blocks(s.pos + Vector3.UP * 0.9, -0.15) or w.station.trees_near(s.pos.x, s.pos.z).any(
						func(t: Vector3) -> bool: return s.pos.y < w.station.height_at(t.x, t.y) + 4.0 and Vector2(t.x - s.pos.x, t.y - s.pos.z).length() < t.z * 0.6))
			print("  %s, %s : au plus près %.1f m, %d images dedans" % ["parapente" if vole else "motoneige", quoi, pres, dedans])
			check(dedans == 0, "%s : ne traverse pas %s" % ["parapente" if vole else "motoneige", quoi])
			main.engins.quitter()
	# Un câble porteur, en travers, voile puis pilote à sa hauteur
	for sous: float in [5.0, 1.0]:
		for l: Lift in w.lifts.lifts:
			var fil := l.at(l.length * 0.4, 1.0)
			var d := fil.basis.x
			var p := fil.origin - d * 14.0 - Vector3.UP * sous
			if not l.aerial() or p.y < w.station.height_at(p.x, p.z) + 3.0 or not w.station.trees_near(p.x, p.z).is_empty():
				continue
			main.place(p, d)
			s.revive()
			main.engins._deployer()
			if s.engin == null:
				continue
			s.engin.gonfle = 1.0
			s.pos = p
			s.yaw = atan2(-d.x, -d.z)
			s.airborne = true
			s.vel = d * 10.0
			var pris := false
			for i in 120:
				pas.call(1.0 / 60.0, _touche())
				pris = pris or s.fall_timer > 0.0
			check(pris, "un câble %.0f m au-dessus du pilote arrête la voile" % sous)
			main.engins.quitter()
			break
	# Vol libre au clavier, touches au hasard, depuis le haut d'une remontée
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for go in 3:
		var l: Lift = w.lifts.lifts[rng.randi() % w.lifts.lifts.size()]
		var a := w.lifts.arrivee(l, 1.0)
		main.place(a.origin, -a.basis.z)
		s.revive()
		if go < 2:
			main.engins._deployer()
			if s.engin:
				s.engin.gonfle = 1.0
				s.pos.y += 40.0
				s.airborne = true
				s.vel = s.forward() * 10.0
		else:
			main.engins._garer(w.station.ground(s.pos.x, s.pos.z), s.yaw)
			main.engins._monter()
		for i in 60:
			pas.call(0.75, _touche(rng.randf() < 0.6, rng.randf() < 0.15, [0.0, 0.0, 1.0, -1.0][rng.randi() % 4]))
		main.engins.quitter()
	check(fine[0], "%s : aucune valeur non finie" % id)
	check(dessous[0] < 0.05, "%s : jamais sous le sol (%.3f m, %s)" % [id, dessous[0], str(dessous)])
	# Reprise d'une partie quittée en vol : debout, au sol
	main.engins._deployer()
	s.pos.y += 60.0
	s.airborne = true
	main._remember()
	main.place(s.pos, s.forward())
	check(s.engin == null and absf(s.pos.y - s.ground(s.pos.x, s.pos.z)) < 0.5, "on reprend debout sur la neige")
	main.queue_free()
	await get_tree().process_frame
