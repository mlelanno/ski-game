extends "res://tests/shots.gd"
## Captures de l'eau : godot res://tests/water_shots.tscn -- <station> <dossier> vue,vue
## Vues : lac_pres, lac_rive, lac_loin, lac_soir, lac_nuit, lac_tempete, lac_bouche, trou,
## torrent, torrent_pres, torrent_loin, torrent_soir, torrent_haut, pont, ruisseau, cascade, cascade_loin,
## modeles, modeles_dos (tous les objets de l'eau), cout (images/s sur un lac selon les reflets).

var _water: Water


func _aim(from: Vector3, at: Vector3, fov := 55.0) -> void:
	var floor_ := main.world.station.height_at(from.x, from.z) + 0.5
	from.y = maxf(from.y, floor_)
	main.cam.global_position = from
	main.cam.look_at(at)
	main.cam.fov = fov
	_water.load_around(from, 240.0)
	# Quelques images suffisent : découpe, ombres et reflets se mettent à jour.
	for i in 14:
		await get_tree().process_frame


func _start(hour: float, weather := 0) -> void:
	_play()
	_water = main.world.water
	main.place(main.world.spawn(), main.world.spawn_heading())
	main.start_photo()
	main._photo_hint.visible = false
	for n in main.world.find_children("*", "Label3D", true, false):
		(n as Label3D).visible = false
	main.world.sky.hour = hour
	main.world.sky.set_weather(weather, true)
	_water.cover = 0.86 if weather == 1 else 0.5
	for m in _water._mats:
		var s := main.world.sky.env.sky.sky_material as ShaderMaterial
		_water._paint_one(m, s.get_shader_parameter("zenith"), s.get_shader_parameter("horizon"), s.get_shader_parameter("sun_dir"))
	await get_tree().process_frame


## Le lac de la station s'il est connu, sinon un grand lac proche du domaine.
func _lake() -> WaterLake:
	var best: WaterLake
	var score := -INF
	for l in _water.lakes:
		if l.name_ in ["Lac de Tignes", "Theodulsee"]:
			return l
		var c := l.rect.get_center()
		var s := sqrt(l.rect.get_area()) - c.length() * 0.12
		if s > score and l.rect.size.length() < 1600.0:
			score = s
			best = l
	return best


## Point du lac à `wanted` mètres de la rive, côté opposé au soleil du matin.
func _spot(l: WaterLake, wanted: float) -> Vector3:
	var best := Vector2.ZERO
	var gap := INF
	for j in range(0, l.h, 2):
		for i in range(0, l.w, 2):
			var p := l._at(i, j)
			var v := l.sample(p.x, p.y)
			var g := absf(v.x - wanted) + (1.0 if p.distance_to(l.rect.get_center()) > 400.0 else 12.0 * _water.snow_on(p.x, p.y, v)) + p.distance_to(l.rect.get_center()) * 0.02 + v.y * 20.0 + v.z * 50.0
			if v.x > 0.5 and g < gap:
				gap = g
				best = p
	return Vector3(best.x, l.level, best.y)


func _lake_view(back: float, up: float, shore: float) -> void:
	var l := _lake()
	var at := _spot(l, shore)
	var sun := main.world.sky.sun_direction()
	var d := Vector3(sun.x, 0, sun.z).normalized().rotated(Vector3.UP, 0.5)
	await _aim(at - d * back + Vector3.UP * up, at + d * 6.0)


func _v_lac_pres() -> void:
	await _start(10.5)
	await _lake_view(4.0, 1.7, 26.0)


func _v_lac_dessus() -> void:
	await _start(12.5)
	await _lake_view(9.0, 14.0, 26.0)


func _v_lac_rive() -> void:
	await _start(10.5)
	var l := _lake()
	var at := _spot(l, 3.0)
	var g := Vector3(l.sample(at.x + 3.0, at.z).x - l.sample(at.x - 3.0, at.z).x, 0, l.sample(at.x, at.z + 3.0).x - l.sample(at.x, at.z - 3.0).x).normalized()
	var t := g.cross(Vector3.UP)
	await _aim(at + g * 5.0 - t * 7.0 + Vector3.UP * 2.2, at - g * 1.5 + t * 7.0)


func _v_lac_loin() -> void:
	await _start(10.5)
	var l := _lake()
	var c := l.rect.get_center()
	var size := l.rect.size.length()
	await _aim(Vector3(c.x, l.level + size * 0.42, c.y + size * 0.75), Vector3(c.x, l.level, c.y))


func _v_lac_soir() -> void:
	await _start(17.0)
	await _lake_view(6.0, 2.0, 40.0)


func _v_lac_nuit() -> void:
	await _start(22.0)
	await _lake_view(6.0, 2.0, 40.0)


func _v_lac_tempete() -> void:
	await _start(11.0, 1)
	await _lake_view(6.0, 2.0, 26.0)


func _v_lac_bouche() -> void:
	await _start(10.5)
	var best := Vector3.INF
	var home: WaterLake
	for l in _water.lakes:
		if l.rect.size.length() > 1600.0:
			continue
		for j in range(0, l.h):
			for i in range(0, l.w):
				var k := (j * l.w + i) * 3
				if l.data[k] > 1.0 and l.data[k + 1] > 0.8:
					var p := l._at(i, j)
					if best == Vector3.INF or p.length() < Vector2(best.x, best.z).length():
						best = Vector3(p.x, l.level, p.y)
						home = l
	if home == null:
		return
	var g := Vector3(home.sample(best.x + 6.0, best.z).x - home.sample(best.x - 6.0, best.z).x, 0, home.sample(best.x, best.z + 6.0).x - home.sample(best.x, best.z - 6.0).x).normalized()
	await _aim(best + g * 13.0 + Vector3.UP * 4.0, best)


func _v_trou() -> void:
	await _start(10.5)
	var at := _spot(_lake(), 22.0)
	_water.fx.crack(at + Vector3(3.5, 0, -1.0), 1.0, _lake())
	_water.break_ice(at, 1.9)
	await _aim(at + Vector3(-3.6, 2.3, 3.6), at + Vector3(0.6, 0, -0.4))
	for i in 70:
		_water.advance(1.0 / 60.0, at)
		await get_tree().process_frame


func _reach(river: bool) -> WaterReach:
	var best: WaterReach
	var score := -INF
	for r in _water.reaches:
		if r.river != river:
			continue
		r.profile(main.world.station)
		var s := minf(r.axis.size(), 70.0) * 0.3 + minf(r.y[0] - r.y[-1], 9.0) * 2.0 + r.width * 2.0 - r.center.length() * 0.002
		if s > score:
			score = s
			best = r
	return best


func _reach_view(r: WaterReach, along: float, up: float, ahead: float) -> void:
	if r == null:
		return
	var n := r.axis.size()
	var i := clampi(int(n * along), 0, n - 1)
	var j := clampi(i - int(ahead), 0, n - 1)
	var a := r.axis[i]
	var b := r.axis[j]
	await _aim(Vector3(a.x, r.y[i] + up, a.y), Vector3(b.x, r.y[j] + 0.2, b.y))


func _v_torrent() -> void:
	await _start(12.0)
	await _reach_view(_reach(true), 0.75, 3.4, 16.0)


func _v_torrent_pres() -> void:
	await _start(12.0)
	await _reach_view(_reach(true), 0.55, 1.5, 7.0)


func _v_torrent_soir() -> void:
	await _start(16.8)
	await _reach_view(_reach(true), 0.75, 3.4, 16.0)


func _v_torrent_loin() -> void:
	await _start(12.0)
	var r := _reach(true)
	if r:
		var s := Vector2(r.dir[0].y, -r.dir[0].x)
		var c := r.center + s * 130.0 + r.dir[0] * 90.0
		await _aim(Vector3(c.x, r.y[0] + 75.0, c.y), Vector3(r.center.x, r.y[0], r.center.y))


func _v_ruisseau() -> void:
	await _start(12.0)
	await _reach_view(_reach(false), 0.98, 2.6, 12.0)


func _fall_view(back: float, up: float) -> void:
	if _water.falls.is_empty():
		return
	var f := _water.falls[0]
	for o in _water.falls:   # une belle chute, pas trop loin des pistes
		if minf(o.top.y - o.bottom.y, 40.0) - o.center.length() * 0.003 > minf(f.top.y - f.bottom.y, 40.0) - f.center.length() * 0.003:
			f = o
	print("chute ", f.top, " ", f.bottom, " l=", f.width)
	var d := Vector3(f.bottom.x - f.top.x, 0, f.bottom.z - f.top.z).normalized()
	var mid := (f.top + f.bottom) * 0.5
	await _aim(f.bottom + d * back + d.cross(Vector3.UP) * back * 0.35 + Vector3.UP * up, f.bottom.lerp(mid, 0.75), 62.0)
	for i in 40:
		await get_tree().process_frame


func _v_cascade() -> void:
	await _start(12.0)
	await _fall_view(19.0, 5.0)


func _v_cascade_loin() -> void:
	await _start(12.0)
	await _fall_view(90.0, 25.0)


## Toute une rivière vue de haut : on y lit la continuité du ruban.
func _v_torrent_haut() -> void:
	await _start(12.0)
	var r := _reach(true)
	if r:
		await _aim(Vector3(r.axis[-1].x, r.y[-1] + 45.0, r.axis[-1].y), Vector3(r.axis[0].x, r.y[0], r.axis[0].y), 65.0)


func _v_pont() -> void:
	await _start(12.0)
	var best: WaterReach
	for r in _water.reaches:
		if r.river and r.up == WaterReach.End.BRIDGE and r.axis.size() > 30 and (best == null or r.center.length() < best.center.length()):
			best = r
	if best:
		var a := best.axis[14]
		await _aim(Vector3(a.x, best.y[14] + 2.2, a.y), Vector3(best.axis[0].x, best.y[0] + 0.6, best.axis[0].y))


func _models(turn: float) -> void:
	await _start(12.0)
	var at := _spot(_lake(), 40.0)
	var x := -9.0
	for n: String in ["rocher_1", "rocher_2", "rocher_3", "rocher_4", "rocher_5", "bloc_1", "bloc_2", "plaque_1", "plaque_2", "plaque_3", "stalactites_1", "stalactites_2", "stalactites_3"]:
		var m := MeshInstance3D.new()
		m.mesh = WaterMesh.model(n)
		m.material_override = _water.mat_rock if n.begins_with("rocher") else (_water.mat_floe if n.begins_with("plaque") else _water.mat_ice)
		main.world.add_child(m)
		var row := 0.0 if x < 4.0 else 3.5
		var high := 0.45 if n.begins_with("rocher") or n.begins_with("bloc") else (0.2 if n.begins_with("plaque") else 1.4)
		m.global_position = at + Vector3(fposmod(x + 9.0, 13.0) - 6.0, high, -row)
		m.rotation.y = turn
		x += 2.2
	await _aim(at + Vector3(0, 2.6, 7.0), at + Vector3(0, 0.4, -1.0), 62.0)


func _v_modeles() -> void:
	await _models(0.0)


func _v_modeles_dos() -> void:
	await _models(2.4)


func _v_cout() -> void:
	await _start(12.0)
	await _lake_view(30.0, 4.0, 30.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for mode: int in [0, 2, 0, 2]:
		_water.plane.enabled = mode == 2
		for i in 30:
			await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		for i in 240:
			await get_tree().process_frame
		print("COUT reflets %d : %.2f ms par image, plan %s" % [mode, (Time.get_ticks_usec() - t0) / 240000.0, "actif" if _water.plane.lake else "éteint"])
