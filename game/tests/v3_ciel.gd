extends "res://tests/shots.gd"
## Contrôles du ciel et des ombres :
## godot --fixed-fps 60 --path game res://tests/v3_ciel.tscn -- <station> <dossier> <vue,vue…> [cle=valeur…]
## Vues : stable (caméra fixe, ombres d'arbres), travelling (caméra qui avance, soleil figé).
## Les clés changent une propriété du soleil, pour comparer deux réglages sans toucher au code.
## Papillotement = variation d'une image à l'autre moins le vrai déplacement, en niveaux sur 255.

const FRAMES := 90
const STEP := 4          ## un pixel sur quatre dans chaque sens

var tweaks := {}


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	id = a[0]
	out = a[1]
	for s in a.slice(3):
		var kv := s.split("=")
		tweaks[kv[0]] = str_to_var(kv[1])
	Save.persistent = false
	Save.progress = {"derniere": id}
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	main.set_process_unhandled_input(false)
	while not main.loaded():
		await get_tree().process_frame
	main.world.sky.auto_weather = false
	_play()
	main._fade.visible = false
	main.hud.visible = false
	main.model.visible = false
	for key: String in tweaks:
		(main.world.sky if key in main.world.sky else main.world.sky._sun).set(key, tweaks[key])
	for w in a[2].split(","):
		await call("_v_" + w)
	get_tree().quit()


## Clairière à l'ombre d'arbres : caméra à 4 m, tournée vers le sol où leurs ombres tombent.
func _edge_view() -> Array[Vector3]:
	var d := main.world.station
	var from := main.world.spawn()
	var light := main.world.sky.light_dir
	var toward := Vector2(light.x, light.z).normalized()
	for r in range(20, 2500, 15):
		for i in 24:
			var q := Vector2(from.x, from.z) + Vector2.from_angle(TAU * i / 24.0) * r
			if not d.inside(q.x, q.y, 200.0) or _tree_count(q) > 0 or d.normal_at(q.x, q.y).y < 0.93:
				continue
			var near := 0
			for m: float in [8.0, 14.0, 20.0]:
				near += _tree_count(q + toward * m)
			if near < 3:
				continue
			for turn: float in [1.0, -1.0]:
				var side := toward.rotated(turn * PI * 0.42)
				if _tree_count(q + side * 12.0) + _tree_count(q + side * 7.0) == 0:
					return [d.ground(q.x + side.x * 12.0, q.y + side.y * 12.0) + Vector3.UP * 4.0, d.ground(q.x, q.y)]
	return []


func _tree_count(p: Vector2) -> int:
	return main.world.station.trees_near(p.x, p.y).filter(func(t: Vector3) -> bool: return Vector2(t.x, t.y).distance_to(p) < 4.0).size()


func _calm(hour: float) -> void:
	var sky := main.world.sky
	sky.hour = hour
	sky.set_weather(SkyCycle.Weather.CLAIR, true)
	sky._now[SkyCycle.WIND] = 0.0
	sky._now[SkyCycle.GUST] = 0.0


## Avance le monde sans vent : seul le soleil bouge.
func _tick(cam: Camera3D, dt: float) -> void:
	var sky := main.world.sky
	sky._now[SkyCycle.WIND] = 0.0
	sky._now[SkyCycle.GUST] = 0.0
	main.world.advance(dt, cam.global_position)
	main.world.update_view(cam)
	await RenderingServer.frame_post_draw


func _grab() -> Image:
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


func _v_stable() -> void:
	main.set_process(false)
	main.set_physics_process(false)
	var cam := get_viewport().get_camera_3d()
	for hour: float in [9.0, 12.4, 16.6]:
		_calm(hour)
		var v := _edge_view()
		if v.is_empty():
			print("%s : pas de clairière trouvée à %d h" % [id, int(hour)])
			continue
		cam.look_at_from_position(v[0], v[1])
		main.world.sky.speed = 1.0
		for i in 40:
			await _tick(cam, 1.0 / 60.0)
		var before := PackedByteArray()
		var first := PackedByteArray()
		var moved := PackedInt32Array()
		var img: Image
		for f in FRAMES:
			await _tick(cam, 1.0 / 60.0)
			img = _grab()
			if f == 0:
				img.save_png("%s/%s_stable_%d.png" % [out, id, int(hour)])
			var px := _thin(img)
			if f == 0:
				first = px
				moved.resize(px.size())
			else:
				for i in px.size():
					moved[i] += absi(px[i] - before[i])
			before = px
		var sum := 0
		var peak := 0
		var bad := 0
		var map := PackedByteArray()
		for i in moved.size():
			var extra := moved[i] - absi(before[i] - first[i])
			sum += extra
			peak = maxi(peak, extra)
			bad += int(extra > 60)
			map.append(mini(extra, 255))
		print("STABLE %s %02d h : papillotement %.2f par pixel sur %d images, pire %d, pixels instables %.2f %%" % [
			id, int(hour), float(sum) / moved.size(), FRAMES, peak, 100.0 * bad / moved.size()])
		Image.create_from_data(img.get_width() / STEP, img.get_height() / STEP, false, Image.FORMAT_L8, map).save_png("%s/%s_carte_%d.png" % [out, id, int(hour)])


func _thin(img: Image) -> PackedByteArray:
	img = img.duplicate()
	img.convert(Image.FORMAT_L8)
	img.resize(img.get_width() / STEP, img.get_height() / STEP, Image.INTERPOLATE_NEAREST)
	return img.get_data()


## La caméra glisse de 6 m, soleil figé. On suit des points du sol : leur clarté ne doit pas osciller.
## La même passe sans ombre donne le bruit dû au reste (pinceau, neige) ; seul l'écart compte.
func _v_travelling() -> void:
	main.set_process(false)
	main.set_physics_process(false)
	_calm(10.0)
	main.world.sky.speed = 0.0
	var v := _edge_view()
	if v.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	var side := (v[1] - v[0]).cross(Vector3.UP).normalized()
	var sun := main.world.sky._sun
	var points: Array[Vector3] = []
	var flat := Vector3(v[1].x - v[0].x, 0, v[1].z - v[0].z).normalized()
	for i in 3000:
		var p := v[0] + flat * randf_range(6.0, 60.0) + side * randf_range(-20.0, 20.0)
		points.append(main.world.station.ground(p.x, p.z))
	var results := PackedFloat32Array()
	for shadow: bool in [true, false]:
		sun.shadow_enabled = shadow
		var last := PackedFloat32Array()
		var sum := 0.0
		var count := 0
		for f in FRAMES + 10:
			cam.look_at_from_position(v[0] + side * (f / float(FRAMES) - 0.5) * 6.0, v[1] + side * (f / float(FRAMES) - 0.5) * 6.0)
			await _tick(cam, 1.0 / 60.0)
			if f < 10:
				continue
			var img := _grab()
			if f == 50:
				img.save_png("%s/%s_travelling_%s.png" % [out, id, "ombre" if shadow else "sans"])
			var now := PackedFloat32Array()
			for p in points:
				var s := cam.unproject_position(p) * Vector2(img.get_size()) / get_viewport().get_visible_rect().size
				var ok := not cam.is_position_behind(p) and Rect2(Vector2.ONE, Vector2(img.get_size()) - Vector2(3, 3)).has_point(s)
				now.append(img.get_pixel(int(s.x), int(s.y)).get_luminance() * 255.0 if ok else -1.0)
			if not last.is_empty():
				for i in now.size():
					if now[i] >= 0.0 and last[i] >= 0.0:
						sum += absf(now[i] - last[i])
						count += 1
			last = now
		results.append(sum / maxi(count, 1))
	sun.shadow_enabled = true
	print("TRAVELLING %s : variation par image %.2f avec ombres, %.2f sans, écart %.2f" % [id, results[0], results[1], results[0] - results[1]])
