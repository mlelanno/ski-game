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
	_libre_vue(o + ecart, o + vise)
	for i in 60:
		await get_tree().process_frame


func _v_auberge() -> void:
	await _ferme(Vector3(38, 9, 30), Vector3(5, 3, 0))


func _v_auberge_nord() -> void:
	await _ferme(Vector3(20, 14, -60), Vector3(0, 2, 0))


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
		await get_tree().process_frame


func _skieur(g: Gerants, p: Pnj) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, p.s.view_yaw), p.s.pos)


func _v_michel() -> void:
	await _suivre(func(g: Gerants) -> Transform3D: return g.buggy.transform, 12.0, Vector3(-3.6, 1.7, -4.8))


func _v_corde() -> void:
	await _suivre(func(g: Gerants) -> Transform3D: return g.buggy.transform, 75.0, Vector3(-8.0, 2.2, 5.0))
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
	_libre_vue(o - d * 26.0 + d.cross(Vector3.UP) * 12.0 + Vector3.UP * 3.0, o + Vector3.UP * 4.0)
	for i in 40:
		await get_tree().process_frame
