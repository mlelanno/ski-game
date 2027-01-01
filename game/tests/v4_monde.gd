extends "res://tests/shots.gd"
## Vues de contrôle du monde, version 4 : auberge du Kastelberg, gérants, cartes et gares.
## godot --path game --resolution 1600x900 res://tests/v4_monde.tscn -- la_bresse D:/dossier auberge,michel,sabine,jeremie


func _init() -> void:
	LiftSystem.releve = []


func _libre_vue(de: Vector3, vers: Vector3) -> void:
	if main.state != Main.State.PHOTO:
		_play()
		main.start_photo()
		main._photo_hint.visible = false
		main._fade.visible = false
	de.y = maxf(de.y, main.world.station.height_at(de.x, de.z) + 1.2)
	main.cam.global_position = de
	main.cam.look_at(vers)


func _ferme(ecart: Vector3, vise: Vector3) -> void:
	var a := main.world.gerants.auberge
	var o := main.world.station.ground(a.x, a.y)
	_play()
	main.place(main.world.station.ground(a.x + 12.0, a.y + 70.0), Vector3.FORWARD)
	for i in 60:                      # le monde se déroule autour du joueur, pas de la caméra
		main.world.advance(1.0 / 60.0, main.skier.pos)
		await get_tree().process_frame
	_libre_vue(o + ecart, o + vise)
	for i in 90:
		await get_tree().process_frame


## Points de vue des photos réelles, dans le repère de l'auberge.
func _photo_reelle(de: Vector3, vers: Vector3, champ: float) -> void:
	var k := main.world.village.kastelberg
	await _ferme(Vector3(38, 9, 30), Vector3(5, 3, 0))
	main.cam.global_position = k.transform * de
	main.cam.look_at(k.transform * vers)
	main.cam.fov = champ
	for i in 60:
		await get_tree().process_frame


func _v_auberge() -> void:      # photo z19 : depuis le pré, sous la terrasse
	await _photo_reelle(Vector3(6.5, 1.2, 37), Vector3(0.5, 3.4, 7), 40.0)


func _v_auberge_est() -> void:      # photo z00 : depuis le parking
	await _photo_reelle(Vector3(29, 2.2, 25), Vector3(3.0, 3.6, 2), 34.0)


func _v_auberge_nuit() -> void:
	await _photo_reelle(Vector3(24, 2.6, 24), Vector3(1.0, 3.2, 2), 45.0)
	main.world.sky.fade_to(20.5, 0, 0.0)
	await get_tree().create_timer(1.0).timeout


func _v_auberge_ouest() -> void:
	await _photo_reelle(Vector3(-34, 8, -4), Vector3(-4, 1, -12), 60.0)


func _v_auberge_nord() -> void:
	await _photo_reelle(Vector3(26, 9, -48), Vector3(0, 2, -14), 60.0)


func _v_parking() -> void:
	var xf := main.world.gerants.place_logan
	var repere := MeshKit.new()
	repere.at(Vector3(0, 0.75, 0), Vector3(1.74, 1.5, 4.45), Palette.VERMILION)
	var n := MeshKit.instance(repere.mesh())
	n.transform = xf
	main.world.add_child(n)
	await _ferme(Vector3(62, 14, 26), Vector3(34, 0, -8))
	print("place ", xf.origin, " pente ", rad_to_deg(xf.basis.y.angle_to(Vector3.UP)), " route ", main.world.trafic.relief(xf.origin.x, xf.origin.z), " case ", main.world.trafic._case)


func _v_auberge_haut() -> void:
	await _ferme(Vector3(70, 70, 60), Vector3(0, 0, -20))


## Suit quelqu'un pendant `duree` secondes de jeu, puis le cadre d'un peu devant.
func _suivre(qui: Callable, duree: float, ecart: Vector3) -> void:
	await _ferme(Vector3(60, 6, 20), Vector3(50, 1, 0))
	var g := main.world.gerants
	var t := 0.0
	while t < duree:
		main.world.advance(1.0 / 30.0, main.cam.global_position)
		t += 1.0 / 30.0
	for i in 40:
		var xf: Transform3D = qui.call(g)
		_libre_vue(xf * ecart, xf.origin + Vector3(0, 1.1, 0))
		if i > 38:
			print(xf.origin, " ", main.world.gerants._noms.values().map(func(l: Label3D) -> bool: return l.visible))
		await get_tree().process_frame


func _skieur(g: Gerants, p: Pnj) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, p.s.view_yaw), p.s.pos)


## Un tour complet de chacun : obstacles sur les boucles, corde, retour à l'auberge.
func _v_tour() -> void:
	await _ferme(Vector3(60, 6, 20), Vector3(50, 1, 0))
	var g := main.world.gerants
	var foule := main.world.foule
	for q: Array in [["Michel", g.buggy.boucle, 1.6], ["Sabine", g.sabine.trace.pts, 0.5], ["Jérémie", g.jeremie.trace.pts, 0.5]]:
		for p: Vector2 in q[1]:
			var c := foule.solids.touch(Vector3(p.x, foule.sol(p.x, p.y), p.y), q[2])
			if c and not c.solid.label.contains("buggy"):
				print(q[0], " gêné à ", p - g.auberge, " par ", c.solid.label)
	var avant := ""
	for i in 30 * 420:
		main.world.advance(1.0 / 30.0, Vector3(g.auberge.x + 60, main.cam.global_position.y, g.auberge.y + 25))
		var etat := "corde %s, arrivé %s, sabine tombée %s, jérémie tombé %s" % [g.jeremie.tireur != null, g.jeremie.arrive, g.sabine.s.fall_timer > 0, g.jeremie.s.fall_timer > 0]
		if etat != avant or i % 900 == 0:
			print("%4d s  buggy %d m  sabine %d  %s" % [i / 30, g.buggy.place, g.sabine.k, etat])
			avant = etat


func _v_michel() -> void:
	await _suivre(func(g: Gerants) -> Transform3D: return g.buggy.transform, 12.0, Vector3(-3.6, 1.7, -4.8))


func _v_michel_pres() -> void:
	await _suivre(func(g: Gerants) -> Transform3D: return g.buggy.transform, 12.0, Vector3(-2.0, 1.25, -3.0))
	for m: Mesh in [Buggy._pneu(), Buggy._carrosserie()]:
		print(m.get_faces().size() / 3, " triangles")


func _v_michel_cote() -> void:
	await _suivre(func(g: Gerants) -> Transform3D: return g.buggy.transform, 12.0, Vector3(-4.2, 0.9, 0.5))


func _v_prenom() -> void:
	await _suivre(func(g: Gerants) -> Transform3D: return _skieur(g, g.sabine), 32.0, Vector3(-2.6, 1.6, -5.0))
	var g := main.world.gerants
	for i in 25:
		g.sabine.salut.avancer(0.0, true)
		var xf := _skieur(g, g.sabine)
		_libre_vue(xf * Vector3(-1.6, 1.7, -4.4), xf.origin + Vector3(0, 1.3, 0))
		main.world.advance(1.0 / 30.0, main.cam.global_position)
		await get_tree().process_frame


func _v_corde() -> void:
	await _suivre(func(g: Gerants) -> Transform3D: return g.buggy.transform, 190.0, Vector3(-8.0, 2.2, 5.0))
	print("Jérémie tiré : ", main.world.gerants.jeremie.tireur != null, " place ", main.world.gerants.buggy.place)


func _v_sabine() -> void:
	await _suivre(func(g: Gerants) -> Transform3D: return _skieur(g, g.sabine), 5.0, Vector3(-2.2, 1.6, -4.2))


func _v_jeremie() -> void:
	await _suivre(func(g: Gerants) -> Transform3D: return _skieur(g, g.jeremie), 1.0, Vector3(-2.6, 1.6, -4.6))


func _v_gare() -> void:         # la plus grande télécabine, agrandie d'un bloc : côté ligne
	await _gare(1.0)


func _v_gare_dos() -> void:
	await _gare(-1.0)


## Gare à murs et pignon, et non la version ouverte des deux côtés.
func _fermee(l: Lift) -> bool:
	return LiftSystem.releve.any(func(lot: Modeles.Lot) -> bool:
		for nom: StringName in lot.pieces:
			if nom.begins_with("gare_cabine") and not nom.contains("_m"):
				for i in range(0, lot.pieces[nom].size(), 16):
					if Vector2(lot.pieces[nom][i + 3], lot.pieces[nom][i + 11]).distance_to(Vector2(l.pts[0].x, l.pts[0].z)) < 1.0:
						return true
		return false)


func _gare(cote: float) -> void:
	var l: Lift = null
	for x: Lift in main.world.lifts.lifts:
		if x.kind == "telecabine" and _fermee(x) and (l == null or int(x.info.seats) > int(l.info.seats)):
			l = x
	print("gare : ", l.name, ", ", l.info.seats, " places")
	var d := ((l.pts[1] - l.pts[0]) * Vector3(1, 0, 1)).normalized() * cote
	_libre_vue(l.pts[0] + d * 30.0 + d.cross(Vector3.UP) * 14.0 - Vector3.UP * 3.0, l.pts[0] + Vector3.DOWN * 3.0)
	for i in 40:
		await get_tree().process_frame


func _v_plan() -> void:         # plan de station : ensemble, puis de près sur l'auberge ou le départ
	_play()
	main.open_map()
	main.map.instant = true
	for i in 200:
		await get_tree().process_frame


func _v_plan_pres() -> void:
	await _v_plan()
	var g := main.world.gerants
	var o := main.world.spawn() if main.world.station.id != "la_bresse" else main.world.station.ground(g.auberge.x, g.auberge.y)
	var p: Dictionary = main.map._plan.pose()
	p.target = o
	p.span = 700.0
	main.map._plan.put_pose(p)
	for i in 60:
		await get_tree().process_frame


## Carte du monde au plus près d'Afriski, comme sur la capture du joueur. À demander en premier : le jeu est au menu.
func _v_carte_afriski() -> void:
	await _carte_sur("afriski")


func _v_carte_bresse() -> void:
	await _carte_sur("la_bresse")


func _carte_sur(station: String) -> void:
	main.menu.show_page("stations")
	await get_tree().create_timer(1.0).timeout
	main.menu._map.aim(station)
	await get_tree().create_timer(2.5).timeout
	for i in 30:
		main.menu._map.zoom_by(main.menu._map.free.get_center(), 1.4)
	await get_tree().create_timer(0.5).timeout


## Le vrai skieur suit les jalons depuis le haut des téléskis du Kastelberg, sans pousser.
func _v_liaison() -> void:
	_play()
	var w := main.world
	var l: Array = w.station.doc.liaisons[0].line
	main.place(w.station.ground(l[0][0], l[0][1]), Vector3(l[2][0] - l[0][0], 0, l[2][1] - l[0][1]).normalized())
	var k := 1
	var t := 0.0
	var arret := 0.0
	while k < l.size() and t < 300.0:
		var but := Vector2(l[k][0], l[k][1])
		var ici := Vector2(main.skier.pos.x, main.skier.pos.z)
		if ici.distance_to(but) < 14.0:
			k += 1
			continue
		var vers := but - ici
		main.controls.steer = clampf(wrapf(main.skier.yaw - atan2(-vers.x, -vers.y), -PI, PI) * 2.0, -1.0, 1.0)
		main.controls.tuck = 1.0 if main.skier.speed() < 7.0 else 0.0
		main._glide_step(1.0 / 60.0)
		w.advance(1.0 / 60.0, main.skier.pos)
		arret += float(main.skier.speed() < 0.5) / 60.0
		t += 1.0 / 60.0
	var a := w.gerants.auberge
	print("liaison : jalon %d sur %d, %.0f s, arrêté %.0f s, à %.0f m de l'auberge" % [k, l.size(), t, arret, Vector2(main.skier.pos.x, main.skier.pos.z).distance_to(Vector2(a.x, a.y))])
	for i in 60:
		w.advance(1.0 / 60.0, main.skier.pos)
		await get_tree().process_frame


## Les pieds sur la terrasse, puis un départ à ski depuis l'auberge.
func _v_terrasse() -> void:
	_play()
	var w := main.world
	var images := 0
	while not w.pret() and images < 1200:
		images += 1
		await get_tree().process_frame
	print("prêt après %d images, avancement %.2f, étape « %s »" % [images, World.avance, World.etape])
	var mieux := 0.0
	for k in 12:
		main.place(w.station.ground(2541.0, 2016.0), Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 12.0))
		var d := main.skier.pos
		for i in 2400:
			main.controls.tuck = 1.0 if main.skier.speed() < 7.0 else 0.0
			main.controls.steer = 0.0
			main._glide_step(1.0 / 60.0)
			w.advance(1.0 / 60.0, main.skier.pos)
		if d.distance_to(main.skier.pos) > mieux:
			mieux = d.distance_to(main.skier.pos)
			print("départ cap %d : %.0f m en 40 s, %.0f m plus bas, à %.0f m/s" % [k * 30, mieux, d.y - main.skier.pos.y, main.skier.speed()])
	# à pied, du parking à la terrasse par l'ouverture de la clôture
	var k: Node3D = w.village.kastelberg
	var de := k.transform * Vector3(13.0, 0, 9.3)
	main.skier.place(de.x, de.z, k.transform.basis * Vector3.LEFT)
	main.controls.steer = 0.0
	main.controls.tuck = 0.0
	main.toggle_walk()
	main.controls.tuck = 1.0
	for i in 420:
		if (k.transform.affine_inverse() * main.skier.pos).x < 1.0:
			main.controls.tuck = 0.0
		main._glide_step(1.0 / 60.0)
		w.advance(1.0 / 60.0, main.skier.pos)
		if i % 60 == 59:
			print("à pied : ", (k.transform.affine_inverse() * main.skier.pos).snappedf(0.01), "  (0 = dessus de la terrasse)")
	for i in 60:
		main.cam.follow(main.skier.pos, main.skier.yaw, 0.0, 1.0 / 60.0)
		await get_tree().process_frame
