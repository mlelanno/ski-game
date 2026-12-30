extends "res://tests/shots.gd"
## Fluidité réelle : godot --path game res://tests/perf.tscn -- <station[:qualité[:neige]],...> [qualité 0..3] [neige]
## Plusieurs mesures dans un seul lancement : la file d'attente n'est bloquée qu'une fois.
## « station@0 » : la même descente sans personne dans la station (part de la foule, 1 = normale).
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
	main.world.sky.hour = 11.0
	main.world.foule._part = part
	get_viewport().use_occlusion_culling = not OS.get_cmdline_user_args().has("sans_occlusion")
	if neige:
		main.world.sky.set_weather(1, true)
	for i in 60:
		await get_tree().process_frame
	var times := PackedFloat32Array()
	var total := 0.0
	while total < 12.0:
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var dt := (Time.get_ticks_usec() - t0) / 1e6
		main.controls.tuck = 0.5
		main.controls.steer = _follow() + sin(total * 1.6) * 0.6
		main._glide_step(minf(dt, 0.05))
		main.cam.follow(main.skier.pos, main.skier.yaw, main.skier.speed(), minf(dt, 0.05))
		times.append(dt)
		total += dt
	times.sort()
	var worst := times[int(times.size() * 0.99)]
	print("PERF %s q%d : %.0f images/s en moyenne, %.0f au pire centile, %d primitives, %d appels, %.0f Mo vidéo" % [
		station + (" neige" if neige else "") + (" sans foule" if part == 0.0 else ""), Save.settings.quality, times.size() / total, 1.0 / worst,
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	main.queue_free()
	for i in 5:
		await get_tree().process_frame
