class_name Trafic
extends Node3D
## Routes réelles (OpenStreetMap), voitures garées et quelques voitures qui roulent.
## Le ruban des routes se construit par cases autour du joueur ; une voiture suit sa voie, ralentit dans les
## virages et s'arrête devant les gens et les autres voitures.

const CASE := 256.0
const LOIN_ROUTE := 1100.0
const NOMBRE := 6                 ## voitures en route autour du joueur, en plein jour
const LOIN := 420.0
const REMPLI := 0.5               ## part des places de parking occupées
## Voitures courantes par pays ; sources et cotes : famille « voiture » de data/materiel.json.
const PARCS := {
	"tignes_val_disere": ["clio", "p208", "duster", "clio"], "markstein": ["p208", "clio", "duster", "clio"],
	"poiana_brasov": ["logan", "duster", "logan", "clio"], "niseko": ["nbox", "jimny", "forester", "hiace"],
	"jackson_hole": ["f150", "4runner", "forester", "f150"], "zermatt": ["stimbo", "stimbo", "ebus", "stimbo"],
}
## Longueur et empattement, en mètres.
const COTES := {"clio": [4.12, 2.59], "p208": [4.06, 2.54], "duster": [4.34, 2.66], "logan": [4.40, 2.65],
	"nbox": [3.40, 2.52], "jimny": [3.40, 2.25], "hiace": [4.70, 2.57], "forester": [4.66, 2.67],
	"f150": [5.89, 3.69], "4runner": [4.95, 2.85], "stimbo": [4.0, 2.3], "ebus": [6.6, 3.7]}


class Voiture:
	var nom := &""
	var t: Dictionary              ## tronçon suivi
	var sens := 1
	var s := 0.0                   ## avancée le long du tronçon, dans le sens de la marche
	var p := Vector2.ZERO
	var cap := Vector2.RIGHT
	var v := 0.0
	var teinte := 0.0
	var arret := 0.0               ## temps passé à l'arrêt
	var libre := 99.0              ## place devant le pare-chocs
	var tour := 0                  ## images avant le prochain regard devant
	var suite: Dictionary = {}     ## {t, sens} choisi pour la suite, ou vide au bout de la route
	var xf := Transform3D.IDENTITY


var solids: Solids
var station: StationData
var monde: World                   ## donné par World : foule, heure
var voitures: Array[Voiture] = []
var garees: Array[Transform3D] = []
var _troncons: Array = []
var _noeuds := {}                  ## numéro de carrefour -> [[tronçon, sens de départ]]
var _cases := {}                   ## Vector2i(CASE) -> tronçons qui y passent
var _rubans := {}                  ## Vector2i -> MeshInstance3D, ou null pendant le calcul
var _faits: Array = []             ## [case, tableaux] rendus par les fils de calcul
var _taches := {}
var _verrou := Mutex.new()
var _mat_route := ShaderMaterial.new()
var _mat: ShaderMaterial
var _parc: Array = []
var _lots := {}                    ## modèle -> MultiMesh des voitures qui roulent
var _corps: Array[Solids.Solid] = []
var _joueur := Vector3.INF
var _case := Vector2i.MAX
var _nouvelle := 0.0
var _tri := 0.0
var _r := RandomNumberGenerator.new()


## Au chargement, avant les images : la chaussée est damée, les arbres s'en écartent.
static func marquer(data: StationData, detail: PackedByteArray) -> void:
	var doc := Routes.lire(data.id)
	if doc.is_empty():
		return
	for t: Dictionary in doc.troncons:
		if t.get("t"):
			continue
		var r: float = t.w * 0.5
		for q: Array in t.p:
			var c := int((q[0] + data.half.x) / data.cell)
			var l := int((q[1] + data.half.y) / data.cell)
			for j in range(maxi(l - 2, 0), mini(l + 4, data.rows)):
				for i in range(maxi(c - 2, 0), mini(c + 4, data.cols)):
					var o := Vector2(i * data.cell - data.half.x - q[0], j * data.cell - data.half.y - q[1])
					var d := maxf(o.length() - r, 0.0)
					var k := j * data.cols + i
					data.free[k] = mini(data.free[k], int(d * 4.0))
					detail[k * 4 + 2] = maxi(detail[k * 4 + 2], int(255.0 * smoothstep(15.0, 9.0, d)))   # « construit » : ni congère ni crête
	if int(doc.get("arbres_total", -1)) * 4 == data.trees.size():
		for a: Array in doc.arbres:
			data.trees[int(a[0]) * 4] = int(a[1])
			data.trees[int(a[0]) * 4 + 1] = int(a[2])


func setup(data: StationData) -> void:
	station = data
	_r.seed = hash(data.id) + 7
	var doc := Routes.lire(data.id)
	if doc.is_empty():
		return
	_mat_route.shader = load("res://shaders/route.gdshader")
	_mat_route.set_shader_parameter("snow_col", Modeles.neige())
	var peintures := [Palette.PAPER, Palette.PAPER.lerp(Palette.STEEL, 0.45), Palette.INK.lerp(Palette.STEEL, 0.25),
		Palette.RUNS.bleue.lerp(Palette.INK, 0.35), Palette.VERMILION.lerp(Palette.INK, 0.25),
		Palette.STONE.lerp(Palette.PAPER, 0.35), Palette.INK, Palette.RUNS.verte.lerp(Palette.INK, 0.5)]
	_mat = Modeles.matiere([Palette.WOOD_NEW], peintures, Vector2(-1.0, 1e9), "objets")
	_parc = PARCS.get(data.id, ["clio", "clio", "clio", "clio"])
	for t: Dictionary in doc.troncons:
		if not t.get("t") and t.p.size() >= 2:
			_troncon(t)
	_garer(doc.garees)
	for nom: String in _parc:
		if _lots.has(nom):
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = Modeles.mesh(StringName(nom))
		mm.instance_count = 16
		mm.visible_instance_count = 0
		mm.custom_aabb = AABB(Vector3(-2e4, -1e3, -2e4), Vector3(4e4, 7e3, 4e4))
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		n.material_override = _mat
		n.visible = false
		add_child(n)
		_lots[nom] = n


func _troncon(t: Dictionary) -> void:
	var pts := PackedVector2Array()
	for q: Array in t.p:
		pts.append(Vector2(q[0], q[1]))
	var x := {"pts": pts, "w": float(t.w), "v": float(t.v) / 3.6, "a": int(t.a), "b": int(t.b),
		"u": bool(t.get("u", false)), "g": str(t.g), "m": str(t.get("m", ""))}
	var cumul := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		cumul.append(cumul[-1] + pts[i].distance_to(pts[i - 1]))
	x.cumul = cumul
	x.long = cumul[-1]
	if x.long < 0.5:
		return
	if t.get("pont"):
		_pont(x)
	_troncons.append(x)
	var ici := {}
	for q in pts:
		ici[Vector2i((q / CASE).floor())] = true
	for c: Vector2i in ici:
		if not _cases.has(c):
			_cases[c] = []
		_cases[c].append(x)
	x.sur = -1                                 # aucun mur sur la voie : inconnu tant qu'on n'y passe pas
	x.auto = station.id == "zermatt" if x.g == "pedestrian" else x.v >= 4.0     # à Zermatt, les taxis électriques roulent dans les rues piétonnes
	if not x.auto:
		return
	for bout: Array in [[x.a, 1], [x.b, -1]]:
		if x.u and bout[1] < 0:
			continue
		if not _noeuds.has(bout[0]):
			_noeuds[bout[0]] = []
		_noeuds[bout[0]].append([x, bout[1]])


## Tablier d'un pont : droit d'une rive à l'autre.
func _pont(x: Dictionary) -> void:
	var pts: PackedVector2Array = x.pts
	var y0 := station.height_at(pts[0].x, pts[0].y)
	var y1 := station.height_at(pts[-1].x, pts[-1].y)
	x.pont = Vector2(y0, y1)
	for i in range(1, pts.size()):
		var m := (pts[i] + pts[i - 1]) * 0.5
		var y := lerpf(y0, y1, (x.cumul[i] + x.cumul[i - 1]) * 0.5 / x.long)
		if y - station.height_at(m.x, m.y) > 0.8:
			var d := pts[i] - pts[i - 1]
			solids.add_box(m.x, m.y, d.length() + 0.3, x.w + 0.6, d.angle(), y - 0.6, y + 0.05, "Un pont")


func _hauteur(x: Dictionary, q: Vector2, s: float) -> float:
	var y := station.height_at(q.x, q.y)
	if x.has("pont"):
		y = maxf(y, lerpf(x.pont.x, x.pont.y, clampf(s / x.long, 0.0, 1.0)))
	return y


## Voitures garées : une place sur deux, posées sur le sol, jamais dans un mur.
func _garer(places: Array) -> void:
	var mat := _mat.duplicate() as ShaderMaterial
	mat.set_shader_parameter("feux", 0.0)
	var lots := {}
	for g: Array in places:
		if _r.randf() > REMPLI:
			continue
		var nom: String = _parc[_r.randi() % 3 if _r.randf() < 0.85 else 3]
		if nom == "ebus":
			nom = "stimbo"
		var q := Vector2(g[0], g[1])
		var c := Vector2.from_angle(g[2]) * (1.0 if _r.randf() < 0.7 else -1.0)
		var xf := _pose(nom, q, c, station.height_at(q.x, q.y))
		if xf.basis.y.y < 0.95:
			continue
		var pris := false
		for k: float in [-0.36, 0.0, 0.36]:
			var h := solids.touch(xf.origin + Vector3(c.x, 0.05, c.y) * float(COTES[nom][0]) * k, 0.8, 1.6)
			pris = pris or h != null
		if pris:
			continue
		for v in Volumes.monde(StringName(nom), xf):
			solids.add_box(v.x, v.z, v.long, v.large, v.angle, v.bas - 0.3, v.haut, v.nom)
		garees.append(xf)
		var cle := Vector2i((q / CASE).floor())
		if not lots.has(cle):
			lots[cle] = Modeles.Lot.new()
		lots[cle].pose(StringName(nom), xf, q, _r.randf() * 8.0, Modeles.teintes(0, _teinte()))
	for cle: Vector2i in lots:
		var n := Node3D.new()
		add_child(n)
		var lot: Modeles.Lot = lots[cle]
		lot.noeuds(n, mat, 6.0)
		for m: GeometryInstance3D in n.get_children():
			m.visibility_range_end = 420.0 + lot.boite.size.length() * 0.5


## Le blanc, le gris et le noir dominent les parkings.
func _teinte() -> int:
	return [0, 0, 0, 1, 1, 2, 2, 6, 3, 4, 5, 7][_r.randi() % 12]


func _pose(nom: String, q: Vector2, cap: Vector2, y: float) -> Transform3D:
	var e: float = COTES[nom][1] * 0.5
	var a := station.height_at(q.x + cap.x * e, q.y + cap.y * e)
	var b := station.height_at(q.x - cap.x * e, q.y - cap.y * e)
	var g := Vector2(cap.y, -cap.x) * 0.8
	var c := station.height_at(q.x + g.x, q.y + g.y)
	var d := station.height_at(q.x - g.x, q.y - g.y)
	var pont := y > (a + b) * 0.5 + 0.5
	return _repere(q, cap, 0.0 if pont else (a - b) / (2.0 * e), 0.0 if pont else (c - d) / 1.6, maxf(y, (a + b) * 0.5) + 0.08)


## Avant vers +z ; `travers` est la pente vers le côté +x du modèle.
static func _repere(q: Vector2, cap: Vector2, pente: float, travers: float, y: float) -> Transform3D:
	var z := Vector3(cap.x, pente, cap.y).normalized()
	var x := Vector3(cap.y, travers, -cap.x).normalized()
	var haut := z.cross(x).normalized()
	return Transform3D(Basis(haut.cross(z), haut, z), Vector3(q.x, y, q.y))


# ---------------------------------------------------------------- vie

func advance(delta: float, focus: Vector3) -> void:
	if _troncons.is_empty():
		return
	var saut := focus.distance_to(_joueur) > 150.0
	_joueur = focus
	_derouler(focus, saut)
	for s in _corps:
		solids.retire(s)
	_corps.clear()
	_circuler(delta, saut)
	for nom: String in _lots:
		var n: MultiMeshInstance3D = _lots[nom]
		var k := 0
		for a in voitures:
			if a.nom == StringName(nom):
				n.multimesh.set_instance_transform(k, a.xf)
				n.multimesh.set_instance_custom_data(k, Color(a.p.x, a.p.y, 3.0, a.teinte))
				k += 1
		n.multimesh.visible_instance_count = k
		n.visible = k > 0


func _voulues() -> int:
	if monde == null:
		return 0
	var h := monde.sky.hour
	var jour := lerpf(0.35, 1.0, smoothstep(6.5, 8.5, h) * smoothstep(21.5, 18.0, h))
	return mini(roundi(NOMBRE * monde.foule.part() * jour), 16)


func _circuler(delta: float, saut: bool) -> void:
	var voulues := _voulues()
	_tri += delta
	if _tri > 0.5 or saut:
		_tri = 0.0
		_trier(voulues)
	_nouvelle -= delta
	if voitures.size() < voulues and (_nouvelle <= 0.0 or saut):
		_nouvelle = 0.4
		for essai in (60 if saut else 4):
			_naitre(saut)
			if voitures.size() >= voulues:
				break
	var pas := minf(delta, 0.1)
	for a in voitures:
		_conduire(a, pas)
		if Vector2(_joueur.x, _joueur.z).distance_squared_to(a.p) < 3600.0:
			for v in Volumes.monde(a.nom, a.xf):
				_corps.append(solids.add_box(v.x, v.z, v.long, v.large, v.angle, v.bas, v.haut, v.nom))


## Les voitures trop loin, ou arrêtées et hors de vue, quittent la scène.
func _trier(voulues: int) -> void:
	for i in range(voitures.size() - 1, -1, -1):
		var a := voitures[i]
		var o := a.xf.origin + Vector3.UP
		var d := o.distance_to(_joueur)
		var cachee: bool = d > 60.0 and (d > 380.0 or not monde.foule._visible(o) or monde.foule._masque(o))
		if d > LOIN + 80.0 or (cachee and (a.arret > 20.0 or voitures.size() > voulues)):
			voitures.remove_at(i)


## Rien sur les voies de ce tronçon ? Mesuré une fois, au premier passage.
func _sur(t: Dictionary) -> bool:
	if t.sur < 0:
		t.sur = 1
		for sens: int in ([1] if t.u else [1, -1]):
			for k in int(t.long / 2.5) + 1:
				var q: Vector2 = _voie(t, sens, k * 2.5)[0]
				var h := solids.touch(Vector3(q.x, _hauteur(t, q, k * 2.5 if sens > 0 else t.long - k * 2.5) + 0.3, q.y), 1.15, 1.2)
				if h and h.solid.label != "Quelqu'un":
					t.sur = 0
					return false
	return t.sur == 1


func _naitre(saut: bool) -> void:
	var q := Vector2(_joueur.x, _joueur.z) + Vector2.from_angle(_r.randf() * TAU) * _r.randf_range(50.0, LOIN)
	var ici: Array = _cases.get(Vector2i((q / CASE).floor()), [])
	if ici.is_empty():
		return
	var t: Dictionary = ici[_r.randi() % ici.size()]
	if not t.auto or t.long < 30.0 or (t.g == "service" and _r.randf() < 0.8) or not _sur(t):
		return
	var a := Voiture.new()
	a.t = t
	a.sens = 1 if t.u or _r.randf() < 0.5 else -1
	a.s = _r.randf_range(8.0, t.long - 15.0)
	var r := _voie(t, a.sens, a.s)
	a.p = r[0]
	a.cap = r[1]
	var o := station.ground(a.p.x, a.p.y) + Vector3.UP
	var d := o.distance_to(_joueur)
	if d < 45.0 or d > LOIN or solids.touch(o, 1.2, 1.0):
		return
	if not saut and d < 330.0 and monde.foule._visible(o) and not monde.foule._masque(o):
		return
	for b in voitures:
		if b.p.distance_squared_to(a.p) < 400.0:
			return
	a.nom = StringName(_parc[_r.randi() % _parc.size()])
	a.teinte = Modeles.teintes(0, _teinte())
	a.v = t.v * 0.4
	a.suite = _choisir(a)
	voitures.append(a)


## Point et direction de la voie à `s` mètres du départ, décalés du bon côté de la chaussée.
func _voie(t: Dictionary, sens: int, s: float) -> Array:
	var c: PackedFloat32Array = t.cumul
	var pts: PackedVector2Array = t.pts
	var u: float = clampf(s if sens > 0 else t.long - s, 0.0, t.long)
	var i := clampi(c.bsearch(u), 1, c.size() - 1)
	var d := (pts[i] - pts[i - 1]).normalized()
	var q := pts[i - 1].lerp(pts[i], (u - c[i - 1]) / maxf(c[i] - c[i - 1], 0.01))
	d *= sens
	var ecart: float = maxf(t.w * 0.25, 1.05) if not t.u else 0.0
	var droite := Vector2(-d.y, d.x) * (-1.0 if station.id == "niseko" else 1.0)   # au Japon, on roule à gauche
	return [q + droite * ecart, d]


func _choisir(a: Voiture) -> Dictionary:
	var bout: int = a.t.b if a.sens > 0 else a.t.a
	var arrivee: Vector2 = _voie(a.t, a.sens, a.t.long)[1]
	var choix := []
	var total := 0.0
	for e: Array in _noeuds.get(bout, []):
		if is_same(e[0], a.t):
			continue
		var droit := arrivee.dot(_voie(e[0], e[1], 0.0)[1])
		if droit < -0.25 or not _sur(e[0]):
			continue
		var poids := (0.3 if e[0].g == "service" else 1.0) * (0.4 + maxf(droit, 0.0) * 2.0)
		if e[0].long < 40.0 and _noeuds.get(e[0].b if e[1] > 0 else e[0].a, []).size() < 2:
			poids *= 0.05                                      # pas dans une impasse
		choix.append([e, poids])
		total += poids
	var tire := _r.randf() * total
	for c: Array in choix:
		tire -= c[1]
		if tire <= 0.0:
			return {"t": c[0][0], "sens": c[0][1]}
	return {}


func _conduire(a: Voiture, dt: float) -> void:
	# point visé, un peu devant : la voiture tourne vers lui comme avec un volant
	var but := _devant(a, 3.5 + a.v * 0.5)
	var vers: Vector2 = (but[0] as Vector2) - a.p
	var ecart := a.cap.angle_to(vers)
	var voulue: float = a.t.v * 0.72                            # sur la neige, on lève le pied
	voulue = minf(voulue, 2.2 + 12.0 * exp(-absf(ecart) * 5.0))
	for k: float in [10.0, 20.0, 32.0]:                         # virage qui vient : 1,5 m/s² de côté au plus
		var tourne := absf(a.cap.angle_to(_devant(a, k)[1]))
		if tourne > 0.12:
			var passage := maxf(sqrt(1.5 * k / tourne), 2.6)
			voulue = minf(voulue, sqrt(passage * passage + maxf(k - 12.0, 0.0) * 1.8))
	if a.suite.is_empty():
		voulue = minf(voulue, sqrt(2.0 * 1.2 * maxf(a.t.long - a.s - 5.0, 0.0)))
	a.tour -= 1
	if a.tour <= 0:
		a.tour = 4
		a.libre = _libre(a)
	voulue = minf(voulue, sqrt(2.0 * 2.2 * maxf(a.libre - 2.2, 0.0)))
	a.v = move_toward(a.v, voulue, dt * (1.3 if voulue > a.v else 4.5))
	if voulue < 0.05 and a.v < 0.3:
		a.v = 0.0
	a.arret = a.arret + dt if a.v < 0.2 else 0.0
	if a.v > 0.01:
		var e: float = COTES[String(a.nom)][1]
		var courbe := clampf(2.0 * sin(ecart) / maxf(vers.length(), 2.0), -0.62 / e, 0.62 / e)
		a.cap = a.cap.rotated(courbe * a.v * dt).normalized()
		a.p += a.cap * a.v * dt
		a.s += a.v * dt * maxf(a.cap.dot(_voie(a.t, a.sens, a.s)[1]), 0.0)
		var ici := _voie(a.t, a.sens, a.s)                       # le repère reste à hauteur de la voiture
		a.s = maxf(a.s + (a.p - ici[0]).dot(ici[1]) * minf(dt * 6.0, 1.0), 0.0)
	if a.s >= a.t.long and not a.suite.is_empty():
		a.s -= a.t.long
		a.t = a.suite.t
		a.sens = a.suite.sens
		a.suite = _choisir(a)
	a.xf = _pose(String(a.nom), a.p, a.cap, _hauteur(a.t, a.p, a.s if a.sens > 0 else a.t.long - a.s))
	a.xf.origin.y += 0.06


## Voie à `d` mètres devant, sur le tronçon ou le suivant.
func _devant(a: Voiture, d: float) -> Array:
	var s := a.s + d
	if s > a.t.long and not a.suite.is_empty():
		return _voie(a.suite.t, a.suite.sens, s - a.t.long)
	return _voie(a.t, a.sens, s)


## Distance libre devant le pare-chocs, jusqu'à la première personne ou voiture dans le passage.
func _libre(a: Voiture) -> float:
	var nez: float = COTES[String(a.nom)][0] * 0.5
	var r := 99.0
	var ici: Array[Vector3] = [_joueur]
	for g in monde.foule._tous():
		ici.append(g.s.pos)
	for o in ici:
		if absf(o.y - a.xf.origin.y) < 3.0:
			r = minf(r, _gene(a, Vector2(o.x, o.z), nez))
	var devant_moi := true
	for b in voitures:
		if b == a:
			devant_moi = false
			continue
		var face := b.cap.dot(a.cap)
		if face < -0.5 or (face < 0.6 and not devant_moi):
			continue                                          # à un croisement, un seul des deux cède
		r = minf(r, _gene(a, b.p, nez) - float(COTES[String(b.nom)][0]) * 0.5)
	return r


func _gene(a: Voiture, q: Vector2, nez: float) -> float:
	var d := (q - a.p).dot(a.cap)
	if d < 0.0 or d > 40.0 or absf((q - a.p).cross(a.cap)) > 20.0:
		return 99.0
	var route: Vector2 = _devant(a, d)[0] if d > nez else a.p + a.cap * d      # le passage suit la courbe
	return d - nez if q.distance_to(route) < 1.9 else 99.0


# ---------------------------------------------------------------- ruban des routes

func _derouler(focus: Vector3, saut: bool) -> void:
	_verrou.lock()
	var faits := _faits.duplicate()
	_faits.clear()
	_verrou.unlock()
	for f: Array in faits:
		_poser_ruban(f)
	var c := Vector2i((Vector2(focus.x, focus.z) / CASE).floor())
	if c == _case:
		return
	_case = c
	var n := ceili(LOIN_ROUTE / CASE)
	for k: Vector2i in _rubans.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > n + 1 and _rubans[k] != null:
			(_rubans[k] as Node).queue_free()
			_rubans.erase(k)
	for j in range(c.y - n, c.y + n + 1):
		for i in range(c.x - n, c.x + n + 1):
			var k := Vector2i(i, j)
			if _cases.has(k) and not _rubans.has(k):
				_rubans[k] = null
				_taches[k] = WorkerThreadPool.add_task(_tisser.bind(k))
	if saut:
		_attendre()


func _attendre() -> void:
	for k: Vector2i in _taches:
		WorkerThreadPool.wait_for_task_completion(_taches[k])
	_taches.clear()
	for f: Array in _faits:
		_poser_ruban(f)
	_faits.clear()


func _exit_tree() -> void:
	for k: Vector2i in _taches:
		WorkerThreadPool.wait_for_task_completion(_taches[k])
	_taches.clear()


func _poser_ruban(f: Array) -> void:
	if _taches.has(f[0]):
		WorkerThreadPool.wait_for_task_completion(_taches[f[0]])
		_taches.erase(f[0])
	if f[1].is_empty():
		return
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, f[1])
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = _mat_route
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	_rubans[f[0]] = n


## Dans un fil : ruban de sept points de large, qui suit le sol.
func _tisser(k: Vector2i) -> void:
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var couleurs := PackedColorArray()
	var faces := PackedInt32Array()
	for t: Dictionary in _cases[k]:
		var pts: PackedVector2Array = t.pts
		var h: float = t.w * 0.5
		var salee := 0.0
		if t.g in ["trunk", "primary", "secondary", "tertiary"]:
			salee = 1.0
		elif t.g in ["residential", "unclassified"]:
			salee = 0.45
		var rang := 0
		for i in pts.size():
			var dedans := Vector2i((pts[i] / CASE).floor()) == k
			if not dedans and rang == 0:
				continue
			# chaque case s'arrête sur le premier point de la suivante
			for j in (2 if dedans and i < pts.size() - 1 else 1):
				var q := pts[i] if j == 0 else (pts[i] + pts[i + 1]) * 0.5
				var s: float = t.cumul[i] if j == 0 else (t.cumul[i] + t.cumul[i + 1]) * 0.5
				var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
				var droite := Vector2(-d.y, d.x)
				var bits: int = int(t.m[i]) if i < t.m.length() else 0
				var ligne := sommets.size()
				for n in 7:
					var x: float = [-h - 1.35, -h - 0.6, -h, 0.0, h, h + 0.6, h + 1.35][n]
					var tas := 0.42 if bits & (1 if x < 0.0 else 2) and not t.has("pont") else 0.07
					var y: float = [-0.14, tas, 0.11, 0.15, 0.11, tas, -0.14][n]
					if t.has("pont") and n in [0, 6]:
						y = -0.7
						x = signf(x) * (h + 0.6)
					var w := q + droite * x
					sommets.append(Vector3(w.x, _hauteur(t, w, s) + y, w.y))
					uv.append(Vector2(x, s))
					uv2.append(Vector2(h, 0.0))
					couleurs.append(Color(salee, 0.0 if n in [2, 3, 4] else 1.0, 0.0))
				for n in 7:
					var o := sommets[ligne + mini(n + 1, 6)] - sommets[ligne + maxi(n - 1, 0)]
					var pente := 0.0
					if rang > 0:
						var e := sommets[ligne + n] - sommets[ligne + n - 7]
						pente = e.y / maxf(Vector2(e.x, e.z).length(), 0.5)
					var norm := o.cross(Vector3(d.x, pente, d.y)).normalized()
					normales.append(norm if norm.y > 0.0 else -norm)
				if rang > 0:
					for n in 6:
						var a := ligne - 7 + n
						faces.append_array(PackedInt32Array([a, a + 7, a + 1, a + 1, a + 7, a + 8]))
				rang += 1
			if not dedans:
				rang = 0
	var tableaux := []
	if not faces.is_empty():
		tableaux.resize(Mesh.ARRAY_MAX)
		tableaux[Mesh.ARRAY_VERTEX] = sommets
		tableaux[Mesh.ARRAY_NORMAL] = normales
		tableaux[Mesh.ARRAY_TEX_UV] = uv
		tableaux[Mesh.ARRAY_TEX_UV2] = uv2
		tableaux[Mesh.ARRAY_COLOR] = couleurs
		tableaux[Mesh.ARRAY_INDEX] = faces
	_verrou.lock()
	_faits.append([k, tableaux])
	_verrou.unlock()
