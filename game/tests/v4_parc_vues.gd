extends "res://tests/shots.gd"
## Vues du snowpark : godot res://tests/v4_parc_vues.tscn -- <station> <dossier> ensemble,saut,pipe,sortie,rail,panneau


func _poser(ou: Vector2, haut: float, vers: Vector2, haut_vers: float) -> void:
	await _play()
	var st := main.world.station
	main.hud.visible = false
	main.skier.place(ou.x, ou.y)
	main.model.visible = false
	main.set_process(false)
	for i in 20:
		main.cam.global_transform = Transform3D(Basis.IDENTITY, st.ground(ou.x, ou.y) + Vector3.UP * haut).looking_at(st.ground(vers.x, vers.y) + Vector3.UP * haut_vers)
		main.world.update_view(main.cam)
		await get_tree().process_frame


func _le(genre: String) -> Dictionary:
	var out := {}
	for m: Dictionary in main.world.parc.sites()[0].modules:
		if m.genre == genre:
			out = m
	return out


func _v_ensemble() -> void:
	var s: Dictionary = main.world.parc.sites()[0]
	var r := Vector2(-s.cap.y, s.cap.x)
	await _poser(s.depart - s.cap * 6.0 + r * 14.0, 16.0, s.depart + s.cap * 55.0, 0.0)


func _v_panneau() -> void:
	var s: Dictionary = main.world.parc.sites()[0]
	await _poser(s.depart - s.cap * 5.0, 2.0, s.depart + s.cap * 12.0, 1.0)


func _v_flanc() -> void:
	var m := _le("tremplin")
	var r := Vector2(-m.cap.y, m.cap.x)
	await _poser(m.o + m.cap * (float(m.levre) + 4.0) + r * 19.0, 4.5, m.o + m.cap * (float(m.levre) + 4.0), 1.0)


func _v_rail() -> void:
	var m := _le("rail") if _le("rail") else _le("box")
	var r := Vector2(-m.cap.y, m.cap.x)
	await _poser(m.o - m.cap * 5.0 + r * 4.0, 2.4, m.o + m.cap * 7.0, 0.3)


func _v_pipe() -> void:
	var m := _le("pipe")
	await _poser(m.o - m.cap * 9.0, 5.5, m.o + m.cap * 18.0, 0.5)


func _v_sortie() -> void:
	var m := _le("pipe")
	await _poser(m.o + m.cap * (float(m.long) - 12.0), 5.0, m.o + m.cap * (float(m.long) + 40.0), 0.0)


## Le joueur, en l'air au-dessus du plus gros tremplin.
func _v_saut() -> void:
	await _play()
	main.model.visible = true
	var m := _le("tremplin")
	var d := Vector3(m.cap.x, 0.0, m.cap.y)
	main.skier.place(m.o.x - d.x * 12.0, m.o.y - d.z * 12.0, d)
	main.skier.vel = d * sqrt(float(m.allure) * float(m.allure) + 12.0 * float(m.haut))
	main.cam.snap(main.skier.pos, main.skier.yaw)
	var t := 0.0
	var air := 0.0
	main.controls.steer = 0.0
	while t < 5.0 and air < float(m.air) * 0.45:
		main._glide_step(1.0 / 60.0)
		main.cam.follow(main.skier.pos, main.skier.yaw, main.skier.speed(), 1.0 / 60.0)
		t += 1.0 / 60.0
		air = air + 1.0 / 60.0 if main.skier.airborne else 0.0
	main.world.update_view(main.cam)
	await frames(8)
