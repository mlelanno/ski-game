extends "res://tests/perf.gd"
## Coût de chaque partie : godot --path game --resolution 1920x1080 res://tests/perf_neige.tscn -- <station> <qualité> [temps 0..6]
## Affiche les temps carte graphique et processeur, puis ce que coûte chaque élément coupé tour à tour.


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.progress = {"derniere": a[0]}
	Save.settings.quality = int(a[1])
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_play()
	var w := main.world
	w.sky.auto_weather = false
	w.sky.set_weather(int(a[2]) if a.size() > 2 else 0, true)
	sim(6.0, 0.5, 0.6)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await _measure("tout")
	w.sky._fog_node.visible = false
	await _measure("sans brume")
	w.sky._fog_node.visible = true
	w.terrain.visible = false
	await _measure("sans terrain")
	w.terrain.visible = true
	w.sky._sun.shadow_enabled = false
	await _measure("sans ombres")
	w.sky._sun.shadow_enabled = true
	w.sky.env.ssao_enabled = false
	await _measure("sans occlusion")
	w.sky.env.ssao_enabled = Save.settings.quality >= 2
	w.process_mode = Node.PROCESS_MODE_DISABLED
	for f in ["sky", "snow", "terrain", "view"]:
		var t0 := Time.get_ticks_usec()
		for i in 200:
			match f:
				"sky": w.sky.advance(0.01, main.skier.pos)
				"snow": w.snow.advance(0.01, main.skier.pos)
				"terrain": w.terrain.set_light(w.sky.light_dir)
				"view": w.terrain.update_view(get_viewport().get_camera_3d())
		print("%s : %.3f ms" % [f, (Time.get_ticks_usec() - t0) / 200000.0])
	get_tree().quit()


func _measure(label: String) -> void:
	var gpu := 0.0
	var cpu := 0.0
	var n := 240
	for i in 30:
		await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid())
	print("%-16s image %.2f ms, carte %.2f ms, rendu processeur %.2f ms" % [label, (Time.get_ticks_usec() - t0) / 1000.0 / n, gpu / n, cpu / n])
