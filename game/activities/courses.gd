class_name Courses
extends Node3D
## Programme d'épreuves de la station, tiré de ses vraies pistes : descentes, slaloms, courses, sauts,
## sortie aux flambeaux, vol balisé. Aucune vraie compétition n'est reprise : le nom dit l'épreuve et la piste.
## Les temps des médailles sont estimés d'après la longueur et la pente.

signal presente(e: Dictionary)  ## au départ, avant le décompte
signal partie(e: Dictionary)
signal finie(resultat: Dictionary)

enum Phase { LIBRE, PRET, COURSE }

const GENRES := {
	"descente": ["Descente chronométrée", "Franchis les portes jusqu'à l'arrivée. Une porte manquée coûte 5 s."],
	"slalom": ["Slalom", "Passe entre les piquets. Une porte manquée coûte 3 s."],
	"geant": ["Slalom géant", "De grands virages de porte en porte. Une porte manquée coûte 3 s."],
	"parallele": ["Slalom parallèle", "Deux tracés côte à côte, un adversaire. Une porte manquée coûte 3 s."],
	"course": ["Course en ligne", "Sept adversaires partent avec toi. Une porte manquée coûte 5 s."],
	"freeride": ["Freeride à points", "Ligne libre jusqu'à l'arrivée. Pente, fluidité, sauts et contrôle font une note sur 100. Une chute coûte cher."],
	"motoneige": ["Montée à motoneige", "Remonte la piste en motoneige, de porte en porte. Une porte manquée coûte 5 s."],
	"sauts": ["Concours de sauts", "Deux minutes : le temps en l'air et les rotations donnent des points. Une chute n'en donne pas."],
	"flambeaux": ["Descente aux flambeaux", "De nuit, suis les flambeaux avec le groupe. Seul le nombre de portes compte."],
	"vol": ["Vol balisé", "Sors la voile face à la pente, puis passe dans les anneaux."],
}
const PROPRE := 1.03                   ## l'or, rapporté à la descente calculée d'un bon skieur
const ENTRE_DEPARTS := 16.0       ## m entre deux banderoles
const ECARTS := [Vector2.ZERO, Vector2(18, 0), Vector2(0, 18), Vector2(0, -18), Vector2(36, 0), Vector2(18, 20), Vector2(18, -20)]      ## autres places du départ : en avant, de côté
const PAR_PORTES := {"slalom": 11.8, "geant": 13.0, "parallele": 11.8}      ## m/s, bon skieur entre les portes
const HEURES := {"descente": 9.5, "slalom": 11.0, "geant": 12.5, "freeride": 13.0, "course": 13.5, "parallele": 14.5,
	"sauts": 15.0, "motoneige": 15.5, "vol": 16.0, "flambeaux": 20.0}
const CHRONO := ["descente", "slalom", "geant", "parallele", "motoneige"]
const NIVEAUX := {"verte": "Facile", "bleue": "Facile", "rouge": "Moyen", "noire": "Difficile", "itineraire": "Difficile"}
const MEDAILLES := ["", "Bronze", "Argent", "Or"]
const COULEURS := [Color("b9c6e6"), Color("d08a55"), Color("d5dde6"), Color("f5c542")]
const AMENDE := {"descente": 5.0, "slalom": 3.0, "geant": 3.0, "parallele": 3.0, "course": 5.0, "motoneige": 5.0}
const VESTES := ["d8432f", "2f6fd0", "f0b429", "2e9e6b", "8a56b0", "e8e8e8", "e07a3a", "3aa6b8"]
const RISQUE := 4                     ## freeride annulé à partir de ce degré d'avalanche
const SAUTS := 120.0
const DECOMPTE := 3.0

var main: Main
var phase := Phase.LIBRE
var epreuve := {}
var temps := 0.0
var compte := 0.0              ## avant le départ
var porte := 0                 ## prochaine
var manquees := 0
var points := 0
var rivaux: Array[Dictionary] = []   ## {id, qui, pnj, pose, k, d, temps, vite}
var note := {}                 ## freeride : ce que le jury a vu
var panneau := Vector3.INF
var _liste: Array[Dictionary] = []
var _cap := Vector3.FORWARD
var _avant := Vector3.ZERO
var _decor: Node3D
var _tableau: Node3D
var _lampes: Array[OmniLight3D] = []
var _k := 0
var _annonce := ""
var _mort := false
var stade: Stade
var _departs: Node3D
var _public: Array[String] = []
var _site := Vector3.INF
var _tick := 0.0


func _init(m: Main) -> void:
	main = m


## Nouvelle station : programme et tableau d'affichage.
func monde() -> void:
	arreter()
	_liste.clear()
	_generer()
	_dresser_tableau()
	_dresser_departs()
	_congedier()


func liste() -> Array[Dictionary]:
	return _liste


# ---------------------------------------------------------------- programme

func _generer() -> void:
	var st := main.world.station
	var par := {}
	for r in main.world.activities.runs:
		var pts: Array = r.points
		if pts.size() < 6:
			continue
		var ligne := PackedVector2Array(pts)
		if st.height_at(pts[0].x, pts[0].y) < st.height_at(pts[-1].x, pts[-1].y):
			ligne.reverse()
		while ligne.size() > 6 and _baisse(ligne, 0) < 3.0:      # on part là où ça glisse, pas sur un replat
			ligne = ligne.slice(1)
		ligne = ligne.slice(0, 56)               # trois kilomètres suffisent
		var d := {"nom": r.name, "niveau": r.difficulty, "ligne": ligne, "long": (ligne.size() - 1) * Activities.CHECK,
			"chute": st.height_at(ligne[0].x, ligne[0].y) - st.height_at(ligne[-1].x, ligne[-1].y)}
		if float(d.chute) < 40.0 or _bosse(ligne) > 4.0 or _allure(ligne, 0.5, 1.0).temps * 5.0 > float(d.long):
			continue
		var plats := range(ligne.size() - 1).filter(func(i: int) -> bool: return _baisse(ligne, i) < 1.5).size()
		d.note = float(d.chute) - _remontees(ligne) * 6.0 - plats * 15.0 - _genes(ligne) * 100.0 - maxf(_lacets(ligne) - 6.0, 0.0) * 12.0
		d.bonne = float(d.chute) > float(d.long) * 0.13 and float(d.long) >= 350.0      # ni route forestière, ni raidillon de 15 s
		if not par.has(r.difficulty):
			par[r.difficulty] = []
		par[r.difficulty].append(d)
	for n: String in par:
		par[n].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.note > b.note)
	var prises := {}
	var prendre := func(ordre: Array) -> Dictionary:
		for tour in 3:                       # une bonne piste neuve, sinon on en reprend une bonne, sinon n'importe laquelle
			for n: String in ordre:
				for d: Dictionary in par.get(n, []):
					if tour == 2 or d.bonne and (tour == 1 or not prises.has(d.nom)):
						prises[d.nom] = true
						return d
		return {}
	for i in (st.doc.slaloms as Array).size():      # d'abord : leurs départs sont fixes
		_slalom(i)
	for n: Array in [["bleue", "verte", "rouge", "noire"], ["rouge", "noire", "bleue"], ["noire", "itineraire", "rouge"]]:
		_piste("descente", prendre.call(n))
	_portes_larges("geant", prendre.call(["rouge", "bleue", "noire"]))
	_portes_larges("parallele", prendre.call(["bleue", "rouge", "verte"]))
	_freeride(par)
	_moto(par)
	_piste("course", prendre.call(["bleue", "verte", "rouge"]))
	_piste("course", prendre.call(["rouge", "noire", "bleue"]))
	_piste("sauts", prendre.call(["rouge", "noire", "bleue", "verte"]))
	var douces: Array = (par.get("verte", []) + par.get("bleue", [])).filter(func(d: Dictionary) -> bool: return d.note > 60.0 and not prises.has(d.nom))
	_piste("flambeaux", douces[0] if douces else prendre.call(["bleue", "rouge", "verte", "noire"]))
	_vol(par)
	_liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.heure < b.heure)


## Mètres perdus d'un point de passage au suivant.
func _baisse(l: PackedVector2Array, i: int) -> float:
	var st := main.world.station
	return st.height_at(l[i].x, l[i].y) - st.height_at(l[i + 1].x, l[i + 1].y)


## La plus longue remontée d'un seul tenant : au-delà de quelques mètres, on finit à pied.
func _bosse(l: PackedVector2Array) -> float:
	var monte := 0.0
	var pire := 0.0
	var y := main.world.station.height_at(l[0].x, l[0].y)
	for i in (l.size() - 1) * 5:
		var p := l[i / 5].lerp(l[i / 5 + 1], (i % 5 + 1) / 5.0)
		var suite := main.world.station.height_at(p.x, p.y)
		monte = maxf(monte + suite - y, 0.0)
		pire = maxf(pire, monte)
		y = suite
	return pire


## Radians tournés en tout : une route forestière en épingles fait une mauvaise épreuve de vitesse.
func _lacets(l: PackedVector2Array) -> float:
	var t := 0.0
	for i in l.size() - 2:
		t += absf((l[i + 1] - l[i]).angle_to(l[i + 2] - l[i + 1]))
	return t


## Rochers et autres obstacles posés en travers de la ligne.
func _genes(l: PackedVector2Array) -> int:
	var n := 0
	for i in (l.size() - 1) * 20:
		var p := l[i / 20].lerp(l[i / 20 + 1], (i % 20) / 20.0)
		n += int(main.world.solids.blocks(main.world.station.ground(p.x, p.y), 2.5))
	return n


## Mètres à remonter le long d'une piste.
func _remontees(l: PackedVector2Array) -> float:
	var st := main.world.station
	var s := 0.0
	for i in l.size() - 1:
		s += maxf(st.height_at(l[i + 1].x, l[i + 1].y) - st.height_at(l[i].x, l[i].y), 0.0)
	return s


func _ajouter(e: Dictionary) -> void:
	var g: String = e.genre
	if g != "slalom" and _liste.any(func(x: Dictionary) -> bool: return x.genre == g and x.lieu == e.lieu):
		return                                # deux fois la même épreuve sur la même piste n'apporte rien
	e.titre = GENRES[g][0]
	e.heure = float(HEURES[g]) + 0.5 * _liste.filter(func(x: Dictionary) -> bool: return x.genre == g).size()
	e.id = "%s/%s" % [g, e.lieu]
	while _liste.any(func(x: Dictionary) -> bool: return x.id == e.id):
		e.id += "+"
	e.arrivee = (e.portes[-1] as Dictionary).p
	var ou: Vector2 = e.depart
	var large: Vector2 = (e.cap as Vector2).orthogonal()
	var libre := false
	for pas: Vector2 in ([Vector2.ZERO] if e.genre == "slalom" else ECARTS):
		e.depart = ou + e.cap * pas.x + large * pas.y
		if e.genre != "slalom":            # ni pylône ni mur au départ
			var o := main.cam.clear_spot(main.world.station.ground(e.depart.x, e.depart.y), Vector3(e.cap.x, 0.0, e.cap.y))
			e.depart = Vector2(o.x, o.z)
		if g == "vol" and not _degage(e.depart, e.cap):      # décalé, il faut encore pouvoir y décoller
			continue
		if _liste.all(func(x: Dictionary) -> bool: return e.depart.distance_to(x.depart) >= ENTRE_DEPARTS):
			libre = true
			break
	if not libre:                         # station minuscule : une épreuve de moins plutôt que deux banderoles emmêlées
		return
	_adversaires(e)
	_liste.append(e)


## Concurrents fixes de l'épreuve. Les trois premiers sont les médailles : battre le premier, c'est l'or.
func _adversaires(e: Dictionary) -> void:
	if e.genre == "flambeaux":
		return
	var h := RandomNumberGenerator.new()
	h.seed = hash(main.world.station.id + str(e.id))
	var liste: Array[Dictionary] = []
	for i in (7 if e.genre == "course" else 9):
		var v := 0.0
		match e.genre:
			"course": v = snappedf(_allure(e.ligne, _posture(i), 0.97 - 0.012 * i).temps, 0.1)
			"sauts": v = roundf(float(e.seuils[0]) * maxf(1.0 - 0.2 * i + 0.01 * i * i, 0.06) / 10.0) * 10.0
			"freeride": v = roundf(84.0 - 9.0 * i + h.randf_range(-1.5, 1.5) * minf(i, 1.0))
			"vol": v = maxf(7.0 - i, 0.0)
			_: v = snappedf(float(e.seuils[0]) * (1.0 + [0.0, 0.02, 0.045, 0.06, 0.075, 0.09, 0.105, 0.125, 0.148][i] + h.randf_range(-0.004, 0.004) * minf(i, 1.0)), 0.1)
		liste.append({"dossard": 10 + i * 4 + h.randi() % 4, "v": v})
	Identites.engager(liste, e, main.world.station)
	e.adversaires = liste
	if e.genre != "course":
		e.seuils = [liste[0].v, liste[1].v, liste[2].v]


## Redressé (0) ou en recherche de vitesse (1) : le meilleur des rivaux reste plus bas que le dernier.
static func _posture(i: int) -> float:
	return 0.80 - 0.1 * i


func _par_portes(depart: Vector2, portes: Array) -> PackedVector2Array:
	var l := PackedVector2Array([depart])
	for g: Dictionary in portes:
		l.append(Vector2(g.p.x, g.p.z))
	return l


## Temps d'un slalom : de porte en porte, ou plus droit quand le dévers ferait remonter vers la porte.
func _entre_portes(l: PackedVector2Array, portes: Array, v: float) -> float:
	return minf(_allure(_par_portes(l[0], portes), 0.6, 1.0, v).temps, _allure(l, 0.6, 1.0, v * 0.93).temps)


## Descente calculée d'un bon skieur, avec les frottements du jeu : vitesse tous les 5 m et temps final.
## `porte_v` : allure que permettent les portes d'un slalom.
## `posture` : 0 debout, 1 en recherche de vitesse ; `tenue` : part de la vitesse permise dans les courbes.
func _allure(l: PackedVector2Array, posture: float, tenue: float, porte_v := 0.0) -> Dictionary:
	var st := main.world.station
	var pentes := PackedFloat32Array()
	var bornes := PackedFloat32Array()
	for i in l.size() - 1:
		var seg := l[i].distance_to(l[i + 1])
		var n := maxi(roundi(seg / 5.0), 1)
		var tourne := 0.0
		if i + 2 < l.size():
			tourne = absf((l[i + 1] - l[i]).angle_to(l[i + 2] - l[i + 1])) / maxf(minf(seg, l[i + 1].distance_to(l[i + 2])), 1.0)
		for m in n:
			var a := l[i].lerp(l[i + 1], float(m) / n)
			var b := l[i].lerp(l[i + 1], float(m + 1) / n)
			pentes.append((st.height_at(a.x, a.y) - st.height_at(b.x, b.y)) / maxf(a.distance_to(b), 0.5))
			if porte_v > 0.0:
				bornes.append(porte_v * tenue)
				continue
			bornes.append(minf(sqrt(9.0 / maxf(tourne, 1e-4)), 34.0) * tenue if m * 2 > n else (bornes[-1] if bornes else 34.0))
	for i in range(bornes.size() - 2, -1, -1):          # on freine avant la courbe
		bornes[i] = minf(bornes[i], sqrt(bornes[i + 1] * bornes[i + 1] + 2.0 * 3.5 * 5.0))
	var air := lerpf(Tuning.AIR_STAND, Tuning.AIR_TUCK, posture)
	var glisse := Tuning.by_hardness(Tuning.GLIDE, 0.55)
	var v := 0.5
	var t := 0.0
	for i in pentes.size():
		var acc := 9.81 * (pentes[i] - glisse) / sqrt(1.0 + pentes[i] * pentes[i]) - air * v * v
		if v < 9.5 and pentes[i] < 0.16:
			acc += minf(Tuning.PUSH_FORCE, Tuning.PUSH_POWER / maxf(v, 1.0))
		var w := clampf(sqrt(maxf(v * v + 2.0 * acc * 5.0, 1.0)), minf(Tuning.PUSH_STEEP, bornes[i]), bornes[i])
		t += 10.0 / (v + w)
		v = w
	return {"temps": t, "bornes": bornes}


func _piste(genre: String, d: Dictionary) -> void:
	if d.is_empty():
		return
	var l: PackedVector2Array = d.ligne
	var portes: Array[Dictionary] = []
	var pas := 2 if genre == "flambeaux" else 4
	for i in range(pas, l.size() - pas, pas):
		portes.append(_porte(l, i, 14.0))
	portes.append(_porte(l, l.size() - 1, 22.0))
	var vite := clampf(11.0 + 30.0 * float(d.chute) / float(d.long), 11.0, 21.0)
	var or_: float = _allure(l, 0.9, 1.0).temps * PROPRE
	var e := {"genre": genre, "lieu": d.nom, "niveau": d.niveau, "ligne": l, "portes": portes, "vite": vite,
		"long": d.long, "chute": d.chute, "depart": l[0] + (l[1] - l[0]).normalized() * 12.0, "cap": (l[1] - l[0]).normalized()}
	match genre:
		"descente": e.seuils = [or_, roundf(or_ * 1.2), roundf(or_ * 1.5)]
		"course": e.seuils = [1, 2, 3]
		"sauts": e.seuils = [1500, 900, 400]
		"flambeaux": e.seuils = [portes.size(), ceili(portes.size() * 0.85), ceili(portes.size() * 0.6)]
	_ajouter(e)


## Géant et parallèle : portes en quinconce autour de l'axe d'une vraie piste.
func _portes_larges(genre: String, d: Dictionary) -> void:
	if d.is_empty():
		return
	var duel := genre == "parallele"
	var l: PackedVector2Array = (d.ligne as PackedVector2Array).slice(0, 8 if duel else 21)
	var st := main.world.station
	var portes: Array[Dictionary] = []
	var autres: Array[Dictionary] = []
	var trace_rival := PackedVector2Array()
	var pas := 19.0 if duel else 28.0
	var long := (l.size() - 1) * Activities.CHECK
	var m := 34.0
	var i := 0
	while m < long - 6.0:
		var k := mini(int(m / Activities.CHECK), l.size() - 2)
		var dir := (l[k + 1] - l[k]).normalized()
		var axe := l[k].lerp(l[k + 1], m / Activities.CHECK - k)
		var ecart := (3.0 if duel else 7.0) * (1.0 if i % 2 else -1.0)
		var fin := m + pas >= long - 6.0
		for cote: float in ([-7.0, 7.0] if duel else [0.0]):
			var q := axe + dir.orthogonal() * (cote + (0.0 if fin else ecart))
			var g := {"p": st.ground(q.x, q.y), "dir": dir, "demi": (6.0 if fin else 3.6) if duel else (12.0 if fin else 5.0)}
			if cote > 0.0:
				autres.append(g)
				trace_rival.append(q)
			else:
				portes.append(g)
		m += pas
		i += 1
	var cap := (l[1] - l[0]).normalized()
	var lat := cap.orthogonal() * (-7.0 if duel else 0.0)
	var chute := st.height_at(l[0].x, l[0].y) - st.height_at(l[-1].x, l[-1].y)
	var vite := clampf(9.0 + 14.0 * chute / long, 9.0, 13.0) if duel else clampf(10.0 + 18.0 * chute / long, 10.0, 16.0)
	var e := {"genre": genre, "lieu": d.nom, "niveau": d.niveau, "ligne": l, "portes": portes, "vite": vite, "long": long, "chute": chute,
		"depart": l[0] + cap * 12.0 + lat, "cap": cap, "seuils": [_entre_portes(l, portes, PAR_PORTES[genre]) * PROPRE, 0, 0], "ecart": 3.0 if duel else 4.2}
	if duel:
		trace_rival.insert(0, l[0] + cap * 12.0 - lat)
		e.autres = autres
		e.trace_rival = trace_rival
	_ajouter(e)


## Freeride : la plus belle ligne de pente hors piste sous un départ de piste ; à défaut, un itinéraire.
func _freeride(par: Dictionary) -> void:
	var st := main.world.station
	var mieux := 0.0
	var choix := {}
	for n: String in par:
		for d: Dictionary in (par[n] as Array).slice(0, 14):
			for a in 8:
				var q: Vector2 = d.ligne[0] + Vector2.from_angle(a * TAU / 8.0) * 45.0
				var l := PackedVector2Array([q])
				var cap := Vector2.ZERO
				var hors := 0
				while l.size() < 26:
					var n3 := st.normal_at(q.x, q.y, 12.0)
					var g := Vector2(n3.x, n3.z)
					var pente := g.length() / maxf(n3.y, 0.1)
					if pente < 0.12 or pente > 1.0 and l.size() > 1 or st.is_water(q.x, q.y) or st.forest_at(q.x, q.y) > 0.5:
						break
					cap = (cap + g.normalized() * 1.2).normalized()
					q += cap * Activities.CHECK
					if not st.inside(q.x, q.y, 160.0) or st.height_at(q.x, q.y) > st.height_at(l[-1].x, l[-1].y) - 4.0:
						break
					l.append(q)
					hors += int(st.piste_distance(q.x, q.y) < -8.0)
				var chute := st.height_at(l[0].x, l[0].y) - st.height_at(l[-1].x, l[-1].y)
				var part := float(hors) / l.size()
				var valeur := chute * part * part
				if l.size() >= 7 and part > 0.5 and valeur > mieux:
					mieux = valeur
					choix = {"nom": "Sous " + str(d.nom), "niveau": "itineraire", "ligne": l, "chute": chute}
	if choix.is_empty():
		var reste: Array = par.get("itineraire", []) + par.get("noire", []) + par.get("rouge", []) + par.get("bleue", [])
		if reste.is_empty():
			return
		choix = reste[0]
	var l: PackedVector2Array = choix.ligne
	_ajouter({"genre": "freeride", "lieu": choix.nom, "niveau": choix.niveau, "ligne": l, "portes": [_porte(l, l.size() - 1, 60.0)] as Array[Dictionary],
		"long": (l.size() - 1) * Activities.CHECK, "chute": choix.chute, "depart": l[0], "cap": (l[1] - l[0]).normalized(), "seuils": [0, 0, 0]})


## La piste la plus douce, prise en montant.
func _moto(par: Dictionary) -> void:
	var mieux := 0.26
	var choix := {}
	for n: String in ["verte", "bleue", "rouge"]:
		for d: Dictionary in par.get(n, []):
			var pente := float(d.chute) / float(d.long)
			if float(d.long) > 500.0 and pente < mieux and _raideur(d.ligne) < 0.36 and _lacets(d.ligne) < 9.0:
				mieux = pente
				choix = d
	if choix.is_empty():
		return
	var l: PackedVector2Array = (choix.ligne as PackedVector2Array).duplicate()
	l.reverse()
	l = l.slice(0, 30)
	var portes: Array[Dictionary] = []
	for i in range(3, l.size() - 3, 3):
		portes.append(_porte(l, i, 12.0))
	portes.append(_porte(l, l.size() - 1, 20.0))
	var long := (l.size() - 1) * Activities.CHECK
	_ajouter({"genre": "motoneige", "lieu": choix.nom, "niveau": choix.niveau, "ligne": l, "portes": portes, "long": long,
		"chute": main.world.station.height_at(l[-1].x, l[-1].y) - main.world.station.height_at(l[0].x, l[0].y),
		"depart": l[0] + (l[1] - l[0]).normalized() * 12.0, "cap": (l[1] - l[0]).normalized(), "seuils": [roundf(long / 17.0 + 3.0), 0, 0]})


func _raideur(l: PackedVector2Array) -> float:
	var st := main.world.station
	var r := 0.0
	for i in l.size() - 1:
		r = maxf(r, absf(st.height_at(l[i].x, l[i].y) - st.height_at(l[i + 1].x, l[i + 1].y)) / Activities.CHECK)
	return r


func _porte(l: PackedVector2Array, i: int, demi: float) -> Dictionary:
	var dir := (l[mini(i + 1, l.size() - 1)] - l[i - 1]).normalized()
	return {"p": main.world.station.ground(l[i].x, l[i].y), "dir": dir, "demi": demi}


func _slalom(i: int) -> void:
	var st := main.world.station
	var s: Dictionary = st.doc.slaloms[i]
	var portes: Array[Dictionary] = []
	var ligne := PackedVector2Array([Vector2(s.start[0], s.start[1])])
	var long := 0.0
	for g: Array in s.gates:
		portes.append({"p": st.ground(g[0], g[1]), "dir": Vector2.from_angle(g[2]), "demi": 3.4})
		ligne.append(Vector2(g[0], g[1]))
		long += ligne[-1].distance_to(ligne[-2])
	if portes.is_empty() or st.height_at(ligne[0].x, ligne[0].y) - portes[-1].p.y < long * 0.18:
		return                                # trop plat : on y pousserait sur les bâtons
	var axe := PackedVector2Array([ligne[0]])
	for k in portes.size() - 1:
		axe.append((ligne[k + 1] + ligne[k + 2]) * 0.5)
	axe.append(ligne[-1])
	var or_ := _entre_portes(axe, portes, PAR_PORTES.slalom) * PROPRE
	var dir := Vector2.from_angle(s.start[2])
	var pres := main.world.activities.nearest_run_point(portes[0].p)
	_ajouter({"genre": "slalom", "lieu": s.name, "niveau": "rouge" if pres.is_empty() else pres.run.difficulty, "ligne": ligne,
		"portes": portes, "long": long, "chute": st.height_at(ligne[0].x, ligne[0].y) - portes[-1].p.y,
		"depart": ligne[0] - dir * 4.0, "cap": dir, "seuils": [or_, roundf(or_ * 1.25), roundf(or_ * 1.6)]})


## De quoi étaler la voile et courir : ni arbre à moins de 12 m, ni forêt devant.
func _degage(o: Vector2, dir: Vector2) -> bool:
	var st := main.world.station
	var n := st.normal_at(o.x, o.y, 6.0)
	if Vector2(n.x, n.z).dot(dir) < 0.22:      # sinon la voile ne se déploie pas à l'arrêt
		return false
	for m: float in [0.0, 10.0, 20.0, 30.0, 40.0, 60.0, 80.0]:
		var q := o + dir * m
		if main.world.solids.blocks(st.ground(q.x, q.y), 4.0) or st.height_at(o.x, o.y) - st.height_at(q.x, q.y) < m * 0.23:
			return false                      # rocher, mur, ou replat plus long que la finesse au sol
		for t: Vector3 in main.world.station.trees_near(q.x, q.y):
			if Vector2(t.x, t.y).distance_to(q) < 12.0:
				return false
	return true


## Le départ de piste et la direction qui laissent le plus d'air sous une finesse de 8.
func _vol(par: Dictionary) -> void:
	var st := main.world.station
	var sites: Array[Dictionary] = []
	for n: String in par:
		for d: Dictionary in (par[n] as Array).slice(0, 4):
			var o: Vector2 = d.ligne[0]
			var y := st.height_at(o.x, o.y)
			for a in 16:
				var dir := Vector2.from_angle(a * TAU / 16.0)
				if y - st.height_at(o.x + dir.x * 30.0, o.y + dir.y * 30.0) < 7.0 or not _degage(o, dir):
					continue
				var air := 0.0
				for m in range(120, 1201, 120):
					var q := o + dir * m
					if not st.inside(q.x, q.y, 200.0):
						air = 0.0
						break
					air += clampf(y - m / 8.0 - st.height_at(q.x, q.y), -60.0, 120.0)
				if air > 0.0:
					sites.append({"d": d, "dir": dir, "y": y, "air": air})
	sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.air > b.air)
	for s in sites:
		var avant := _liste.size()
		_voler(s)
		if _liste.size() > avant:
			return


func _voler(choix: Dictionary) -> void:
	var st := main.world.station
	var o: Vector2 = choix.d.ligne[0]
	var portes: Array[Dictionary] = []
	var ligne := PackedVector2Array([o])
	var cote: Vector2 = (choix.dir as Vector2).orthogonal()
	for i in 7:
		var m := 220.0 + i * 150.0
		var q: Vector2 = o + choix.dir * m + cote * sin(i * 1.3) * 45.0
		portes.append({"p": Vector3(q.x, maxf(choix.y - m / 8.0, st.height_at(q.x, q.y) + 32.0), q.y), "dir": choix.dir, "demi": 20.0})
		ligne.append(q)
	_ajouter({"genre": "vol", "lieu": choix.d.nom, "niveau": "noire", "ligne": ligne, "portes": portes, "long": 1120.0,
		"chute": choix.y - st.height_at(ligne[-1].x, ligne[-1].y), "depart": o, "cap": choix.dir, "seuils": [7, 5, 3]})


# ---------------------------------------------------------------- textes

static func chrono(v: float) -> String:
	return ("%d:%04.1f" % [int(v) / 60, fmod(v, 60.0)] if v >= 60.0 else "%.1f s" % v).replace(".", ",")


static func valeur_texte(genre: String, v: float) -> String:
	if genre in CHRONO:
		return chrono(v)
	match genre:
		"freeride": return "%d sur 100" % roundi(v)
		"course": return "1er" if v < 1.5 else "%de" % int(v)
		"sauts": return "%d points" % int(v)
		"flambeaux": return "%d portes" % int(v)
	return "%d balises" % int(v)


static func moins_est_mieux(genre: String) -> bool:
	return genre in CHRONO or genre == "course"


## 0 : rien, 1 bronze, 2 argent, 3 or.
static func medaille(e: Dictionary, v: float) -> int:
	for i in 3:
		if (v <= float(e.seuils[i])) if moins_est_mieux(e.genre) else (v >= float(e.seuils[i])):
			return 3 - i
	return 0


## Le classement, joueur compris : [{place, nom, dossard, v, ecart, moi}]. `v` : temps ou points du joueur.
func classement(e: Dictionary, v: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var temps_ := moins_est_mieux(e.genre)
	for a: Dictionary in e.get("adversaires", []):
		out.append({"id": a.id, "nom": a.nom, "pays": a.pays, "dossard": a.dossard, "v": float(a.get("reel", a.v)), "moi": false})
	var j := Identites.joueur()
	out.append({"id": "", "nom": j.nom, "pays": j.pays, "dossard": j.dossard, "v": v, "moi": true})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if is_equal_approx(a.v, b.v):
			return a.moi
		return a.v < b.v if temps_ else a.v > b.v)
	for i in out.size():
		out[i].place = i + 1
		out[i].ecart = absf(float(out[i].v) - float(out[0].v))
	return out


## Pourquoi l'épreuve n'a pas lieu, vide si tout va bien.
func annulee(e: Dictionary) -> String:
	if e.genre != "freeride":
		return ""
	var d := int(main.world.activities.secours.avalanche.du_jour().degre)
	return "Annulée : risque d'avalanche %d sur 5." % d if d >= RISQUE else ""


func meilleur(e: Dictionary) -> Dictionary:
	return Save.items(main.world.station.id, "epreuves").get(e.id, {})


static func heure_texte(h: float) -> String:
	return "%d h %02d" % [int(h), roundi(fmod(h, 1.0) * 60.0)]


## La prochaine à l'heure du jeu ; après la dernière, la première du lendemain.
func prochaine() -> Dictionary:
	for e in _liste:
		if float(e.heure) > main.world.sky.hour:
			return e
	return _liste[0] if not _liste.is_empty() else {}


# ---------------------------------------------------------------- déroulement

func lancer(e: Dictionary) -> void:
	var non := annulee(e)
	if non != "":
		main.hud.toast(e.titre, non, UiKit.ACCENT)
		return
	arreter()
	main.close_screen()
	main._leave_lift()
	if e.genre == "flambeaux" and not main.world.sky.is_night():
		main.change_sky(HEURES.flambeaux, -1, 0.0)
	elif e.genre != "flambeaux" and main.world.sky.is_night():
		main.change_sky(e.heure, -1, 0.0)
	main.skier.mode = Skier.Mode.GLISSE
	epreuve = e
	Identites.tirer(e)
	_cap = Vector3(e.cap.x, 0.0, e.cap.y)
	main.place(Vector3(e.depart.x, 0.0, e.depart.y), _cap)
	if e.genre == "motoneige":
		main.engins._garer(main.skier.pos, main.skier.yaw)
		main.engins._monter()
	note = {"pente": 0.0, "metres": 0.0, "hors": 0.0, "fluide": 0.0, "air": 0.0, "tours": 0, "chutes": 0, "tombe": false}
	_mort = false
	_avant = main.skier.pos
	temps = 0.0
	porte = 0
	manquees = 0
	points = 0
	_k = 0
	compte = DECOMPTE
	phase = Phase.PRET
	_planter(e)
	if main.world.station.inside(e.arrivee.x, e.arrivee.z, 20.0):
		var pays: Array = [Identites.joueur().pays] + e.get("adversaires", []).map(func(a: Dictionary) -> String: return str(a.pays))
		stade = Stade.monter(main, e.depart, e.cap, e.arrivee, e.titre, e.genre, pays, sortie(e), 12.0 if e.genre == "parallele" else 0.0)
	_eclairer(_avant)
	if e.genre in ["course", "flambeaux", "parallele"]:
		_inviter(e)
	main._flash(0.5)
	presente.emit(e)


## Sens de la glisse au passage de l'arrivée.
static func sortie(e: Dictionary) -> Vector2:
	return e.portes[-1].dir


## Rien ne bouge avant le signal. Rend vrai tant que le joueur doit attendre.
func retient(delta: float) -> bool:
	if phase != Phase.PRET:
		return false
	var avant := ceili(compte)
	compte -= delta
	if ceili(compte) != avant:
		Sfx.play("chime" if compte <= 0.0 else "click")
	for r in rivaux:
		if compte > 0.0:
			(r.pnj as Pnj).placer(r.pose, _cap)
		(r.pnj as Pnj).v = 0.0 if compte > 0.0 else 0.5
	if compte <= 0.0:
		phase = Phase.COURSE
		partie.emit(epreuve)
	return phase == Phase.PRET


func suivre(delta: float) -> void:
	_animer(delta)
	if phase == Phase.LIBRE:
		_prevenir()
	if phase != Phase.COURSE:
		return
	temps += delta
	var p := main.skier.pos
	if main.dead():                       # il repart du dernier endroit sûr, le chrono tourne
		_mort = true
	if main.riding or p.distance_to(_avant) > (400.0 if _mort else 40.0) + main.skier.speed() * delta * 2.0:
		main.hud.toast("Épreuve abandonnée", "Tu peux la relancer depuis le programme.", UiKit.TEAL)
		arreter()
		return
	if not main.dead() and _mort:
		_mort = false
		_avant = p
	_mener_rivaux()
	if epreuve.genre == "freeride":
		_juger(delta, p)
	_eclairer(p)
	_k = _avancee(Vector2(p.x, p.z), _k)
	if epreuve.genre == "sauts":
		if temps >= SAUTS:
			_finir()
	elif epreuve.genre == "freeride" and p.y < epreuve.arrivee.y - 60.0:
		main.hud.toast("Arrivée manquée", "Tu es passé trop bas. Relance l'épreuve pour réessayer.", UiKit.TEAL)
		arreter()
		return
	elif not _portes(_avant, p) and epreuve.genre == "vol" and main.skier.engin == null and porte > 0:
		_finir()                # posé, voile repliée : le vol s'arrête là
	_avant = p


## Porte franchie entre deux images. On peut en sauter : elles comptent comme manquées. Vrai : c'était la dernière.
func _portes(a: Vector3, b: Vector3) -> bool:
	var portes: Array = epreuve.portes
	for i in range(porte, portes.size()):
		var g: Dictionary = portes[i]
		var va := Vector2(a.x - g.p.x, a.z - g.p.z)
		var vb := Vector2(b.x - g.p.x, b.z - g.p.z)
		if va.dot(g.dir) > 0.0 or vb.dot(g.dir) <= 0.0 or vb.length() > 90.0:
			continue
		var ecart := absf(vb.dot((g.dir as Vector2).orthogonal()))
		var bon := (ecart if epreuve.genre != "vol" else Vector2(ecart, b.y - g.p.y).length()) <= float(g.demi)
		manquees += i - porte + int(not bon)
		porte = i + 1
		if epreuve.genre != "slalom":     # Activities sonne déjà ces portes
			Sfx.play("gate" if bon else "miss")
		if porte >= portes.size():
			_finir()
			return true
		return false
	return false


## Ce que regarde le jury en freeride.
func _juger(delta: float, p: Vector3) -> void:
	var s := main.skier
	var d := p.distance_to(_avant)
	var st := main.world.station
	if d < 20.0:
		note.metres += d
		note.pente += d * main.world.activities.secours.avalanche.pente(st.normal_at(p.x, p.z, 6.0))
		note.hors += d * float(st.piste_distance(p.x, p.z) < 0.0)
	note.fluide += delta * float(s.speed() > 6.0 and s.fall_timer <= 0.0)
	if s.fall_timer > 0.0 and not note.tombe:
		note.chutes += 1
	note.tombe = s.fall_timer > 0.0


## Détail de la note sur 100 : [nom, points, sur].
func detail_note() -> Array:
	var metres := maxf(note.metres, 1.0)
	return [
		["Ligne et pente", roundi(40.0 * clampf(note.pente / metres / 26.0, 0.0, 1.0) * (0.5 + 0.5 * note.hors / metres)), 40],
		["Fluidité", roundi(25.0 * clampf(note.fluide / maxf(temps, 1.0) * 1.1, 0.0, 1.0)), 25],
		["Sauts", mini(roundi(note.air * 6.0 + note.tours * 5.0), 20), 20],
		["Contrôle", maxi(15 - 15 * int(note.chutes), -45), 15],
	]


func atterri(air: float, spin: float) -> void:
	if phase == Phase.COURSE and epreuve.genre == "freeride" and air > 0.35:
		note.air += air
		note.tours += roundi(absf(spin) / PI)
	if phase != Phase.COURSE or epreuve.genre != "sauts" or air < 0.35:
		return
	var gain := roundi(air * 10.0) * 10 + roundi(absf(spin) / PI) * 100
	points += gain
	main.hud.toast("+ %d points" % gain, ("%.1f s en l'air" % air).replace(".", ","), UiKit.ACCENT)


func score() -> float:
	match epreuve.genre:
		"sauts": return points
		"freeride":
			return clampf(detail_note().reduce(func(s: int, l: Array) -> int: return s + int(l[1]), 0), 0, 100)
	if AMENDE.has(epreuve.genre):
		return temps + manquees * float(AMENDE[epreuve.genre])
	return porte - manquees


## Place en direct, parmi ceux qui sont en piste.
func rang() -> int:
	var devant := 1
	for r in rivaux:
		devant += int(float(r.temps) > 0.0 or float(r.d) > _fait(_k, main.skier.pos))
	return devant


func _finir() -> void:
	var e := epreuve
	for r in rivaux:                     # encore en piste : au rythme qu'il tenait
		if e.has("adversaires"):
			r.qui.reel = snappedf(r.temps if float(r.temps) > 0.0 else temps + maxf(float(e.long) - float(r.d), 5.0) / float(r.vite), 0.1)
	var v := snappedf(score(), 0.1)
	var tableau: Array[Dictionary] = []
	if e.has("adversaires"):
		tableau = classement(e, v)
	var m := medaille(e, v)
	for l in tableau:
		if l.moi:
			m = maxi(4 - int(l.place), 0) if v > 0.0 else 0
			if e.genre == "course":
				v = l.place
	var vieux := meilleur(e)
	var record := vieux.is_empty() or (v < float(vieux.valeur) if moins_est_mieux(e.genre) else v > float(vieux.valeur))
	Save.items(main.world.station.id, "epreuves")[e.id] = {"valeur": v if record else vieux.valeur,
		"medaille": maxi(m, int(vieux.get("medaille", 0))), "essais": int(vieux.get("essais", 0)) + 1}
	Identites.noter(tableau)
	Save.store()
	Sfx.play("chime" if m > 0 else "click")
	var res := {"epreuve": e, "valeur": v, "medaille": m, "record": record, "avant": vieux.get("valeur", v), "manquees": manquees,
		"tableau": tableau, "detail": detail_note() if e.genre == "freeride" else []}
	if Direct.actif(e):                   # Direct montre l'arrivée, puis appelle arreter()
		phase = Phase.LIBRE
	else:
		arreter()
	finie.emit(res)


func arreter() -> void:
	phase = Phase.LIBRE
	epreuve = {}
	for r in rivaux:
		if is_instance_valid(main.world):
			main.world.foule.congedie(r.id)
	rivaux.clear()
	_lampes.clear()
	if _decor:
		_decor.queue_free()
		_decor = null
	if stade:
		if is_instance_valid(stade):
			stade.demonter()
		stade = null


# ---------------------------------------------------------------- adversaires

func _inviter(e: Dictionary) -> void:
	var foule := main.world.foule
	var l: PackedVector2Array = e.get("trace_rival", e.ligne)
	var pts := PackedVector2Array()       # leur trace est l'épreuve elle-même, pas la piste d'à côté
	for k in l.size() - 1:
		var n := maxi(roundi(l[k].distance_to(l[k + 1]) / Pnj.PAS), 1)
		for m in n:
			pts.append(l[k].lerp(l[k + 1], float(m) / n))
	for m in 10:                          # ils s'arrêtent après la ligne
		pts.append(l[-1] + (l[-1] - l[-2]).normalized() * m * Pnj.PAS)
	var qui: Array = e.get("adversaires", [{"nom": ""}, {"nom": ""}, {"nom": ""}, {"nom": ""}])
	if e.genre == "parallele":
		qui = [e.adversaires[1]]
	for i in qui.size():
		var ecart := (i / 2 + 1) * 2.4 * (1.0 if i % 2 else -1.0) if e.genre != "parallele" else 14.0
		var q: Vector2 = e.depart + (e.cap as Vector2).orthogonal() * ecart
		var pose := main.world.station.ground(q.x, q.y)
		var id := "epreuve_%d" % i
		var corps := foule.invite(id, {"niveau": 0.95 - 0.05 * i, "style": "course"}, pose, _cap)
		if corps == null:
			continue
		var p: Pnj = foule._invites[id]
		var veste := Color(VESTES[i % VESTES.size()])
		if qui[i].has("veste"):
			p.habiller(Color(qui[i].veste), Color(qui[i].pantalon), Color(qui[i].casque), Color(qui[i].ski))
		else:
			p.habiller(veste, Color("28303c"), veste, Color("e8e8e8"))
		p.vetir(p.model)
		var t := Pnj.Trace.new()
		t.pts = pts
		t.demi = 10.0 if e.genre != "parallele" else 2.0
		t.niveau = str(e.niveau)
		t.nom = str(e.lieu)
		p.trace = t
		p.k = 0
		p.voie = -ecart * 0.6 if e.genre != "parallele" else 0.0
		var vite := float(e.long) / float(qui[i].v) if qui[i].has("v") else 9.0 - i * 0.6
		p.croisiere = vite * 1.12         # les virages lui en reprennent
		p.angle = 0.45
		if qui[i].has("v"):
			p.en_course = true
			p.glisse = Tuning.by_hardness(Tuning.GLIDE, 0.55)
		rivaux.append({"id": id, "qui": qui[i], "pnj": p, "pose": pose, "k": 0, "d": 0.0, "temps": 0.0, "vite": vite, "rang": i, "fige": 0.0})
		if e.genre == "flambeaux":
			corps.add_child(_flambeau(Vector3(0.45, 1.5, 0.0)))


func _mener_rivaux() -> void:
	if not epreuve.has("bornes") and epreuve.has("adversaires"):
		epreuve.bornes = _allure(_par_portes(epreuve.ligne[0], epreuve.portes) if epreuve.genre == "parallele" else epreuve.ligne, 0.9, 1.0, PAR_PORTES.get(epreuve.genre, 0.0)).bornes
	var moi := _fait(_k, main.skier.pos)
	for r in rivaux:
		var p: Pnj = r.pnj
		r.k = _avancee(Vector2(p.s.pos.x, p.s.pos.z), r.k)
		r.d = _fait(r.k, p.s.pos)
		if float(r.temps) <= 0.0 and float(r.d) >= float(epreuve.long):
			r.temps = temps
		r.fige = r.fige + get_physics_process_delta_time() if p.v < 0.7 and temps > 3.0 and float(r.temps) <= 0.0 else 0.0
		if r.fige > 4.0 and int(r.k) + 1 < epreuve.ligne.size():      # pris contre un obstacle : il reprend la piste
			var l: PackedVector2Array = epreuve.ligne
			var ou := l[r.k].lerp(l[r.k + 1], clampf((float(r.d) + 6.0) / Activities.CHECK - r.k, 0.0, 1.0))
			p.placer(Vector3(ou.x, main.world.station.height_at(ou.x, ou.y), ou.y), Vector3(l[r.k + 1].x - l[r.k].x, 0, l[r.k + 1].y - l[r.k].y))
			r.fige = 0.0
		if r.qui.has("id"):               # la pente fait sa vitesse ; caractère, posture et courbes la modèrent
			var part := clampf(float(r.d) / float(epreuve.long), 0.0, 1.0)
			var b: PackedFloat32Array = epreuve.bornes
			var retard := clampf((moi - float(r.d)) / 120.0, -1.0, 1.0)      # derrière, il se tasse ; devant, il se relève
			var neige := main.world.snow.sample(p.s.pos.x, p.s.pos.z)           # la même neige que le joueur
			p.glisse = Tuning.by_hardness(Tuning.GLIDE, neige.hardness) + Tuning.WET_GLIDE * float(neige.wet)
			p.air = lerpf(Tuning.AIR_STAND, Tuning.AIR_TUCK, clampf(_posture(r.rang) + 0.3 * retard, 0.0, 1.0))
			p.croisiere = b[clampi(int(part * b.size()) + int(p.v * 0.05), 0, b.size() - 1)] * (0.97 - 0.012 * int(r.rang) + 0.05 * retard) * minf(Identites.rythme(r.qui.id, part), 1.03)


func _avancee(p: Vector2, k: int) -> int:
	var l: PackedVector2Array = epreuve.ligne
	for i in range(k + 1, mini(k + 4, l.size())):
		if p.distance_squared_to(l[i]) < p.distance_squared_to(l[k]):
			k = i
	return k


## Mètres parcourus le long de l'épreuve.
func _fait(k: int, p: Vector3) -> float:
	var l: PackedVector2Array = epreuve.ligne
	var i := clampi(k, 0, l.size() - 2)
	return k * Activities.CHECK + (Vector2(p.x, p.z) - l[k]).dot((l[i + 1] - l[i]).normalized())


# ---------------------------------------------------------------- décor

static func _mat(c: Color, lueur := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.75
	if lueur > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = lueur
	return m


static func _boite(taille: Vector3, ou: Vector3, m: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = taille
	b.material = m
	var n := MeshInstance3D.new()
	n.mesh = b
	n.position = ou
	return n


static func _mot(texte: String, ou: Vector3, haut: float, large: float, c := Palette.INK) -> Label3D:
	var l := Label3D.new()
	l.text = texte
	l.font = UiKit.font(700)
	l.font_size = 64
	l.pixel_size = haut / 64.0
	var w := l.font.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * l.pixel_size
	if w > large:
		l.pixel_size *= large / w
	l.modulate = c
	l.outline_size = 0
	l.position = ou
	return l


static func _flambeau(ou: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = ou
	n.add_child(_boite(Vector3(0.04, 0.7, 0.04), Vector3(0, -0.35, 0), _mat(Color("5b4030"))))
	var f := SphereMesh.new()
	f.radius = 0.09
	f.height = 0.34
	f.radial_segments = 8
	f.rings = 5
	f.material = _mat(Color("ffb04a"), 5.0)
	var m := MeshInstance3D.new()
	m.mesh = f
	m.position.y = 0.14
	n.add_child(m)
	return n


## Portes de l'épreuve : fanions, flambeaux ou anneaux. Celles du slalom sont déjà sur la piste.
func _planter(e: Dictionary) -> void:
	_decor = Node3D.new()
	add_child(_decor)
	if e.genre in ["slalom", "sauts"]:
		return
	var st := main.world.station
	var autres: Array = e.get("autres", [])
	var portes: Array = e.portes + autres
	for i in portes.size():
		var g: Dictionary = portes[i]
		var cote := (g.dir as Vector2).orthogonal()
		var fin: bool = i == e.portes.size() - 1 or i == portes.size() - 1
		if e.genre == "vol":
			var t := TorusMesh.new()
			t.outer_radius = float(g.demi) * 0.8
			t.inner_radius = t.outer_radius - 0.7
			t.rings = 40
			t.ring_segments = 8
			t.material = _mat(Palette.YELLOW if fin else Palette.VERMILION, 0.6)
			var a := MeshInstance3D.new()
			a.mesh = t
			a.position = g.p
			a.basis = Basis(Quaternion(Vector3.UP, Vector3(g.dir.x, 0, g.dir.y)))
			_decor.add_child(a)
			continue
		var demi: float = (5.0 if e.genre == "parallele" else 9.0) if fin else e.get("ecart", 6.0)
		for s: float in [-1.0, 1.0]:
			var q: Vector2 = Vector2(g.p.x, g.p.z) + cote * demi * s
			var pied := Node3D.new()
			pied.position = st.ground(q.x, q.y)
			pied.rotation.y = atan2(-g.dir.x, -g.dir.y)
			_decor.add_child(pied)
			if e.genre == "flambeaux":
				pied.add_child(_flambeau(Vector3(0, 1.25, 0)))
				pied.add_child(_boite(Vector3(0.05, 1.2, 0.05), Vector3(0, 0.4, 0), _mat(Color("5b4030"))))
				continue
			var f := MeshInstance3D.new()
			f.mesh = _fanion(i >= e.portes.size() if not autres.is_empty() else i % 2 == 1 and not fin)
			pied.add_child(f)
		if fin:
			_portique(g, demi)
	if e.genre == "flambeaux":
		for i in 4:
			var o := OmniLight3D.new()
			o.light_color = Color("ffb062")
			o.omni_range = 16.0
			_decor.add_child(o)
			_lampes.append(o)


static var _fanions := {}

## Deux piquets et leur panneau de toile, en un seul maillage partagé.
static func _fanion(bleu: bool) -> ArrayMesh:
	if not _fanions.has(bleu):
		var t := SurfaceTool.new()
		for b: Array in [[Vector3(0.05, 2.6, 0.05), Vector3(-0.5, 1.1, 0)], [Vector3(0.05, 2.6, 0.05), Vector3(0.5, 1.1, 0)], [Vector3(1.0, 0.75, 0.02), Vector3(0, 1.8, 0)]]:
			var m := BoxMesh.new()
			m.size = b[0]
			t.append_from(m, 0, Transform3D(Basis.IDENTITY, b[1]))
		var a := t.commit()
		a.surface_set_material(0, _mat(Color("2f63b8") if bleu else Palette.VERMILION))
		_fanions[bleu] = a
	return _fanions[bleu]


## Petit portique au vrai départ de chaque épreuve ; le slalom a déjà le sien.
func _dresser_departs() -> void:
	if _departs:
		_departs.queue_free()
	_departs = Node3D.new()
	add_child(_departs)
	for e in _liste:
		if e.genre == "slalom":
			continue
		var c := Vector2(e.cap)
		_arche(_departs, {"p": main.world.station.ground(e.depart.x + c.x * 3.0, e.depart.y + c.y * 3.0), "dir": c}, 2.7, e.titre, 3.0, 0.62)
	for n: Node in _departs.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).visibility_range_end = 500.0


## Épreuve dont on est au départ, à l'arrêt ; vide sinon.
func inscription() -> Dictionary:
	if phase != Phase.LIBRE or main.skier.speed() > 2.0 or main.skier.airborne or main.skier.engin:
		return {}
	var pres := 7.0
	var out := {}
	for e in _liste:
		var d := Vector2(main.skier.pos.x, main.skier.pos.z).distance_to(e.depart)
		if d < pres:
			pres = d
			out = e
	return out


# ---------------------------------------------------------------- public

## Quelques concurrents au départ, quelques spectateurs à l'arrivée, quand l'épreuve approche ou se court.
## Ils sont pris sur la foule : Foule retire les invités de son compte.
func _animer(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.3
	var e := epreuve
	if e.is_empty():
		e = prochaine()
		if e.is_empty() or float(e.heure) - main.world.sky.hour > 1.0 or float(e.heure) < main.world.sky.hour:
			_congedier()
			return
	var ici := main.skier.pos
	var a := main.world.station.ground(e.depart.x, e.depart.y)
	var bas: Vector3 = e.arrivee if e.genre != "vol" else a
	var site := a if ici.distance_to(a) <= ici.distance_to(bas) else bas
	if site.distance_to(ici) > 260.0 or site != _site:
		_congedier()
		if site.distance_to(ici) > 200.0:
			return
		_site = site
	if _public.size() >= (3 if rivaux.size() > 4 else 5):
		return
	var i := _public.size()
	var dir: Vector2 = e.cap if site == a else e.portes[-1].dir
	var q := Vector2(site.x, site.z) + dir.orthogonal() * ((7.0 + 1.3 * i) if site == a else 13.0 * (1.0 if i % 2 else -1.0)) + dir * ((i % 2) * 1.6 if site == a else (i / 2) * 2.0 - 1.0)
	var vers := Vector3(site.x - q.x, 0, site.z - q.y).normalized()
	var id := "public_%d" % i
	_public.append(id)
	if main.world.solids.touch(main.world.station.ground(q.x, q.y), 0.6) != null:
		return
	if main.world.foule.invite(id, {"niveau": 0.5}, main.world.station.ground(q.x, q.y), vers) == null:
		return
	var p: Pnj = main.world.foule._invites[id]
	p.habiller(Color(VESTES[(i + 3) % VESTES.size()]), Color("33363c"), Color("e8e8e8"), Color("e8e8e8"))
	p.vetir(p.model)
	p.v = 0.0
	p.arret = Pnj.Arret.POSE
	p.attente = 1e9
	p.arrive = true


func _congedier() -> void:
	for id in _public:
		main.world.foule.congedie(id)
	_public.clear()
	_site = Vector3.INF


## Banderole d'arrivée tendue entre deux mâts.
func _portique(g: Dictionary, demi: float) -> void:
	_arche(_decor, g, demi, "ARRIVÉE", 5.0, 1.2)


func _arche(parent: Node3D, g: Dictionary, demi: float, texte: String, haut: float, bande: float) -> void:
	var st := main.world.station
	var cote := (g.dir as Vector2).orthogonal()
	var a := st.ground(g.p.x - cote.x * demi, g.p.z - cote.y * demi)
	var b := st.ground(g.p.x + cote.x * demi, g.p.z + cote.y * demi)
	var y := maxf(a.y, b.y) + haut
	for m: Vector3 in [a, b]:
		parent.add_child(_boite(Vector3(0.12, y - m.y + 0.6, 0.12), Vector3(m.x, (y + m.y) * 0.5 - 0.3, m.z), _mat(Palette.INK)))
	var n := Node3D.new()
	n.position = Vector3((a.x + b.x) * 0.5, y - bande * 0.5, (a.z + b.z) * 0.5)
	n.rotation.y = atan2(-g.dir.x, -g.dir.y)
	parent.add_child(n)
	n.add_child(_boite(Vector3(demi * 2.0, bande, 0.05), Vector3.ZERO, _mat(Palette.VERMILION)))
	for s: float in [1.0, -1.0]:
		var l := _mot(texte, Vector3(0, 0, 0.04 * s), bande * 0.7, demi * 1.8, Palette.PAPER)
		l.rotation.y = 0.0 if s > 0.0 else PI
		n.add_child(l)


## Quatre lumières suffisent : elles se posent sur les flambeaux les plus proches.
func _eclairer(p: Vector3) -> void:
	for i in _lampes.size():
		var g: Dictionary = epreuve.portes[clampi(porte + i / 2, 0, epreuve.portes.size() - 1)]
		var c: Vector2 = (g.dir as Vector2).orthogonal() * (6.0 if i % 2 else -6.0)
		_lampes[i].position = g.p + Vector3(c.x, 2.2, c.y)
		_lampes[i].light_energy = 2.4 + 0.25 * sin(temps * 11.0 + i * 2.0) + 0.15 * sin(temps * 23.0 + i)
	if not _lampes.is_empty() and not rivaux.is_empty():
		var pres: Dictionary = rivaux[0]
		for r in rivaux:
			if (r.pnj as Pnj).s.pos.distance_to(p) < (pres.pnj as Pnj).s.pos.distance_to(p):
				pres = r
		_lampes[3].position = (pres.pnj as Pnj).s.pos + Vector3(0, 2.0, 0)


## Tableau d'affichage au départ de la station, à droite du skieur, tourné vers lui.
func _dresser_tableau() -> void:
	if _tableau:
		_tableau.queue_free()
	var st := main.world.station
	var o := main.world.spawn()
	var f := main.world.spawn_heading().normalized()
	var ou := main.cam.clear_spot(o + f * 9.0 + f.cross(Vector3.UP) * 4.5, f)
	panneau = st.ground(ou.x, ou.z)
	_tableau = Node3D.new()
	add_child(_tableau)
	_tableau.position = panneau
	_tableau.rotation.y = atan2(o.x - ou.x, o.z - ou.z)
	var bois := _mat(Color("7a5a3f"))
	var haut := 0.16 * _liste.size() + 0.1
	for x: float in [-1.25, 1.25]:
		_tableau.add_child(_boite(Vector3(0.12, 3.2, 0.12), Vector3(x, 1.1, 0), bois))
	_tableau.add_child(_boite(Vector3(2.7, haut, 0.08), Vector3(0, 2.26 - haut * 0.5, 0.02), _mat(Palette.PAPER)))
	_tableau.add_child(_boite(Vector3(2.9, 0.1, 0.5), Vector3(0, 2.72, 0.05), bois))
	_tableau.add_child(_boite(Vector3(2.7, 0.36, 0.02), Vector3(0, 2.44, 0.07), _mat(Palette.VERMILION)))
	_tableau.add_child(_mot("Épreuves du jour", Vector3(0, 2.44, 0.09), 0.24, 2.4, Palette.PAPER))
	var y := 2.14
	for e in _liste:
		var l := _mot("%s   %s, %s" % [heure_texte(e.heure), e.titre, e.lieu], Vector3(-1.25, y, 0.07), 0.12, 2.5)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_tableau.add_child(l)
		y -= 0.16


func pres_du_tableau() -> bool:
	return phase == Phase.LIBRE and not _liste.is_empty() and main.skier.pos.distance_to(panneau) < 4.5 and main.skier.speed() < 3.0


## Un mot un quart d'heure de jeu avant chaque épreuve.
func _prevenir() -> void:
	if main.world.activities.secours.occupe():         # enseveli ou en recherche : rien à annoncer
		return
	var h := main.world.sky.hour
	for e in _liste:
		if float(e.heure) > h and float(e.heure) - h < 0.25 and _annonce != e.id:
			_annonce = e.id
			main.hud.toast("Départ à " + heure_texte(e.heure), "%s, %s. Voir le carnet." % [e.titre, e.lieu], UiKit.TEAL)
			return
