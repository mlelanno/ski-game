extends "res://tests/v4_depart.gd"
## Le Grand Circuit. godot --headless --fixed-fps 60 --path game res://tests/v4_circuit.tscn -- <station> regles|terrain|piste|etape|dur|refaire [dossier d'images]

var ci: Circuit


func _essais(a: PackedStringArray) -> void:
	ci = main.courses.circuit
	match a[1]:
		"regles": _regles()
		"terrain": _terrain(a[0])
		"piste": await _piste(a[0])
		"refaire": await _refaire(a[0], a[2] if a.size() > 2 else "")
		"etape", "dur", "facile", "photo": await _jouer(a[0], a[1], a[2] if a.size() > 2 else "")


func _fausse(genre: String) -> Dictionary:
	return {"genre": genre, "lieu": "Essai", "id": genre + "/Essai", "titre": "", "long": 800.0, "brut": 50.0, "chrono": 55.0, "portes": [], "seuils": [1, 2, 3]}


## Ouvre l'étape `i` comme si elle était de ce genre, sans la courir.
func _etape(i: int, genre: String) -> Dictionary:
	ci.s.etape = i
	ci.s.cours = {}
	var e := _fausse(genre)
	ci._ouvrir(e)
	ci.engager(e)
	return e


func _relire() -> void:                 # comme après avoir quitté le jeu
	ci.s = JSON.parse_string(JSON.stringify(ci.s))


func _regles() -> void:
	Save.settings.difficulte_courses = 1
	ci.commencer()
	check(Circuit.BAREME.size() == 30 and Circuit.BAREME[0] == 100 and Circuit.BAREME[14] == 16 and Circuit.BAREME[15] == 15 and Circuit.BAREME[29] == 1, "barème : 100 au premier, 1 au trentième")

	# big air : les médailles de la fiche sont les totaux que le concours donnera aux trois premiers rivaux
	for d in 3:
		Save.settings.difficulte_courses = d
		var b := _etape(9, "sauts")
		var k := Concours.new(main, b)
		k.big = true
		k._tirer()
		var t := k._rivaux.map(func(x: Dictionary) -> int: return k.total(x.passages))
		t.sort()
		t.reverse()
		check(Circuit.CALENDRIER[9][3] == "big_air" and range(3).all(func(i: int) -> bool: return int(b.seuils[i]) == t[i]), "big air, difficulté %d : médailles %s, totaux des rivaux %s" % [d, b.seuils, t.slice(0, 3)])
	Save.settings.difficulte_courses = 1
	ci.s = {}
	ci.commencer()

	# deux manches
	var e := _etape(1, "slalom")
	var l: Array = e.adversaires
	check(ci.s.cours.gens.size() == Circuit.INSCRITS - 1, "36 engagés, joueur compris")
	var portes := {}
	for id: String in ci.s.cours.dossards:
		portes[int(ci.s.cours.dossards[id])] = true
	check(portes.size() == Circuit.INSCRITS, "aucun dossard en double")
	var egal := float(l[9].v)
	ci._noter(egal, [])
	var m := ci.manche()
	var pareils: Array = ci._classer(0).filter(func(x: Dictionary) -> bool: return is_equal_approx(x.valeur, egal))
	check(pareils.size() >= 2 and pareils.all(func(x: Dictionary) -> bool: return x.place == pareils[0].place), "égalité : même place")
	check(m.numero == 1 and not m.derniere and m.lignes.all(func(x: Dictionary) -> bool: return x.points == 0), "première manche : pas encore de points")
	check((ci.s.cours.admis as Array).size() >= 28 and (ci.s.cours.admis as Array).size() <= 31, "%d admis en seconde manche" % ci.s.cours.admis.size())
	var temoin := JSON.stringify(ci.s.cours.manches[0])
	_relire()
	check(JSON.stringify(ci.s.cours.manches[0]) == temoin, "sauvegarde relue entre deux manches")
	e = _fausse("slalom")
	ci.engager(e)
	var premiere: Dictionary = ci.s.cours.manches[0]
	check(e.adversaires.size() > 0 and e.adversaires.all(func(x: Dictionary) -> bool: return float(premiere[x.id]) >= float(premiere["moi"])), "ordre inverse : seuls les moins bien classés sont déjà passés (%d)" % e.adversaires.size())
	var tirage := JSON.stringify(ci.s.cours.manches[1])
	var but := float(e.adversaires[0].v)
	ci._noter(but - 0.01, [])
	m = ci.manche()
	var moi: Dictionary = m.lignes.filter(func(x: Dictionary) -> bool: return x.moi)[0]
	check(absf(moi.valeur - egal - but + 0.01) < 0.011, "temps additionnés")
	var rg: int = m.lignes.find(moi)
	var apres: Array = m.lignes.slice(rg + 1).map(func(x: Dictionary) -> String: return x.nom)
	check(e.adversaires.all(func(x: Dictionary) -> bool: return x.nom in apres), "battre le temps annoncé, c'est passer devant tous ceux déjà passés")
	check(m.derniere and int(moi.points) == (Circuit.BAREME[int(ci.s.places[1]) - 1]), "points de la place : %de, %d" % [ci.s.places[1], moi.points])
	check(int(ci.s.etape) == 2 and ci.peut_refaire(), "étape rangée, seconde chance offerte")

	# seconde chance
	for k: String in ci.s.avant:
		ci.s[k] = ci.s.avant[k]
	ci.s.avant = {}
	ci.s.cours.refait = true
	check(int(ci.s.etape) == 1 and not ci.s.points.has("moi"), "refaire : l'état d'avant revient")
	_relire()
	e = _fausse("slalom")
	ci.engager(e)
	check(_nombres(ci.s.cours.manches[1]) == _nombres(JSON.parse_string(tirage)), "refaire ne retire pas les temps des autres")
	ci._noter(-1.0, [])
	check(not ci.peut_refaire(), "une seule fois par étape")
	moi = ci.manche().lignes.filter(func(x: Dictionary) -> bool: return x.moi)[0]
	check(moi.sorti and moi.points == 0 and int(ci.s.places[1]) == 0, "abandon ou disqualification : sorti, 0 point")

	# sorti dès la première manche : l'étape se finit sans lui
	e = _etape(2, "geant")
	ci._noter(-1.0, [])
	check(ci.manche().derniere and int(ci.s.etape) == 3 and ci.manche().lignes[0].points == 100, "sorti en première manche : les autres finissent")
	ci.s.difficulte = 2
	check(not ci.peut_refaire(), "pas de seconde chance au plus difficile")
	ci.s.difficulte = 1

	_skicross(true)
	_skicross(false)
	e = _etape(1, "slalom")
	ci._noter(300.0, [])
	check("moi" in ci.s.cours.admis and ci.manche().repeche and not ci.manche().derniere, "arrivé dernier : repêché en seconde manche")
	e = _etape(3, "course")
	ci._noter(300.0, [])
	check(ci.s.tableau.tetes[31] == "moi" and ci.s.tableau.tetes.size() == 32 and ci.s.cours.hors.size() == 4 and not "moi" in ci.s.cours.hors, "dernier au chrono : repêché dans le tableau")
	e = _etape(5, "course")
	ci._noter(-1.0, [])
	check(int(ci.s.etape) == 6 and ci.manche().derniere and int(ci.s.places[5]) == 0, "non qualifié au skicross : étape finie, retour au calendrier")
	check(ci.tableau().tours[3].series[0].finie, "le tableau se joue sans lui")

	# freeride et parc
	e = _etape(6, "freeride")
	ci._noter(99.0, [])
	check(int(ci.s.places[6]) == 1, "freeride : la meilleure note gagne")
	e = _etape(7, "sauts")
	var classe := [{"id": "", "moi": true, "v": 90.0, "place": 1}]
	for x: Dictionary in e.adversaires:
		classe.append({"id": x.id, "moi": false, "v": 50.0, "place": 2})
	ci._noter(90.0, classe)
	check(int(ci.s.places[7]) == 1 and ci.manche().lignes.size() == Circuit.INSCRITS, "concours : tableau repris, tous classés")

	# saison
	var n := 0
	while not ci.finie():
		var i := int(ci.s.etape)
		e = _etape(i, "descente")
		ci._noter(float(e.adversaires[2].v), [])
		n += 1
	var etat := ci.etat()
	check(etat.finie and etat.etapes.size() == Circuit.CALENDRIER.size() and etat.etapes.all(func(x: Dictionary) -> bool: return x.faite), "saison finie")
	var g: Array = etat.general
	check(range(g.size() - 1).all(func(i: int) -> bool: return g[i].points >= g[i + 1].points), "général trié : %s %d, %s %d" % [g[0].nom, g[0].points, g[1].nom, g[1].points])
	var somme := 0
	for d: String in etat.disciplines:
		for x: Dictionary in etat.disciplines[d]:
			somme += int(x.points)
	check(somme == g.reduce(func(t: int, x: Dictionary) -> int: return t + int(x.points), 0), "le général est la somme des disciplines")
	ci.commencer()
	check(int(ci.s.saison) == 2 and ci.s.points.is_empty(), "nouvelle saison à zéro")
	ci.abandonner()
	check(not ci.etat().en_cours, "saison abandonnée")


static func _nombres(d: Dictionary) -> String:
	var l := d.keys()
	l.sort()
	return str(l.map(func(k: String) -> String: return "%s %.2f" % [k, float(d[k])]))


## Un tableau complet : gagné de bout en bout, ou perdu en huitième.
func _skicross(gagne: bool) -> void:
	var i := 3 if gagne else 4
	var e := _etape(i, "course")
	check(e.genre == "descente", "skicross : qualification contre la montre")
	ci._noter(float(e.adversaires[4].v), [])
	var t := ci.tableau()
	check(t.tours[0].series.size() == 8 and t.tours[0].series.all(func(x: Dictionary) -> bool: return x.coureurs.size() == 4 and not x.coureurs.any(func(c: Dictionary) -> bool: return c.is_empty())), "32 qualifiés en huit séries")
	var tours := 0
	while int(ci.s.etape) == i and tours < 5:
		_relire()
		e = _fausse("course")
		ci.engager(e)
		check(e.adversaires.size() == 3, "tour %d : trois adversaires" % (tours + 1))
		var teintes: Array = e.adversaires.map(func(x: Dictionary) -> String: return x.couleur) + [e.couleur]
		teintes.sort()
		check(teintes == ["1f9a4a", "2456c8", "d0202a", "f2c414"], "quatre couleurs différentes")
		var classe: Array = e.adversaires.map(func(x: Dictionary) -> Dictionary: return {"id": x.id, "moi": false})
		classe.insert(0 if gagne else 3, {"id": "", "moi": true})
		ci._noter(1.0 if gagne else 4.0, classe)
		tours += 1
	t = ci.tableau()
	check(tours == (4 if gagne else 1), "%d série(s) courue(s)" % tours)
	check(t.tours.all(func(x: Dictionary) -> bool: return x.series.all(func(y: Dictionary) -> bool: return y.finie)), "tableau complet jusqu'aux finales")
	check(t.tours.slice(0, 3).all(func(x: Dictionary) -> bool: return x.series.all(func(y: Dictionary) -> bool: return y.coureurs.filter(func(c: Dictionary) -> bool: return c.qualifie).size() == 2)), "deux passent dans chaque série")
	var p := int(ci.s.places[i])
	check(p == 1 if gagne else p > 24 and p <= 32, "place au skicross : %d" % p)


## L'étape prévue dans cette station : le terrain convient-il, et combien de temps dure-t-elle ?
func _terrain(station: String) -> void:
	for i in Circuit.CALENDRIER.size():
		var c: Array = Circuit.CALENDRIER[i]
		if c[0] != station:
			continue
		var e := main.courses.pour_circuit(c[1], c[2], c[3])
		check(not e.is_empty(), "étape %d, %s %s : terrain trouvé" % [i + 1, station, c[1]])
		if e:
			var s: float = e.chrono if e.has("chrono") else float(e.brut)
			print("      %s « %s », %d m, %d m de chute (%d %%), %d portes, base %.1f" % [e.genre, e.lieu, e.long, e.chute, 100.0 * e.chute / e.long, e.portes.size(), s])
			if c[1] in ["slalom", "geant", "course"]:
				check(s >= 30.0 and s <= 75.0, "durée jouable")


## En vrai : partir, abandonner, recommencer, finir, dans la station de l'essai.
func _piste(station: String) -> void:
	Save.settings.difficulte_courses = 1
	Save.settings.presentation_tele = false
	var co := main.courses
	var vus := []
	ci.ecran.connect(func(n: String) -> void: vus.append(n))
	for i in Circuit.CALENDRIER.size():
		if Circuit.CALENDRIER[i][0] != station:
			continue
		ci.commencer()
		ci.s.etape = i
		ci.partir()
		await wait(0.3)
		check(ci.en_piste and (co.phase == Courses.Phase.PRET or co.concours != null) and co.epreuve.has("circuit"), "%s : manche lancée, « %s »" % [station, co.epreuve.get("titre", "")])
		co.lancer(co.epreuve)
		await wait(0.3)
		check(ci.en_piste and ci.s.cours.refait, "recommencer consomme la seconde chance")
		co.lancer(co.epreuve)
		await wait(0.2)
		check(ci.en_piste and int(ci.s.etape) == i, "second recommencer refusé, la manche continue")
		if co.epreuve.genre == "sauts":
			co.arreter()
		else:
			await wait(6.0)
			check(co.phase == Courses.Phase.COURSE, "la manche est partie")
			for g: Dictionary in co.epreuve.portes:        # posé juste avant chaque porte, il la passe
				var o := Vector2(g.p.x, g.p.z) - (g.dir as Vector2) * 1.5
				main.skier.place(o.x, o.y, Vector3(g.dir.x, 0, g.dir.y))
				main.skier.vel = Vector3(g.dir.x, 0, g.dir.y) * 9.0
				co._avant = main.skier.pos
				await wait(0.35)
				if co.phase == Courses.Phase.LIBRE:
					break
			check(co.phase == Courses.Phase.LIBRE and not ci.en_piste, "arrivée notée")
		await wait(3.2)
		check(vus.size() > 0, "écran demandé : %s" % str(vus))
		var m := ci.manche()
		check(m.lignes.size() >= 30, "%d classés, premier : %s %s" % [m.lignes.size(), m.lignes[0].nom, m.lignes[0].valeur])
		vus.clear()
		if m.derniere:
			continue
		ci.partir()                                  # la suite : seconde manche ou huitième, puis on quitte
		await wait(1.0)
		check(ci.en_piste, "suite lancée, « %s », %d adversaires" % [co.epreuve.get("titre", ""), co.epreuve.adversaires.size()])
		co.arreter()
		await wait(0.3)
		check(not ci.en_piste and vus.size() > 0, "quitter compte comme un abandon, l'écran suit")


# ---------------------------------------------------------------- une étape courue pour de bon

const CASE := Vector2i(640, 360)
const FIGURES := {"petit": [0.0, 1.0, 1.4], "moyen": [1.0, 0.0, 1.15], "grand": [0.0, 1.0, 2.0]}      ## salto, vrille, durée de la touche (s)
var _tenues := {}
var _planche_: Image
var _cases := 0
var _dossier := ""
var _aides := 0
var _arret := 0.0


## Toute l'étape au pilote, du générique au classement : il skie, rien n'est noté à sa place.
## `dur` : au plus difficile, il laisse une porte de côté. `facile` : pour aller loin au tableau.
## `photo` : le temps du meilleur est collé au sien, pour voir une arrivée au centième.
var _raison := ""
var _photo := false
var _sortir := false                 ## le pilote passe à côté de l'arrivée, puis descend
var _gene := 0.0                     ## ce qu'il y a d'obstacles devant, en freeride


func _jouer(station: String, mode: String, dossier: String) -> void:
	var dur := mode == "dur"
	_photo = mode == "photo"
	_dossier = dossier if DisplayServer.get_name() != "headless" else ""
	Save.settings.difficulte_courses = {"dur": 2, "etape": 1}.get(mode, 0)
	Save.settings.presentation_tele = true
	var co := main.courses
	var i := Circuit.CALENDRIER.find_custom(func(c: Array) -> bool: return c[0] == station)
	ci.commencer()
	ci.s.etape = i
	ci.partir()
	var n := 0
	while n < 6:
		n += 1
		var nom := "%s_%s%d" % [station, "" if mode == "etape" else mode + "_", n]
		var fini: bool = await _sauter(nom) if Circuit.CALENDRIER[i][1] == "sauts" else await _conduire(nom, dur)
		check(fini, "manche %d : arrivée, puis l'écran des résultats" % n)
		if not fini:
			break
		await _ecran("%s_%s%d_ecran" % [station, "" if mode == "etape" else mode + "_", n])
		if int(ci.s.etape) != i:
			break
		if not _continuer():
			check(false, "bouton Continuer")
			break
	check(int(ci.s.etape) == i + 1, "étape terminée en %d manche(s), place %d, %d aide(s) au pilote" % [n, int(ci.s.places[i]), _aides])
	check(int(ci.s.places[i]) > 0 or dur, "le joueur est classé")
	for l: Dictionary in ci.manche().lignes.slice(0, 5):
		print("      %s %s, %d points" % [l.nom, l.valeur, l.points])
	if _continuer():
		await _ecran(station + "_saison")
	check(ci.etat().general.size() >= 25, "général à jour : %s" % str(ci.etat().general[0]))


## Freeride : il passe trop bas, « Refaire la manche », puis la manche est jouée jusqu'au classement.
func _refaire(station: String, dossier: String) -> void:
	_dossier = dossier if DisplayServer.get_name() != "headless" else ""
	Save.settings.difficulte_courses = 1
	Save.settings.presentation_tele = true
	var co := main.courses
	var i := Circuit.CALENDRIER.find_custom(func(c: Array) -> bool: return c[0] == station)
	ci.commencer()
	ci.s.etape = i
	ci.partir()
	_sortir = true
	var bas: float = co.epreuve.arrivee.y
	check(await _conduire(station + "_sorti", false) and main.skier.pos.y < bas - 55.0, "sorti %.0f m sous l'arrivée, puis l'écran" % (bas - main.skier.pos.y))
	_sortir = false
	await _ecran(station + "_sorti_ecran")
	check(int(ci.s.etape) == i + 1 and int(ci.s.places[i]) == 0, "hors course")
	await _cliquer("Refaire la manche")
	check(not main.ui_open() or co.phase == Courses.Phase.PRET, "clic sur Refaire la manche")
	var e := co.epreuve
	check(ci.en_piste and int(ci.s.etape) == i and co.phase == Courses.Phase.PRET, "la manche est relancée")
	check(not e.is_empty() and Vector2(main.skier.pos.x, main.skier.pos.z).distance_to(e.depart) < 12.0 and main.skier.speed() < 0.5 and main.skier.fall_timer <= 0.0, "debout au départ, à l'arrêt")
	check(co.temps == 0.0 and co.note.chutes == 0 and co.note.metres == 0.0 and co.porte == 0, "chrono et note à zéro")
	check(is_instance_valid(co.stade) and not co.stade.is_queued_for_deletion(), "stade remonté")
	check(await _conduire(station + "_refaite", false), "deuxième essai : arrivée, puis l'écran")
	await _ecran(station + "_refaite_ecran")
	check(int(ci.s.etape) == i + 1 and int(ci.s.places[i]) > 0, "classé %d" % int(ci.s.places[i]))
	check(not _bouton("Refaire la manche"), "une seule fois")
	check(_bouton("Continuer"), "bouton Continuer")
	await _ecran(station + "_refaite_saison")


func _continuer() -> bool:
	return _bouton("Continuer")


## Un vrai clic au milieu du bouton.
func _cliquer(texte: String) -> void:
	for b: Button in main.find_children("*", "Button", true, false):
		if b.text.strip_edges() == texte and b.is_visible_in_tree():
			for bas: bool in [true, false]:
				var clic := InputEventMouseButton.new()
				clic.button_index = MOUSE_BUTTON_LEFT
				clic.pressed = bas
				clic.position = b.get_global_transform_with_canvas() * (b.size * 0.5)
				get_viewport().push_input(clic, true)
				await wait(0.1)
			await wait(0.4)
			return


func _bouton(texte: String) -> bool:
	for b: Button in main.find_children("*", "Button", true, false):
		if b.text.strip_edges() == texte and b.is_visible_in_tree():
			b.pressed.emit()
			return true
	return false


func _conduire(nom: String, dur: bool) -> bool:
	var co := main.courses
	_planche_ = Image.create_empty(CASE.x * 4, CASE.y * 4, false, Image.FORMAT_RGB8)
	_cases = 0
	_arret = 0.0
	var t := 0.0
	var passe := false
	var reste := [-0.2, 0.3, 0.8, 1.6, 3.0]
	var toutes := 12.0
	var arrivee := -1.0
	var vu := {}
	var abri := 0.0
	var proche := INF
	var public := INF
	var chocs := 0
	var contact := false
	var chutes := 0
	var bas := false
	var mots := {}
	if not main.skier.crashed.is_connected(_tombe):
		main.skier.crashed.connect(_tombe)
	var attente := 0.0
	while t < 260.0:
		await get_tree().process_frame
		var dt := 1.0 / 60.0
		t += dt
		if main.ui_open() and co.phase == Courses.Phase.PRET and not passe and t > 1.0:      # la présentation se passe d'une touche
			passe = true
			await key(KEY_ENTER)
			await wait(0.3)
			check(not main.ui_open(), "présentation passée d'une touche")
		if co.phase == Courses.Phase.PRET:
			attente += dt
			main.controls.tuck = 0.0
			main.controls.steer = 0.0
			main.controls.brake = 0.0
			if reste and not main.ui_open() and -co.compte >= reste[0]:
				reste.pop_front()
				await _case()
		elif co.phase == Courses.Phase.COURSE:
			if co.depuis < 0.15:
				main.controls.tuck = 0.0
			else:
				_piloter(dur)
				if _photo and co.epreuve.adversaires and co.porte >= co.epreuve.portes.size() - 1:
					co.epreuve.adversaires[0].v = co.temps + 0.05
			if reste and co.depuis >= reste[0]:
				reste.pop_front()
				await _case()
			elif co.temps > toutes:
				toutes += 12.0
				await _case()
			if co.mot and not mots.has(co.mot):
				mots[co.mot] = true
			if main.skier.fall_timer > 0.0 and not bas:
				chutes += 1
				print("        chute à %.1f s, %d km/h, porte %d : %s" % [co.temps, roundi(main.skier.speed() * 3.6), co.porte, _raison])
			bas = main.skier.fall_timer > 0.0
			var d := INF
			for r: Dictionary in co.rivaux:
				d = minf(d, main.skier.pos.distance_to(r.pnj.s.pos))
			proche = minf(proche, d)
			for p: Pnj in main.world.foule._pnjs:
				public = minf(public, main.skier.pos.distance_to(p.s.pos))
			if d < 1.1 and not contact:
				chocs += 1
				if not vu.has("choc"):
					vu.choc = true
					await _case()
			contact = d < 1.3
			if co._abrite(main.skier.pos, main.skier.vel, null):
				abri += dt
				if not vu.has("abri") and abri > 0.3:
					vu.abri = true
					await _case()
			for l: Control in main.find_children("*", "Control", true, false):
				if l is Direct and l._inter and not mots.has(l._inter[0]):
					mots[l._inter[0]] = true
					if "Intermédiaire" in l._inter[0]:
						await _case()
		elif co.phase == Courses.Phase.LIBRE:
			_touches(0.0, 0.0, 1.0, false, false)
			if arrivee < 0.0:
				arrivee = t
				for l: Control in main.find_children("*", "Control", true, false):
					if l is Direct:
						mots["bandeau : " + str(l._textes() if l._fin else [])] = true
				await _case()
			elif _cases < 16 and t - arrivee > 1.0 and not vu.has("arret"):
				vu.arret = true
				await _case()
			if main.ui_open():
				break
			if t - arrivee > 10.0:
				break
	_touches(0.0, 0.0, 0.0, false, false)
	print("      %s « %s » : %.2f s, place en piste %d, %d manquées, %d chute(s), %d contact(s), au plus près %.2f m, public à %.0f m, aspiré %.1f s, %.1f s avant le signal, %.1f s jusqu'à l'écran" % [nom, co.epreuve.get("titre", "sorti"), co.temps, co.rang() if co.epreuve else 0, co.manquees, chutes, chocs, proche, public, abri, attente, t - arrivee])
	print("        ", " | ".join(mots.keys()))
	if _dossier:
		_planche_.save_png("%s/%s.png" % [_dossier, nom])
	return main.ui_open() and arrivee > 0.0


func _piloter(dur: bool) -> void:
	var co := main.courses
	var e := co.epreuve
	var s := main.skier
	_arret = _arret + 1.0 / 60.0 if s.speed() < 1.5 else 0.0
	if _arret > 8.0:                     # coincé là où un joueur contournerait : aide comptée
		var a: Vector2 = e.ligne[mini(co._k, e.ligne.size() - 2)]
		var b: Vector2 = e.ligne[mini(co._k, e.ligne.size() - 2) + 1]
		s.place(a.x, a.y, Vector3(b.x - a.x, 0, b.y - a.y))
		_arret = 0.0
		_aides += 1
	var but: Vector2 = e.ligne[mini(co._k + 2, e.ligne.size() - 1)]
	if co.porte < e.portes.size():
		var g: Dictionary = e.portes[co.porte]
		if e.genre in Circuit.DEUX or Vector2(g.p.x - s.pos.x, g.p.z - s.pos.z).length() < 70.0 or co._k + 2 >= e.ligne.size():
			but = Vector2(g.p.x, g.p.z) + g.dir * 3.0
			if dur and co.porte == 3:
				but += (g.dir as Vector2).orthogonal() * (float(g.demi) + 5.0)
	var d := but - Vector2(s.pos.x, s.pos.z)
	if _sortir:
		var g: Dictionary = e.portes[-1]
		var q := Vector2(s.pos.x - g.p.x, s.pos.z - g.p.z)
		var st := main.world.station
		if q.dot(g.dir) < 0.0 and q.length() < 400.0:      # au large de la ligne, du côté le plus bas
			var c: Vector2 = (g.dir as Vector2).orthogonal() * 125.0
			var l := Vector2(g.p.x, g.p.z)
			if st.height_at(l.x - c.x, l.y - c.y) < st.height_at(l.x + c.x, l.y + c.y):
				c = -c
			d = c + g.dir * 20.0 - q
		elif q.dot(g.dir) >= 0.0:
			var n := st.normal_at(s.pos.x, s.pos.z, 25.0)
			d = Vector2(n.x, n.z).normalized() * 50.0 + g.dir * 5.0
	if e.genre == "freeride":
		d = _contourner(d)
	var ecart := wrapf(s.yaw - atan2(-d.x, -d.y), -PI, PI)
	var v: float = {"slalom": 12.0, "geant": 16.0, "freeride": 13.0 if _gene < 1.5 else 8.0}.get(e.genre, 29.0)
	main.controls.steer = clampf(ecart * 2.5, -1.0, 1.0)
	main.controls.tuck = 1.0 if (absf(ecart) < 0.4 or co.depuis < 1.5) and s.speed() < v else 0.0
	main.controls.brake = 1.0 if s.speed() > v + 2.0 or absf(ecart) > 1.3 and s.speed() > 8.0 else 0.0
	if e.genre == "freeride":            # un petit saut toutes les dix secondes, une main sur les skis
		var k := fmod(co.temps, 10.0)
		var c := main.controls
		if s.airborne and s.figure_air.vrai or k > 8.0 and k < 8.7 and s.speed() > 7.0 and s.speed() < 17.0 and _gene < 2.5:
			_touches(0.0, 0.0, 0.0, not s.airborne, s.airborne and s.air_time > 0.08 and s.air_time < 0.45)
		else:
			_touches(c.steer if absf(ecart) > 0.06 else 0.0, c.tuck, c.brake, false, false)


## Comme un joueur qui regarde devant lui : le cap le plus proche du but sans rocher, roche nue ni montée.
func _contourner(d: Vector2) -> Vector2:
	var p := Vector2(main.skier.pos.x, main.skier.pos.z)
	var st := main.world.station
	var sol := st.height_at(p.x, p.y)
	var pire := INF
	var cap := d
	for i in range(-10, 11):
		var u := d.normalized().rotated(i * 0.2)
		var cout := absf(i) * 0.3 + absf(wrapf(atan2(-u.x, -u.y) - main.skier.yaw, -PI, PI)) * 0.8
		for m in [3.0, 6.0, 9.0, 12.0, 15.0, 19.0, 23.0, 28.0, 35.0]:
			var q: Vector2 = p + u * m
			var poids: float = 1.5 - m / 35.0
			cout += main.world.snow.rock_at(q.x, q.y) * 8.0 * poids
			cout += maxf(st.height_at(q.x, q.y) - sol, 0.0) * 0.5 * poids
			for x in main.skier.solids.near(q.x, q.y, 3.0):
				if x.center.distance_to(q) < x.half.length() + 2.2:
					cout += 6.0 * poids
		if cout < pire:
			pire = cout
			cap = u
	_gene = pire
	return cap


# ---------------------------------------------------------------- concours de sauts

## Des touches enfoncées, lues comme celles du joueur.
func _touches(steer: float, tuck: float, brake: float, saut: bool, main_au_ski: bool) -> void:
	for x: Array in [[KEY_A, steer < -0.1], [KEY_D, steer > 0.1], [KEY_W, tuck > 0.5], [KEY_S, brake > 0.5], [KEY_SPACE, saut]]:
		if _tenues.get(x[0], false) != x[1]:
			_tenues[x[0]] = x[1]
			press(x[0], x[1])
	if _tenues.get("souris", false) != main_au_ski:
		_tenues["souris"] = main_au_ski
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = main_au_ski
		Input.parse_input_event(b)
	Input.flush_buffered_events()
	main.controls.lire()


## Un concours entier : les trois passages, les notes, les rivaux. Le classement vient du jeu.
func _sauter(nom: String) -> bool:
	var co := main.courses
	var s := main.skier
	_planche_ = Image.create_empty(CASE.x * 4, CASE.y * 4, false, Image.FORMAT_RGB8)
	_cases = 0
	var vu := {}
	var t := 0.0
	var chutes := [0]
	var totaux := []
	s.crashed.connect(func(r: String) -> void:
		chutes[0] += 1
		print("        chute : ", r))
	while t < 400.0:
		await get_tree().process_frame
		t += 1.0 / 60.0
		if co.concours == null:
			_touches(0.0, 0.0, 0.0, false, false)
			if totaux and main.ui_open():
				break
			continue
		var c: Concours = co.concours
		var cle := "%d %d %d" % [c.passage, c.phase, c._rival]
		if c.phase != Concours.Phase.PASSAGE:
			_touches(0.0, 0.0, 0.0, false, false)
		match c.phase:
			Concours.Phase.ATTENTE:
				if c._compte < 1.0 and not vu.has(cle):
					vu[cle] = true
					await _case()
			Concours.Phase.PASSAGE:
				_ligne_de_sauts(c)
				cle += str(c.figures.size())
				if s.airborne and s.air_time > 0.6 and not vu.has(cle):
					vu[cle] = true
					await _case()
			Concours.Phase.NOTES:
				if c._compte < Concours.NOTES - 2.0 and not vu.has(cle):
					vu[cle] = true
					totaux = c.totaux.duplicate()
					print("      passage %d : juges %s, note %d, %s" % [c.passage + 1, c.notes, totaux[-1], ", ".join(c.figures.map(func(f: Dictionary) -> String:
						return "%s (%.1f m, propreté %.2f)" % [f.nom, f.hauteur, f.proprete]))])
					await _case()
					await _ecran("%s_notes%d" % [nom, c.passage + 1])
			Concours.Phase.RIVAUX:
				if c._skieur.airborne and c._skieur.air_time > 0.7 and not vu.has(cle):
					vu[cle] = true
					await _case()
	print("      %s : %.0f s de concours, %d chute(s), notes %s" % [nom, t, chutes[0], totaux])
	if _dossier:
		_planche_.save_png("%s/%s.png" % [_dossier, nom])
	return main.ui_open()


## Élan, appel avant la lèvre, une figure simple, puis les skis à plat.
func _ligne_de_sauts(c: Concours) -> void:
	var s := main.skier
	var ou := -99.0                      # mètres depuis la lèvre du dernier tremplin abordé
	var taille := "petit"
	for x: Dictionary in main.world.parc.sites()[0].modules:
		if x.genre == "tremplin":
			var d := (Vector2(s.pos.x, s.pos.z) - (x.o as Vector2)).dot(x.cap) - float(x.levre)
			if d > -4.0:
				ou = d
				taille = x.taille
	if s.airborne or ou > -1.5 and ou < 0.0:
		var f: Array = [[1.0, 0.0, 0.45], [-1.0, 0.0, 0.45], [0.0, 1.0, 1.4]][c.passage] if c.big else FIGURES[taille]
		var tenue := float(ou > -1.5 and (ou < 0.0 or s.air_time < f[2]))
		_touches(f[1] * tenue, -f[0] * tenue, f[0] * tenue, ou > -4.0 and ou < 0.0, ou > 0.0 and s.air_time > 0.25 and s.figure_air.reste > 0.4
				and (not c.big or c.passage == 2 or absf(s.figure_air.flip) + s.figure_air.moment.length() / Tuning.FIG_INERTIE.x * s.figure_air.reste < TAU))      # le tour assuré, on s'ouvre
		return
	var q := Vector2(s.pos.x, s.pos.z) - (c.e.depart as Vector2)
	var vise := atan2(-c.e.cap.x, -c.e.cap.y) + clampf(q.dot(Vector2(-c.e.cap.y, c.e.cap.x)) * 0.06, -0.35, 0.35)
	var ecart := -wrapf(vise - s.yaw - (PI if s.arriere else 0.0), -PI, PI)
	_touches(ecart if absf(ecart) > 0.1 else 0.0, 1.0, 0.0, ou > -4.0 and ou < 0.0, false)


func _case() -> void:
	if _dossier == "" or _cases >= 16:
		return
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	im.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
	_planche_.blit_rect(im, Rect2i(Vector2i.ZERO, CASE), Vector2i(_cases % 4, _cases / 4) * CASE)
	_cases += 1


func _ecran(nom: String) -> void:
	await wait(0.8)
	if _dossier:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_dossier, nom])


func _tombe(raison: String) -> void:
	var l: Array = main.courses.rivaux.map(func(r: Dictionary) -> String: return "%.1f m à %d km/h" % [r.pnj.s.pos.distance_to(main.skier.pos), roundi(r.pnj.v * 3.6)])
	_raison = "%s ; rivaux : %s" % [raison, ", ".join(l)]
