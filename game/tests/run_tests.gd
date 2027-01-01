extends Node
## Tests du jeu : godot --headless --path game res://tests/run_tests.tscn [-- station,station…]
## Quitte avec le code 1 au moindre échec.

var failed := 0
var passed := 0
var _top := 0.0
var _last: Skier       ## fin de la dernière descente, pour all_runs
var _next := 0
var _falls := 0
var _missed := 0       ## portes laissées à plus de 18 m
var _climbs := 0       ## fois où le pilote a mis les peaux
var _still := 0.0      ## secondes sans avancer sur le tracé
var _hurdles := {}
var trace := false


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  ÉCHEC : ", what)


func _ready() -> void:
	Save.persistent = false
	Save.progress = {}
	GameInput.install()
	_test_save()
	_test_solids()
	_test_graphics()
	var a := OS.get_cmdline_user_args()
	var ids := StationData.list_ids()
	check(ids.size() == 30, "trente stations présentes (%d)" % ids.size())
	if not a.is_empty():
		ids.assign(Array(a[0].split(",")))
	for id in ids:
		await _test_station(id)
	print("%d vérifications réussies, %d échecs" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _test_save() -> void:
	check(Save.complete("essai", "pistes", "A"), "une nouveauté est signalée")
	check(not Save.complete("essai", "pistes", "A"), "pas deux fois la même nouveauté")
	var keep: String = Save.path
	Save.path = OS.get_temp_dir().path_join("essai_grand_domaine.json")
	Save.persistent = true
	Save.store()
	Save.progress = {}
	Save.load_file()
	check(Save.done("essai", "pistes", "A"), "la sauvegarde se relit")
	var f := FileAccess.open(Save.path, FileAccess.WRITE)
	f.store_string("{abîmé")
	f.close()
	Save.load_file()
	check(FileAccess.file_exists(Save.path + ".abime"), "un fichier abîmé est mis de côté")
	DirAccess.remove_absolute(Save.path + ".abime")
	Save.progress = {"reprise": {"station": "la_bresse", "x": 1000.0, "z": 500.0}, "la_bresse": {"repere": {"x": 10.0, "z": 20.0}, "traces": [[0, 0, 12, 4]], "records": {"saut": 1.2}}}
	Save.store()
	Save.load_file()
	Save.store()
	Save.load_file()   # la deuxième lecture ne décale plus rien
	check(absf(Save.progress.reprise.x - 552.56) < 0.01 and absf(Save.progress.reprise.z - 166.41) < 0.01, "la reprise suit la carte agrandie de La Bresse, une seule fois")
	check(Save.progress.la_bresse.traces[0].map(func(v: float) -> int: return int(v)) == [-447, -334, -435, -330] and absf(Save.progress.la_bresse.repere.x + 437.44) < 0.01, "traces et repère aussi")
	check(is_equal_approx(Save.progress.la_bresse.records.saut, 1.2), "les records restent")
	Save.persistent = false
	Save.path = keep
	Save.progress = {}


func _test_solids() -> void:
	var s := Solids.new()
	s.add_box(100, 50, 10, 4, PI / 6, 0, 3, "Un mur")
	s.add_round(-20, -7, 0.4, 0, 9, "Un pylône")
	var h := s.touch(Vector3(100, 0, 50))
	check(h != null and h.solid.label == "Un mur", "un mur arrête un corps placé dedans")
	check(h != null and s.touch(Vector3(100, 0, 50) + h.push * 1.01) == null, "la poussée sort du mur")
	check(s.touch(Vector3(100, 4, 50)) == null, "on passe au-dessus d'un volume bas")
	h = s.touch(Vector3(-20.6, 0, -7))
	check(h != null and h.normal.x < -0.9, "un pylône repousse vers l'extérieur")
	check(s.touch(Vector3(-22, 0, -7)) == null, "on passe à côté d'un pylône")
	check(s.blocks(Vector3(-20, 5, -7), 0.3) and not s.blocks(Vector3(-20, 12, -7), 0.3), "la caméra voit la hauteur des volumes")


func _test_graphics() -> void:
	var keep: Dictionary = Save.settings.duplicate(true)
	Graphics.preset(1)
	check(Graphics.values().shadows == 1, "la qualité générale fixe les ombres")
	Graphics.put("shadows", 3)
	check(Graphics.values().shadows == 3 and Save.settings.graphics.has("shadows"), "un réglage détaillé prend le dessus")
	Graphics.put("shadows", 1)
	check(not Save.settings.graphics.has("shadows"), "revenir au préréglage retire l'exception")
	Save.settings = keep


func _test_station(id: String) -> void:
	var t0 := Time.get_ticks_msec()
	var w := World.build(id)
	var ms := Time.get_ticks_msec() - t0
	check(w != null, id + " se charge")
	if w == null:
		return
	add_child(w)
	var d := w.station
	_hurdles = {}
	check(d.heights.size() == d.cols * d.rows, id + " : grille de relief complète")
	var finite := true
	for i in range(0, d.heights.size(), 997):
		finite = finite and is_finite(d.heights[i])
	check(finite, id + " : aucune altitude invalide")
	var spawn := w.spawn()
	check(d.inside(spawn.x, spawn.z, 100.0) and d.piste_distance(spawn.x, spawn.z) > 0.0, id + " : départ sur une piste")

	_test_lifts(w)
	var murs := PackedStringArray()
	for p: Dictionary in d.doc.pistes:
		for l: Array in p.lines:
			for q: Array in l:
				if w.village.push_out(Vector3(q[0], 0, q[1]), 1.0) != Vector3.ZERO and p.name not in murs:
					murs.append(p.name)
	check(murs.is_empty(), "%s : mur ou engin sur l'axe de : %s" % [id, ", ".join(murs)])
	_test_panneaux(w)
	var ok := 0
	var tried := 0
	var stuck := PackedStringArray()
	var step := maxi(1, w.activities.runs.size() / 8)
	for i in range(0, w.activities.runs.size(), step):
		tried += 1
		if _descend(w, w.activities.runs[i]):
			ok += 1
		else:
			stuck.append(w.activities.runs[i].name)
	check(_top < 32.0, "%s : vitesse maximale %.0f km/h" % [id, _top * 3.6])
	check(ok == tried, "%s : pistes non terminées par le pilote automatique : %s" % [id, ", ".join(stuck)])
	_test_physics(w)
	_test_snow(w)
	WaterTest.new().run(w, check)
	print("%s : chargée en %d ms, %d pistes descendues sur %d essayées" % [id, ms, ok, tried])
	w.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


## Aucun panneau sur la zone damée, ni dans la largeur d'une piste, quelle qu'elle soit.
## Largeur moyenne d'une surface dessinée par OSM : elle ne dit rien du bord, la zone damée suffit alors.
func _test_panneaux(w: World) -> void:
	var d := w.station
	var fautifs := PackedStringArray()
	for s: Dictionary in w.props.panneaux:
		var q: Vector2 = s.p
		if d.piste_distance(q.x, q.y) > 0.0:
			fautifs.append("%s (zone damée)" % s.nom)
		for p: Dictionary in d.doc.pistes:
			var demi := float(p.get("width_m", 24.0)) * 0.5
			if p.get("width_source", "") == "osm_surface":
				demi = minf(demi, 6.0)
			for l: Array in p.lines:
				for i in l.size() - 1:
					var a := Vector2(l[i][0], l[i][1])
					var e := Geometry2D.get_closest_point_to_segment(q, a, Vector2(l[i + 1][0], l[i + 1][1])).distance_to(q)
					if e < demi:
						fautifs.append("%s (à %.0f m de l'axe de %s, demi-largeur %.0f)" % [s.nom, e, p.name, demi])
						break
	check(fautifs.is_empty(), "%s : %d panneaux sur une piste : %s" % [d.id, fautifs.size(), ", ".join(fautifs.slice(0, 12))])
	print("%s : %d panneaux vérifiés" % [d.id, w.props.panneaux.size()])


func _skier(w: World) -> Skier:
	var s := Skier.new()
	s.setup(w.station, w.snow)
	s.village = w.village
	s.lifts = w.lifts
	s.props = w.props
	s.solids = w.solids
	s.water = w.water
	return s


## Pilote automatique : suit l'axe de la piste en voyant les obstacles, comme un joueur, et
## vérifie que le jeu valide la piste. Une porte dépassée n'est pas remontée : elle est manquée.
func _descend(w: World, run: Dictionary) -> bool:
	var s := _skier(w)
	_last = s
	_falls = 0
	_missed = 0
	_climbs = 0
	_still = 0.0
	_next = 0
	s.crashed.connect(func(_why: String) -> void: _falls += 1)
	var c := Skier.Controls.new()
	var pts: Array = run.points
	if pts.size() < 2:
		return true
	var way := _route(w, run)
	var from := way[0]
	var h := way[1] - from
	s.place(from.x, from.y, Vector3(h.x, 0, h.y))
	var at := 0
	var gate_at := _nearest(way, pts[0], 0, way.size())
	var limit := 60.0 + float(run.info.length_m) / 2.5
	var t := 0.0
	while t < limit:
		var here := Vector2(s.pos.x, s.pos.z)
		while _next < pts.size() and (here.distance_to(pts[_next]) < 18.0 or (_next < pts.size() - 1 and at > gate_at + 5)):
			_missed += int(here.distance_to(pts[_next]) >= 18.0)
			_next += 1
			if _next < pts.size():
				gate_at = _nearest(way, pts[_next], gate_at, gate_at + 30)
		if _next >= pts.size():
			break
		var was := at
		at = _nearest(way, here, at, at + 8)
		_still = 0.0 if at > was else _still + 1.0 / 30.0
		var v := s.speed()
		var aim := way[mini(at + 2 + int(v * 0.25), way.size() - 1)]
		var far := way[mini(at + 9, way.size() - 1)]
		var to := aim - here
		var off := wrapf(s.yaw - atan2(-to.x, -to.y), -PI, PI)
		var bend := absf((way[mini(at + 1, way.size() - 1)] - way[maxi(at - 1, 0)]).angle_to(far - aim)) if far != aim else 0.0
		var pace := 11.0 - 4.0 * minf(bend, 1.0) - 4.0 * smoothstep(3.0, 10.0, here.distance_to(way[at])) - 3.0 * smoothstep(0.85, 0.65, s.normal.y)
		c.steer = clampf(off * 2.2, -1.0, 1.0)
		c.tuck = 0.8 if v < pace - 2.0 and absf(off) < 0.8 else 0.0
		c.brake = 1.0 if v > pace + 1.0 or (absf(off) > 1.0 and v > 6.0) else 0.0
		_skins(w, s, way, at)
		s.step(1.0 / 30.0, c)
		w.activities.update(1.0 / 30.0, s, false)
		if trace and int(t * 30.0) % 30 == 0:
			print("%4.0f s porte %d à %.0f m en (%.0f, %.0f) %.1f m/s voulu %.1f, tracé à %.1f m, écart %.2f pousse %.1f frein %.0f pente %.2f normale %.2f chute %.1f" % [t, _next,
				here.distance_to(pts[_next]), s.pos.x, s.pos.z, v, pace, here.distance_to(way[at]), off, c.tuck, c.brake, s.vel.y / maxf(v, 0.1), s.normal.y, s.fall_timer])
		_top = maxf(_top, s.top_speed)
		if not s.pos.is_finite():
			return false
		t += 1.0 / 30.0
	return Save.done(w.station.id, "pistes", run.key)


## Arrêté sous une contre-pente, le pilote met ses peaux, aux mêmes conditions que le joueur (main.toggle_skins),
## et les enlève dès que ça redescend : les portes passées avec les peaux ne comptent pas.
func _skins(w: World, s: Skier, way: PackedVector2Array, at: int) -> void:
	if s.airborne or s.speed() > 4.0:
		return
	var here := s.pos.y
	if s.mode == Skier.Mode.PEAUX:
		var q := way[mini(at + 3, way.size() - 1)]
		if w.station.height_at(q.x, q.y) < here - 0.3:
			s.mode = Skier.Mode.GLISSE
		return
	if _still < 5.0:
		return
	for i in range(at, mini(at + 7, way.size())):
		if w.station.height_at(way[i].x, way[i].y) > here + 3.0:
			s.mode = Skier.Mode.PEAUX
			_climbs += 1
			return


func _nearest(way: PackedVector2Array, p: Vector2, from: int, to: int) -> int:
	var best := from
	for i in range(from, mini(to, way.size())):
		if way[i].distance_squared_to(p) < way[best].distance_squared_to(p):
			best = i
	return best


## Tracé tous les 4 m : l'axe de la piste, décalé de 28 m au plus pour laisser murs et troncs de côté.
func _route(w: World, run: Dictionary) -> PackedVector2Array:
	var axis := PackedVector2Array()
	var walked := 0.0
	var line: Array = run.info.lines[0]
	for i in line.size() - 1:
		var a := Vector2(line[i][0], line[i][1])
		var b := Vector2(line[i + 1][0], line[i + 1][1])
		while walked < a.distance_to(b):
			axis.append(a.move_toward(b, walked))
			walked += 4.0
		walked -= a.distance_to(b)
	axis.append(Vector2(line[-1][0], line[-1][1]))
	const SIDE := 14
	var cost := PackedFloat32Array()
	cost.resize(SIDE * 2 + 1)
	var back: Array[PackedInt32Array] = []
	var spots: Array[PackedVector2Array] = []
	for i in axis.size():
		var dir := (axis[mini(i + 2, axis.size() - 1)] - axis[maxi(i - 2, 0)]).normalized()
		var row := PackedVector2Array()
		var links := PackedInt32Array()
		var sums := PackedFloat32Array()
		for k in range(-SIDE, SIDE + 1):
			var q := axis[i] + dir.orthogonal() * k * 2.0
			var best := 0
			var low := INF
			for m in range(maxi(k - 2, -SIDE), mini(k + 2, SIDE) + 1):
				var sum := cost[m + SIDE] + 3.0 * (k - m) * (k - m)
				if i > 0 and absi(k) + absi(m) > 0:
					sum += _hurdle(w, (q + spots[i - 1][m + SIDE]) * 0.5) * 0.5
				if sum < low:
					low = sum
					best = m + SIDE
			row.append(q)
			links.append(best)
			sums.append(low + 0.15 * k * k + _hurdle(w, q))
		spots.append(row)
		back.append(links)
		cost = sums
	var at := 0
	for k in cost.size():
		if cost[k] < cost[at]:
			at = k
	var way := PackedVector2Array()
	way.resize(axis.size())
	for i in range(axis.size() - 1, -1, -1):
		way[i] = spots[i][at]
		at = back[i][at]
	return way


func _hurdle(w: World, q: Vector2) -> float:
	var cell := Vector2i(q.round())
	if _hurdles.has(cell):
		return _hurdles[cell]
	var p := Vector3(q.x, 0, q.y)
	var out := 0.0
	if not w.station.inside(q.x, q.y, 1.0) or w.village.push_out(p, 0.9) != Vector3.ZERO or w.lifts.push_out(p, 0.9) != Vector3.ZERO:
		out = 4000.0
	elif w.village.push_out(p, 2.5) != Vector3.ZERO or w.lifts.push_out(p, 2.5) != Vector3.ZERO:
		out = 60.0
	for t: Vector3 in w.station.trees_near(q.x, q.y):
		var gap := Vector2(q.x - t.x, q.y - t.y).length() - t.z
		out = maxf(out, 1500.0 if gap < 0.8 else (40.0 if gap < 2.2 else 0.0))
	if w.station.normal_at(q.x, q.y).y < 0.65:   # plus de 49° : on ne longe pas une falaise pour contourner un mur
		out = maxf(out, 300.0)
	_hurdles[cell] = out
	return out


func _test_lifts(w: World) -> void:
	var bad := PackedStringArray()
	for l in w.lifts.lifts:
		var fine := l.length > 20.0 and l.top.y > l.bottom.y - 400.0
		for i in 21:
			var p := l.at(l.length * i / 20.0).origin
			fine = fine and p.is_finite() and p.y > w.station.height_at(p.x, p.z) - 3.0
		if not fine and l.kind != "funiculaire":
			bad.append(l.title())
	check(bad.is_empty(), "%s : remontées sous le relief : %s" % [w.station.id, ", ".join(bad)])


## Neige : plages annoncées, vent, soleil, damage, passages et mémoire des traces.
func _test_snow(w: World) -> void:
	var f := w.snow
	var d := w.station
	var ok := true
	var open: Array[Vector2] = []
	for i in 400:
		var p := Vector2(randf_range(-0.9, 0.9) * d.half.x, randf_range(-0.9, 0.9) * d.half.y)
		var s := f.sample(p.x, p.y)
		ok = ok and s.depth >= 0.0 and s.depth <= 1.2 and s.hardness >= 0.0 and s.hardness <= 1.0
		ok = ok and s.wet >= 0.0 and s.wet <= 1.0 and s.support >= 0.0 and s.support <= 1.0 and s.sink() <= 0.7
		var r := f.relief_at(p.x, p.y)
		ok = ok and r > -0.05 and r < 1.7   # crêtes rocheuses comprises
		if not s.piste and d.trees_near(p.x, p.y).is_empty():
			open.append(p)
	check(ok, d.id + " : neige dans les plages annoncées")
	# Vent fort : le versant sous le vent se charge plus que le versant au vent.
	w.sky.set_weather(SkyCycle.Weather.VENT, true)
	f.loose = 0.4
	f.evolve(6.0)
	var lee := 0.0
	var windward := 0.0
	var nl := 0
	var nw := 0
	for p in open:
		var n := d.normal_at(p.x, p.y, d.cell)
		var a := Vector2(n.x, n.z).dot(f.drift.normalized())
		if n.y < 0.80 or absf(a) < 0.12:
			continue
		if a > 0.0:
			lee += f.sample(p.x, p.y).depth
			nl += 1
		else:
			windward += f.sample(p.x, p.y).depth
			nw += 1
	if nl > 5 and nw > 5:
		check(lee / nl > windward / nw + 0.03, d.id + " : le vent charge les versants abrités")
	# Chute : la profondeur monte, la croûte disparaît.
	w.sky.set_weather(SkyCycle.Weather.TEMPETE, true)
	var before := f.loose
	f.evolve(4.0)
	check(f.loose > before + 0.1 and f.piste_loose > 0.2, d.id + " : la tempête apporte de la neige")
	# Traces : tassement, puis recouvrement, et mémoire après rechargement.
	w.tracks.cut()
	var at := open[0] if not open.is_empty() else Vector2.ZERO
	for i in 40:
		f.carve(Vector3(at.x + i * 0.5, 0, at.y), Vector3(0, 0, 1), 0.3, 0.1, false)
	w.tracks.cut()
	var packed := f.sample(at.x + 5.0, at.y).packed
	check(packed > 0.2, d.id + " : un passage tasse la neige")
	f.evolve(4.0)
	check(f.sample(at.x + 5.0, at.y).packed < packed, d.id + " : la neige recouvre le passage")
	var again := Tracks.new()
	again.setup(d)
	check(again.lines().size() == w.tracks.lines().size() and not again.lines().is_empty(), d.id + " : les traces survivent au rechargement")
	again.free()
	w.sky.set_weather(SkyCycle.Weather.CLAIR, true)


func _test_physics(w: World) -> void:
	var id := w.station.id
	var s := _skier(w)
	var c := Skier.Controls.new()
	var p := w.spawn()
	s.place(p.x, p.z, w.spawn_heading())
	c.tuck = 1.0
	for i in 240:
		s.step(1.0 / 60.0, c)
	check(s.speed() > 3.0, id + " : on avance en poussant")
	check(s.speed() < 45.0, id + " : la vitesse reste raisonnable")
	c.tuck = 0.0
	c.brake = 1.0
	for i in 600:
		s.step(1.0 / 60.0, c)
	check(s.speed() < 1.0, id + " : le frein arrête le skieur (%.1f m/s)" % s.speed())
	# Tout schuss sur la pente la plus raide trouvée : on reste sous 160 km/h, sauts de barre compris.
	var steep := p
	for r in w.activities.runs:
		for q: Vector2 in r.points:
			if w.station.normal_at(q.x, q.y).y < w.station.normal_at(steep.x, steep.z).y:
				steep = Vector3(q.x, 0, q.y)
	var z := _skier(w)
	var n := w.station.normal_at(steep.x, steep.z)
	z.place(steep.x, steep.z, Vector3(n.x, 0, n.z))
	var full := Skier.Controls.new()
	full.tuck = 1.0
	for i in 1500:
		z.step(1.0 / 60.0, full)
	check(z.top_speed < 44.0, "%s : schuss à %.0f km/h" % [id, z.top_speed * 3.6])
	print("  schuss maximal : %.0f km/h" % (z.top_speed * 3.6))
	# Même trajectoire à 30 et 120 images par seconde, à peu de chose près.
	var ends: Array[Vector3] = []
	for fps: int in [30, 120]:
		var q := _skier(w)
		var k := Skier.Controls.new()
		k.tuck = 0.6
		q.place(p.x, p.z, w.spawn_heading())
		for i in fps * 4:
			q.step(1.0 / fps, k)
		ends.append(q.pos)
	check(ends[0].distance_to(ends[1]) < 2.0, "%s : physique indépendante du nombre d'images (%.2f m)" % [id, ends[0].distance_to(ends[1])])
	# Bord du monde
	s.place(w.station.half.x - 30.0, 0.0, Vector3.RIGHT)
	s.vel = Vector3(30, 0, 0)
	for i in 900:
		s.step(1.0 / 60.0, Skier.Controls.new())
	check(w.station.inside(s.pos.x, s.pos.z), id + " : on ne sort pas du monde")
