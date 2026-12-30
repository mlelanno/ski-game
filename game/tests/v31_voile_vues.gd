extends "res://tests/v3_engins_vues.gd"
## Vol en parapente, image par image : godot res://tests/v31_voile_vues.tscn -- <station> <dossier> [vue,vue…]
## decollage, gauche, droite, spirale, freinage, pose, loin, oiseaux, mains, nuit

var _n := 0


## `n` images prises tous les `pas` secondes, gestes tenus.
func _suite(nom: String, n: int, pas: float, avance: float, frein: float, cote: float, oeil := Vector3.ZERO) -> void:
	for i in n:
		_joue(pas, avance, frein, cote)
		await _image(nom, oeil)


func _image(nom: String, oeil := Vector3.ZERO) -> void:
	main.set_process(false)
	main.set_physics_process(false)
	if oeil != Vector3.ZERO:
		var s := main.skier
		main.cam.global_position = s.view_pos + Basis(Vector3.UP, s.view_yaw) * oeil
		main.cam.look_at(s.view_pos + Vector3.UP * (1.2 if oeil.length() < 4.0 else 3.5))
	for i in 6:
		main.world.update_view(main.cam)
		main.hud.refresh(main.skier, main.world.activities, main.world.sky, main.world.station, null)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(800, 450, Image.INTERPOLATE_LANCZOS)
	im.save_png("%s/%s_%s_%02d.png" % [out, id, nom, _n])
	_n += 1


func _v_decollage() -> void:
	_n = 0
	var p := _hors_piste()
	_go(p[0], -p[1], 0.0)      # _hors_piste regarde vers l'amont
	main.engins._deployer()
	for i in 9:
		await _suite("decollage", 1, 0.8, 1, 0, 0)
		var s := main.skier
		var v := main.engins.voile
		print("  envol : pente %.1f°, air %.1f m/s (vent de dos %.1f), porte %.2f, en l'air %s" % [rad_to_deg(asin(s.normal.dot(s.forward()))), v._vite, v._air.dot(s.forward()), v.allege, s.airborne])


func _v_gauche() -> void:
	_n = 0
	_envol(80.0)
	_joue(3.0, 0, 0, 0)
	await _suite("gauche", 5, 0.2, 0, 0, -1)
	await _suite("gauche", 4, 0.2, 0, 0, 0)


func _v_droite() -> void:
	_n = 0
	_envol(80.0)
	_joue(3.0, 0, 0, 0)
	await _suite("droite", 5, 0.2, 0, 0.5, 1, Vector3(0.5, 2.0, 11.0))
	await _suite("droite", 4, 0.2, 0, 0, 0, Vector3(0.5, 2.0, 11.0))


func _colonne() -> Ascendances.Colonne:
	var a: Ascendances = main.engins.voile.air
	var best: Ascendances.Colonne = null
	for r in range(0, 1800, 150):
		for k in 12:
			var f := a.proche(main.skier.pos + Vector3(cos(k * TAU / 12), 0, sin(k * TAU / 12)) * r)
			if f and (best == null or a.force(f, 1.0) > a.force(best, 1.0)):
				best = f
	return best


func _pres(f: Ascendances.Colonne, d: Vector3, cap: Vector3) -> void:
	var s := main.skier
	s.pos = f.pied + d
	s.pos.y = maxf(s.pos.y, main.world.station.height_at(s.pos.x, s.pos.z) + 40.0)
	s.yaw = atan2(-cap.x, -cap.z)
	s.vel = cap * 10.0
	s.view_pos = s.pos
	s.view_yaw = s.yaw
	main.cam.snap(s.pos, s.yaw)


func _v_spirale() -> void:
	_n = 0
	_envol(80.0)
	_joue(0.5, 0, 0, 0)
	var f := _colonne()
	var s := main.skier
	_pres(f, Vector3(25, 90, 170), Vector3.FORWARD)
	for i in 9:
		for n in 60 * 6:
			var l := main.engins.voile.air.inclinaison()
			var vers := f.pied + Vector3(l.x, 0, l.y) * (s.pos.y - f.pied.y) - s.pos
			vers.y = 0.0
			var biais := clampf((vers.length() - 20.0) / 20.0, -1.0, 1.0) * 1.2
			vers = vers.normalized()
			var cap := Vector3.UP.cross(vers) * cos(biais) + vers * sin(biais)
			main.controls.tuck = 0.0
			main.controls.brake = 0.0
			main.controls.steer = 1.0 if s.forward().cross(Vector3.UP).dot(cap) > 0.0 else 0.0
			main._glide_step(1.0 / 60.0)
			main.cam.follow(s.view_pos, s.view_yaw, s.speed(), 1.0 / 60.0)
		print("  spirale : %.0f m, %.1f m/s" % [s.pos.y - f.pied.y, s.vel.y])
		await _image("spirale")


func _v_loin() -> void:
	_n = 0
	_envol(80.0)
	_joue(0.5, 0, 0, 0)
	var f := _colonne()
	for d: float in [600.0, 300.0, 120.0]:
		_pres(f, Vector3(0, 200, d), Vector3.FORWARD)
		_joue(1.5, 0, 0, 0)
		await _image("loin")
	for h: float in [60.0, 640.0]:      # le pied, puis le sommet
		var o := f.pied + Vector3(0, h, 420.0)
		o.y = maxf(o.y, main.world.station.height_at(o.x, o.z) + 25.0)
		main.cam.global_position = o
		main.cam.look_at(f.pied + Vector3(0, h, 0))
		await _image("loin")


func _v_nuit() -> void:
	_n = 0
	_envol(60.0)
	_joue(2.0, 0, 0, 0)
	main.world.sky.set_weather(1, true)
	await _suite("nuit", 2, 1.0, 0, 0, 0)
	main.world.sky.set_weather(0, true)
	main.world.sky.hour = 21.0
	main.world.sky.apply()
	await _suite("nuit", 2, 1.0, 0, 0, 0)


func _v_freinage() -> void:
	_n = 0
	_envol(80.0)
	_joue(3.0, 1, 0, 0)
	await _suite("freinage", 3, 0.25, 0, 1, 0, Vector3(-9.0, 1.0, 5.0))
	await _suite("freinage", 3, 0.25, 0, 0, 0, Vector3(-9.0, 1.0, 5.0))
	await _suite("freinage", 3, 0.25, 1, 0, 0, Vector3(-9.0, 1.0, 5.0))


func _v_mains() -> void:
	_n = 0
	_envol(80.0)
	_joue(3.0, 0, 0, 0)
	for g: Array in [[0, 0, 0], [0, 1, 0], [0, 0, 1], [0, 0, -1], [1, 0, 0]]:
		await _suite("mains", 1, 0.8, g[0], g[1], g[2], Vector3(1.6, 1.6, -2.6))
	await _suite("mains", 1, 0.8, 0, 0, 1, Vector3(1.4, 1.6, 2.6))


## Finale sur une piste : on descend bras hauts, on freine à hauteur de taille.
func _v_pose() -> void:
	_n = 0
	var p := _piste()
	_envol(80.0)
	var s := main.skier
	var h: Vector3 = p[1]
	var q: Vector3 = p[0]
	s.pos = Vector3(q.x, main.world.station.height_at(q.x, q.z) + 9.0, q.z)
	s.yaw = atan2(h.x, h.z)
	s.vel = -h * 10.0 + Vector3.DOWN
	s.view_pos = s.pos
	s.view_yaw = s.yaw
	main.cam.snap(s.pos, s.yaw)
	for i in 9:
		var bas := s.pos.y - s.ground(s.pos.x, s.pos.z) < 2.5
		await _suite("pose", 1, 0.45, 0, 1.0 if bas else 0.0, 0)


## Trop plat pour partir : le message doit s'afficher, et rien de l'air une fois la voile rangée.
func _v_plat() -> void:
	_n = 0
	var o: Vector3 = _piste()[0]
	var st := main.world.station
	var ou := o
	var best := 0.0
	for r in range(0, 2400, 40):
		for k in 24:
			var q := o + Vector3(cos(k * TAU / 24), 0, sin(k * TAU / 24)) * r
			if not st.inside(q.x, q.z, 150.0) or not st.trees_near(q.x, q.z).is_empty() or main.world.snow.sample(q.x, q.z).depth < 0.1:
				continue
			var y := st.normal_at(q.x, q.z, 60.0).y
			if y > best:
				best = y
				ou = q
	var n := st.normal_at(ou.x, ou.z, 60.0)
	_go(ou, Vector3(n.x, 0, n.z).normalized(), 0.0)
	main.engins._deployer()
	for i in 100:
		_joue(0.1, 1, 0, 0)
		if main.engins._prevenu:
			break
	await _suite("plat", 2, 0.5, 1, 0, 0)
	print("  plat : %.1f°, décollé %s, message %s, portance %.2f" % [rad_to_deg(acos(best)), main.engins.voile.a_vole, main.engins._prevenu, main.engins.voile.allege])
	main.engins.quitter()
	print("  voile rangée : air affiché %s" % main.engins.voile.air.is_visible_in_tree())
	await _image("plat")


## Temps par image, air visible puis caché.
func _v_cout() -> void:
	_envol(80.0)
	_joue(3.0, 0, 0, 0)
	main.set_process(false)
	var vue := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vue, true)
	for tour in 2:
		for montre: bool in [true, false]:
			main.engins.voile.air.visible = montre
			var gpu := 0.0
			var pas := 0.0
			for i in 90:
				if i == 30:
					gpu = 0.0
					pas = 0.0
				var t := Time.get_ticks_usec()
				main.engins.voile.air.montrer(main.skier.pos, 1.0 / 60.0)
				pas += (Time.get_ticks_usec() - t) / 60000.0
				await get_tree().process_frame
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(vue) / 60.0
			print("  coût : air %s, carte graphique %.2f ms, script %.3f ms" % ["visible" if montre else "caché", gpu, pas])
