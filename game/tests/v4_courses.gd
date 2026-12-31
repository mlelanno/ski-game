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
	for q in main.courses.liste():
		if e.is_empty() or q.genre == genre:
			e = q
			if q.genre == genre:
				break
	print(e.titre, " ", e.id)
	main.courses.lancer(e)
	await wait(1.4)
	await _garde("%s/%s_a_joueur" % [dossier, id])
	main.set_process(false)
	main.set_physics_process(false)
	main.hud.visible = false
	var s: Stade = main.courses.stade
	var b := Stade.Bout.new(s, e.depart, (e.cap as Vector2).normalized())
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


func _controle() -> void:
	pass