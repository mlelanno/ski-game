extends "res://tests/forest_shots.gd"
## Fluidité en forêt : godot res://tests/forest_perf.tscn -- <station> <qualité> [sans]
## Descend 12 s la piste la plus boisée ; « sans » masque la végétation, « detail » décompose les triangles.


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.progress = {"derniere": a[0]}
	Save.settings.quality = int(a[1])
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_play()
	main.world.sky.auto_weather = false
	var p := _wooded(0.2, 0.9)
	main.place(p[0], p[1])
	if "sans" in a:
		main.world.forest.visible = false
	for i in 90:
		await get_tree().process_frame
	var times := PackedFloat32Array()
	var total := 0.0
	var gpu := 0.0
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	var work := PackedFloat32Array()   # part du script : physique, caméra, végétation
	while total < 12.0:
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var dt := (Time.get_ticks_usec() - t0) / 1e6
		main.controls.tuck = 0.5
		main.controls.steer = _follow() + sin(total * 1.6) * 0.6
		main._glide_step(minf(dt, 0.05))
		main.cam.follow(main.skier.pos, main.skier.yaw, main.skier.speed(), minf(dt, 0.05))
		work.append((Time.get_ticks_usec() - t0) / 1e6 - dt)
		times.append(dt)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(view)
		total += dt
	times.sort()
	work.sort()
	var solids := Time.get_ticks_usec()
	for i in 20:
		main.world.station.solids_near(main.skier.pos.x + i * 64.0, main.skier.pos.z)
	print("pics : script %.1f ms au pire centile ; recherche d'obstacles %.2f ms par cellule neuve" % [work[int(work.size() * 0.99)] * 1000.0, (Time.get_ticks_usec() - solids) / 20000.0])
	print("PERF forêt %s q%d %s: %.0f images/s en moyenne, %.0f au pire centile, carte %.1f ms, %d primitives, %d appels, %d sujets proches, %.0f Mo vidéo" % [
		a[0], Save.settings.quality, "sans arbres " if "sans" in a else "", times.size() / total, 1.0 / times[int(times.size() * 0.99)], gpu / times.size(),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), main.world.forest.trees.count,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	if "detail" in a:
		var f: Forest = main.world.forest
		var parts := {"arbres": [f.trees], "petit sous-bois": [f.small], "grand sous-bois": [f.large], "imposteurs": f._far_nodes[0] + f._far_nodes[1]}
		for part: String in parts:
			await _count("sans " + part, parts[part])
		await _count("sans forêt", [f])
	get_tree().quit()


func _count(title: String, nodes: Array) -> void:
	for n: Node3D in nodes:
		n.visible = false
	for i in 6:
		await get_tree().process_frame
	print("   %s : %d primitives, %d appels" % [title, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	for n: Node3D in nodes:
		n.visible = true