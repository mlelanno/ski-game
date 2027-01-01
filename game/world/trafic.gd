class_name Trafic
extends Node3D
## Routes réelles (OpenStreetMap), voitures garées et quelques voitures qui roulent.
## Le ruban des routes se construit par cases autour du joueur. Chaque voie est tracée une fois, écartée des murs et
## vérifiée avec la caisse entière ; une voie sans passage est fermée. L'essieu avant suit la voie, l'arrière est tiré.

const CASE := 256.0
const LOT := 64.0                 ## carré de voitures garées : assez petit pour que les lointaines s'allègent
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
## Station sans parc à son nom : premier pays reconnu dans sa fiche, sinon le parc français.
const PARCS_PAYS := {"Japon": "niseko", "États-Unis": "jackson_hole", "Canada": "jackson_hole", "Roumanie": "poiana_brasov"}
const A_GAUCHE := ["Japon", "Nouvelle-Zélande", "Australie", "Royaume-Uni", "Lesotho"]
## Longueur, empattement et rayon de roue, en mètres.
const COTES := {"clio": [4.12, 2.59, 0.325], "p208": [4.06, 2.54, 0.325], "duster": [4.34, 2.66, 0.355], "logan": [4.40, 2.65, 0.325],
	"nbox": [3.40, 2.52, 0.29], "jimny": [3.40, 2.25, 0.345], "hiace": [4.70, 2.57, 0.33], "forester": [4.66, 2.67, 0.36],
	"f150": [5.89, 3.69, 0.41], "4runner": [4.95, 2.85, 0.40], "stimbo": [4.0, 2.3, 0.27], "ebus": [6.6, 3.7, 0.36]}
const MAILLE := 16.0
const RIEN: PackedFloat32Array = []
const CHAUSSEE := 0.10            ## surface de la route au-dessus du sol nu : plus que la neige damée qu'elle recouvre
const ENFOUI := -0.16             ## bords et bouts finissent sous la neige
## Profil du bord : distance à la chaussée, hauteur sans bourrelet, hauteur avec.
const PROFIL: Array[Vector3] = [Vector3(-1.4, 0.10, 0.10), Vector3(-0.35, 0.10, 0.11), Vector3(0.1, 0.07, 0.24), Vector3(0.55, 0.02, 0.41), Vector3(1.05, -0.05, 0.38),
	Vector3(1.6, -0.11, 0.12), Vector3(2.1, -0.16, -0.16)]
const COUPE := 7.0                ## au plus, longueur de voie remplacée par la courbe du carrefour
const TRACE := 2                  ## cases de voies tracées autour du joueur
const SOUFFLE := 400              ## µs par image pour tracer les voies
const SOUFFLE_VIDE := 1200        ## de même tant que les voitures manquent autour du joueur
const SOUFFLE_SAUT := 2500        ## de même dans la seconde qui suit un changement d'endroit, sous le voile clair


class Voiture:
	var nom := &""
	var t: Dictionary              ## voie ou courbe de carrefour suivie
	var sens := 1                  ## toujours 1 : une voie est tracée dans le sens de la marche
	var s := 0.0                   ## avancée de l'essieu avant le long de `t`
	var ar := Vector2.ZERO         ## essieu arrière
	var p := Vector2.ZERO          ## milieu des essieux
	var cap := Vector2.RIGHT
	var v := 0.0
	var teinte := 0.0
	var tourne := 0.0              ## angle des roues, d'après la distance parcourue
	var braque := 0.0              ## braquage des roues avant
	var arret := 0.0               ## temps passé à l'arrêt
	var libre := 99.0              ## place devant le pare-chocs
	var tour := 0                  ## images avant le prochain regard devant
	var pres: Array = []           ## gens à quelques mètres, revus à chaque image
	var suite: Dictionary = {}     ## {t, sens} choisi pour la suite, ou vide au bout de la route
	var xf := Transform3D.IDENTITY


signal _reprise

var solids: Solids
var station: StationData
var monde: World                   ## donné par World : foule, heure
var voitures: Array[Voiture] = []
var garees: Array[Transform3D] = []
var _troncons: Array = []
var _noeuds := {}                  ## numéro de carrefour -> [[tronçon, sens de départ]]
var _cases := {}                   ## Vector2i(CASE) -> tronçons qui y passent
var _bouts := {}                   ## carrefour -> [[tronçon, 0 au départ ou 1 à l'arrivée]], toutes voies
var _mailles := {}                 ## case -> {Vector2i(MAILLE): segments}, pour `relief`
var _rubans := {}                  ## Vector2i -> MeshInstance3D, ou null pendant le calcul
var _faits: Array = []             ## [case, maillage, mailles] rendus par les fils de calcul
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
var _presse := 0.0                 ## secondes restantes après un changement d'endroit
var _tri := 0.0
var _r := RandomNumberGenerator.new()
var _file: Array = []              ## tronçons à tracer, puis voies dont il faut les sorties
var _trace := false                ## traçage en cours, d'une image à l'autre
var _fin := 0                      ## heure à laquelle il rend la main
var _prises := {}                  ## carrefour -> voiture qui le traverse
var _gauche := false
var _gabarit := Vector4.ZERO       ## plus grande longueur, empattement, largeur et hauteur du parc


## Au chargement, avant les images : la chaussée est damée, les arbres s'en écartent.
static func marquer(data: StationData, detail: PackedByteArray) -> void:
	var doc := Routes.lire(data.id)
	if doc.is_empty():
		return
	var voies: Array = doc.troncons.duplicate()
	for l: Dictionary in data.doc.get("liaisons", []):     # l'itinéraire balisé du jeu se skie : ni rocher ni congère
		var pas := []
		for i: int in l.line.size() - 1:
			var a := Vector2(l.line[i][0], l.line[i][1])
			var b := Vector2(l.line[i + 1][0], l.line[i + 1][1])
			var n := ceili(a.distance_to(b) / data.cell)
			for k in n:
				var q := a.lerp(b, float(k) / n)
				pas.append([q.x, q.y])
		voies.append({"p": pas, "w": 9.0})
	for t: Dictionary in voies:
		if t.get("t"):
			continue
		var r: float = t.w * 0.5 + 0.4
		for n: int in t.p.size():
			var q: Array = t.p[n]
			var u: Array = t.p[mini(n + 1, t.p.size() - 1)]
			var suite := Vector2(u[0] - q[0], u[1] - q[1])
			var c := int((q[0] + data.half.x) / data.cell)
			var l := int((q[1] + data.half.y) / data.cell)
			for j in range(maxi(l - 2, 0), mini(l + 4, data.rows)):
				for i in range(maxi(c - 2, 0), mini(c + 4, data.cols)):
					var o := Vector2(i * data.cell - data.half.x - q[0], j * data.cell - data.half.y - q[1])
					var d := maxf(o.distance_to(Geometry2D.get_closest_point_to_segment(o, Vector2.ZERO, suite)) - r, 0.0)
					var k := j * data.cols + i
					data.free[k] = mini(data.free[k], int(d * 4.0))
					detail[k * 4 + 2] = maxi(detail[k * 4 + 2], int(255.0 * smoothstep(15.0, 9.0, d)))   # « construit » : ni congère ni crête
	for g: Array in doc.garees:                             # ni rocher ni souche sur une place de parking
		var c := int((g[0] + data.half.x) / data.cell)
		var l := int((g[1] + data.half.y) / data.cell)
		for j in range(maxi(l - 1, 0), mini(l + 3, data.rows)):
			for i in range(maxi(c - 1, 0), mini(c + 3, data.cols)):
				var d := Vector2(i * data.cell - data.half.x - g[0], j * data.cell - data.half.y - g[1]).length() - 2.5 - data.cell * 0.7
				data.free[j * data.cols + i] = mini(data.free[j * data.cols + i], int(maxf(d, 0.0) * 4.0))
	if doc.get("arbres_total", -1) == data.nature.blocks.reduce(func(n: float, b: Array) -> float: return n + b[3], 0.0):
		for a: Array in doc.arbres:
			data.trees[int(a[0]) * 4] = int(a[1])
			data.trees[int(a[0]) * 4 + 1] = int(a[2])


func setup(data: StationData) -> void:
	station = data
	monde.snow.route = relief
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
	_mat.set_shader_parameter("roule", true)
	var pays := str(data.doc.get("country", ""))
	_gauche = A_GAUCHE.any(func(p: String) -> bool: return pays.contains(p))
	_parc = PARCS.tignes_val_disere
	for p: String in PARCS_PAYS:
		if pays.contains(p):
			_parc = PARCS[PARCS_PAYS[p]]
			break
	_parc = PARCS.get(data.id, _parc)
	for nom: String in _parc:
		var d: Array = Volumes.DURS[nom][1]
		_gabarit = _gabarit.max(Vector4(d[0][3], COTES[nom][1], d[0][2], d[-1][5]))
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
	for e in 2:
		_bouts.get_or_add(x.b if e else x.a, []).append([x, e])
	var ici := {}
	for q in pts:
		ici[Vector2i((q / CASE).floor())] = true
	for c: Vector2i in ici:
		if not _cases.has(c):
			_cases[c] = []
		_cases[c].append(x)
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
			solids.add_box(m.x, m.y, d.length() + 0.3, x.w + 0.6, d.angle(), y - 0.6, y + CHAUSSEE, "Un pont")


func _hauteur(x: Dictionary, q: Vector2, s: float) -> float:
	var y := station.height_at(q.x, q.y)
	if x.has("pont"):
		y = maxf(y, lerpf(x.pont.x, x.pont.y, clampf(s / x.long, 0.0, 1.0)))
	return y


## Vrai si une caisse garée mord sur la chaussée d'une route où l'on roule.
func _sur_la_voie(q: Vector2, cap: Vector2, demi: Vector2) -> bool:
	var c := Vector2i((q / CASE).floor())
	for j in range(-1, 2):
		for i in range(-1, 2):
			for t: Dictionary in _cases.get(c + Vector2i(i, j), []):
				if not t.auto:
					continue
				var bord := _gabarit.z * (0.5 if t.u else 1.0) + 0.3
				for k in range(1, t.pts.size()):
					var a: Vector2 = t.pts[k - 1]
					if a.distance_squared_to(q) > 200.0:
						continue
					var travers := demi.y * absf(cap.dot((t.pts[k] - a).normalized()))
					for l: float in [-1.0, 0.0, 1.0]:
						var m := q + cap * demi.x * l
						if m.distance_to(Geometry2D.get_closest_point_to_segment(m, a, t.pts[k])) < bord + travers:
							return true
	return false


## Voitures garées : une place sur deux, posées sur le sol, jamais dans un mur.
func _garer(places: Array) -> void:
	var mat := _mat.duplicate() as ShaderMaterial
	mat.set_shader_parameter("feux", 0.0)
	mat.set_shader_parameter("roule", false)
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
		var d: Array = Volumes.DURS[nom][1]
		var demi := Vector2(d[0][3], d[0][2]) * 0.5
		if not _passe(q, c, demi + Vector2(0.1, 0.1), xf.origin.y, d[-1][5]) or _sur_la_voie(q, c, demi):
			continue
		for v in Volumes.monde(StringName(nom), xf):
			solids.add_box(v.x, v.z, v.long, v.large, v.angle, v.bas - 0.3, v.haut, v.nom)
		garees.append(xf)
		var cle := Vector2i((q / LOT).floor())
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

## Pendant le chargement, dans son fil : routes et voies autour de `ou`, pour que la première image n'attende rien.
func preparer(ou: Vector3) -> void:
	if _troncons.is_empty():
		return
	_derouler(ou)
	for k: Vector2i in _taches:
		WorkerThreadPool.wait_for_task_completion(_taches[k])
	_taches.clear()
	while not _faits.is_empty():
		_poser_ruban(_faits.pop_back())
	_fin = 1 << 60
	_tracer_tout()


func advance(delta: float, focus: Vector3) -> void:
	if _troncons.is_empty():
		return
	var saut := focus.distance_to(_joueur) > 150.0
	_joueur = focus
	for s in _corps:
		solids.retire(s)
	_corps.clear()
	_presse = 1.0 if saut else _presse - delta
	_derouler(focus)
	_fin = Time.get_ticks_usec() + (SOUFFLE_SAUT if _presse > 0.0 else SOUFFLE_VIDE if voitures.size() * 2 < _voulues() else SOUFFLE)
	if _trace:
		_reprise.emit()
	elif not _file.is_empty():
		_tracer_tout()
	_circuler(delta, saut)
	for nom: String in ["track_near", "track_near_rect", "track_mid", "track_mid_rect"]:     # les traces passent aussi sur la route
		var x: Variant = monde.terrain.material.get_shader_parameter(nom)
		if x != _mat_route.get_shader_parameter(nom):
			_mat_route.set_shader_parameter(nom, x)
	var combien := {}
	for a in voitures:
		var nom := String(a.nom)
		var k: int = combien.get(nom, 0)
		var m: MultiMesh = _lots[nom].multimesh
		m.set_instance_transform(k, a.xf)
		m.set_instance_custom_data(k, Color(a.tourne, a.braque, 3.0, a.teinte))
		combien[nom] = k + 1
	for nom: String in _lots:
		var n: MultiMeshInstance3D = _lots[nom]
		var k: int = combien.get(nom, 0)
		if n.multimesh.visible_instance_count != k:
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
	if voitures.size() < voulues and (_nouvelle <= 0.0 or _presse > 0.4):
		_nouvelle = 0.4
		for essai in (12 if _presse > 0.4 else 4):
			_naitre(_presse > 0.4)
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
			for n: int in _prises.keys():
				if _prises[n] == a:
					_prises.erase(n)


# ---------------------------------------------------------------- voies

func _souffler() -> void:
	if Time.get_ticks_usec() > _fin:
		await _reprise


## Trace les voies en attente, une fraction de milliseconde par image.
func _tracer_tout() -> void:
	_trace = true
	while not _file.is_empty():
		var x: Dictionary = _file.pop_front()
		if x.has("sorties"):
			continue
		if x.has("x"):
			await _sortir(x)
			continue
		if not x.has("voies"):
			await _tracer(x)
		_file = x.voies + _file                            # ouvertes aussitôt : on y roule sans attendre les autres
	_trace = false


func _tracer(x: Dictionary) -> void:
	var r := []
	for sens: int in ([1] if x.u else [1, -1]):
		r.append(await _voie_libre(x, sens))
	if r.size() == 2 and not r[0].is_empty() and not r[1].is_empty():
		var n: int = r[0].pts.size()
		var m: int = r[1].pts.size()
		for k in range(0, n, 2):                       # deux voies trop serrées pour se croiser : sens unique
			if absf((r[1].pts[clampi(m - 1 - k * m / n, 0, m - 1)] - r[0].pts[k]).cross(r[0].dirs[k])) < _gabarit.z + 0.05:
				r[1] = {}
				break
	x.voies = r.filter(func(v: Dictionary) -> bool: return not v.is_empty())


## Voie d'un tronçon dans un sens, décalée là où un mur dépasse ; vide si la caisse ne passe pas.
func _voie_libre(x: Dictionary, sens: int) -> Dictionary:
	var pts: PackedVector2Array = x.pts.duplicate()
	if sens < 0:
		pts.reverse()
	var debut: int = x.a if sens > 0 else x.b
	var bout: int = x.b if sens > 0 else x.a
	var coupe := minf(COUPE, x.long * 0.4)
	pts = _echantillons(pts, 1.0)
	for tour in 8:
		pts = _lisser(pts, 1)
		await _souffler()
	pts = _tronque(pts, coupe if _noeuds.get(debut, []).size() > 1 else 0.0, coupe if _noeuds.get(bout, []).size() > 1 else 0.0)
	var ecart := maxf(x.w * 0.25, _gabarit.z * 0.5 + 0.15) if not x.u else 0.0
	var bord := maxf(x.w * 0.5 - _gabarit.z * 0.35, ecart)
	var n := pts.size()
	var libre := PackedFloat32Array()
	libre.resize(n)
	var demi := Vector2(_gabarit.x * 0.5, _gabarit.z * 0.5 + 0.35)
	var droite := true
	for k in n:
		if Time.get_ticks_usec() > _fin:
			await _reprise
		var d := _dir(pts, k)
		var y := _hauteur(x, pts[k], _le_long(x, pts[k]) if x.has("pont") else 0.0)
		libre[k] = INF
		for e in 16:                                   # 0, puis vers l'axe et vers le bord par pas de 30 cm
			var o := ecart + float((e + 1) / 2) * (-0.3 if e % 2 == 1 else 0.3)
			if absf(o) <= bord + 0.01 and _passe(pts[k] + _cote(d) * o, d, demi, y, _gabarit.w):
				libre[k] = o - ecart
				break
		if libre[k] == INF:
			return {}
		droite = droite and libre[k] == 0.0
	var glisse := libre.duplicate()                    # le décalage s'amorce de loin
	if not droite:
		for k in n:
			if Time.get_ticks_usec() > _fin:
				await _reprise
			for j in range(maxi(k - 14, 0), mini(k + 15, n)):
				var part := absf(libre[j]) - maxf(absf(j - k) - 3.0, 0.0) * 0.15
				if part > absf(glisse[k]):
					glisse[k] = signf(libre[j]) * part
	var voie := PackedVector2Array()
	for k in n:
		voie.append(pts[k] + _cote(_dir(pts, k)) * (ecart + glisse[k]))
	await _souffler()
	voie = _lisser(voie, 3)
	await _souffler()
	var r := await _rail(voie, x, [x])
	r.x = x
	r.noeud = bout
	r.carrefour = _bouts.get(bout, []).filter(func(e: Array) -> bool: return e[0].auto).size() > 2 or _coude(bout)     # sens uniques qui débouchent compris
	r.prise = _groupe(bout)
	return r if await _balaye(voie, x, _gabarit.x) else {}


static func _dir(pts: PackedVector2Array, k: int) -> Vector2:
	return (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()


## Le côté où l'on roule.
func _cote(d: Vector2) -> Vector2:
	return Vector2(d.y, -d.x) if _gauche else Vector2(-d.y, d.x)


## Des carrefours à moins de 18 m l'un de l'autre n'en font qu'un : leurs virages se recouvrent.
func _groupe(noeud: int) -> int:
	var vus: Array[int] = [noeud]
	for n in vus:
		for e: Array in _noeuds.get(n, []):
			if e[0].long < 18.0:
				for m: int in [e[0].a, e[0].b]:
					if not vus.has(m):
						vus.append(m)
	return vus.min()


## Deux routes bout à bout en angle : on ne s'y croise pas, pas plus que dans un carrefour.
func _coude(noeud: int) -> bool:
	var d: Array[Vector2] = []
	for e: Array in _noeuds.get(noeud, []):
		var p: PackedVector2Array = e[0].pts
		d.append(p[0].direction_to(p[1]) if e[1] > 0 else p[-1].direction_to(p[-2]))
	return d.size() == 2 and d[0].dot(d[1]) > -0.8


## Courbes de carrefour qui partent du bout de cette voie, et leur poids au tirage.
func _sortir(r: Dictionary) -> void:
	var sorties := []
	for e: Array in _noeuds.get(r.noeud, []):
		var x: Dictionary = e[0]
		if is_same(x, r.x) or x.a == x.b:
			continue
		if not x.has("voies"):
			await _tracer(x)
		for v: Dictionary in x.voies:
			if v.noeud != (x.b if e[1] > 0 else x.a):
				continue
			var droit: float = r.dirs[-1].dot(v.dirs[0])
			if droit < -0.25:
				continue
			var c := await _raccord(r, v)
			if c.is_empty():
				continue
			var poids := (0.3 if x.g == "service" else 1.0) * (0.4 + maxf(droit, 0.0) * 2.0)
			if x.long < 40.0 and _noeuds.get(v.noeud, []).size() < 2:
				poids *= 0.05                                      # pas dans une impasse
			sorties.append([c, poids])
	r.sorties = sorties


func _raccord(a: Dictionary, b: Dictionary) -> Dictionary:
	var p: Vector2 = a.pts[-1]
	var q: Vector2 = b.pts[0]
	var avant := _bout(a.pts, 8.0, true)
	var apres := _bout(b.pts, 8.0, false)
	for bras: float in [0.4, 0.28, 0.55]:
		var m := p.distance_to(q) * bras
		var n := maxi(ceili(p.distance_to(q) / 0.7), 3)
		var c := PackedVector2Array()
		for i in n + 1:
			c.append(p.bezier_interpolate(p + a.dirs[-1] * m, q - b.dirs[0] * m, q, float(i) / n))
		var tout := avant.duplicate()
		tout.append_array(c.slice(1))
		tout.append_array(apres.slice(1))
		var r := await _rail(c, a.x, [a.x, b.x])
		r.v = minf(a.v, b.v)
		if await _balaye(tout, r, _longueur(avant) * 0.5):
			r.apres = b
			r.noeud = b.noeud
			return r
	return {}


## Fiche d'une voie : points, directions, abscisses, allure permise par la courbure ; hauteurs si elle touche un pont.
func _rail(pts: PackedVector2Array, x: Dictionary, sur: Array) -> Dictionary:
	var n := pts.size()
	var dirs := PackedVector2Array()
	var cumul := PackedFloat32Array([0.0])
	for i in n:
		dirs.append(_dir(pts, i))
		if i > 0:
			cumul.append(cumul[-1] + pts[i].distance_to(pts[i - 1]))
	var r := {"pts": pts, "dirs": dirs, "cumul": cumul, "long": cumul[-1], "v": x.v, "g": x.g}
	var allure := PackedFloat32Array()
	await _souffler()
	for i in n:
		var a := maxi(i - 2, 0)
		var b := mini(i + 2, n - 1)
		var courbe := absf(dirs[a].angle_to(dirs[b])) / maxf(cumul[b] - cumul[a], 0.5)
		allure.append(maxf(sqrt(1.5 / maxf(courbe, 0.002)), 2.4))     # 1,5 m/s² de côté au plus : on est sur la neige
	r.allure = allure
	for t: Dictionary in sur:
		if t.has("pont"):
			var y: PackedFloat32Array = r.get("pont", PackedFloat32Array())
			if y.is_empty():
				y.resize(n)
				y.fill(-1e9)
			for i in n:
				if Time.get_ticks_usec() > _fin:
					await _reprise
				var u := _le_long(t, pts[i])
				if u > 0.0 and u < t.long:
					y[i] = maxf(y[i], lerpf(t.pont.x, t.pont.y, u / t.long))
			r.pont = y
	return r


## Le véhicule le plus encombrant du parc suit ces points, l'arrière tiré par l'avant : passe-t-il partout ?
func _balaye(pts: PackedVector2Array, ou: Dictionary, depuis: float) -> bool:
	var ar := pts[0] - (pts[1] - pts[0]).normalized() * _gabarit.y
	var demi := Vector2(_gabarit.x, _gabarit.z) * 0.5 + Vector2(0.1, 0.18)
	var s := 0.0
	var vu := -9.0
	for i in range(1, pts.size()):
		var pas := pts[i].distance_to(pts[i - 1])
		var parts := ceili(pas / 0.35)
		for k in parts:
			var f := pts[i - 1].lerp(pts[i], (k + 1.0) / parts)
			var cap := (f - ar).normalized()
			ar = f - cap * _gabarit.y
			s += pas / parts
			if absf(cap.angle_to(pts[i] - pts[i - 1])) > 0.85:
				return false                               # trop serré pour les roues
			if s < depuis or s - vu < 0.7:
				continue
			vu = s
			if Time.get_ticks_usec() > _fin:
				await _reprise
			var m := (f + ar) * 0.5
			var y := station.height_at(m.x, m.y)
			if ou.has("pont"):
				y = _hauteur(ou, m, _le_long(ou, m)) if ou.pont is Vector2 else maxf(y, ou.pont[ou.pont.size() / 2])
			if (pts.size() < 60 and _hors(pts, m) > 0.76) or not _passe(m, cap, demi, y, _gabarit.w + 0.15):
				return false
	return true


## Distance d'un point à une voie.
static func _hors(pts: PackedVector2Array, m: Vector2) -> float:
	var d := INF
	for i in range(1, pts.size()):
		d = minf(d, m.distance_squared_to(Geometry2D.get_closest_point_to_segment(m, pts[i - 1], pts[i])))
	return sqrt(d)


## Vrai si une caisse orientée (demi-longueur, demi-largeur) posée à la hauteur `y` ne touche aucun volume fixe.
func _passe(c: Vector2, d: Vector2, demi: Vector2, y: float, haut: float) -> bool:
	var g := Vector2(-d.y, d.x)
	for s in solids.near(c.x, c.y, demi.length(), false):    # le sous-bois ne pousse pas sur la chaussée
		if s.top < y + 0.3 or s.bottom > y + haut:
			continue
		var o := s.center - c
		var l := Vector2(o.dot(d), o.dot(g))
		if s.kind == Solids.Kind.ROUND:
			if (l - l.clamp(-demi, demi)).length() >= s.half.x:
				continue
		else:
			var u := Vector2.from_angle(s.angle)
			var cu := absf(u.dot(d))
			var su := absf(u.dot(g))
			if absf(l.x) >= demi.x + s.half.x * cu + s.half.y * su or absf(l.y) >= demi.y + s.half.x * su + s.half.y * cu \
					or absf(o.dot(u)) >= s.half.x + demi.x * cu + demi.y * su or absf(o.cross(u)) >= s.half.y + demi.x * su + demi.y * cu:
				continue
		if s.label != "Quelqu'un" and s.label != "La motoneige" and not _corps.has(s) and not (monde and monde.lifts._mobiles.has(s)):
			return false
	return true


static func _longueur(pts: PackedVector2Array) -> float:
	var r := 0.0
	for i in range(1, pts.size()):
		r += pts[i].distance_to(pts[i - 1])
	return r


static func _echantillons(pts: PackedVector2Array, pas: float) -> PackedVector2Array:
	var r := PackedVector2Array()
	for i in range(1, pts.size()):
		var n := maxi(ceili(pts[i].distance_to(pts[i - 1]) / pas), 1)
		for k in n:
			r.append(pts[i - 1].lerp(pts[i], float(k) / n))
	r.append(pts[-1])
	return r


static func _lisser(pts: PackedVector2Array, tours: int) -> PackedVector2Array:
	for t in tours:
		var r := pts.duplicate()
		for i in range(1, pts.size() - 1):
			r[i] = (pts[i - 1] + pts[i] * 2.0 + pts[i + 1]) * 0.25
		pts = r
	return pts


## Enlève `a` mètres au début et `b` à la fin.
static func _tronque(pts: PackedVector2Array, a: float, b: float) -> PackedVector2Array:
	for coupe: float in [a, b]:
		var reste := coupe
		while reste > 0.0:
			var d := pts[0].distance_to(pts[1])
			if d <= reste and pts.size() > 2:
				pts.remove_at(0)
				reste -= d
			else:
				pts[0] = pts[0].lerp(pts[1], minf(reste / maxf(d, 0.01), 0.8))
				break
		pts.reverse()
	return pts


static func _bout(pts: PackedVector2Array, long: float, fin: bool) -> PackedVector2Array:
	var trop := maxf(_longueur(pts) - long, 0.0)
	return _tronque(pts.duplicate(), trop if fin else 0.0, 0.0 if fin else trop)


## Abscisse du point de l'axe le plus proche.
func _le_long(x: Dictionary, q: Vector2) -> float:
	var mieux := INF
	var r := 0.0
	for i in range(1, x.pts.size()):
		var o := Geometry2D.get_closest_point_to_segment(q, x.pts[i - 1], x.pts[i])
		if o.distance_squared_to(q) < mieux:
			mieux = o.distance_squared_to(q)
			r = x.cumul[i - 1] + o.distance_to(x.pts[i - 1])
	return r


## Ce qui a été tracé jusqu'ici, pour les essais.
func bilan() -> String:
	var faits := _troncons.filter(func(x: Dictionary) -> bool: return x.has("voies"))
	return "%d tronçons tracés, %d fermés, %d à une seule voie" % [faits.size(),
		faits.filter(func(x: Dictionary) -> bool: return x.voies.is_empty()).size(),
		faits.filter(func(x: Dictionary) -> bool: return x.voies.size() == 1 and not x.u).size()]


# ---------------------------------------------------------------- conduite

func _naitre(saut: bool) -> void:
	var q := Vector2(_joueur.x, _joueur.z) + Vector2.from_angle(_r.randf() * TAU) * _r.randf_range(50.0, LOIN)
	var ici: Array = _cases.get(Vector2i((q / CASE).floor()), [])
	if ici.is_empty():
		return
	var x: Dictionary = ici[_r.randi() % ici.size()]
	if not x.auto or x.long < 30.0 or (x.g == "service" and _r.randf() < 0.8) or x.get("voies", []).is_empty():
		return
	var t: Dictionary = x.voies[_r.randi() % x.voies.size()]
	if t.long < 19.0 or not t.has("sorties"):
		return
	var a := Voiture.new()
	a.nom = StringName(_parc[_r.randi() % _parc.size()])
	a.t = t
	a.s = _r.randf_range(8.0, t.long - 10.0)
	var ou: Vector2 = _voie(t, 1, a.s)[0]
	var o := station.ground(ou.x, ou.y) + Vector3.UP
	var d := o.distance_to(_joueur)
	if d < 45.0 or d > LOIN:
		return
	if not saut and d < 330.0 and monde.foule._visible(o) and not monde.foule._masque(o):
		return
	for b in voitures:
		if b.p.distance_to(ou) < 20.0:
			return
	for g in monde.foule._tous():
		if g.s.pos.distance_to(o) < 15.0:
			return
	var e: float = COTES[String(a.nom)][1]
	var depart := _voie(t, 1, a.s - 8.0)
	a.ar = depart[0] - depart[1] * e
	for k in 17:                                            # l'arrière a déjà suivi l'avant
		var f: Vector2 = _voie(t, 1, a.s - 8.0 + k * 0.5)[0]
		a.ar = f - (f - a.ar).normalized() * e
	a.teinte = Modeles.teintes(0, _teinte())
	a.v = t.v * 0.4
	a.suite = _choisir(a)
	_avancer(a, 0.0, 1.0)
	voitures.append(a)


## Point et direction d'une voie tracée, à `s` mètres de son début.
func _voie(t: Dictionary, _sens: int, s: float) -> Array:
	var c: PackedFloat32Array = t.cumul
	var u := clampf(s, 0.0, t.long)
	var i := clampi(c.bsearch(u), 1, c.size() - 1)
	var k := (u - c[i - 1]) / maxf(c[i] - c[i - 1], 0.001)
	return [t.pts[i - 1].lerp(t.pts[i], k), t.dirs[i - 1].lerp(t.dirs[i], k).normalized()]


func _choisir(a: Voiture) -> Dictionary:
	if a.t.has("apres"):
		return {"t": a.t.apres, "sens": 1}
	var total := 0.0
	for c: Array in a.t.get("sorties", []):
		total += c[1]
	var tire := _r.randf() * total
	for c: Array in a.t.get("sorties", []):
		tire -= c[1]
		if tire <= 0.0:
			return {"t": c[0], "sens": 1}
	return {}


func _conduire(a: Voiture, dt: float) -> void:
	var cotes: Array = COTES[String(a.nom)]
	var nez: float = (cotes[0] - cotes[1]) * 0.5
	var voulue: float = a.t.v * 0.72                            # sur la neige, on lève le pied
	for k: float in [0.0, 4.0, 9.0, 15.0, 22.0, 30.0]:          # virage qui vient
		voulue = minf(voulue, sqrt(_allure(a, k) ** 2 + 2.6 * k))
	a.tour -= 1
	if a.tour <= 0:
		a.tour = 4 if a.p.distance_squared_to(Vector2(_joueur.x, _joueur.z)) < 10000.0 else 10     # au loin, on regarde devant soi moins souvent
		a.libre = _libre(a)
		if a.suite.is_empty():
			a.suite = _choisir(a)
	elif not a.pres.is_empty() and _contre(a):
		a.libre = 0.0
	var reste: float = a.t.long - a.s
	if a.suite.is_empty():
		voulue = minf(voulue, sqrt(2.4 * maxf(reste - nez - 1.5, 0.0)))
	elif a.t.get("carrefour", false) and reste < 5.0 + nez + a.v * a.v * 0.25:
		var pris: Voiture = _prises.get(a.t.prise)               # une voiture à la fois dans un carrefour
		if pris == null or pris == a:
			_prises[a.t.prise] = a
		else:
			voulue = minf(voulue, sqrt(4.4 * maxf(reste - nez - 0.5, 0.0)))
	voulue = minf(voulue, sqrt(4.4 * maxf(a.libre - 2.2, 0.0)))
	a.v = move_toward(a.v, voulue, dt * (1.3 if voulue > a.v else 4.5 if a.libre > 0.4 else 14.0))
	if voulue < 0.05 and a.v < 0.3:
		a.v = 0.0
	a.arret = a.arret + dt if a.v < 0.2 else 0.0
	_avancer(a, a.v * dt, dt)


## L'essieu avant suit la voie, l'arrière est tiré ; les roues tournent de la distance parcourue.
func _avancer(a: Voiture, d: float, dt: float) -> void:
	var cotes: Array = COTES[String(a.nom)]
	var e: float = cotes[1]
	a.s += d
	a.libre -= d
	while a.s >= a.t.long and not a.suite.is_empty():
		a.s -= a.t.long
		a.t = a.suite.t
		a.suite = _choisir(a)
	a.s = minf(a.s, a.t.long)
	if not a.t.has("apres") and a.s > cotes[0]:                  # tout entière sortie du carrefour
		for n: int in _prises.keys():
			if _prises[n] == a and (n != a.t.prise or a.t.long - a.s > 40.0):
				_prises.erase(n)
	var ici := _voie(a.t, 1, a.s)
	var f: Vector2 = ici[0]
	a.cap = (f - a.ar).normalized()
	a.ar = f - a.cap * e
	a.p = (f + a.ar) * 0.5
	a.tourne = fposmod(a.tourne + d / float(cotes[2]), TAU)
	a.braque = lerpf(a.braque, clampf(-a.cap.angle_to(ici[1]), -0.6, 0.6), 1.0 - exp(-dt * 8.0))
	var yf := station.height_at(f.x, f.y)
	var yr := station.height_at(a.ar.x, a.ar.y)
	var g := Vector2(a.cap.y, -a.cap.x) * 0.8
	var travers := (station.height_at(a.p.x + g.x, a.p.y + g.y) - station.height_at(a.p.x - g.x, a.p.y - g.y)) / 1.6
	if a.t.has("pont"):
		var bas := maxf(yf, yr)
		yf = maxf(yf, _tablier(a.t, a.s))
		yr = maxf(yr, _tablier(a.t, a.s - e))
		if maxf(yf, yr) > bas + 0.2:
			travers = 0.0
	a.xf = _repere(a.p, a.cap, (yf - yr) / e, travers, (yf + yr) * 0.5 + CHAUSSEE)


func _tablier(t: Dictionary, s: float) -> float:
	var c: PackedFloat32Array = t.cumul
	var u := clampf(s, 0.0, t.long)
	var i := clampi(c.bsearch(u), 1, c.size() - 1)
	return lerpf(t.pont[i - 1], t.pont[i], (u - c[i - 1]) / maxf(c[i] - c[i - 1], 0.001))


## Voie et abscisse à `d` mètres devant l'essieu avant, au plus deux voies plus loin.
func _plus_loin(a: Voiture, d: float) -> Array:
	var t := a.t
	var s := a.s + d
	if s > t.long and not a.suite.is_empty():
		s -= t.long
		t = a.suite.t
		if s > t.long and t.has("apres"):
			s -= t.long
			t = t.apres
	return [t, s]


func _devant(a: Voiture, d: float) -> Array:
	var r := _plus_loin(a, d)
	return _voie(r[0], 1, r[1])


func _allure(a: Voiture, d: float) -> float:
	var r := _plus_loin(a, d)
	return r[0].allure[mini(r[0].cumul.bsearch(minf(r[1], r[0].long)), r[0].allure.size() - 1)]


## Quelqu'un contre la carrosserie, ou qui y sera d'ici 0,6 s à ce train : on ne bouge plus.
func _contre(a: Voiture) -> bool:
	for g in a.pres:
		var q := Vector2(g.s.pos.x, g.s.pos.z) - a.p
		var marge := 0.55 if g.v > 0.3 else 0.2
		var demi := Vector2(float(COTES[String(a.nom)][0]) * 0.5 + marge + 0.1, float(Volumes.DURS[String(a.nom)][1][0][2]) * 0.5 + marge)
		var va := Vector2(-sin(g.s.yaw), -cos(g.s.yaw)) * float(g.v) - a.cap * a.v
		for t: float in [0.0, 0.15, 0.3, 0.45, 0.6]:
			var ici := q + va * t
			if absf(ici.dot(a.cap)) < demi.x and absf(ici.cross(a.cap)) < demi.y:
				return true
	return false


## Distance libre devant le pare-chocs, jusqu'à la première personne ou voiture dans le passage de la caisse.
func _libre(a: Voiture) -> float:
	var nez: float = (COTES[String(a.nom)][0] - COTES[String(a.nom)][1]) * 0.5
	var large: float = Volumes.DURS[String(a.nom)][1][0][2] * 0.5
	var portee := 7.0 + a.v + a.v * a.v * 0.25
	var genes: Array[Vector3] = []                          # x, z, place qu'il faut
	if absf(_joueur.y - a.xf.origin.y) < 3.0:
		genes.append(Vector3(_joueur.x, _joueur.z, large + 0.8))
	a.pres.clear()
	for g in monde.foule._tous():
		var o: Vector3 = g.s.pos - a.xf.origin
		if absf(o.x) < portee + 3.0 and absf(o.z) < portee + 3.0 and absf(o.y) < 3.0:
			a.pres.append(g)
			for t: float in ([0.0, 0.6, 1.2] if g.v > 0.3 else [0.0]):      # là où elle sera dans un instant
				genes.append(Vector3(g.s.pos.x - sin(g.s.yaw) * g.v * t, g.s.pos.z - cos(g.s.yaw) * g.v * t, large + 0.8))
	if _contre(a):
		return 0.0
	for b in voitures:
		if b == a or b.p.distance_to(a.p) > portee + 6.0:
			continue
		var l: float = Volumes.DURS[String(b.nom)][1][0][2] * 0.5
		var marge := large + l + (0.02 if b.cap.dot(a.cap) < -0.5 else 0.1)
		for k: float in [-0.5, -0.2, 0.2, 0.5]:
			var q := b.p + b.cap * (float(COTES[String(b.nom)][0]) - l) * k
			genes.append(Vector3(q.x, q.y, marge))
	var d := 0.5
	while d < portee and not genes.is_empty():
		var ici: Vector2 = _devant(a, d)[0]
		for g in genes:
			if ici.distance_squared_to(Vector2(g.x, g.y)) < g.z * g.z:
				return maxf(d - nez, 0.0)
		d += 1.0
	return 99.0


# ---------------------------------------------------------------- ruban des routes

func _derouler(focus: Vector3) -> void:
	_verrou.lock()
	var fait: Array = _faits.pop_front() if not _faits.is_empty() else []
	_verrou.unlock()
	if not fait.is_empty():                                 # une case par image
		_poser_ruban(fait)
	var c := Vector2i((Vector2(focus.x, focus.z) / CASE).floor())
	if c == _case:
		return
	_case = c
	var neufs := []
	for k: Vector2i in _autour(c, TRACE):
		for x: Dictionary in _cases.get(k, []):
			if x.auto and not x.has("voies"):
				neufs.append(x)
	_file = neufs + _file
	var n := ceili(LOIN_ROUTE / CASE)
	for k: Vector2i in _rubans.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > n + 1 and _rubans[k] != null:
			(_rubans[k] as Node).queue_free()
			_rubans.erase(k)
			_mailles.erase(k)
	for k: Vector2i in _autour(c, n):
		if _cases.has(k) and not _rubans.has(k):
			_rubans[k] = null
			_taches[k] = WorkerThreadPool.add_task(_tisser.bind(k), maxi(absi(k.x - c.x), absi(k.y - c.y)) < 2)


## Cases à `n` rangs au plus de `c`, les plus proches d'abord.
func _autour(c: Vector2i, n: int) -> Array[Vector2i]:
	var r: Array[Vector2i] = []
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			r.append(Vector2i(i, j))
	r.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	for i in r.size():
		r[i] += c
	return r


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_EXIT_TREE or quoi == NOTIFICATION_PREDELETE:      # une station abandonnée au chargement n'entre jamais en scène
		_vider()


func _vider() -> void:
	for k: Vector2i in _taches:
		WorkerThreadPool.wait_for_task_completion(_taches[k])
	_taches.clear()
	_bouts.clear()
	voitures.clear()
	_prises.clear()
	_file.clear()
	for x: Dictionary in _troncons:          # les voies se tiennent l'une l'autre : à défaire pour libérer la mémoire
		for v: Dictionary in x.get("voies", []):
			v.clear()
		x.erase("voies")
	_case = Vector2i.MAX


func _poser_ruban(f: Array) -> void:
	if _taches.has(f[0]):
		WorkerThreadPool.wait_for_task_completion(_taches[f[0]])
		_taches.erase(f[0])
	_mailles[f[0]] = f[2]
	if f[1] == null:
		return
	var n := MeshInstance3D.new()
	n.mesh = f[1]
	n.material_override = _mat_route
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	_rubans[f[0]] = n


## Bout d'un tronçon : seul il meurt dans la neige, à deux il se raccorde d'équerre, à plus un disque ferme le carrefour.
func _raccorde(x: Dictionary, e: int) -> Dictionary:
	var l: Array = _bouts[x.b if e else x.a]
	var m := _sortant(x, e)
	var r := {"vie": 1.0, "dir": -m if e else m, "h": x.w * 0.5, "tas": 0, "net": 1.0}
	if l.size() == 1:
		r.vie = 0.0
	elif l.size() == 2:
		var y: Array = l[1] if is_same(l[0][0], x) and l[0][1] == e else l[0]
		var o := _sortant(y[0], y[1])
		if m.dot(o) < -0.5:
			r.dir = (o - m if e else m - o).normalized()
			r.h = (x.w + y[0].w) * 0.25
			var a := int(x.m.right(1) if e else x.m.left(1))
			var b := int(y[0].m.right(1) if y[1] else y[0].m.left(1))
			r.tas = a & (b if y[1] != e else (b >> 1 | (b & 1) << 1))
	else:                                                   # l'axe principal traverse, les autres passent dessous et perdent leurs traces
		r.net = 0.0
		var mieux := 0.0
		for i in l.size():
			for j in i:
				var o := _sortant(l[i][0], l[i][1])
				var p := _sortant(l[j][0], l[j][1])
				var note: float = l[i][0].w + l[j][0].w - o.dot(p)
				if o.dot(p) > -0.85 or note <= mieux:
					continue
				mieux = note
				r.net = 0.0
				r.dir = -m if e else m
				for y: Array in [[l[i], p], [l[j], o]]:
					if is_same(y[0][0], x) and y[0][1] == e:
						r.net = 1.0
						r.dir = (y[1] - m if e else m - y[1]).normalized()
	return r


static func _sortant(x: Dictionary, e: int) -> Vector2:
	return (x.pts[-2] - x.pts[-1] if e else x.pts[1] - x.pts[0]).normalized()


## Axe arrondi d'un tronçon, un point tous les 3 m : direction, demi-largeur, bourrelets de chaque côté, fondu du bout.
func _axe(x: Dictionary) -> Dictionary:
	var pts: PackedVector2Array = x.pts
	var n := pts.size()
	var q := PackedVector2Array()
	var s := PackedFloat32Array()
	var tas := [PackedFloat32Array(), PackedFloat32Array()]
	for i in n:
		var bits: int = int(x.m[i]) if i < x.m.length() and not x.has("pont") else 0
		q.append(pts[i])
		s.append(x.cumul[i])
		tas[0].append(bits & 1)
		tas[1].append(bits >> 1)
		if i < n - 1:
			q.append(pts[i].cubic_interpolate(pts[i + 1], pts[maxi(i - 1, 0)], pts[mini(i + 2, n - 1)], 0.5))
			s.append((x.cumul[i] + x.cumul[i + 1]) * 0.5)
			var b2: int = int(x.m[i + 1]) if i + 1 < x.m.length() and not x.has("pont") else 0
			tas[0].append(bits & b2 & 1)
			tas[1].append((bits & b2) >> 1)
	var a := _raccorde(x, 0)
	var b := _raccorde(x, 1)
	n = q.size()
	for i in range(1, n - 1):                               # pas de tas là où le virage est trop serré pour lui
		var k0 := maxi(i - 2, 0)
		var k1 := mini(i + 2, n - 1)
		var courbe := (q[i] - q[k0]).angle_to(q[k1] - q[i]) * 2.0 / maxf(s[k1] - s[k0], 0.5)
		var c := 1 if courbe > 0.0 else 0
		tas[c][i] *= smoothstep(0.0, 1.0, 0.85 / maxf(absf(courbe), 0.001) - x.w * 0.5 - PROFIL[-1].x)
	for c in 2:                                             # le tas naît et meurt sur une dizaine de mètres
		for tour in 4:
			var v: PackedFloat32Array = tas[c]
			var r := v.duplicate()
			for i in n:
				var g := v[i - 1] if i > 0 else float(a.tas >> c & 1)
				var d := v[i + 1] if i < n - 1 else float(b.tas >> c & 1)
				r[i] = minf(v[i], minf(g, d)) if tour == 0 else (g + v[i] * 2.0 + d) * 0.25
			tas[c] = r
	var dirs := PackedVector2Array()
	var h := PackedFloat32Array()
	var vie := PackedFloat32Array()
	var net := PackedFloat32Array()
	for i in n:
		dirs.append(a.dir if i == 0 else b.dir if i == n - 1 else _dir(q, i))
		var u := s[i]
		var v: float = x.long - s[i]
		h.append(lerpf(a.h, x.w * 0.5, minf(u / 8.0, 1.0)) if u < v else lerpf(b.h, x.w * 0.5, minf(v / 8.0, 1.0)))
		vie.append(lerpf(a.vie, 1.0, smoothstep(0.0, 11.0, u)) * lerpf(b.vie, 1.0, smoothstep(0.0, 11.0, v)))
		net.append(lerpf(a.net, 1.0, smoothstep(3.0, 12.0, u)) * lerpf(b.net, 1.0, smoothstep(3.0, 12.0, v)))
	var lim := [PackedFloat32Array(), PackedFloat32Array()]
	for i in n:                                             # épingle : chaque branche s'arrête à mi-chemin de l'autre
		var place := [INF, INF]
		for j in range(maxi(i - 40, 0), mini(i + 41, n)):
			var d := q[i].distance_to(q[j])
			if d < h[i] + h[j] + PROFIL[-1].x and absf(s[i] - s[j]) > maxf(d * 1.6, 6.0):
				var c := 1 if dirs[i].cross(q[j] - q[i]) > 0.0 else 0
				place[c] = minf(place[c], d * 0.5)
		for c in 2:
			lim[c].append(place[c])
			if place[c] < INF:
				tas[c][i] = 0.0
	return {"lim": lim, "pts": q, "s": s, "dirs": dirs, "h": h, "g": tas[0], "d": tas[1], "vie": vie, "net": net}


## Hauteur du profil à `u` mètres du bord de la chaussée, au-dessus du sol nu.
static func _profil(u: float, tas: float, vie: float) -> float:
	var y := CHAUSSEE
	for i in range(1, PROFIL.size()):
		if u < PROFIL[i].x or i == PROFIL.size() - 1:
			var k := clampf((u - PROFIL[i - 1].x) / (PROFIL[i].x - PROFIL[i - 1].x), 0.0, 1.0)
			y = lerpf(lerpf(PROFIL[i - 1].y, PROFIL[i].y, k), lerpf(PROFIL[i - 1].z, PROFIL[i].z, k), tas)
			break
	return lerpf(ENFOUI, y, vie)


## Ce que la route ajoute au sol nu en (x, z) : la même forme que le dessin. -1 hors des routes. Appelé par SnowField.
func relief(x: float, z: float) -> float:
	var r := -1.0
	var pres: float = PROFIL[-1].x                          # le segment le plus proche décide, pas le tas de ses voisins
	var p := Vector2(x, z)
	var bas := ((p - Vector2(20, 20)) / CASE).floor()         # un segment déborde un peu de la case qui le range
	var haut := ((p + Vector2(20, 20)) / CASE).floor()
	var maille := Vector2i((p / MAILLE).floor())
	for cx in range(int(bas.x), int(haut.x) + 1):
		for cz in range(int(bas.y), int(haut.y) + 1):
			var l: PackedFloat32Array = _mailles.get(Vector2i(cx, cz), {}).get(maille, RIEN)
			for k in range(0, l.size(), 14):
				var a := Vector2(l[k], l[k + 1])
				var d := Vector2(l[k + 2], l[k + 3]) - a
				var t := clampf((p - a).dot(d) / maxf(d.length_squared(), 0.01), 0.0, 1.0)
				var o := p - a - d * t
				var u := o.length() - lerpf(l[k + 4], l[k + 5], t)
				var pont := lerpf(l[k + 12], l[k + 13], t)
				if u >= pres or pont > 0.8:               # au-dessus, c'est le volume du tablier qui porte
					continue
				var c := 6 if d.cross(o) < 0.0 else 8
				pres = u
				r = _profil(u, lerpf(l[k + c], l[k + c + 1], t), lerpf(l[k + 10], l[k + 11], t)) + pont
	return r


## Dans un fil : rubans d'une case, disques de ses carrefours, et leur forme pour `relief`.
func _tisser(k: Vector2i) -> void:
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var couleurs := PackedColorArray()
	var faces := PackedInt32Array()
	var mailles := {}
	var m := PROFIL.size()
	var large := m * 2 + 1
	for t: Dictionary in _cases[k]:
		var x := _axe(t)
		var salee := 0.0
		if t.g in ["trunk", "primary", "secondary", "tertiary"]:
			salee = 1.0
		elif t.g in ["residential", "unclassified"]:
			salee = 0.45
		var n: int = x.pts.size()
		var i := 0
		while i < n:
			if Vector2i((t.pts[i / 2] / CASE).floor()) != k:
				i += 2
				continue
			var fin := i                                    # chaque case s'arrête sur le premier point de la suivante
			while fin < n - 1 and Vector2i((t.pts[fin / 2] / CASE).floor()) == k:
				fin += 2
			var debut := sommets.size()
			for r in range(i, fin + 1):
				var q: Vector2 = x.pts[r]
				var d: Vector2 = x.dirs[r]
				var droite := Vector2(-d.y, d.x)
				var h: float = x.h[r]
				var avant: Vector2 = x.dirs[maxi(r - 1, 0)]
				var courbe := avant.angle_to(x.dirs[mini(r + 1, n - 1)]) / maxf(x.s[mini(r + 1, n - 1)] - x.s[maxi(r - 1, 0)], 0.5)
				for c in large:
					var e := absi(c - m) - 1
					var u := PROFIL[e].x if e >= 0 else -h
					var cote := signf(c - m)
					var y := _profil(u, x.g[r] if cote < 0.0 else x.d[r], x.vie[r]) if e >= 0 else lerpf(ENFOUI, CHAUSSEE, x.vie[r])
					if t.has("pont") and e == m - 1:
						y = -0.7
						u = PROFIL[e - 1].x
					var o := cote * maxf(h + u, 0.0)
					if o * courbe > 0.85:                      # dans un virage serré, le bord ne passe pas le centre
						o = 0.85 / courbe
					var place: float = x.lim[1 if cote > 0.0 else 0][r]
					if absf(o) > place:
						o = cote * place
						y = _profil(place - h, 0.0, x.vie[r])
					var w := q + droite * o
					sommets.append(Vector3(w.x, _hauteur(t, w, x.s[r]) + y - 0.045 * (1.0 - x.net[r]), w.y))
					uv.append(Vector2(o, x.s[r]))
					uv2.append(Vector2(h, x.vie[r]))
					couleurs.append(Color(salee * x.net[r], smoothstep(1, 3, e), 1.0 - x.net[r]))
				if r > i:
					_noter(mailles, x, t, r)
					var a := sommets.size() - large * 2
					for c in large - 1:
						faces.append_array(PackedInt32Array([a + c, a + c + large, a + c + 1, a + c + 1, a + c + large, a + c + large + 1]))
			var rangs := fin - i + 1
			for r in rangs:
				for c in large:
					var tr := sommets[debut + r * large + mini(c + 1, large - 1)] - sommets[debut + r * large + maxi(c - 1, 0)]
					var lo := sommets[debut + mini(r + 1, rangs - 1) * large + c] - sommets[debut + maxi(r - 1, 0) * large + c]
					var norm := tr.cross(lo).normalized()
					norm = norm if norm.y > 0.0 else -norm if norm.y < 0.0 else Vector3.UP
					var bord := maxf(maxf(1.0 - uv2[debut + r * large + c].y, couleurs[debut + r * large + c].b), clampf((absi(c - m) - m + 2) * 0.5, 0.0, 1.0))
					if bord > 0.0 and not t.has("pont"):       # le bord prend la lumière du terrain qu'il rejoint
						var ici := sommets[debut + r * large + c]
						norm = norm.lerp(station.normal_at(ici.x, ici.z), bord).normalized()
					normales.append(norm)
			i = fin + 2 if fin < n - 1 else n
		for e in 2:                                         # un seul disque par carrefour, posé par son premier tronçon
			var node: int = t.b if e else t.a
			var l: Array = _bouts[node]
			var o: Vector2 = t.pts[-1 if e else 0]
			if l.size() < 2 or not is_same(l[0][0], t) or l[0][1] != e or t.has("pont") or Vector2i((o / CASE).floor()) != k:
				continue
			if l.size() == 2 and _sortant(t, e).dot(_sortant(l[1][0], l[1][1])) < -0.5:
				continue
			var h := 0.0
			for y: Array in l:
				h = maxf(h, y[0].w * 0.5)
			var a := sommets.size()
			for c in 1 + 20 * 3:
				var rayon: float = 0.0 if c == 0 else [h * 0.6, h, h + 1.0][(c - 1) / 20]
				var w := o + Vector2.from_angle(c * TAU / 20.0) * rayon
				var y: float = ENFOUI if c > 40 else CHAUSSEE - 0.015
				sommets.append(station.ground(w.x, w.y) + Vector3(0.0, y, 0.0))
				normales.append(station.normal_at(w.x, w.y))
				uv.append(Vector2(0.0, rayon))
				uv2.append(Vector2(h, 1.0))
				couleurs.append(Color(0.0, 1.0 if c > 40 else 0.0, 1.0))
			for c in 20:
				var g := (c + 1) % 20
				faces.append_array(PackedInt32Array([a, a + 1 + c, a + 1 + g]))
				for r in 2:
					var b := a + 1 + r * 20
					faces.append_array(PackedInt32Array([b + c, b + c + 20, b + g, b + g, b + c + 20, b + g + 20]))
	var maillage: ArrayMesh = null
	if not faces.is_empty():
		var tableaux := []
		tableaux.resize(Mesh.ARRAY_MAX)
		tableaux[Mesh.ARRAY_VERTEX] = sommets
		tableaux[Mesh.ARRAY_NORMAL] = normales
		tableaux[Mesh.ARRAY_TEX_UV] = uv
		tableaux[Mesh.ARRAY_TEX_UV2] = uv2
		tableaux[Mesh.ARRAY_COLOR] = couleurs
		tableaux[Mesh.ARRAY_INDEX] = faces
		maillage = ArrayMesh.new()
		maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	_verrou.lock()
	_faits.append([k, maillage, mailles])
	_verrou.unlock()


## Range le segment qui finit au rang `r` dans les mailles qu'il touche.
func _noter(mailles: Dictionary, x: Dictionary, t: Dictionary, r: int) -> void:
	var a: Vector2 = x.pts[r - 1]
	var b: Vector2 = x.pts[r]
	var ya: float = _hauteur(t, a, x.s[r - 1]) - station.height_at(a.x, a.y) if t.has("pont") else 0.0
	var yb: float = _hauteur(t, b, x.s[r]) - station.height_at(b.x, b.y) if t.has("pont") else 0.0
	var fiche := PackedFloat32Array([a.x, a.y, b.x, b.y, x.h[r - 1], x.h[r], x.g[r - 1], x.g[r], x.d[r - 1], x.d[r], x.vie[r - 1], x.vie[r], ya, yb])
	var bord := Vector2.ONE * (maxf(x.h[r - 1], x.h[r]) + PROFIL[-1].x)
	var bas := Vector2i(((a.min(b) - bord) / MAILLE).floor())
	var haut := Vector2i(((a.max(b) + bord) / MAILLE).floor())
	for j in range(bas.y, haut.y + 1):
		for i in range(bas.x, haut.x + 1):
			var c := Vector2i(i, j)
			var l: PackedFloat32Array = mailles.get(c, PackedFloat32Array())
			l.append_array(fiche)
			mailles[c] = l
