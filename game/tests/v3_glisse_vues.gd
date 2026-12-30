extends "res://tests/shots.gd"
## Vues de contrôle de la glisse : godot res://tests/v3_glisse_vues.tscn -- <station> <dossier> [vue,vue…]
## virage, recul, pylone, eau, berge, paroi, arrivee


func _go(p: Vector3, heading: Vector3, kmh: float) -> void:
	_play()
	main._fade.visible = false
	main.skier.place(p.x, p.z, heading)
	main.cam.snap(main.skier.pos, main.skier.yaw)
	main.skier.vel = heading.normalized() * kmh / 3.6


## Avance avec des gestes fixes, sans le pilote automatique ; s'arrête dès que `until` est vrai.
func _drive(seconds: float, tuck: float, steer: float, until := Callable()) -> void:
	for i in int(seconds * 60.0):
		main.controls.tuck = tuck
		main.controls.steer = steer
		main._glide_step(1.0 / 60.0)
		main.world.activities.update(1.0 / 60.0, main.skier, false)
		main.cam.follow(main.skier.view_pos, main.skier.view_yaw, main.skier.speed(), 1.0 / 60.0)
		if until.is_valid() and until.call():
			break
	print("  état : %.0f km/h, en l'air %s, chute %.1f, mort %.1f, eau %d, roche %.1f, regard vers la course %.2f" % [main.skier.speed() * 3.6, main.skier.airborne,
			main.skier.fall_timer, main.skier.death_time, main.skier.water_kind, main.skier.rock,
			(-main.cam.global_basis.z).dot(main.skier.vel.normalized())])
	print("  caméra à %.1f m, %.1f m plus haut, pente %.2f, détour %.2f, monte %.2f, portée %.1f, recul libre %.2f" % [main.cam.global_position.distance_to(main.skier.view_pos), main.cam.global_position.y - main.skier.view_pos.y,
			main.skier.normal.y, main.cam._swing.x, main.cam._raise.x, main.cam._rise.x, main.cam._reach])
	await _still()


## L'image reste celle de cet instant, terrain et affichage à jour.
func _still() -> void:
	main.set_process(false)
	for i in 40:
		main.world.update_view(main.cam)
		main.hud.refresh(main.skier, main.world.activities, main.world.sky, main.world.station, null)
		await get_tree().process_frame


func _piste() -> Array:
	var runs: Array = main.world.activities.runs.filter(func(r: Dictionary) -> bool: return r.points.size() > 8)
	var pts: Array = runs[runs.size() / 2].points
	var i := pts.size() / 2
	var h: Vector2 = (pts[i + 1] - pts[i]).normalized()
	return [Vector3(pts[i].x, 0, pts[i].y), Vector3(h.x, 0, h.y)]


func _v_virage() -> void:
	var p := _piste()
	_go(p[0], p[1], 70.0)
	await _drive(0.6, 1.0, 0.0)
	await _drive(1.2, 1.0, 1.0)


func _v_recul() -> void:
	var p := _piste()
	_go(p[0], p[1], 0.0)
	var n := main.world.station.normal_at(main.skier.pos.x, main.skier.pos.z, 8.0)
	main.skier.yaw = atan2(n.x, n.z) + 0.05
	main.cam.snap(main.skier.pos, main.skier.yaw)
	await _drive(4.0, 0.0, 0.0)


func _v_pylone() -> void:
	for l: Lift in main.world.lifts.lifts:
		if not l.aerial() or l.supports.size() < 5:
			continue
		for i in range(2, l.supports.size() - 2):
			var s := l.supports[i]
			var n := main.world.station.normal_at(s.x, s.z, 8.0)
			if n.y > 0.97 or n.y < 0.88 or main.world.station.piste_distance(s.x, s.z) < -15.0:
				continue
			var d := Vector3(n.x, 0, n.z).normalized()
			var g := main.world.station.ground(s.x, s.z).y
			if main.world.solids.touch(Vector3(s.x, g, s.z)) == null:      # le lot remontées inscrit les siens
				main.world.solids.add_round(s.x, s.z, 0.6, g - 3.0, g + 12.0, "Un pylône")
			_go(Vector3(s.x, 0, s.z) - d * 25.0, d, 80.0)
			await _drive(3.0, 1.0, 0.0, func() -> bool: return main.skier.death_time > 0.5)
			if main.skier.death_time > 0.0:
				return


func _water_spot() -> Vector3:
	for list: Array in main.world.water._cells.values():
		for o: Object in list:
			var c: Vector2 = o.center if o is WaterReach else (o as WaterLake).rect.get_center()
			if int(main.world.water.surface_at(c.x, c.y).kind) == Skier.Wet.OPEN and main.world.station.piste_distance(c.x, c.y) > -60.0:
				return Vector3(c.x, 0, c.y)
	return Vector3.ZERO


func _v_eau() -> void:
	_go(_water_spot(), Vector3.FORWARD, 8.0)
	await _drive(2.0, 0.0, 0.0, func() -> bool: return main.skier.rescue > 0.7 or main.skier.water_kind == 0)


func _v_berge() -> void:
	var done := [false]
	main.skier.rescued.connect(func() -> void: done[0] = true, CONNECT_ONE_SHOT)
	main.set_process(true)
	await _drive(3.0, 0.0, 0.0, func() -> bool: return done[0])
	main.cam.snap(main.skier.pos, main.skier.yaw)


func _v_paroi() -> void:
	var st := main.world.station
	var best := Vector3.ZERO
	var low := 1.0
	for i in 200:
		for j in 200:
			var p := Vector3((i / 100.0 - 1.0) * (st.half.x - 500.0), 0, (j / 100.0 - 1.0) * (st.half.y - 500.0))
			var y := st.normal_at(p.x, p.z).y
			if y < low:
				low = y
				best = p
	var n := st.normal_at(best.x, best.z, 8.0)
	_go(best, Vector3(n.x, 0, n.z).normalized(), 5.0)
	await _drive(5.0, 0.0, 0.0, func() -> bool: return main.skier.fall_age > 0.8 and main.skier.fall_timer > 0.0)


func _v_arrivee() -> void:
	_play()
	main._fade.visible = false
	var l: Lift = main.world.lifts.lifts[0]
	var to := main.cam.landing_spot(l.top, Vector3.ZERO)
	main.place(to.pos, to.heading)
	await _still()
