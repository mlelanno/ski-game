class_name Lift
extends RefCounted
## Une remontée : câble échantillonné, vitesse le long de la ligne, et boucle complète des véhicules.

const SIDE := {"telesiege": 2.7, "telecabine": 3.0, "telepherique": 5.0, "teleski": 1.3, "tapis": 0.0, "funiculaire": 0.0}
const HANG := {"telesiege": 3.1, "telecabine": 3.3, "telepherique": 5.6}
const GAP := {"telesiege": 24.0, "telecabine": 62.0, "teleski": 20.0}
const LABELS := {"telesiege": "Télésiège", "telecabine": "Télécabine", "telepherique": "Téléphérique",
	"teleski": "Téléski", "tapis": "Tapis", "funiculaire": "Funiculaire"}
const OSM_LABELS := {"railway": "Train à crémaillère", "rope_tow": "Fil neige", "mixed_lift": "Télémix"}
const TYPE_WORDS := ["gondola", "cableway", "funicular", "carpet", "bahn", "tram", "quad", "chair", "télési", "téléca", "télésk", "funi"]
const EN_GARE := {"telesiege": 3.75, "telecabine": 4.5, "telepherique": 7.0, "teleski": 4.6}   ## hauteur du câble au quai
const DESSOUS := {"telesiege": 3.15, "telecabine": 4.05, "telepherique": 6.65, "teleski": 3.55}   ## du câble au bas du véhicule
const DEMI := {"telesiege": 1.2, "telecabine": 1.2, "telepherique": 2.0, "teleski": 0.6}          ## demi-largeur du véhicule
const MARGE := {"telesiege": 2.4, "telecabine": 2.4, "telepherique": 3.0, "teleski": 0.75}        ## vide sous le véhicule, neige comprise
const HAUT_MAX := {"telesiege": 20.0, "telecabine": 26.0, "telepherique": 55.0, "teleski": 9.0}   ## au-delà, un pylône de plus
const LONG := {"telesiege": 0.9, "telecabine": 1.3, "telepherique": 3.6, "teleski": 0.5}           ## demi-longueur
## Emprise au sol d'une gare : demi-largeur, longueur vers la ligne, longueur derrière.
const EMPRISE := {"telesiege": Vector3(4.6, 10.4, 6.8), "telecabine": Vector3(8.2, 11.6, 10.4), "telepherique": Vector3(10.9, 8.4, 14.4),
	"teleski": Vector3(1.6, 3.3, 1.6), "funiculaire": Vector3(5.2, 4.4, 10.4)}
const SORTIE := 27      ## longueur de ligne dégagée de tout bâtiment devant une gare
const JUMELLES := 34.0  ## deux gares de télécabine plus proches que cela n'en font qu'une
const QUAI := 11.0      ## longueur de câble horizontal sous une gare
const AXE := 8.0         ## un pylône dont la place est calculée se tient à cette distance de l'axe des pistes
const ATTENTE := 0.07   ## part du va-et-vient passée à quai

var index := 0
var name := ""
var kind := ""
var speed := 6.0
var length := 0.0
var detachable := false            ## les véhicules quittent le câble et ralentissent en gare
var side := 0.0                    ## du milieu de la ligne au câble
var supports := PackedVector3Array()
var pylons := PackedInt32Array()   ## indices des appuis qui portent un pylône
var pts := PackedVector3Array()    ## câble échantillonné
var dist := PackedFloat32Array()
var info: Dictionary
var boite := AABB()                ## emprise de la ligne
var phase := 0.0                   ## avancement de la boucle, 0 à 1
var bottom := Vector3.ZERO         ## au sol
var top := Vector3.ZERO
var period := 1.0                  ## durée d'un tour complet, en secondes
var _batis := Callable()           ## bâtiments dessinés près d'un point
var _voisines: Array[Array] = []   ## autres lignes du ciel : [demi-largeur interdite, points du plan]
var _axes: Array[PackedVector2Array] = []   ## pistes que la ligne survole
var _loop_d := PackedFloat32Array()  ## montée 0..length, puis descente jusqu'à 2 * length
var _loop_t := PackedFloat32Array()
var _loop_p := PackedVector3Array()
var _loop_yaw := PackedFloat32Array()


static func create(d: Dictionary, i: int, station: StationData, batis := Callable()) -> Lift:
	var l := Lift.new()
	l._batis = batis
	l.index = i
	l.info = d
	l.kind = d.kind
	l.name = d.name if d.name != "" else "%s %d" % [type_label(d), i + 1]
	l.speed = d.speed
	l.detachable = l._debrayable()
	l.side = float(SIDE[l.kind]) * ampleur(d)
	for p: Array in d.points:
		l.supports.append(Vector3(p[0], p[1], p[2]))
	if l.kind in ["telecabine", "telesiege"]:
		l._ecarter_poulies(station)
	if l.aerial():
		l._mettre_a_quai(station)
	elif l.kind == "teleski":
		for bout: int in [0, l.supports.size() - 1]:
			var p := l.supports[bout]
			l.supports[bout].y = station.height_at(p.x, p.z) + float(EN_GARE.teleski)
	if DESSOUS.has(l.kind):
		l._croiser(station)
		l._degager(station)
	for k in range(2 if l.aerial() else 1, l.supports.size() - (2 if l.aerial() else 1)):
		l.pylons.append(k)
	for k in l.supports.size() - 1:
		var a := l.supports[k]
		var b := l.supports[k + 1]
		var span := Vector2(b.x - a.x, b.z - a.z).length()
		var sag := l._fleche(span)
		var n := clampi(ceili(span / 14.0), 1, 80)
		for j in n:
			var t := float(j) / n
			l.pts.append(a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
	l.pts.append(l.supports[-1])
	l.dist.append(0.0)
	for k in range(1, l.pts.size()):
		l.dist.append(l.dist[k - 1] + l.pts[k].distance_to(l.pts[k - 1]))
	l.length = l.dist[-1]
	l.boite = AABB(l.pts[0], Vector3.ZERO)
	for p in l.pts:
		l.boite = l.boite.expand(p)
	l.bottom = station.ground(l.pts[0].x, l.pts[0].z)
	l.top = station.ground(l.pts[-1].x, l.pts[-1].z)
	l._boucler()
	return l


## Deux lignes qui se rejoignent bout à bout : chacune tourne avant l'autre, sur sa propre ligne, au plus 8 m plus tôt.
func _ecarter_poulies(station: StationData) -> void:
	for bout in 2:
		var p := supports[0] if bout == 0 else supports[-1]
		var q := supports[1] if bout == 0 else supports[-2]
		var f := Vector2(q.x - p.x, q.z - p.z)
		var place := minf(8.0, f.length() - QUAI - 6.0)
		f = f.normalized()
		var recul := 0.0
		for i in (station.doc.lifts as Array).size():
			var d: Dictionary = station.doc.lifts[i]
			if i == index or d.kind not in ["telecabine", "telesiege"]:
				continue
			var libre := side + (float(SIDE[d.kind]) + float(DEMI[d.kind])) * ampleur(d) + float(DEMI[kind]) * ampleur(info) + 0.5
			for fin: Array in [[d.points[0], d.points[1]], [d.points[-1], d.points[-2]]]:
				var a := Vector2(fin[0][0], fin[0][2])
				var g := (Vector2(fin[1][0], fin[1][2]) - a).normalized()
				var e := a - Vector2(p.x, p.z)
				if e.length() > libre or f.dot(g) > 0.5:
					continue
				while recul < place and (e + (g - f) * recul).length() < libre:
					recul += 0.5
		p += Vector3(f.x, 0, f.y) * maxf(minf(recul, place), 0.0)
		supports[0 if bout == 0 else supports.size() - 1] = p


## Les sièges à huit places et les cabines à trois câbles demandent une voie plus large.
static func ampleur(d: Dictionary) -> float:
	var places := int(d.get("seats", 0))
	if d.kind == "telesiege" and places >= 7:
		return 1.2
	return 1.5 if d.kind == "telecabine" and places >= 16 else 1.0


## Point vers lequel part la ligne : un appui relevé trop près de la gare ne compte pas, il disparaît à la pose.
static func depart(d: Dictionary, bout: int) -> Vector2:
	var points: Array = d.points
	var n := points.size()
	var p := Vector2(points[0 if bout == 0 else n - 1][0], points[0 if bout == 0 else n - 1][2])
	var q := p
	for k in range(1, n):
		var a: Array = points[k if bout == 0 else n - 1 - k]
		q = Vector2(a[0], a[2])
		if not HANG.has(d.kind) or p.distance_to(q) >= QUAI + 9.0:
			break
	return q


## Points du plan couverts par une gare, tous les 3 m au plus : aucun bâtiment ne doit s'y trouver.
static func emprise(d: Dictionary, bout: int) -> Array[Vector2]:
	var r: Array[Vector2] = []
	if not EMPRISE.has(d.kind):
		return r
	var a: Array = d.points[0] if bout == 0 else d.points[-1]
	var e: Vector3 = EMPRISE[d.kind] * ampleur(d)
	var p := Vector2(a[0], a[2])
	var f := (depart(d, bout) - p).normalized()
	var nx := ceili(e.x * 2.0 / 3.0)
	var nz := ceili((e.y + e.z) / 3.0)
	for i in nx + 1:
		for j in nz + 1:
			r.append(p + f.orthogonal() * lerpf(-e.x, e.x, float(i) / nx) + f * lerpf(-e.z, e.y, float(j) / nz))
	if HANG.has(d.kind) or d.kind == "teleski":    # au sortir de la gare, le véhicule est encore trop bas pour passer un toit
		for x: float in [-1.0, 0.0, 1.0]:
			for z in range(3, SORTIE + 1, 3):
				r.append(p + f.orthogonal() * x * (float(SIDE[d.kind]) + float(DEMI[d.kind])) * ampleur(d) + f * z)
	return r


## Points de toutes les gares, par case de 32 m.
static func quais(doc: Dictionary) -> Dictionary:
	var r := {}
	for d: Dictionary in doc.lifts:
		if HANG.has(d.kind):
			for a: Array in [d.points[0], d.points[-1]]:
				(r.get_or_add("centres", []) as Array).append(Vector2(a[0], a[2]))
		for q: Vector2 in emprise(d, 0) + emprise(d, 1):
			(r.get_or_add(Vector2i((q / 32.0).floor()), []) as Array).append(q)
	return r


## Vrai si une gare occupe ce bâtiment [x, z, longueur, largeur, angle, hauteur] : notre modèle le remplace.
static func couvre(points: Dictionary, b: Array) -> bool:
	var c := Vector2(b[0], b[1])
	if float(b[2]) * float(b[3]) >= 2500.0:    # un grand bâtiment ne cède que s'il contient la gare elle-même
		return (points.get("centres", []) as Array).any(func(q: Vector2) -> bool:
			var e := (q - c).rotated(-float(b[4]))
			return absf(e.x) < float(b[2]) * 0.5 and absf(e.y) < float(b[3]) * 0.5)
	var r := Vector2(b[2], b[3]).length() * 0.5 + 1.5
	var a := Vector2i(((c - Vector2(r, r)) / 32.0).floor())
	var z := Vector2i(((c + Vector2(r, r)) / 32.0).floor())
	for i in range(a.x, z.x + 1):
		for j in range(a.y, z.y + 1):
			for q: Vector2 in points.get(Vector2i(i, j), []):
				var e := (q - c).rotated(-float(b[4]))
				if absf(e.x) < float(b[2]) * 0.5 + 1.0 and absf(e.y) < float(b[3]) * 0.5 + 1.0:
					return true
	return false


## Creux du câble au milieu d'une portée ; tendu à plat sous les gares.
func _fleche(span: float) -> float:
	if not DESSOUS.has(kind) or (aerial() and span < QUAI + 0.5):
		return 0.0
	return minf(span * 0.018, 28.0)


## Hauteur de câble qu'il faut en ce point : sol le plus haut sur la largeur des véhicules, plus la marge.
func _besoin(station: StationData, p: Vector3, travers: Vector3, bord: float) -> float:
	var sol := -INF
	var large := side + float(DEMI[kind]) * ampleur(info)
	var long := travers.cross(Vector3.UP) * float(LONG[kind]) * ampleur(info)
	for t: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for u: float in [-1.0, 0.0, 1.0]:
			var q := p + travers * large * t + long * u
			sol = maxf(sol, station.height_at(q.x, q.z))
	var ligne := float(DESSOUS[kind]) + float(MARGE[kind])
	var haut := sol + lerpf(minf(float(EN_GARE[kind]) - 0.05, ligne), ligne, smoothstep(11.0, 26.0, bord))
	if _batis.is_valid():
		for b: Array in _batis.call(p):
			var ouvrage := b[-1] is bool
			if (b[-1] is int and b[-1] == index) or (bord <= SORTIE - 2.0 and not ouvrage):
				continue
			var e := (Vector2(p.x, p.z) - Vector2(b[0], b[1])).rotated(-float(b[4]))
			if absf(e.x) < float(b[2]) * 0.5 + large + 0.5 and absf(e.y) < float(b[3]) * 0.5 + large + 0.5:
				if ouvrage:    # voie ou pont : même au quai, les véhicules passent au-dessus
					haut = maxf(haut, float(b[6]) + float(DESSOUS[kind]) + lerpf(0.3, 1.2, smoothstep(11.0, 26.0, bord)))
					continue
				haut = maxf(haut, maxf(sol, station.height_at(b[0], b[1])) + float(b[5]) + float(DESSOUS[kind]) + 1.0 + _comble(b))
	return haut


## Ce que le toit ajoute aux murs : rien pour une gare, dont la hauteur compte déjà le toit, ni pour un bâtiment large, en terrasse.
static func _comble(b: Array) -> float:
	if b[-1] is int:
		return 0.0
	return 0.7 if minf(b[2], b[3]) > 34.0 else minf(float(b[3]) * 0.3, 6.0)


## Fait glisser le long de sa ligne un pylône planté dans le passage d'une autre.
func _croiser(station: StationData) -> void:
	var moi := Rect2(supports[0].x, supports[0].z, 0, 0)
	for p in supports:
		moi = moi.expand(Vector2(p.x, p.z))
	for i in (station.doc.lifts as Array).size():
		var d: Dictionary = station.doc.lifts[i]
		if i == index or not DESSOUS.has(d.kind):
			continue
		var plan := PackedVector2Array()
		var boite := Rect2(d.points[0][0], d.points[0][2], 0, 0)
		for p: Array in d.points:
			plan.append(Vector2(p[0], p[2]))
			boite = boite.expand(plan[-1])
		if boite.grow(20.0).intersects(moi):
			_voisines.append([(float(SIDE[d.kind]) + float(DEMI[d.kind])) * ampleur(d) + 1.1, plan])
	for d: Dictionary in station.doc.get("pistes", []):
		for ligne: Array in d.lines:
			var axe := PackedVector2Array()
			var boite := Rect2(ligne[0][0], ligne[0][1], 0, 0)
			for p: Array in ligne:
				axe.append(Vector2(p[0], p[1]))
				boite = boite.expand(axe[-1])
			if axe.size() > 1 and boite.grow(AXE).intersects(moi.grow(1.0)):
				_axes.append(axe)
	var fixes := 2 if aerial() else 1
	var calcule: bool = info.get("pylons", "") == "estimes"
	for k in range(fixes, supports.size() - fixes):
		supports[k] = _hors_passage(station, supports[k], supports[k - 1], supports[k + 1], calcule)


## `calcule` : sa place ne vient pas d'un relevé ; il évite aussi les bâtiments et l'axe des pistes, sauf là où la ligne tourne.
func _hors_passage(station: StationData, p: Vector3, avant: Vector3, apres: Vector3, calcule: bool) -> Vector3:
	var droit := calcule and Vector2(p.x - avant.x, p.z - avant.z).normalized().dot(Vector2(apres.x - p.x, apres.z - p.z).normalized()) > 0.9995
	var pistes := droit and not _axes.is_empty()
	if _voisines.is_empty() and not droit:
		return p
	var choix := p
	var mieux := -INF
	for pas: float in [0.0, 2.0, -2.0, 4.0, -4.0, 6.0, -6.0, 9.0, -9.0, 12.0, -12.0, 16.0, -16.0, 22.0, -22.0, 28.0, -28.0, 36.0, -36.0, 46.0, -46.0]:
		if absf(pas) > 30.0 and mieux > -50.0:    # si loin, seulement pour sortir d'un bâtiment
			break
		var vers := apres if pas > 0.0 else avant
		if _plan(p, vers) < absf(pas) + 6.0:
			continue
		var q := p.move_toward(Vector3(vers.x, p.y, vers.z), absf(pas))
		var marge := INF
		for v: Array in _voisines:
			marge = minf(marge, _ecart_ligne(v[1], Vector2(q.x, q.z)) - float(v[0]))
		if pistes:                # les autres lignes passent d'abord
			marge = minf(marge, 0.0) * 10.0
			var loin := AXE
			for a in _axes:
				loin = minf(loin, _ecart_ligne(a, Vector2(q.x, q.z)))
			marge += loin - AXE
		if droit:
			marge = minf(marge, 0.0)
			marge -= 100.0 * _murs(q)
		if marge > mieux + 0.05:
			mieux = marge
			choix = q
			if pas != 0.0:
				choix.y += station.height_at(q.x, q.z) - station.height_at(p.x, p.z)
		if marge >= 0.0:
			break
	return choix    # entre deux lignes côte à côte : au plus loin des deux


## Nombre de bâtiments sur lesquels tomberait un pylône planté là.
func _murs(q: Vector3) -> int:
	var n := 0
	for v: Array in _batis.call(q) if _batis.is_valid() else []:
		var e := (Vector2(q.x, q.z) - Vector2(v[0], v[1])).rotated(-float(v[4]))
		if absf(e.x) < float(v[2]) * 0.5 + 2.0 and absf(e.y) < float(v[3]) * 0.5 + 2.0:
			n += 1
	return n


static func _ecart_ligne(plan: PackedVector2Array, q: Vector2) -> float:
	var r := INF
	for k in plan.size() - 1:
		r = minf(r, Geometry2D.get_closest_point_to_segment(q, plan[k], plan[k + 1]).distance_to(q))
	return r


## Relève les pylônes, ou en ajoute un, jusqu'à ce qu'aucun véhicule ne touche la neige.
func _degager(station: StationData) -> void:
	var fixes := 2 if aerial() else 1
	var loin := 0.0
	for k in supports.size() - 1:
		loin += _plan(supports[k], supports[k + 1])
	var besoins: Array[PackedFloat32Array] = []    # par portée : le sol ne change pas quand un pylône monte
	besoins.resize(supports.size() - 1)
	for tour in 200:
		var pire := 0.02
		var ou := -1
		var part := 0.0
		var avant := 0.0
		for k in supports.size() - 1:
			var a := supports[k]
			var b := supports[k + 1]
			var span := _plan(a, b)
			var travers := Vector3(b.x - a.x, 0, b.z - a.z).normalized().cross(Vector3.UP)
			var sag := _fleche(span)
			var n := maxi(ceili(span / 4.0), 1)
			if besoins[k].is_empty():
				var liste := PackedFloat32Array()
				for j in n + 1:
					var d := avant + span * j / n
					liste.append(_besoin(station, a.lerp(b, float(j) / n), travers, minf(d, loin - d)))
				besoins[k] = liste
			for j in n + 1:
				var t := float(j) / n
				var manque := besoins[k][j] - lerpf(a.y, b.y, t) + sag * 4.0 * t * (1.0 - t)
				if manque > pire:
					pire = manque
					ou = k
					part = t
			avant += span
		if ou < 0:
			return
		var a := supports[ou]
		var b := supports[ou + 1]
		var span := _plan(a, b)
		var libre_a := ou >= fixes
		var libre_b := ou + 1 < supports.size() - fixes
		var wa := (1.0 - part) if libre_a else 0.0
		var wb := part if libre_b else 0.0
		var force := wa * wa + wb * wb
		var da := pire * wa / force if force > 0.05 else INF
		var db := pire * wb / force if force > 0.05 else INF
		var haut := float(HAUT_MAX[kind])
		var trop := maxf(da, db) > 9.0 or (libre_a and a.y + da - station.height_at(a.x, a.z) > haut) \
			or (libre_b and b.y + db - station.height_at(b.x, b.z) > haut)
		var place := minf(part, 1.0 - part) * span
		var p := a.lerp(b, part)
		if trop and place > 9.0:
			p = _hors_passage(station, p, a, b, true)
			if maxf(da, db) <= 9.0 and _murs(p) > 0:    # aucune place libre : plutôt deux pylônes un peu plus hauts
				trop = false
		if trop and place > 9.0:
			var travers := Vector3(b.x - a.x, 0, b.z - a.z).normalized().cross(Vector3.UP)
			p.y = _besoin(station, p, travers, INF) + 0.5
			supports.insert(ou + 1, p)
			besoins[ou] = PackedFloat32Array()
			besoins.insert(ou, PackedFloat32Array())
		elif force > 0.05:     # pas la place d'un pylône : on relève tout de même
			if libre_a:
				supports[ou].y += pire * wa / force + 0.05
			if libre_b:
				supports[ou + 1].y += pire * wb / force + 0.05
		else:                  # contre un appui de gare : c'est le quai entier qui monte, pas l'autre bout de la portée
			for k in range(ou, ou + 2):
				if k < fixes:
					for m in fixes:
						supports[m].y += pire * 0.5 + 0.05
				elif k >= supports.size() - fixes:
					for m in range(supports.size() - fixes, supports.size()):
						supports[m].y += pire * 0.5 + 0.05


## Les données récentes le disent parfois ; sinon le nom, les places et la vitesse réelle.
func _debrayable() -> bool:
	if info.has("detachable"):
		return info.detachable
	if kind != "telesiege":
		return kind == "telecabine"
	var n := name.to_lower()
	if info.get("bubble") == true or ["express", "high speed", "tsd", "hooded"].any(func(m: String) -> bool: return n.contains(m)):
		return true
	if ["tsf", "pair", "double", "triple"].any(func(m: String) -> bool: return n.contains(m)):
		return false
	var places := int(info.get("seats", 0))
	return places >= 6 or (speed > 3.4 and places >= 4)


## Câble horizontal à hauteur de quai aux deux bouts ; les appuis trop proches des gares disparaissent.
func _mettre_a_quai(station: StationData) -> void:
	var bas := supports[0]
	var haut := supports[-1]
	var ligne := supports.slice(1, -1)
	while not ligne.is_empty() and _plan(ligne[0], bas) < QUAI + 9.0:
		ligne.remove_at(0)
	while not ligne.is_empty() and _plan(ligne[-1], haut) < QUAI + 9.0:
		ligne.remove_at(ligne.size() - 1)
	var debut := _quai(station, bas, haut if ligne.is_empty() else ligne[0])
	var fin := _quai(station, haut, bas if ligne.is_empty() else ligne[-1])
	supports = PackedVector3Array(debut)
	supports.append_array(ligne)
	supports.append_array([fin[1], fin[0]])


func _quai(station: StationData, p: Vector3, vers: Vector3) -> Array[Vector3]:
	var q := p + Vector3(vers.x - p.x, 0, vers.z - p.z).normalized() * QUAI
	var sol := _sol_quai(station, info, 0 if p.is_equal_approx(supports[0]) else 1)
	if kind == "telecabine":    # deux tronçons qui se suivent partagent le même niveau de quai
		for d: Dictionary in station.doc.lifts:
			for bout in 2:
				var a: Array = d.points[0] if bout == 0 else d.points[-1]
				if d.kind == kind and Vector2(p.x - a[0], p.z - a[2]).length() < JUMELLES:
					sol = maxf(sol, _sol_quai(station, d, bout))
	for d: Dictionary in station.doc.lifts:    # une voie ou un tapis au pied du quai : les véhicules passent au-dessus
		if d.kind in ["funiculaire", "tapis"]:
			var plan := PackedVector2Array()
			for a: Array in d.points:
				plan.append(Vector2(a[0], a[2]))
			if _ecart_ligne(plan, Vector2(p.x, p.z)) < 14.0:
				sol += 1.5 if d.kind == "funiculaire" else 0.9
				break
	p.y = sol + float(EN_GARE[kind])
	q.y = p.y
	return [p, q]


## Point le plus haut que survolent les véhicules au quai, demi-tour compris.
static func _sol_quai(station: StationData, d: Dictionary, bout: int) -> float:
	var a: Array = d.points[0] if bout == 0 else d.points[-1]
	var b := depart(d, bout)
	var p := Vector3(a[0], 0, a[2])
	var f := Vector3(b.x - p.x, 0, b.y - p.z).normalized()
	var large := (float(SIDE[d.kind]) + float(DEMI[d.kind])) * ampleur(d)
	var sol := -INF
	for i in 5:
		for j in 7:
			var m := p + f * lerpf(-large, QUAI, j / 6.0) + f.cross(Vector3.UP) * lerpf(-large, large, i / 4.0)
			sol = maxf(sol, station.height_at(m.x, m.z))
	return sol


static func _plan(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func aerial() -> bool:
	return HANG.has(kind)


## Va-et-vient (téléphérique, funiculaire) plutôt que boucle continue.
func shuttle() -> bool:
	return kind == "telepherique" or kind == "funiculaire"


func key() -> String:
	return "%s#%d" % [name, index]


## Type exact d'après OSM : un train à crémaillère n'est pas un funiculaire.
static func type_label(d: Dictionary) -> String:
	return OSM_LABELS.get(d.get("osm", ""), LABELS.get(d.kind, "Remontée"))


## Le type précède le nom, sauf si le nom le dit déjà, en français ou dans la langue du pays.
func title() -> String:
	if info.name == "":
		return "%s %d" % [Langue.t(type_label(info)), index + 1]
	var bas := name.to_lower()
	var genre := type_label(info)
	for mot: String in [genre.to_lower().left(5)] + TYPE_WORDS:
		if bas.contains(mot):
			return name
	return Langue.t("{genre} {nom}", {genre = Langue.t(genre), nom = name})


## Vitesse à la distance `d`, rapportée à la vitesse de ligne : on ralentit en gare.
func pace(d: float) -> float:
	var bord := minf(d, length - d)
	if detachable:
		var lente := (0.5 if kind == "telecabine" else 1.0) / speed
		return minf(1.0, sqrt(lerpf(lente * lente, 1.0, clampf((bord - 4.0) / 11.0, 0.0, 1.0))))
	if shuttle():
		return lerpf(0.25, 1.0, smoothstep(0.0, 45.0, bord))
	return 1.0


## Position sur le câble ; `sens` = +1 montée, -1 descente.
func at(d: float, sens := 1.0) -> Transform3D:
	d = clampf(d, 0.0, length)
	var i := clampi(dist.bsearch(d) - 1, 0, pts.size() - 2)
	var a := pts[i]
	var b := pts[i + 1]
	var t := (d - dist[i]) / maxf(dist[i + 1] - dist[i], 0.001)
	var flat := Vector3(b.x - a.x, 0, b.z - a.z).normalized() * sens
	var right := flat.cross(Vector3.UP)
	return Transform3D(Basis(right, Vector3.UP, -flat), a.lerp(b, t) + right * side)


## Un tour complet : montée, demi-tour autour de la poulie, descente, demi-tour.
func _boucler() -> void:
	if shuttle() or not (aerial() or kind == "teleski"):
		return
	var pas := PackedFloat32Array()
	for m in 16:
		if m < length * 0.5:
			pas.append(m)
	for x in dist:
		if x > 15.5 and x < length - 15.5:
			pas.append(x)
	for m in range(15, -1, -1):
		if m < length * 0.5:
			pas.append(length - m)
	var ray := side
	for cote: float in [1.0, -1.0]:
		for x in pas:
			var d := x if cote > 0.0 else length - x
			_noeud(at(d, cote), d if cote > 0.0 else length * 2.0 - d, pace(d) * speed)
		var bout := at(length if cote > 0.0 else 0.0, cote)
		var centre := bout.origin - bout.basis.x * ray
		for k in range(1, 12):
			var b := bout.basis.rotated(Vector3.UP, PI * k / 12.0)
			_noeud(Transform3D(b, centre + b.x * ray), length if cote > 0.0 else length * 2.0, pace(0.0) * speed)
	_noeud(at(0.0, 1.0), length * 2.0, pace(0.0) * speed)
	period = _loop_t[-1]


func _noeud(xf: Transform3D, d: float, vitesse: float) -> void:
	var yaw := atan2(xf.basis.z.x, xf.basis.z.z)
	if _loop_p.is_empty():
		_loop_t.append(0.0)
	else:
		_loop_t.append(_loop_t[-1] + maxf(xf.origin.distance_to(_loop_p[-1]), 0.001) / vitesse)
		yaw = _loop_yaw[-1] + angle_difference(_loop_yaw[-1], yaw)
	_loop_p.append(xf.origin)
	_loop_yaw.append(yaw)
	_loop_d.append(d)


## Boucle échantillonnée à temps constant : une ligne de texture (x, y, z, cap).
func path_image(n: int) -> Image:
	var data := PackedFloat32Array()
	data.resize((n + 1) * 4)
	var k := 0
	for i in n + 1:
		var t := period * i / n
		while k < _loop_t.size() - 2 and _loop_t[k + 1] < t:
			k += 1
		var f := clampf((t - _loop_t[k]) / (_loop_t[k + 1] - _loop_t[k]), 0.0, 1.0)
		var p := _loop_p[k].lerp(_loop_p[k + 1], f)
		data[i * 4] = p.x
		data[i * 4 + 1] = p.y
		data[i * 4 + 2] = p.z
		data[i * 4 + 3] = lerpf(_loop_yaw[k], _loop_yaw[k + 1], f)
	return Image.create_from_data(n + 1, 1, false, Image.FORMAT_RGBAF, data.to_byte_array())


## Avancement (0 à 1) d'un véhicule placé à la distance `d`.
func phase_of(d: float, sens: float) -> float:
	if shuttle():
		return (ATTENTE + clampf(d / length, 0.0, 1.0) * (1.0 - 2.0 * ATTENTE)) * 0.5
	var s := d if sens > 0.0 else length * 2.0 - d
	var i := clampi(_loop_d.bsearch(s) - 1, 0, _loop_d.size() - 2)
	var f := clampf((s - _loop_d[i]) / maxf(_loop_d[i + 1] - _loop_d[i], 0.001), 0.0, 1.0)
	return lerpf(_loop_t[i], _loop_t[i + 1], f) / period


## Place d'un véhicule sur la boucle, demi-tours compris, pour un avancement de 0 à 1.
func boucle(avance: float) -> Transform3D:
	var t := fposmod(avance, 1.0) * period
	var i := clampi(_loop_t.bsearch(t) - 1, 0, _loop_t.size() - 2)
	var f := clampf((t - _loop_t[i]) / maxf(_loop_t[i + 1] - _loop_t[i], 0.001), 0.0, 1.0)
	return Transform3D(Basis(Vector3.UP, lerpf(_loop_yaw[i], _loop_yaw[i + 1], f)), _loop_p[i].lerp(_loop_p[i + 1], f))


## Va-et-vient : distance du premier véhicule, arrêts à quai compris.
func shuttle_d() -> float:
	var x := pingpong(phase * 2.0, 1.0)
	return length * clampf((x - ATTENTE) / (1.0 - 2.0 * ATTENTE), 0.0, 1.0)


## Point de la ligne le plus proche de `p` : (distance le long du câble, écart horizontal).
func nearest(p: Vector3) -> Vector2:
	var best := Vector2(0.0, 1e9)
	var q := Vector2(p.x, p.z)
	for k in pts.size() - 1:
		var a := Vector2(pts[k].x, pts[k].z)
		var c := Geometry2D.get_closest_point_to_segment(q, a, Vector2(pts[k + 1].x, pts[k + 1].z))
		var e := c.distance_to(q)
		if e < best.y:
			best = Vector2(dist[k] + a.distance_to(c), e)
	return best
