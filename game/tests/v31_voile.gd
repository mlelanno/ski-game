extends "res://tests/v3_engins.gd"
## Voile V3.1 : réponse du virage, décollage, gain en spirale, bâtiments infranchissables.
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
	check(frein.x > 6.0 and frein.x < 12.5, "virage serré au frein : %.1f m" % frein.x)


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
		check(v.a_vole and t < 9.0 and (haut > 2.0 or deg < 15.0), "décollage simple à %.0f°" % deg)

	# pente douce : freiner un peu fait décoller ; presque à plat, rien n'y fait et on le dit
	for deg: float in [7.0, 1.0]:
		var s := _on(deg, "damée")
		s.station.doc = {"exaggeration": 1.0, "base_alt": 2400.0}
		var v := Parapente.new()
		_keep.append(v)
		v.deployer()
		s.engin = v
		var plat := 0.0
		var seul := false
		for i in 110:
			var c := _touche(true)
			seul = seul or (v.a_vole and i < 90)
			c.brake = 0.6 if i >= 90 else 0.0
			_dure(s, 0.1, c)
			plat = maxf(plat, v.plat)
		print("  pente de %.0f° : décolle %s (sans frein %s), portance %.2f, élan perdu %.1f s" % [deg, v.a_vole, seul, v.allege, plat])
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
	_spirale(main, id)
	_pente_au_vent(main, id)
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


## Pilote au clavier : tout ou rien à droite, en orbite autour du cœur.
func _spirale(main: Main, id: String) -> void:
	var s := main.skier
	var gains := []
	var a := Ascendances.new()
	_keep.append(a)
	a.lier(s)
	var trouvees := {}
	for r in range(0, 1800, 120):
		for k in 12:
			var f := a.proche(s.pos + Vector3(cos(k * TAU / 12), 0, sin(k * TAU / 12)) * r)
			if f:
				trouvees[f] = true
	var liste := trouvees.keys()
	var plus_fort := 0.0
	for f: Ascendances.Colonne in liste:
		plus_fort = maxf(plus_fort, a.souffle(f.pied + Vector3.UP * 200.0 + Vector3(a.inclinaison().x, 0, a.inclinaison().y) * 200.0).y)
	print("  %s : %d colonnes à moins de 1,8 km, jusqu'à %.1f m/s" % [id, liste.size(), plus_fort])
	check(liste.size() > 25 and plus_fort > 3.0 and plus_fort < 7.0, "%s : ascendances nombreuses et fortes" % id)
	for i in mini(6, liste.size()):
		var f: Ascendances.Colonne = liste[i * liste.size() / 6]
		var v := _envoler(main, f.pied + Vector3(80, 90, 0), Vector3.LEFT)
		var y0 := s.pos.y
		var c := Skier.Controls.new()
		var haut := y0
		for n in 60 * 240:
			var l := v.air.inclinaison() if v.air.sky else Vector2.ZERO
			var axe := f.pied + Vector3(l.x, 0, l.y) * maxf(s.pos.y - f.pied.y, 0.0)
			var vers := Vector3(axe.x - s.pos.x, 0, axe.z - s.pos.z)
			var loin := vers.length()
			vers /= maxf(loin, 0.1)
			var biais := clampf((loin - 20.0) / 20.0, -1.0, 1.0) * 1.2       # orbite à droite, 20 m autour du cœur
			var cap := Vector3.UP.cross(vers) * cos(biais) + vers * sin(biais)
			c.steer = 1.0 if s.forward().cross(Vector3.UP).dot(cap) > 0.0 else 0.0
			s.step(1.0 / 60.0, c)
			haut = maxf(haut, s.pos.y)
			if not s.airborne:
				break
		gains.append(haut - y0)
	print("  %s : gains en quatre minutes de spirale %s" % [id, str(gains.map(func(x: float) -> int: return int(x)))])
	gains.sort()
	check(gains[gains.size() / 2] > 200.0, "%s : plus de 200 m gagnés (médiane %.0f)" % [id, gains[gains.size() / 2]])


## De nuit et sous les nuages, seule la pente face au vent porte.
func _pente_au_vent(main: Main, id: String) -> void:
	var s := main.skier
	var ciel := main.world.sky
	for cas: Array in [[23.0, 0, "nuit"], [11.5, 1, "neige"]]:
		ciel.hour = cas[0]
		ciel.set_weather(cas[1], true)
		var a := Ascendances.new()
		_keep.append(a)
		a.lier(s)
		var porte := 0
		var n := 0
		for x in range(-1500, 1501, 75):
			for z in range(-1500, 1501, 75):
				var p := s.pos + Vector3(x, 0, z)
				if main.world.station.inside(p.x, p.z, 50.0):
					n += 1
					p.y = main.world.station.height_at(p.x, p.z) + 25.0
					porte += int(a.souffle(p).y > 1.2)
		print("  %s, %s : l'air porte sur %d %% des pentes" % [id, cas[2], porte * 100 / maxi(n, 1)])
		check(porte * 100 > n * 3, "%s, %s : le vent porte encore" % [id, cas[2]])
	ciel.hour = 11.5
	ciel.set_weather(0, true)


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
