class_name Gerants
extends Node3D
## Les gérants de l'auberge du Kastelberg : Michel en buggy, Sabine à ski, Jérémie en snowboard.
## Des gens du coin, rien à gagner : ils tournent autour de chez eux, disent bonjour et laissent passer.

const REVEIL := 650.0         ## m autour de l'auberge ; au-delà, tout le monde attend
const LISIBLE := 14.0         ## distance où l'on lit un prénom
const CORDE := 6.5            ## m entre le buggy et la planche qu'il tire
const PLACE := Vector2(38.0, -1.8)   ## place gardée du parking, m depuis l'entrée
const HALTE := 14.0           ## s devant la terrasse
const TENUES := {
	"Michel": {"veste": "dynafit_radical_3l_vert", "pantalon": "picture_object_pant_tabac", "casque": "giro_grid/noir"},
	"Sabine": {"veste": "norrona_lofoten/or", "pantalon": "arcteryx_sabre_pant_noir", "casque": "smith_vantage/blanc", "ski": "blackcrows_camox_freebird"},
	"Jérémie": {"veste": "norrona_lofoten/bleu", "pantalon": "picture_object_pant_tabac", "casque": "giro_grid/grenat", "snowboard": "libtech_skate_banana"},
}
## Boucles autour de l'auberge (x, z en mètres depuis son entrée), calculées sur le relief : pentes douces, hors des arbres.
const BUGGY: Array[float] = [50.1, -4.3, 62.9, -13.2, 72.7, -25.9, 81.2, -39.5, 86.2, -54.4, 73.5, -62.5, 58.0, -66.4, 45.3, -75.8, 40.0, -90.6,
	40.8, -106.5, 46.6, -121.4, 54.1, -135.5, 61.6, -149.7, 68.8, -163.9, 75.6, -178.4, 80.5, -193.6, 72.4, -206.0, 61.5, -217.5, 45.8, -220.0,
	30.3, -223.5, 18.9, -234.4, 13.2, -249.3, 8.9, -264.7, 0.1, -277.9, -11.7, -288.7, -24.3, -298.6, -37.0, -308.3, -48.5, -303.4, -44.3, -288.3,
	-38.2, -273.7, -45.9, -260.4, -58.9, -251.1, -71.8, -241.7, -78.1, -228.0, -68.8, -215.2, -57.3, -204.1, -45.9, -192.9, -34.6, -181.5,
	-23.2, -170.2, -12.0, -158.9, -1.5, -146.8, 1.4, -132.0, -12.2, -124.7, -28.0, -122.5, -31.2, -108.9, -25.2, -94.1, -16.9, -80.5, -6.6, -68.2,
	3.8, -56.1, 14.1, -43.8, 23.2, -30.7, 32.8, -17.9, 44.2, -6.7]
const SKI: Array[float] = [49.3, 7.7, 63.8, 1.2, 75.6, -9.4, 76.4, -24.4, 64.1, -34.4, 64.3, -47.6, 73.2, -60.9, 81.1, -74.8, 86.1, -89.9,
	74.8, -97.2, 59.3, -99.8, 44.4, -105.4, 30.1, -112.4, 22.0, -97.0, 12.0, -83.0, -4.0, -74.0, -21.0, -74.0, -27.0, -69.0, -15.0, -61.0,
	-3.3, -54.7, 8.8, -44.2, 21.8, -34.9, 35.5, -26.7, 50.3, -20.5, 55.2, -9.3, 47.2, 4.5]
const DESCENTE: Array[float] = [-44.0, -300.0, -24.0, -210.0, 12.0, -120.0, 46.0, -62.0, 58.0, -30.0, 53.0, 8.0]

## Salut de la main : partagé par le conducteur et les deux autres.
class Salut:
	var reste := 0.0
	var pause := 0.0

	func avancer(dt: float, pres: bool) -> void:
		reste = maxf(reste - dt, 0.0)
		pause = maxf(pause - dt, 0.0)
		if pres and pause <= 0.0:
			reste = 2.0
			pause = 25.0

	func balance() -> float:
		return 0.12 * sin(reste * 11.0)


class Gerant extends Pnj:
	var salut := Salut.new()
	var tour_ := 0             ## points de la boucle fermée ; 0 : une descente simple
	var tireur: Buggy
	var _plante := 0.0         ## s sans avancer

	func avancer(dt: float, joueur: Vector3) -> void:
		if tireur:
			if s.fall_timer > 0.0:
				lacher()
			else:
				_suivre(dt)
				return
		super(dt, joueur)
		if tour_ > 0:
			if k >= tour_:
				k -= tour_
			_plante = _plante + dt if v < 0.3 and s.fall_timer <= 0.0 else 0.0
			if _plante > 8.0 and s.pos.distance_to(joueur) > 40.0:      # coincée sans témoin : elle repart plus loin
				_plante = 0.0
				poser(trace, (k + 3) % tour_, false)

	func _enchainer(_ici: Vector2) -> void:
		arret = Arret.FREINE
		attente = 1e9
		_bord = signf(courbe) if absf(courbe) > 0.01 else cote

	## Tiré à la corde, dans les traces du buggy.
	func _suivre(dt: float) -> void:
		var p := tireur.derriere(CORDE)
		p.y = foule.sol(p.x, p.z)
		s.vel = (p - s.pos) / maxf(dt, 0.001)
		var vers := tireur.position - p
		s.yaw = atan2(-vers.x, -vers.z)
		s.view_yaw = s.yaw
		s.normal = s.normal.lerp(foule.station.normal_at(p.x, p.z), 1.0 - exp(-8.0 * dt)).normalized()
		s.pos = p
		s.view_pos = p
		v = tireur.vite
		fondu = minf(fondu + dt / 0.7, 1.0)
		siege = Transform3D(Foule._repere(s.normal, s.yaw), p)

	func accrocher(b: Buggy) -> void:
		passer(0.0)
		tireur = b
		assis = true
		tire = true
		arrive = false

	func lacher() -> void:
		passer(0.0)
		fondu = 1.0
		tireur = null
		assis = false
		tire = false
		arret = Arret.NON
		arrive = false
		k = 0
		var ici := Vector2(s.pos.x, s.pos.z)
		for i in trace.pts.size() - 1:
			if trace.pts[i].distance_to(ici) < trace.pts[k].distance_to(ici):
				k = i

	func montrer(dt: float) -> void:
		if model and not assis:
			var mains: Array[Vector3] = []
			if salut.reste > 0.0:
				mains = [Vector3(-0.32, 0.92, -0.22), Vector3(0.42 + salut.balance(), 1.72, -0.16)]
			model.prise = mains
		super(dt)


var station: StationData
var solids: Solids
var foule: Foule
var auberge := Vector2.INF
var place_logan := Transform3D()   ## place gardée sur le parking : centre au sol, -z vers l'avant
var buggy: Buggy
var sabine: Gerant
var jeremie: Gerant
var _michel: SkierModel
var _salut := Salut.new()
var _noms := {}               ## prénom -> Label3D
var _corde: MeshInstance3D
var _leve := false


func setup(data: StationData) -> void:
	station = data
	for p: Dictionary in data.doc.poi:
		if p.kind == "restaurant" and "Kastelberg" in String(p.name):
			auberge = Vector2(p.x, p.z)
			var ou := auberge + PLACE
			var haut := data.normal_at(ou.x, ou.y)
			var avant := Vector3(0.52, 0.0, 0.85)
			avant = (avant - haut * avant.dot(haut)).normalized()
			place_logan = Transform3D(Basis(avant.cross(haut), haut, -avant), data.ground(ou.x, ou.y) + haut * Trafic.CHAUSSEE)


func advance(delta: float, focus: Vector3) -> void:
	if auberge == Vector2.INF:
		return
	var proche := Vector2(focus.x, focus.z).distance_to(auberge) < REVEIL
	if proche != _leve:
		_leve = proche
		if proche:
			_lever()
		else:
			_coucher()
	if not _leve:
		return
	var gens: Array[Vector3] = [focus, sabine.s.pos]
	if jeremie.tireur == null:
		gens.append(jeremie.s.pos)
	buggy.avancer(minf(delta, 0.1), gens)
	_corvee()
	_salut.avancer(delta, focus.distance_to(buggy.position) < 13.0)
	for g: Gerant in [sabine, jeremie]:
		g.salut.avancer(delta, focus.distance_to(g.s.pos) < 13.0)
	_conduire()
	_etiqueter(delta, focus)


## Jérémie monte à la corde, lâche en haut, redescend en virages et attend le tour suivant devant l'auberge.
func _corvee() -> void:
	if jeremie.tireur:
		if buggy.place > buggy.sommet:
			jeremie.lacher()
			jeremie.v = maxf(buggy.vite, 2.0)
	elif buggy.halte > 0.0 and buggy.halte < 3.0 and jeremie.arrive and jeremie.s.fall_timer <= 0.0:
		jeremie.accrocher(buggy)
	_corde.visible = jeremie.tireur != null
	if _corde.visible:
		_corde.global_transform = MeshKit.between(buggy.transform * Vector3(0, 0.55, 1.45), jeremie.siege * Vector3(0, 1.0, -0.5), 0.03)


func _lever() -> void:
	if buggy == null:
		buggy = Buggy.new()
		buggy.gerants = self
		buggy.boucle = trace(BUGGY, true, 2.2)
		add_child(buggy)
		_michel = SkierModel.new()
		_michel.wear(TENUES.Michel)
		add_child(_michel)
		var fil := MeshKit.new()
		fil.at(Vector3.ZERO, Vector3.ONE, Palette.VERMILION)
		_corde = MeshKit.instance(fil.mesh())
		add_child(_corde)
		sabine = _gerant("Sabine", SKI, true)
		sabine.croisiere = 4.0
		jeremie = _gerant("Jérémie", DESCENTE, false)
		jeremie.poser(jeremie.trace, 6, true)
		for nom: String in TENUES:
			var l := Label3D.new()
			Texte3D.regler(l, {text = nom, font = UiKit.font(700), font_size = 64, outline_size = 18, outline_modulate = Color(UiKit.INK, 0.0),
				modulate = Color(UiKit.SNOW, 0.0), pixel_size = Etiquette.TAILLE, fixed_size = true, billboard = BaseMaterial3D.BILLBOARD_ENABLED})
			add_child(l)
			_noms[nom] = l
	foule.ajouter_invite("gerant_sabine", sabine)
	foule.ajouter_invite("gerant_jeremie", jeremie)
	visible = true


func _coucher() -> void:
	foule.retirer_invite("gerant_sabine")
	foule.retirer_invite("gerant_jeremie")
	sabine.model.visible = false
	jeremie.model.visible = false
	buggy.dormir()
	visible = false


func _gerant(nom: String, points: Array[float], ferme: bool) -> Gerant:
	var p := Gerant.new()
	p.foule = foule
	p.invite = true
	p.graine = hash(nom) & 0xffff
	p.s.board = nom == "Jérémie"
	p.regler(0.62)
	p.croisiere = minf(p.croisiere, 9.0)
	p.model = SkierModel.new()
	p.model.board = p.s.board
	p.model.sol = foule.sol
	p.model.wear(TENUES[nom])
	foule.add_child(p.model)
	p.trace = Pnj.Trace.new()
	p.trace.demi = 7.0
	p.trace.chemin = ferme
	p.trace.pts = trace(points, ferme)
	if ferme:
		p.tour_ = p.trace.pts.size()
		p.trace.pts.append_array(p.trace.pts.duplicate())
	p.poser(p.trace, 0, false)
	p.montrer(1.0)
	return p


## Ligne lissée, un point tous les 8 m environ, écartée des rochers et des troncs.
func trace(points: Array[float], ferme: bool, marge := 1.4) -> PackedVector2Array:
	var q := PackedVector2Array()
	for i in points.size() / 2:
		q.append(auberge + Vector2(points[i * 2], points[i * 2 + 1]))
	var n := q.size()
	var r := PackedVector2Array()
	for i in (n if ferme else n - 1):
		var a := q[posmod(i - 1, n)] if ferme or i > 0 else q[0]
		var b := q[(i + 1) % n]
		var c := q[(i + 2) % n] if ferme or i < n - 2 else b
		var pas := maxi(roundi(q[i].distance_to(b) / 8.0), 1)
		for j in pas:
			r.append(q[i].cubic_interpolate(b, a, c, float(j) / pas))
	if not ferme:
		r.append(q[n - 1])
	for tour in 4 if solids else 0:
		for i in r.size():
			var h := solids.touch(Vector3(r[i].x, foule.sol(r[i].x, r[i].y), r[i].y), marge, 1.8)
			if h:
				var ecart := Vector2(h.push.x, h.push.z) * 1.05
				r[i] += ecart
				if ferme or (i > 0 and i < r.size() - 1):
					r[posmod(i - 1, r.size())] += ecart * 0.5
					r[(i + 1) % r.size()] += ecart * 0.5
	return r


## Michel au volant : il lève la main gauche pour saluer.
func _conduire() -> void:
	var tourne := buggy.braque * 1.6
	var mains: Array[Vector3] = []
	for k: float in [-1.0, 1.0]:
		mains.append(Buggy.VOLANT + Vector3(k * 0.16 * cos(tourne), k * -0.13 * sin(tourne), 0.04))
	if _salut.reste > 0.0:
		mains[0] = Buggy.SIEGE + Vector3(-0.58 + _salut.balance(), 0.86, -0.25)
	_michel.pose_engin(buggy.transform, {"pieds": [Vector3(-0.48, 0.52, -0.50), Vector3(-0.26, 0.52, -0.50)], "pique": 0.4,
		"bassin": Buggy.SIEGE, "buste": -0.10, "penche": -buggy.braque * 0.2, "regard": -buggy.braque, "mains": mains}, false, false)


func _etiqueter(delta: float, focus: Vector3) -> void:
	var tetes := {"Michel": buggy.transform * Vector3(-0.37, 2.35, 0.2), "Sabine": sabine.s.view_pos + Vector3(0, 2.12, 0),
		"Jérémie": jeremie.s.view_pos + Vector3(0, 2.12, 0)}
	for nom: String in _noms:
		var l: Label3D = _noms[nom]
		var a := move_toward(l.modulate.a, float(focus.distance_to(tetes[nom]) < LISIBLE), delta * 4.0)
		l.visible = a > 0.0
		l.position = tetes[nom]
		if a != l.modulate.a:
			l.modulate.a = a
			l.outline_modulate.a = a * 0.85
