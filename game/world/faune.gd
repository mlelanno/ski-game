class_name Faune
extends Node3D
## Les animaux de la région, peu nombreux et loin des pistes. Ils broutent, grattent la neige, marchent, guettent,
## puis fuient le skieur, et de bien plus loin la motoneige. Les rapaces tournent dans les colonnes d'Ascendances.
## Espèces et sources : docs/sources-faune.md.

const NOMS := {"bouquetin": "un bouquetin", "chamois": "un chamois", "isard": "un isard", "bouquetin_iberique": "un bouquetin ibérique",
	"ibex": "un bouquetin de Sibérie", "mouflon": "un mouflon canadien", "chevre": "une chèvre des Rocheuses", "serow": "un serow du Japon",
	"wapiti": "un wapiti", "cerf": "un cerf sika", "elaphe": "un cerf élaphe", "virginie": "un cerf de Virginie", "chevreuil": "un chevreuil",
	"chevreuil_siberie": "un chevreuil de Sibérie", "orignal": "un orignal", "elan": "un élan", "renne": "un renne", "guanaco": "un guanaco",
	"renard": "un renard", "renard_ezo": "un renard roux d'Ezo", "culpeo": "un renard de Magellan", "lievre": "un lièvre variable",
	"lievre_europe": "un lièvre d'Europe", "lievre_amerique": "un lièvre d'Amérique", "lagopede": "un lagopède",
	"lievre_coree": "un lièvre de Corée", "rhebok": "un rhebok gris",
	"aigle": "un aigle royal", "aigle_australie": "un aigle d'Australie", "gypaete": "un gypaète barbu", "vautour": "un vautour fauve",
	"condor": "un condor des Andes"}
## Hauteur au garrot des modèles (m) ; un modèle absent d'ici vole.
const GARROT := {"bouquetin": 0.88, "chamois": 0.78, "wapiti": 1.45, "cerf": 1.0, "chevreuil": 0.7, "renard": 0.38, "lievre": 0.3, "lagopede": 0.2,
	"orignal": 1.85, "renne": 1.08, "mouflon": 0.95, "chevre": 0.95, "serow": 0.72, "guanaco": 1.10, "culpeo": 0.38, "lievre_brun": 0.3, "rhebok": 0.75}
## De l'épaule à la nuque, en part du garrot (affiché par faune.py) : le cou plie sur cette longueur.
const COU := {"bouquetin": 0.42, "chamois": 0.45, "wapiti": 0.44, "cerf": 0.41, "chevreuil": 0.48, "renard": 0.30, "culpeo": 0.30, "orignal": 0.30, "renne": 0.39,
	"mouflon": 0.40, "chevre": 0.35, "serow": 0.39, "rhebok": 0.45, "guanaco": 0.53, "lievre": 0.32, "lievre_brun": 0.32, "lagopede": 0.27}
## Espèce qui emprunte le modèle d'une proche parente : [modèle, taille].
const PARENTS := {"isard": ["chamois", 0.94], "bouquetin_iberique": ["bouquetin", 0.90], "ibex": ["bouquetin", 1.08], "elaphe": ["wapiti", 0.83],
	"virginie": ["chevreuil", 1.35], "chevreuil_siberie": ["chevreuil", 1.15], "elan": ["orignal", 0.98], "renard_ezo": ["renard", 1.04],
	"lievre_europe": ["lievre_brun", 1.08], "lievre_coree": ["lievre_brun", 0.88], "lievre_amerique": ["lievre", 0.85], "aigle_australie": ["aigle", 1.02]}
const NOMBRE := {"renard": 1, "culpeo": 1, "serow": 1, "orignal": 2, "lievre": 2, "lievre_brun": 2, "lagopede": 4, "wapiti": 4, "renne": 5}   ## 3 sinon
const EN_FORET := ["wapiti", "cerf", "chevreuil", "orignal", "serow", "renard", "culpeo"]   ## modèles des bois et des lisières
## Distances où la bête guette puis fuit (m), vitesse de fuite (m/s). Le reste : 55, 28, 9.
const PEUR := {"renard": [50.0, 26.0, 8.0], "lievre": [30.0, 13.0, 10.0], "lievre_brun": [30.0, 13.0, 10.0], "lagopede": [24.0, 9.0, 2.6], "orignal": [55.0, 24.0, 8.0], "bouquetin": [50.0, 20.0, 7.0]}

## Par région : [longitudes, latitudes, espèces au sol, rapaces]. La première qui contient la station l'emporte.
const REGIONS := [
	[-2.0, 3.4, 42.0, 43.4, ["isard", "lagopede", "renard"], ["gypaete", "vautour"]],                       # Pyrénées
	[-10.0, 0.0, 36.0, 42.0, ["bouquetin_iberique", "renard"], ["aigle"]],                                  # Sierra Nevada
	[-10.0, 0.0, 29.0, 36.0, ["renard", "lievre_europe"], ["aigle", "gypaete"]],                            # Haut Atlas
	[-8.0, 0.0, 55.0, 59.5, ["elaphe", "lievre", "lagopede", "renard"], ["aigle"]],                         # Highlands
	[4.0, 32.0, 57.0, 72.0, ["renne", "elan", "lagopede", "renard"], ["aigle"]],                            # Scandinavie
	[6.6, 7.5, 47.6, 49.0, ["chamois", "chevreuil", "elaphe", "renard"], []],                               # Vosges
	[5.0, 16.5, 43.5, 48.2, ["chamois", "bouquetin", "lagopede", "renard", "lievre", "chevreuil"], ["gypaete", "aigle"]],   # Alpes
	[16.5, 27.5, 44.5, 50.0, ["chamois", "elaphe", "chevreuil", "renard"], ["aigle"]],                      # Carpates
	[38.0, 49.0, 40.5, 44.5, ["chamois", "chevreuil", "renard"], ["gypaete", "vautour"]],                   # Caucase
	[68.0, 90.0, 38.0, 47.0, ["ibex", "chevreuil_siberie", "renard"], ["gypaete", "aigle"]],                # Tian Shan
	[139.0, 146.0, 41.3, 46.0, ["cerf", "renard_ezo", "lievre"], []],                                       # Hokkaido
	[135.0, 142.0, 34.0, 41.3, ["serow", "lagopede", "renard"], ["aigle"]],                                 # Honshu
	[125.0, 131.0, 33.0, 43.0, ["chevreuil_siberie", "lievre_coree"], ["aigle"]],                                 # Corée
	[-130.0, -119.5, 45.0, 60.0, ["chevre", "lievre_amerique", "orignal", "renard"], []],                   # Chaîne côtière
	[-119.5, -103.0, 35.0, 60.0, ["wapiti", "orignal", "mouflon", "chevre", "lievre_amerique"], ["aigle"]], # Rocheuses
	[-85.0, -55.0, 41.0, 60.0, ["virginie", "orignal", "renard", "lievre_amerique"], []],                   # Laurentides
	[-73.0, -66.0, -36.5, -20.0, ["guanaco", "culpeo"], ["condor"]],                                        # Andes centrales
	[-76.0, -65.0, -56.0, -36.5, ["elaphe", "culpeo", "lievre_europe"], ["condor"]],                        # Patagonie
	[166.0, 179.0, -48.0, -34.0, ["chamois", "lievre_europe"], []],                                         # Nouvelle-Zélande
	[140.0, 154.0, -44.0, -28.0, ["renard", "lievre_europe"], ["aigle_australie"]],                         # Alpes australiennes
	[26.0, 31.0, -32.0, -27.0, ["rhebok"], ["gypaete"]],                                                    # Maloti-Drakensberg
]
const REPLI := [["renard", "lievre_europe"], []]   ## ailleurs : deux espèces répandues, sans rien inventer

const VEILLE := 450.0            ## au-delà, une harde dort
const VEILLE_VOL := 1100.0
enum { BROUTE, GRATTE, MARCHE, GUETTE, FUIT }

var betes: Array[Dictionary] = []   ## {node, vue, kind, mesh, home, but, etat, ...}
var _hardes: Array[Dictionary] = []
var _props: Props
var _station: StationData
var _monde: World
var _air: Ascendances
var _tic := 0.0
var _image := 0
var _vu := Vector3.ZERO
var _vite := 0.0
var _moteur := false
var _r := RandomNumberGenerator.new()


## [espèces au sol, rapaces] de la région où se trouve la station.
static func especes(doc: Dictionary) -> Array:
	var lon := float(doc.get("lon", 0.0))
	var lat := float(doc.get("lat", 0.0))
	for r: Array in REGIONS:
		if lon >= r[0] and lon <= r[1] and lat >= r[2] and lat <= r[3]:
			return [r[4], r[5]]
	return REPLI


static func modele(kind: String) -> String:
	return PARENTS[kind][0] if PARENTS.has(kind) else kind


func setup(props: Props) -> void:
	_props = props
	_station = props.station
	_r.seed = hash(_station.id)
	var liste := especes(_station.doc)
	var lieux: Array = (_station.doc.fauna as Array).duplicate()
	var sols: Array = liste[0]
	for i in mini(lieux.size(), 9):
		_harde(sols[i % sols.size()], _lieu(lieux, sols[i % sols.size()]))
	if liste[1]:
		_air = Ascendances.new()
		_air.station = _station
		add_child(_air)
		for i in 3:
			_rapace(liste[1][i % (liste[1] as Array).size()], i)
	# Le carnet ne demande que ce que l'on peut vraiment croiser.
	var vus := []
	for b in betes:
		if not b.kind in vus:
			vus.append(b.kind)
	_station.doc.fauna_kinds = vus


## Le lieu prévu qui convient le mieux à l'espèce : bois ou alpage. Puis, autour, un replat à l'écart des pistes.
func _lieu(lieux: Array, kind: String) -> Vector2:
	var bois := modele(kind) in EN_FORET
	var best := 0
	var note := -1e9
	for i in lieux.size():
		var haut := _station.height_at(lieux[i][0], lieux[i][1]) / float(_station.doc.exaggeration) + float(_station.doc.base_alt) - float(_station.doc.treeline_m)
		var n := (-absf(haut + 150.0) if bois else minf(haut, 300.0)) + _r.randf() * 40.0
		if n > note:
			note = n
			best = i
	var c := Vector2(lieux[best][0], lieux[best][1])
	lieux.remove_at(best)
	var choix := c
	note = -1e9
	for k in 40:
		var p := c + Vector2.from_angle(_r.randf() * TAU) * _r.randf() * 160.0
		if not _props._praticable(p):
			continue
		var n := -maxf(_station.piste_distance(p.x, p.y), -32.0) * 3.0 - p.distance_to(c) * 0.15
		n -= maxf(0.82 - _station.normal_at(p.x, p.y, 6.0).y, 0.0) * 600.0
		if n > note:
			note = n
			choix = p
	return choix


func _bete(kind: String, portee: float) -> Dictionary:
	var mesh := modele(kind)
	var n := _props._seul_noeud("ani_" + mesh, 0, portee, _props._poil)
	var t: float = (PARENTS[kind][1] if PARENTS.has(kind) else 1.0) * _r.randf_range(0.88, 1.04)
	n.scale = Vector3.ONE * t
	n.visible = false
	var vue: GeometryInstance3D = n.get_child(0)
	vue.set_instance_shader_parameter("taille", GARROT.get(mesh, 0.0) * t)   # sa hauteur à elle
	vue.set_instance_shader_parameter("cou", COU.get(mesh, 0.45))
	var b := {"node": n, "vue": vue, "kind": kind, "mesh": mesh, "taille": float(GARROT.get(mesh, 0.0)), "echelle": t}
	betes.append(b)
	return b


func _harde(kind: String, c: Vector2) -> void:
	var mesh := modele(kind)
	var h := {"c": c, "betes": [], "peur": PEUR.get(mesh, [55.0, 28.0, 9.0]), "eveil": false, "loin": false, "rang": _hardes.size()}
	for j in int(NOMBRE.get(mesh, 3)):
		var p := _props._ecart_libre(c, Vector2.from_angle(j * 2.4 + 1.0) * (1.5 + j * 1.8) * (1.0 + float(GARROT[mesh])) if j else Vector2(0.01, 0))
		if not p.is_finite():
			continue
		var b := _bete(kind, VEILLE)
		b.merge({"home": p, "but": p, "etat": BROUTE, "attente": _r.randf_range(1.0, 8.0), "v": 0.0, "pas": _r.randf(), "marche": 0.0, "allure": 0.0,
			"broute": 1.0, "tourne": 0.0, "gratte": 0.0, "regard": 0.0, "bloque": 0.0})
		(b.node as Node3D).position = _station.ground(p.x, p.y)
		(b.node as Node3D).rotation.y = _r.randf() * TAU
		h.betes.append(b)
	if h.betes:
		_hardes.append(h)


func _rapace(kind: String, i: int) -> void:
	var lieux: Array = _station.doc.fauna
	if lieux.is_empty():
		return
	var l: Array = lieux[(i * 4) % lieux.size()]
	var f := _air.proche(_station.ground(l[0], l[1]))
	if f == null:
		return
	var b := _bete(kind, VEILLE_VOL)
	b.merge({"col": f, "angle": _r.randf() * TAU, "haut": _r.randf_range(45.0, 90.0), "sens": 1.0 if i % 2 else -1.0, "file": false, "bat": 0.0, "tangage": 0.0})
	(b.node as Node3D).position = f.pied + Vector3(0, b.haut, 0)
	(b.node as Node3D).rotation_order = EULER_ORDER_YXZ


# ---------------------------------------------------------------- la vie

func advance(delta: float, joueur: Vector3, t: float) -> void:
	_tic -= delta
	if _tic <= 0.0:
		_vite = lerpf(_vite, minf(joueur.distance_to(_vu) / (0.4 - _tic), 40.0), 0.6)
		_vu = joueur
		_tic = 0.4
		_reveil(joueur)
	_image += 1
	for h in _hardes:
		if h.eveil:
			h.retard = float(h.get("retard", 0.0)) + delta
			if h.loin and _image % 4 != int(h.rang) % 4:   # au-delà de 130 m, une image sur quatre suffit
				continue
			for b: Dictionary in h.betes:
				_vivre(b, h, h.retard, joueur)
			h.retard = 0.0
	for b in betes:
		if b.has("col") and (b.node as Node3D).visible:
			_planer(b, delta, t)


## Deux fois par seconde : qui dort, et qui a vu le joueur.
func _reveil(joueur: Vector3) -> void:
	if _monde == null:
		_monde = get_parent().get_parent() as World
	var main := _monde.get_parent() if _monde else null
	var skieur: Skier = main.get("skier") if main else null
	_moteur = skieur != null and skieur.engin is Motoneige
	for h in _hardes:
		var bete: Node3D = h.betes[0].node
		h.eveil = bete.position.distance_squared_to(joueur) < VEILLE * VEILLE
		h.loin = bete.position.distance_squared_to(joueur) > 130.0 * 130.0
		for b: Dictionary in h.betes:
			(b.node as Node3D).visible = h.eveil
		if h.eveil:
			_alerte(h, joueur)
	if _air and _monde:
		_air.sky = _monde.sky
		var jour := _air.soleil() > 0.08 or (_monde.sky.sun_height() > 0.1 and _monde.sky.visibility() > 900.0)
		for b in betes:
			if b.has("col"):
				(b.node as Node3D).visible = jour and (b.node as Node3D).position.distance_squared_to(joueur) < VEILLE_VOL * VEILLE_VOL


## Une seule bête inquiète suffit : toute la harde lève la tête, ou part du même côté.
func _alerte(h: Dictionary, joueur: Vector3) -> void:
	var pres := 1e9
	for b: Dictionary in h.betes:
		pres = minf(pres, (b.node as Node3D).position.distance_to(joueur))
	var bruit := 2.6 if _moteur else (0.7 if _vite < 1.5 else 1.0)
	var fuit: bool = h.betes[0].etat == FUIT
	if pres < h.peur[1] * bruit:
		if fuit and float(h.get("depuis", 0.0)) > Time.get_ticks_msec() - 2500.0:
			return
		h.depuis = Time.get_ticks_msec()
		var cap := _issue(h, joueur)
		for b: Dictionary in h.betes:
			var ici := Vector2((b.node as Node3D).position.x, (b.node as Node3D).position.z)
			b.etat = FUIT
			b.but = ici + cap.rotated(_r.randf_range(-0.15, 0.15)) * _r.randf_range(0.85, 1.1)
			b.attente = 8.0 + _r.randf() * 5.0
	elif pres < h.peur[0] * bruit and not fuit:
		for b: Dictionary in h.betes:
			b.calme = -1
			b.etat = GUETTE
			b.attente = _r.randf_range(2.0, 6.0)


## Où fuir : loin du joueur, plutôt vers le haut, jamais sur une piste ni contre un mur.
func _issue(h: Dictionary, joueur: Vector3) -> Vector2:
	var n: Node3D = h.betes[0].node
	var ici := Vector2(n.position.x, n.position.z)
	var loin := (ici - Vector2(joueur.x, joueur.z)).normalized()
	var best := loin * 40.0
	var note := -1e9
	for k in 9:
		var cap := loin.rotated((k - 4) * 0.32) * (110.0 if _moteur else 75.0)
		var x := loin.dot(cap.normalized()) * 3.0
		for part: float in [0.35, 0.7, 1.0]:
			var p := ici + cap * part
			if not _props._praticable(p):
				x -= 2.0
				continue
			x -= 1.2 * smoothstep(-20.0, 0.0, _station.piste_distance(p.x, p.y))
			x -= maxf(0.72 - _station.normal_at(p.x, p.y, 6.0).y, 0.0) * 12.0
		var q := ici + cap
		x += clampf((_station.height_at(q.x, q.y) - n.position.y) / 60.0, -0.6, 0.8)
		if x > note:
			note = x
			best = cap
	return best


func _sol(x: float, z: float) -> float:
	return _station.height_at(x, z) + (_monde.snow.relief_at(x, z) if _monde else 0.0)


func _vivre(b: Dictionary, h: Dictionary, delta: float, joueur: Vector3) -> void:
	if b.get("calme", -1) == b.etat and b.attente > delta:   # immobile, tête posée : rien ne change
		b.attente -= delta
		return
	var n: Node3D = b.node
	var ici := Vector2(n.position.x, n.position.z)
	var garrot: float = b.taille * b.echelle
	var reste: Vector2 = b.but - ici
	b.attente -= delta
	var but_v := 0.0
	if b.etat == FUIT or b.etat == MARCHE:
		if reste.length() < 0.8 or b.attente < 0.0:
			b.etat = GUETTE if b.etat == FUIT else BROUTE
			b.attente = _r.randf_range(4.0, 9.0)
		else:
			but_v = float(h.peur[2]) if b.etat == FUIT else (0.75 + 0.35 * garrot)
	elif b.attente < 0.0:
		_occuper(b, h, ici)
	# Le corps va où pointe la tête : la bête tourne en avançant, elle ne glisse pas de côté.
	if but_v > 0.0:
		var ecart := angle_difference(n.rotation.y, atan2(-reste.x, -reste.y))
		n.rotation.y += clampf(ecart, -delta * 3.2, delta * 3.2) if b.etat == FUIT else clampf(ecart, -delta * 1.4, delta * 1.4)
		but_v *= clampf(1.25 - absf(ecart) * 0.7, 0.25, 1.0)
	b.v = move_toward(b.v, but_v, delta * (9.0 if b.etat == FUIT else 1.6))
	var v: float = b.v
	if v > 0.01:
		var suite := ici - Vector2(sin(n.rotation.y), cos(n.rotation.y)) * v * delta
		if _props._praticable(suite) or not _props._praticable(ici):
			ici = suite
		else:   # un mur ou un arbre devant : elle choisit un passage libre et s'y tient
			b.v = 0.0
			b.detour = float(b.get("detour", 0.0)) - delta
			if b.detour <= 0.0:
				b.detour = 0.8
				for a: float in [0.6, -0.6, 1.2, -1.2, 1.9, -1.9, PI]:
					var cap := reste.normalized().rotated(a)
					if _props._praticable(ici + cap * 1.5) and _props._praticable(ici + cap * 4.0):
						b.but = ici + cap * 7.0
						break
	var au_pas := 0.75 + 0.35 * garrot
	b.allure = move_toward(b.allure, smoothstep(au_pas * 1.3, au_pas * 1.3 + 2.5, v), delta * 2.5)
	b.marche = clampf(v / (au_pas * 0.6), 0.0, 1.0)
	# longueur d'un tour de pas = recul du sabot posé / part du temps d'appui (mêmes nombres que faune.gdshader)
	b.pas = fposmod(b.pas + v * delta * lerpf(0.65, 0.30, b.allure) / (2.0 * lerpf(0.32, 0.46, b.allure) * garrot), 1.0)
	b.gratte = move_toward(b.gratte, 1.0 if b.etat == GRATTE and v < 0.05 and fposmod(b.attente, 3.0) > 1.0 else 0.0, delta * 3.0)
	if b.gratte > 0.0 and v < 0.05:
		b.pas = fposmod(b.pas + delta * 1.5, 1.0)
	var tete := 0.0
	if v < 0.05:
		tete = 1.0 if b.etat == BROUTE else (0.72 if b.etat == GRATTE else 0.0)
	b.broute = move_toward(b.broute, tete, delta * (2.6 if b.etat in [GUETTE, FUIT] else 0.9))
	var vers := 0.0
	if b.etat == GUETTE and n.position.distance_squared_to(joueur) < 160.0 * 160.0:
		vers = clampf(angle_difference(n.rotation.y, atan2(ici.x - joueur.x, ici.y - joueur.z)), -1.3, 1.3)
	b.tourne = lerpf(b.tourne, vers, 1.0 - exp(-delta * 3.5))
	var vue: GeometryInstance3D = b.vue
	if v > 0.01 or not b.has("pose"):
		b.pose = true
		n.position = Vector3(ici.x, _sol(ici.x, ici.y) - 0.02 * garrot, ici.y)
		b.releve = int(b.get("releve", -1)) + 1
		if b.releve % 4 == 0:   # la pente change lentement : quatre hauteurs, une image sur quatre
			var av := Vector2(-sin(n.rotation.y), -cos(n.rotation.y))
			var cote := Vector2(-av.y, av.x)
			var l := maxf(garrot * 0.5, 0.15)
			var p := Vector2((_sol(ici.x + cote.x * l, ici.y + cote.y * l) - _sol(ici.x - cote.x * l, ici.y - cote.y * l)) / (2.0 * l),
				(_sol(ici.x - av.x * l, ici.y - av.y * l) - _sol(ici.x + av.x * l, ici.y + av.y * l)) / (2.0 * l))
			b.pente = p.clampf(-0.9, 0.9)
		vue.set_instance_shader_parameter("pente", (b.pente as Vector2))
	vue.set_instance_shader_parameter("pas", b.pas)
	vue.set_instance_shader_parameter("marche", b.marche)
	vue.set_instance_shader_parameter("allure", b.allure)
	vue.set_instance_shader_parameter("broute", b.broute * (0.5 if b.mesh in ["lievre", "lievre_brun"] else 0.7 if b.mesh in ["renard", "culpeo"] else 1.0))   # déjà bas sur pattes
	vue.set_instance_shader_parameter("tourne", b.tourne)
	vue.set_instance_shader_parameter("gratte", b.gratte)
	b.calme = b.etat if v == 0.0 and b.allure == 0.0 and b.gratte == 0.0 and b.broute == tete and vers == 0.0 and absf(b.tourne) < 0.005 \
		and b.etat in [BROUTE, GUETTE] else -1


## Une autre occupation ; revenue au calme, la bête regagne peu à peu son coin.
func _occuper(b: Dictionary, h: Dictionary, ici: Vector2) -> void:
	var x := _r.randf()
	var rode: bool = b.mesh in ["renard", "culpeo"]       # un renard ne broute pas : il trotte, s'arrête, écoute
	b.attente = _r.randf_range(4.0, 11.0)
	if x < (0.6 if rode else 0.28):
		b.etat = MARCHE
		var c: Vector2 = b.home if ici.distance_to(b.home) < 40.0 else ici + (b.home - ici).normalized() * 25.0
		b.but = c + Vector2.from_angle(_r.randf() * TAU) * _r.randf_range(3.0, 30.0 if rode else 10.0)
		b.attente = 30.0
		if not _props._praticable(b.but) or _station.piste_distance(b.but.x, b.but.y) > -8.0:
			b.but = ici
	elif x < 0.44 or rode:
		b.etat = GUETTE
	elif x < 0.68 and not b.mesh in ["lievre", "lievre_brun", "lagopede"]:
		b.etat = GRATTE
	else:
		b.etat = BROUTE


## Le rapace spirale dans sa colonne en gagnant de la hauteur, puis file vers la suivante en la perdant.
func _planer(b: Dictionary, delta: float, t: float) -> void:
	var n: Node3D = b.node
	var f: Ascendances.Colonne = b.col
	var avant := n.position
	var l := _air.inclinaison()
	var lacet := n.rotation.y
	var gite := 0.0
	if b.file:
		var vers := f.pied + Vector3(0, 45.0, 0)
		var d := vers - avant
		var plat := Vector2(d.x, d.z)
		lacet += clampf(angle_difference(lacet, atan2(-d.x, -d.z)), -delta * 0.7, delta * 0.7)
		gite = clampf(angle_difference(lacet, atan2(-d.x, -d.z)), -0.5, 0.5)
		var pique := clampf(d.y / maxf(plat.length(), 20.0), -0.16, 0.10)
		var bas := _station.height_at(avant.x, avant.z) + 30.0
		if avant.y < bas:
			pique = 0.12
		n.position += Vector3(-sin(lacet), pique, -cos(lacet)) * 14.0 * delta
		if plat.length() < 45.0:
			b.file = false
			b.haut = n.position.y - f.pied.y
			b.angle = atan2(n.position.z - f.pied.z, n.position.x - f.pied.x)
	else:
		var r := 30.0
		b.angle += b.sens * 11.0 / r * delta
		b.haut += (0.4 + 1.1 * _air.soleil()) * delta
		var c := f.pied + Vector3(l.x * b.haut, b.haut, l.y * b.haut)
		var vise := c + Vector3(cos(b.angle), 0, sin(b.angle)) * r
		n.position = n.position.lerp(vise, 1.0 - exp(-delta * 2.0))
		n.position.y = maxf(n.position.y, _station.height_at(n.position.x, n.position.z) + 18.0)
		var dv := n.position - avant
		if dv.length_squared() > 1e-6:
			lacet = lerp_angle(lacet, atan2(-dv.x, -dv.z), 1.0 - exp(-delta * 4.0))
		gite = -b.sens * 0.42
		if b.haut > 130.0:
			var ailleurs := f.pied + Vector3(cos(b.angle), 0, sin(b.angle)) * 420.0
			var g := _air.proche(ailleurs)
			if g and g != f:
				b.col = g
				b.file = true
			else:
				b.haut = 60.0
	n.rotation.y = lacet
	n.rotation.z = lerpf(n.rotation.z, gite, 1.0 - exp(-delta * 1.5))
	# quelques coups d'aile de temps en temps, sinon plané, ailes un peu relevées
	var bat := smoothstep(0.86, 0.95, sin(t * 0.23 + b.echelle * 40.0))
	b.bat += delta * 15.0
	(b.vue as GeometryInstance3D).set_instance_shader_parameter("aile", 0.06 + sin(b.bat) * 0.34 * bat + sin(t * 1.7) * 0.015)
