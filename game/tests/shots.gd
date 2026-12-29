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
	main.place(Vector3(best.x, 0, best.y), Vector3(-best.x, 0, -best.y).normalized())
	main.cam.preset = 2
	await frames(30)
	main.cam.preset = 1

func _v_siege() -> void:
	_play()
	for l in main.world.lifts.lifts:
		if l.kind == "telesiege" and l.length > 600.0:
			main.board_lift(l, 0)
			main.ride_d = l.length * 0.45
			break
	main.cam.preset = 0
	await frames(40)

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
