class_name Foule
extends Node3D
## Les gens de la station : skieurs de tous niveaux sur les pistes, piétons au village, invités rares.

const CASE := 64.0
const MODELES := 12           ## personnes animées os par os : les plus proches
const PRES := 75.0            ## en dessous (m) : modèle animé, s'il en reste
const MOYEN := 110.0          ## au-delà : silhouette allégée
const OMBRE := 130.0
const LOIN := 430.0           ## au-delà : le skieur quitte la scène
const NOMBRE := 17            ## skieurs libres dans ce rayon, en journée, sur une piste fréquentée
const PLAFOND := 30           ## tout le monde compris ; 45 en fréquentation forte
const PARTS := [0.0, 0.5, 1.0, 1.5]
const PLACES := 48            ## personnes au plus par allure et par distance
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
var pietons := Pietons.new()
var sillons := Sillons.new()
var etiquette := Etiquette.new()
var _joueur := Vector3.INF
var _vue := Transform3D.IDENTITY
var _dos := Transform3D.IDENTITY          ## inverse de _vue
var _temps := 0.0
var _pnjs: Array[Pnj] = []
var _modeles := {false: [], true: []}     ## réserve des modèles animés : skieurs, piétons
var _elus := {}                           ## Pnj à animer, revus trois fois par seconde
var _choix := 0.0
var _elan := Vector3.ZERO                 ## vitesse du joueur
var _corps: Array[Solids.Solid] = []      ## gens à portée du joueur, reposés à chaque pas
var _listes: Array[PackedFloat32Array] = []   ## par allure : proche, lointain, ombre
var _dessins: Array[MultiMesh] = []
var _noeuds: Array[MultiMeshInstance3D] = []
var _matiere := ShaderMaterial.new()
var _tour := 0
var _nouveau := 0.0
var _part := 1.0                          ## réglage « Fréquentation »
var _ferme := []                          ## tracé d'une épreuve : le public n'y skie pas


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
	add_child(etiquette)
	files.setup(self)
	pietons.setup(self)
	sillons.setup(monde.tracks)


func apply_graphics(g: Dictionary) -> void:
	_part = PARTS[clampi(int(g.get("frequentation", 2)), 0, 3)]


func part() -> float:
	return _part


func _ajouter(l: Array, niveau: String, demi: float, nom: String) -> void:
	var t := Pnj.Trace.new()
	t.niveau = niveau
	t.nom = nom
	t.chemin = niveau == "liaison"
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
		if h and h.solid.label != "Un siège":     # le siège qu'on vient de quitter pousse dans le dos, il ne freine pas
			return Vector3(h.push.x, 0.0, h.push.z)
	if station.piste_distance(p.x, p.z) < 6.0:
		for a: Vector3 in station.solids_near(p.x, p.z):
			var d := Vector2(p.x - a.x, p.z - a.y)
			var l := d.length()
			if l < a.z + rayon and l > 0.001:
				return Vector3(d.x, 0.0, d.y) / l * (a.z + rayon - l)
	return Vector3.ZERO


## Ceux qui comptent pour `moi`, devant lui à moins de `r` mètres : position et vitesse à plat.
func voisins(moi: Pnj, joueur: Vector3, f: Vector2, r: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var ici := Vector2(moi.s.pos.x, moi.s.pos.z)
	var d := Vector2(joueur.x, joueur.z) - ici
	if d.length() < r and d.dot(f) > -0.5:
		out.append(Vector4(joueur.x, joueur.z, _elan.x, _elan.z))
	for o: Pnj in _tous():
		if o == moi or o.assis or (moi.suivi != null and (o == moi.suivi or o.suivi == moi.suivi)):
			continue
		d = Vector2(o.s.pos.x, o.s.pos.z) - ici
		if d.length() < r and d.dot(f) > -0.5:
			out.append(Vector4(o.s.pos.x, o.s.pos.z, o.s.vel.x, o.s.vel.z))
	return out


## Personne n'arrive d'en haut : on peut repartir.
func amont_libre(moi: Pnj) -> bool:
	if _menace(moi.s.pos - _joueur, _elan):
		return false
	for o: Pnj in _tous():
		if o != moi and not o.assis and _menace(moi.s.pos - o.s.pos, o.s.vel):
			return false
	return true


static func _menace(vers: Vector3, vel: Vector3) -> bool:
	return vers.y < 1.0 and vers.length() < 32.0 and vel.length() > 2.0 and vers.normalized().dot(vel.normalized()) > 0.75


func _tous() -> Array:
	return _pnjs + _invites.values() + files.gens + pietons.gens


# ---------------------------------------------------------------- vie

func advance(delta: float, focus: Vector3) -> void:
	var saut := focus.distance_to(_joueur) > 150.0
	_elan = Vector3.ZERO if saut else (focus - _joueur) / maxf(delta, 0.001)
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
	_inviter(delta)
	files.advance(delta)
	_peupler(delta, saut)
	pietons.peupler(delta, saut, _plafond() - _compte())
	_mener(delta)
	etiquette.suivre(delta, _pnjs + files.gens + pietons.gens, focus, _elan.length(), _vue)
	_rendre()


## Les invités ont leur corps, au rythme de la foule : immobiles ou loin, ils bougent moins souvent.
## Un spectateur immobile passe en silhouette à la même distance que tout le monde.
func _inviter(delta: float) -> void:
	var i := 0
	for p: Pnj in _invites.values():
		i += 1
		var loin := p.s.pos.distance_squared_to(_vue.origin)
		var pose := p.v < 0.05 and p.s.fall_timer <= 0.0 and loin > 1600.0
		p.retard += delta
		if not pose or (_tour + i) % 6 == 0:
			_avancer(p, p.retard)
			p.retard = 0.0
			_creuser(p)
		var trait_seul := pose and p.arrive and p.teintes != Vector3.ZERO and loin > (PRES * PRES if p.model.visible else PRES * PRES * 0.8)
		if trait_seul:
			p.model.visible = false
			_silhouette(p)
			continue
		if not p.model.visible:
			p.model.visible = true
			p.montrer(1.0)
		p.dette += delta
		var pas := 1 if loin < 300.0 or p.s.fall_timer > 0.0 else (2 if loin < 900.0 else 4)
		if pose:
			pas = 12 if loin > 6400.0 else 6
		if loin > 900.0 and not _visible(p.s.pos):
			pas = 12
		if (_tour + i) % pas == 0:
			p.montrer(p.dette)
			p.dette = 0.0
		else:
			p.model.position += p.s.pos - p.vu
		p.vu = p.s.pos
		corps(p.s.pos, 0.45, 1.75, p)


func _plafond() -> int:
	return 45 if _part > 1.2 else PLAFOND


func _compte() -> int:
	return _pnjs.size() + _invites.size() + files.compte() + pietons.gens.size()


func _creuser(p: Pnj) -> void:
	sillons.marquer(p, p.s.pos.distance_to(_joueur), monde.snow.total, 0.02)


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


## Skieurs voulus autour du joueur : moins de monde sur les noires, dans les coins reculés et hors piste.
func _voulus(soir: bool) -> int:
	var ici := autour(Vector2(_joueur.x, _joueur.z), 120.0)
	var lieu := 0.4 if ici.is_empty() else 0.0
	for e: Array in ici:
		lieu = maxf(lieu, 0.45 if (e[0] as Pnj.Trace).niveau in ["noire", "itineraire", "hors"] else 1.5)
	var n := NOMBRE * _part * lieu * (0.45 if soir else affluence())
	return mini(roundi(n), _plafond() - 1 - _invites.size() - files.compte() - pietons.gens.size())


func _peupler(delta: float, saut: bool) -> void:
	var soir := affluence() < 0.25 and monde.eclairage.ouvert()
	var voulu := _voulus(soir)
	var de_trop := _pnjs.size() - voulu
	for i in range(_pnjs.size() - 1, -1, -1):
		var p := _pnjs[i]
		var d := p.s.pos.distance_to(_joueur)
		if p.suivi and not p.suivi in _pnjs:
			p.suivi = null
		p.bloque = p.bloque + delta if p.v < 0.4 else 0.0
		if p.arrive and p.file and p.s.fall_timer <= 0.0 and files.prendre(p):          # il entre dans la file, avec ses affaires
			sillons.lacher(p)
			_pnjs.remove_at(i)
			continue
		if d < LOIN and (d < 60.0 or _visible(p.s.pos)):
			continue
		if d > LOIN + 60.0 or p.bloque > 40.0 or (d > 230.0 and p.s.pos.y < _joueur.y - 30.0) or (de_trop > 2 and d > 150.0):
			de_trop -= 1
			_rendre_modele(p)
			sillons.lacher(p)
			_pnjs.remove_at(i)
	_nouveau -= delta
	if _nouveau > 0.0 and not saut:
		return
	_nouveau = 0.25
	for essai in (120 if saut else 3):
		if _pnjs.size() >= voulu:
			return
		_naitre(25.0 if saut else 60.0, soir, voulu, saut)


## Ferme un tracé au public, le temps d'une épreuve ; vide : tout rouvre.
func fermer(ligne: Array) -> void:
	_ferme = ligne
	for i in range(_pnjs.size() - 1, -1, -1):
		var p := _pnjs[i]
		if _gene(p.trace, p.k):
			_rendre_modele(p)
			sillons.lacher(p)
			_pnjs.remove_at(i)


## Sa descente croise-t-elle le tracé fermé, dans les 600 m qui viennent ?
func _gene(t: Pnj.Trace, k: int) -> bool:
	if _ferme.is_empty():
		return false
	for i in range(k, mini(t.pts.size(), k + int(600.0 / Pnj.PAS)), 2):
		for j in _ferme.size() - 1:
			if Geometry2D.get_closest_point_to_segment(t.pts[i], _ferme[j], _ferme[j + 1]).distance_squared_to(t.pts[i]) < 900.0:
				return true
	return false


## Un skieur de plus, hors de vue ou au loin.
func _naitre(proche: float, soir: bool, voulu: int, saut: bool) -> void:
	var q := Vector2(_joueur.x, _joueur.z) + Vector2.from_angle(randf() * TAU) * lerpf(proche, LOIN, pow(randf(), 2.0))   # plutôt près
	if not station.inside(q.x, q.y, 80.0):
		return
	var t: Pnj.Trace
	var k := 0
	var hors := not soir and randf() < 0.06
	if hors:                                         # hors piste : un petit groupe à la fois
		var n := station.normal_at(q.x, q.y)
		if station.piste_distance(q.x, q.y) > -14.0 or n.y > 0.97 or n.y < 0.72 or station.is_water(q.x, q.y) \
				or _pnjs.any(func(p: Pnj) -> bool: return p.trace.niveau == "hors"):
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
	if d < proche or (not saut and d < 330.0 and _visible(o) and not _masque(o)) or obstacle(o, 1.0) != Vector3.ZERO:
		return
	if _gene(t, k):
		return
	for p in _pnjs:
		if p.s.pos.distance_squared_to(o) < 400.0:
			return
	var libres := voulu - _pnjs.size()
	if t.niveau in ["verte", "bleue"] and not soir and libres >= 4 and randf() < (0.3 if t.niveau == "verte" else 0.1) \
			and not _pnjs.any(func(p: Pnj) -> bool: return p.suivi != null):
		_cours(t, k)
		return
	var f: Array = NIVEAUX.get(t.niveau, [0.3, 0.7])
	for i in (mini(randi_range(1, 3), libres) if hors else 1):
		var p := habitant(randf_range(f[0], f[1]))
		p.voie = randf_range(-0.45, 0.45) * t.demi if not hors else (i - 1) * 4.0
		p.poser(t, k + i * 2)
		_pnjs.append(p)


## Le relief cache-t-il ce point au joueur ?
func _masque(o: Vector3) -> bool:
	for i in range(1, 12):
		var p := _vue.origin.lerp(o + Vector3(0, 2, 0), i / 12.0)
		if station.height_at(p.x, p.z) > p.y:
			return true
	if solids and o.distance_squared_to(_vue.origin) < 14400.0:      # ou un bâtiment
		for i in range(1, 40):
			if solids.blocks(_vue.origin.lerp(o + Vector3(0, 1.8, 0), i / 40.0), 0.0, false):
				return true
	return false


## Quelqu'un de la station, habillé et réglé, pas encore placé.
func habitant(niveau: float) -> Pnj:
	var p := Pnj.new()
	p.foule = self
	p.graine = randi() & 0xffff
	p.s.board = niveau > 0.3 and randf() < 0.18
	p.regler(niveau, "course" if niveau > 0.75 and not p.s.board and randf() < 0.2 else "")
	vetements(p)
	return p


func vetements(p: Pnj) -> void:
	p.habiller(Color(VESTES.pick_random()), Color(PANTALONS.pick_random()), Color(CASQUES.pick_random()), Color(SKIS.pick_random()))


## Cours de ski : un moniteur en rouge, trois enfants dans sa trace.
func _cours(t: Pnj.Trace, k: int) -> void:
	var chef := habitant(0.14)
	chef.s.board = false
	chef.rang = -1.0
	chef.habiller(Color("c8142a"), Color("1b1c20"), Color("c8142a"), Color("d81f26"))
	chef.poser(t, k, false)
	_pnjs.append(chef)
	var d := t.sens(k)
	var o := Vector2(chef.s.pos.x, chef.s.pos.z)
	for i in 14:
		chef.sillage.append(o - d * (13 - i))
	for i in 3:
		var p := habitant(0.08)
		p.s.board = false
		p.taille = randf_range(0.64, 0.80)
		p.suivi = chef
		p.rang = 3.0 * (i + 1) + randf_range(-0.3, 0.3)
		p.poser(t, k, false)
		var q := o - d * p.rang
		p.placer(Vector3(q.x, 0, q.y), Vector3(d.x, 0, d.y))
		_pnjs.append(p)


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
		var rythme := 1 if d < 90.0 else (3 if d < 180.0 else 5)     # les plus loin réfléchissent moins souvent
		if (_tour + i) % rythme == 0 or p.retard > 0.12:
			p.avancer(minf(p.retard, 0.12), _joueur)
			p.fondu = minf(p.fondu + p.retard / 0.7, 1.0)
			p.retard = 0.0
			_creuser(p)
	for i in pietons.gens.size():
		var p := pietons.gens[i]
		p.retard += delta
		var d := p.s.pos.distance_squared_to(_vue.origin)
		if d < 300.0 or (_tour + i) % (2 if d < 3600.0 else 4) == 0:
			p.avancer(minf(p.retard, 0.1), _joueur)
			p.retard = 0.0
	var gens: Array = _pnjs + files.gens + pietons.gens
	_choix -= delta
	if _choix < 0.0:
		_choix = 0.33
		_elire(gens)
	for p: Pnj in gens:                        # rendre d'abord, prendre ensuite : la réserve reste petite
		if p.model and not _elus.has(p):
			_rendre_modele(p)
	for i in gens.size():
		var p: Pnj = gens[i]
		if p.model == null and _elus.has(p):
			_prendre_modele(p)
		if p.model == null:
			_silhouette(p)
			continue
		p.dette += delta
		var loin := p.s.pos.distance_squared_to(_vue.origin)
		var pas := 1 if loin < 300.0 else (2 if loin < 900.0 else 4)
		if p.fondu >= 1.0 and (p.assis or p.v < 0.2) and loin > 40.0:      # assis ou immobile : il ne bouge que la tête
			pas = 4
		if p.s.fall_timer > 0.0:
			pas = 1
		if (_tour + i) % pas == 0:
			p.montrer(p.dette)
			p.dette = 0.0
		else:                                  # au loin, le corps bouge une image sur deux ou trois, la place à toutes
			p.model.position += p.s.pos - p.vu
		p.vu = p.s.pos
		if not p.assis or p.tire:
			corps(p.s.pos, 0.45, 1.75 * p.taille, p)


## Les plus proches sont animés os par os ; ceux qui le sont déjà gardent un avantage, pour ne pas clignoter.
func _elire(gens: Array) -> void:
	var notes := []
	for p: Pnj in gens:
		var d := p.s.pos.distance_to(_vue.origin) * (0.8 if p.model else 1.0) + (0.0 if _visible(p.s.pos) else 40.0)
		if p.s.fall_timer > 0.0:           # on ne remplace pas un corps qui tombe
			d = 0.0
		if d < PRES:
			notes.append([d, p])
	notes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_elus.clear()
	for n: Array in notes.slice(0, maxi(MODELES - _invites.size(), 0)):
		_elus[n[1]] = true


func _silhouette(p: Pnj) -> void:
	var ici := p.s.pos + (p.s.vel * p.retard if not p.assis else Vector3.ZERO) + Vector3(0, p.elan(), 0)
	var a := p.allure(_temps)
	var b: Basis
	if p.assis:
		b = p.siege.basis.scaled(Vector3.ONE * p.taille)
	else:
		var droit := 1.0 if p is Pieton else (0.5 if p.v < 0.8 or p.s.airborne else 0.0)
		b = _repere(p.s.normal.lerp(Vector3.UP, droit).normalized(), p.s.view_yaw, p.taille)
	montrer(int(a.x), b, ici, p.teintes, a.y)
	if not p.assis or p.tire:
		corps(ici, 0.45, 1.75 * p.taille, p)


static func _repere(up: Vector3, yaw: float, taille := 1.0) -> Basis:
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	f = (f - up * f.dot(up)).normalized()
	return Basis(f.cross(up) * taille, up * taille, -f * taille)


## Inscrit une personne parmi les volumes durs, si le joueur peut la toucher.
func corps(p: Vector3, rayon: float, haut: float, qui: Pnj) -> void:
	if solids and qui.s.fall_timer <= 0.0 and p.distance_squared_to(_joueur) < 200.0:
		_corps.append(solids.add_round(p.x, p.z, rayon, p.y, p.y + haut, "Quelqu'un"))
		_corps[-1].qui = qui


## Quelqu'un va tomber : il quitte sa file ou sa perche, ne barre plus la route, et il lui faut un vrai corps.
func tombe(p: Pnj) -> void:
	for s in _corps:
		if s.qui == p:
			s.top = -INF
	files.perdre(p)
	if p.model == null:
		_prendre_modele(p)
	_elus[p] = true


func _prendre_modele(p: Pnj) -> void:
	var reserve: Array = _modeles[p is Pieton]
	var m: SkierModel
	if reserve.is_empty():
		m = SkierModel.new(true)
		add_child(m)
	else:
		m = reserve.pop_back()
	p.vetir(m)
	m.sol = sol
	m.visible = true
	p.model = m
	p._poses.clear()
	p.vu = p.s.pos
	p.montrer(1.0)


func _rendre_modele(p: Pnj) -> void:
	if p.model:
		p.model.visible = false
		(_modeles[p is Pieton] as Array).append(p.model)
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
	p.model.sol = sol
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
	p.vu = p.s.pos
	_invites[id] = p
	return p.model


## Quelqu'un qui mène sa propre vie (les gérants de l'auberge) : la foule ne s'occupe que de son corps.
func ajouter_invite(id: String, p: Pnj) -> void:
	p.vu = p.s.pos
	_invites[id] = p


func retirer_invite(id: String) -> void:
	if _invites.has(id):
		sillons.lacher(_invites[id])
		_invites.erase(id)


func congedie(id: String) -> void:
	if _invites.has(id):
		(_invites[id] as Pnj).model.queue_free()
		_invites.erase(id)
