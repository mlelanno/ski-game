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
		for o: Object in [main.world.sky, main.world.sky._sun, main.world.sky.env]:
			if key in o:
				o.set(key, tweaks[key])
				break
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


## Station vue du départ et vers le village, à quatre heures : planche à relire.
func _v_heures() -> void:
	await _sheet("heures", [[0, 7.7], [0, 9.0], [0, 12.4], [0, 16.6], [0, 17.6], [0, 21.0]])


func _v_meteos() -> void:
	await _sheet("meteos", [[1, 11.0], [2, 11.0], [3, 11.0], [4, 11.0], [5, 11.0], [6, 11.0]])


func _sheet(title: String, looks: Array) -> void:
	main.set_process(false)
	main.set_physics_process(false)
	main.model.visible = true
	var cam := get_viewport().get_camera_3d()
	var at := main.skier.pos
	var ahead := main.skier.forward()
	var side := ahead.cross(Vector3.UP)
	var w := 960
	var h := 540
	var sheet := Image.create(w * 2, h * 3, false, Image.FORMAT_RGB8)
	for i in looks.size():
		main.world.sky.speed = 0.0
		main.world.sky.hour = looks[i][1]
		main.world.sky.set_weather(looks[i][0], true)
		var eye := at - ahead * 7.0 + side * 2.0 + Vector3.UP * 3.0
		eye.y = maxf(eye.y, main.world.station.height_at(eye.x, eye.z) + 2.0)
		cam.look_at_from_position(eye, at + ahead * 12.0 + Vector3.UP * 1.5)
		for f in 40:
			main.world.advance(1.0 / 60.0, at)
			main.world.update_view(cam)
			await RenderingServer.frame_post_draw
		var img := _grab()
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, w, h), Vector2i(i % 2 * w, i / 2 * h))
	sheet.save_jpg("%s/%s_%s.jpg" % [out, id, title], 0.92)


## Rue et toits du plus gros village, à trois heures : ombres sur les murs et sur les toits.
func _v_murs() -> void:
	var w := 960
	var h := 540
	var sheet := Image.create(w * 2, h * 3, false, Image.FORMAT_RGB8)
	for col in 2:
		if col == 0:
			await _bati(2.4, 26.0)
		else:
			await _bati(16.0, 60.0, 1.0)
		main.world.sky.speed = 0.0
		for row in 3:
			main.world.sky.hour = [9.85, 12.4, 16.2][row]
			main.world.sky.apply()
			for f in 30:
				await RenderingServer.frame_post_draw
			var img := _grab()
			if col == 0:
				img.save_png("%s/%s_mur_%d.png" % [out, id, row])
			img.resize(w, h, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, w, h), Vector2i(col * w, row * h))
	sheet.save_jpg("%s/%s_murs.jpg" % [out, id], 0.92)


## Les 24 heures par les 7 temps : l'image reste lisible, ni bouchée ni brûlée.
func _v_balayage() -> void:
	main.set_process(false)
	main.set_physics_process(false)
	main.model.visible = true
	var sky := main.world.sky
	var cam := get_viewport().get_camera_3d()
	var at := main.skier.pos
	var ahead := main.skier.forward()
	var eye := at - ahead * 7.0 + Vector3.UP * 3.0
	eye.y = maxf(eye.y, main.world.station.height_at(eye.x, eye.z) + 2.0)
	cam.look_at_from_position(eye, at + ahead * 12.0 + Vector3.UP * 1.5)
	sky.speed = 0.0
	var bad := PackedStringArray()
	var lows := PackedFloat32Array()
	var highs := PackedFloat32Array()
	for w in 7:
		var low := 255.0
		var high := 0.0
		for h in 24:
			sky.hour = h + 0.5
			sky.set_weather(w, true)
			for f in 8:
				main.world.advance(1.0 / 60.0, at)
				main.world.update_view(cam)
				await RenderingServer.frame_post_draw
			var px := _thin(_grab())
			var sum := 0
			var burnt := 0
			var black := 0
			for v in px:
				sum += v
				burnt += int(v >= 253)
				black += int(v <= 6)
			var mean := float(sum) / px.size()
			low = minf(low, mean)
			high = maxf(high, mean)
			if mean < 30.0 or mean > 225.0 or burnt > px.size() / 50 or black > px.size() / 50:
				bad.append("%s %dh30 (clarté %.0f, brûlé %.1f %%, bouché %.1f %%)" % [SkyCycle.WEATHER_NAMES[w], h, mean, 100.0 * burnt / px.size(), 100.0 * black / px.size()])
		lows.append(snappedf(low, 1.0))
		highs.append(snappedf(high, 1.0))
	print("BALAYAGE %s : 168 cas, %d hors bornes ; clarté la plus basse par temps %s, la plus haute %s" % [id, bad.size(), str(lows), str(highs)])
	for b in bad:
		print("  HORS BORNES " + b)


## Les bords de l'écran ont la même clarté que leurs voisins, avec chaque effet coupé tour à tour.
func _v_bord() -> void:
	main.set_process(false)
	main.set_physics_process(false)
	_calm(9.85)
	var cam := get_viewport().get_camera_3d()
	var env := main.world.sky.env
	for off: String in ["rien", "ssao_enabled", "ssr_enabled", "volumetric_fog_enabled", "glow_enabled", "msaa", "brume"]:
		var kept: Variant = env.get(off) if off in env else null
		var msaa := get_viewport().msaa_3d
		if off in env:
			env.set(off, false)
		elif off == "msaa":
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		main.world.sky._fog_node.visible = off != "brume"
		for f in 20:
			await _tick(cam, 1.0 / 60.0)
		var img := _grab()
		var worst := 0.0
		for x in range(0, img.get_width(), 4):
			var y := img.get_height() - 1
			worst += absf(img.get_pixel(x, y).get_luminance() - img.get_pixel(x, y - 1).get_luminance()) * 1020.0 / img.get_width()
		print("BORD %s sans %s : écart de la dernière ligne %.1f / 255" % [id, off, worst])
		if off in env:
			env.set(off, kept)
		get_viewport().msaa_3d = msaa
		main.world.sky._fog_node.visible = true


## Fondu demandé par un menu : la clarté de l'image change sans à-coup, et l'arrivée est exacte.
func _v_fondu() -> void:
	main.set_process(false)
	main.set_physics_process(false)
	var sky := main.world.sky
	var cam := get_viewport().get_camera_3d()
	for c: Array in [[10.0, 0, 21.0, 0], [21.0, 0, 9.0, 1], [16.0, 0, 16.0, 4], [12.0, 4, -1.0, 0]]:
		sky.fade_to(c[0], c[1], 0.0)
		for f in 30:
			main.world.update_view(cam)
			await RenderingServer.frame_post_draw
		sky.fade_to(c[2], c[3], 6.0)
		var last := -1.0
		var worst := 0.0
		var when := ""
		for f in 370:   # monde en pause : seul _process du ciel avance
			main.world.update_view(cam)
			await RenderingServer.frame_post_draw
			var img := _grab()
			img.resize(64, 36, Image.INTERPOLATE_BILINEAR)
			img.convert(Image.FORMAT_L8)
			var light := 0.0
			for px in img.get_data():
				light += px / 2304.0
			if last >= 0.0 and absf(light - last) > worst:
				worst = absf(light - last)
				when = "image %d, %s, %.0f -> %.0f" % [f, sky.clock(), last, light]
			last = light
		var there := absf(wrapf(sky.hour - (c[2] if c[2] >= 0.0 else c[0]), -12.0, 12.0)) < 0.001 and sky._now == PackedFloat32Array(SkyCycle.WEATHER[c[3]])
		print("FONDU %s %s : plus grand saut de clarté %.2f / 255 (%s), arrivée %s" % [id, str(c), worst, when, "exacte" if there else "FAUSSE"])


## Caméra derrière le skieur, à 20 m/s : le décor file, le skieur reste net. Une image avec, une sans.
func _v_flou() -> void:
	main.set_process(false)
	main.set_physics_process(false)
	main.model.visible = true
	_calm(10.5)
	var cam := get_viewport().get_camera_3d()
	var d := main.world.station
	var from := main.skier.pos
	var ahead := main.skier.forward()
	for strength: float in [0.0, 0.25, 1.0]:
		var g := Graphics.values()
		g.motion_blur = strength
		main.world.sky.apply_graphics(g)
		for f in 40:
			var at := from + ahead * f / 3.0
			at = d.ground(at.x, at.z)
			main.model.global_position = at
			cam.look_at_from_position(at - ahead * 5.0 + Vector3.UP * 2.2, at + ahead * 6.0 + Vector3.UP * 1.0)
			main.world.advance(1.0 / 60.0, at)
			main.world.update_view(cam)
			await RenderingServer.frame_post_draw
		_grab().save_png("%s/%s_flou_%d.png" % [out, id, int(strength * 100)])


## Sous-bois à contre-jour, matin et soir, sans puis avec la brume éclairée : les rayons passent entre les troncs.
func _v_rayons() -> void:
	await _compare("rayons", "volumetric", [0, 1, 2], [8.6, 15.9], func() -> void:
		var d := main.world.station
		var from := main.world.spawn()
		var light := main.world.sky.light_dir
		var toward := Vector2(light.x, light.z).normalized()
		for r in range(20, 2500, 15):
			for i in 24:
				var q := Vector2(from.x, from.z) + Vector2.from_angle(TAU * i / 24.0) * r
				if not d.inside(q.x, q.y, 200.0) or _tree_count(q) + _tree_count(q + toward * 5.0) > 0:
					continue
				var near := 0
				for m: float in [12.0, 19.0, 26.0, 33.0]:
					near += _tree_count(q + toward * m)
				if near >= 5:
					var eye := d.ground(q.x, q.y) + Vector3.UP * 1.8
					get_viewport().get_camera_3d().look_at_from_position(eye, eye + Vector3(toward.x, 0.12, toward.y) * 10.0)
					return
		print("RAYONS %s : pas de sous-bois trouvé" % id))


## Façade de près : vitres et métaux, sans puis avec les reflets d'écran.
func _v_reflets() -> void:
	await _bati(2.0, 11.0, 2.4)
	await _compare("reflets", "reflections", [0, 1, 2], [10.0, 16.2], func() -> void: pass)


## Planche : une ligne par niveau du réglage, une colonne par heure ; dit la part d'image changée.
func _compare(title: String, key: String, levels: Array, hours: Array, aim: Callable) -> void:
	main.set_process(false)
	main.set_physics_process(false)
	var cam := get_viewport().get_camera_3d()
	var w := 960
	var h := 540
	var sheet := Image.create(w * hours.size(), h * levels.size(), false, Image.FORMAT_RGB8)
	for col in hours.size():
		_calm(hours[col])
		main.world.sky.speed = 0.0
		aim.call()
		var before := PackedByteArray()
		for row in levels.size():
			var g := Graphics.values()
			g[key] = levels[row]
			main.world.sky.apply_graphics(g)
			for f in 40:
				await _tick(cam, 1.0 / 60.0)
			var img := _grab()
			var px := _thin(img)
			var changed := 0
			for i in before.size():
				changed += int(absi(px[i] - before[i]) > 3)
			before = px
			if row > 0:
				print("%s %s %.1f h, niveau %s : %.1f %% de l'image change" % [title.to_upper(), id, hours[col], str(levels[row]), 100.0 * changed / px.size()])
			img.resize(w, h, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, w, h), Vector2i(col * w, row * h))
	sheet.save_jpg("%s/%s_%s.jpg" % [out, id, title], 0.92)

## Coût de chaque réglage, en ms de carte graphique, et part de l'image qu'il change (doit être visible).
func _v_couts() -> void:
	main.set_process(false)
	main.set_physics_process(false)
	main.model.visible = true
	_calm(9.0)
	main.world.sky.speed = 0.0
	var v := _edge_view()
	var cam := get_viewport().get_camera_3d()
	if not v.is_empty():
		cam.look_at_from_position(v[0], v[1] + (v[1] - v[0]) * 0.6)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	Save.settings.quality = 2
	var usual := Graphics.values()
	usual.motion_blur = 0.0
	for key: String in ["shadows", "shadow_distance", "ambient_occlusion", "volumetric", "reflections", "bloom", "motion_blur", "brightness"]:
		var levels: Array = Graphics.PRESETS.get(key, [0.0, 0.25, 1.0] if key == "motion_blur" else [0.8, 1.0, 1.2])
		var line := PackedStringArray()
		var before := PackedByteArray()
		for level: Variant in levels:
			var g := usual.duplicate()
			g[key] = level
			main.world.sky.apply_graphics(g)
			var ms := 0.0
			for f in 75:
				await _tick(cam, 1.0 / 60.0)
				if f >= 15:
					ms += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()) / 60.0
			var img := _grab()
			var px := _thin(img)
			var changed := 0
			for i in before.size():
				changed += int(absi(px[i] - before[i]) > 3)
			before = px
			line.append("%s : %.2f ms, change %.1f %%" % [str(level), ms, 100.0 * changed / px.size()])
			img.save_jpg("%s/%s_%s_%s.jpg" % [out, id, key, str(level)], 0.9)
		print("COUT %s %s | %s" % [id, key, " | ".join(line)])