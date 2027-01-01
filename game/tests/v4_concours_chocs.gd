extends "res://tests/v4_chocs.gd"
## Le stade du concours de sauts ne se traverse pas, et la ligne reste libre.
## godot --headless --fixed-fps 60 --path game res://tests/v4_concours_chocs.tscn -- <station> sauts [ligne]
## « ligne » : sans les tirs, seulement la place du stade.


func _essais(a: PackedStringArray) -> void:
	if a.size() > 2:
		await _monter(_trouver("sauts"))
		return
	await _tirs(_trouver("sauts"))
	for nom: String in ["écran", "tribune"]:
		await _faces(nom)


## Le couloir d'abord ; puis, pour les tirs, le stade reste sans son concours.
func _monter(e: Dictionary) -> void:
	await super(e)
	var co := main.courses
	var st: Stade = co.concours.stade
	var pris := {}
	for g: Array in [[e.depart, e.cap], [Vector2(e.arrivee.x, e.arrivee.z), e.cap]]:
		for d in range(-5, 26):
			for x in range(-5, 6):
				_toucher(st, g[0] + g[1] * d + (g[1] as Vector2).orthogonal() * x, 0.5, "élan ou sortie", pris)
	var bas := Vector2(e.arrivee.x, e.arrivee.z)
	for i in ceili((e.depart as Vector2).distance_to(bas)):
		for x in range(-5, 6):
			_toucher(st, (e.depart as Vector2).move_toward(bas, i) + (e.cap as Vector2).orthogonal() * x, 0.5, "ligne", pris)
	check(pris.is_empty(), "ligne, élan et sortie libres %s" % str(pris))
	var sur := {}
	for v: Solids.Solid in st._solides:
		if main.world.parc.hauteur(v.center.x, v.center.y) > 0.05:
			sur[v.label] = int(sur.get(v.label, 0)) + 1
	check(sur.is_empty(), "rien du stade sur un module %s" % sur)
	co.concours.stade = null
	co.arreter()
	co.stade = st
	co._reste = 1e9
	co._bas = main.skier.pos


## Les gros volumes, par leurs quatre faces, de tous les départs libres de 2 à 10 m ; au sol, puis à 0,6 m en l'air.
func _faces(nom: String) -> void:
	var s := main.skier
	var faits := {}
	var ecartes := {"occupé": 0, "par-dessus": 0}
	var fautes := []
	for v: Solids.Solid in main.courses.stade._solides:
		if not nom in v.label.to_lower():
			continue
		var u := Vector2.from_angle(v.angle)
		for face in 4:
			var n := u.rotated(face * PI * 0.5)
			var prof: float = v.half.x if face % 2 == 0 else v.half.y
			var long: float = v.half.y if face % 2 == 0 else v.half.x
			for part: float in [-0.7, 0.0, 0.7]:
				var but := v.center + n * prof + n.orthogonal() * long * part
				var o := Vector2.INF
				for d: float in [2.0, 3.5, 5.0, 7.0, 10.0]:
					var q := but + n * d
					var y: float = main.world.foule.sol(q.x, q.y)
					if not _passe(q, but + n * 0.8, v):
						ecartes["occupé"] += 1
					elif y > v.top - 0.35 or main.world.foule.sol(but.x, but.y) > v.top - 0.35:
						ecartes["par-dessus"] += 1
					else:
						o = q
						break
				if o == Vector2.INF:
					continue
				for kmh: float in VITES:
					for haut: float in [0.0, 0.6]:
						s.place(o.x, o.y, Vector3(-n.x, 0, -n.y))
						main.courses._bas = s.pos
						s.fall_timer = 0.0
						s.balance = 1.0
						var d3 := Vector3(-n.x, 0, -n.y)
						var pente := main.world.station.normal_at(o.x, o.y)
						s.vel = (d3 - pente * d3.dot(pente)).normalized() * kmh / 3.6
						if haut > 0.0:
							s.pos.y += haut
							s.airborne = true
						var avant := s.pos
						var quoi := ""
						for t in 60:
							await get_tree().physics_frame
							if s.pos.y < v.top - 0.3 and _perce(v, avant, s.pos):
								quoi = "traversé"
							if (s.pos - avant).length() > maxf(kmh / 3.6, 4.0) / 60.0 + 0.6 or s.vel.length() > kmh / 3.6 + 9.0:
								quoi = "éjecté"
								break
							avant = s.pos
						s.fall_timer = 0.0
						if quoi == "" and main.world.solids.touch(s.pos, 0.3, 1.0) != null:
							quoi = "coincé"
						var cas := "%d%s" % [kmh, " en l'air" if haut > 0.0 else ""]
						faits[cas] = int(faits.get(cas, 0)) + 1
						if quoi != "":
							fautes.append("%s à %s, face %d" % [quoi, cas, face])
	check(not faits.is_empty() and fautes.is_empty(), "%s par ses quatre faces : tirs %s, départs écartés %s, fautes %s" % [nom, faits, ecartes, fautes])


## Le trajet est-il libre, hors du volume visé ?
func _passe(a: Vector2, b: Vector2, v: Solids.Solid) -> bool:
	for i in 9:
		var q := a.lerp(b, i / 8.0)
		var y: float = main.world.foule.sol(q.x, q.y)
		for x in main.world.solids.near(q.x, q.y, 0.5):
			if x != v and x.top > y + 0.3 and x.bottom < y + 1.75 and Solids._overlap(x, q, 0.5) != null:
				return false
		for t: Vector3 in main.world.station.solids_near(q.x, q.y):
			if Vector2(t.x, t.y).distance_to(q) < t.z + 0.5:
				return false
	return true
