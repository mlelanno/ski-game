extends "res://tests/shots.gd"
## Vues de contrôle du monde, version 4 : auberge du Kastelberg, gérants, cartes et gares.
## godot --path game --resolution 1600x900 res://tests/v4_monde.tscn -- la_bresse D:/dossier auberge,michel,sabine,jeremie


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
	main.world.sky.fade_to(20.5, 0, 0.0)
	await _photo_reelle(Vector3(24, 2.6, 24), Vector3(1.0, 3.2, 2), 45.0)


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


func _v_gare() -> void:
	var l: Lift = null
	for x: Lift in main.world.lifts.lifts:
		if x.kind == "telecabine" and (l == null or int(x.info.get("capacity", 0)) > int(l.info.get("capacity", 0))):
			l = x
	var o := l.bottom
	var d := (l.top - l.bottom) * Vector3(1, 0, 1)
	d = d.normalized()
	print("gare : ", l.name, " ", l.info.get("seats"), " places")
	_libre_vue(o - d * 26.0 + d.cross(Vector3.UP) * 12.0 + Vector3.UP * 3.0, o + Vector3.UP * 4.0)
	for i in 40:
		await get_tree().process_frame
