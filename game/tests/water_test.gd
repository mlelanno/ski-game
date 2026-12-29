class_name WaterTest
extends RefCounted
## Contrôles de l'eau et de la glace, appelés par run_tests.gd avec un monde chargé.
## `check` : fonction (condition, message).

var _notes: Array = []


func run(world: World, check: Callable) -> void:
	var water := world.water
	var id := world.station.id
	if not FileAccess.file_exists("%s/%s/water.json" % [StationData.ROOT, id]):
		check.call(water.lakes.is_empty() and water.surface_at(0, 0).kind == Water.Kind.NONE, "%s : sans water.json, le jeu continue sans eau" % id)
		return
	var again := Water.new()
	var t0 := Time.get_ticks_usec()
	again.setup(world.station, world.sky, world.snow, world.terrain)
	print("  eau : %d lacs, %d fenêtres, %d chutes, préparée en %d ms" % [again.lakes.size(), again.reaches.size(), again.falls.size(), (Time.get_ticks_usec() - t0) / 1000])
	again.free()
	water.touched.connect(func(kind: int, strength: float, _pos: Vector3) -> void: _notes.append(Vector2(kind, strength)))
	_pistes(world, check, id)
	_lakes(water, check, id)
	_streams(water, check, id)


## Une piste réelle reste skiable, même là où elle croise un ruisseau ou un lac.
func _pistes(world: World, check: Callable, id: String) -> void:
	var wet := 0
	for p: Dictionary in world.station.doc.pistes:
		for l: Array in p.lines:
			for i in l.size() - 1:
				var a := Vector2(l[i][0], l[i][1])
				var b := Vector2(l[i + 1][0], l[i + 1][1])
				for k in ceili(a.distance_to(b) / 3.0):
					var q := a.move_toward(b, k * 3.0)
					wet += int(world.water.surface_at(q.x, q.y).kind != Water.Kind.NONE)
	check.call(wet == 0, "%s : aucune piste coupée par l'eau (%d points)" % [id, wet])


## Premier point du lac dont la surface est `kind`, loin des bords.
func _find(water: Water, kind: Water.Kind) -> Vector3:
	for l in water.lakes:
		for j in range(0, l.h):
			for i in range(0, l.w):
				var p := l._at(i, j)
				if l.data[(j * l.w + i) * 3] > (9.0 if kind == Water.Kind.ICE else 1.5):
					var s := water.surface_at(p.x, p.y)
					if s.kind == kind and s.lake == l:
						return Vector3(p.x, s.height, p.y)
	return Vector3.INF


func _lakes(water: Water, check: Callable, id: String) -> void:
	var high := 0
	for l in water.lakes:
		for k in l.w * l.h:
			if l.data[k * 3] > 3.0 and l.data[k * 3 + 2] < 0.5:
				var p := l._at(k % l.w, k / l.w)
				high += int(water.station.height_at(p.x, p.y) > l.level + 2.5)
	check.call(high == 0, "%s : pas de glace sous un fond découvert (%d points)" % [id, high])
	var at := _find(water, Water.Kind.ICE)
	if at == Vector3.INF:
		return
	var s := water.surface_at(at.x, at.z)
	check.call(s.thickness > 0.2 and s.depth == 0.0 and s.snow >= 0.0 and s.snow <= 1.0, "%s : glace épaisse décrite" % id)
	_notes.clear()
	water.touch(at, Vector3(8, 0, 0), 1.0)
	check.call(_notes.is_empty(), "%s : glisser ne fend pas la glace" % id)
	water._last_crack = -1000
	water.touch(at, Vector3(8, -4, 0), 2.6)
	check.call(_notes.size() == 1 and _notes[0].x == Water.Kind.ICE and _notes[0].y > 0.0 and _notes[0].y <= 1.0, "%s : la réception fend la glace" % id)
	check.call(water.fx._cracks.size() == 1, "%s : la fissure reste" % id)
	var thin := _find(water, Water.Kind.THIN)
	if thin == Vector3.INF:
		return
	_notes.clear()
	for i in 8:
		water._last_touch = Time.get_ticks_msec() - 50
		water._on_thin(water.surface_at(thin.x, thin.z), thin, Vector2(thin.x, thin.z), 0.0, 4.0, 0.05, Time.get_ticks_msec())
	for i in 90:
		water.advance(1.0 / 60.0, thin)
	check.call(water.surface_at(thin.x, thin.z).kind == Water.Kind.OPEN, "%s : la glace mince cède" % id)
	check.call(not water.fx.floes.is_empty() and _notes.any(func(n: Vector2) -> bool: return n.x == Water.Kind.OPEN), "%s : plaques et signal à la rupture" % id)
	var bank := water.bank_near(thin.x, thin.z)
	check.call(water.surface_at(bank.x, bank.z).kind in [Water.Kind.NONE, Water.Kind.ICE], "%s : la berge est sûre pour le joueur" % id)


func _streams(water: Water, check: Callable, id: String) -> void:
	var bad := 0
	var deep := 0
	var wide := 0
	var adrift := 0
	for r in water.reaches:
		r.profile(water.station)
		for i in r.left.size():
			wide += int(r.left[i] + r.right[i] > r.width * 1.25)
			adrift += int(r.y[i] > water.station.height_at(r.axis[i].x, r.axis[i].y))
		for i in range(1, r.y.size()):
			bad += int(r.y[i] > r.y[i - 1] + 0.35)
			deep += int(absf(r.y[i] - water.station.height_at(r.axis[i].x, r.axis[i].y)) > 8.0)
	check.call(bad == 0 and deep == 0, "%s : l'eau descend et suit le relief (%d, %d)" % [id, bad, deep])
	check.call(wide == 0, "%s : largeur des torrents fidèle aux données (%d points)" % [id, wide])
	for l in water.lakes:
		var rim := 0
		var low := 0
		for k in l.w * l.h:
			if l.data[k * 3] < 0.0 and l.data[k * 3] > -l.px * 1.5:
				var p := l._at(k % l.w, k / l.w)
				rim += 1
				low += int(l.level > water.station.height_at(p.x, p.y) + 0.5)
		adrift += int(low > rim * 0.08)
	check.call(adrift == 0, "%s : aucune eau ne flotte au-dessus du sol (%d)" % [id, adrift])
	if water.reaches.is_empty():
		return
	var r := water.reaches[0]
	var m := r.axis.size() / 2
	var s := water.surface_at(r.axis[m].x, r.axis[m].y)
	check.call(s.kind == Water.Kind.OPEN and s.flow.length() > 0.1 and s.depth > 0.0, "%s : torrent ouvert, avec courant et fond" % id)
	_notes.clear()
	var at := Vector3(r.axis[m].x, s.height, r.axis[m].y)
	water.fx.add_floe(at + Vector3(0.5, 0, 0), 0.4, null, r)
	var was: Vector2 = water.fx.floes[-1].v
	water._last_note = -1000
	water.touch(at, Vector3(9, 0, 0), 1.0)
	check.call(_notes.size() == 1 and _notes[0].x == Water.Kind.OPEN, "%s : l'eau répond au contact" % id)
	check.call(water.fx.floes[-1].v != was, "%s : le passage pousse les plaques" % id)
	check.call(water.surface_at(water.bank_near(at.x, at.z).x, water.bank_near(at.x, at.z).z).kind != Water.Kind.OPEN, "%s : retour sur la berge" % id)
