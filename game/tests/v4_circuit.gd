extends "res://tests/v4_depart.gd"
## Le Grand Circuit. godot --headless --fixed-fps 60 --path game res://tests/v4_circuit.tscn -- <station> regles|terrain|piste

var ci: Circuit


func _essais(a: PackedStringArray) -> void:
	ci = main.courses.circuit
	match a[1]:
		"regles": _regles()
		"terrain": _terrain(a[0])
		"piste": await _piste(a[0])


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
