extends "res://tests/shots.gd"
## Fluidité réelle : godot --path game res://tests/perf.tscn -- <station> <qualité 0..3> [neige] [sans_occlusion]
## Descend 12 s en temps réel, sans synchronisation verticale, puis affiche les images/s.


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.progress = {"derniere": a[0]}
	Save.settings.quality = int(a[1]) if a.size() > 1 else 2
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
	get_viewport().use_occlusion_culling = not a.has("sans_occlusion")
	if a.has("neige"):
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
		a[0], Save.settings.quality, times.size() / total, 1.0 / worst,
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	get_tree().quit()
