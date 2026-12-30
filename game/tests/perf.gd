extends "res://tests/shots.gd"
## Fluidité réelle : godot --path game res://tests/perf.tscn -- <station[:qualité[:neige]],...> [qualité 0..3] [neige]
## Plusieurs mesures dans un seul lancement : la file d'attente n'est bloquée qu'une fois.
## « station@0 » : la même descente sans personne dans la station (part de la foule, 1 = normale).
## « station@1@nrs » : n = de nuit (18 h 30), r = marche dans la rue la mieux éclairée, s = sans routes, voitures ni lampes, a = avec et sans, en alternance.
## Descend 12 s en temps réel, sans synchronisation verticale, puis affiche les images/s.


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	for cas in a[0].split(","):
		var c := cas.split(":")
		var qualite := int(c[1]) if c.size() > 1 else (int(a[1]) if a.size() > 1 else 2)
		await _mesure(c[0], qualite, c.size() > 2 or a.size() > 2)
	get_tree().quit()


func _mesure(station: String, qualite: int, neige: bool) -> void:
	Save.persistent = false
	var part := float(station.get_slice("@", 1)) if "@" in station else 1.0
	var mode := station.get_slice("@", 2) if station.get_slice_count("@") > 2 else ""
	station = station.get_slice("@", 0)
	Save.progress = {"derniere": station}
	Save.settings.quality = qualite
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_play()
	main.world.sky.auto_weather = false
	main.world.sky.hour = 18.5 if "n" in mode else 11.0
	main.world.foule._part = part
	get_viewport().use_occlusion_culling = not OS.get_cmdline_user_args().has("sans_occlusion")
	if neige:
		main.world.sky.set_weather(1, true)
	var pas := Vector3.ZERO
	if "r" in mode:
		var e := main.world.eclairage
		var mieux := 0
		for c: Vector2i in e._cases:
			var l: Array = e._cases[c].filter(func(s: Eclairage.Source) -> bool: return s.vers == Vector3.ZERO)
			if l.size() > mieux:
				mieux = l.size()
				main.skier.pos = main.world.station.ground(l[0].p.x + 1.5, l[0].p.z)
		pas = Vector3(1.2, 0, 0)
	if "s" in mode:
		main.world.trafic._troncons.clear()
		main.world.trafic.voitures.clear()
		main.world.trafic.visible = false
		main.world.eclairage.visible = false
	for i in 60:
		await get_tree().process_frame
	var alterne := [PackedFloat32Array(), PackedFloat32Array()]     # avec, sans
	var routes := main.world.trafic._troncons
	var times := PackedFloat32Array()
	var total := 0.0
	while total < 12.0:
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var dt := (Time.get_ticks_usec() - t0) / 1e6
		main.controls.tuck = 0.5
		main.controls.steer = _follow() + sin(total * 1.6) * 0.6
		if pas == Vector3.ZERO:
			main._glide_step(minf(dt, 0.05))
		else:
			var q := main.skier.pos + pas * dt
			main.skier.pos = main.world.station.ground(q.x, q.z)   # le monde avance dans main
		main.cam.follow(main.skier.pos, main.skier.yaw, main.skier.speed(), minf(dt, 0.05))
		times.append(dt)
		if "a" in mode:
			var sans := int(total) % 2
			if fposmod(total, 1.0) > 0.25:                      # le temps que l'image se stabilise
				alterne[sans].append(dt * 1000.0)
			main.world.trafic._troncons = [] if sans else routes
			main.world.trafic.visible = sans == 0
			main.world.eclairage.visible = sans == 0
		total += dt
	if "a" in mode:
		alterne[0].sort()
		alterne[1].sort()
		var m := [alterne[0][alterne[0].size() / 2], alterne[1][alterne[1].size() / 2]]
		print("PERF %s %s : médiane %.2f ms avec routes et lampes, %.2f ms sans, écart %.2f ms" % [station, mode, m[0], m[1], m[0] - m[1]])
	times.sort()
	var worst := times[int(times.size() * 0.99)]
	print("PERF %s q%d : %.0f images/s en moyenne, %.0f au pire centile, %d primitives, %d appels, %.0f Mo vidéo" % [
		station + (" neige" if neige else "") + (" sans foule" if part == 0.0 else "") + (" " + mode if mode else ""), Save.settings.quality, times.size() / total, 1.0 / worst,
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	main.queue_free()
	for i in 5:
		await get_tree().process_frame
