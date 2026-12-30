extends Node
## Contrôles du lot neige, V3 : godot res://tests/v3_neige.tscn [-- station,station…]
## Traces, surface vue contre surface skiée, roche, bord de carte. Demande un affichage : les cartes
## sont relues telles que la carte graphique les a faites. Code de sortie 1 si un contrôle échoue.

const STATIONS := ["tignes_val_disere", "zermatt", "jackson_hole", "niseko", "poiana_brasov", "markstein"]
const SIDE := 128                 ## points comparés par essai : SIDE x SIDE

var _bad := 0
var _done := 0


func _ready() -> void:
	Save.persistent = false
	Save.settings.quality = 2
	seed(7)
	var args := OS.get_cmdline_user_args()
	for id: String in (args[0].split(",") if args.size() > 0 else PackedStringArray(STATIONS)):
		Tracks.memory.erase(id)
		var w := World.build(id)
		add_child(w)
		w.set_process(false)
		print("== ", id)
		await _surface(w)
		await _border(w)
		if id == STATIONS[0]:
			await _shine(w)
		_rock(w)
		_ride(w)
		if id == STATIONS[0]:
			await _tracks(w)
		w.free()
		await get_tree().process_frame
	print("%d contrôles, %d échecs" % [_done, _bad])
	get_tree().quit(int(_bad > 0))


func check(ok: bool, text: String) -> void:
	_done += 1
	_bad += int(not ok)
	print("  %s %s" % ["bien  " if ok else "ÉCHEC ", text])


# ---------------------------------------------------------------- outils

## Fait calculer `body` à la carte graphique pour chaque point (x, z, valeur du processeur) et rend le résultat.
## `code` : début du vrai shader, sans ses fonctions vertex, fragment et light.
func _on_gpu(code: String, from: ShaderMaterial, points: PackedVector3Array, body: String) -> Image:
	var floats := PackedFloat32Array()
	for p in points:
		floats.append_array([p.x, p.y, p.z, 1.0])
	floats.resize(SIDE * SIDE * 4)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = "shader_type canvas_item;\nrender_mode unshaded, blend_disabled;\n" + code \
		+ "\nuniform sampler2D points_tex : filter_nearest;\nvoid fragment() {\n\tvec3 q = texelFetch(points_tex, ivec2(FRAGCOORD.xy), 0).rgb;\n\t" + body + "\n}\n"
	for u: Dictionary in from.shader.get_shader_uniform_list():
		m.set_shader_parameter(u.name, from.get_shader_parameter(u.name))
	m.set_shader_parameter("points_tex", ImageTexture.create_from_image(
		Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBAF, floats.to_byte_array())))
	var v := SubViewport.new()
	v.size = Vector2i(SIDE, SIDE)
	v.use_hdr_2d = true
	v.transparent_bg = true
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var r := ColorRect.new()
	r.size = v.size
	r.material = m
	v.add_child(r)
	add_child(v)
	var out := await _read(v)
	v.queue_free()
	return out


func _read(v: SubViewport) -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return v.get_texture().get_image()


func _head(path: String) -> String:
	var code := FileAccess.get_file_as_string(path)
	code = code.substr(0, code.find("void vertex()"))
	return code.substr(code.find("//")).replace("#include \"", "#include \"res://shaders/")


func _draw(w: World, focus: Vector3) -> Image:
	w.tracks.advance(focus)
	return await _read(w.tracks.near)


# ---------------------------------------------------------------- hauteurs

## Ce que l'on voit est ce sur quoi on glisse : même surface dans le shader et dans le jeu, partout.
func _surface(w: World) -> void:
	var d := w.station
	for loose: float in [0.3, 0.8]:
		w.snow.loose = loose
		w.snow.advance(0.0, Vector3.ZERO)
		var pts := PackedVector3Array()
		for i in SIDE * SIDE:
			var x := randf_range(-0.97, 0.97) * d.half.x
			var z := randf_range(-0.97, 0.97) * d.half.y
			pts.append(Vector3(x, z, d.height_at(x, z) + w.snow.relief_at(x, z)))
		var img := await _on_gpu(_head("res://shaders/terrain.gdshader"), w.terrain.material, pts,
			"vec2 uv = grid_uv(q.xy); vec3 n = normal_lin(uv, 1.0); COLOR = vec4(height_at(q.xy) + snow_height(q.xy, snow_at(q.xy, uv, n)) - q.z, 0.0, 0.0, 1.0);")
		var worst := 0.0
		var over := 0
		var at := Vector3.ZERO
		for i in pts.size():
			var gap := absf(img.get_pixel(i % SIDE, i / SIDE).r)
			over += int(gap > 0.03)
			if gap > worst:
				worst = gap
				at = pts[i]
		check(worst < 0.08 and over < pts.size() / 500, "surface vue = surface skiée, neige %.1f m : %d points, écart maximal %.1f cm, %d au-dessus de 3 cm (%s)" % [loose, pts.size(), worst * 100.0, over, at])
	w.snow.loose = 0.3
	w.snow.advance(0.0, Vector3.ZERO)


## Le relief lointain part exactement du bord du domaine, sur les quatre côtés.
func _border(w: World) -> void:
	var d := w.station
	var pts := PackedVector3Array()
	for i in SIDE * SIDE:
		var t := randf_range(-1.0, 1.0)
		var side := i % 4
		var p := Vector2(t * d.half.x, d.half.y * (1.0 if side == 0 else -1.0)) if side < 2 else Vector2(d.half.x * (1.0 if side == 2 else -1.0), t * d.half.y)
		pts.append(Vector3(p.x, p.y, d.height_at(p.x, p.y)))
	var far: ShaderMaterial = w.terrain.materials()[1]
	var img := await _on_gpu("#include \"res://shaders/horizon.gdshaderinc\"\n", far, pts, "COLOR = vec4(ground_out(q.xy) - q.z, 0.0, 0.0, 1.0);")
	var worst := 0.0
	for i in pts.size():
		worst = maxf(worst, absf(img.get_pixel(i % SIDE, i / SIDE).r))
	check(worst < 0.1, "bord de carte raccordé : %d points sur 4 côtés, écart maximal %.1f cm" % [pts.size(), worst * 100.0])


## Reflets : aucune valeur invalide, même à l'opposé exact du soleil. Une seule fait un halo blanc à l'écran.
func _shine(w: World) -> void:
	var pts := PackedVector3Array()
	for i in SIDE * SIDE:
		pts.append(Vector3(randf_range(-40.0, 40.0), randf_range(1.0, 40.0), randf_range(-40.0, 40.0)))
	for f: String in ["1.0 - dot(l, normalize(l + v)) < 0.0 ? -1.0 : 0.0", "sheen(n, l, v, 0.8, 0.02)", "gouache_specular(n, l, v, 0.8, 0.04, 1.0, vec3(1.0)).r"]:
		var img := await _on_gpu(_head("res://shaders/terrain.gdshader"), w.terrain.material, pts,
			"vec3 l = normalize(q); vec3 v = normalize(q * 3.7); vec3 n = vec3(0.0, 1.0, 0.0); float a = %s; COLOR = vec4(a >= 0.0 && a < 1000.0 ? 0.0 : 1.0, 0.0, 0.0, 1.0);" % f)
		var wrong := 0
		for i in pts.size():
			wrong += int(img.get_pixel(i % SIDE, i / SIDE).r != 0.0)
		if f[0] == "1":
			print("  mesure : %d directions sur %d où l'arrondi dépasse 1" % [wrong, pts.size()])
			continue
		check(wrong == 0, "reflet %s : %d directions, %d valeurs invalides" % [f.get_slice("(", 0), pts.size(), wrong])


# ---------------------------------------------------------------- roche et pistes

func _rock(w: World) -> void:
	var points := 0
	var out := 0
	var stony := 0
	var bumpy := 0
	var stony_out := 0
	for p: Dictionary in w.station.doc.pistes:
		for l: Array in p.lines:
			for i in l.size() - 1:
				var a := Vector2(l[i][0], l[i][1])
				var b := Vector2(l[i + 1][0], l[i + 1][1])
				for k in ceili(a.distance_to(b) / 4.0):
					var q := a.move_toward(b, k * 4.0)
					points += 1
					if w.station.piste_distance(q.x, q.y) < 1.0:
						out += 1
						stony_out += int(w.snow.rock_at(q.x, q.y) > 0.5)
						continue
					stony += int(w.snow.rock_at(q.x, q.y) > 0.01)
					bumpy += int(w.snow.relief_at(q.x, q.y) > 0.45)
	check(stony == 0 and bumpy == 0, "pistes réelles intactes : %d points dont %d hors du masque, %d sur la roche, %d bosselés à plus de 45 cm" % [points, out, stony, bumpy])
	print("  mesure : %d points hors du masque sur la roche" % stony_out)
	var site := 0
	var dirty := 0
	var raw := w.station.detail_image.get_data()
	for i in w.station.cols * w.station.rows:
		if raw[i * 4 + 2] > 51:
			site += 1
			dirty += int(w.snow.rock_at((i % w.station.cols) * w.station.cell - w.station.half.x, (i / w.station.cols) * w.station.cell - w.station.half.y) > 0.01)
	check(dirty == 0, "sol bâti : %d points de grille, %d en roche nue" % [site, dirty])
	var steep := 0
	var bare := 0
	var top := 0.0
	for i in 20000:
		var x := randf_range(-0.97, 0.97) * w.station.half.x
		var z := randf_range(-0.97, 0.97) * w.station.half.y
		if w.station.normal_at(x, z, w.station.cell).y < 0.68:
			steep += 1
			bare += int(w.snow.rock_at(x, z) > 0.5)
			top = maxf(top, w.snow.relief_at(x, z))
	print("  mesure : %d points à plus de 47 degrés sur 20000, %d en roche nue, crête la plus haute %.2f m" % [steep, bare, top])


## Les skis restent posés sur la surface visible, sur piste et hors piste.
func _ride(w: World) -> void:
	var frames := 0
	var high := -1.0
	var low := 1.0
	var start := w.spawn()
	for run in 6:
		var s := Skier.new()
		s.setup(w.station, w.snow, w.sky)
		var x := start.x + run * 37.0
		s.place(x, start.z + run * 23.0, w.spawn_heading())
		var c := Skier.Controls.new()
		for i in 1500:
			c.steer = sin(i * 0.02 + run)
			c.tuck = 1.0 if i < 200 else 0.0
			s.step(1.0 / 60.0, c)
			if s.airborne or s.water_kind != Skier.Wet.NONE or s.fall_timer > 0.0:
				continue
			frames += 1
			var gap := s.pos.y - w.station.height_at(s.pos.x, s.pos.z) - w.snow.relief_at(s.pos.x, s.pos.z)
			high = maxf(high, gap)
			low = minf(low, minf(gap, w.snow.relief_at(s.pos.x, s.pos.z) - s.dip()))
	check(high < 0.03 and low > -0.03, "skis sur la surface : %d images au sol, de %.1f à %.1f cm" % [frames, low * 100.0, high * 100.0])


# ---------------------------------------------------------------- traces

func _tracks(w: World) -> void:
	var t := w.tracks
	var right := Vector3(0, 0, 1)
	var p := Vector3(0, 0, 0)
	# Un passage droit sur neige dure : deux sillons fins.
	for i in 40:
		w.snow.carve(p + Vector3(i * 0.3 - 6.0, 0, 0), right, 0.3, 0.012, false)
	var one := _section(await _draw(w, p), t, Vector2(0, 0))
	check(one.grooves == 2 and one.width > 0.05 and one.width < 0.20, "carre : %d sillons de %.0f cm" % [one.grooves, one.width * 100.0])
	check(one.deep > 0.006 and one.deep < 0.03 and one.rim < 0.03, "carre : creux %.1f cm, bourrelet %.1f cm" % [one.deep * 100.0, one.rim * 100.0])
	for k in 20:
		t.cut()
		for i in 40:
			w.snow.carve(p + Vector3(i * 0.3 - 6.0, 0, 0), right, 0.3, 0.012, false)
	var many := _section(await _draw(w, p), t, Vector2(0, 0))
	check(many.deep < one.deep * 1.15 and many.rim < one.rim * 1.4, "20 passages au même endroit : creux %.1f cm, bourrelet %.1f cm, rien ne s'additionne" % [many.deep * 100.0, many.rim * 100.0])
	# Poudreuse : plus large, plus profond, toujours deux sillons.
	t.cut()
	for i in 40:
		w.snow.carve(p + Vector3(i * 0.3 - 6.0, 0, 6), right, 0.3, 0.20, false)
	var soft := _section(await _draw(w, p), t, Vector2(0, 6))
	check(soft.deep > 0.12 and soft.deep < 0.24 and soft.width > one.width and soft.width < 0.40, "poudreuse : creux %.0f cm, sillons de %.0f cm" % [soft.deep * 100.0, soft.width * 100.0])
	# Dérapage en travers : une bande étalée, moins creusée que la carre.
	t.cut()
	for i in 40:
		w.snow.carve(p + Vector3(i * 0.3 - 6.0, 0, -6), Vector3(1, 0, 0.1).normalized(), 0.6, 0.012, false)
	var skid := _section(await _draw(w, p), t, Vector2(0, -6))
	check(skid.span > 1.0 and skid.span < 2.2 and skid.deep < 0.02, "dérapage : bande de %.0f cm, creux %.1f cm" % [skid.span * 100.0, skid.deep * 100.0])
	# Demi-tours serrés et piétinement : aucun pic, là où naissaient les tranchées carrées.
	t.cut()
	var at := Vector3(9, 0, 9)
	for i in 400:
		var a := i * 0.9 + sin(i * 0.31) * 2.0
		at = Vector3(9, 0, 9) + Vector3(cos(a), 0, sin(a * 1.7)) * 1.2
		w.snow.carve(at, Vector3(-sin(a), 0, cos(a)), 0.4, 0.05, false)
	var img := await _draw(w, p)
	var deep := 0.0
	var rim := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var q := img.get_pixel(x, y)
			deep = maxf(deep, q.r)
			rim = maxf(rim, q.g)
	check(deep < 0.26 and rim < 0.20, "400 petits pas en tous sens : creux maximal %.0f cm, bourrelet %.0f cm" % [deep * 100.0, rim * 100.0])
	# Persistance : loin, puis de retour.
	await _draw(w, Vector3(300, 0, 300))
	var back := _section(await _draw(w, p), t, Vector2(0, 6))
	check(absf(back.deep - soft.deep) < 0.01, "retour après 400 m : trace de %.0f cm toujours là" % (back.deep * 100.0))
	var again := Tracks.new()
	again.setup(w.station)
	add_child(again)
	again.advance(p)
	var kept := _section(await _read(again.near), again, Vector2(0, 6))
	check(absf(kept.deep - soft.deep) < 0.01, "station rechargée : trace de %.0f cm retrouvée" % (kept.deep * 100.0))
	again.queue_free()


## Coupe en travers de la trace (selon z) : nombre de sillons, largeur à mi-profondeur, creux et bourrelet.
func _section(img: Image, t: Tracks, at: Vector2) -> Dictionary:
	var out := {"grooves": 0, "width": 0.0, "deep": 0.0, "rim": 0.0, "span": 0.0}
	var k := img.get_width() / t.near_rect.z
	var x := int((at.x - t.near_rect.x + t.near_rect.z * 0.5) * k)
	var mid := int((at.y - t.near_rect.y + t.near_rect.z * 0.5) * k)
	var line := PackedFloat32Array()
	for y in range(mid - int(2.5 * k), mid + int(2.5 * k)):
		var q := img.get_pixel(x, clampi(y, 0, img.get_height() - 1))
		line.append(q.r)
		out.deep = maxf(out.deep, q.r)
		out.rim = maxf(out.rim, q.g)
	var wide := 0
	var inside := false
	var from := -1
	var to := 0
	for i in line.size():
		var v := line[i]
		var now: bool = v > out.deep * 0.4 and out.deep > 0.0
		out.grooves += int(now and not inside)
		wide += int(now)
		inside = now
		if now:
			from = i if from < 0 else from
			to = i
	out.span = (to - from + 1) / k
	out.width = wide / k / maxi(out.grooves, 1)
	return out
