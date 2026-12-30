extends "res://tests/ui_check.gd"
## Objectifs, objets rares, légendes, repère, crédits : godot --path game res://tests/v3_quetes.tscn -- <station> <dossier des captures>
## Avec « --placement » en premier : contrôle seulement la place des objets dans les six stations (sans affichage).

var _ou := ""


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.settings = Save.DEFAULTS.duplicate(true)
	if a.size() > 0 and a[0] == "--placement":
		_placement(a.slice(1))
		_fin()
		return
	var id: String = a[0] if a.size() > 0 else "tignes_val_disere"
	_ou = a[1] if a.size() > 1 else ""
	# Une sauvegarde d'avant : sans les nouvelles catégories.
	Save.progress = {"derniere": id, id: {"pistes": {"a": true, "b": true, "c": true, "d": true}, "bonshommes": {"0": true}}}
	GameInput.install()
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	main.map.instant = true
	main.start()
	await wait(1.5)
	var act: Activities = main.world.activities
	_ancienne(act)
	await _repere(act)
	await _objectifs(act)
	await _objets(act)
	await _legende(act)
	await _pages()
	_fin()


func _fin() -> void:
	print("V3 QUETES : %s" % ("OK" if bad == 0 else "%d fautes" % bad))
	get_tree().quit(mini(bad, 1))


func _photo(nom: String) -> void:
	if _ou == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_ou.path_join("%s_%d.png" % [nom, get_window().size.y]))


func _ancienne(act: Activities) -> void:
	check(act.count("pistes") == 4 and act.count("bonshommes") == 1, "l'ancienne sauvegarde garde ses pistes et ses bonshommes")
	check(Save.done(act.station.id, "objectifs", "pistes_3"), "un objectif déjà rempli est reconnu")
	check(act.objectifs.suivis().size() == 3, "trois objectifs suivis")


func _repere(act: Activities) -> void:
	var id := act.station.id
	main.open_map()
	await wait(0.6)
	var p := Vector2(main.skier.pos.x, main.skier.pos.z) + Vector2(260, 120)
	main.map._drop_pin(Vector3(p.x, 0, p.y))
	await wait(0.4)
	check(Repere.at(id).distance_to(p) < 2.0, "repère posé sur le plan")
	await _photo("repere_plan")
	main.map._drop_pin(Vector3(p.x + 60, 0, p.y))
	check(Repere.at(id).distance_to(p + Vector2(60, 0)) < 2.0, "repère déplacé")
	key(KEY_M)
	await wait(0.6)
	var but := main.world.station.ground(p.x + 60, p.y) as Vector3
	main.place(main.skier.pos, (but - main.skier.pos).normalized())
	await wait(1.2)
	check(act.repere.visible and main.hud._cap.visible, "repère visible dans le monde et sur la vue")
	await _photo("repere_monde")
	Repere.clear(id)
	await wait(0.4)
	check(not act.repere.visible, "repère enlevé")


func _objectifs(act: Activities) -> void:
	var o: Objectifs = act.objectifs
	o.ajoute("denivele", 1240.0)
	await wait(0.5)
	await _photo("objectifs_jeu")
	o.ajoute("denivele", 2000.0)
	await wait(0.4)
	check(Save.done(act.station.id, "objectifs", "denivele_3000"), "objectif atteint au bon moment")
	var trois := o.suivis()
	check(trois.size() == 3 and not trois.any(func(x: Dictionary) -> bool: return x.id == "denivele_3000"), "un autre objectif prend sa place")


func _objets(act: Activities) -> void:
	for x in act.objets.poses:
		var n: Node3D = x.noeud
		check(Objets.convient(act.station, act.objets.solids, Vector2(n.position.x, n.position.z)), "bien placé : " + str(x.fiche.nom))
		var devant := -n.global_basis.z
		main.place(act.station.ground(n.position.x + devant.x * 7.0, n.position.z + devant.z * 7.0), -devant)
		await wait(1.0)
		await _photo("objet_" + str(x.fiche.id))
		main.place(act.station.ground(n.position.x + devant.x * 2.0, n.position.z + devant.z * 2.0), -devant)
		await wait(0.6)
		check(Save.done("partout", "objets", x.fiche.id), "trouvé : " + str(x.fiche.nom))


func _legende(act: Activities) -> void:
	var l: Legendes = act.legendes
	l._partir()                   # une autre a pu se montrer pendant la visite des objets
	l._repos = 0.0
	var f: Dictionary = Legendes.de(act.station.id)[0]
	act.sky.weather = int(f.meteo[0])
	act.sky.hour = (f.heures[0] + f.heures[1]) / 2.0
	var ici := Vector2(f.x, f.z)
	var r := act.nearest_run_point(act.station.ground(ici.x, ici.y))
	var g: Vector3 = act.station.ground(ici.x, ici.y)
	main.place(g, r.heading)
	await wait(1.2)
	check(l.noeud != null, "%s vient quand on approche" % f.nom)
	if l.noeud == null:
		return
	await wait(1.0)
	await _photo("legende_" + str(f.id))
	var d0: Vector3 = l.noeud.position
	l._suivi = Legendes.DUREE - 0.3
	for i in 40:
		if Legendes.connue(f.id):
			break
		main.place(act.station.ground(l.noeud.position.x, l.noeud.position.z) - (l.noeud.position - d0).normalized() * 14.0, (l.noeud.position - d0).normalized())
		main.skier.vel = (l.noeud.position - d0).normalized() * 8.0
		await wait(0.2)
	check(Legendes.connue(f.id), "la suivre l'ajoute à la collection")
	await wait(3.0)
	check(l.noeud == null or l.noeud.position.distance_to(d0) > 5.0, "elle descend vraiment")
	await wait(0.5)
	await _photo("legende_suivie")


func _pages() -> void:
	for f: Dictionary in Objets.fiches().slice(0, 6) + Legendes.fiches().slice(0, 4):
		Save.items("partout", "objets" if f.has("modele") else "legendes")[f.id] = true
	for t: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = t
		main.apply_settings()
		await wait(0.6)
		main.open_objectifs()
		await wait(0.6)
		_fits("objectifs", main._stack[-1])
		await _photo("page_objectifs")
		if t.y == 720:
			await _walk("objectifs", main._stack[-1])
		main.back()
		main.open_collection()
		await wait(2.5)
		_fits("collection", main._stack[-1])
		await _photo("page_objets")
		var v: Control = main._stack[-1].find_children("*", "GridContainer", true, false)[0].get_child(0)
		v.grab_focus()
		await wait(0.3)
		await _photo("page_objet_fiche")
		if t.y == 720:
			await _walk("collection", main._stack[-1])
		var tabs: Screens.Tabs = main._stack[-1].find_children("*", "HBoxContainer", true, false).filter(func(x: Node) -> bool: return x is Screens.Tabs)[0]
		tabs.pick(1)
		await wait(2.5)
		(main._stack[-1].find_children("*", "GridContainer", true, false)[0].get_child(0) as Control).grab_focus()
		await wait(0.4)
		await _photo("page_legendes")
		main.back()
		main.open_journal()
		await wait(0.5)
		_fits("carnet", main._stack[-1])
		await _photo("page_carnet")
		main.back()
	main.open_credits()
	await wait(0.4)
	var texte := ""
	for l: Label in main._stack[-1].find_children("*", "Label", true, false):
		texte += l.text + "\n"
	var dossier := ProjectSettings.globalize_path("res://").path_join("../docs/credits")
	var noms := {}
	for fichier in DirAccess.get_files_at(dossier):
		for ligne in FileAccess.get_file_as_string(dossier.path_join(fichier)).split("\n"):
			var c := ligne.split("|")
			if c.size() > 4 and "CC-BY" in ligne:
				noms[c[3].strip_edges()] = true
	for n: String in noms:
		check(n in texte, "crédité : " + n)
	var s: ScrollContainer = main._stack[-1].find_children("*", "ScrollContainer", true, false)[0]
	s.scroll_vertical = 100000
	await wait(0.3)
	await _photo("credits")
	main.back()


## Les objets et les départs des légendes, dans chaque station.
func _placement(ids: PackedStringArray) -> void:
	for id: String in (ids if not ids.is_empty() else PackedStringArray(["tignes_val_disere", "zermatt", "jackson_hole", "poiana_brasov", "niseko", "markstein"])):
		Save.progress = {}
		var w := World.build(id)
		var act := w.activities
		for x in act.objets.poses:
			var p: Vector3 = (x.noeud as Node3D).position
			var f: Dictionary = x.fiche
			check(Objets.convient(w.station, w.solids, Vector2(p.x, p.z)), "%s, %s à %.0f m du lieu dit, pente %.0f°" % [id, f.nom,
				Vector2(p.x, p.z).distance_to(Vector2(f.x, f.z)), rad_to_deg(acos(w.station.normal_at(p.x, p.z).y))])
		for f: Dictionary in Legendes.de(id):
			var t := w.foule.autour(Vector2(f.x, f.z), 40.0)
			check(not t.is_empty(), "%s, départ de %s sur une piste" % [id, f.nom])
		for o in act.objectifs.liste():
			if o.mesure == "piste":
				check(act.runs.any(func(r: Dictionary) -> bool: return r.key == o.cle), "piste : " + str(o.cle))
			elif o.mesure == "lieu":
				check((w.station.doc.poi as Array).any(func(p: Dictionary) -> bool: return "%s : %s" % [p.kind, p.name] == o.cle), "lieu : " + str(o.cle))
		w.free()
