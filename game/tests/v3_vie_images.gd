extends "res://tests/shots.gd"
## Captures de la foule, de la nuit et des routes : -- <station> <dossier> <vue,…>


func _gens(hour := 10.5) -> void:
	_play()
	main._fade.visible = false
	main.world.sky.hour = hour
	main.world.sky.apply()


## Le temps passe pour la foule et les voitures, sans attendre l'affichage.
func _vivre(secondes: float) -> void:
	for i in int(secondes * 30.0):
		main.world.foule.advance(1.0 / 30.0, main.skier.pos)
		main.world.trafic.advance(1.0 / 30.0, main.skier.pos)


func _regarder(o: Vector3, vers: Vector3, champ := 50.0) -> void:
	main.set_process(false)
	main.set_physics_process(false)
	var sol := main.world.foule.sol(o.x, o.z) + 0.8
	main.cam.global_position = Vector3(o.x, maxf(o.y, sol), o.z)
	main.cam.look_at(vers)
	main.cam.fov = champ
	main.hud.visible = false
	main.world.foule.advance(0.001, main.skier.pos)
	main.world.terrain.update_view(main.cam)


## Devant le skieur le plus proche, à hauteur d'homme.
func _v_pres() -> void:
	_gens()
	sim(8.0, 0.3, 0.6)
	_vivre(20.0)
	var f := main.world.foule
	var l := f._pnjs.filter(func(p: Pnj) -> bool: return p.v > 3.0)
	l.sort_custom(func(a: Pnj, b: Pnj) -> bool: return a.s.pos.distance_to(main.skier.pos) < b.s.pos.distance_to(main.skier.pos))
	print("skieurs : %d, le plus proche à %.0f m" % [f._pnjs.size(), l[0].s.pos.distance_to(main.skier.pos)])
	main.skier.pos = l[0].s.pos + l[0].s.vel.normalized() * 14.0
	main.skier.pos.y = f.sol(main.skier.pos.x, main.skier.pos.z)
	for i in 30:
		f.advance(1.0 / 60.0, main.skier.pos)
	var p: Pnj = l[0]
	_regarder(p.s.pos + p.s.vel.normalized() * 6.0 + Vector3(0, 1.6, 0), p.s.pos + Vector3(0, 0.9, 0))


func _v_piste() -> void:
	_gens()
	sim(6.0, 0.3, 0.5)
	_vivre(15.0)
	var f := main.world.foule
	var t: Array = f.autour(Vector2(main.skier.pos.x, main.skier.pos.z), 200.0)
	var d: Vector2 = (t[0][0] as Pnj.Trace).sens(t[0][1])
	_regarder(main.skier.pos + Vector3(0, 5, 0), main.skier.pos + Vector3(d.x, -0.25, d.y) * 60.0, 60.0)


## Planche des silhouettes : une allure par colonne, les trois poses clés.
func _v_allures() -> void:
	_gens()
	main.set_process(false)
	main.set_physics_process(false)
	var o := main.world.spawn()
	var f := main.world.foule
	main.cam.global_position = o + Vector3(0, 4.0, 15.0)
	main.cam.look_at(o + Vector3(0, 0.4, 0))
	main.cam.fov = 60.0
	main.hud.visible = false
	main.model.visible = false
	f._vue = main.cam.global_transform
	f._dos = f._vue.affine_inverse()
	for l in f._listes:
		l.clear()
	for g in Silhouettes.NOMBRE:
		for k in 3:
			var p := o + Vector3((g - 5) * 1.6, 0.0, 3.5 - k * 3.0)
			p.y = f.sol(p.x, p.z) + (0.6 if g in [Silhouettes.ASSIS, Silhouettes.ASSIS_SURF] else 0.0)
			f.montrer(g, Foule._repere(Vector3.UP, 0.7), p, Files.teintes(g * 3 + k), k - 1.0)
	f._rendre()
	main.world.terrain.update_view(main.cam)


## Une remontée proche : file d'attente et passagers.
func _v_file() -> void:
	_gens()
	var f := main.world.foule
	for l: Lift in main.world.lifts.lifts:
		if l.kind != "telesiege":
			continue
		var q := f.files._tracer(l)
		if q.places.size() < 6:
			continue
		var b: Vector3 = l.bottom
		main.skier.pos = b - (q.sens as Vector3) * 25.0
		main.skier.pos.y = f.sol(main.skier.pos.x, main.skier.pos.z)
		await frames(8)
		_vivre(6.0)
		_regarder(b - (q.sens as Vector3) * 21.0 + (q.travers as Vector3) * 9.0 + Vector3(0, 4.0, 0), b + Vector3(0, 2.0, 0), 60.0)
		print("file : ", l.name)
		return
