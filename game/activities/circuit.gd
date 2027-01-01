class_name Circuit
extends Node
## Le Grand Circuit : une saison de onze étapes, un seul classement général, un par discipline.
## Slalom et géant en deux manches, la seconde en ordre inverse ; skicross en tableau de quatre ;
## descente, freeride et parc en une fois. Tout se range dans la sauvegarde entre deux manches.
## Les autres coureurs suivent leur niveau et leur forme, tirés d'avance : refaire une manche ne change pas leurs temps.

signal ecran(nom: String)              ## « manche », « tableau » ou « saison »

## [station, genre, piste préférée, format du parc]
const CALENDRIER := [
	["val_thorens", "geant", "", ""],
	["are", "slalom", "", ""],
	["aspen", "sauts", "", "slopestyle"],
	["val_gardena", "descente", "", ""],
	["tignes_val_disere", "course", "", ""],
	["wengen", "descente", "", ""],
	["kitzbuehel", "slalom", "", ""],
	["chamonix", "freeride", "", ""],
	["whistler", "course", "", ""],
	["cardrona", "sauts", "", "big_air"],
	["zermatt", "geant", "", ""],
]
const BAREME := [100, 80, 60, 50, 45, 40, 36, 32, 29, 26, 24, 22, 20, 18, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1]
const INSCRITS := 36                   ## joueur compris
const QUALIFIES := 30                  ## admis en seconde manche
const DEUX := ["slalom", "geant"]
const TOURS := ["huitiemes", "quarts", "demies", "finales"]
## Têtes de série du skicross : les deux meilleurs ne se croisent qu'en finale.
const SERIES := [[0, 15, 16, 31], [7, 8, 23, 24], [4, 11, 20, 27], [3, 12, 19, 28], [2, 13, 18, 29], [5, 10, 21, 26], [6, 9, 22, 25], [1, 14, 17, 30]]
const SOMMET := 4.6                    ## niveau qui tient le temps de l'or
const ECART := 0.03                    ## part du temps perdue par point de niveau
const MOI := "moi"
const ROUGE := "d0202a"                ## dossard du premier au général
const COULEURS := ["d0202a", "1f9a4a", "2456c8", "f2c414"]      ## au skicross, dans l'ordre de la qualification
const RANGEMENT := "circuit"

var en_piste := false                  ## une manche est lancée et pas encore rangée
var s := {}                            ## l'état, celui de la sauvegarde
var _co: Courses
var _attend := false                   ## la station de l'étape se charge


func _init(co: Courses) -> void:
	_co = co
	process_mode = Node.PROCESS_MODE_ALWAYS
	co.finie.connect(_recevoir)


func _ready() -> void:
	s = Save.progress.get(RANGEMENT, {})


# ---------------------------------------------------------------- pour les écrans

func etat() -> Dictionary:
	var etapes := []
	for i in CALENDRIER.size():
		var c: Array = CALENDRIER[i]
		var p := int(s.places[i]) if s else 0
		etapes.append({"station": c[0], "genre": public(c[1]), "format": c[3], "lieu": str(s.lieux[i]) if s else "", "faite": s and i < int(s.etape), "place": p})
	var disciplines := {}
	for c: Array in CALENDRIER:
		var g := public(c[1])
		if not disciplines.has(g):
			disciplines[g] = _lignes(g)
	return {"saison": int(s.get("saison", 0)), "en_cours": not s.is_empty(), "finie": finie(), "etape": int(s.get("etape", 0)), "etapes": etapes,
		"general": _lignes(""), "disciplines": disciplines}


## La dernière manche courue.
func manche() -> Dictionary:
	var m: Dictionary = s.get("derniere", {}).duplicate(true)
	if m:
		m.refaire = peut_refaire()
	return m


func tableau() -> Dictionary:
	var t: Dictionary = s.get("tableau", {})
	if t.is_empty():
		return {}
	var tours := []
	for k in TOURS.size():
		var series := []
		for i in [8, 4, 2, 2][k]:
			var l: Array = t.series[k][i] if k < (t.series as Array).size() else []
			var rangs: Array = t.rangs[k][i] if k < (t.rangs as Array).size() else []
			var gens := []
			for j in 4:
				if j >= l.size():
					gens.append({})
					continue
				var id: String = l[j]
				var q := _qui(id)
				var r := rangs.find(id) + 1
				gens.append({"nom": q.nom, "pays": q.pays, "dossard": int(t.dossards[id]), "moi": id == MOI, "rang": r, "qualifie": r in [1, 2]})
			series.append({"petite": k == 3 and i == 1, "finie": not rangs.is_empty(), "coureurs": gens})
		tours.append({"cle": TOURS[k], "series": series})
	return {"tour": int(t.tour), "serie": int(t.serie), "tours": tours}


## Le leader du général porte le dossard rouge.
func leader() -> String:
	var l := _lignes("")
	return str(l[0].id) if l and int(l[0].points) > 0 else ""


func finie() -> bool:
	return not s.is_empty() and int(s.etape) >= CALENDRIER.size()


# ---------------------------------------------------------------- actions

## Nouvelle saison, au niveau de difficulté du moment.
func commencer() -> void:
	var zeros := []
	var vides := []
	for i in CALENDRIER.size():
		zeros.append(0)
		vides.append("")
	s = {"saison": int(s.get("saison", 0)) + 1, "difficulte": Courses.niveau(), "etape": 0, "places": zeros, "lieux": vides,
		"points": {}, "cours": {}, "derniere": {}, "tableau": {}, "avant": {}}
	_ranger()


func abandonner() -> void:
	en_piste = false
	if _co.phase != Courses.Phase.LIBRE:
		_co.arreter()
	s = {}
	Save.progress.erase(RANGEMENT)
	Save.store()


## La prochaine manche : la station se charge s'il le faut.
func partir() -> void:
	if s.is_empty() or finie():
		return
	var id: String = CALENDRIER[int(s.etape)][0]
	var main := _co.main
	if main.loaded() and main.world.station.id == id:
		if main.state == Main.State.MENU:
			main.start()
		_demarrer()
		return
	if main.state != Main.State.MENU:
		main.to_menu()
	_attend = true
	main.request_station(id)


func _process(_d: float) -> void:
	if not _attend or not _co.main.loaded():
		return
	_attend = false
	if not finie() and s and _co.main.world.station.id == CALENDRIER[int(s.etape)][0]:      # il a pu changer d'avis
		_co.main.start()
		_demarrer()


## Une manche peut être refaite une fois par étape, sauf au plus difficile.
func peut_refaire() -> bool:
	var a: Dictionary = s.get("avant", {})
	return not a.is_empty() and int(s.difficulte) < 2 and not bool((a.cours as Dictionary).get("refait", false))


func refaire() -> void:
	if not peut_refaire():
		return
	var a: Dictionary = s.avant
	for k: String in a:
		s[k] = a[k]
	s.avant = {}
	s.cours.refait = true
	_ranger()
	partir()


## Recommencer en pleine manche : c'est la seconde chance de l'étape.
func recommencer() -> bool:
	if not en_piste or int(s.difficulte) == 2 or bool((s.cours as Dictionary).get("refait", false)):
		return false
	s.cours.refait = true
	en_piste = false
	_ranger()
	_demarrer()
	return true


## Le joueur quitte la manche, ou manque une porte au plus difficile.
func sortir() -> void:
	if not en_piste:
		return
	en_piste = false
	_noter(-1.0, [])
	_montrer.call_deferred()


func _recevoir(r: Dictionary) -> void:
	if not (r.epreuve as Dictionary).has("circuit") or not en_piste:
		return
	en_piste = false
	_noter(float(r.valeur), r.tableau)
	await get_tree().create_timer(2.6).timeout
	if not en_piste:
		_co.arreter(true)
		_montrer()


func _montrer() -> void:
	if s and _co.main.state != Main.State.MENU and _co.phase == Courses.Phase.LIBRE:
		ecran.emit("tableau" if s.get("vue", "") == "tableau" else "manche")


func _ranger() -> void:
	Save.progress[RANGEMENT] = s
	Save.store()


# ---------------------------------------------------------------- lancer

func _demarrer() -> void:
	var c: Array = CALENDRIER[int(s.etape)]
	var e := _co.pour_circuit(c[1], c[2], c[3])
	for g: String in ["geant", "descente", "course"]:      # terrain refusé : une autre épreuve plutôt que rien
		if e.is_empty():
			e = _co.pour_circuit(g, "", "")
	if e.is_empty():
		_co.main.hud.toast("Étape annulée", "Le terrain ne permet pas de courir ici.", UiKit.ACCENT)
		return
	if (s.cours as Dictionary).is_empty():
		_ouvrir(e)
	engager(e)
	_co.lancer(e)
	en_piste = _co.phase != Courses.Phase.LIBRE
	if s.cours.has("mener"):
		_co.main.hud.toast("Temps à battre", Langue.t("%s mène. Il te faut moins de %s dans cette manche.", [s.cours.mener[0], Courses.chrono(float(s.cours.mener[1]))]), UiKit.HERE)


## Début d'étape : les engagés, du mieux classé au moins bien, et leur dossard.
func _ouvrir(e: Dictionary) -> void:
	var notes := {}
	for id: String in Identites.tous():
		notes[id] = force(id, e.genre) + _hasard([s.saison, s.etape, id, "choix"]).randfn(0.0, 0.4)
	var l: Array = notes.keys()
	l.sort_custom(func(a: String, b: String) -> bool: return notes[a] > notes[b])
	l = l.slice(0, INSCRITS - 1)
	var dossards := {MOI: Identites.joueur().dossard}
	var n := 1
	for id: String in l:
		n += int(n == dossards[MOI])
		dossards[id] = n
		n += 1
	s.cours = {"genre": e.genre, "lieu": e.lieu, "tour": 0, "gens": l, "dossards": dossards, "manches": [], "refait": false}
	s.lieux[int(s.etape)] = e.lieu
	s.tableau = {}
	s.avant = {}
	_ranger()


## Donne à l'épreuve les adversaires de cette manche, à battre dans l'ordre.
func engager(e: Dictionary) -> void:
	var c: Dictionary = s.cours
	c.brut = float(e.brut)
	c.erase("mener")
	var tour := int(c.tour)
	e.circuit = true
	e.couleur = ROUGE if leader() == MOI else ""
	var l: Array = []
	if c.genre == "course" and tour > 0:
		var ids: Array = s.tableau.series[tour - 1][int(s.tableau.serie)]
		for id: String in ids:
			var teinte: String = COULEURS[ids.find(id)]
			if id == MOI:
				e.couleur = teinte
			else:
				l.append(_ligne(id, float(e.long) / 14.0, {"rythme": clampf(0.985 - 0.014 * (SOMMET - _jour(id, "course", tour)), 0.90, 1.0), "couleur": teinte}))
		l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.rythme > b.rythme)
		e.titre = Langue.t("Skicross, %s", [Langue.t(["huitième de finale", "quart de finale", "demi-finale", "petite finale" if int(s.tableau.serie) == 1 else "grande finale"][tour - 1])])
		e.seuils = [1, 2, 3]
		e.adversaires = l
		return
	if c.genre == "course":
		_en_qualification(e)
	var m := _tirer(e, tour)
	while (c.manches as Array).size() <= tour:
		c.manches.append({})
	c.manches[tour] = m
	for id: String in m:
		var v := float(m[id])
		if v < 0.0:
			continue
		if tour == 1:                          # ordre inverse : seuls ceux qui le suivaient sont déjà passés
			var retard := float(c.manches[0][id]) - float(c.manches[0][MOI])
			if retard >= 0.0:
				l.append(_ligne(id, snappedf(v + retard, 0.01), {"avance": retard}))
		else:
			l.append(_ligne(id, v))
	var mieux := Courses.moins_est_mieux(e.genre)
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.v < b.v if mieux else a.v > b.v)
	if e.genre == "sauts":
		l = l.slice(0, 9)
	e.adversaires = l
	if tour == 1:
		e.titre = Langue.t("%s, seconde manche", [Langue.t(Courses.GENRES[e.genre][0])])
		if l:
			c.mener = [l[0].nom, l[0].v]
	elif e.genre in DEUX:
		e.titre = Langue.t("%s, première manche", [Langue.t(Courses.GENRES[e.genre][0])])
	for i in 3:
		e.seuils[i] = l[mini(i, l.size() - 1)].v if l else e.seuils[i]
		if l and CALENDRIER[int(s.etape)][3] == "big_air":      # deux sauts additionnés, comme le compte le concours
			e.seuils[i] = 2 * roundi(float(e.seuils[i]) * Concours.NOTES_BIG[Courses.niveau()])


## Le skicross se qualifie seul contre la montre, sur la même piste.
func _en_qualification(e: Dictionary) -> void:
	e.genre = "descente"
	e.titre = "Skicross, qualification"
	e.id = str(e.id).replace("course/", "qualification/")
	e.brut = e.chrono


func _ligne(id: String, v: float, plus := {}) -> Dictionary:
	var f := Identites.fiche(id)
	var l := {"id": id, "v": v, "brut": v, "dossard": int(s.cours.dossards[id])}
	for k: String in ["nom", "pays", "veste", "pantalon", "casque", "ski"]:
		l[k] = f[k]
	l.merge(plus)
	return l


# ---------------------------------------------------------------- niveau des autres

static func _hasard(graine: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(graine.map(func(x: Variant) -> String: return str(int(x)) if x is float else str(x)))
	return r


## Force dans la discipline et forme de la saison : stables d'une étape à l'autre.
func force(id: String, genre: String) -> float:
	var f := Identites.fiche(id)
	return float(f.force) + (1.2 if genre in Identites.TERRAINS[f.specialite][1] else 0.0) + _hasard([s.saison, id]).randfn(0.0, 0.45)


func _jour(id: String, genre: String, tour: int) -> float:
	return force(id, genre) + _hasard([s.saison, s.etape, id, tour]).randfn(0.0, 0.35) * float(Identites.TRAITS[Identites.fiche(id).trait][4])


## Temps ou note de chacun dans cette manche ; -1 : sorti.
func _tirer(e: Dictionary, tour: int) -> Dictionary:
	var d := int(s.difficulte)
	var out := {}
	for id: String in s.cours.gens:
		if tour == 1 and not id in s.cours.admis:
			continue
		var n := _jour(id, s.cours.genre, tour)
		var h := _hasard([s.saison, s.etape, id, tour, "sort"])
		if e.genre in ["freeride", "sauts"]:
			out[id] = clampf(roundf((92.0 - 7.0 * (SOMMET - n)) * Courses.NOTES_VISEES[d]), 20.0, 98.0)
			continue
		var tombe: bool = h.randf() < 0.03 + 0.03 * float(Identites.fiche(id).trait == "risque")
		out[id] = -1.0 if tombe else snappedf(float(e.brut) * Courses.TEMPS_VISES[d] * (1.0 + ECART * (SOMMET - n)), 0.01)
	return out


# ---------------------------------------------------------------- noter

## Range la manche du joueur (`v` : temps ou note, -1 s'il est sorti) et prépare la suite.
func _noter(v: float, classe: Array) -> void:
	s.avant = {}
	var a := {}
	for k: String in ["etape", "places", "lieux", "points", "cours", "derniere", "tableau"]:
		a[k] = s[k].duplicate(true) if s[k] is Dictionary or s[k] is Array else s[k]
	s.avant = a
	s.vue = "manche"
	var c: Dictionary = s.cours
	var tour := int(c.tour)
	if c.genre == "course" and tour > 0:
		_noter_serie(classe)
	elif c.genre == "sauts":
		_noter_sauts(v, classe)
	else:
		c.manches[tour][MOI] = v
		var l := _classer(tour)
		if c.genre == "course":
			_vers_tableau(l)
		elif c.genre in DEUX and tour == 0:
			_vers_seconde(l)
		else:
			_finir_etape(l, tour)
	_ranger()


## Classement après la manche `tour`, temps additionnés : [{id, valeur, sorti, place}]. À égalité, même place.
func _classer(tour: int) -> Array:
	var c: Dictionary = s.cours
	var mieux: bool = c.genre != "freeride"
	var l := []
	for id: String in c.manches[0]:
		var total := 0.0
		var sorti := false
		for k in tour + 1:
			var x := float((c.manches[k] as Dictionary).get(id, -1.0))
			sorti = sorti or x < 0.0
			total += x
		l.append({"id": id, "valeur": 0.0 if sorti else snappedf(total, 0.01), "sorti": sorti})
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.sorti != b.sorti:
			return b.sorti
		if is_equal_approx(a.valeur, b.valeur):
			return a.id == MOI or b.id != MOI and a.id < b.id
		return a.valeur < b.valeur if mieux else a.valeur > b.valeur)
	_placer(l)
	return l


static func _placer(l: Array) -> void:
	for i in l.size():
		l[i].place = i + 1
		if i > 0 and not l[i].sorti and not l[i - 1].sorti and l[i].has("valeur") and is_equal_approx(l[i].valeur, l[i - 1].valeur):
			l[i].place = l[i - 1].place


func _vers_seconde(l: Array) -> void:
	var c: Dictionary = s.cours
	c.admis = l.filter(func(x: Dictionary) -> bool: return not x.sorti and int(x.place) <= QUALIFIES).map(func(x: Dictionary) -> String: return x.id)
	if not MOI in c.admis and l.any(func(x: Dictionary) -> bool: return x.id == MOI and not x.sorti):
		c.admis.append(MOI)                 # arrivé au bout, il court toujours sa seconde manche
	if MOI in c.admis:
		c.tour = 1
		_manche(l, 1, 2, false)
		return
	c.manches.append(_tirer({"genre": c.genre, "brut": c.brut}, 1))      # sans lui : les autres finissent
	_finir_etape(_classer(1), 1)


func _finir_etape(l: Array, tour: int) -> void:
	_compter(l)
	_manche(l, tour + 1, 2 if s.cours.genre in DEUX else 1, true)
	_fermer()


func _compter(l: Array) -> void:
	var g := public(s.cours.genre)
	for x: Dictionary in l:
		x.points = 0 if x.sorti or int(x.place) > BAREME.size() else BAREME[int(x.place) - 1]
		if x.id == MOI:
			s.places[int(s.etape)] = 0 if x.sorti else int(x.place)
		if x.points > 0:
			if not s.points.has(x.id):
				s.points[x.id] = {}
			s.points[x.id][g] = int(s.points[x.id].get(g, 0)) + int(x.points)


func _fermer() -> void:
	s.etape = int(s.etape) + 1
	s.cours = {}
	s.derniere.derniere = true           # après elle, le calendrier et non la manche suivante


func _manche(l: Array, numero: int, manches: int, derniere: bool) -> void:
	var c: Dictionary = s.cours
	var lignes := []
	var tete := float(l[0].valeur)
	var seuil: int = {"slalom": QUALIFIES, "geant": QUALIFIES, "course": 32}.get(c.genre, INSCRITS)
	for x: Dictionary in l:
		var q := _qui(x.id)
		lignes.append({"nom": q.nom, "pays": q.pays, "dossard": int(c.dossards[x.id]), "moi": x.id == MOI, "valeur": x.valeur,
			"ecart": 0.0 if x.sorti else snappedf(absf(float(x.valeur) - tete), 0.01), "points": int(x.get("points", 0)), "sorti": x.sorti,
			"elimine": numero == 2 and c.genre in DEUX and float(c.manches[0][x.id]) > 0.0 and not x.id in c.admis})
	s.derniere = {"genre": public(c.genre), "lieu": c.lieu, "numero": numero, "manches": manches,
		"unite": "points" if c.genre in ["freeride", "sauts"] else "temps", "sur": 200 if CALENDRIER[int(s.etape)][3] == "big_air" else 100, "lignes": lignes, "derniere": derniere,
		"repeche": not derniere and l.any(func(x: Dictionary) -> bool: return x.id == MOI and not x.sorti and int(x.place) > seuil)}


## Le concours classe dix finalistes ; ceux qui n'y étaient pas suivent, selon leur niveau.
func _noter_sauts(v: float, classe: Array) -> void:
	var l := []
	var vus := {}
	for x: Dictionary in classe:
		var id: String = MOI if x.moi else x.id
		vus[id] = true
		l.append({"id": id, "valeur": float(x.v), "sorti": bool(x.get("abandon", false)), "place": int(x.place)})
	var reste := []
	for id: String in s.cours.manches[0]:
		if not vus.has(id):
			reste.append({"id": id, "valeur": minf(float(s.cours.manches[0][id]), float(l[-1].valeur) if l else 100.0), "sorti": false})
	reste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.valeur > b.valeur)
	for x: Dictionary in reste:
		x.place = l.size() + 1
		l.append(x)
	if v < 0.0:
		l.append({"id": MOI, "valeur": 0.0, "sorti": true, "place": l.size() + 1})
	_finir_etape(l, 0)


# ---------------------------------------------------------------- skicross

func _vers_tableau(l: Array) -> void:
	var c: Dictionary = s.cours
	var ids: Array = l.slice(0, 32).map(func(x: Dictionary) -> String: return x.id)
	c.hors = l.slice(32).map(func(x: Dictionary) -> String: return x.id)
	if MOI in c.hors and l.any(func(x: Dictionary) -> bool: return x.id == MOI and not x.sorti):
		c.hors[c.hors.find(MOI)] = ids[31]      # de même au skicross : il prend la dernière place
		ids[31] = MOI
	var series := []
	for g: Array in SERIES:
		series.append(g.map(func(i: int) -> String: return ids[i]))
	s.tableau = {"tour": 0, "serie": 0, "dossards": c.dossards, "series": [series], "rangs": [], "tetes": ids}
	_manche(l, 1, 1, false)
	c.tour = 1
	if not _ma_serie():
		_simuler_fin()


func _ma_serie() -> bool:
	var t: Dictionary = s.tableau
	var k := (t.series as Array).size() - 1
	for i in (t.series[k] as Array).size():
		if MOI in t.series[k][i]:
			t.serie = i
			return true
	return false


## L'ordre d'arrivée de la série du joueur, puis celui des autres séries du même tour.
func _noter_serie(classe: Array) -> void:
	var t: Dictionary = s.tableau
	var k := (t.series as Array).size() - 1
	var moi: Array = classe.map(func(x: Dictionary) -> String: return MOI if x.moi else x.id)
	if moi.is_empty():                      # il a quitté : dernier de sa série
		moi = _courir((t.series[k][int(t.serie)] as Array).filter(func(id: String) -> bool: return id != MOI), k + 1) + [MOI]
	_clore_tour(moi)
	s.vue = "tableau"
	if (t.rangs as Array).size() == TOURS.size():
		_finir_tableau()
	elif not _ma_serie():
		_simuler_fin()
	else:
		s.cours.tour = int(s.cours.tour) + 1


func _clore_tour(moi: Array) -> void:
	var t: Dictionary = s.tableau
	var k := (t.series as Array).size() - 1
	var rangs := []
	for i in (t.series[k] as Array).size():
		rangs.append(moi if moi and i == int(t.serie) else _courir(t.series[k][i], k + 1))
	t.rangs.append(rangs)
	t.tour = mini(k + 1, 3)
	if k == 3:
		return
	var suite := []
	if k == 2:                              # les deux premiers en grande finale, les autres en petite
		suite = [rangs[0].slice(0, 2) + rangs[1].slice(0, 2), rangs[0].slice(2) + rangs[1].slice(2)]
	else:
		for i in rangs.size() / 2:
			suite.append(rangs[i * 2].slice(0, 2) + rangs[i * 2 + 1].slice(0, 2))
	for l: Array in suite:                  # le mieux qualifié choisit son couloir
		l.sort_custom(func(a: String, b: String) -> bool: return t.tetes.find(a) < t.tetes.find(b))
	t.series.append(suite)


## Une série sans le joueur : niveau, forme du jour, et la mêlée.
func _courir(ids: Array, tour: int) -> Array:
	var n := {}
	for id: String in ids:
		var h := _hasard([s.saison, s.etape, id, tour, "serie"])
		n[id] = _jour(id, "course", tour) + h.randfn(0.0, 0.5) - 5.0 * float(h.randf() < 0.06)
	var l := ids.duplicate()
	l.sort_custom(func(a: String, b: String) -> bool: return n[a] > n[b])
	return l


func _simuler_fin() -> void:
	while (s.tableau.rangs as Array).size() < TOURS.size():
		_clore_tour([])
	_finir_tableau()


## Places de l'étape : les finales, puis chacun selon le tour atteint, son rang et sa qualification.
func _finir_tableau() -> void:
	var t: Dictionary = s.tableau
	var ordre: Array = t.rangs[3][0] + t.rangs[3][1]
	for k: int in [1, 0]:
		for r in [2, 3]:
			var l: Array = t.rangs[k].map(func(x: Array) -> String: return x[r])
			l.sort_custom(func(a: String, b: String) -> bool: return t.tetes.find(a) < t.tetes.find(b))
			ordre += l
	ordre += s.cours.hors
	t.tour = 3
	var l := []
	for i in ordre.size():
		l.append({"id": ordre[i], "sorti": float(s.cours.manches[0].get(ordre[i], -1.0)) < 0.0 and ordre[i] in s.cours.hors, "place": i + 1})
	_compter(l)
	_fermer()


# ---------------------------------------------------------------- classements

## Le nom que lit le joueur : la course à plusieurs est ici un skicross.
static func public(genre: String) -> String:
	return "skicross" if genre == "course" else genre


static func _qui(id: String) -> Dictionary:
	return Identites.joueur() if id == MOI else Identites.fiche(id)


## [{id, nom, pays, moi, points}], du premier au dernier ; `genre` vide : le général.
func _lignes(genre: String) -> Array:
	var l := []
	var pts: Dictionary = s.get("points", {})
	for id: String in pts:
		var n := 0
		for g: String in pts[id]:
			n += int(pts[id][g]) if genre in ["", g] else 0
		if n > 0:
			l.append({"id": id, "nom": _qui(id).nom, "pays": _qui(id).pays, "moi": id == MOI, "points": n})
	if l and not l.any(func(x: Dictionary) -> bool: return x.moi):
		var j := Identites.joueur()
		l.append({"id": MOI, "nom": j.nom, "pays": j.pays, "moi": true, "points": 0})
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.points > b.points if a.points != b.points else (a.moi or not b.moi and a.id < b.id))
	return l
