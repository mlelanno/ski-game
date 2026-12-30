extends "res://tests/glide_tests.gd"
## Promesses de la V3 pour la glisse : virage à toute vitesse, longue glisse, schuss réaliste, objets durs,
## eau, roche, mort et caméra. godot --headless --path game res://tests/v3_glisse.tscn [-- station,…|aucune]
## Dans les stations, rien n'est tiré au sort : chaque volume, bâtiment, cours d'eau et arrivée est essayé.

const SHAPES := {   # longueur, largeur, haut (0 en largeur = cylindre de ce rayon)
	"poteau": [0.09, 0.0, 6.0], "pylône": [0.6, 0.0, 12.0], "rocher": [1.6, 0.0, 1.3], "panneau": [2.4, 0.12, 2.6],
	"table": [1.9, 0.8, 0.78], "banc": [1.6, 0.4, 0.5], "rambarde": [6.0, 0.1, 1.1], "dameuse": [7.0, 4.0, 3.0], "mur": [14.0, 0.4, 8.0],
}


func _ready() -> void:
	Save.persistent = false
	_authority()
	_coast()
	_schuss()
	_shapes()
	_roofs()
	_rock()
	_skins()
	_death()
	_reverse()
	_camera()
	_passing()
	var a := OS.get_cmdline_user_args()
	var ids := StationData.list_ids()
	if not a.is_empty():
		ids.assign(Array(a[0].split(",")) if a[0] != "aucune" else [])
	for id in ids:
		await _station(id)
	print("%d vérifications réussies, %d échecs" % [passed, failed])
	for n in _keep:
		n.free()
	await get_tree().process_frame
	get_tree().quit(1 if failed else 0)


# ---------------------------------------------------------------- sensations

## Touche maintenue à 40, 70 et 100 km/h : la course doit tourner vite, puis le dérapage freiner.
func _authority() -> void:
	print("Touche à fond, pente de 12° : course tournée en 1 s, taux et rayon entre 0,4 et 1,2 s, vitesse après 1 s et 2,5 s, dérive maximale")
	var least := {"damée": [60.0, 42.0, 28.0], "plume": [45.0, 32.0, 22.0], "lourde": [42.0, 32.0, 22.0], "glace": [30.0, 15.0, 10.0]}
	for kind: String in SNOWS:
		for tuck: float in [0.0, 1.0]:
			for n in 3:
				var kmh: float = [40.0, 70.0, 100.0][n]
				var s := _on(12.0, kind, kmh / 3.6)
				var c := Skier.Controls.new()
				c.steer = 1.0
				c.tuck = tuck
				var turned := 0.0
				var one := 0.0
				var rate := 0.0
				var path := 0.0
				var drift := 0.0
				var v1 := 0.0
				for i in 300:
					var h := atan2(s.vel.x, s.vel.z)
					var d0 := s.distance
					s.step(1.0 / 120.0, c)
					var d := absf(wrapf(atan2(s.vel.x, s.vel.z) - h, -PI, PI))
					turned += d
					if i >= 48 and i < 144:
						rate += d
						path += s.distance - d0
					if i == 119:
						one = turned
						v1 = s.speed() * 3.6
					if s.speed() > 5.0:
						drift = maxf(drift, rad_to_deg(absf(wrapf(atan2(-s.vel.x, -s.vel.z) - s.yaw, -PI, PI))))
				var dps := rad_to_deg(rate) / 0.8
				print("  %-7s schuss %.0f %3.0f km/h : %3.0f°, %3.0f°/s, R %3.0f m, %3.0f puis %3.0f km/h, dérive %2.0f°" % [kind, tuck, kmh, rad_to_deg(one),
						dps, path / maxf(rate, 0.001), v1, s.speed() * 3.6, drift])
				check(dps > least[kind][n], "%s à %.0f km/h : le virage se voit (%.0f°/s)" % [kind, kmh, dps])
				if n > 0:
					check(v1 > kmh * 0.8, "%s à %.0f km/h : un virage bref garde l'élan (%.0f km/h)" % [kind, kmh, v1])
					check(s.speed() * 3.6 < v1 * 0.93 and s.speed() * 3.6 > 12.0, "%s à %.0f km/h : insister freine sans arrêter net (%.0f km/h)" % [kind, kmh, s.speed() * 3.6])


func _coast() -> void:
	print("Lancé sur le plat, sans toucher à rien : distance avant l'arrêt")
	var least := {"damée": 80.0, "glace": 100.0, "plume": 30.0, "lourde": 18.0}
	for kind: String in SNOWS:
		var line := "  %-7s" % kind
		for kmh: float in [15.0, 30.0, 50.0]:
			var s := _on(0.0, kind, kmh / 3.6)
			_run(s, Skier.Controls.new(), 60.0)
			line += "  %2.0f km/h : %3.0f m" % [kmh, s.distance]
			if kmh == 30.0:
				check(s.distance > least[kind], "%s : à 30 km/h sur le plat, on glisse loin (%.0f m)" % [kind, s.distance])
		print(line)


## Le schuss ne dépasse jamais ce que donne la pente : g × (sin - frottement × cos), plus les bâtons au départ.
## En pente douce on patine aussi : la limite devient la pente plus la vitesse du patineur sur le plat au même instant.
func _schuss() -> void:
	print("Schuss départ arrêté, damée : vitesse après 1, 3, 5, 10 et 30 s (km/h)")
	var flat := {}
	for deg: float in [0.0, 6.0, 12.0, 18.0, 25.0]:
		var s := _on(deg, "damée")
		var c := Skier.Controls.new()
		c.tuck = 1.0
		var line := "  %2.0f°" % deg
		var t := 0.0
		for until: float in [1.0, 3.0, 5.0, 10.0, 30.0]:
			_run(s, c, until - t)
			t = until
			line += "  %3.0f" % (s.speed() * 3.6)
			var free := (9.81 * sin(deg_to_rad(deg)) * t + 3.0) * 3.6
			if deg == 0.0:
				flat[until] = s.speed()
			else:
				if deg < 10.0:
					free += maxf(flat[until] - 3.0, 0.0) * 3.6
				check(s.speed() * 3.6 < free, "schuss à %.0f° : plus vite que la pente ne le permet après %.0f s" % [deg, t])
		print(line)
		if deg == 12.0:
			check(s.speed() * 3.6 > 70.0 and s.speed() * 3.6 < 90.0, "schuss sur bleue : %.0f km/h" % (s.speed() * 3.6))


# ---------------------------------------------------------------- objets durs

func _solid(kind: String, at: Vector2, angle: float) -> Solids:
	var d: Array = SHAPES[kind]
	var o := Solids.new()
	if d[1] == 0.0:
		o.add_round(at.x, at.y, d[0], -1.0, d[2], kind)
	else:
		o.add_box(at.x, at.y, d[0], d[1], angle, -1.0, d[2], kind)
	return o


## Vrai si le trajet d'un pas passe dans le volume, corps compris (à 3 cm près).
func _inside(s: Solids.Solid, a: Vector3, b: Vector3) -> bool:
	var above := s.top <= a.y + Solids.STEP_OVER + 0.02 and Solids._overlap(s, Vector2(a.x, a.z), Skier.RADIUS) != null
	for i in range(4 if above else 0, 5):      # déjà passé par-dessus : seul compte l'endroit où l'on arrive
		var p := a.lerp(b, i / 4.0)
		if s.top > p.y + Solids.STEP_OVER + 0.02 and s.bottom < p.y + 0.6 and Solids._overlap(s, Vector2(p.x, p.z), Skier.RADIUS - 0.25) != null:
			return true
	return false


## Tous les volumes, à toutes les vitesses, de face, de biais et décentré, au sol et en saut.
func _shapes() -> void:
	var tries := 0
	var through := 0
	var wrong := 0
	for kind: String in SHAPES:
		for kmh: float in [8.0, 15.0, 40.0, 80.0, 120.0, 160.0]:
			for angle: float in [0.0, 0.5, 1.2]:
				for shift: float in [0.0, 0.3]:
					for up: float in [0.0, 1.2]:
						var s := _on(0.0, "damée", kmh / 3.6)
						s.solids = _solid(kind, Vector2(shift, 12.0), angle)
						if up > 0.0:
							s.airborne = true
							s.pos.y += up
							s.vel.y = 9.81 * 0.5 * 12.0 / (kmh / 3.6) - up * (kmh / 3.6) / 12.0 + 0.3 if kmh > 30.0 else 3.0
						var ends := [0, 0]
						s.crashed.connect(func(_r: String) -> void: ends[0] += 1)
						s.died.connect(func(_r: String) -> void: ends[1] += 1)
						var bad := false
						var block: Solids.Solid = s.solids.near(shift, 12.0, 1.0)[0]
						for i in 360:
							var a := s.pos
							s.step(1.0 / 120.0, Skier.Controls.new())
							bad = bad or _inside(block, a, s.pos)
							if s.death_time > 1.0:
								break
						tries += 1
						if bad:
							through += 1
							print("  traversé : %s à %.0f km/h, angle %.1f, décalé %.1f, saut %.1f" % [kind, kmh, angle, shift, up])
						if up == 0.0 and angle == 0.0 and shift == 0.0:   # choc de face au sol
							var ok: bool = (ends[0] + ends[1] == 0) if kmh < 20.0 else (ends[0] == 1 and ends[1] == 0) if kmh < 50.0 else ends[1] == 1
							if not ok:
								wrong += 1
								print("  issue inattendue : %s à %.0f km/h, %d chute, %d mort" % [kind, kmh, ends[0], ends[1]])
	print("Objets durs : %d essais, %d traversés, %d issues inattendues" % [tries, through, wrong])
	check(through == 0, "aucun objet dur traversé (%d sur %d)" % [through, tries])
	check(wrong == 0, "choc lent : debout ; à 40 km/h : chute ; au-delà de 60 : mort (%d)" % wrong)
	var net := _on(0.0, "damée", 30.0)
	net.solids = Solids.new()
	net.solids.add_box(0.0, 12.0, 20.0, 0.2, 0.0, 0.0, 2.0, Skier.NET)
	_run(net, Skier.Controls.new(), 2.0)
	check(net.death_time < 0.0 and net.pos.z < 12.0, "un filet arrête sans tuer")


## Retomber sur un toit ou une table : on tient dessus, puis on en repart.
func _roofs() -> void:
	var s := _on(0.0, "damée", 0.0)
	s.solids = Solids.new()
	s.solids.add_box(0.0, 12.0, 10.0, 8.0, 0.0, 0.0, 3.0, "toit")
	s.pos.y = 5.5
	s.airborne = true
	s.vel = Vector3(0, 0, 14)
	var low := 99.0
	for i in 480:
		s.step(1.0 / 120.0, Skier.Controls.new())
		if s.pos.z > 8.2 and s.pos.z < 15.8:
			low = minf(low, s.pos.y)
	check(low > 2.95 and s.pos.z > 16.0 and s.pos.y < 0.05, "on glisse sur un toit puis on en tombe (%.2f, %.1f)" % [low, s.pos.z])


func _rock() -> void:
	for deg: float in [48.0, 62.0, 75.0]:
		var s := _on(deg, "damée", 3.0)
		s.snow = null
		s.on_piste = false
		var wild := Wild.new(deg)
		s.setup(wild, null)
		s.place(0, 0, Vector3.BACK)
		var fell := [0, 0]
		s.crashed.connect(func(_r: String) -> void: fell[0] += 1)
		s.died.connect(func(_r: String) -> void: fell[1] += 1)
		var t := 0.0
		while fell[0] == 0 and t < 6.0:
			s.step(1.0 / 60.0, Skier.Controls.new())
			t += 1.0 / 60.0
		var fast := s.speed()
		_run(s, Skier.Controls.new(), 12.0)
		print("Roche à %.0f° : chute après %.1f s, à %.0f km/h, mort %d" % [deg, t, fast * 3.6, fell[1]])
		check(fell[0] > 0 and t < 4.0, "la roche nue fait tomber à %.0f°" % deg)
		check(deg < 60.0 or fell[1] > 0, "une paroi de %.0f° ne se skie pas" % deg)


## Pente hors piste : roche dès que c'est très raide.
class Wild extends Slope:
	func piste_distance(_x: float, _z: float) -> float:
		return -30.0


func _skins() -> void:
	for deg: float in [15.0, 28.0, 45.0, 65.0]:
		var s := _on(deg, "plume")
		s.mode = Skier.Mode.PEAUX
		s.yaw += PI
		var c := Skier.Controls.new()
		c.tuck = 1.0
		var from := s.pos.y
		_run(s, c, 10.0)
		print("Peaux de phoque à %.0f° : %.1f m en 10 s" % [deg, s.pos.y - from])
		check((s.pos.y - from > 4.0) if deg < 30.0 else (s.pos.y - from < 0.5), "peaux de phoque à %.0f°" % deg)


func _death() -> void:
	var s := _on(15.0, "damée", 24.0)
	var said := []
	s.died.connect(func(why: String) -> void: said.append(why))
	s.crashed.connect(func(why: String) -> void: said.append("chute " + why))
	s.rescued.connect(func() -> void: said.append("retour"))
	_run(s, Skier.Controls.new(), 5.0)
	s.solids = Solids.new()
	s.solids.add_box(s.pos.x, s.pos.z + 5.0, 20.0, 0.5, 0.0, s.pos.y - 9.0, s.pos.y + 9.0, "Un mur")
	var at := s.pos
	_run(s, Skier.Controls.new(), 1.0)
	check(said == ["Un mur"] and s.death_time > 0.5 and s.death_impact.length() > 20.0, "mort annoncée une seule fois, avec le choc : %s" % [said])
	_run(s, Skier.Controls.new(), 2.0)
	check(said == ["Un mur", "retour"] and s.death_time < 0.0 and s.fall_timer <= 0.0, "retour tout seul après 2,5 s : %s" % [said])
	check(s.pos.distance_to(at) > 40.0 and s.pos.z < at.z, "retour en amont, loin de l'accident (%.0f m)" % s.pos.distance_to(at))
	s.vel = Vector3(0, 0, 5)
	s._die("essai")
	_run(s, Skier.Controls.new(), 0.6)
	s.revive()
	check(s.death_time < 0.0 and said.back() == "retour", "retour anticipé par revive()")


## Lâché skis vers l'amont : la caméra fait un seul demi-tour et montre où l'on va.
func _reverse() -> void:
	var s := _on(22.0, "damée", 0.0)
	s.yaw += PI + 0.05
	s.vel = Vector3(0, -sin(deg_to_rad(22.0)), cos(deg_to_rad(22.0))) * 1.0
	var cam := ChaseCamera.new()
	add_child(cam)
	cam.setup(s.station)
	cam.skier = s
	cam.snap(s.pos, s.yaw)
	var swept := 0.0
	var fastest := 0.0
	var blind := 0
	var last := cam._yaw.x
	for i in 480:
		s.step(1.0 / 60.0, Skier.Controls.new())
		cam.follow(s.view_pos, s.view_yaw, s.speed(), 1.0 / 60.0)
		var d := absf(wrapf(cam._yaw.x - last, -PI, PI))
		last = cam._yaw.x
		swept += d
		fastest = maxf(fastest, d * 60.0)
		if i > 180 and s.speed() > 3.0:
			blind += int((-cam.global_basis.z).dot(Vector3(s.vel.x, 0, s.vel.z).normalized()) < 0.3)
	print("Marche arrière : la caméra tourne de %.0f° en tout, %.0f°/s au plus, %d images à l'envers après 3 s" % [rad_to_deg(swept), rad_to_deg(fastest), blind])
	check(blind == 0, "la caméra voit où l'on recule")
	check(swept < TAU * 0.65, "un seul demi-tour de caméra")
	cam.free()


## La caméra devant et à côté de chaque type d'objet, à plusieurs vitesses, au sol et en saut, puis en paroi.
func _camera() -> void:
	var tries := 0
	var inside := 0
	var lost := 0
	var hidden := 0
	var frames := 0
	for kind: String in SHAPES:
		for kmh: float in [15.0, 40.0, 80.0, 120.0]:
			for angle: float in [0.0, 0.8]:
				for beside: bool in [false, true]:
					for jump: bool in [false, true]:
						var s := _on(8.0, "damée", kmh / 3.6)
						var d: Array = SHAPES[kind]
						var x := (Vector2(d[0], d[1]).length() * 0.5 if d[1] > 0.0 else float(d[0])) + 0.7 if beside else 0.0
						var z := maxf(kmh / 3.6, 8.0)
						s.solids = Solids.new()
						var y := s.station.height_at(x, z)
						if d[1] == 0.0:
							s.solids.add_round(x, z, d[0], y - 2.0, y + d[2], kind)
						else:
							s.solids.add_box(x, z, d[0], d[1], angle, y - 2.0, y + d[2], kind)
						if jump:
							s.airborne = true
							s.pos.y += 1.2
							s.vel.y = 2.0
						var block: Solids.Solid = s.solids.near(x, z, 1.0)[0]
						var thin := maxf(block.half.x, block.half.y) < ChaseCamera.THIN
						var cam := ChaseCamera.new()
						add_child(cam)
						cam.setup(s.station)
						cam.skier = s
						cam.solids = s.solids
						cam.snap(s.pos, s.yaw)
						var bad := [0, 0, 0]
						for i in 180:
							s.step(1.0 / 60.0, Skier.Controls.new())
							cam.follow(s.view_pos, s.view_yaw, s.speed(), 1.0 / 60.0)
							frames += 1
							var at := cam.global_position
							bad[0] += int(_holds(block, at, 0.1))
							var him := s.view_pos + Vector3(0, 0.9, 0)
							bad[1] += int((-cam.global_basis.z).angle_to(him - at) > deg_to_rad(cam.fov * 0.5) or at.distance_to(him) > 16.0)
							var veiled := false
							for k in range(1, 20):
								veiled = veiled or (not thin and _holds(block, at.lerp(him + Vector3(0, 0.5, 0), k / 20.0), -0.05))
							bad[2] += int(veiled)
						tries += 1
						inside += int(bad[0] > 0)
						lost += int(bad[1] > 0)
						hidden += bad[2]
						if bad[0] > 0 or bad[1] > 0 or bad[2] > 20:
							print("  caméra : %s à %.0f km/h, angle %.1f, à côté %s, saut %s : %d images dedans, %d hors cadre, %d masquées" % [kind, kmh, angle, beside, jump, bad[0], bad[1], bad[2]])
						cam.free()
	print("Caméra près des objets : %d essais, dedans %d, skieur hors cadre %d, images masquées %d sur %d" % [tries, inside, lost, hidden, frames])
	check(inside == 0, "la caméra n'entre dans aucun objet (%d sur %d)" % [inside, tries])
	check(lost == 0, "le skieur reste dans le cadre (%d sur %d)" % [lost, tries])
	check(hidden < frames * 0.01, "aucun objet large ne cache durablement le skieur (%d images sur %d)" % [hidden, frames])
	for deg: float in [35.0, 50.0, 65.0, 80.0, 85.0]:
		var wild := Wild.new(deg)
		var s := _on(deg, "damée", 3.0)
		s.setup(wild, null)
		s.place(0, 0, Vector3.BACK)
		var cam := ChaseCamera.new()
		add_child(cam)
		cam.setup(wild)
		cam.skier = s
		cam.snap(s.pos, s.yaw)
		var far := 0.0
		var off := 0.0
		for i in 240:
			s.step(1.0 / 60.0, Skier.Controls.new())
			cam.follow(s.view_pos, s.view_yaw, s.speed(), 1.0 / 60.0)
			far = maxf(far, cam.global_position.distance_to(s.view_pos))
			off = maxf(off, (-cam.global_basis.z).angle_to(s.view_pos + Vector3(0, 0.9, 0) - cam.global_position))
		print("Caméra en paroi à %.0f° : à %.1f m au plus, skieur à %.0f° de l'axe au plus" % [deg, far, rad_to_deg(off)])
		check(far < 20.0, "en paroi à %.0f°, la caméra reste près du skieur (%.0f m)" % [deg, far])
		check(rad_to_deg(off) < 32.0, "en paroi à %.0f°, le skieur reste dans le cadre (%.0f°)" % [deg, rad_to_deg(off)])
		cam.free()


## Volumes mobiles des remontées : la caméra n'y entre pas, n'en garde aucun mur fantôme, et le
## skieur arrêté est poussé sans se retrouver dedans.
func _passing() -> void:
	for label: String in ["Un siège", "Une cabine", "Un train"]:
		for v: float in [2.5, 6.0, 11.0]:
			for z: float in [-3.5, 0.0]:      # derrière lui, puis sur lui
				var half := {"Un siège": 0.5, "Une cabine": 1.2, "Un train": 6.2}[label] as float
				var s := _on(0.0, "damée", 0.0)
				var cam := ChaseCamera.new()
				add_child(cam)
				cam.setup(s.station)
				cam.skier = s
				cam.snap(s.pos, s.yaw)
				var before := Vector3.ZERO
				var inside := [0, 0]
				for i in 900:
					var x := -12.0 - half + v * (i / 60.0 - 1.0)
					s.solids = Solids.new()
					cam.solids = s.solids
					var b: Solids.Solid = null
					if i > 60 and x < 25.0 + half:
						b = s.solids.add_box(x, z, half * 2.0, 1.4, 0.0, 0.2, 3.4, label)
					s.step(1.0 / 60.0, Skier.Controls.new())
					cam.follow(s.view_pos, s.view_yaw, s.speed(), 1.0 / 60.0)
					if i == 60:
						before = cam.global_position - s.view_pos
					if b != null:
						inside[0] += int(label != ChaseCamera.SEAT and _holds(b, cam.global_position, 0.05))
						inside[1] += int(_holds(b, s.pos + Vector3.UP, -0.3))
				var drift := before.distance_to(cam.global_position - s.view_pos)
				print("%s à %.1f m/s, %s : caméra dedans %d, skieur dedans %d, vue revenue à %.2f m, skieur poussé de %.1f m" % [label, v, "sur lui" if z == 0.0 else "derrière",
						inside[0], inside[1], drift, Vector2(s.pos.x, s.pos.z).length()])
				check(inside[0] == 0, "%s : caméra dehors" % label)
				check(inside[1] == 0 and s.death_time < 0.0, "%s : skieur poussé, pas avalé" % label)
				check(z == 0.0 or drift < 0.5, "%s : aucun mur fantôme derrière lui (%.2f m)" % [label, drift])
				cam.free()


func _holds(s: Solids.Solid, p: Vector3, margin: float) -> bool:
	return p.y < s.top + margin and p.y > s.bottom - margin and Solids._overlap(s, Vector2(p.x, p.z), margin) != null


# ---------------------------------------------------------------- stations réelles

func _station(id: String) -> void:
	var w := World.build(id)
	add_child(w)
	var s := Skier.new()
	s.setup(w.station, w.snow, w.sky)
	s.village = w.village
	s.lifts = w.lifts
	s.props = w.props
	s.water = w.get("water")
	s.solids = w.solids
	if "seuls" in OS.get_cmdline_user_args():      # sans les anciens push_out : Solids suffit-il ?
		s.village = null
		s.lifts = null
	_real_turns(w, s)
	_every_solid(w, s)
	_every_building(w, s)
	_every_water(w, s)
	_arrivals(w, s)
	_border(w, s)
	w.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


## Sur de vraies pistes, bosses comprises : la touche tourne la course, le ski reste en contact.
func _real_turns(w: World, s: Skier) -> void:
	var got: Array[float] = []
	var air := 0
	var all := 0
	var hard: Solids = s.solids
	s.solids = null
	for r: Dictionary in w.activities.runs:
		var pts: Array = r.points
		var i := pts.size() / 2
		if i + 1 >= pts.size():
			continue
		var h: Vector2 = (pts[i + 1] - pts[i]).normalized()
		s.place(pts[i].x, pts[i].y, Vector3(h.x, 0, h.y))
		if s.water_kind != Skier.Wet.NONE:
			continue
		s.vel = (s.forward() - s.normal * s.forward().dot(s.normal)).normalized() * 70.0 / 3.6   # le long de la pente
		var c := Skier.Controls.new()
		c.tuck = 1.0
		_run(s, c, 0.3)
		c.steer = 1.0
		var turned := 0.0
		for f in 120:
			var a := atan2(s.vel.x, s.vel.z)
			s.step(1.0 / 120.0, c)
			turned += wrapf(a - atan2(s.vel.x, s.vel.z), -PI, PI)
			air += int(s.airborne)
			all += 1
		if s.fall_timer <= 0.0:
			got.append(rad_to_deg(turned))
	s.solids = hard
	got.sort()
	print("%s : %d pistes à 70 km/h, course tournée en 1 s : médiane %.0f°, pire dixième %.0f°, en l'air %.0f %%" % [w.station.id, got.size(), got[got.size() / 2], got[got.size() / 10], 100.0 * air / all])
	check(got[got.size() / 2] > 28.0, w.station.id + " : on tourne sur les vraies pistes")


## Chaque volume inscrit, des quatre côtés, à 30 et 100 km/h, au sol et en saut.
func _every_solid(w: World, s: Skier) -> void:
	var seen := {}
	for piste: Dictionary in w.station.doc.pistes:      # la forêt inscrit ses rochers et souches à la demande
		for line: Array in piste.lines:
			for q: Array in line:
				w.solids.near(q[0], q[1], 60.0)
	for list: Array in w.solids._cells.values():
		for o: Solids.Solid in list:
			seen[o] = true
	var a := OS.get_cmdline_user_args()
	var sample := int(a[1]) if a.size() > 1 else 150     # volumes essayés par sorte et par station
	var through := {}
	var tried := {}
	var full := {}
	var total := {}
	for o: Solids.Solid in seen:
		total[o.label] = int(total.get(o.label, 0)) + 1
	var rank := {}
	for o: Solids.Solid in seen:
		rank[o.label] = int(rank.get(o.label, 0)) + 1
		if int(rank[o.label]) % maxi(int(total[o.label]) / sample, 1) != 0:     # échantillon régulier de chaque sorte
			continue
		var size := maxf(o.half.x, o.half.y)
		for k in 4:
			var d := Vector3(cos(o.angle + k * PI / 2), 0, sin(o.angle + k * PI / 2))
			var start := Vector3(o.center.x, 0, o.center.y) + d * ((o.half.y if k % 2 and o.kind == Solids.Kind.BOX else o.half.x) + 3.0)
			for kmh: float in ([30.0, 100.0] if k % 2 == 0 else [60.0]):
				s.place(start.x, start.z, -d)
				if o.top < s.pos.y + 0.5 or o.bottom > s.pos.y + 0.5:
					continue
				if not s._roomy(s.pos):      # départ déjà pris dans un voisin : ce n'est pas un essai
					full[o.label] = int(full.get(o.label, 0)) + 1
					continue
				s.vel = -d * kmh / 3.6
				if k == 0:
					s.airborne = true
					s.pos.y += 0.6
					s.vel.y = 1.0
				tried[o.label] = int(tried.get(o.label, 0)) + 1
				var bad := false
				for i in int((minf(size * 2.0, 4.0) + 5.0) / (kmh / 3.6) * 120.0):
					var was := s.pos
					s.step(1.0 / 120.0, Skier.Controls.new())
					bad = bad or (was.distance_to(s.pos) < 3.0 and _inside(o, was, s.pos))
				if bad:
					through[o.label] = int(through.get(o.label, 0)) + 1
					if int(through[o.label]) <= 4:
						print("  traversé : %s en (%.1f, %.1f), %.2f × %.2f, haut %.2f, bas %.2f, sol %.2f, face %d à %.0f km/h, fini à %.1f m, %.2f m au-dessus du sol, chute %.1f, mort %.1f" % [o.label, o.center.x, o.center.y, o.half.x, o.half.y, o.top, o.bottom,
								w.station.height_at(o.center.x, o.center.y), k, kmh, Vector2(s.pos.x, s.pos.z).distance_to(o.center), s.pos.y - w.station.height_at(s.pos.x, s.pos.z), s.fall_timer, s.death_time])
	print("%s : %d volumes inscrits %s, essais %s, départs pris %s, traversés %s" % [w.station.id, seen.size(), total, tried, full, through])
	check(through.is_empty(), "%s : volumes traversés %s" % [w.station.id, through])


## Chaque bâtiment, sur ses deux façades, à 100 km/h contre les volumes visibles.
func _every_building(w: World, s: Skier) -> void:
	var tried := 0
	var flown := 0
	var through := 0
	var around := 0
	for b: Array in w.station.doc.buildings:
		var o := Vector3(b[0], 0, b[1])
		if w.village.push_out(w.station.ground(o.x, o.z), 0.0) == Vector3.ZERO:
			continue
		for way: float in [-1.0, 1.0]:
			var d := Vector3(-sin(float(b[4])), 0, cos(float(b[4]))) * way
			var p := o + d * (float(b[3]) * 0.5 + 2.5)
			if w.village.push_out(w.station.ground(p.x, p.z), 0.5) != Vector3.ZERO:
				continue
			s.place(p.x, p.z, -d)
			s.vel = -d * 28.0
			tried += 1
			var roof := w.station.height_at(o.x, o.z) + float(b[5])
			var over := false      # bâtiment en contrebas : on le survole vraiment
			var worst := 0.0       # profondeur atteinte dans un volume : contourner ou longer la maison ne compte pas
			var what := ""
			for i in 60:
				s.step(1.0 / 120.0, Skier.Controls.new())
				var h := w.solids.touch(s.pos, 0.05, Skier.HEIGHT if s.fall_timer <= 0.0 else 0.7)   # tombé, il est couché : un balcon bas passe au-dessus
				if h != null and h.push.length() > worst:
					worst = h.push.length()
					what = h.solid.label
				if absf((s.pos - o).dot(d)) < 0.3 and s.pos.y > roof:
					over = true
			flown += int(over)
			var past := not over and (s.pos - o).dot(d) < -float(b[3]) * 0.5
			var deep := worst > 0.25      # une marche frôlée ne compte pas
			through += int(deep)
			around += int(past and not deep)
			if deep:
				print("  profondeur %.2f m dans « %s »" % [worst, what])
				print("  façade traversée : (%.1f, %.1f), %.1f × %.1f, sens %.0f, derrière %s, dedans %s, arrivé à %s, %.1f m au-dessus du sol, chute %.1f, mort %.1f" % [o.x, o.z, b[2], b[3], way, past, deep, s.pos - o, s.pos.y - w.station.height_at(s.pos.x, s.pos.z), s.fall_timer, s.death_time])
	print("%s : %d façades à 100 km/h, %d traversées, %d survolées depuis plus haut, %d contournées" % [w.station.id, tried, through, flown, around])
	check(through == 0, "%s : façades traversées (%d sur %d)" % [w.station.id, through, tried])


## Chaque cours d'eau et chaque lac ouvert : on y tombe et l'on ressort au sec, sans boucle.
func _every_water(w: World, s: Skier) -> void:
	if s.water == null:
		return
	var tried := 0
	var dry := 0
	var again := 0
	var shown := 0
	var crossed := 0
	var seen := {}
	var saved := [0]
	var count := func() -> void: saved[0] += 1
	s.rescued.connect(count)
	for list: Array in w.water._cells.values():
		for o: Object in list:
			if seen.has(o):
				continue
			seen[o] = true
			var at := Vector2.INF
			if o is WaterReach:
				at = (o as WaterReach).center
			else:
				at = (o as WaterLake).rect.get_center()
			for k in 40:       # le centre du cercle englobant n'est pas toujours sur l'eau
				var q := at + Vector2.from_angle(k * 2.4) * k * 0.6
				if int(w.water.surface_at(q.x, q.y).kind) == Skier.Wet.OPEN:
					at = q
					break
			if int(w.water.surface_at(at.x, at.y).kind) != Skier.Wet.OPEN:
				continue
			tried += 1
			s.place(at.x, at.y, Vector3.FORWARD)
			s.vel = s.forward() * 4.0
			saved[0] = 0
			_run(s, Skier.Controls.new(), 4.5, 60)
			var ok: bool = saved[0] <= 1 and s.rescue <= 0.0 and s.water_kind != Skier.Wet.OPEN   # 0 : filet d'eau quitté sans y tomber
			if not ok and shown < 12:
				shown += 1
				print("  eau (%.0f, %.0f) : %d retours, eau %d, attente %.1f, pente %.2f, en l'air %s, vitesse %.1f" % [at.x, at.y, saved[0], s.water_kind, s.rescue, s.normal.y, s.airborne, s.speed()])
			dry += int(ok)
			crossed += int(ok and saved[0] == 0)
			var c := Skier.Controls.new()
			c.tuck = 1.0
			_run(s, c, 1.0, 60)
			again += int(saved[0] > 1 or s.rescue > 0.0)
	s.rescued.disconnect(count)
	print("%s : %d eaux libres, %d sorties au sec (dont %d sans tomber), %d rechutes aussitôt" % [w.station.id, tried, dry, crossed, again])
	check(dry >= tried * 0.99, "%s : on ressort de l'eau (%d sur %d)" % [w.station.id, dry, tried])
	check(again <= tried * 0.03, "%s : on ne retombe pas aussitôt (%d)" % [w.station.id, again])


## « Y aller » : tous les lieux, remontées et pistes du plan, plus une grille de points quelconques.
func _arrivals(w: World, s: Skier) -> void:
	var cam := ChaseCamera.new()
	add_child(cam)
	cam.setup(w.station)
	cam.village = w.village
	cam.lifts = w.lifts
	cam.solids = w.solids
	cam.skier = s
	var goals := []
	for p: Dictionary in w.station.doc.poi:
		goals.append([str(p.name), Vector3(p.x + 6.0, 0, p.z + 6.0), Vector3.ZERO, true])
	for l: Lift in w.lifts.lifts:
		for end: int in [0, -1]:
			var a := l.supports[end]
			var q := l.supports[1 if end == 0 else -2]
			var out := Vector3(a.x - q.x, 0, a.z - q.z).normalized()
			goals.append([l.title(), Vector3(a.x, 0, a.z) + out * (7.0 if end == 0 else 12.0), -out if end == 0 else out, true])
	for r: Dictionary in w.activities.runs:
		var h: Vector2 = (r.points[1] - r.points[0]).normalized()
		goals.append([str(r.name), Vector3(r.points[0].x, 0, r.points[0].y), Vector3(h.x, 0, h.y), true])
	for i in 8:
		for j in 8:
			goals.append(["grille", Vector3((i - 3.5) / 4.5 * w.station.half.x, 0, (j - 3.5) / 4.5 * w.station.half.y), Vector3.ZERO, false])
	var steep := 0
	var worst := 0.0
	var before := 0
	var blocked := 0
	var uphill := 0
	var sunk := 0
	var named := 0
	var slow := 0
	for g: Array in goals:
		var t0 := Time.get_ticks_usec()
		var to := cam.landing_spot(g[1], g[2])
		slow = maxi(slow, Time.get_ticks_usec() - t0)
		var p: Vector3 = to.pos
		var h: Vector3 = to.heading
		s.place(p.x, p.z, h)
		var n := w.station.normal_at(p.x, p.z, 6.0)
		var deg := rad_to_deg(acos(n.y))
		if g[3]:
			named += 1
			worst = maxf(worst, deg)
			before += int(w.station.normal_at(g[1].x, g[1].z, 6.0).y < cos(deg_to_rad(25.0)))
			steep += int(deg > 25.0)
			if deg > 25.0:
				print("  raide : %s, %.0f°, à %.0f m" % [g[0], deg, Vector2(p.x - g[1].x, p.z - g[1].z).length()])
		blocked += int(not s._roomy(p))
		uphill += int(deg > 8.0 and h.dot(Vector3(n.x, 0, n.z).normalized()) < 0.0)
		sunk += int(s.water_kind in [Skier.Wet.OPEN, Skier.Wet.THIN])
	print("%s : %d arrivées du plan et 64 de grille ; au-delà de 25° : %d (%d avant), pire %.0f° ; gênées %d, face à la montée %d, sur l'eau %d ; %.0f ms au pire" % [w.station.id, named, steep, before, worst, blocked, uphill, sunk, slow / 1000.0])
	check(steep <= 1, "%s : arrivée en pleine pente (%d)" % [w.station.id, steep])
	check(blocked == 0 and uphill == 0 and sunk == 0, "%s : arrivée dégagée, au sec, face à la descente" % w.station.id)
	cam.free()


## Lancé plein pot vers chaque bord : arrêté en douceur, jamais contre un mur invisible.
func _border(w: World, s: Skier) -> void:
	var jolt := 0.0
	var close := INF
	for k in 12:
		var d := Vector3([1, -1, 0, 0][k % 4], 0, [0, 0, 1, -1][k % 4])
		var side := Vector3(-d.z, 0, d.x) * (floorf(k / 4.0) - 1.0) * 900.0
		var at := side + d * ((w.station.half.x if d.x != 0.0 else w.station.half.y) - 330.0)
		s.place(at.x, at.z, d)
		s.vel = d * 22.0
		var was := s.vel
		for i in 1200:
			s.step(1.0 / 120.0, Skier.Controls.new())
			if s.fall_timer <= 0.0 and not s.airborne:
				jolt = maxf(jolt, (s.vel - was).length() * 120.0 if s.edge_near > 0.0 and s.rock < 0.1 and s.chatter < 0.1 else 0.0)
			was = s.vel
			close = minf(close, minf(w.station.half.x - absf(s.pos.x), w.station.half.y - absf(s.pos.z)))
	print("%s : bord de carte approché à %.0f m au plus près" % [w.station.id, close])
	check(close > 25.5, "%s : jamais bloqué net au bord (%.0f m)" % [w.station.id, close])
