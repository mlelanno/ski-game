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
	await get_tree().create_timer(0.2).timeout
	for i in 200:  # laisse les cellules se préparer
		if [main.world.forest.trees, main.world.forest.small, main.world.forest.large].all(func(s: Scatter) -> bool: return s.settled()):
			break
		await get_tree().create_timer(0.05).timeout
	await frames(4)


func _v_foret() -> void:
	_play()
	var p := _wooded()
	main.place(p[0], p[1])
	await frames(8)
	sim(1.5, 0.3, 0.5)
	await get_tree().create_timer(0.6).timeout


func _v_piste() -> void:
	_play()
	var p := _wooded(0.3, 0.8)
	main.place(p[0], p[1])
	await frames(8)
	sim(3.0, 0.5, 0.6)
	await get_tree().create_timer(0.6).timeout


## Dans la forêt, à hauteur d'yeux.
func _v_sousbois() -> void:
	_play()
	var p := _wooded(0.1, 0.7)
	var st := main.world.station
	var side: Vector3 = p[1].cross(Vector3.UP)
	var at: Vector3 = p[0]
	for d: float in [45.0, -45.0, 60.0, -60.0, 30.0]:
		var q: Vector3 = p[0] + side * d
		if st.forest_at(q.x, q.z) > 0.6:
			at = q
			break
	at = st.ground(at.x, at.z) + Vector3(0, 1.9, 0)
	var down := st.normal_at(at.x, at.z, 12.0)
	var ahead := st.ground(at.x + down.x * 40.0, at.z + down.z * 40.0) if Vector2(down.x, down.z).length() > 0.1 else at + p[1] * 14.0
	await _aim(at, ahead + Vector3(0, 2.5, 0))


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
					found = {"pos": Vector2(s[2].x, s[2].z)}
	if found.is_empty():
		print("bosquet : aucune scène ici")
		return
	var at := st.ground(found.pos.x, found.pos.y)
	var to: Vector3 = (Vector3(p[0].x, 0, p[0].z) - Vector3(at.x, 0, at.z)).normalized()
	var eye := at + to * 9.0
	eye.y = maxf(st.height_at(eye.x, eye.z) + 2.4, at.y + 2.0)
	await _aim(eye, at + Vector3(0, 0.6, 0))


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
	await get_tree().create_timer(0.6).timeout

func _v_orage() -> void:
	await _v_foret()
	main.world.sky.set_weather(1, true)
	await get_tree().create_timer(0.5).timeout
