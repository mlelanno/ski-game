extends Node
## Tests du jeu : godot --headless --path game res://tests/run_tests.tscn [-- station,station…]
## Quitte avec le code 1 au moindre échec.

var failed := 0
var passed := 0
var _top := 0.0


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
	var a := OS.get_cmdline_user_args()
	var ids := StationData.list_ids()
	check(ids.size() == 6, "six stations présentes")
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
	Save.persistent = false
	Save.path = keep
	Save.progress = {}


func _test_station(id: String) -> void:
	var t0 := Time.get_ticks_msec()
	var w := World.build(id)
	var ms := Time.get_ticks_msec() - t0
	check(w != null, id + " se charge")
	if w == null:
		return
	add_child(w)
	var d := w.station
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
	s.setup(w.station)
	s.village = w.village
	s.props = w.props
	return s


## Pilote automatique : suit la piste point par point et vérifie qu'elle est validée.
func _descend(w: World, run: Dictionary) -> bool:
	var s := _skier(w)
	var c := Skier.Controls.new()
	var line: Array = run.info.lines[0]
	var from := Vector2(line[0][0], line[0][1])
	var pts: Array = run.points
	if pts.size() < 2:
		return true
	var h: Vector2 = pts[0] - from
	s.place(from.x, from.y, Vector3(h.x, 0, h.y))
	var next := 0
	var limit := 60.0 + float(run.info.length_m) / 2.5
	var t := 0.0
	while t < limit and next < pts.size():
		var here := Vector2(s.pos.x, s.pos.z)
		while next < pts.size() and here.distance_to(pts[next]) < 18.0:
			next += 1
		if next >= pts.size():
			break
		var to: Vector2 = pts[next] - here
		var off := wrapf(s.yaw - atan2(-to.x, -to.y), -PI, PI)
		c.steer = clampf(off * 2.2, -1.0, 1.0)
		c.tuck = 0.8 if s.speed() < 9.0 and absf(off) < 0.8 else 0.0
		c.brake = 1.0 if s.speed() > 12.0 or absf(off) > 1.0 else 0.0
		s.step(1.0 / 30.0, c)
		w.activities.update(1.0 / 30.0, s, false)
		_top = maxf(_top, s.top_speed)
		if not s.pos.is_finite():
			return false
		t += 1.0 / 30.0
	return Save.done(w.station.id, "pistes", run.key)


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
		ok = ok and r > -0.05 and r < 0.9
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
