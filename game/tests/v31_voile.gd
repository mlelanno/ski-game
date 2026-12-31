extends "res://tests/v3_engins.gd"
## Voile V3.1 : réponse du virage, décollage, bâtiments infranchissables.
## godot --headless --path game res://tests/v31_voile.tscn -- <station>


func _ready() -> void:
	Save.persistent = false
	_reponse()
	_elan()
	await _station(OS.get_cmdline_user_args()[0])
	print("%d vérifications réussies, %d échecs" % [passed, failed])
	for n in _keep:
		n.free()
	await get_tree().process_frame
	get_tree().quit(1 if failed else 0)


func _reponse() -> void:
	var s := _vol(600.0)
	_dure(s, 6.0, _touche())
	var t := 0.0
	var tient := 0.0
	var gites := []
	while t < 3.0:
		_dure(s, 1.0 / 60.0, _touche(false, false, 1.0))
		t += 1.0 / 60.0
		gites.append(s.engin.gite)
	var pleine: float = gites[-1]
	for i in gites.size():
		if gites[i] > pleine * 0.63:
			tient = (i + 1) / 60.0
			break
	check(tient <= 0.4, "inclinaison sentie en %.2f s" % tient)
	check(gites.max() < pleine * 1.03, "pas de dépassement en entrant")
	t = 0.0
	var retour := 0.0
	var rebond := 0.0
	while t < 3.0:
		_dure(s, 1.0 / 60.0, _touche())
		t += 1.0 / 60.0
		if absf(s.engin.gite) > 0.05:
			retour = t
		rebond = minf(rebond, s.engin.gite)
	check(retour < 0.9 and rebond > -0.02, "retour à plat en %.2f s, rebond %.3f" % [retour, rebond])
	var bras := _rayon(0.0)
	var frein := _rayon(0.7)
	print("  virage : 63 %% de la gîte (%.0f°) en %.2f s, à plat en %.2f s ; rayon %.1f m (%.1f m/s), freiné %.1f m (%.1f m/s)"
		% [rad_to_deg(pleine), tient, retour, bras.x, bras.y, frein.x, frein.y])
	check(frein.x > 5.0 and frein.x < 12.5, "virage serré au frein : %.1f m" % frein.x)


## Rayon et vitesse verticale d'un virage tenu.
func _rayon(f: float) -> Vector2:
	var s := _vol(600.0)
	_dure(s, 4.0, _touche())
	var c := _touche(false, false, 1.0)
	c.brake = f
	_dure(s, 6.0, c)
	var cap := s.yaw
	var d := s.distance
	_dure(s, 1.0, c)
	return Vector2((s.distance - d) / absf(wrapf(s.yaw - cap, -PI, PI)), s.vel.y)


func _elan() -> void:
	for deg: float in [12.0, 18.0, 25.0]:
		var s := _on(deg, "damée")
		s.station.doc = {"exaggeration": 1.0, "base_alt": 2000.0}
		var v := Parapente.new()
		_keep.append(v)
		v.deployer()
		s.engin = v
		var t := 0.0
		while not v.a_vole and t < 25.0:
			_dure(s, 0.1, _touche(true))
			t += 0.1
		var d := s.distance
		_dure(s, 5.0, _touche())
		var haut := s.pos.y - s.ground(s.pos.x, s.pos.z)
		print("  décollage à %.0f° : %.1f s et %.0f m, %.0f m de haut 5 s après" % [deg, t, d, haut])
		check(v.a_vole and t < 9.0 and haut > 1.5, "décollage simple à %.0f°" % deg)

	# presque à plat, rien n'y fait et on le dit
	for deg: float in [7.0, 1.0]:
		var s := _on(deg, "damée")
		s.station.doc = {"exaggeration": 1.0, "base_alt": 2400.0}
		var v := Parapente.new()
		_keep.append(v)
		v.deployer()
		s.engin = v
		var plat := 0.0
		for i in 110:
			_dure(s, 0.1, _touche(true))
			plat = maxf(plat, v.plat)
		print("  pente de %.0f° : décolle %s, élan perdu %.1f s" % [deg, v.a_vole, plat])
		check(v.a_vole if deg > 5.0 else not v.a_vole and plat > 8.0, "pente douce, %.0f°" % deg)


func _station(id: String) -> void:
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
	var ciel := main.world.sky
	ciel.auto_weather = false
	ciel.hour = 11.5
	ciel.set_weather(0, true)
	_murs(main, id)
	main.queue_free()
	await get_tree().process_frame


func _envoler(main: Main, p: Vector3, d: Vector3) -> Parapente:
	var s := main.skier
	main.engins.quitter()
	s.revive()
	s.fall_timer = 0.0
	s.death_time = -1.0
	s.place(p.x, p.z, d)
	if main.engins.voile == null:
		main.engins.voile = Parapente.new()
		main.engins.add_child(main.engins.voile)
	var v := main.engins.voile
	v.deployer()
	v.lacher()
	v.gonfle = 1.0
	s.engin = v
	s.pos = p
	s.airborne = true
	s.vel = Vector3(d.x, 0, d.z).normalized() * 10.0
	v._air = Vector3.ZERO
	return v


## 200 trajectoires vers des bâtiments, dont certaines en virage ou par-dessus : aucun point dans un volume.
func _murs(main: Main, id: String) -> void:
	var s := main.skier
	var sol := main.world.solids
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bat: Array[Solids.Solid] = []
	var vus := {}
	for case: Vector2i in sol._cells:
		for x: Solids.Solid in sol._cells[case]:
			if not vus.has(x) and x.half.x > 3.0 and x.half.y > 3.0 and x.top - x.bottom > 4.0 and x.label in ["Un mur", "Un immeuble", "Une maison"]:
				vus[x] = true
				bat.append(x)
	print("  %s : %d murs de bâtiment" % [id, bat.size()])
	var pire := 0.0
	var ou := ""
	var toits := 0
	var chocs := 0
	var pointes := 0
	for k in 600:
		if pointes == 200:
			break
		var x := bat[rng.randi() % bat.size()]
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var vise := Vector3(x.center.x, 0, x.center.y)
		var p := vise - d * (x.half.length() + 16.0)
		p.y = maxf(lerpf(x.bottom, x.top + 4.0, rng.randf()), main.world.station.height_at(p.x, p.z) + 2.0)
		if sol.blocks(p + Vector3.UP * 3.0, 5.0):
			continue
		var v := _envoler(main, p, d)
		var c := Skier.Controls.new()
		c.steer = [0.0, 0.0, 1.0, -1.0, 0.5][k % 5]
		c.tuck = float(k % 3 == 0)
		pointes += 1
		for n in 60 * 6:
			s.step(1.0 / 60.0, c)
			if s.fall_timer > 0.0 and not s.airborne:
				chocs += 1
				break
			if s.engin and s.airborne:
				var b := v._base(s, s.yaw)
				for q: Array in Parapente.CORPS + [[0.0, 0.0, 0.0, 0.2]]:
					var w := s.pos + Parapente.ATTACHE + b * Vector3(q[0] * (1.0 - 0.6 * v._serre), q[1], q[2])
					for y in sol.near(w.x, w.z, 0.1):
						if y.top > w.y and y.bottom < w.y:
							var h := Solids._overlap(y, Vector2(w.x, w.z), 0.0)
							if h:
								var fond := minf(h.push.length(), minf(y.top - w.y, w.y - y.bottom))
								if fond > pire:
									pire = fond
									ou = "%s, essai %d, point %s, serre %.1f" % [y.label, k, str(q), v._serre]
			if not s.airborne:
				toits += int(s._deck > -INF)
				break
	print("  %s : %d trajectoires, %d sur un toit, %d chutes, pire pénétration %.2f m (%s)" % [id, pointes, toits, chocs, pire, ou])
	check(pointes == 200 and pire < 0.15, "%s : la voile ne traverse aucun bâtiment (%.2f m)" % [id, pire])
