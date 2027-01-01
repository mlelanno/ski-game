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
	"descente": ["Descente chronométrée", "Une porte manquée coûte 5 s."],
	"slalom": ["Slalom", "Passe entre les piquets. Une porte manquée coûte 3 s."],
	"geant": ["Slalom géant", "De grands virages. Une porte manquée coûte 3 s."],
	"parallele": ["Slalom parallèle", "Un duel, deux tracés. Une porte manquée coûte 3 s."],
	"course": ["Course en ligne", "Sept adversaires. Une porte manquée coûte 5 s."],
	"freeride": ["Freeride à points", "Pente, fluidité, figures et contrôle : note sur 100."],
	"motoneige": ["Montée à motoneige", "De porte en porte. Une porte manquée coûte 5 s."],
	"sauts": ["Concours de sauts", "Tes meilleures figures sur les modules du parc."],
	"flambeaux": ["Descente aux flambeaux", "Suis les flambeaux avec le groupe."],
	"vol": ["Vol balisé", "Sors la voile face à la pente, passe dans les anneaux."],
}
const PROPRE := 1.03                   ## l'or, rapporté à la descente calculée d'un bon skieur
const ENTRE_DEPARTS := 16.0       ## m entre deux banderoles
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
const PAR_JOUR := 5
## Une épreuve par ligne et par jour ; la ligne tourne d'un jour à l'autre.
const FAMILLES := [["descente", "geant", "slalom"], ["freeride", "sauts", "vol"], ["course", "parallele"],
	["geant", "slalom", "descente"], ["flambeaux", "motoneige"]]
const COULOIR := 5.0                  ## m entre l'axe et chaque tracé du parallèle
const PLACES := [1.0, -1.0, 2.0, -2.0, 3.0, -3.0, 4.0]      ## couloirs des rivaux autour du joueur
const POINT_FIGURE := 0.03            ## points de freeride par point de figure
const DIFFICULTES := ["Facile", "Normal", "Difficile"]
const CLES := ["#facile", "", "#difficile"]       ## rangement des records ; les anciens comptent en Normal
const TEMPS_VISES := [1.10, 1.0, 0.955]
const NOTES_VISEES := [0.86, 1.0, 1.07]
const RYTHMES := [0.90, 1.0, 1.04]                ## vitesse des rivaux en piste
const CHUTES := [0.09, 0.05, 0.03]
const SANS_FANTOME := ["motoneige", "vol", "sauts"]
const ABRI := 0.35                    ## part de l'air épargnée derrière un autre coureur
const STADE := 50.0                   ## m avant que les couloirs de la grille se mêlent
const QUESTION := 3.0                 ## s pour confirmer
const DECOMPTE := 3.0
const PRETS := 0.9                   ## s entre « Prêts » et « Attention » sur la grille

var main: Main
var phase := Phase.LIBRE
var epreuve := {}
var temps := 0.0
var compte := 0.0              ## avant le départ
var _attention := 0.0          ## à plusieurs, « Prêts » puis « Attention » quand il reste ce temps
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
var concours: Node3D
var fantome: Fantome
var depuis := 0.0              ## s depuis le signal ; le chrono, lui, part au portillon
var qualite := -1              ## du départ (Depart.PARFAIT…), une fois jugé
var mot := ""                  ## et ce qu'on en dit
var _franchi := true           ## portillon passé : le chrono tourne
var _bute := 0.0               ## s restantes à buter contre la barrière
var _pousse := -1.0            ## s depuis la poussée du joueur
var _appui := INF              ## moment de son appui par rapport au signal
var _tenait := false
var _retenu := []              ## touches mises de côté pendant la poussée des bras
var question := 0.0            ## recommencer ou quitter ? temps restant pour répondre
var sites: Sites
var circuit: Circuit
static var impose := -1        ## niveau tenu par la saison en cours ; -1 : celui des réglages
var _court := 0.0              ## longueur voulue pendant le tracé d'une épreuve du circuit
var _clameur := 0.75           ## le public monte d'un cran à cette part du parcours
var _par := {}                 ## pistes de la station par difficulté, les meilleures d'abord
var _faces: Array = []
var _envols: Array = []
var _prets := {}               ## épreuves déjà tracées : id -> épreuve, vide si le terrain n'en veut pas
var _jour := -1
var _heure := 0.0
var _niveau := 1
var _departs: Node3D
var _dossards: Dossard
var _figurants: Array[String] = []
var _site := Vector3.INF
var _tick := 0.0
var _temps := 0.0              ## horloge des gestes
var _fete := 0.0
var _reste := 0.0              ## le stade s'attarde après l'arrivée
var _bas := Vector3.ZERO


func _init(m: Main) -> void:
	main = m
	fantome = Fantome.new(m)
	add_child(fantome)
	circuit = Circuit.new(self)
	add_child(circuit)


## Nouvelle station : programme et tableau d'affichage.
func monde() -> void:
	arreter()
	calculer()
	dresser()


## Les calculs, sans rien toucher de la scène : ils peuvent tourner dans un fil à part pendant le chargement.
func calculer() -> void:
	sites = Sites.new(main.world)
	_par.clear()
	_faces.clear()
	_envols.clear()
	_prets.clear()
	_heure = main.world.sky.hour
	_relever()
	_candidats("freeride")                 # la recherche des faces est longue : pas en pleine partie
	_choisir(jour())


func dresser() -> void:
	if main.skier.has_signal("figure") and not main.skier.is_connected("figure", _sur_figure):
		main.skier.connect("figure", _sur_figure)
	_dresser_tableau()
	_dresser_departs()


func liste() -> Array[Dictionary]:
	if _niveau != niveau() and phase == Phase.LIBRE:
		_niveau = niveau()
		for e: Dictionary in _prets.values():
			if not e.has("circuit"):
				_doser(e)
	return _liste


## 0 facile, 1 normal, 2 difficile.
static func niveau() -> int:
	if impose >= 0:
		return impose
	return clampi(int(Save.settings.get("difficulte_courses", 1)), 0, 2)


## Les épreuves tournent chaque jour de jeu, et d'une vraie journée à l'autre.
static func jour() -> int:
	return int(Save.progress.get("jour_epreuves", 0)) + (int(Time.get_unix_time_from_system() / 86400.0) if Save.persistent else 0)


static func cle(e: Dictionary) -> String:
	return str(e.id) + str(CLES[niveau()])


# ---------------------------------------------------------------- programme

## Les pistes de la station qui font de bonnes épreuves.
func _relever() -> void:
	var st := main.world.station
	var parc: Object = main.world.get("parc")
	var par := _par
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
		if parc:
			ligne = _hors_parc(ligne, parc)
		if ligne.size() < 7:
			continue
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


## Le plus long morceau de piste sans module de snowpark.
func _hors_parc(ligne: PackedVector2Array, parc: Object) -> PackedVector2Array:
	var bon := PackedVector2Array()
	var a := 0
	for i in ligne.size():
		if i == ligne.size() - 1 or parc.sur_ligne(ligne.slice(i, i + 2)):
			if i - a + 1 > bon.size():
				bon = ligne.slice(a, i + 1)
			a = i + 1
	return bon


## Le programme du jour `j` : cinq épreuves au plus, toutes différentes, départs bien séparés.
func composer(j: int) -> void:
	_choisir(j)
	_dresser_tableau()
	_dresser_departs()


func _choisir(j: int) -> void:
	_jour = j
	_niveau = niveau()
	_liste.clear()
	for f: Array in FAMILLES:
		for k in f.size():
			var g: String = f[(j + k) % f.size()]
			if not _liste.any(func(e: Dictionary) -> bool: return e.genre == g) and _essayer(g, j):
				break
	for tour in 2:                         # station pauvre : d'autres genres, puis une deuxième du même
		for g: String in GENRES:
			if _liste.size() < PAR_JOUR - tour and (tour == 1 or not _liste.any(func(e: Dictionary) -> bool: return e.genre == g)):
				_essayer(g, j)
	_liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.heure < b.heure)


func _essayer(g: String, j: int) -> bool:
	var l := _candidats(g)
	if l.is_empty():
		return false
	var debut := (j / 2) % mini(l.size(), 4)
	for i in mini(l.size(), 9):
		var e := _tracer(g, l[(debut + i) % l.size()])
		if e.is_empty() or _liste.any(func(x: Dictionary) -> bool: return x.id == e.id or x.lieu == e.lieu or x.depart.distance_to(e.depart) < ENTRE_DEPARTS):
			continue
		e.heure = float(HEURES[g]) + 0.5 * _liste.filter(func(x: Dictionary) -> bool: return x.genre == g).size()
		_liste.append(e)
		return true
	return false


## Où courir ce genre, du meilleur endroit au moins bon.
func _candidats(g: String) -> Array:
	match g:
		"slalom": return range((main.world.station.doc.slaloms as Array).size())
		"sauts": return ["parc"] if ResourceLoader.exists("res://activities/concours.gd") else []
		"vol":
			if _envols.is_empty():
				_envols = _sites_vol()
			return _envols
		"freeride":
			if _faces.is_empty():
				_faces = sites.faces(_choix(["itineraire", "noire", "rouge", "bleue", "verte"], false))
				if _faces.is_empty():
					_faces = _choix(["itineraire", "noire"], true)
			return _faces
		"motoneige": return _choix(["verte", "bleue", "rouge"], false).filter(func(d: Dictionary) -> bool:
				return float(d.long) > 500.0 and float(d.chute) < float(d.long) * 0.26 and _raideur(d.ligne) < 0.36 and _lacets(d.ligne) < 9.0)
		"descente": return _choix(["rouge", "noire", "bleue"], true)
		"geant": return _choix(["rouge", "bleue", "noire"], true)
		"flambeaux":
			var douces := _choix(["verte", "bleue"], false).filter(func(d: Dictionary) -> bool: return d.note > 60.0)
			return douces if douces else _choix(["bleue", "rouge", "verte"], false)
	return _choix(["bleue", "verte", "rouge"], true)


func _choix(niveaux: Array, bonnes: bool) -> Array:
	var l: Array = []
	for n: String in niveaux:
		l.append_array(_par.get(n, []))
	if bonnes and l.any(func(d: Dictionary) -> bool: return d.bonne):
		l = l.filter(func(d: Dictionary) -> bool: return d.bonne)
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.note > b.note)
	return l


## Une épreuve du Grand Circuit : `piste` d'abord, sinon la meilleure ; parcours plus court qu'en libre.
func pour_circuit(g: String, piste: String, format: String) -> Dictionary:
	_court = {"slalom": 600.0, "geant": 700.0, "course": 1300.0, "descente": 1500.0}.get(g, 0.0)
	var l := _candidats(g)
	if piste != "" and g != "slalom":
		l = l.filter(func(d: Dictionary) -> bool: return d.nom == piste) + l
	var e := {}
	for ou: Variant in l.slice(0, 12):
		e = _tracer(g, ou)
		if e:
			break
	_court = 0.0
	if e.is_empty():
		return {}
	e = e.duplicate()
	e.seuils = (e.seuils as Array).duplicate()
	e.heure = HEURES[g]
	e.circuit = true
	e.brut = e.adversaires[0].brut
	if g == "course":
		e.chrono = _allure(e.ligne, 0.9, 1.0).temps * PROPRE
	if format != "":
		e.format = format
		e.id += "/" + format
	return e


## L'épreuve complète, ou rien si le terrain ne s'y prête pas.
func _tracer(g: String, ou: Variant) -> Dictionary:
	var id := "%s/%s" % [g, ou.nom] if ou is Dictionary else "%s/%s" % [g, ou]
	if _court > 0.0:
		id += "#circuit"
	if _prets.has(id):
		return _prets[id]
	var e := {}
	match g:
		"slalom": e = _slalom(ou)
		"geant", "parallele": e = _portes_larges(g, ou)
		"freeride": e = _freeride(ou)
		"motoneige": e = _moto(ou)
		"vol": e = _voler(ou)
		"sauts": e = load("res://activities/concours.gd").epreuve(main)
		_: e = _piste(g, ou)
	if e:
		e.titre = e.get("titre", GENRES[g][0])
		e.id = "%s/%s" % [g, e.lieu]
		if g == "slalom":                # deux stades du même nom gardent chacun leur record
			for i in int(ou):
				if main.world.station.doc.slaloms[i].name == e.lieu:
					e.id += "+"
		if _court > 0.0:
			e.id += "#circuit"
		e.arrivee = e.get("arrivee", (e.portes[-1] as Dictionary).p)
		var metres := PackedFloat32Array([0.0])
		for i in (e.ligne as PackedVector2Array).size() - 1:
			metres.append(metres[-1] + e.ligne[i].distance_to(e.ligne[i + 1]))
		e.metres = metres
		_adversaires(e)
		if not _nette(e):
			e = {}
	_prets[id] = e
	return e


## Dernière vérification une fois tout posé : départ et arrivée dégagés, de la pente devant, pas de dévers en bas.
func _nette(e: Dictionary) -> bool:
	if e.genre in ["sauts", "slalom", "vol"]:
		return true
	var w := main.world
	var st := w.station
	var o: Vector2 = e.depart
	var c: Vector2 = e.cap
	if not (Stade.degage(w, o, 1.6, 5.0) and Stade.degage(w, o + c * 10.0, 1.6, 4.0) and Stade.degage(w, o + c * 20.0, 1.6, 4.0)):
		return false
	var q := o + c * 25.0
	if e.genre != "motoneige" and st.height_at(o.x, o.y) - st.height_at(q.x, q.y) < 2.0:
		return false
	var b := Vector2(e.arrivee.x, e.arrivee.z)
	var f := sortie(e)
	var r := f.orthogonal() * 8.0
	return Stade.degage(w, b, 2.0, 5.0) and Stade.degage(w, b + f * 15.0, 1.6, 3.0) \
			and absf(st.height_at(b.x + r.x, b.y + r.y) - st.height_at(b.x - r.x, b.y - r.y)) < 16.0 * 0.29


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
			"course": v = _allure(e.ligne, _posture(i), 0.97 - 0.012 * i).temps
			"sauts": v = roundf(88.0 - 7.0 * i + h.randf_range(-1.5, 1.5))
			"freeride": v = roundf(84.0 - 9.0 * i + h.randf_range(-1.5, 1.5) * minf(i, 1.0))
			"vol": v = maxf(7.0 - i, 0.0)
			_: v = float(e.seuils[0]) * (1.0 + [0.0, 0.02, 0.045, 0.06, 0.075, 0.09, 0.105, 0.125, 0.148][i] + h.randf_range(-0.004, 0.004) * minf(i, 1.0))
		liste.append({"dossard": 10 + i * 4 + h.randi() % 4, "brut": v})
	Identites.engager(liste, e, main.world.station)
	e.adversaires = liste
	_doser(e)


## Résultats des adversaires et médailles au niveau choisi.
func _doser(e: Dictionary) -> void:
	var n := niveau()
	for a: Dictionary in e.get("adversaires", []):
		match e.genre:
			"course": a.v = snappedf(a.brut / RYTHMES[n], 0.01)
			"sauts", "freeride": a.v = minf(roundf(a.brut * NOTES_VISEES[n]), 98.0)
			"vol": a.v = maxf(a.brut - 2.0 * float(n == 0), 0.0)
			_: a.v = snappedf(a.brut * TEMPS_VISES[n], 0.01)
	if e.has("adversaires") and e.genre != "course":
		e.seuils = [e.adversaires[0].v, e.adversaires[1].v, e.adversaires[2].v]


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
	var vitesses := PackedFloat32Array()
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
		if t < Depart.DUREE:                  # la poussée du portillon
			w = maxf(w, Depart.vitesse(t + 10.0 / (v + maxf(w, 3.0))))
		t += 10.0 / (v + w)
		v = w
		vitesses.append(v)
	return {"temps": t, "bornes": bornes, "vitesses": vitesses}


## Part du temps écoulée tous les 5 m de l'épreuve, de 0 à 1 : la pente fait la vitesse.
func profil(e: Dictionary) -> PackedFloat32Array:
	var l := _par_portes(e.ligne[0], e.portes) if PAR_PORTES.has(e.genre) else e.ligne as PackedVector2Array
	var out := PackedFloat32Array([0.0])
	for v in _allure(l, 0.8, 1.0, PAR_PORTES.get(e.genre, 0.0)).vitesses as PackedFloat32Array:
		out.append(out[-1] + 1.0 / maxf(v, 1.0))
	for i in out.size():
		out[i] /= out[-1] if i < out.size() - 1 else 1.0
	out[-1] = 1.0
	return out


func _piste(genre: String, d: Dictionary) -> Dictionary:
	var l := sites.tailler(d.ligne, 0.55, _court if _court > 0.0 else INF)
	if l.size() < 6:
		return {}
	var portes: Array[Dictionary] = []
	var pas := 2 if genre == "flambeaux" else 4
	for i in range(pas, l.size() - pas, pas):
		portes.append(_porte(l, i, 14.0))
	portes.append(_porte(l, l.size() - 1, 22.0))
	var or_: float = _allure(l, 0.9, 1.0).temps * PROPRE
	var e := _fiche(genre, d, l, portes)
	match genre:
		"descente": e.seuils = [or_, 0, 0]
		"course": e.seuils = [1, 2, 3]
		"flambeaux": e.seuils = [portes.size(), ceili(portes.size() * 0.85), ceili(portes.size() * 0.6)]
	return e


func _fiche(genre: String, d: Dictionary, l: PackedVector2Array, portes: Array) -> Dictionary:
	var st := main.world.station
	return {"genre": genre, "lieu": d.nom, "niveau": d.niveau, "ligne": l, "portes": portes, "long": Sites.longueur(l),
		"chute": absf(st.height_at(l[0].x, l[0].y) - st.height_at(l[-1].x, l[-1].y)),
		"depart": l[0], "cap": (l[1] - l[0]).normalized(), "seuils": [0, 0, 0]}


## Géant et parallèle : portes en quinconce autour de l'axe d'une vraie piste.
func _portes_larges(genre: String, d: Dictionary) -> Dictionary:
	var duel := genre == "parallele"
	var l := sites.tailler(d.ligne, 0.55, 400.0 if duel else (_court if _court > 0.0 else 1150.0))
	if l.size() < 5:
		return {}
	var st := main.world.station
	var portes: Array[Dictionary] = []
	var autres: Array[Dictionary] = []
	var trace_rival := PackedVector2Array()
	var long := Sites.longueur(l)
	var n := roundi((long - 34.0) / (19.0 if duel else 28.0))
	for i in n + 1:
		var m := lerpf(34.0, long, float(i) / n)
		var axe := Sites.point(l, m)
		var dir := (Sites.point(l, minf(m + 8.0, long)) - Sites.point(l, m - 8.0)).normalized()
		var fin := i == n
		var ecart := (3.0 if duel else 7.0) * (1.0 if i % 2 else -1.0)
		for cote: float in ([-COULOIR, COULOIR] if duel else [0.0]):
			var q := axe + dir.orthogonal() * (cote + (0.0 if fin else ecart))
			var g := {"p": st.ground(q.x, q.y), "dir": dir, "demi": (COULOIR if fin else 3.6) if duel else (12.0 if fin else 5.0)}
			if cote > 0.0:
				autres.append(g)
				trace_rival.append(q)
			else:
				portes.append(g)
	var e := _fiche(genre, d, l, portes)
	e.seuils = [_entre_portes(l, portes, PAR_PORTES[genre]) * PROPRE, 0, 0]
	e.ecart = 3.0 if duel else 4.2
	e.arrivee = st.ground(l[-1].x, l[-1].y)
	if duel:
		var lat: Vector2 = (e.cap as Vector2).orthogonal() * COULOIR
		e.milieu = l[0]
		e.depart = l[0] - lat
		trace_rival.insert(0, l[0] + lat)
		e.autres = autres
		e.trace_rival = trace_rival
	return e


## Freeride : une vraie face, sans porte jusqu'à l'arrivée.
func _freeride(d: Dictionary) -> Dictionary:
	var l: PackedVector2Array = d.ligne if d.has("relief") else sites.tailler(d.ligne)
	return _fiche("freeride", d, l, [_porte(l, l.size() - 1, 60.0)]) if l.size() >= 6 else {}


## Une piste douce, prise en montant.
func _moto(d: Dictionary) -> Dictionary:
	var l: PackedVector2Array = (d.ligne as PackedVector2Array).duplicate()
	l.reverse()
	l = sites.tailler_montee(l, 1500.0)
	if l.size() < 8:
		return {}
	var portes: Array[Dictionary] = []
	for i in range(3, l.size() - 3, 3):
		portes.append(_porte(l, i, 12.0))
	portes.append(_porte(l, l.size() - 1, 20.0))
	var e := _fiche("motoneige", d, l, portes)
	e.seuils = [roundf(e.long / 18.5 + 3.0), 0, 0]
	return e


func _raideur(l: PackedVector2Array) -> float:
	var st := main.world.station
	var r := 0.0
	for i in l.size() - 1:
		r = maxf(r, absf(st.height_at(l[i].x, l[i].y) - st.height_at(l[i + 1].x, l[i + 1].y)) / Activities.CHECK)
	return r


func _porte(l: PackedVector2Array, i: int, demi: float) -> Dictionary:
	var dir := (l[mini(i + 1, l.size() - 1)] - l[i - 1]).normalized()
	return {"p": main.world.station.ground(l[i].x, l[i].y), "dir": dir, "demi": demi}


func _slalom(i: int) -> Dictionary:
	var st := main.world.station
	var s: Dictionary = st.doc.slaloms[i]
	var portes: Array[Dictionary] = []
	var ligne := PackedVector2Array([Vector2(s.start[0], s.start[1])])
	var long := 0.0
	for g: Array in s.gates:
		portes.append({"p": st.ground(g[0], g[1]), "dir": Vector2.from_angle(g[2]), "demi": 3.4})
		ligne.append(Vector2(g[0], g[1]))
		long += ligne[-1].distance_to(ligne[-2])
		if _court > 0.0 and long > _court:
			break
	var parc: Object = main.world.get("parc")
	if parc and parc.sur_ligne(ligne):
		return {}
	if portes.is_empty() or st.height_at(ligne[0].x, ligne[0].y) - portes[-1].p.y < long * 0.18:
		return {}                             # trop plat : on y pousserait sur les bâtons
	var axe := PackedVector2Array([ligne[0]])
	for k in portes.size() - 1:
		axe.append((ligne[k + 1] + ligne[k + 2]) * 0.5)
	axe.append(ligne[-1])
	var or_ := _entre_portes(axe, portes, PAR_PORTES.slalom) * PROPRE
	var dir := Vector2.from_angle(s.start[2])
	if not Stade.degage(main.world, ligne[0] - dir * 4.0, 1.6, 4.0):
		return {}
	var pres := main.world.activities.nearest_run_point(portes[0].p)
	return {"genre": "slalom", "lieu": s.name, "niveau": "rouge" if pres.is_empty() else pres.run.difficulty, "ligne": ligne,
		"portes": portes, "long": long, "chute": st.height_at(ligne[0].x, ligne[0].y) - portes[-1].p.y,
		"depart": ligne[0] - dir * 4.0, "cap": dir, "seuils": [or_, 0, 0]}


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
func _sites_vol() -> Array:
	var st := main.world.station
	var out: Array[Dictionary] = []
	for n: String in _par:
		for d: Dictionary in (_par[n] as Array).slice(0, 5):
			var o: Vector2 = d.ligne[0]
			var y := st.height_at(o.x, o.y)
			for a in 16:
				var dir := Vector2.from_angle(a * TAU / 16.0)
				if y - st.height_at(o.x + dir.x * 30.0, o.y + dir.y * 30.0) < 7.0 or not _degage(o, dir):
					continue
				var air := 0.0
				for m in range(120, 1201, 120):
					var q := o + dir * m
					if not st.inside(q.x, q.y, 200.0) or y - m / 7.0 - st.height_at(q.x, q.y) < minf(m * 0.12, 32.0) - 8.0:
						air = 0.0
						break
					air += clampf(y - m / 8.0 - st.height_at(q.x, q.y), -60.0, 120.0)
				var bas := o + dir * 1120.0
				if st.normal_at(bas.x, bas.y, 12.0).y < 0.96:       # on ne se pose pas dans une pente
					air *= 0.2
				if air > 0.0:
					out.append({"d": d, "nom": d.nom, "dir": dir, "y": y, "air": air})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.air > b.air)
	var noms := {}
	return out.filter(func(s: Dictionary) -> bool:
		var neuf := not noms.has(s.nom)
		noms[s.nom] = true
		return neuf)


func _voler(choix: Dictionary) -> Dictionary:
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
	return {"genre": "vol", "lieu": choix.d.nom, "niveau": "noire", "ligne": ligne, "portes": portes, "long": 1120.0,
		"chute": choix.y - st.height_at(ligne[-1].x, ligne[-1].y), "depart": o, "cap": choix.dir, "seuils": [7, 5, 3]}


# ---------------------------------------------------------------- textes

static func chrono(v: float) -> String:
	return "%d:%s" % [int(v) / 60, Langue.decimal(fmod(v, 60.0), 2).lpad(5, "0")] if v >= 60.0 else Langue.t("%s s", [Langue.decimal(v, 2)])


static func valeur_texte(genre: String, v: float, sur := 100) -> String:
	if genre in CHRONO:
		return chrono(v)
	match genre:
		"freeride", "sauts": return Langue.t("%d sur %d", [roundi(v), sur])
		"course": return Direct.rang(int(v + 0.5))
		"flambeaux": return Langue.n("%d porte", "%d portes", int(v))
	return Langue.n("%d balise", "%d balises", int(v))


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
	return Langue.t("Annulée : risque d'avalanche %d sur 5.", [d]) if d >= RISQUE else ""


func meilleur(e: Dictionary) -> Dictionary:
	return Save.items(main.world.station.id, "epreuves").get(cle(e), {})


static func heure_texte(h: float) -> String:
	return Langue.t("%d h %02d", [int(h), roundi(fmod(h, 1.0) * 60.0)])


## La prochaine à l'heure du jeu ; après la dernière, la première du lendemain.
func prochaine() -> Dictionary:
	for e in _liste:
		if float(e.heure) > main.world.sky.hour:
			return e
	return _liste[0] if not _liste.is_empty() else {}


# ---------------------------------------------------------------- déroulement

func lancer(e: Dictionary) -> void:
	if e.has("circuit") and circuit.en_piste:      # recommencer, c'est la seconde chance de l'étape
		if not circuit.recommencer():
			main.hud.toast("Pas de nouvel essai", "Cette étape n'en permet plus.", UiKit.TEAL)
		return
	var non := "" if e.has("circuit") else annulee(e)
	if non != "":
		main.hud.toast(e.titre, non, UiKit.ACCENT)
		return
	var encore: bool = stade != null and is_same(epreuve, e)      # recommencer : le stade est déjà là
	arreter(encore)
	impose = int(circuit.s.difficulte) if e.has("circuit") else -1
	_ranger()
	main.close_screen()
	main._leave_lift()
	if e.genre == "flambeaux" and not main.world.sky.is_night():
		main.change_sky(HEURES.flambeaux, -1, 0.0)
	elif e.genre != "flambeaux" and main.world.sky.is_night():
		main.change_sky(e.heure, -1, 0.0)
	_heure = main.world.sky.hour
	main.skier.mode = Skier.Mode.GLISSE
	epreuve = e
	if not e.has("circuit"):              # le circuit a déjà donné les siens
		Identites.tirer(e)
	_cap = Vector3(e.cap.x, 0.0, e.cap.y)
	if e.genre == "sauts":
		phase = Phase.COURSE
		concours = load("res://activities/concours.gd").new(main, e)
		add_child(concours)
		concours.connect("fini", _concours_fini)
		concours.call("commencer")
		main._flash(0.5)
		return
	main.place(Vector3(e.depart.x, 0.0, e.depart.y), _cap)
	if Vector2(main.skier.pos.x, main.skier.pos.z).distance_to(e.depart) > 0.2:      # la place est déjà vérifiée : pas d'écart
		main.skier.place(e.depart.x, e.depart.y, _cap)
		main.model.pose_from(main.skier, Skier.Controls.new(), 1.0)
		main.cam.snap(main.skier.pos, main.skier.yaw)
	if e.genre == "motoneige":
		main.engins._garer(main.skier.pos, main.skier.yaw)
		main.engins._monter()
	note = {"pente": 0.0, "metres": 0.0, "hors": 0.0, "fluide": 0.0, "air": 0.0, "tours": 0, "chutes": 0, "tombe": false,
		"figures": 0, "noms": []}
	_mort = false
	temps = 0.0
	porte = 0
	manquees = 0
	_clameur = 0.75
	points = 0
	_k = 0
	_fete = 0.0
	_bas = e.arrivee
	compte = DECOMPTE if not e.genre in Depart.GRILLE else PRETS + randf_range(1.0, 2.5)      # la barrière surprend
	_attention = compte - PRETS
	phase = Phase.PRET
	_planter(e)
	if encore:
		stade.fermer()
	else:
		var pays: Array = [Identites.joueur().pays] + e.get("adversaires", []).map(func(a: Dictionary) -> String: return str(a.pays))
		_departs.visible = false
		var axe: Vector2 = e.get("milieu", e.depart)
		if e.genre == "course":                 # huit couloirs, le joueur dans un de ceux du milieu
			axe += (e.cap as Vector2).orthogonal() * Stade.COULOIR * 0.5
		stade = Stade.monter(main, axe, e.cap, e.arrivee, e.titre, e.genre, pays, sortie(e), {"parallele": COULOIR + 4.0, "course": 6.0}.get(e.genre, 0.0), _traces(e))
	_poster(e)
	stade.ecran(e.titre, str(int(DECOMPTE)) if not e.genre in Depart.GRILLE else "Prêts", [e.lieu])
	if e.genre in Depart.GRILLE:
		Sfx.play("bip")
	_dossards = Dossard.new(self)
	var j := Identites.joueur()
	_dossards.mettre(main.model, int(j.dossard), str(j.pays), str(e.get("couleur", "")))
	_eclairer(_avant)
	if not e.genre in SANS_FANTOME:
		main.world.foule.fermer(e.ligne)
	if e.genre in ["course", "flambeaux", "parallele"]:
		_inviter(e)
	for i in 3:
		_animer(1.0)
	if not e.genre in SANS_FANTOME:
		fantome.preparer("%s/%s" % [main.world.station.id, cle(e)], e.depart, _meneur(e))
	main._flash(0.5)
	presente.emit(e)


## Où l'on court : l'axe, les portes, et la voie du rival en parallèle.
func _traces(e: Dictionary) -> Array:
	var l := [e.ligne if e.genre != "parallele" else e.trace_rival]
	if PAR_PORTES.has(e.genre):
		l.append(_par_portes(e.depart, e.portes))
	return l


## Le rythme de la médaille qui suit la tienne : [texte, passage calculé] ; rien quand l'épreuve ne se juge pas au temps.
func _meneur(e: Dictionary) -> Array:
	if not e.genre in ["descente", "slalom", "geant", "parallele", "course"]:
		return []
	if (e.adversaires as Array).is_empty():
		return []
	var i := 0 if e.has("circuit") else clampi(2 - int(meilleur(e).get("medaille", 0)), 0, 2)
	var but: float = e.adversaires[i].v
	var l: PackedVector2Array = _par_portes(e.depart, e.portes) if PAR_PORTES.has(e.genre) else e.ligne
	var a := _allure(l, 0.8, 1.0, PAR_PORTES.get(e.genre, 0.0))
	return ["Temps à battre" if e.has("circuit") else ["Rythme or", "Rythme argent", "Rythme bronze"][i], Fantome.calculer(main.world.station, l, a.vitesses, a.temps, but)]


func _concours_fini(r: Dictionary) -> void:
	phase = Phase.LIBRE
	arreter()
	finie.emit(r)


## Vrai si `quoi` (machine, voile, remontee) est exclu de l'épreuve en cours : un mot le dit.
func interdit(quoi: String) -> bool:
	if phase == Phase.LIBRE or epreuve.genre == {"machine": "motoneige", "voile": "vol"}.get(quoi, ""):
		return false
	if quoi == "machine" and epreuve.genre == "vol" and not InputMap.has_action("glider"):
		return false
	main.hud.toast("Pas pendant l'épreuve", {"machine": "La motoneige attendra l'arrivée.", "voile": "Le parapente attendra l'arrivée."}.get(quoi, "Les remontées attendront l'arrivée."), UiKit.TEAL)
	return true


## La touche motoneige ou parapente est-elle refusée ? Un seul bouton de manette sert aux deux.
func refuse(ev: InputEvent) -> bool:
	var moto := ev.is_action_pressed("machine")
	var voile := InputMap.has_action("glider") and ev.is_action_pressed("glider")
	if not moto and not voile or phase == Phase.LIBRE:
		return false
	return interdit("voile" if voile and (not moto or epreuve.genre == "vol") else "machine")


## Touche « revenir sur la piste » en épreuve : une fois pour demander, deux fois pour recommencer.
func demander() -> bool:
	if phase == Phase.LIBRE:
		return false
	if concours and concours.has_method("refaire") and concours.call("refaire"):
		return true
	if question > 0.0:
		lancer(epreuve)
	else:
		question = QUESTION
		Sfx.play("click")
	return true


## Touche d'action pendant la question : on quitte.
func repondre() -> bool:
	if question <= 0.0 or phase == Phase.LIBRE:
		return false
	Sfx.play("click")
	arreter()
	return true


## Sens de la glisse au passage de l'arrivée.
static func sortie(e: Dictionary) -> Vector2:
	return e.portes[-1].dir


## Rien ne bouge avant le signal. Rend vrai tant que le joueur doit attendre.
func retient(delta: float) -> bool:
	question = maxf(question - delta, 0.0)
	_temps += delta
	if concours:
		return concours.call("retient", delta)
	if phase == Phase.COURSE and (depuis < Depart.DUREE + 1.0 or _pousse < Depart.DUREE or not _franchi):
		depuis += delta
		_guetter()
		_lancer_joueur(delta)
		_lancer_rivaux()
	if phase != Phase.PRET:
		return false
	var avant := ceili(compte)
	if epreuve.genre in Depart.GRILLE and compte > _attention and compte - delta <= _attention:
		Sfx.play("bip")
		stade.ecran(epreuve.titre, "Attention", [epreuve.lieu])
	compte -= delta
	if compte <= 0.0 or ceili(compte) != avant and not epreuve.genre in Depart.GRILLE:
		Sfx.play("bip_long" if compte <= 0.0 else "bip")
		stade.ecran(epreuve.titre, str(ceili(compte)) if compte > 0.0 else "Partez", [epreuve.lieu])
	_guetter()
	if compte <= 0.0:
		phase = Phase.COURSE
		if not epreuve.genre in Depart.PORTILLON:      # la barrette, elle, cède au passage
			stade.ouvrir()
		stade.acclamer(0.5)
		partie.emit(epreuve)
	_lancer_joueur(delta)
	_lancer_rivaux()
	return phase == Phase.PRET


## Met le joueur en place : la rampe vient peut-être d'arriver sous ses skis.
func _poster(e: Dictionary) -> void:
	var s := main.skier
	if s.engin == null:
		s.place(e.depart.x, e.depart.y, _cap)
	_avant = s.pos
	_pousse = -1.0
	_appui = INF
	_tenait = true
	depuis = 0.0
	qualite = -1
	mot = ""
	_bute = 0.0
	_franchi = not e.genre in Depart.PORTILLON or s.engin != null
	_retenu = []
	if s.engin or Depart.force(e.genre) == 0.0:
		return
	main.cam.pres = 1.0
	main.cam.cote = 0.22 if e.genre in Depart.GRILLE else 0.55
	_garder_vitesse(e.genre in Depart.PORTILLON or e.genre in Depart.GRILLE)
	Depart.poser(main.model, s, main.world.foule, -1.0, DECOMPTE, _temps, _aux_poignees())
	main.model.pose_from(s, Skier.Controls.new(), 1.0)
	main.cam.snap(s.pos, s.yaw)


## Contre la montre ou à plusieurs, tenir « avancer » en l'air garde la vitesse au lieu de lancer un salto.
func _garder_vitesse(oui: bool) -> void:
	if "garde_vitesse" in main.skier.figure_air:
		main.skier.figure_air.set("garde_vitesse", oui)


func _aux_poignees() -> bool:
	return epreuve.genre in Depart.GRILLE or main.skier.board


## L'appui du joueur autour du signal ; ses touches ne servent qu'à ça tant que ses bras poussent.
func _guetter() -> void:
	var c := main.controls
	if Depart.force(epreuve.genre) == 0.0:
		return
	if _retenu:                             # l'image d'avant n'a pas glissé
		_rendre()
	var tient := c.tuck > 0.5 or c.jump_held
	if tient and not _tenait and _appui == INF:
		var quand := -compte if phase == Phase.PRET else depuis
		if quand > -Depart.TROP_TOT:
			_appui = quand
			if Depart.juge(epreuve.genre) and Depart.juger(epreuve.genre, quand) == Depart.RATE:
				_bute = Depart.BUTE
				Sfx.play("portillon", 0.35, 1.5)
	_tenait = tient
	if phase == Phase.PRET or _pousse < Depart.TIRE:
		_retenu = [c.tuck, c.jump_held]
		c.tuck = 0.0
		c.jump_held = false
		c.jump_released = false


func _rendre() -> void:
	main.controls.tuck = _retenu[0]
	main.controls.jump_held = _retenu[1]
	_retenu = []


func _lancer_joueur(delta: float) -> void:
	var s := main.skier
	var force := Depart.force(epreuve.genre)
	if force == 0.0 or s.engin:
		return
	if _pousse >= 0.0:
		_pousse += delta
	elif phase == Phase.COURSE and _part():
		_pousse = 0.0
		Sfx.play("souffle_effort", 0.9)
		Sfx.play("pole", 0.8)
		stade.acclamer(0.62 if qualite == Depart.PARFAIT else 0.5)
	main.cam.pres = move_toward(main.cam.pres, 0.0, delta / 0.7) if _pousse >= 0.0 else 1.0
	Depart.poser(main.model, s, main.world.foule, _pousse, compte, _temps, _aux_poignees())
	if _bute > 0.0:                         # il s'est jeté trop tôt : la barrière le renvoie
		_bute -= delta
		if _pousse < 0.0:
			main.model.depart = 1.0 + 0.42 * sin(PI * clampf(_bute / Depart.BUTE, 0.0, 1.0))
	if phase == Phase.PRET:
		main.model.pose_from(s, Skier.Controls.new(), delta)
		return
	if _pousse < 0.0:
		s.vel = Vector3.ZERO
		return
	if not _franchi and Vector2(s.pos.x, s.pos.z).distance_to(epreuve.depart) > 0.24:
		_franchi = true
		stade.ouvrir()
	if _pousse > Depart.DUREE or s.airborne or s.fall_timer > 0.0 or main.controls.brake > 0.5:
		return
	var f := s.forward()
	f = (f - s.normal * f.dot(s.normal)).normalized()
	s.vel += f * maxf(Depart.vitesse(_pousse) * force * float(Depart.POUSSEES[qualite]) - s.vel.dot(f), 0.0)
	if qualite == Depart.PARFAIT and _pousse >= Depart.TIRE and _pousse < Depart.TIRE + 0.3:
		s.vel += f * 2.2 * force * delta
	if not s.board:
		s.pushing = float(_pousse > Depart.TIRE * 0.9)
	if absf(main.controls.steer) < 0.1:     # l'élan garde l'axe malgré le dévers ; le joueur tourne quand il veut
		var r := Vector3(-_cap.z, 0.0, _cap.x)
		var k := 1.0 - exp(-5.0 * delta)
		s.yaw = lerp_angle(s.yaw, atan2(-_cap.x, -_cap.z), k)
		s.vel -= r * s.vel.dot(r) * k


## Vrai quand le joueur se lance ; sa qualité est jugée à cet instant.
func _part() -> bool:
	var g: String = epreuve.genre
	if _appui < INF:
		qualite = Depart.juger(g, _appui) if Depart.juge(g) else Depart.BON
		if qualite == Depart.RATE and depuis < Depart.BUTE:
			return false
		mot = "%s  %s%s s" % [Langue.t(Depart.MOTS[qualite]), "+" if _appui >= 0.0 else "-", Langue.decimal(absf(_appui), 2)]
	elif _tenait:
		if depuis < (Depart.TENU if Depart.juge(g) else 0.0):
			return false
		qualite = Depart.BON
		mot = Langue.t("Départ normal")
	elif depuis >= Depart.seul(g):
		qualite = Depart.TARDIF
		mot = Langue.t(Depart.MOTS[qualite])
	else:
		return false
	if not Depart.juge(g):
		mot = ""
	return true


## Les rivaux font la même poussée, chacun avec son réflexe.
func _lancer_rivaux() -> void:
	for r in rivaux:
		var p: Pnj = r.pnj
		var t: float = depuis - float(r.reflexe) if phase == Phase.COURSE else -1.0
		if t < 0.0:
			p.placer(r.pose, _cap)
			p.v = 0.0
		elif t < Depart.DUREE and p.s.fall_timer <= 0.0:
			p.v = maxf(p.v, Depart.vitesse(t) * Depart.force(epreuve.genre) * float(r.force))
		p.lance = t > Depart.TIRE * 0.9 and t < Depart.DUREE


func suivre(delta: float) -> void:
	if _retenu:
		_rendre()
	if concours:
		concours.call("suivre", delta)
		return
	_animer(delta)
	_fete = maxf(_fete - delta, 0.0)
	if phase == Phase.LIBRE:
		_attendre(delta)
	if phase != Phase.COURSE:
		return
	if _franchi:
		temps += delta
		fantome.suivre(temps, delta)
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
	if temps > 4.0 and Vector2(p.x, p.z).distance_to(epreuve.depart) > 7.0:
		stade.durcir()
	_mener_rivaux(delta)
	var fait := _fait(_k, p) / maxf(float(epreuve.long), 1.0)
	if fait > _clameur and _clameur < 1.0:       # le public pousse sur la fin
		stade.acclamer(0.3 + (_clameur - 0.75) * 2.0)
		_clameur += 0.08
	if epreuve.genre == "freeride":
		_juger(delta, p)
	_eclairer(p)
	_k = _avancee(Vector2(p.x, p.z), _k)
	if epreuve.genre == "freeride" and p.y < epreuve.arrivee.y - 60.0:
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
		var ratees := i - porte + int(not bon)
		manquees += ratees
		porte = i + 1
		if ratees > 0 and niveau() == 2 and epreuve.genre in Circuit.DEUX:
			Sfx.play("miss")
			_disqualifier.call_deferred()
			return false
		if epreuve.genre != "slalom":     # Activities sonne déjà ces portes
			Sfx.play("gate" if bon else "miss")
		if porte >= portes.size():
			_finir()
			return true
		return false
	return false


## Au plus difficile, une porte manquée en slalom ou en géant élimine ; hors saison, on repart aussitôt.
func _disqualifier() -> void:
	if phase != Phase.COURSE:
		return
	var e := epreuve
	main.hud.toast("Disqualifié", "Porte manquée.", UiKit.ACCENT)
	if e.has("circuit"):
		arreter(true)
		circuit.s.derniere.motif = "Disqualifié, porte manquée"
	else:
		lancer(e)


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
		["Ligne et technique", roundi(40.0 * clampf(note.pente / metres / 26.0, 0.0, 1.0) * (0.5 + 0.5 * note.hors / metres)), 40],
		["Fluidité", roundi(25.0 * clampf(note.fluide / maxf(temps, 1.0) * 1.1, 0.0, 1.0)), 25],
		["Sauts et style", mini(roundi(note.air * 6.0 + note.tours * 5.0 + note.figures * POINT_FIGURE), 20), 20],
		["Contrôle", maxi(15 - 15 * int(note.chutes), -45), 15],
	]


## Entre deux épreuves : le jour qui tourne, les annonces, le stade qui s'attarde après l'arrivée.
func _attendre(delta: float) -> void:
	var h := main.world.sky.hour
	if h + 12.0 < _heure:
		Save.progress["jour_epreuves"] = int(Save.progress.get("jour_epreuves", 0)) + 1
	_heure = h
	if epreuve.is_empty():
		if stade:
			_reste -= delta
			if _reste <= 0.0 or main.skier.pos.distance_to(_bas) > 170.0:
				arreter()
		if _jour != jour():
			composer(jour())
	_prevenir()


func atterri(air: float, spin: float) -> void:
	if phase == Phase.COURSE and epreuve.genre == "freeride" and air > 0.35 and not main.skier.has_signal("figure"):
		note.air += air
		note.tours += roundi(absf(spin) / PI)


## Une figure retombée en freeride : elle compte selon Figures.points, moins si on la répète.
func _sur_figure(f: Dictionary) -> void:
	if phase != Phase.COURSE or epreuve.genre != "freeride" or not f.get("reussie", false):
		return
	var bareme: Script = load("res://player/figures.gd") if ResourceLoader.exists("res://player/figures.gd") else null
	note.figures += int(bareme.call("points", f, note.noms)) if bareme else int(f.get("points", 0))
	note.noms.append(f.nom)


func score() -> float:
	match epreuve.genre:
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
			r.qui.reel = snappedf(r.temps if float(r.temps) > 0.0 else temps + maxf(float(e.long) - float(r.d), 5.0) / float(r.vite), 0.01)
	var v := snappedf(score(), 0.01)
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
	if e.has("circuit"):                  # la saison a son propre classement
		record = false
	else:
		Save.items(main.world.station.id, "epreuves")[cle(e)] = {"valeur": v if record else vieux.valeur,
			"medaille": maxi(m, int(vieux.get("medaille", 0))), "essais": int(vieux.get("essais", 0)) + 1}
	Identites.noter(tableau)
	Save.store()
	if record:
		fantome.garder()
	fantome.vider()
	_garder_vitesse(false)
	question = 0.0
	Sfx.play("chime" if m > 0 else "click")
	_fete = 6.0
	stade.acclamer([0.55, 0.75, 0.85, 1.0][m])
	stade.ecran("Nouveau record" if record and vieux else "Arrivée", valeur_texte("descente" if e.genre == "course" else e.genre, score()),
		tableau.slice(0, 5).map(func(l: Dictionary) -> Array: return [l.pays, "%d  %s" % [l.place, l.nom], ""]))
	var res := {"epreuve": e, "valeur": v, "medaille": m, "record": record, "avant": vieux.get("valeur", v), "manquees": manquees,
		"tableau": tableau, "detail": detail_note() if e.genre == "freeride" else []}
	phase = Phase.LIBRE
	if not Direct.actif(e):               # sinon Direct montre l'arrivée, puis appelle arreter()
		arreter(true)
	finie.emit(res)


## Fin de l'épreuve. `attarde` : le stade reste autour du joueur le temps qu'il s'éloigne.
func arreter(attarde := false) -> void:
	var quitte := phase != Phase.LIBRE and epreuve.has("circuit")
	phase = Phase.LIBRE
	impose = -1
	if quitte:
		circuit.sortir()
	epreuve = {}
	question = 0.0
	if is_instance_valid(main.world):
		main.world.foule.fermer([])
	fantome.vider()
	_retenu = []
	Depart.finir(main.model)
	main.cam.pres = 0.0
	_garder_vitesse(false)
	if concours:
		concours.call("arreter")
		concours.queue_free()
		concours = null
	for r in rivaux:
		if is_instance_valid(main.world):
			main.world.foule.congedie(r.id)
	rivaux.clear()
	_lampes.clear()
	if _decor:
		_decor.queue_free()
		_decor = null
	_reste = 40.0
	if not attarde:
		_ranger()
		if is_instance_valid(stade):
			stade.demonter()
		stade = null
		if _departs:
			_departs.visible = true


## Rend les dossards et renvoie les figurants.
func _ranger() -> void:
	if _dossards:
		_dossards.retirer()
		_dossards = null
	_congedier()


func _congedier() -> void:
	for id in _figurants:
		if is_instance_valid(main.world):
			main.world.foule.congedie(id)
	_figurants.clear()
	_site = Vector3.INF
	_tick = 0.0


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
		var ecart: float = COULOIR * 2.0 if e.genre == "parallele" else PLACES[i] * (Stade.COULOIR if e.genre == "course" else 1.9)
		var q: Vector2 = e.depart + (e.cap as Vector2).orthogonal() * ecart
		var pose := Vector3(q.x, foule.sol(q.x, q.y), q.y)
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
		if qui[i].has("dossard"):
			_dossards.mettre(p.model, int(qui[i].dossard), str(qui[i].pays), str(qui[i].get("couleur", "")))
		var t := Pnj.Trace.new()
		t.pts = pts
		t.demi = 10.0 if e.genre != "parallele" else 2.0
		t.niveau = str(e.niveau)
		t.nom = str(e.lieu)
		p.trace = t
		p.k = 0
		p.voie = -ecart * (1.0 if e.genre == "course" else 0.6) if e.genre != "parallele" else 0.0
		var vite := float(e.long) / float(qui[i].v) if qui[i].has("v") else 9.0 - i * 0.6
		var chute := randf_range(0.2, 0.85) * float(e.long) if randf() < CHUTES[niveau()] and e.genre != "flambeaux" else INF
		p.croisiere = vite * 1.12         # les virages lui en reprennent
		p.angle = 0.45
		if qui[i].has("v"):
			p.en_course = true
			p.glisse = Tuning.by_hardness(Tuning.GLIDE, 0.55)
		rivaux.append({"id": id, "qui": qui[i], "pnj": p, "pose": pose, "k": 0, "d": 0.0, "temps": 0.0, "vite": vite, "rang": i, "fige": 0.0, "voie": p.voie, "chute": chute,
			"reflexe": randf_range(Depart.REFLEXES[niveau()].x, Depart.REFLEXES[niveau()].y), "force": Depart.ELANS[niveau()] * randf_range(0.97, 1.03)})
		p.geste = _geste.bind(rivaux[-1])
		if e.genre == "flambeaux":
			corps.add_child(_flambeau(Vector3(0.45, 1.5, 0.0)))


## Aspiration : quelqu'un juste devant, dans l'axe. La même règle pour le joueur et pour les rivaux.
func _abrite(p: Vector3, v: Vector3, sauf: Pnj) -> bool:
	var f := Vector2(v.x, v.z)
	if epreuve.genre != "course" or f.length() < 8.0:
		return false
	f = f.normalized()
	var gens: Array = rivaux.filter(func(r: Dictionary) -> bool: return r.pnj != sauf).map(func(r: Dictionary) -> Vector3: return r.pnj.s.pos)
	if sauf:
		gens.append(main.skier.pos)
	for q: Vector3 in gens:
		var d := Vector2(q.x - p.x, q.z - p.z)
		if d.dot(f) > 1.5 and d.dot(f) < 9.0 and absf(d.dot(f.orthogonal())) < 1.2:
			return true
	return false


func _mener_rivaux(delta: float) -> void:
	if not epreuve.has("bornes") and epreuve.has("adversaires"):
		epreuve.bornes = _allure(_par_portes(epreuve.ligne[0], epreuve.portes) if epreuve.genre == "parallele" else epreuve.ligne, 0.9, 1.0, PAR_PORTES.get(epreuve.genre, 0.0)).bornes
	var l: PackedVector2Array = epreuve.ligne
	var moi := main.skier
	if not moi.airborne and moi.fall_timer <= 0.0 and _abrite(moi.pos, moi.vel, null):
		moi.vel += moi.vel * moi.vel.length() * Tuning.AIR_TUCK * ABRI * delta
	for r in rivaux:
		var p: Pnj = r.pnj
		r.k = _avancee(Vector2(p.s.pos.x, p.s.pos.z), r.k)
		r.d = _fait(r.k, p.s.pos)
		if float(r.temps) <= 0.0 and float(r.d) >= float(epreuve.long):
			r.temps = temps
		if float(r.temps) > 0.0:            # passé la ligne : il freine et reste dans l'aire
			p.arret = Pnj.Arret.FREINE if p.v > 0.5 else Pnj.Arret.POSE
			p.attente = 1e9
			p.arrive = p.v <= 0.5
			continue
		if p.s.fall_timer > 0.0:
			continue
		if float(r.d) > float(r.chute) and p.v > 8.0:
			r.chute = INF
			p.renverser(p.s.vel * 0.6 + _cap.cross(Vector3.UP) * 2.0, 0.4, 0.2)
			continue
		r.fige = r.fige + get_process_delta_time() if p.v < 0.7 and temps > 3.0 else 0.0
		if r.fige > 4.0:                    # pris contre un obstacle : il reprend la piste
			var ou := Sites.point(l, float(r.d) + 6.0)
			var vers := Sites.point(l, float(r.d) + 20.0) - ou
			p.placer(Vector3(ou.x, main.world.station.height_at(ou.x, ou.y), ou.y), Vector3(vers.x, 0, vers.y))
			r.fige = 0.0
		if r.qui.has("id"):               # la pente fait sa vitesse ; caractère, posture et courbes la modèrent
			var part := clampf(float(r.d) / float(epreuve.long), 0.0, 1.0)
			var b: PackedFloat32Array = epreuve.bornes
			var neige := main.world.snow.sample(p.s.pos.x, p.s.pos.z)           # la même neige que le joueur
			if epreuve.genre == "course":     # de courbe en courbe, chacun sa trajectoire
				p.voie = r.voie + 2.0 * sin(float(r.d) / 58.0 * TAU + r.rang * 1.7) * clampf(float(r.d) / 60.0, 0.0, 1.0)
				var d := (Vector2(p.s.pos.x, p.s.pos.z) - (epreuve.depart as Vector2)).dot(epreuve.cap)
				if d < STADE:                  # entre les barrières, droit dans son couloir même si la piste tourne
					var axe: Vector2 = p.trace.pts[mini(p.k + 1, p.trace.pts.size() - 1)] - epreuve.depart
					p.voie = lerpf(r.voie + axe.dot((epreuve.cap as Vector2).orthogonal()), p.voie, smoothstep(STADE * 0.6, STADE, d))
			p.glisse = Tuning.by_hardness(Tuning.GLIDE, neige.hardness) + Tuning.WET_GLIDE * float(neige.wet)
			p.air = lerpf(Tuning.AIR_STAND, Tuning.AIR_TUCK, clampf(_posture(r.rang), 0.0, 1.0)) * (1.0 - ABRI * float(_abrite(p.s.pos, p.s.vel, p)))
			if epreuve.genre == "course":     # en schuss la vitesse visée ne freine personne : le niveau joue sur l'air
				p.air /= pow(RYTHMES[niveau()] * float(r.qui.get("rythme", 0.98 - 0.012 * int(r.rang))), 2.0)
			p.croisiere = b[clampi(int(part * b.size()) + int(p.v * 0.05), 0, b.size() - 1)] * RYTHMES[niveau()] * float(r.qui.get("rythme", 0.98 - 0.012 * int(r.rang))) * minf(Identites.rythme(r.qui.id, part), 1.03)


## Le corps d'un coureur, juste avant sa pose : il s'échauffe au départ, se baisse dans le droit, réagit à l'arrivée.
func _geste(_dt: float, r: Dictionary) -> void:
	var p: Pnj = r.pnj
	var s := p.s
	var t := _temps + float(r.rang) * 1.37
	p.model.prise = []
	if s.fall_timer > 0.0 or s.airborne:
		return
	if phase == Phase.PRET:
		Depart.poser(p.model, s, main.world.foule, -1.0, compte, t, epreuve.genre in Depart.GRILLE)
	elif phase == Phase.COURSE and depuis < 1.2:
		Depart.poser(p.model, s, main.world.foule, depuis - float(r.reflexe), 0.0, t, epreuve.genre in Depart.GRILLE)
	elif float(r.temps) > 0.0:
		if p.v < 3.0:
			_reagir(p, t, int(r.rang) % 3)
	elif p.v > 8.0:
		s.crouch = maxf(s.crouch, (0.9 - 0.07 * int(r.rang)) * (1.0 - smoothstep(0.12, 0.42, absf(s.lean))))


## Près du départ, ceux qui attendent leur tour plient les jambes et balancent les bras.
func _echauffer(p: Pnj, t: float) -> void:
	var va := sin(t * 3.1)
	p.s.crouch = 0.22 + 0.16 * va
	p.s.lean = 0.09 * sin(t * 1.55)
	p.model.prise.assign([Vector3(-0.30, 1.02 - 0.06 * va, -0.34 + 0.14 * va), Vector3(0.30, 1.02 - 0.06 * va, -0.34 + 0.14 * va)])


## À l'arrivée : bras levés, essoufflé sur ses bâtons, ou un bras qui salue.
func _reagir(p: Pnj, t: float, sorte: int) -> void:
	var haut := 1.86 + 0.07 * sin(t * 6.0)
	match sorte:
		0: p.model.prise.assign([Vector3(-0.36, haut, -0.12), Vector3(0.36, haut, -0.12)])
		1: p.s.crouch = 0.55 + 0.05 * sin(t * 3.4)
		2: p.model.prise.assign([Vector3(-0.30, 1.0, -0.22), Vector3(0.40 + 0.10 * sin(t * 5.0), haut, -0.10)])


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
	return epreuve.metres[k] + (Vector2(p.x, p.z) - l[k]).dot((l[i + 1] - l[i]).normalized())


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


static func _mot(texte: Variant, ou: Vector3, haut: float, large: float, c := Palette.INK) -> Label3D:
	var l := Label3D.new()
	l.font = UiKit.font(700)
	l.font_size = 64
	Texte3D.ajuster(l, texte if texte is Callable else func() -> String: return Langue.t(Langue.lieu(str(texte))), 700, 64, haut, large)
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
		if fin and e.genre != "vol":            # le stade a son arche
			continue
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
		var demi: float = e.get("ecart", 6.0)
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
			f.mesh = _fanion(i >= e.portes.size() if not autres.is_empty() else i % 2 == 1)
			pied.add_child(f)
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


## Point d'inscription : un anneau peint sur la neige et un petit panneau au bord, à la couleur du genre.
func _dresser_departs() -> void:
	if _departs:
		_departs.queue_free()
	_departs = Node3D.new()
	add_child(_departs)
	var st := main.world.station
	for e in _liste:
		var c: Color = Stade.TEINTES.get(e.genre, Stade.TEINTES.slalom)
		var o: Vector2 = e.depart
		var t := SurfaceTool.new()
		t.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 40:
			if i % 10 == 9:                      # quatre arcs
				continue
			for q: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
				var p := o + Vector2.from_angle((i + q.x) * TAU / 40.0) * (1.75 + 0.16 * q.y)
				t.set_normal(Vector3.UP)
				t.add_vertex(Vector3(p.x, main.world.foule.sol(p.x, p.y) + 0.05, p.y))
		var anneau := MeshInstance3D.new()
		anneau.mesh = t.commit()
		var peint := _mat(c, 0.25)
		peint.cull_mode = BaseMaterial3D.CULL_DISABLED
		anneau.material_override = peint
		_departs.add_child(anneau)
		var pied := Node3D.new()
		var bord := o + (e.cap as Vector2).orthogonal() * 2.7
		pied.position = st.ground(bord.x, bord.y)
		pied.rotation.y = atan2(-e.cap.x, -e.cap.y)       # face au skieur qui arrive d'en haut
		_departs.add_child(pied)
		pied.add_child(_boite(Vector3(0.06, 2.3, 0.06), Vector3(0, 0.75, 0), _mat(Color("8a5c36"))))
		pied.add_child(_boite(Vector3(1.36, 0.46, 0.05), Vector3(0, 1.62, 0.02), _mat(Palette.PAPER)))
		pied.add_child(_boite(Vector3(1.36, 0.09, 0.06), Vector3(0, 1.90, 0.02), _mat(c)))
		for l: Label3D in [_mot(e.titre, Vector3(0, 1.70, 0.055), 0.17, 1.22), _mot(e.lieu, Vector3(0, 1.50, 0.055), 0.12, 1.22, Color("4a5570"))]:
			l.visibility_range_end = 60.0
			pied.add_child(l)
	for n: Node in _departs.find_children("*", "MeshInstance3D", true, false):
		(n as GeometryInstance3D).visibility_range_end = 220.0


## Épreuve dont on est au départ, à l'arrêt ; vide sinon.
func inscription() -> Dictionary:
	if phase != Phase.LIBRE or main.skier.speed() > 2.0 or main.skier.airborne or main.skier.engin:
		return {}
	var pres := 5.0
	var out := {}
	for e in _liste:
		var d := Vector2(main.skier.pos.x, main.skier.pos.z).distance_to(e.depart)
		if d < pres:
			pres = d
			out = e
	return out


# ---------------------------------------------------------------- figurants

## Des coureurs qui attendent leur tour au départ, d'autres déjà arrivés, et l'écran géant à jour.
func _animer(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0 or stade == null or epreuve.is_empty():
		return
	_tick = 0.3
	var e := epreuve
	var ici := main.skier.pos
	if phase == Phase.COURSE and ici.distance_to(_bas) < 260.0:
		stade.ecran(e.titre, chrono(temps) if e.genre != "freeride" else "%d" % roundi(score()), [e.lieu])
	if e.genre in SANS_FANTOME or (e.get("adversaires", []) as Array).is_empty():
		return
	var a := main.world.station.ground(e.depart.x, e.depart.y)
	var site: Vector3 = a if ici.distance_to(a) <= ici.distance_to(_bas) else _bas
	if site != _site:
		_congedier()
		_site = site
	var au_depart := site == a
	var i := _figurants.size()
	if i >= (2 if e.genre in ["course", "parallele"] else 3):
		return
	var id := "figurant_%d" % i
	_figurants.append(id)
	var qui: Dictionary = e.adversaires[(i * 2 + 1 + 3 * int(au_depart)) % e.adversaires.size()]
	var dir: Vector2 = e.cap if au_depart else sortie(e)
	var k := 1.0 if i % 2 else -1.0
	var bord := Vector2(k * (stade.demi_depart - 1.2), -2.2 - 1.5 * (i / 2)) if au_depart else Vector2(k * (stade.demi_arrivee - 1.8), 11.0 + i * 2.2)
	var milieu: Vector2 = e.get("milieu", e.depart) if au_depart else Vector2(_bas.x, _bas.z)
	var q := milieu + dir.orthogonal() * bord.x + dir * bord.y
	if not stade.libre(q, 0.4, 2.0):
		return
	var vers := dir if au_depart else (milieu - q).normalized()
	if main.world.foule.invite(id, {"niveau": 0.9, "style": "course"}, main.world.station.ground(q.x, q.y), Vector3(vers.x, 0, vers.y)) == null:
		return
	var p: Pnj = main.world.foule._invites[id]
	p.habiller(qui.veste, qui.pantalon, qui.casque, qui.ski)
	p.vetir(p.model)
	_dossards.mettre(p.model, int(qui.dossard) % 60 + 40, str(qui.pays))
	p.v = 0.0
	p.arret = Pnj.Arret.POSE
	p.attente = 1e9
	p.arrive = true
	p.geste = func(_dt: float) -> void:
		p.model.prise = []
		if au_depart:
			_echauffer(p, _temps * 0.8 + i * 2.1)
		elif _fete > 0.0 or i == 1:
			_reagir(p, _temps + i, 0 if _fete > 0.0 else 1)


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
		var l := _mot(func() -> String: return "%s   %s, %s" % [heure_texte(e.heure), Langue.t(e.titre), Langue.lieu(e.lieu)], Vector3(-1.25, y, 0.07), 0.12, 2.5)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_tableau.add_child(l)
		y -= 0.16


func pres_du_tableau() -> bool:
	return phase == Phase.LIBRE and not _liste.is_empty() and main.skier.pos.distance_to(panneau) < 4.5 and main.skier.speed() < 3.0


## Un mot un quart d'heure de jeu avant chaque épreuve.
func _prevenir() -> void:
	if stade != null or main.world.activities.secours.occupe():         # en épreuve, enseveli ou en recherche : rien à annoncer
		return
	var h := main.world.sky.hour
	for e in _liste:
		if float(e.heure) > h and float(e.heure) - h < 0.25 and _annonce != e.id:
			_annonce = e.id
			main.hud.toast(Langue.t("Départ à %s", [heure_texte(e.heure)]), Langue.t("%s, %s. Voir le carnet.", [Langue.t(e.titre), Langue.lieu(e.lieu)]), UiKit.TEAL)
			return
