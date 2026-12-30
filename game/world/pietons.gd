class_name Pietons
extends RefCounted
## Les gens à pied du village : ils apparaissent hors de vue sur les chemins et au bord des rues bâties.

const NOMBRE := 20
const PORTEE := 80.0
const CASE := 48.0

var gens: Array[Pieton] = []
var _f: Foule
var _lignes: Array[PackedVector2Array] = []
var _index := {}              ## case de 48 m -> [ligne, point]
var _attend := 0.0


func setup(f: Foule) -> void:
	_f = f
	var bati := {}
	for b: Array in f.station.doc.buildings:
		var c := Vector2i(floori(float(b[0]) / CASE), floori(float(b[1]) / CASE))
		for x in range(-1, 2):
			for z in range(-1, 2):
				bati[c + Vector2i(x, z)] = true
	var doc := Routes.lire(f.station.id)
	for l: Array in doc.get("chemins", []):
		_ajouter(_points(l, 0.0), bati)
	for t: Dictionary in doc.get("troncons", []):
		if not t.get("t", false) and not t.get("pont", false) and float(t.v) <= 50.0:
			_ajouter(_points(t.p, float(t.w) * 0.5 - 0.4), bati)


## Points tous les 3 m environ, décalés sur la droite de la rue.
func _points(l: Array, ecart: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for n in l.size():
		var p := Vector2(l[n][0], l[n][1])
		var d := Vector2(l[mini(n + 1, l.size() - 1)][0], l[mini(n + 1, l.size() - 1)][1]) - Vector2(l[maxi(n - 1, 0)][0], l[maxi(n - 1, 0)][1])
		p -= d.normalized().orthogonal() * ecart
		if out.is_empty() or out[-1].distance_to(p) > 1.0:
			out.append(p)
	return out


func _ajouter(l: PackedVector2Array, bati: Dictionary) -> void:
	var bout := PackedVector2Array()
	for n in l.size() + 1:
		if n < l.size() and bati.has(Vector2i((l[n] / CASE).floor())) and _f.station.inside(l[n].x, l[n].y, 40.0) and not _f.station.is_water(l[n].x, l[n].y):
			bout.append(l[n])
			continue
		if bout.size() > 3:
			for i in bout.size():
				_index.get_or_add(Vector2i((bout[i] / CASE).floor()), []).append(Vector2i(_lignes.size(), i))
			_lignes.append(bout)
		bout = PackedVector2Array()


## Points de chemin à moins de `r` mètres.
func _autour(p: Vector2, r: float) -> Array:
	var out := []
	var a := Vector2i(((p - Vector2(r, r)) / CASE).floor())
	var b := Vector2i(((p + Vector2(r, r)) / CASE).floor())
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			for n: Vector2i in _index.get(Vector2i(x, z), []):
				if _lignes[n.x][n.y].distance_to(p) < r:
					out.append(n)
	return out


func croisement(p: Vector2, sauf: PackedVector2Array) -> Array:
	var choix := _autour(p, 9.0).filter(func(n: Vector2i) -> bool: return _lignes[n.x] != sauf)
	if choix.is_empty():
		return []
	var n: Vector2i = choix.pick_random()
	return [_lignes[n.x], n.y]


func peupler(delta: float, saut: bool, place: int) -> void:
	var ici := _f._joueur
	for n in range(gens.size() - 1, -1, -1):
		var d := gens[n].s.pos.distance_to(ici)
		if d > PORTEE + 80.0 or (d > PORTEE + 25.0 and not _f._visible(gens[n].s.pos)) or (d > 70.0 and not _f._visible(gens[n].s.pos) and gens.size() > _voulu()):
			_f._rendre_modele(gens[n])
			gens.remove_at(n)
	_attend -= delta
	if _attend > 0.0 and not saut:
		return
	_attend = 0.4
	var plan := Vector2(ici.x, ici.z)
	var points := _autour(plan, PORTEE)
	if points.size() < 12:
		return
	var voulu := mini(_voulu(), mini(points.size() / 6, gens.size() + place))
	for essai in (80 if saut else 3):
		if gens.size() >= voulu:
			return
		var n: Vector2i = points.pick_random()
		var q := _lignes[n.x][n.y]
		var o := _f.station.ground(q.x, q.y)
		var d := o.distance_to(ici)
		if (d < 12.0) or (not saut and (d < 25.0 or (_f._visible(o) and not _f._masque(o)))) or _f.obstacle(o, 0.5) != Vector3.ZERO \
				or gens.any(func(g: Pieton) -> bool: return g.s.pos.distance_squared_to(o) < 25.0) \
				or _f.monde.trafic.voitures.any(func(a: Trafic.Voiture) -> bool: return a.xf.origin.distance_squared_to(o) < 225.0):
			continue
		var p := Pieton.new()
		p.foule = _f
		p.graine = randi() & 0xffff
		p.porte = randf() < (0.35 if _f.affluence() > 0.3 else 0.08)
		_f.vetements(p)
		p.partir(_lignes[n.x], n.y, 1 if randf() < 0.5 else -1)
		gens.append(p)


func _voulu() -> int:
	var h := _f.monde.sky.hour
	var heure := lerpf(0.3, 1.0, smoothstep(6.8, 9.0, h) * smoothstep(23.0, 18.5, h))
	return roundi(NOMBRE * _f.part() * heure * (1.0 - 0.45 * _f.monde.sky.snowfall()))
