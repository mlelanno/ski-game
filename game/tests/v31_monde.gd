extends "res://tests/ui_check.gd"
## Carte du monde, effets du matériel, épreuves :
## godot --path game res://tests/v31_monde.tscn -- <station> [dossier de captures]

const TAILLES := [Vector2i(1600, 900), Vector2i(1280, 720)]


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	get_window().size = TAILLES[0]
	Save.settings = Save.DEFAULTS.duplicate(true)
	Save.progress = {"derniere": a[0]}
	GameInput.install()
	seed(3)
	if a.size() > 1:
		_prevues()
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	await wait(0.1)
	while not main.loaded():
		await get_tree().process_frame
	if a.size() > 1:
		await _images(a[1])
	else:
		_departs()
		if OS.get_environment("DEPARTS") == "":
			await _carte(a[0])
			_materiel()
			await _reperes()
			await _epreuves()
	print("MONDE V3.1 %s : %d échec(s)" % [a[0], bad])
	get_tree().quit(1 if bad else 0)


## Stations annoncées mais pas encore construites : la carte se juge pleine.
func _prevues() -> void:
	var texte := FileAccess.get_file_as_string("D:/OpenSkiTour/venv-tmp/v31/stations_prevues.json").trim_prefix("\ufeff")
	var liste: Variant = JSON.parse_string(texte) if texte != "" else []
	var ids := PlanData.ids()
	for s: Dictionary in liste:
		if not s.id in ids:
			s.merge({"name": s.short_name, "region": "", "tagline": "", "order": 100, "facts": {"named": 0, "km": 0.0, "lifts": 0, "top": 0.0, "low": 0.0, "colors": {}}})
			PlanData._briefs[s.id] = s
			PlanData._order.append(s.id)


func _carte(ici: String) -> void:
	print("Carte du monde")
	var ids := PlanData.ids()
	var bons := 0
	for id in ids:
		var b := PlanData.brief(id)
		var d := StationData.read_header(id)
		bons += int(b.has_all(["lat", "lon", "name", "country", "tagline", "facts"]) and is_equal_approx(b.lat, d.lat) and WorldMap.continent(b) in WorldMap.REGIONS)
		var f := PlanData.facts(id)
		var g := PlanData._count(d)
		if f.named != g.named or f.lifts != g.lifts or absf(f.km - g.km) > 0.1:
			bons -= 1
	check(bons == ids.size(), "%d stations sur %d : résumé fidèle à la fiche" % [bons, ids.size()])
	var menu: Menu = main.menu
	var carte := menu._map
	menu.show_page("stations")
	await wait(0.5)
	while carte._world == null:
		await get_tree().process_frame
	check(carte.visible and not carte.free.size.is_zero_approx(), "la carte du monde s'ouvre depuis le menu")
	var total := 0
	for g in carte._groups:
		total += g.ids.size()
	check(total == ids.size(), "les %d stations sont sur la carte, en %d épingles ou groupes" % [total, carte._groups.size()])
	var vues := 0
	for id in ids:
		carte.aim(id)
		while not carte._fly.is_empty():
			carte._fly.time = 0.02
			await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		for g in carte._groups:
			if id in g.ids and g.ids.size() == 1 and carte.free.has_point(g.at):
				vues += 1
	check(vues == ids.size(), "%d stations sur %d : la carte y va et isole leur épingle" % [vues, ids.size()])
	for r in carte.regions():
		carte.show_region(r)
		while not carte._fly.is_empty():
			await get_tree().process_frame
		await wait(0.05)
		var dedans := carte._of(r).filter(func(s: Dictionary) -> bool: return carte.free.has_point(carte._px(s.at))).size()
		check(dedans == carte._of(r).size(), "%s : %d stations à l'écran (cadre %s)" % [r, dedans, carte.free])
	menu._search.text = "suísse"
	menu._filter("suisse")
	check(menu._signs.values().any(func(s: Control) -> bool: return s.visible) and menu._signs.values().any(func(s: Control) -> bool: return not s.visible), "la recherche trouve par pays")
	menu._filter("ZERMATT")
	check(menu._signs.zermatt.visible and menu._signs.values().filter(func(s: Control) -> bool: return s.visible).size() == 1, "la recherche ignore majuscules et accents")
	menu._filter("")
	# Vraie molette, puis vrai clic sur l'épingle d'une autre station.
	var avant := carte._zoom
	_souris(carte.free.get_center(), MOUSE_BUTTON_WHEEL_UP)
	await wait(0.1)
	check(carte._zoom > avant, "la molette zoome")
	var autre: String = ids.filter(func(x: String) -> bool: return x != ici)[0]
	carte.aim(autre)
	while not carte._fly.is_empty():
		await get_tree().process_frame
	await wait(0.1)
	var ou: Vector2 = carte.free.get_center()
	for g in carte._groups:
		if autre in g.ids:
			ou = g.at - Vector2(0, 12)
	_souris(ou, MOUSE_BUTTON_LEFT)
	await wait(0.2)
	check(menu.current == autre and menu._page == "depart", "un clic sur l'épingle choisit %s" % autre)
	menu.select(ici)
	while not main.loaded() or main.world.station.id != ici:
		await get_tree().process_frame
	check(true, "retour à la station de départ")


func _materiel() -> void:
	print("Effets du matériel")
	var skis := SkierGear.articles("ski")
	var bornes := true
	var domines := 0
	for a: Dictionary in skis:
		for f: Dictionary in SkierGear.articles("fixation"):
			for b: Dictionary in SkierGear.articles("baton"):
				var g := GearStats.of({"ski": a.id, "fixation": f.id, "baton": b.id}, false)
				for k: String in GearStats.NOMS:
					bornes = bornes and g.get(k) >= 0.8 and g.get(k) <= 1.2
		var ea := GearStats.effets("ski", a)
		domines += int(skis.any(func(o: Dictionary) -> bool:
			var eo := GearStats.effets("ski", o)
			return o.id != a.id and ea.keys().all(func(k: String) -> bool: return eo[k][0] > ea[k][0] + 0.005)))
		print("    %-26s %s" % [a.id, " ".join(ea.keys().map(func(k: String) -> String: return "%s %.2f" % [k, ea[k][0]]))])
	check(bornes, "tous les ensembles restent à ±20 %")
	check(domines == 0, "aucun ski n'est battu partout par un autre")
	# Même pente dure, même élan, carre à fond : le ski court de slalom tourne plus que le large. En neige molle, le large porte mieux.
	var tours := {}
	var s := main.skier
	var garde := s.gear
	var paire := ["rossignol_hero_st", "faction_studio_1"]
	for id: String in paire:
		tours[id] = 0.0
	var durs := 0
	for n in main.courses.liste().size():
		var l: PackedVector2Array = main.courses.liste()[n].ligne
		var ici := {}
		var dur := true
		for id: String in (paire if n % 2 else [paire[1], paire[0]]):      # le second passe dans la trace du premier
			s.gear = GearStats.of({"ski": id}, false)
			s.place(l[1].x, l[1].y, Vector3(l[2].x - l[1].x, 0, l[2].y - l[1].y))
			s.vel = s.forward() * 6.0
			var c := Skier.Controls.new()
			c.steer = 1.0
			var yaw := s.yaw
			for i in 60:
				s.step(1.0 / 60.0, c)
				dur = dur and s.hardness > 0.45 and s.fall_timer <= 0.0 and not s.airborne
			ici[id] = absf(wrapf(s.yaw - yaw, -PI, PI))
		if dur:
			durs += 1
			for id: String in paire:
				tours[id] += ici[id]
	s.gear = garde
	print("    virage en une seconde, sur %d pentes dures : " % durs, tours)
	check(durs == 0 or tours.rossignol_hero_st > tours.faction_studio_1 * 1.03, "sur neige dure (%d pentes), le ski de slalom tourne plus court" % durs)


## Pilote d'essai : vise le tracé, freine quand il en est loin.
var descendu := 0

var arrete := 0.0
var aides := 0
var perdu := 0.0          ## s à tourner en rond sans avancer
var ou_k := 0


func _pilote(garde_vite := 99.0) -> void:
	var co := main.courses
	var e := co.epreuve
	var s := main.skier
	if e.genre == "motoneige" and s.engin == null and s.fall_timer <= 0.0:
		main.engins._garer(s.pos, s.yaw)          # le joueur remonte dessus avec la touche habituelle
		main.engins._monter()
		descendu += 1
	arrete = arrete + 1.0 / 30.0 if s.speed() < 1.5 and e.genre != "motoneige" else 0.0
	perdu = perdu + 1.0 / 30.0 if co._k == ou_k else 0.0
	ou_k = co._k
	if arrete > 10.0 or perdu > 40.0:                     # tombé dans les rochers : un joueur les contournerait, le pilote non ; aide comptée
		var a: Vector2 = e.ligne[mini(co._k, e.ligne.size() - 2)]
		var b: Vector2 = e.ligne[mini(co._k, e.ligne.size() - 2) + 1]
		s.place(a.x, a.y, Vector3(b.x - a.x, 0, b.y - a.y))
		arrete = 0.0
		perdu = 0.0
		aides += 1
	var but: Vector2 = e.ligne[mini(co._k + 2, e.ligne.size() - 1)]
	if co.porte < e.portes.size():
		var p: Vector3 = e.portes[co.porte].p
		if e.genre in ["slalom", "geant", "parallele"] or Vector2(p.x - s.pos.x, p.z - s.pos.z).length() < 70.0 or co._k + 2 >= e.ligne.size():
			but = Vector2(p.x, p.z) + e.portes[co.porte].dir * 3.0
	var d := but - Vector2(s.pos.x, s.pos.z)
	var ecart := wrapf(s.yaw - atan2(-d.x, -d.y), -PI, PI)
	main.controls.steer = clampf(ecart * 2.5, -1.0, 1.0)
	main.controls.tuck = 1.0 if absf(ecart) < 0.4 and s.speed() < garde_vite else (0.7 if e.genre == "motoneige" and s.speed() < 5.0 else 0.0)     # une machine arrêtée ne tourne pas
	main.controls.brake = 1.0 if s.speed() > garde_vite + 2.0 or absf(ecart) > 1.3 and s.speed() > 8.0 else 0.0


## Marqueur sur le plan, départ et arrivée accessibles, classement trié où le joueur figure une fois.
## Deux banderoles de départ ne se touchent jamais, et il reste de quoi courir.
func _departs() -> void:
	var l := main.courses.liste()
	var serre := INF
	for i in l.size():
		for j in i:
			serre = minf(serre, (l[i].depart as Vector2).distance_to(l[j].depart))
	check(serre >= 12.0 and l.size() >= 4, "%d épreuves, %d m au moins entre deux départs" % [l.size(), int(serre)])


func _reperes() -> void:
	print("Repères")
	var nus := []
	for id in PlanData.ids():
		var f := Drapeaux.station(id, PlanData.brief(id).country)
		if f.is_empty() or f.any(func(c: String) -> bool: return Drapeaux.texture(c) == null):
			nus.append(id)
	check(nus.is_empty(), "%d stations, chacune avec son drapeau %s" % [PlanData.ids().size(), nus])
	var co := main.courses
	var st := main.world.station
	main.start()
	main.open_map()
	await wait(2.5)
	main.map._plan.put_pose(main.map._plan.home(1.1, true))      # vue d'ensemble
	await wait(0.2)
	main.map._place_events()
	var vus := {}
	var serre := INF
	for s in main.map._spots:
		vus[s.i] = true
		for q in main.map._spots:
			if q.i != s.i:
				serre = minf(serre, (q.at as Vector2).distance_to(s.at))
	check(vus.size() == co.liste().size() and serre > 36.0, "plan : %d marqueurs pour %d épreuves, %d px au moins entre eux" % [vus.size(), co.liste().size(), int(serre)])
	var voulu: int = main.map._spots[0].i
	main.map._pick_at(main.map._spots[0].at)
	check(main.map._picked.get("kind", "") == "event" and main.map._picked.index == voulu, "un clic sur le marqueur choisit l'épreuve")
	main.map.closed.emit()
	await wait(1.5)
	main.close_screen()
	for e in co.liste():
		var bon := true
		for p: Vector2 in [e.depart, Vector2(e.arrivee.x, e.arrivee.z)]:
			bon = bon and st.inside(p.x, p.y, 40.0) and not st.is_water(p.x, p.y) and st.normal_at(p.x, p.y, 4.0).y > 0.6
		main.place(st.ground(e.depart.x, e.depart.y), Vector3(e.cap.x, 0, e.cap.y))
		var ici := co.inscription()
		bon = bon and not ici.is_empty() and Vector2(ici.depart).distance_to(e.depart) < 7.0
		if e.genre != "flambeaux":
			for v: float in [1.0, e.seuils[0], e.seuils[1], 9999.0]:
				var c := co.classement(e, v)
				bon = bon and c.size() >= 8 and c.size() <= 12 and c.filter(func(l: Dictionary) -> bool: return l.moi).size() == 1 and c.all(func(l: Dictionary) -> bool: return str(l.nom) != "" and Drapeaux.texture(l.pays) != null)
				for i in c.size() - 1:
					bon = bon and (c[i].v <= c[i + 1].v if Courses.moins_est_mieux(e.genre) else c[i].v >= c[i + 1].v)
			bon = bon and co.classement(e, e.seuils[0])[0].moi or e.genre == "course" and bon
		check(bon, "%s %s : départ, arrivée, classement (%d m, -%d m, seuils %s)" % [e.titre, e.lieu, int(e.long), int(e.chute), e.seuils])


func _epreuves() -> void:
	print("Épreuves")
	var co := main.courses
	Save.settings.presentation_tele = false       # le pilote court sans générique ni ralenti
	main.start()
	main.world.sky.fade_to(11.0, 0, 0.0)           # temps clair : des mesures comparables d'un passage à l'autre
	main.set_process(false)
	toutes_les_epreuves()
	var res := [{}]
	co.finie.connect(func(r: Dictionary) -> void: res[0] = r)
	var genres := {}
	for e in co.liste():
		genres[e.genre] = true
	check(genres.size() >= 5, "%d épreuves de %d genres, tirées des pistes" % [co.liste().size(), genres.size()])
	var seul := OS.get_environment("GENRE")            # pour n'en rejouer qu'un
	for e in co.liste():
		if e.genre == "vol" or seul != "" and not e.genre in seul.split(","):
			continue
		res[0] = {}
		aides = 0
		co.lancer(e)
		var o := main.skier.pos
		for i in 120:
			main._process(1.0 / 60.0)
		var tenu := main.skier.pos.distance_to(o) < 0.5 and co.phase == Courses.Phase.PRET
		var t := 0.0
		var chutes := 0
		var bas := false
		while (res[0] as Dictionary).is_empty() and co.phase != Courses.Phase.LIBRE and t < 420.0:
			if co.phase == Courses.Phase.COURSE:
				if e.genre == "course" and fmod(t, 15.0) < 0.03:
					print("      à %d s : pilote %d m, rivaux %s" % [int(t), int(co._fait(co._k, main.skier.pos)), co.rivaux.map(func(r: Dictionary) -> int: return int(r.d))])
				_pilote({"slalom": 11.0, "geant": 14.0, "parallele": 11.0, "descente": 26.0, "course": 26.0, "motoneige": 20.0}.get(e.genre, 12.0))
			main._process(1.0 / 30.0)
			t += 1.0 / 30.0
			chutes += int(main.skier.fall_timer > 0.0 and not bas)
			bas = main.skier.fall_timer > 0.0
		var r: Dictionary = res[0]
		var texte := "%s %s : " % [e.titre, e.lieu]
		if r.is_empty():
			check(false, texte + "pas d'arrivée en %d s, porte %d, phase %d, engin %s, remis en selle %d, v %.1f, à %d m de la ligne" % [int(t), co.porte, co.phase, main.skier.engin != null, descendu, main.skier.speed(), int(Vector2(main.skier.pos.x, main.skier.pos.z).distance_to(e.ligne[mini(co._k, e.ligne.size() - 1)]))])
			var s := main.skier
			print("      ", s.pos, " roche ", s.rock, " neige ", s.depth, " dureté ", s.hardness, " normale ", s.normal, " avant ", s.forward(), " autour ", main.world.solids.near(s.pos.x, s.pos.z, 3.0).map(func(x: Solids.Solid) -> String: return x.label))
			co.arreter()
			continue
		check(tenu and not co.meilleur(e).is_empty(), texte + "%s, médaille %d, seuils %s, %d manquées, %d chutes, %d aides au pilote" % [Courses.valeur_texte(e.genre, r.valeur), r.medaille, e.seuils, r.manquees, chutes, aides])
		print("      ", r.detail, (r.tableau as Array).map(func(l: Dictionary) -> String: return "%s %s %s" % [l.nom, l.pays, l.v]))
		main.close_screen()
	var vols := co.liste().filter(func(x: Dictionary) -> bool: return x.genre == "vol")
	for e: Dictionary in vols:
		co.lancer(e)
		for i in 200:
			main._process(1.0 / 60.0)
		main.toggle_machine()
		var haut := 0.0
		for i in 60 * 90:
			if co.phase != Courses.Phase.COURSE:
				break
			var s := main.skier
			var g: Dictionary = e.portes[mini(co.porte, e.portes.size() - 1)]
			if i % 480 == 0:
				print("      vol à %d s : %.1f m/s, %d m du sol, en l'air %s, engin %s, à terre %s, à %d m de la balise %d, %d m plus haut qu'elle" % [i / 60, s.speed(), int(s.pos.y - main.world.station.height_at(s.pos.x, s.pos.z)), s.airborne, s.engin != null, s.fall_timer > 0.0, int(s.pos.distance_to(g.p)), co.porte, int(s.pos.y - g.p.y)])
			var ecart := wrapf(s.yaw - atan2(-(g.p.x - s.pos.x), -(g.p.z - s.pos.z)), -PI, PI)
			main.controls.steer = clampf(ecart * 1.2, -0.6, 0.6)
			main.controls.tuck = 1.0 if not s.airborne else 0.0
			var h: float = s.pos.y - g.p.y - Vector2(g.p.x - s.pos.x, g.p.z - s.pos.z).length() / 9.0
			main.controls.brake = float(s.airborne and h < -3.0)
			main.controls.tuck = maxf(main.controls.tuck, float(h > 6.0))
			main._process(1.0 / 60.0)
			haut = maxf(haut, s.pos.y - main.world.station.height_at(s.pos.x, s.pos.z))
		check(co.porte >= 6 and co.manquees <= 2, "vol balisé %s : balise %d, %d manquées, %d m du sol au plus" % [e.lieu, co.porte, co.manquees, int(haut)])
		co.arreter()
	main.controls = Skier.Controls.new()
	main.close_screen()
	main.set_process(true)


func _images_jeu(dir: String, tag: String) -> void:
	var co := main.courses
	main.start()
	toutes_les_epreuves()
	Save.items("zermatt", "epreuves")[co.liste()[0].id] = {"valeur": 97.4, "medaille": 2, "essais": 3}
	Save.settings.presentation_tele = false
	main._push(CoursesUi.identite(main))
	await wait(0.4)
	_fits(tag + " identité", main._stack[-1])
	await _garde(dir, tag + "_jeu_identite")
	main.close_screen()
	var vers := main.world.spawn_heading()
	main.place(co.panneau - vers * 5.0, vers)
	await wait(0.8)
	await _garde(dir, tag + "_jeu_tableau")
	main.open_courses()
	await wait(0.4)
	_fits(tag + " programme", main._stack[-1])
	await _garde(dir, tag + "_jeu_programme")
	main.close_screen()
	for g: String in ["descente", "course", "flambeaux", "vol", "slalom", "geant", "parallele", "freeride", "motoneige"]:
		for e: Dictionary in co.liste().filter(func(x: Dictionary) -> bool: return x.genre == g).slice(0, 1):
			co.lancer(e)
			await wait(1.2)
			if g in ["descente", "freeride"]:
				await _garde(dir, tag + "_jeu_decompte_" + g)
			var t := 0.0
			while t < (2.4 if g == "vol" else 9.0) and co.phase != Courses.Phase.LIBRE:
				if co.phase == Courses.Phase.COURSE:
					_pilote(9.0)
				await get_tree().process_frame
				t += get_process_delta_time()
			await _garde(dir, tag + "_jeu_" + g)
			co.arreter()
	Save.settings.presentation_tele = true
	co.lancer(co.liste().filter(func(x: Dictionary) -> bool: return x.genre == "descente")[0])
	for i in 900:                         # la liste de départ, dix noms, une fois toute posée
		await get_tree().process_frame
		var g := main.find_children("*", "", true, false).filter(func(n: Node) -> bool: return "_vue" in n and "_liste" in n)
		if g and g[0]._vue == 1:
			await wait(1.8)
			break
	await _garde(dir, tag + "_jeu_tele_liste")
	main.close_screen()
	co.arreter()
	var tele: Dictionary = co.liste().filter(func(x: Dictionary) -> bool: return x.genre == "parallele")[0]
	co.lancer(tele)
	await wait(1.5)
	await _garde(dir, tag + "_jeu_tele_avant")
	main.close_screen()
	for i in 600:
		if co.phase == Courses.Phase.COURSE:
			_pilote(9.0)
		await get_tree().process_frame
		if co.temps > 7.0 or co.phase == Courses.Phase.LIBRE:
			break
	await _garde(dir, tag + "_jeu_tele_course")
	co.porte = tele.portes.size()
	co._finir()
	await wait(3.0)
	await _garde(dir, tag + "_jeu_tele_arrivee")
	main.close_screen()
	co.arreter()
	Save.settings.presentation_tele = false
	main.controls = Skier.Controls.new()
	main.change_sky(11.0, 0, 0.0)
	var c: Dictionary = co.liste().filter(func(x: Dictionary) -> bool: return x.genre == "course")[0]
	main._push(CoursesUi.resultat(main, {"epreuve": c, "valeur": 2.0, "medaille": 2, "record": true, "avant": 2.0, "manquees": 1,
		"tableau": co.classement(c, float(c.adversaires[1].v) - 0.4)}))
	await wait(0.4)
	_fits(tag + " résultat", main._stack[-1])
	await _garde(dir, tag + "_jeu_resultat")
	main.close_screen()
	var lib: Array = co.liste().filter(func(x: Dictionary) -> bool: return x.genre == "freeride")
	if not lib.is_empty():
		main._push(CoursesUi.resultat(main, {"epreuve": lib[0], "valeur": 66.0, "medaille": 1, "record": false, "avant": 71.0, "manquees": 0,
			"detail": [["Ligne et technique", 31, 40], ["Fluidité", 22, 25], ["Sauts", 13, 20], ["Contrôle", 0, 15]], "tableau": co.classement(lib[0], 66.0)}))
		await wait(0.4)
		_fits(tag + " résultat freeride", main._stack[-1])
		await _garde(dir, tag + "_jeu_resultat_freeride")
		main.close_screen()
	main.open_map()
	await wait(3.0)
	await _garde(dir, tag + "_jeu_plan")
	main.map._plan.put_pose(main.map._plan.home(1.1, true))
	await _garde(dir, tag + "_jeu_plan_ensemble")
	main.map._picked = {"kind": "event", "index": 0}
	main.map._show_card()
	await wait(0.6)
	await _garde(dir, tag + "_jeu_plan_fiche")
	main.map.closed.emit()
	await wait(1.5)
	main.open_gear()
	var w: Wardrobe = main._stack[-1]
	for f: Array in [["ski", 4], ["fixation", 2]]:
		w.show_family(f[0])
		w._describe(SkierGear.articles(f[0])[f[1]])
		await wait(0.6)
		_fits(tag + " vestiaire " + f[0], main._stack[-1])
		await _garde(dir, tag + "_jeu_vestiaire_" + f[0])
	main.close_screen()
	main.open_pause()
	await wait(0.4)
	await _garde(dir, tag + "_jeu_pause")
	main.close_screen()
	main.open_settings()
	await wait(0.3)
	for n: Node in main._stack[-1].find_children("*", "HBoxContainer", true, false):
		if n is Screens.Tabs:
			(n as Screens.Tabs).pick((n as Screens.Tabs)._buttons.size() - 1)
	await wait(0.4)
	_fits(tag + " réglages", main._stack[-1])
	await _garde(dir, tag + "_jeu_reglages")
	main.close_screen()
	Save.settings.hors_connexion = true
	main.open_settings()
	await wait(0.3)
	for n: Node in main._stack[-1].find_children("*", "HBoxContainer", true, false):
		if n is Screens.Tabs:
			(n as Screens.Tabs).pick((n as Screens.Tabs)._buttons.size() - 1)
	await wait(0.3)
	for n: ScrollContainer in main._stack[-1].find_children("*", "ScrollContainer", true, false):
		n.scroll_vertical = 9999
	await _garde(dir, tag + "_jeu_hors_connexion")
	Save.settings.hors_connexion = false
	main.close_screen()
	main.to_menu()


func _souris(ou: Vector2, bouton: MouseButton) -> void:
	var k := get_viewport().get_final_transform()
	for bas: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = k * ou
		e.global_position = e.position
		e.button_index = bouton
		e.pressed = bas
		Input.parse_input_event(e)


# ---------------------------------------------------------------- images

func _garde(dir: String, nom: String) -> void:
	await wait(0.3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, nom])


func _images(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	Save.progress["zermatt"] = {"pistes": {"a": 1, "b": 1, "c": 1, "d": 1, "e": 1, "f": 1, "g": 1, "h": 1, "i": 1, "j": 1}}
	for t: Vector2i in TAILLES:
		get_window().size = t
		main.apply_settings()
		await wait(0.6)
		await _images_carte(dir, str(t.y))
	main.menu.select("zermatt")
	await wait(0.3)
	while not main.loaded() or main.world.station.id != "zermatt":
		await get_tree().process_frame
	for t: Vector2i in TAILLES:
		get_window().size = t
		main.apply_settings()
		await wait(0.4)
		await _images_jeu(dir, str(t.y))


func _images_carte(dir: String, tag: String) -> void:
	var menu: Menu = main.menu
	menu.show_page("accueil")
	await _garde(dir, tag + "_accueil")
	for b: UpdateBox in menu.find_children("*", "UpdateBox", true, false):
		b._get.version = "9.9.9"
		b._on_found("9.9.9", "- Essai de texte\n- Deuxième ligne de nouveautés, un peu plus longue que la première\n- Troisième", 48000000)
	await _garde(dir, tag + "_accueil_maj")
	for b: UpdateBox in menu.find_children("*", "UpdateBox", true, false):
		b._put("", "")
	menu.show_page("stations")
	await wait(0.6)
	_fits(tag + " carte du monde", menu)
	for r in menu._map.regions():
		menu._map.look("")
		menu._map.show_region(r)
		await wait(2.4)
		await _garde(dir, "%s_carte_%s" % [tag, r.to_lower().replace(" ", "_").replace("é", "e")])
	menu._signs.markstein.grab_focus()
	await wait(0.3)
	menu._signs.zermatt.grab_focus()
	await wait(3.0)
	await _garde(dir, tag + "_carte_fiche")