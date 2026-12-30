extends Node
## Routes : godot --headless --path game res://tests/v31_routes.tscn -- [station,…] [minutes]
## La carrosserie entière (longueur × largeur, orientée) contre tous les volumes durs, l'écart à la voie, les autres voitures,
## les gens, la hauteur des roues.

const SIX := "tignes_val_disere,zermatt,jackson_hole,poiana_brasov,niseko,markstein"
const PAS := 1.0 / 30.0
var _fautes := 0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	for id: String in (a[0] if a.size() > 0 else SIX).split(","):
		seed(5)
		var w := World.build(id)
		if w == null:
			_verifie(false, "%s absente" % id)
			continue
		add_child(w)
		w.sky.hour = 11.0
		w.sky.apply()
		_station(w, float(a[1]) if a.size() > 1 else 10.0)
		remove_child(w)
		w.free()
	print("V31 ROUTES : %s" % ("OK" if _fautes == 0 else "%d fautes" % _fautes))
	get_tree().quit(mini(_fautes, 1))


func _verifie(vrai: bool, quoi: String) -> void:
	print(("  ok     " if vrai else "  FAUTE  ") + quoi)
	_fautes += int(not vrai)


## Les lieux les plus bâtis au bord d'une route, à 500 m au moins l'un de l'autre.
func _lieux(w: World, combien: int) -> Array[Vector3]:
	var notes := {}
	for x: Dictionary in w.trafic._troncons:
		if x.auto and x.long > 30.0:
			for p: Vector2 in [x.pts[0], x.pts[-1]]:
				var c := Vector2i((p / 128.0).floor())
				notes[c] = float(notes.get(c, 0.0)) + minf(x.long, 150.0)
	for b: Array in w.station.doc.buildings:
		var c := Vector2i((Vector2(b[0], b[1]) / 128.0).floor())
		if notes.has(c):
			notes[c] += 25.0
	var cles := notes.keys()
	cles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return notes[a] > notes[b])
	var r: Array[Vector3] = []
	for c: Vector2i in cles:
		var p := (Vector2(c) + Vector2(0.5, 0.5)) * 128.0
		if r.size() < combien and r.all(func(o: Vector3) -> bool: return Vector2(o.x, o.z).distance_to(p) > 500.0):
			r.append(w.station.ground(p.x, p.y))
	return r


static func _caisse(nom: String, xf: Transform3D, marge := 0.0) -> PackedVector2Array:
	var d: Array = Volumes.DURS[nom][1][0]
	var r := PackedVector2Array()
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var q := xf * Vector3(s.x * (d[2] * 0.5 + marge), 0, s.y * (d[3] * 0.5 + marge))
		r.append(Vector2(q.x, q.z))
	return r


## Nom du premier volume qui entre dans la carrosserie, ou "".
func _dans(w: World, nom: String, xf: Transform3D, sauf := []) -> String:
	var c := _caisse(nom, xf)
	var haut: float = Volumes.DURS[nom][1][-1][5]
	for s in w.solids.near(xf.origin.x, xf.origin.z, 4.0):
		if s.top < xf.origin.y + 0.3 or s.bottom > xf.origin.y + haut or s.label == "Quelqu'un" or sauf.has(s):
			continue
		if not Geometry2D.intersect_polygons(c, Volumes.contour(Volumes.solide(s))).is_empty():
			return s.label
	return ""


func _station(w: World, minutes: float) -> void:
	var t := w.trafic
	print(w.station.id)
	if t._troncons.is_empty():
		print("  sans route")
		return
	var lieux := _lieux(w, 6)
	var garees := 0
	for g in t.garees:                       # les volumes d'une voiture garée sont les siens
		var nom := _modele(w, g)
		var siens := w.solids.near(g.origin.x, g.origin.z, 1.0).filter(func(s: Solids.Solid) -> bool: return s.label in ["Une voiture", "Une navette"] and s.center.distance_to(Vector2(g.origin.x, g.origin.z)) < 1.0)
		garees += int(nom != "" and _dans(w, nom, g, siens) != "")
	var releves := 0
	var murs := {}
	var ecart := 0.0
	var large := 0
	var autos := 0
	var gens := 0
	var fond := 0.0
	var vus := {}
	var us := 0
	var pire := 0
	var arrivee := 0
	var bouge := 0
	var n := int(minutes * 60.0 / PAS)
	for i in n:
		var o := lieux[i * lieux.size() / n]
		w.foule.advance(PAS, o)
		var t0 := Time.get_ticks_usec()
		t.advance(PAS, o)
		t0 = Time.get_ticks_usec() - t0
		if i > 0 and t0 > arrivee:
			arrivee = t0
		if i == 0:
			print("  entrée en station : %d ms" % (t0 / 1000))
			continue
		us += t0
		if i * lieux.size() % n > lieux.size() * 30:
			pire = maxi(pire, t0)
		if i % 3 > 0:
			continue
		for k in t.voitures.size():
			var a := t.voitures[k]
			var nom := String(a.nom)
			vus[a] = true
			releves += 1
			bouge += int(a.v > 0.3)
			var quoi := _dans(w, nom, a.xf, t._corps)
			if quoi:
				murs[quoi] = murs.get(quoi, 0) + 1
				_detail(i, quoi, a, "")
			var d := INF
			for s in 15:                      # la voie la plus proche du milieu de la voiture
				var ici := t._voie(a.t, a.sens, a.s - s * 0.5)
				d = minf(d, absf((a.p - ici[0]).cross(ici[1])) if a.p.distance_to(ici[0]) < 1.0 else a.p.distance_to(ici[0]))
			if a.s > 7.0:
				ecart = maxf(ecart, d)
				large += int(d > 0.8)
				if d > 0.8:
					_detail(i, "écart", a, "%.2f m" % d)
			var c := _caisse(nom, a.xf)
			for l in range(k + 1, t.voitures.size()):
				var b := t.voitures[l]
				if b.p.distance_to(a.p) < 8.0 and absf(b.xf.origin.y - a.xf.origin.y) < 2.0 and not Geometry2D.intersect_polygons(c, _caisse(String(b.nom), b.xf)).is_empty():
					autos += 1
					_detail(i, "voitures", a, "%s v %.1f, s %.1f, cap %.2f, carrefours tenus %s / %s, à l'arrêt %.1f, libre %.1f" % [b.nom, b.v, b.s, a.cap.dot(b.cap), t._prises.keys().filter(func(n: int) -> bool: return t._prises[n] == a), t._prises.keys().filter(func(n: int) -> bool: return t._prises[n] == b), b.arret, a.libre])
			for p in w.foule._tous():
				if a.v > 0.3 and p.s.pos.distance_to(a.xf.origin) < 4.0 and Geometry2D.is_point_in_polygon(Vector2(p.s.pos.x, p.s.pos.z), c):
					gens += 1
					var g: Vector3 = a.xf.affine_inverse() * p.s.pos
					_detail(i, "gens", a, "à %.1f de côté, %.1f devant, v %.1f, cap %.2f, vu %s, libre %.1f, à l'arrêt %.1f" % [g.x, -g.z, p.v, a.cap.dot(Vector2(-sin(p.s.yaw), -cos(p.s.yaw))), a.pres.has(p), a.libre, a.arret])
			var e: float = Trafic.COTES[nom][1] * 0.5
			for z: float in [-e, e]:
				var q := a.xf * Vector3(0, 0, z)
				if not a.t.has("pont"):
					fond = maxf(fond, absf(q.y - w.station.height_at(q.x, q.z) - Trafic.CHAUSSEE))
	var dedans := 0
	for q: String in murs:
		dedans += murs[q]
	print("  %d voitures vues, %d relevés, %d %% en marche, %.2f ms par image (pire %.1f, après un saut %.0f)" % [vus.size(), releves, bouge * 100 / maxi(releves, 1), us / 1000.0 / n, pire / 1000.0, arrivee / 1000.0])
	if t.has_method("bilan"):
		print("  " + str(t.call("bilan")))
	_ruban(w, t)
	_verifie(vus.size() > 0, "des voitures circulent")
	_verifie(dedans == 0, "carrosserie dans un volume : %d relevés %s" % [dedans, murs if dedans else ""])
	_verifie(garees == 0, "%d voitures garées, %d dans un volume" % [t.garees.size(), garees])
	_verifie(ecart < 0.8, "écart à la voie : %.2f m au plus, %d relevés au-delà de 0,8 m" % [ecart, large])
	_verifie(autos == 0, "voitures l'une dans l'autre : %d relevés" % autos)
	_verifie(gens == 0, "gens traversés : %d relevés" % gens)
	_verifie(fond < 0.25, "roues à %.2f m du sol au plus" % fond)


## La route dessinée, la glisse et les traces à la même hauteur ; aucun triangle retourné sur la chaussée.
func _ruban(w: World, t: Trafic) -> void:
	var ecarts := PackedFloat32Array()
	var plis := 0
	var n := 0
	for m: Variant in t._rubans.values():
		if m == null:
			continue
		var a: Array = (m as MeshInstance3D).mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		for k in range(0, ix.size(), 3):
			if maxf(c[ix[k]].g, maxf(c[ix[k + 1]].g, c[ix[k + 2]].g)) > 0.01:
				continue
			var p := v[ix[k]]
			var q := v[ix[k + 1]]
			var s := v[ix[k + 2]]
			var aire := Vector2(q.x - p.x, q.z - p.z).cross(Vector2(s.x - p.x, s.z - p.z))
			n += 1
			plis += int(aire < -0.02)
			if k % 21 == 0 and absf(aire) > 0.05:
				var o := (p + q + s) / 3.0
				if absf(o.y - w.station.height_at(o.x, o.z)) < 0.3:      # pas les ponts
					ecarts.append(absf(o.y - w.station.height_at(o.x, o.z) - w.snow.relief_at(o.x, o.z)))
	ecarts.sort()
	var pour := func(x: float) -> float: return ecarts[int((ecarts.size() - 1) * x)] if ecarts.size() else 0.0
	print("  chaussée : %d triangles, dessin/glisse %.3f m (90 %%), %.3f (99 %%), %.3f au pire" % [n, pour.call(0.9), pour.call(0.99), pour.call(1.0)])
	_verifie(float(pour.call(0.9)) < 0.06, "route dessinée à la hauteur de la glisse")
	_verifie(plis * 200 < maxi(n, 1), "ruban sans repli : %d triangles retournés sur %d" % [plis, n])


## Une ligne par faute et par type au plus chaque 3 s, 6 par type.
var _dits := {}


func _detail(i: int, quoi: String, a: Trafic.Voiture, plus: String) -> void:
	var d: Array = _dits.get_or_add(quoi, [])
	if d.size() < 6 and (d.is_empty() or i - int(d[-1]) > int(3.0 / PAS)):
		d.append(i)
		print("    %s : %s à (%.0f, %.0f), v %.1f, s %.1f sur %.0f m ; %s" % [quoi, a.nom, a.p.x, a.p.y, a.v, a.s, a.t.long, plus])


## Modèle d'une voiture garée, retrouvé par la longueur de son volume.
func _modele(w: World, g: Transform3D) -> String:
	for s in w.solids.near(g.origin.x, g.origin.z, 1.0):
		if s.label == "Une voiture" and s.center.distance_to(Vector2(g.origin.x, g.origin.z)) < 0.05:
			for nom: String in Trafic.COTES:
				var d: Array = Volumes.DURS[nom][1][0]
				if absf(d[2] - s.half.x * 2.0) < 0.02 and absf(d[3] - s.half.y * 2.0) < 0.06:
					return nom
	return ""