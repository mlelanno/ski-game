extends "res://tests/glide_tests.gd"
## Patineur et marche : godot --headless --path game res://tests/v3_marche.tscn -- <station> [dossier de captures]
## Quitte avec le code 1 au moindre échec.

var main: Main


func _ready() -> void:
	Save.persistent = false
	_skating()
	_slopes()
	_blocks()
	_passer()
	var a := OS.get_cmdline_user_args()
	if not a.is_empty():
		await _in_game(a[0], a[1] if a.size() > 1 else "")
	print("MARCHE : %d vérifications réussies, %d échecs" % [passed, failed])
	for n in _keep:
		n.free()
	get_tree().quit(mini(failed, 1))


func _keys(tuck: float, run := false, steer := 0.0) -> Skier.Controls:
	var c := Skier.Controls.new()
	c.tuck = tuck
	c.jump_held = run
	c.steer = steer
	return c


func _skating() -> void:
	var flat := 0.0
	for kind: String in SNOWS:
		for deg: float in [0.0, -4.0]:
			var s := _on(deg, kind)
			_run(s, _keys(1.0), 14.0)
			print("Patineur, %s, %.0f° : %.1f km/h" % [kind, deg, s.speed() * 3.6])
			if kind == "damée" and deg == 0.0:
				flat = s.speed()
				check(flat * 3.6 > 31.0 and flat * 3.6 < 37.0, "31 à 37 km/h sur plat damé")
				check(s.pushing > 0.9, "le patineur dure tant qu'on le demande")
			elif kind == "damée":
				check(s.speed() > 2.0 and s.speed() < flat - 0.2 and s.pos.y > 1.0, "il monte une pente légère, moins vite")
	# En montée, départ arrêté : aucun creux entre la glisse et le pas en canard.
	for kind: String in SNOWS:
		var climbs := {}
		for deg: float in [2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 15.0]:
			var s := _on(-deg, kind)
			_run(s, _keys(1.0), 8.0)
			climbs[int(deg)] = snappedf(s.speed() * 3.6, 0.1)
		print("Montée départ arrêté, %s, degrés -> km/h : %s" % [kind, climbs])
		if kind == "damée":
			check(climbs.values().min() > 4.0, "on monte partout jusqu'à 15° sur le damé")
	# Ce que rapporte une poussée (un demi-cycle), et ce qu'on aurait perdu sans elle.
	var gains: Array[float] = []
	for kmh: float in [5.0, 20.0, 30.0, 38.0]:
		var s := _on(0.0, "damée", kmh / 3.6)
		s.pushing = 1.0
		var from := s.speed()
		var half := 0.5 / Gait.skate_rate(from)
		_run(s, _keys(1.0), half)
		var idle := _on(0.0, "damée", kmh / 3.6)
		_run(idle, _keys(0.0), half)
		gains.append((s.speed() - from) * 3.6)
		print("Poussée à %.0f km/h : %+.2f km/h en %.2f s (sans pousser %+.2f)" % [kmh, gains[-1], half, (idle.speed() - from) * 3.6])
	check(gains[0] > gains[1] and gains[1] > gains[2] and gains[2] > 0.2 and gains[3] < 0.0, "chaque poussée rapporte, de moins en moins")
	var down := _on(9.0, "damée", 3.0)
	_run(down, _keys(1.0), 6.0)
	check(down.pushing == 0.0 and down.speed() > 8.0, "il s'efface quand la pente porte")
	var plank := _on(0.0, "damée")
	plank.board = true
	_run(plank, _keys(1.0), 14.0)
	print("Un pied qui pousse, à snowboard : %.1f km/h" % (plank.speed() * 3.6))
	check(plank.speed() > 2.0 and plank.speed() < 4.5, "poussée d'un pied à snowboard")


func _foot(deg: float, kind := "damée") -> Skier:
	var s := _on(deg, kind)
	s.mode = Skier.Mode.MARCHE
	return s


func _slopes() -> void:
	var got := {}
	for deg: float in [0.0, -20.0, -35.0, 25.0]:
		for run: bool in [false, true]:
			var s := _foot(deg)
			_run(s, _keys(1.0, run), 5.0)
			got[[deg, run]] = s.speed()
	print("À pied, m/s [pente, course] : ", got)
	check(absf(got[[0.0, false]] - Tuning.WALK_SPEED) < 0.1 and absf(got[[0.0, true]] - Tuning.WALK_RUN) < 0.2, "marche et course sur le plat")
	check(got[[-35.0, false]] < got[[-20.0, false]] and got[[-20.0, false]] < got[[0.0, false]] and got[[-35.0, false]] > 0.3, "plus lent dans le raide, sans rester bloqué")
	var deep := _foot(0.0, "plume")
	_run(deep, _keys(1.0), 5.0)
	print("Neige profonde : %.2f m/s, enfoncé de %.2f m" % [deep.speed(), deep.sink])
	check(deep.sink > 0.08 and deep.speed() < Tuning.WALK_SPEED * 0.95, "la poudreuse ralentit")
	var still := _foot(30.0)
	_run(still, _keys(0.0), 4.0)
	check(still.speed() < 0.05 and still.distance < 0.1, "immobile dans une pente de 30°")
	still.mode = Skier.Mode.GLISSE
	still.yaw = PI
	_run(still, _keys(1.0), 3.0)
	check(still.speed() > 5.0, "rechaussé, on repart en glisse")
	still.mode = Skier.Mode.MARCHE
	_run(still, _keys(0.0), 6.0)
	check(still.speed() < 0.1 and still.fall_timer <= 0.0, "à pied, on s'arrête debout")


## Toute sorte de murs, en marchant et en courant, de face, de biais et le long.
func _blocks() -> void:
	var through := 0
	for angle: float in [0.0, 0.4, 1.0, 1.4]:
		for run: bool in [false, true]:
			for steer: float in [0.0, 0.3]:
				var s := _foot(0.0)
				s.solids = Solids.new()
				s.solids.add_box(0.0, 4.0, 14.0, 0.3, angle, -1.0, 3.0, "Un mur")
				for i in 900:
					s.step(1.0 / 60.0, _keys(1.0, run, steer * sin(i * 0.02)))
					var h := Solids._overlap(s.solids.near(s.pos.x, s.pos.z, 1.0)[0], Vector2(s.pos.x, s.pos.z), Tuning.WALK_RADIUS - 0.05) if not s.solids.near(s.pos.x, s.pos.z, 1.0).is_empty() else null
					if h != null:
						through += 1
						break
				check(s.fall_timer <= 0.0, "on ne tombe pas en touchant un mur")
	check(through == 0, "aucun mur traversé à pied (%d)" % through)
	# Escalier de douze marches, puis on redescend.
	var up := _foot(0.0)
	up.solids = Solids.new()
	for i in 12:
		up.solids.add_box(0.0, 3.0 + i * 0.3, 2.2, 0.32, 0.0, -1.0, 0.17 * (i + 1), "Un escalier")
	up.solids.add_box(0.0, 9.0, 6.0, 5.0, 0.0, -1.0, 2.04, "Une terrasse")
	_run(up, _keys(1.0), 5.0)
	check(up.pos.y > 2.0, "escalier monté jusqu'à la terrasse : %.2f m" % up.pos.y)
	up.yaw += PI
	_run(up, _keys(1.0), 6.0)
	check(up.pos.y < 0.05 and up.fall_timer <= 0.0, "escalier redescendu sans tomber : %.2f m" % up.pos.y)


## Un passant sans joueur : il marche puis patine, pieds posés immobiles, sans saut d'une image à l'autre.
func _passer() -> void:
	var m := SkierModel.new()
	add_child(m)
	m.dress(1, false)
	for kind: Gait.Kind in [Gait.Kind.WALK, Gait.Kind.SKATE]:
		var g := Gait.new()
		var at := Vector3.ZERO
		var v := 1.4 if kind == Gait.Kind.WALK else 6.0
		var prints := 0
		var jump := 0.0
		var hip := Vector3.INF
		for i in 240:
			at.z -= v / 60.0
			g.advance(1.0 / 60.0, at, 0.0, v, Vector3.UP, kind)
			m.pose_gait(g, 1.0 / 60.0)
			for mark: Array in g.marks:
				prints += int(mark[0] == Gait.Mark.STEP or mark[0] == Gait.Mark.LIFT)
			g.marks.clear()
			var now := m._hip
			if i > 30:
				jump = maxf(jump, now.distance_to(hip))
			hip = now
		check(prints >= 4 and jump < 0.03 and m.position.is_equal_approx(at), "passant, allure %d : %d appuis, bassin %.3f m par image au plus" % [kind, prints, jump])
		print("Passant, allure %d : %d appuis en 4 s, bassin déplacé de %.3f m par image au plus" % [kind, prints, jump])
	m.free()


# ---------------------------------------------------------------- dans le jeu

func _in_game(id: String, folder: String) -> void:
	Save.settings = Save.DEFAULTS.duplicate(true)
	Save.progress = {"derniere": id}
	GameInput.install()
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	main.start()
	var s := main.skier
	await _frames_(5)
	main.toggle_walk()
	check(s.mode == Skier.Mode.MARCHE, "déchaussé")
	var chair: Lift = null
	var cabin: Lift = null
	for l: Lift in main.world.lifts.lifts:
		if l.kind == "telesiege" and chair == null:
			chair = l
		elif l.kind in ["telecabine", "telepherique"] and cabin == null:
			cabin = l
	if chair:
		main.place(chair.bottom, chair.pts[1] - chair.bottom)
		await _frames_(5)
		s.mode = Skier.Mode.MARCHE
		var near := main.world.lifts.nearest_station(s.pos, s.forward())
		if not near.is_empty() and near.lift.kind == "telesiege":
			main._interact()
			check(main.riding == null, "télésiège refusé à pied")
	if cabin:
		s.mode = Skier.Mode.MARCHE
		main.board_lift(cabin, 0)
		await _frames_(5)
		check(main.riding == cabin and s.mode == Skier.Mode.MARCHE, "cabine prise à pied")
		main._interact()
		await _frames_(5)
		check(main.riding == null and s.mode == Skier.Mode.MARCHE, "sorti de la cabine à pied")
	_real_walls(s)
	if folder:
		await _captures(folder)
	main.place(main.world.spawn(), main.world.spawn_heading())
	s.mode = Skier.Mode.MARCHE
	await _frames_(20)
	main.toggle_walk()
	check(s.mode == Skier.Mode.GLISSE, "rechaussé à l'arrêt")
	s.vel = s.forward() * 6.0
	main.toggle_walk()
	check(s.mode == Skier.Mode.GLISSE, "pas de déchaussage en roulant")


## Façades, escaliers et mobilier de la station : on marche droit dessus, on n'entre jamais.
func _real_walls(s: Skier) -> void:
	var seen := {}
	for list: Array in main.world.solids._cells.values():
		for o: Solids.Solid in list:
			seen[o] = true
	var tries := 0
	var through := {}
	var all := seen.keys()
	for n in range(0, all.size(), maxi(all.size() / 400, 1)):
		var o: Solids.Solid = all[n]
		var d := Vector3(cos(o.angle + n * PI / 2), 0, sin(o.angle + n * PI / 2))
		var at := Vector3(o.center.x, 0, o.center.y) + d * ((o.half.y if n % 2 and o.kind == Solids.Kind.BOX else o.half.x) + 1.5)
		s.place(at.x, at.z, -d)
		s.mode = Skier.Mode.MARCHE
		if o.top < s.pos.y + 0.6 or o.bottom > s.pos.y + 0.5 or not s._roomy(s.pos):
			continue
		tries += 1
		for i in 240:
			s.step(1.0 / 60.0, _keys(1.0, n % 3 == 0))
			if o.top > s.pos.y + Solids.STEP_OVER + 0.02 and o.bottom < s.pos.y + 1.5 and Solids._overlap(o, Vector2(s.pos.x, s.pos.z), Tuning.WALK_RADIUS - 0.08) != null:
				through[o.label] = int(through.get(o.label, 0)) + 1
				break
	print("%d volumes de la station abordés à pied, traversés : %s" % [tries, through])
	check(tries > 50 and through.is_empty(), "aucun volume de la station traversé à pied")


func _frames_(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _captures(folder: String) -> void:
	var s := main.skier
	for c: Array in [["patineur", Skier.Mode.GLISSE, 6.0, false], ["marche", Skier.Mode.MARCHE, 5.0, false], ["course", Skier.Mode.MARCHE, 4.0, true]]:
		main.place(main.world.spawn(), main.world.spawn_heading())
		s.mode = c[1]
		var t := 0.0
		while t < float(c[2]):
			main.controls.tuck = 1.0
			main.controls.jump_held = c[3]
			await get_tree().process_frame
			t += get_process_delta_time()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, c[0]])
	main.controls.tuck = 0.0
	main.controls.jump_held = false
	await _tracks(folder)


## Vue de dessus : patineur, puis marche à côté, sur le replat le plus proche.
func _tracks(folder: String) -> void:
	var s := main.skier
	var data := main.world.station
	var from := main.world.spawn()
	var spot := Vector3.INF
	var best := 1.0
	for x in range(-400, 401, 8):
		for z in range(-400, 401, 8):
			var at := Vector2(from.x + x, from.z + z)
			if not main.world.snow.sample(at.x, at.y).piste or s.solids.near(at.x, at.y, 22.0).size() > 0:
				continue
			var tilt := 0.0
			for d: Vector2 in [Vector2.ZERO, Vector2(0, -8), Vector2(0, -16), Vector2(0, 8)]:
				tilt = maxf(tilt, 1.0 - data.normal_at(at.x + d.x, at.y + d.y).y)
			if tilt < best:
				best = tilt
				spot = Vector3(at.x, 0, at.y)
	print("Replat à %.1f°" % rad_to_deg(acos(1.0 - best)))
	var eye := Camera3D.new()
	add_child(eye)
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.size = 9.0
	eye.far = 200.0
	for c: Array in [["traces_patineur", Skier.Mode.GLISSE, 2.5, 13.0], ["traces_marche", Skier.Mode.MARCHE, 0.0, 6.0]]:
		main.place(spot + Vector3(0, 0, 5), Vector3.FORWARD)
		s.mode = c[1]
		s.vel = s.forward() * float(c[2])
		var start := s.pos
		main.controls.tuck = 1.0
		while s.pos.distance_to(start) < float(c[3]):
			await get_tree().process_frame
		main.controls.tuck = 0.0
		eye.current = true
		eye.look_at_from_position(start.lerp(s.pos, 0.58) + Vector3(0, 40, 0), start.lerp(s.pos, 0.58), s.forward().cross(Vector3.UP))
		await _frames_(3)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, c[0]])
		main.cam.current = true
	eye.free()
