extends "res://tests/v3_glisse_vues.gd"
## Planches des engins : godot res://tests/v3_engins_vues.tscn -- <station> <dossier> [vue,vue…]
## garee, moto, poudreuse, saut, etalee, vol, virage_vol, arrondi


func _joue(secondes: float, avance: float, frein: float, cote: float) -> void:
	for i in int(secondes * 60.0):
		main.controls.tuck = avance
		main.controls.brake = frein
		main.controls.steer = cote
		main._glide_step(1.0 / 60.0)
		main.cam.follow(main.skier.view_pos, main.skier.view_yaw, main.skier.speed(), 1.0 / 60.0)
	var s := main.skier
	print("  %.0f km/h, %.1f m/s, haut %.1f, tour %.2f, gîte %.2f, chute %.1f" % [s.speed() * 3.6, s.vel.y, s.pos.y - s.ground(s.pos.x, s.pos.z), s.turn,
		s.engin.gite if s.engin is Parapente else main.engins.moto.roulis if main.engins.moto else 0.0, s.fall_timer])


func _selle(p: Vector3, h: Vector3, kmh: float) -> void:
	_go(p, h, 0.0)
	main.engins.quitter()
	main.engins._garer(main.world.station.ground(p.x, p.z), main.skier.yaw)
	main.engins._monter()
	main.skier.vel = main.skier.forward() * kmh / 3.6
	main.engins.moto.bande = kmh / 3.6


## Les traces ne se dessinent que si le monde avance.
func _still() -> void:
	main.set_process(false)
	for i in 25:
		main.world.advance(1.0 / 60.0, main.skier.pos, null)
		await get_tree().process_frame
	await super()


## Caméra posée à côté de l'engin, dans son repère.
func _cote(d: Vector3, vise: float) -> void:
	await _still()
	var s := main.skier
	var q := s.view_pos + Basis(Vector3.UP, s.view_yaw) * d
	q.y = maxf(q.y, main.world.station.height_at(q.x, q.z) + 0.5)
	main.cam.global_position = q
	main.cam.look_at(s.view_pos + Vector3.UP * vise)
	for i in 30:
		await get_tree().process_frame


func _v_garee() -> void:
	var p := _piste()
	_go(p[0], p[1], 0.0)
	main.engins._appeler()
	main.skier.vel = Vector3.ZERO
	_joue(0.1, 0, 1, 0)
	await _still()
	var m := main.engins.moto
	main.cam.global_position = m.position + m.basis * Vector3(-2.6, 1.3, -2.6)
	main.cam.look_at(m.position + Vector3.UP * 0.6)
	for i in 30:
		await get_tree().process_frame


func _v_moto() -> void:
	var p := _piste()
	_selle(p[0], p[1], 50.0)
	_joue(1.0, 1, 0, 0)
	_joue(0.8, 1, 0, 1)
	await _still()


func _v_recul() -> void:
	var p := _piste()
	_selle(p[0], p[1], 0.0)
	_joue(0.2, 0, 0, 0)
	_joue(1.6, 0, 1, 0.5)
	await _still()


func _v_figure() -> void:
	var p := _piste()
	_go(p[0], p[1], 14.0)
	main.engins.quitter()
	_joue(0.3, 1, 0, 0)
	main.skier.pos.y += 1.0
	main.skier.vel.y = 7.0
	main.skier.airborne = true
	_joue(1.0, 0, 0, 1)
	await _still()


func _v_moto_cote() -> void:
	var p := _piste()
	_selle(p[0], p[1], 40.0)
	_joue(0.5, 1, 0, 0)
	_joue(0.8, 1, 0, 1)
	await _cote(Vector3(-2.9, 1.1, -2.4), 0.8)


func _hors_piste() -> Array:
	var p := _piste()
	for r in range(60, 1600, 20):
		for k in 24:
			var q: Vector3 = p[0] + Vector3(cos(k * TAU / 24), 0, sin(k * TAU / 24)) * r
			var n := main.world.station.normal_at(q.x, q.z, 20.0)
			if n.y < 0.98 and n.y > 0.84 and main.world.station.piste_distance(q.x, q.z) < -12.0 and main.world.station.trees_near(q.x, q.z).is_empty() \
					and main.world.snow.sample(q.x, q.z).depth > 0.2:
				return [q, -Vector3(n.x, 0, n.z).normalized()]
	return p


func _v_poudreuse() -> void:
	var p := _hors_piste()
	_selle(p[0], p[1], 40.0)
	_joue(1.2, 1, 0, 0)
	_joue(0.9, 1, 0, 1)
	await _still()


func _v_poudreuse_cote() -> void:
	var p := _hors_piste()
	print("  hors piste ", p)
	_selle(p[0], p[1], 40.0)
	_joue(1.0, 1, 0, 0)
	_joue(1.0, 1, 0, -1)
	await _cote(Vector3(3.6, 1.8, 2.6), 0.6)


func _v_trace() -> void:
	var p := _hors_piste()
	_selle(p[0], p[1], 30.0)
	_joue(1.0, 1, 0, -1)
	_joue(1.0, 1, 0, 1)
	await _cote(Vector3(2.5, 4.5, 9.0), 0.0)


func _v_etalee() -> void:
	var p := _piste()
	_go(p[0], p[1], 10.0)
	main.engins._deployer()
	_joue(1.5, 0, 0, 0)
	await _cote(Vector3(-7.0, 3.0, -6.0), 2.0)


func _envol(haut: float) -> void:
	var l: Lift = main.world.lifts.lifts[0]
	for x: Lift in main.world.lifts.lifts:
		if x.top.y > l.top.y:
			l = x
	var a := main.world.lifts.arrivee(l, 1.0)
	var n := main.world.station.normal_at(a.origin.x, a.origin.z, 60.0)
	_go(a.origin, Vector3(n.x, 0, n.z).normalized(), 0.0)
	main.engins._deployer()
	main.engins.voile.gonfle = 1.0
	main.skier.pos.y += haut
	main.skier.airborne = true
	main.skier.vel = main.skier.forward() * 10.0


func _v_vol() -> void:
	_envol(60.0)
	_joue(6.0, 0, 0, 0)
	await _still()


func _v_virage_vol() -> void:
	_envol(60.0)
	_joue(3.0, 0, 0, 0)
	_joue(2.6, 0, 0, 1)
	await _still()


func _v_pilote() -> void:
	_envol(60.0)
	_joue(3.0, 0, 0, 0)
	_joue(2.0, 0, 0, -1)
	await _cote(Vector3(-2.4, 1.4, -2.6), 1.0)


func _v_face() -> void:
	_envol(60.0)
	_joue(3.0, 0, 0, 0)
	_joue(0.4, 0, 1, 0)
	await _cote(Vector3(-5.0, 2.0, -11.0), 3.8)
