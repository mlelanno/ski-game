extends Node
## Captures automatiques : godot res://tests/shots.tscn -- <station> <dossier> [vue,vue…]
## Sert à vérifier visuellement chaque station et chaque écran.

var main: Main
var out := ""
var id := ""


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	id = a[0]
	out = a[1]
	var wanted: PackedStringArray = a[2].split(",") if a.size() > 2 else PackedStringArray(["menu", "depart", "glisse", "village"])
	Save.persistent = false
	Save.progress = {"derniere": id}
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	var t0 := Time.get_ticks_msec()
	while not main.loaded():
		await get_tree().process_frame
	print("chargement %s : %d ms" % [id, Time.get_ticks_msec() - t0])
	main.world.sky.auto_weather = false
	await frames(12)
	for w in wanted:
		await call("_v_" + w)
		await frames(4)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, w])
		print("%s : %d dalles, %d objets, %d primitives, %d appels" % [w, main.world.terrain.patches,
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()


func frames(n: int) -> void:
	n = mini(n, 8)
	for i in n:
		await get_tree().process_frame


## Avance la simulation sans attendre l'affichage (pas de 1/60 s).
func sim(seconds: float, tuck := 0.0, weave := 0.0) -> void:
	var t := 0.0
	while t < seconds:
		main.controls.tuck = tuck
		main.controls.steer = _follow() + sin(t * 1.6) * weave
		main._glide_step(1.0 / 60.0)
		main.world.activities.update(1.0 / 60.0, main.skier, false)
		main.cam.follow(main.skier.pos, main.skier.yaw, main.skier.speed(), 1.0 / 60.0)
		t += 1.0 / 60.0


## Pilote automatique : vise un point plus bas sur la piste la plus proche.
func _follow() -> float:
	var n := main.world.activities.nearest_run_point(main.skier.pos)
	var pts: Array = n.run.points
	var goal: Vector2 = pts[mini(pts.find(n.pos) + 1, pts.size() - 1)]
	var to := goal - Vector2(main.skier.pos.x, main.skier.pos.z)
	return clampf(wrapf(main.skier.yaw - atan2(-to.x, -to.y), -PI, PI) * 2.0, -1.0, 1.0)


func _play() -> void:
	main.set_process(true)
	main.set_physics_process(true)
	if main.state == Main.State.MENU:
		main.start()
	main.close_screen()
	main.hud._toasts.get_children().map(func(c: Node) -> void: c.queue_free())
	main.world.sky.hour = 10.5
	main.world.sky.set_weather(0, true)


func _v_menu() -> void:
	await frames(70)

func _v_depart() -> void:
	_play()
	await frames(50)

func _v_glisse() -> void:
	_play()
	main._fade.visible = false   # sinon le fondu d'ouverture pâlit l'image
	sim(14.0, 0.6, 0.7)
	await frames(6)

func _v_couchant() -> void:
	_play()
	sim(6.0, 0.4, 0.8)
	main.world.sky.hour = 16.9
	main.world.sky.apply()

func _v_nuit() -> void:
	await _v_village()
	main.world.sky.hour = 20.5
	main.world.sky.apply()

func _v_neige() -> void:
	_play()
	sim(5.0, 0.5, 0.8)
	main.world.sky.set_weather(1, true)
	await frames(20)

func _weather(w: int, hour := 10.5) -> void:
	main.world.sky.hour = hour
	main.world.sky.set_weather(w, true)
	await frames(8)

func _v_neige_tempete() -> void:
	_play()
	sim(6.0, 0.5, 0.8)
	await _weather(SkyCycle.Weather.TEMPETE)

func _v_neige_poudreuse() -> void:
	_play()
	_off_piste()
	sim(5.0, 0.7, 0.9)
	await frames(8)

func _v_neige_rasant() -> void:
	_play()
	_off_piste()
	sim(5.0, 0.7, 0.9)
	await _weather(SkyCycle.Weather.CLAIR, 16.8)

func _v_neige_crete() -> void:
	_play()
	var ridges := main.world.sky._flakes._ridges
	if ridges.is_empty():
		return
	var top := ridges[0]
	for p in ridges:
		if p.y > top.y:
			top = p
	var axis := main.world.sky.wind_axis
	await _look(top + Vector3(-axis.y * 150.0, 14.0, axis.x * 150.0), top + Vector3(0, 10, 0), SkyCycle.Weather.VENT, 10.5)

func _v_neige_basse() -> void:
	await _at_quality(0)

func _v_neige_moyenne() -> void:
	await _at_quality(1)

func _v_neige_haute() -> void:
	await _at_quality(3)

func _at_quality(q: int) -> void:
	Save.settings.quality = q
	main.world.set_quality(q)
	await _v_neige_poudreuse()

func _v_neige_voile() -> void:
	_play()
	sim(6.0, 0.5, 0.8)
	await _weather(SkyCycle.Weather.VOILE)

func _v_neige_brouillard() -> void:
	_play()
	sim(6.0, 0.5, 0.8)
	await _weather(SkyCycle.Weather.BROUILLARD)

func _v_neige_soir() -> void:
	_play()
	sim(6.0, 0.5, 0.8)
	await _weather(SkyCycle.Weather.CLAIR, 17.6)

func _v_neige_mer() -> void:
	_play()
	var at := main.world.spawn()
	var ahead := main.world.spawn_heading()
	await _look(at - ahead * 30.0 + Vector3(0, 60, 0), at + ahead * 900.0 - Vector3(0, 60, 0), SkyCycle.Weather.MER_DE_NUAGES, 9.0)

## Caméra libre ; le jeu reste arrêté jusqu'au prochain _play().
func _look(from: Vector3, to: Vector3, w: int, hour: float) -> void:
	main.set_process(false)
	main.set_physics_process(false)
	from.y = maxf(from.y, main.world.station.height_at(from.x, from.z) + 6.0)
	main.world.sky.hour = hour
	main.world.sky.set_weather(w, true)
	var cam := get_viewport().get_camera_3d()
	for i in 20:
		cam.look_at_from_position(from, to)
		main.world.advance(0.1, from)
		main.world.update_view(cam)
		await get_tree().process_frame

func _v_neige_nuit() -> void:
	_play()
	sim(6.0, 0.4, 0.8)
	await _weather(SkyCycle.Weather.CLAIR, 21.0)

func _v_neige_lever() -> void:
	await _v_depart()
	await _weather(SkyCycle.Weather.CLAIR, 7.75)

func _v_neige_bosses() -> void:
	_play()
	for p: Dictionary in main.world.station.doc.pistes:
		var l: Array = p.lines[0]
		if p.difficulty == "itineraire" and p.length_m > 500 and l.size() > 4:
			var a := Vector2(l[l.size() / 2][0], l[l.size() / 2][1])
			var b := Vector2(l[l.size() / 2 + 1][0], l[l.size() / 2 + 1][1])
			var steep := main.world.station.normal_at(a.x, a.y, 20.0).y
			if steep < 0.86 or steep > 0.965:
				continue
			main.place(Vector3(a.x, 0, a.y), Vector3(b.x - a.x, 0, b.y - a.y))
			sim(3.0, 0.3, 0.8)
			break
	await frames(8)

## Pente régulière loin des pistes et des arbres, proche du départ.
func _off_piste() -> void:
	var d := main.world.station
	var from := main.world.spawn()
	for r in range(80, 3000, 20):
		for i in 24:
			var q := Vector2(from.x, from.z) + Vector2.from_angle(TAU * i / 24.0) * r
			if not d.inside(q.x, q.y, 300.0) or d.piste_distance(q.x, q.y) > -25.0 or not d.trees_near(q.x, q.y).is_empty():
				continue
			var n := d.normal_at(q.x, q.y, 20.0)
			if n.y < 0.96 and n.y > 0.90:
				main.place(Vector3(q.x, 0, q.y), Vector3(n.x, 0, n.z))
				return

func _v_village() -> void:
	_play()
	var best := Vector2.ZERO
	var score := -1
	var cells := main.world.village._cells
	for c: Vector2i in cells:
		if (cells[c] as Array).size() > score:
			score = cells[c].size()
			best = Vector2(c) * 64.0 + Vector2(32, 32)
	# La rue la mieux bordée où le skieur et la caméra tiennent.
	var v := main.world.village
	var st := main.world.station
	var ou := Vector3(best.x, 0, best.y)
	var cap := Vector3(0, 0, -1)
	var note := -1.0
	for i in 1225:
		var p := Vector3(best.x + (i % 35 - 17) * 5.0, 0, best.y + (i / 35 - 17) * 5.0)
		p.y = st.height_at(p.x, p.z) + 1.0
		for k in 12:
			var d := Vector3(sin(k * TAU / 12.0), 0, cos(k * TAU / 12.0))
			var n := 0.0
			if range(-13, 15, 3).any(func(m: int) -> bool: return v.push_out(p + d * m, 1.2) != Vector3.ZERO or _arbre(p + d * m, 3.2)):
				continue
			for m in range(8, 50, 7):
				for cote: float in [-1.0, 1.0]:
					for large: float in [6.0, 11.0]:
						n += 1.0 if v.push_out(p + d * m + d.cross(Vector3.UP) * cote * large, 1.0) != Vector3.ZERO else 0.0
			n += minf(st.normal_at(p.x, p.z, 4.0).y - 0.96, 0.0) * 60.0
			if n > note:
				note = n
				ou = p
				cap = d
	main.place(ou, cap)
	await frames(30)

func _arbre(p: Vector3, rayon: float) -> bool:
	return main.world.station.trees_near(p.x, p.z).any(func(t: Vector3) -> bool: return Vector2(t.x - p.x, t.y - p.z).length() < rayon)


## Primitives de chaque partie du monde depuis la vue courante.
func _v_cout() -> void:
	for n: Node3D in [main.world.village, main.world.lifts, main.world.props, main.world.forest]:
		n.visible = false
		await frames(8)
		print("  sans %s : %d primitives, %d appels" % [n.get_script().get_global_name(), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
		n.visible = true
	await frames(8)

func _v_siege() -> void:
	_play()
	var choix: Lift = null  # à défaut de télésiège, la plus longue remontée
	for l in main.world.lifts.lifts:
		if l.kind == "telesiege" and l.length > 600.0:
			choix = l
			break
		if choix == null or l.length > choix.length:
			choix = l
	main.board_lift(choix, 0)
	main.ride_d = choix.length * 0.45
	for k in choix.pylons:  # entre deux pylônes, sinon l'un d'eux bouche la vue
		if absf(choix.nearest(choix.supports[k]).x - main.ride_d) < 14.0:
			main.ride_d += 24.0
	main.hud.visible = true
	main.cam.preset = 0
	await frames(4)
	main.cam.snap(main.skier.pos, main.skier.yaw)
	await frames(8)

## Vues de contrôle des remontées : `cote` et `haut` autour du bout de ligne, en mètres.
func _remontee(kind: String, bout: int, ecart: Vector3, rang := 0) -> void:
	_play()
	for l in main.world.lifts.lifts:
		if l.kind != kind or l.length < 60.0:
			continue
		if rang > 0:
			rang -= 1
			continue
		var d := 0.0 if bout == 0 else (l.length if bout == 1 else l.length * 0.5)
		if bout == 2 and not l.pylons.is_empty():
			d = l.nearest(l.supports[l.pylons[l.pylons.size() / 2]]).x
		var xf := l.at(d, 1.0 if bout != 1 else -1.0)
		main.place(l.bottom, Vector3.FORWARD)
		main.start_photo()
		main._photo_hint.visible = false
		var p := xf * ecart
		p.y = maxf(p.y, main.world.station.height_at(p.x, p.z) + 1.6)
		main.cam.global_position = p
		main.cam.look_at(xf * Vector3(-2.0, -1.0 if bout != 2 else 0.0, 0.0))
		break
	await frames(20)

func _v_gare_bas() -> void:
	await _remontee("telesiege", 0, Vector3(16, 1, -22))
func _v_gare_haut() -> void:
	await _remontee("telesiege", 1, Vector3(14, 3, 20), 1)
func _v_pylone() -> void:
	await _remontee("telesiege", 2, Vector3(11, 1, 16))
func _v_cabine() -> void:
	await _remontee("telecabine", 0, Vector3(20, 3, -30))
func _v_cabine_ligne() -> void:
	await _remontee("telecabine", 2, Vector3(16, 0, 22))
func _v_tram() -> void:
	await _remontee("telepherique", 0, Vector3(30, 4, -40))
func _v_tram_ligne() -> void:
	await _remontee("telepherique", 2, Vector3(26, 3, 40))
func _v_teleski() -> void:
	await _remontee("teleski", 0, Vector3(9, -1, -16))
func _v_funi() -> void:
	await _remontee("funiculaire", 0, Vector3(18, 8, -26))
func _v_tapis() -> void:
	await _remontee("tapis", 0, Vector3(6, 3, -9))

func _v_apres() -> void:
	main._interact()
	main.cam.preset = 1
	await frames(30)

func _v_animal() -> void:
	_play()
	var a: Node3D = main.world.props.animals[0].node
	main.place(a.position + Vector3(9, 0, 9), Vector3(-1, 0, -1))
	main.cam.preset = 0
	await frames(30)
	main.cam.preset = 1

func _v_slalom() -> void:
	_play()
	var s: Array = main.world.station.doc.slaloms[0].start
	var d := Vector3(cos(s[2]), 0, sin(s[2]))
	main.place(Vector3(s[0], 0, s[1]) - d * 10.0, d)
	await frames(30)

func _v_vue() -> void:
	_play()
	var best: Lift = main.world.lifts.lifts[0]
	for l in main.world.lifts.lifts:
		if l.top.y > best.top.y:
			best = l
	main._arrive(best, 1.0)
	await frames(40)

func _v_aerien() -> void:
	_play()
	main.start_photo()
	var p := main.world.spawn()
	main._photo_hint.visible = false
	main.cam.global_position = p + Vector3(900, 750, 1300)
	main.cam.look_at(p + Vector3(-500, 0, -900))
	await frames(6)

func _v_photo() -> void:
	_play()
	main.start_photo()
	await frames(6)

func _v_carte() -> void:
	if main.state == Main.State.PHOTO:
		main._end_photo()
	_play()
	main.open_map()
	await get_tree().create_timer(0.8).timeout   # les noms arrivent en fondu

func _v_pause() -> void:
	_play()
	main.open_pause()

func _v_tenue() -> void:
	_play()
	main.open_gear()

func _v_reglages() -> void:
	_play()
	main.open_settings()

func _v_journal() -> void:
	_play()
	main.open_journal()

func _v_credits() -> void:
	_play()
	main.open_credits()


## Vues de contrôle du bâti : rue, survol, crépuscule.
func _bati(hauteur: float, recul: float, vise := 3.0) -> void:
	_play()
	main.start_photo()
	main._photo_hint.visible = false
	var best := Vector2.ZERO
	var score := 0.0
	var cells := main.world.village._cells
	for c: Vector2i in cells:
		var s := 0.0
		for i in range(-1, 2):
			for j in range(-1, 2):
				s += (cells.get(c + Vector2i(i, j), []) as Array).size() * (2.0 if i == 0 and j == 0 else 1.0)
		if s > score:
			score = s
			best = Vector2(c) * 64.0 + Vector2(32, 32)
	var st := main.world.station
	var pos := Vector3.ZERO
	var but := Vector3(best.x, st.height_at(best.x, best.y) + vise, best.y)
	var libre := -1.0
	for i in 64:  # l'azimut dont la vue est la mieux dégagée
		var a := TAU * i / 16.0
		var r := recul * (1.0 + 0.2 * (i / 16))
		var p := but + Vector3(cos(a), 0, sin(a)) * r
		p.y = st.height_at(p.x, p.z) + hauteur
		var d := 0.0
		while d < r and not main.world.village.blocks(p.lerp(but, d / r), 1.5) and not (hauteur < 10.0 and _arbre(p.lerp(but, d / r), 3.0)):
			d += 1.0
		if d > libre + 2.0:
			libre = d
			pos = p
	main.cam.global_position = pos
	main.cam.look_at(but)
	for i in 40:
		await get_tree().process_frame

func _v_bati_rue() -> void:
	await _bati(2.4, 34.0)

func _v_bati_haut() -> void:
	await _bati(38.0, 105.0, 0.0)

func _v_bati_loin() -> void:
	await _bati(170.0, 520.0, 0.0)

func _v_bati_soir() -> void:
	await _bati(9.0, 50.0)
	main.world.sky.hour = 18.4
	main.world.sky.apply()
	await frames(6)
## Écrans d'interface : états que les vues ci-dessus ne montrent pas.
func _v_carte_piste() -> void:
	await _v_carte()
	main.map.focus_run(main.world.activities.runs[0].name)
	await get_tree().create_timer(0.8).timeout   # les noms arrivent en fondu

func _v_carte_large() -> void:
	await _v_carte()
	main.map._fly_to(main.map._plan.home())
	await get_tree().create_timer(0.8).timeout   # les noms arrivent en fondu

func _v_montee() -> void:
	_play()
	main.map.instant = false
	main.open_map()
	main.map._t = 0.42
	await frames(2)
	main.map.set_process(false)

func _v_montee_fin() -> void:
	main.map.set_process(true)
	main.map._t = 1.0
	main.map.instant = true
	await frames(8)

func _v_attente() -> void:
	main.menu._loading = true
	main.menu._began = Time.get_ticks_msec() - 2000
	main.menu._want_play()
	await frames(8)

func _v_reglages_touches() -> void:
	await _tab(2)

func _v_reglages_confort() -> void:
	await _tab(3)

func _tab(i: int) -> void:
	_play()
	main.open_settings()
	for c in main._stack[-1].find_children("*", "HBoxContainer", true, false):
		if c is Screens.Tabs:
			c.pick(i)
	await frames(8)

func _v_carnet_piste() -> void:
	_v_journal()
	await frames(4)
	for c in main._stack[-1].find_children("*", "Button", true, false):
		if c is Screens.RunRow:
			c.grab_focus()
			return


## Vues de contrôle du mobilier : le n-ième exemplaire d'un modèle, vu de `ecart` dans son repère.
func _objet(nom: String, ecart: Vector3, vise := 1.2, rang := 0) -> void:
	_play()
	main.start_photo()
	main._photo_hint.visible = false
	var poses: Array[Transform3D] = []
	for n in main.world.props.find_children("*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = n.multimesh
		if mm.mesh == Modeles.mesh(StringName(nom)):
			for i in mm.instance_count:
				poses.append((n as Node3D).global_transform * mm.get_instance_transform(i))
	print("%s : %d" % [nom, poses.size()])
	if poses.is_empty():
		return
	var xf := poses[rang % poses.size()]
	var but := xf.origin + Vector3.UP * vise
	var pos := but + xf.basis.orthonormalized() * ecart
	pos.y = maxf(pos.y, main.world.station.height_at(pos.x, pos.z) + 1.0)
	main.cam.global_position = pos
	main.cam.look_at(but)
	await frames(30)

func _v_o_panneau() -> void:
	await _objet({"jackson_hole": "panneau_b", "niseko": "panneau_b", "poiana_brasov": "panneau_c", "markstein": "panneau_c"}.get(main.world.station.id, "panneau_a"), Vector3(1.5, 0.6, 6), 1.8, 3)
func _v_o_balise() -> void:
	await _objet("bambou" if main.world.station.id in ["jackson_hole", "niseko"] else "balise_d", Vector3(-7, 3, 12), 1.0, 40)
func _v_o_filet() -> void:
	await _objet("filet", Vector3(-9, 3, -9), 1.0, 9)
func _v_o_neige() -> void:
	await _objet("enneigeur_perche", Vector3(4, 1, 11), 3.0, 4)
func _v_o_dameuse() -> void:
	await _objet("dameuse", Vector3(8, 3, 9), 1.2)
func _v_o_terrasse() -> void:
	await _objet("deck", Vector3(5, 4, 11), 0.8, 1)
func _v_o_plan() -> void:
	await _objet("plan_pistes", Vector3(2, 0.6, 9), 1.8)
func _v_o_lieu() -> void:
	await _objet("poteau_lieu", Vector3(1.5, 0.5, 6), 1.8, 2)
func _v_o_pont() -> void:
	await _objet("pont_travee", Vector3(12, 5, 12), 0.0)
func _v_o_porte() -> void:
	await _objet("porte", Vector3(4, 3, 12), 1.0, 2)
func _v_o_lampe() -> void:
	await _objet("lampadaire", Vector3(3, 0.5, 7), 2.0, 3)
func _v_o_lampe_nuit() -> void:
	main.world.sky.hour = 21.5
	main.world.sky.apply()
	await _v_o_lampe()
func _v_o_croix() -> void:
	await _objet("croix_sommet", Vector3(4, 1.5, 9), 1.5)
func _v_o_depart() -> void:
	await _objet("depart", Vector3(4, 1.5, 12), 2.0)


## Cherche quel morceau du monde produit des pixels invalides (couleur pure) : le masque et recompte.
func _v_invalides() -> void:
	await call("_v_glisse" if id == "niseko" else "_v_village")
	main.process_mode = Node.PROCESS_MODE_DISABLED
	print("invalides, tout : ", await _purs())
	for n in main.world.get_children().filter(func(c: Node) -> bool: return c is Water):
		if n is Node3D and n.visible:
			n.visible = false
			print("invalides, sans %s : " % n.name, n.get_script().get_global_name() if n.get_script() else &"", " ", await _purs())
			for e in n.get_children():
				pass
			n.visible = true

func _purs() -> int:
	await frames(4)
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	var n := 0
	for y in range(150, 500):
		for x in im.get_width():
			var p := im.get_pixel(x, y)
			n += int(maxf(p.r, maxf(p.g, p.b)) > 0.98 and minf(p.r, minf(p.g, p.b)) < 0.01)
	return n


## Image de la page d'accueil (assets/accueil/accueil.jpg) : le Cervin au-dessus du village (station zermatt).
func _v_affiche() -> void:
	var d := main.world.station
	var cervin := Vector2((7.6586 - float(d.doc.lon)) * 111320.0 * cos(deg_to_rad(float(d.doc.lat))), -(45.9763 - float(d.doc.lat)) * 111320.0)
	var choix := []
	for r in main.world.activities.runs:
		var pts: Array = r.points
		for i in range(6, pts.size() - 6, 3):
			var bas: Vector2 = (pts[i + 2] - pts[i]).normalized()
			var vers: Vector2 = cervin - pts[i]
			if d.height_at(pts[i + 2].x, pts[i + 2].y) > d.height_at(pts[i].x, pts[i].y) - 4.0 or vers.length() > 9000.0:
				continue
			choix.append([absf(bas.angle_to(vers)) + vers.length() / 20000.0, pts[i], bas, vers.normalized(), r.name])
	choix.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var vus := {}
	for c: Array in choix:
		if vus.has(c[4]) or vus.size() >= 5:
			continue
		vus[c[4]] = true
		_play()
		main._fade.visible = false
		main._ui.visible = false
		main.place(Vector3(c[1].x, 0, c[1].y), Vector3(c[2].x, 0, c[2].y))
		if vus.size() < 5:
			continue
		var s := main.skier
		var f := Vector3(c[3].x, 0, c[3].y)
		var cote := f.cross(Vector3.UP).normalized()
		main.cam.fov = 48.0
		var de: Vector3 = s.pos - f * 9.0 - cote * 2.4 + Vector3(0, 3.4, 0)
		await _look(de, de + f * 100.0 + Vector3(0, 6.0, 0), SkyCycle.Weather.CLAIR, 9.6)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/accueil.jpg" % out, 0.92)
		main._ui.visible = true
