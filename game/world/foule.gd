class_name Foule
extends Node3D
## Les gens de la station : skieurs de tous niveaux sur les pistes, piétons au village, invités rares.

const CASE := 64.0

var solids: Solids
var station: StationData
var monde: World                  ## donné par World : neige, ciel, remontées, décor
var traces: Array[Pnj.Trace] = []
var _index := {}                  ## Vector2i(64 m) -> [indice de trace, point] à la suite
var _invites := {}                ## id -> Pnj
var _joueur := Vector3.ZERO


func setup(data: StationData) -> void:
	station = data
	for p: Dictionary in data.doc.pistes:
		for l: Array in p.lines:
			_ajouter(l, str(p.difficulty), float(p.get("width_m", 20.0)) * 0.5, str(p.name))


func _ajouter(l: Array, niveau: String, demi: float, nom: String) -> void:
	var t := Pnj.Trace.new()
	t.niveau = niveau
	t.nom = nom
	t.demi = clampf(demi - 1.5, 2.0, 18.0)
	var ici := Vector2(l[0][0], l[0][1])
	t.pts.append(ici)
	var reste := Pnj.PAS
	for i in range(1, l.size()):
		var b := Vector2(l[i][0], l[i][1])
		while ici.distance_to(b) >= reste:
			ici = ici.move_toward(b, reste)
			t.pts.append(ici)
			reste = Pnj.PAS
		reste -= ici.distance_to(b)
		ici = b
	if t.pts.size() < 4:
		return
	for i in t.pts.size():
		var c := Vector2i((t.pts[i] / CASE).floor())
		if not _index.has(c):
			_index[c] = []
		_index[c].append(Vector2i(traces.size(), i))
	traces.append(t)


## Points de piste à moins de `r` mètres : [Trace, indice, distance], un par trace.
func autour(p: Vector2, r: float) -> Array:
	var out := {}
	var a := Vector2i(((p - Vector2(r, r)) / CASE).floor())
	var b := Vector2i(((p + Vector2(r, r)) / CASE).floor())
	for i in range(a.x, b.x + 1):
		for j in range(a.y, b.y + 1):
			for n: Vector2i in _index.get(Vector2i(i, j), []):
				var d := traces[n.x].pts[n.y].distance_to(p)
				if d < r and (not out.has(n.x) or d < out[n.x][2]):
					out[n.x] = [traces[n.x], n.y, d]
	return out.values()


## La descente qui prolonge une trace finie, ou [].
func suite(t: Pnj.Trace, p: Vector2) -> Array:
	var choix := autour(p, 45.0).filter(func(e: Array) -> bool: return e[0] != t and (e[0] as Pnj.Trace).reste(e[1]) > 90.0)
	return choix.pick_random() if not choix.is_empty() else []


## Ligne de pente depuis `p`, hors piste : s'arrête au plat, à l'eau, au bord ou sur une piste.
func ligne_de_pente(p: Vector2, cap := Vector2.ZERO) -> Pnj.Trace:
	var t := Pnj.Trace.new()
	t.niveau = "hors"
	t.demi = 7.0
	t.pts.append(p)
	var d := cap.normalized()
	for i in 160:
		var n := station.normal_at(p.x, p.y)
		var g := Vector2(n.x, n.z)
		if (i > 4 and g.length() < 0.07) or n.y < 0.62:
			break
		d = (d * 0.55 + g.normalized()).normalized()
		p += d * Pnj.PAS
		if not station.inside(p.x, p.y, 60.0) or station.is_water(p.x, p.y):
			break
		t.pts.append(p)
		if i > 6 and station.piste_distance(p.x, p.y) > 4.0:
			break
	while t.pts.size() < 3:                 # plat partout : quelques mètres devant soi
		t.pts.append(t.pts[-1] + (d if d != Vector2.ZERO else Vector2.RIGHT) * Pnj.PAS)
	return t


# ---------------------------------------------------------------- ce que les skieurs demandent au monde

func sol(x: float, z: float) -> float:
	var y := station.height_at(x, z)
	if monde:
		y += monde.snow.relief_at(x, z)
		y += maxf(monde.props.ramp_height(x, z, y), 0.0)
	return y


## Vecteur horizontal qui sort d'un mur ou d'un tronc, ou zéro.
func obstacle(p: Vector3, rayon: float) -> Vector3:
	if solids:
		var h := solids.touch(p, rayon, 1.8)
		if h:
			return Vector3(h.push.x, 0.0, h.push.z)
	if station.piste_distance(p.x, p.z) < 6.0:
		for a: Vector3 in station.solids_near(p.x, p.z):
			var d := Vector2(p.x - a.x, p.z - a.y)
			var l := d.length()
			if l < a.z + rayon and l > 0.001:
				return Vector3(d.x, 0.0, d.y) / l * (a.z + rayon - l)
	return Vector3.ZERO


func voisins(moi: Pnj, joueur: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = [joueur]
	for o: Pnj in _tous():
		if o != moi and moi.s.pos.distance_squared_to(o.s.pos) < 100.0:
			out.append(o.s.pos)
	return out


func _tous() -> Array:
	return _invites.values()


# ---------------------------------------------------------------- vie

func advance(delta: float, focus: Vector3) -> void:
	_joueur = focus
	for p: Pnj in _invites.values():
		_avancer(p, delta)
		p.montrer(delta)


func _avancer(p: Pnj, delta: float) -> void:
	delta = minf(delta, 0.25)
	while delta > 0.0001:
		var dt := minf(delta, 1.0 / 30.0)
		p.avancer(dt, _joueur)
		delta -= dt


# ---------------------------------------------------------------- invités

## Fait venir un skieur précis, qui descend depuis `at` : {nom, tenue, niveau 0..1, style, board}.
## `tenue` a la forme attendue par SkierModel.wear. Rend son nœud (position = ses pieds), ou null.
## Il prend la piste la plus proche, sinon la ligne de pente ; au bout, il s'arrête et attend `congedie`.
func invite(id: String, fiche: Dictionary, at: Vector3, heading: Vector3) -> Node3D:
	congedie(id)
	if station == null or not station.inside(at.x, at.z, 30.0):
		return null
	var p := Pnj.new()
	p.foule = self
	p.invite = true
	p.graine = hash(id) & 0xffff
	p.s.board = bool(fiche.get("board", false))
	p.regler(float(fiche.get("niveau", 0.9)), str(fiche.get("style", "")))
	p.model = SkierModel.new()
	p.model.board = p.s.board
	p.model.wear(fiche.get("tenue", {}))
	add_child(p.model)
	var ici := Vector2(at.x, at.z)
	var cap := Vector2(heading.x, heading.z)
	var pres := autour(ici, 28.0).filter(func(e: Array) -> bool: return (e[0] as Pnj.Trace).reste(e[1]) > 60.0)
	pres.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
	if pres.is_empty():
		p.trace = ligne_de_pente(ici, cap)
	else:
		p.trace = pres[0][0]
		p.k = pres[0][1]
	if cap.length() < 0.01:
		cap = p.trace.sens(p.k)
	p.placer(at, Vector3(cap.x, 0.0, cap.y))
	p.v = 2.0
	p.montrer(1.0)
	_invites[id] = p
	return p.model


func congedie(id: String) -> void:
	if _invites.has(id):
		(_invites[id] as Pnj).model.queue_free()
		_invites.erase(id)
