class_name Foule
extends Node3D
## Les gens de la station : skieurs de tous niveaux sur les pistes, piétons au village, invités rares.

const CASE := 64.0
const MODELES := 7            ## skieurs animés os par os
const PRES := 34.0            ## en dessous (m) : modèle animé
const MOYEN := 110.0          ## au-delà : silhouette allégée
const OMBRE := 130.0
const LOIN := 430.0           ## au-delà : le skieur quitte la scène
const NOMBRE := 42
const PLACES := 160           ## personnes au plus par allure et par distance
const VESTES := ["b3202a", "1c4f8f", "e0a21b", "1f2226", "2f6b52", "d9dcdc", "7a2f55", "e2622a", "3b8fa8", "5a5f3c", "c9b48a", "8c1f3f", "2c3350", "4f9a7a", "d8577f", "6e7379"]
const PANTALONS := ["1f2125", "2a2f3a", "3d3a36", "1b2d4a", "7d5a39", "55584f", "c8c9c4", "17181b"]
const CASQUES := ["e8e9e6", "1d1e20", "2b3a55", "b32025", "9cbfa8", "4a4d50", "1d1e20"]
const SKIS := ["d81f26", "26292b", "1c3d22", "d6417c", "2f4a50", "e9b51f", "e9ecec", "0a9ce0"]
const NIVEAUX := {"verte": [0.03, 0.4], "bleue": [0.2, 0.65], "rouge": [0.45, 0.85], "noire": [0.72, 1.0], "itineraire": [0.7, 1.0], "hors": [0.8, 1.0]}

var solids: Solids
var station: StationData
var monde: World                  ## donné par World : neige, ciel, remontées, décor
var traces: Array[Pnj.Trace] = []
var _index := {}                  ## Vector2i(64 m) -> [indice de trace, point] à la suite
var _invites := {}                ## id -> Pnj
var files := Files.new()                  ## remontées : files d'attente et passagers
var _joueur := Vector3.INF
var _vue := Transform3D.IDENTITY
var _dos := Transform3D.IDENTITY          ## inverse de _vue
var _temps := 0.0
var _pnjs: Array[Pnj] = []
var _modeles: Array[SkierModel] = []      ## réserve des modèles animés, pour les plus proches
var _corps: Array[Solids.Solid] = []      ## gens à portée du joueur, reposés à chaque pas
var _listes: Array[PackedFloat32Array] = []   ## par allure : proche, lointain, ombre
var _dessins: Array[MultiMesh] = []
var _noeuds: Array[MultiMeshInstance3D] = []
var _matiere := ShaderMaterial.new()
var _faits := 0                           ## modèles animés déjà créés
var _tour := 0
var _nouveau := 0.0
var _part := 1.0                          ## densité voulue par les réglages


func setup(data: StationData) -> void:
	station = data
	_matiere.shader = load("res://shaders/foule.gdshader")
	for p: Dictionary in data.doc.pistes:
		for l: Array in p.lines:
			_ajouter(l, str(p.difficulty), float(p.get("width_m", 20.0)) * 0.5, str(p.name))
	for genre in Silhouettes.NOMBRE:
		for sorte in 3:                  # proche, lointain, ombre portée
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = Silhouettes.maillage(genre, sorte > 0)
			mm.instance_count = PLACES
			mm.visible_instance_count = 0
			mm.custom_aabb = AABB(Vector3(-2e4, -1e3, -2e4), Vector3(4e4, 7e3, 4e4))
			var n := MultiMeshInstance3D.new()
			n.multimesh = mm
			n.material_override = _matiere
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if sorte == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.visible = false
			add_child(n)
			_dessins.append(mm)
			_noeuds.append(n)
			_listes.append(PackedFloat32Array())
	files.setup(self)


func apply_graphics(g: Dictionary) -> void:
	_part = [0.5, 0.75, 1.0, 1.15][clampi(int(g.particles), 0, 3)]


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
	return _pnjs + _invites.values()


# ---------------------------------------------------------------- vie

func advance(delta: float, focus: Vector3) -> void:
	var saut := focus.distance_to(_joueur) > 150.0
	_joueur = focus
	_temps += delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	_vue = cam.global_transform if cam else Transform3D(Basis.IDENTITY, focus)
	_dos = _vue.affine_inverse()
	for s in _corps:
		solids.retire(s)
	_corps.clear()
	for l in _listes:
		l.clear()
	for p: Pnj in _invites.values():
		_avancer(p, delta)
		p.montrer(delta)
		corps(p.s.pos, 0.45, 1.75)
	_peupler(delta, saut)
	_mener(delta)
	files.advance(self, delta)
	_rendre()


func _avancer(p: Pnj, delta: float) -> void:
	delta = minf(delta, 0.25)
	while delta > 0.0001:
		var dt := minf(delta, 1.0 / 30.0)
		p.avancer(dt, _joueur)
		delta -= dt


# ---------------------------------------------------------------- skieurs des pistes

## Part de la fréquentation à cette heure : les pistes se remplissent à 9 h et se vident avant 17 h.
func affluence() -> float:
	var h := monde.sky.hour
	return smoothstep(8.2, 9.4, h) * smoothstep(17.0, 16.2, h) * (1.0 - 0.6 * monde.sky.snowfall())


func _peupler(delta: float, saut: bool) -> void:
	for i in range(_pnjs.size() - 1, -1, -1):
		var p := _pnjs[i]
		var d := p.s.pos.distance_to(_joueur)
		p.bloque = p.bloque + delta if p.v < 0.4 else 0.0
		if d > LOIN + 60.0 or (d > 60.0 and p.bloque > 25.0 and not _visible(p.s.pos)):
			_rendre_modele(p)
			_pnjs.remove_at(i)
	_nouveau -= delta
	if _nouveau > 0.0 and not saut:
		return
	_nouveau = 0.25
	var voulu := int(NOMBRE * _part * affluence())
	var soir := voulu < 8 and monde.eclairage.ouvert()
	if soir:
		voulu = int(16 * _part)
	for essai in (120 if saut else 2):
		if _pnjs.size() >= voulu:
			return
		_naitre(45.0 if saut else 110.0, soir)


## Un skieur de plus, hors de vue ou assez loin.
func _naitre(proche: float, soir: bool) -> void:
	var q := Vector2(_joueur.x, _joueur.z) + Vector2.from_angle(randf() * TAU) * randf_range(proche, LOIN)
	if not station.inside(q.x, q.y, 80.0):
		return
	var t: Pnj.Trace
	var k := 0
	if not soir and randf() < 0.10:                  # hors piste : seulement là où un bon skieur va
		var n := station.normal_at(q.x, q.y)
		if station.piste_distance(q.x, q.y) > -14.0 or n.y > 0.97 or n.y < 0.72 or station.is_water(q.x, q.y):
			return
		t = ligne_de_pente(q)
		if t.pts.size() < 20:
			return
	else:
		var choix := autour(q, 60.0).filter(func(e: Array) -> bool:
			var x: Pnj.Trace = e[0]
			return x.reste(e[1]) > 100.0 and x.niveau != "liaison" and (x.eclairee or not soir))
		if choix.is_empty():
			return
		var e: Array = choix.pick_random()
		t = e[0]
		k = e[1]
	var o := station.ground(t.pts[k].x, t.pts[k].y)
	var d := o.distance_to(_joueur)
	if d < proche or (d < 200.0 and proche > 100.0 and _visible(o)) or obstacle(o, 1.0) != Vector3.ZERO:
		return
	if t.niveau == "verte" and not soir and randf() < 0.22 and _pnjs.size() < NOMBRE - 6 and not _pnjs.any(func(p: Pnj) -> bool: return p.suivi != null):
		_cours(t, k)
		return
	var f: Array = NIVEAUX.get(t.niveau, [0.3, 0.7])
	_creer(randf_range(f[0], f[1])).poser(t, k)


func _creer(niveau: float) -> Pnj:
	var p := Pnj.new()
	p.foule = self
	p.graine = randi() & 0xffff
	p.s.board = randf() < 0.16
	var genre := ""
	if niveau > 0.6 and not p.s.board and randf() < 0.25:
		genre = "course"
	elif niveau > 0.8 and p.s.board:
		genre = "freestyle"
	p.regler(niveau, genre)
	p.ecart.x = randf_range(-14.0, 14.0)
	p.habiller(Color(VESTES.pick_random()), Color(PANTALONS.pick_random()), Color(CASQUES.pick_random()), Color(SKIS.pick_random()))
	_pnjs.append(p)
	return p


## Cours de ski : un moniteur en rouge, cinq enfants en file derrière lui.
func _cours(t: Pnj.Trace, k: int) -> void:
	var devant: Pnj
	var d := t.sens(k)
	for i in 6:
		var p := _creer(0.12)
		p.s.board = false
		p.ecart = Vector2(0.0, 2.8)
		if i == 0:
			p.habiller(Color("c8142a"), Color("1b1c20"), Color("c8142a"), Color("d81f26"))
		else:
			p.taille = randf_range(0.62, 0.78)
			p.suivi = devant
		p.poser(t, k, false)
		var q := t.pts[p.k] - d * i * 3.0
		p.placer(Vector3(q.x, 0, q.y), Vector3(d.x, 0, d.y))
		devant = p


## Dans le champ de la caméra, à peu près.
func _visible(p: Vector3) -> bool:
	var l := _dos * p
	return l.z < 6.0 and absf(l.x) < 6.0 - l.z * 1.35


func _mener(delta: float) -> void:
	_tour += 1
	for i in _pnjs.size():
		var p := _pnjs[i]
		var d := p.s.pos.distance_to(_joueur)
		p.retard += delta
		var rythme := 1 if d < 60.0 else (3 if d < 150.0 else 5)     # les plus loin réfléchissent moins souvent
		if (_tour + i) % rythme == 0 or p.retard > 0.12:
			p.avancer(minf(p.retard, 0.12), _joueur)
			p.retard = 0.0
		if p.model and d > PRES + 8.0:
			_rendre_modele(p)
		elif p.model == null and d < PRES and p.taille == 1.0 and p.v > 0.8:
			_prendre_modele(p)
		if p.model:
			p.montrer(delta)
			corps(p.s.pos, 0.45, 1.75)
		else:
			_silhouette(p)


func _silhouette(p: Pnj) -> void:
	var ici := p.s.pos + p.s.vel * p.retard
	var up := p.s.normal if not p.s.airborne else p.s.normal.slerp(Vector3.UP, 0.5)
	var genre := Silhouettes.SURF if p.s.board else (Silhouettes.CHASSE if p.niveau < 0.22 else Silhouettes.SKI)
	var geste := clampf(p.s.lean / 0.72, -1.0, 1.0)
	if p.v < 0.8:
		genre = Silhouettes.DEBOUT_SURF if p.s.board else Silhouettes.DEBOUT
		geste = sin(_temps * 0.4 + p.graine)
		up = up.slerp(Vector3.UP, 0.5)
	elif p.s.pushing > 0.4 and not p.s.board:
		genre = Silhouettes.POUSSE
		geste = sin(p.s.push_phase * TAU)
	elif genre == Silhouettes.CHASSE:
		geste = clampf(p.s.lean * 4.0, -1.0, 1.0)
	montrer(genre, _repere(up, p.s.view_yaw, p.taille), ici, p.teintes, geste)
	corps(ici, 0.45, 1.75 * p.taille)


static func _repere(up: Vector3, yaw: float, taille := 1.0) -> Basis:
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	f = (f - up * f.dot(up)).normalized()
	return Basis(f.cross(up) * taille, up * taille, -f * taille)


## Inscrit une personne parmi les volumes durs, si le joueur peut la toucher.
func corps(p: Vector3, rayon: float, haut: float) -> void:
	if solids and p.distance_squared_to(_joueur) < 200.0:
		_corps.append(solids.add_round(p.x, p.z, rayon, p.y, p.y + haut, "Quelqu'un"))


func _prendre_modele(p: Pnj) -> void:
	var m: SkierModel
	if not _modeles.is_empty():
		m = _modeles.pop_back()
	elif _faits < MODELES:
		_faits += 1
		m = SkierModel.new(true)
		add_child(m)
	else:
		return
	p.vetir(m)
	m.visible = true
	p.model = m
	p.montrer(1.0)


func _rendre_modele(p: Pnj) -> void:
	if p.model:
		p.model.visible = false
		_modeles.append(p.model)
		p.model = null


# ---------------------------------------------------------------- dessin en nombre

## Dessine une personne cette image-ci : allure, repère, pieds, teintes et geste de -1 à 1.
func montrer(genre: int, b: Basis, o: Vector3, teintes: Vector3, geste: float) -> void:
	var d := o.distance_to(_vue.origin)
	var vu := _visible(o)
	if not vu and d > 40.0:                    # une ombre peut entrer dans le champ avant son maître
		return
	var x := PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z, teintes.x, teintes.y, teintes.z, geste])
	if vu:
		_listes[genre * 3 + int(d > MOYEN)].append_array(x)
	if d < OMBRE:
		_listes[genre * 3 + 2].append_array(x)


func _rendre() -> void:
	for i in _listes.size():
		var l := _listes[i]
		var n := mini(l.size() / 16, PLACES)
		_noeuds[i].visible = n > 0
		if n > 0:
			l.resize(PLACES * 16)
			_dessins[i].buffer = l
			_dessins[i].visible_instance_count = n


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
