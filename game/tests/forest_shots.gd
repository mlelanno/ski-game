extends "res://tests/shots.gd"
## Captures de la végétation : godot res://tests/forest_shots.tscn -- <station> <dossier> [vue,vue…]
## Vues : foret, piste, sousbois, bosquet, limite, loin, berge, secousse, orage.


## Point de piste qui a le plus d'arbres dans les 90 m ; `altitude` 0..1 restreint à une tranche.
func _wooded(low := 0.0, high := 1.0) -> Array:
	var st := main.world.station
	var top := -1e9
	var bottom := 1e9
	for r: Dictionary in st.doc.pistes:
		for l: Array in r.lines:
			for p: Array in l:
				var y := st.height_at(p[0], p[-1])
				top = maxf(top, y)
				bottom = minf(bottom, y)
	var best := []
	var score := -1.0
	for r: Dictionary in st.doc.pistes:
		for l: Array in r.lines:
			for i in range(0, l.size() - 6, 5):
				var p := st.ground(l[i][0], l[i][-1])
				var part := (p.y - bottom) / maxf(top - bottom, 1.0)
				if part < low or part > high:
					continue
				var s := 0.0
				for k in 16:
					for d: float in [28.0, 50.0, 90.0]:
						var q := Vector2(p.x, p.z) + Vector2.from_angle(k * TAU / 16) * d
						if st.inside(q.x, q.y, 20.0):
							s += st.forest_at(q.x, q.y)
				if s > score:
					score = s
					best = [p, Vector3(l[i + 5][0] - p.x, 0, l[i + 5][-1] - p.z).normalized()]
	return best


func _aim(eye: Vector3, target: Vector3) -> void:
	if main.state != Main.State.PHOTO:
		main.start_photo()
	main._photo_hint.visible = false
	main.cam.global_position = eye
	main.cam.look_at(target)
	await _sown()


## Laisse les cellules se préparer autour de la caméra.
func _sown() -> void:
	await get_tree().create_timer(0.2).timeout
	var f := main.world.forest
	for i in 200:
		if [f.trees, f.small, f.large].all(func(s: Scatter) -> bool: return s.settled(main.cam.global_position)):
			break
		await get_tree().create_timer(0.05).timeout
	await frames(4)


func _v_foret() -> void:
	_play()
	var p := _wooded()
	main.place(p[0], p[1])
	await frames(8)
	sim(1.5, 0.3, 0.5)
	await get_tree().create_timer(0.4).timeout
	await _sown()


func _v_piste() -> void:
	_play()
	var p := _wooded(0.3, 0.8)
	main.place(p[0], p[1])
	await frames(8)
	sim(3.0, 0.5, 0.6)
	await get_tree().create_timer(0.4).timeout
	await _sown()


## Dans la forêt, à hauteur d'yeux : la clairière de deux mètres qui a le plus de troncs à portée de vue.
func _v_sousbois() -> void:
	_play()
	var st := main.world.station
	var p: Vector3 = _wooded(0.1, 0.7)[0]
	var c := Vector2i(((Vector2(p.x, p.z) + st.half) / 64.0).floor())
	var key := c
	for i in range(-3, 4):
		for j in range(-3, 4):
			if st.trees_in(c + Vector2i(i, j)).size() > st.trees_in(key).size():
				key = c + Vector2i(i, j)
	var found := st.trees_in(key)
	var at := Vector2.ZERO
	var look := Vector2.RIGHT
	var score := -1.0
	for k in 400:
		var q := (Vector2(key) + Vector2(k % 20 + 0.5, k / 20 + 0.5) / 20.0) * 64.0 - st.half
		var sum := Vector2.ZERO
		var clear := true
		for i in range(0, found.size(), 4):
			var d := Vector2(found[i], found[i + 1]) - q
			clear = clear and d.length() > 2.4
			if d.length() < 26.0:
				sum += d.normalized()
		if clear and sum.length() > score:
			score = sum.length()
			at = q
			look = sum.normalized()
	var eye := st.ground(at.x, at.y) + Vector3(0, 1.9, 0)
	var to := st.ground(at.x + look.x * 14.0, at.y + look.y * 14.0) + Vector3(0, 1.6, 0)
	await _aim(eye, to)


## La scène composée la plus proche du point boisé, vue à dix mètres.
func _v_bosquet() -> void:
	_play()
	var p := _wooded(0.1, 0.7)
	var st := main.world.station
	var found := {}
	var gap := 1e9
	var c := Vector2i(((Vector2(p[0].x, p[0].z) + st.half) / 64.0).floor())
	for i in range(-2, 3):
		for j in range(-2, 3):
			var parts: Array = st.undergrowth.cell(c + Vector2i(i, j)).hard
			for s: Array in parts:
				if not s[0].begins_with("roc") or s[0].ends_with("a"):
					continue
				var d := Vector2(s[2].x - p[0].x, s[2].z - p[0].z).length()
				if d < gap:
					gap = d
					found = {"pos": Vector2(s[2].x, s[2].z), "model": s[0], "y": s[2].y}
	if found.is_empty():
		print("bosquet : aucune scène ici")
		return
	var at := st.ground(found.pos.x, found.pos.y)
	var to: Vector3 = (Vector3(p[0].x, 0, p[0].z) - Vector3(at.x, 0, at.z)).normalized()
	var eye := at + to * 9.0
	eye.y = maxf(st.height_at(eye.x, eye.z) + 2.4, at.y + 2.0)
	await _aim(eye, at + Vector3(0, 0.6, 0))
	print("bosquet : %s à %.1f m, sol %.2f, pose %.2f, %d arbres, sous-bois %d + %d exemplaires" % [
		found.model, main.cam.global_position.distance_to(at), at.y, found.y, main.world.forest.trees.count, main.world.forest.small.count, main.world.forest.large.count])


func _v_limite() -> void:
	_play()
	var st := main.world.station
	var line := (float(st.doc.treeline_m) - float(st.doc.base_alt)) * float(st.doc.exaggeration)
	var best := Vector3.ZERO
	var score := -1.0
	for x in range(int(-st.half.x) + 200, int(st.half.x) - 200, 90):
		for z in range(int(-st.half.y) + 200, int(st.half.y) - 200, 90):
			var y := st.height_at(x, z)
			var s := st.forest_at(x, z) - absf(y - line + 40.0) / 120.0
			if s > score:
				score = s
				best = Vector3(x, y, z)
	var down := st.normal_at(best.x, best.z, 20.0)
	down.y = 0
	var eye := best + down.normalized() * 55.0
	eye.y = st.height_at(eye.x, eye.z) + 7.0
	await _aim(eye, best + Vector3(0, 5, 0))


## Une crête boisée vue de 350 m, plus bas : les cimes se découpent sur le ciel.
func _v_cimes() -> void:
	_play()
	var st := main.world.station
	var best := Vector3.ZERO
	var from := Vector3.ZERO
	var score := -1.0
	for x in range(int(-st.half.x) + 500, int(st.half.x) - 500, 80):
		for z in range(int(-st.half.y) + 500, int(st.half.y) - 500, 80):
			if st.forest_at(x, z) < 0.8:
				continue
			var top := st.ground(x, z)
			for k in 8:
				var d := Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0))
				var eye := top + d * 350.0
				var rise := top.y - st.height_at(eye.x, eye.z)
				var behind := top.y - st.height_at(top.x - d.x * 200.0, top.z - d.z * 200.0)
				var s := minf(rise, 90.0) + minf(behind, 60.0)
				if s > score and st.forest_at(eye.x, eye.z) < 0.3:
					score = s
					best = top
					from = eye
	from.y = st.height_at(from.x, from.z) + 12.0
	await _aim(from, best + Vector3(0, 12, 0))


func _v_loin() -> void:
	_play()
	var p := _wooded(0.1, 0.7)
	var down: Vector3 = p[1]
	var eye: Vector3 = p[0] - down * 420.0
	eye.y = maxf(main.world.station.height_at(eye.x, eye.z) + 60.0, p[0].y + 230.0)
	await _aim(eye, p[0] + down * 500.0)


func _v_berge() -> void:
	_play()
	var st := main.world.station
	var path := "%s/%s/water.json" % [StationData.ROOT, id]
	if not FileAccess.file_exists(path):
		print("berge : pas de cours d'eau dans ces données")
		return
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var best := []
	var score := -1.0
	for s: Dictionary in doc.streams:
		for i in range(0, s.line.size() - 4, 4):
			var w := st.forest_at(s.line[i][0], s.line[i][2]) + float(s.width) * 0.1
			if w > score and st.inside(s.line[i][0], s.line[i][2], 40.0):
				score = w
				best = [s.line[i], s.line[i + 3]]
	var a := st.ground(best[0][0], best[0][2])
	var b := st.ground(best[1][0], best[1][2])
	await _aim(a + Vector3(0, 3.0, 0), b + Vector3(0, 0.5, 0))


## Un arbre bien dégagé, au bord de la piste, vient d'être frôlé.
func _v_secousse() -> void:
	_play()
	var st := main.world.station
	var p := _wooded(0.1, 0.8)
	var tree := Vector3.INF
	for t: Vector3 in st.solids_near(p[0].x, p[0].z) + st.solids_near(p[0].x + 16.0, p[0].z) + st.solids_near(p[0].x - 16.0, p[0].z):
		if t.z < 0.8 and Vector2(t.x - p[0].x, t.y - p[0].z).length() < Vector2(tree.x - p[0].x, tree.y - p[0].z).length():
			tree = t
	var at := st.ground(tree.x, tree.y)
	var eye := at + (Vector3(p[0].x, 0, p[0].z) - Vector3(at.x, 0, at.z)).normalized() * 11.0
	eye.y = st.height_at(eye.x, eye.z) + 2.5
	await _aim(eye, at + Vector3(0, 3.0, 0))
	main.world.forest._shake(tree, 1.0)
	await get_tree().create_timer(0.4).timeout
	await _sown()

func _v_orage() -> void:
	await _v_foret()
	main.world.sky.set_weather(1, true)
	await get_tree().create_timer(0.5).timeout
