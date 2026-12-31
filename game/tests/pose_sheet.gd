extends Node3D
## Planches du skieur, sans charger de station : godot res://tests/pose_sheet.tscn -- <préfixe> <planches, séparées par des virgules> [tenue] [snowboard]
## poses : chaque situation de glisse, par trois. tour : chaque tenue vue de dos, de trois quarts, de face, de côté.
## repos : pose du vestiaire et pièces seules. pres : tête, buste, mains, chaussures de près. materiel : skis, planches, bâtons, fixations. serie : tout le catalogue porté. mort : la chute mortelle dans le temps. cycles : patineur, marche et course, un cycle de dos, de côté, de face.

const CASES := [
	["Glisse", {}], ["Virage droite", {"edge": 0.9, "lean": 0.68, "v": 15.0, "turn": 0.6}], ["Virage gauche", {"edge": -0.9, "lean": -0.68, "v": 15.0, "turn": -0.6}],
	["Vitesse", {"tuck": 1.0, "v": 30.0}], ["Freinage", {"brake": 1.0, "v": 14.0}], ["Chasse-neige", {"brake": 1.0, "v": 2.5}],
	["Planté", {"plant": true, "v": 12.0}], ["Compression", {"leg": -0.32, "v": 18.0}], ["Saut", {"air": true, "v": 16.0}],
	["Poussée avant", {"push": 0.55, "tuck": 1.0, "v": 2.5}], ["Poussée arrière", {"push": 0.30, "tuck": 1.0, "v": 2.5}], ["Déséquilibre", {"balance": 0.3, "v": 18.0}],
	["Chute 0,3 s", {"fall": 0.3, "v": 14.0}], ["Chute 0,7 s", {"fall": 0.7, "v": 9.0}], ["Relevé", {"fall": 1.35, "v": 0.5}],
	["Peaux, jambe avant", {"skins": true, "push": 0.75, "v": 1.2}], ["Peaux, talon levé", {"skins": true, "push": 0.22, "v": 1.2}], ["Télésiège", {"seat": true}],
	["Arrêt en travers, 35°", {"slope": 35.0, "across": true, "v": 0.0}], ["Mur de 50°", {"slope": 50.0, "v": 9.0}], ["Montée 25°", {"slope": -25.0, "skins": true, "push": 0.2, "v": 1.0}],
]

const SIM := preload("res://tests/glide_tests.gd")
const PENTE := 22.0             ## planche de la mort

var _cam := Camera3D.new()
var _prefix := ""
var _stage: Node3D


class Mort extends Skier:
	func ground(_x: float, z: float) -> float:
		return z * tan(deg_to_rad(PENTE))


func _ready() -> void:
	Save.persistent = false
	var a := OS.get_cmdline_user_args()
	var outfit := int(a[2]) if a.size() > 2 else -1
	_light()
	add_child(_cam)
	_cam.fov = 20
	get_viewport().msaa_3d = Viewport.MSAA_4X
	for sheet in a[1].split(","):
		_stage = Node3D.new()
		add_child(_stage)
		_prefix = a[0] + "/" + sheet
		match sheet:
			"poses": await _poses(outfit, a.size() > 3)
			"tour": await _turns(a.size() > 3)
			"pres": await _close(maxi(outfit, 0))
			"materiel": await _objects()
			"serie": await _serie()
			"repos": await _idle()
			"cycles": await _cycles(maxi(outfit, 0), a.size() > 3)
			"points": await _points()
			"figures": await _figures(maxi(outfit, 0), a.size() > 3)
			"mort": await _death(maxi(outfit, 0), a.size() > 3)
		_stage.free()
	get_tree().quit()


func _light() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = Sky.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("3f6fb5")
	sky.sky_horizon_color = Color("c3d6ea")
	sky.ground_horizon_color = Color("dfe6ee")
	sky.ground_bottom_color = Color("cfd9e6")
	env.environment.sky.sky_material = sky
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.environment.ssao_enabled = true
	env.environment.ambient_light_energy = 0.9
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.70, 0.75, 0)
	sun.light_color = Color("fff1dc")
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	sun.shadow_bias = 0.02
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)


func _floor(at: Vector3, tilt: float) -> void:
	var n := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12, 12) if tilt != 0.0 else Vector2(80, 80)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.89, 0.93)
	mat.roughness = 0.8
	plane.material = mat
	n.mesh = plane
	n.transform = Transform3D(Basis(Vector3.RIGHT, -tilt), at)
	_stage.add_child(n)


func _label(t: String, at: Vector3) -> void:
	var l := Label3D.new()
	l.text = t
	l.font_size = 34
	l.pixel_size = 0.0045
	l.modulate = Color("1b2440")
	l.outline_size = 0
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = at
	_stage.add_child(l)


func _shot(name_: String, from: Vector3, to: Vector3) -> void:
	_cam.position = from
	_cam.look_at(to)
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s_%s.png" % [_prefix, name_])


func _skier(spec: Dictionary, at: Vector3, yaw: float) -> Skier:
	var s := Skier.new()
	s.pos = at
	s.view_pos = at
	s.view_yaw = yaw + (PI * 0.5 if spec.has("across") else 0.0)
	s.yaw = s.view_yaw
	var v: float = spec.get("v", 9.0)
	s.vel = Vector3(-sin(s.yaw), 0, -cos(s.yaw)) * v
	s.normal = Vector3(0, 1, 0).rotated(Vector3.RIGHT, -deg_to_rad(spec.get("slope", 0.0)))
	s.edge = spec.get("edge", 0.0)
	s.lean = spec.get("lean", 0.0)
	s.turn = spec.get("turn", 0.0)
	s.crouch = spec.get("tuck", 0.0) if not spec.has("push") else 0.0
	s.braking = spec.get("brake", 0.0)
	s.leg = spec.get("leg", -0.10 * s.crouch)
	s.balance = spec.get("balance", 1.0)
	s.airborne = spec.get("air", false)
	s.air_time = 0.4 if s.airborne else 0.0
	s.push_phase = spec.get("push", 0.0)
	s.pushing = float(spec.has("push"))
	if spec.has("skins"):
		s.mode = Skier.Mode.PEAUX
	if spec.has("walk"):
		s.mode = Skier.Mode.MARCHE
		s.pushing = 0.0
	if s.airborne:
		s.view_pos.y += 0.6
		s.leg = -0.16
	if spec.has("fall"):
		s.fall_age = spec.fall
		s.fall_timer = Tuning.FALL_TIME - s.fall_age
	return s


func _person(spec: Dictionary, at: Vector3, yaw: float, outfit: int, board: bool) -> SkierModel:
	var s := _skier(spec, at, yaw)
	var c := Skier.Controls.new()
	c.steer = signf(s.edge)
	var m := SkierModel.new()
	_stage.add_child(m)
	m.dress(outfit, board)
	if spec.has("seat"):
		m.pose_seated(Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 0.6, 0)))
		return m
	if spec.has("plant"):
		m._was_edge = -0.5
		s.edge = 0.1
	for n in 90:
		s.gait.advance(1.0 / 60.0, at, yaw, spec.get("v", 9.0), s.normal, Gait.Kind.WALK if spec.has("walk") else Gait.Kind.STAND)
		m.pose_from(s, c, 1.0 / 60.0)
		if spec.has("plant"):
			m._plant = 0.55
	return m


func _poses(outfit: int, board: bool) -> void:
	for i in CASES.size():
		var spec: Dictionary = CASES[i][1]
		var row := i / 3
		var at := Vector3((i % 3 - 1) * 2.7, 0, row * -40.0)
		if spec.has("slope"):
			_floor(at + Vector3(0, 0, 0), deg_to_rad(spec.slope))
			at.x *= 1.0
		elif i % 3 == 0:
			_floor(at + Vector3(2.7, 0, 0), 0.0)
		# De trois quarts dos : c'est la vue du jeu.
		_person(spec, at, -0.45, outfit if outfit >= 0 else row, board)
		_label(CASES[i][0], at + Vector3(0, 2.05, 0))
		if i % 3 == 2:
			var c := Vector3(0, 0.95, row * -40.0)
			await _shot("%d_dos" % (row + 1), c + Vector3(0, 1.6, 9.6), c)
			await _shot("%d_face" % (row + 1), c + Vector3(-2.5, 0.9, -9.4), c)


## Dix images d'un cycle, prises sur un vrai skieur simulé : le n-ième corps se fige au n-ième dixième.
func _cycles(outfit: int, board: bool) -> void:
	_floor(Vector3.ZERO, 0.0)
	for c: Array in [["patineur_5", 5.0, false], ["patineur_20", 20.0, false], ["patineur_30", 30.0, false], ["marche", 0.0, true], ["course", 15.0, true], ["virage", 40.0, false]]:
		var turn: bool = c[0] == "virage"
		var s: Skier = _slope(12.0 if turn else 0.0)
		s.board = board
		if c[2]:
			s.mode = Skier.Mode.MARCHE
		var keys := Skier.Controls.new()
		keys.tuck = float(not turn)
		keys.jump_held = c[0] == "course"
		var all: Array[SkierModel] = []
		var shown: Array[Basis] = []
		for i in 10:
			var m := SkierModel.new()
			_stage.add_child(m)
			m.dress(outfit, board)
			all.append(m)
		var t := 0.0
		var from := -1.0
		var slip := 0.0
		var held := [Vector3.INF, Vector3.INF]
		while shown.size() < 10:
			if turn:
				keys.steer = signf(sin(t * TAU / 3.6)) * 0.75
			if turn or not c[2]:      # vitesse tenue, pour dessiner exactement celle qu'on nomme
				s.vel = s.vel.normalized() * c[1] / 3.6 if s.speed() > 0.5 else s.forward() * c[1] / 3.6
			s.step(1.0 / 60.0, keys)
			t += 1.0 / 60.0
			for i in range(shown.size(), 10):
				all[i].pose_from(s, keys, 1.0 / 60.0)
			var p := t / 3.6 if turn else s.gait.phase
			for i in 2:      # le pied posé doit rester où il est, dans le monde
				var foot := s.gait.feet[i]
				var last := all[9]
				var at: Vector3 = last._skis[i].global_position if not c[2] else last._skeleton.global_transform * last._skeleton.get_bone_global_pose(last._skeleton.find_bone("pied" + ["_g", "_d"][i])).origin
				if t > 2.0 and not turn and foot.down and foot.part > 0.06 and (not c[2] or absf(foot.heel) < 0.02):
					if held[i] != Vector3.INF:
						var gone: Vector3 = at - held[i]
						if not c[2]:
							gone = gone.slide(Vector3(-sin(foot.heading), 0, -cos(foot.heading)))
						slip = maxf(slip, Vector2(gone.x, gone.z).length() * 60.0)
					held[i] = at
				else:
					held[i] = Vector3.INF
			if from < 0.0 and t > 4.0 and fposmod(p, 1.0) < 0.05:
				from = floorf(p)
			if from >= 0.0 and fposmod(p - shown.size() * 0.1, 1.0) < 0.05:
				shown.append(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -deg_to_rad(12.0 if turn else 0.0)))
		print("%s : le pied d'appui dérape de %.2f m/s au plus" % [c[0], slip])
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.size = 5.7
		for view: Array in [["dos", 0.0], ["cote", PI * 0.5]]:
			var sheet := Image.create(1600, 900, false, Image.FORMAT_RGB8)
			for row in 2:
				for i in 10:
					all[i].visible = i / 5 == row
					all[i].transform = Transform3D(Basis(Vector3.UP, view[1]) * shown[i], Vector3((i % 5 - 2) * 2.0, 0, 0))
				await _shot("%s_%s" % [c[0], view[0]], Vector3(0, 2.2, 16.0), Vector3(0, 0.90, 0))
				var img := get_viewport().get_texture().get_image()
				img.convert(Image.FORMAT_RGB8)
				sheet.blit_rect(img, Rect2i(0, 225, 1600, 450), Vector2i(0, row * 450))
			sheet.save_png("%s_%s_%s.png" % [_prefix, c[0], view[0]])
		_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		for m in all:
			m.free()


## Une ligne par figure, jouée par la vraie physique sur un tremplin moyen : du départ à la réception.
func _figures(outfit: int, board: bool) -> void:
	const COLS := 10
	var saut := preload("res://tests/v4_figures.gd")
	var cas := [["Backflip", 0.0, -1.0, ""], ["Frontflip", 0.0, 1.0, ""], ["360 droite", 1.0, 0.0, ""], ["Cork droite", 1.0, -1.0, ""], ["Misty gauche", -1.0, 1.0, ""], ["Grab A", 0.0, 0.0, "a"], ["Grab B", 0.0, 0.0, "b"], ["180 grab A", 0.5, 0.0, "a"]]
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 10.4
	for vue: Array in [["cote", Vector3(12, 1.5, 0)], ["dos", Vector3(0, 2.5, -12)]]:
		var sheet := Image.create(160 * COLS, 225 * cas.size(), false, Image.FORMAT_RGB8)
		for row in cas.size():
			var s: Skier = saut.Essai.new()
			s.module = true
			s.board = board
			var neige: SnowField = SIM.Fixed.new("damée")
			_stage.add_child(neige)
			s.setup(saut.Rampe.new(14.0, 1.7), neige)
			s.place(0.0, 20.0, Vector3(0, 0, 1))
			s.vel = (s.forward() - s.normal * s.forward().dot(s.normal)).normalized() * 13.0
			var m := SkierModel.new()
			_stage.add_child(m)
			m.dress(outfit, board)
			var c := Skier.Controls.new()
			var n := 0
			var t := -1.0
			while n < COLS:
				if s.airborne and s.pos.z > 39.0 or t >= 0.0:
					t = maxf(t, 0.0) + 1.0 / 60.0
				var tient := t > 0.03 and t < 0.80
				c.steer = cas[row][1] * float(tient)
				c.tuck = maxf(cas[row][2], 0.0) * float(tient)
				c.brake = maxf(-cas[row][2], 0.0) * float(tient)
				c.grab_a = cas[row][3] == "a" and tient
				c.grab_b = cas[row][3] == "b" and tient
				s.step(1.0 / 60.0, c)
				m.pose_from(s, c, 1.0 / 60.0)
				if t >= n * 0.15:
					var vers := s.view_pos + Vector3(0, 0.9, 0)
					_cam.position = vers + vue[1]
					_cam.look_at(vers)
					for i in 2:
						await get_tree().process_frame
					await RenderingServer.frame_post_draw
					var img := get_viewport().get_texture().get_image()
					img.convert(Image.FORMAT_RGB8)
					var k := img.get_height() / 900.0
					var bout := img.get_region(Rect2i(int(img.get_width() * 0.5 - 80 * k), int(338 * k), int(160 * k), int(225 * k)))
					bout.resize(160, 225)
					sheet.blit_rect(bout, Rect2i(0, 0, 160, 225), Vector2i(n * 160, row * 225))
					n += 1
			m.free()
		sheet.save_png("%s_%s%s.png" % [_prefix, "planche_" if board else "ski_", vue[0]])
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE


func _slope(deg: float) -> Skier:
	var s := Skier.new()
	var snow := SIM.Fixed.new("damée")
	_stage.add_child(snow)
	s.setup(SIM.Slope.new(deg), snow)
	s.place(0, 0, Vector3.BACK)
	return s


func _turns(board: bool) -> void:
	_floor(Vector3.ZERO, 0.0)
	for o in SkierModel.OUTFITS.size():
		var all: Array[SkierModel] = []
		for i in 4:
			all.append(_person({"v": 5.0}, Vector3((i - 1.5) * 1.75, 0, 0), [0.0, -0.8, PI * 0.88, PI * 0.5][i], o, board))
		await _shot(str(o), Vector3(0, 1.5, 8.6), Vector3(0, 0.90, 0))
		for m in all:
			m.queue_free()


func _close(outfit: int) -> void:
	_floor(Vector3.ZERO, 0.0)
	_person({"v": 5.0}, Vector3.ZERO, 0.0, outfit, false)
	await _shot("tete_face", Vector3(-0.9, 1.65, -1.6), Vector3(0, 1.48, -0.1))
	await _shot("tete_cote", Vector3(1.9, 1.6, 0.0), Vector3(0, 1.45, -0.1))
	await _shot("buste_face", Vector3(-0.8, 1.2, -3.0), Vector3(0, 1.05, 0))
	await _shot("buste_dos", Vector3(0.9, 1.5, 2.9), Vector3(0, 1.05, 0))
	await _shot("pieds", Vector3(1.5, 0.75, -1.5), Vector3(0, 0.16, 0))
	await _shot("main", Vector3(1.6, 1.15, -1.0), Vector3(0.34, 0.95, -0.4))


func _idle() -> void:
	_floor(Vector3.ZERO, 0.0)
	for i in 3:
		var m := SkierModel.new()
		_stage.add_child(m)
		m.dress(i, i == 2)
		for n in 60:
			m.pose_idle(1.0 / 60.0)
		m.position.x = (i - 1) * 1.6
		m.rotation.y = PI * 0.88
	await _shot("debout", Vector3(0, 1.4, 7.6), Vector3(0, 0.92, 0))
	for n in _stage.get_children():
		n.visible = n is MeshInstance3D
	var x := -2.4
	for f: String in SkierModel.OUTFITS[1].choix:
		var p := SkierModel.piece(f, SkierModel.OUTFITS[1].choix[f])
		p.position.x = x
		p.rotation.y = PI * 0.85
		_stage.add_child(p)
		x += 0.48
	await _shot("pieces", Vector3(0, 1.4, 8.2), Vector3(0, 0.85, 0))


func _objects() -> void:
	_floor(Vector3.ZERO, 0.0)
	var poses := {"ski": Vector3(-2.2, 0, 0), "snowboard": Vector3(1.7, 0, 0), "baton": Vector3(-3.0, 0, 0)}
	for f: String in poses:
		var liste := SkierGear.articles(f)
		var fixations := SkierGear.articles("fixation")
		for i in liste.size():
			var n := SkierModel.piece(f, liste[i].id)
			var pas := 0.52 if f == "snowboard" else (0.38 if f == "ski" else 0.16)
			var ou: Vector3 = poses[f] + Vector3(i * pas, 1.06, 0)
			if f == "ski":
				var fix := SkierModel.piece("fixation", fixations[i % fixations.size()].id)
				n.add_child(fix)
			if f == "baton":
				ou.y = 0.02
			n.transform = Transform3D(Basis(Vector3.RIGHT, 1.25 if f != "baton" else 0.0) * (0.95 if f != "baton" else 1.0), ou)
			_stage.add_child(n)
	await _shot("face", Vector3(0.4, 1.3, 11.2), Vector3(0.4, 0.95, 0))
	await _shot("skis", Vector3(-1.2, 1.3, 6.0), Vector3(-0.5, 0.98, 0))
	await _shot("fixations", Vector3(-1.9, 1.6, 2.6), Vector3(-1.4, 1.0, 0))
	await _shot("batons", Vector3(-2.7, 1.3, 2.5), Vector3(-2.7, 1.0, 0))


## Cinq skieurs portent à eux cinq tout le catalogue.
func _serie() -> void:
	_floor(Vector3.ZERO, 0.0)
	for i in 5:
		var m := SkierModel.new()
		_stage.add_child(m)
		m.dress(i, false)
		var choix := {}
		for f: Dictionary in SkierGear.donnees().familles:
			if f.get("portable", false):
				choix[f.id] = f.articles[i + (1 if f.id == "sac" else 0)].id
		m.wear(choix)
		m.position.x = i * 1.15 - 2.3
		m.rotation.y = PI
		for n in 40:
			m.pose_idle(1.0 / 60.0)
	await _shot("face", Vector3(0, 1.2, 9.5), Vector3(0, 0.9, 0))
	await _shot("dos", Vector3(0, 1.4, -9.5), Vector3(0, 0.9, 0))
	for i in 5:
		var x := i * 1.15 - 2.3
		await _shot("tete%d" % i, Vector3(x + 0.9, 1.75, 1.35), Vector3(x, 1.60, 0))
		await _shot("profil%d" % i, Vector3(x + 0.55, 1.75, -2.2), Vector3(x, 1.30, 0))
		await _shot("mains%d" % i, Vector3(x + 0.6, 1.3, 2.0), Vector3(x, 1.0, 0.1))
		await _shot("pieds%d" % i, Vector3(x + 1.0, 0.8, 2.0), Vector3(x, 0.42, 0))


## Cherche les pixels invalides (noirs) et leur halo, avec le lissage et l'éclat du jeu : compte par version du shader.
func _points() -> void:
	_floor(Vector3.ZERO, 0.0)
	var tous: Array[SkierModel] = []
	for i in 6:
		var m := SkierModel.new()
		_stage.add_child(m)
		m.dress(i, false)
		m.position.x = i * 1.0 - 2.5
		m.rotation.y = PI * (i % 2)
		for k in 40:
			m.pose_idle(1.0 / 60.0)
		tous.append(m)
	var env: Environment = (find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.6
	var code: String = (load("res://shaders/skier.gdshader") as Shader).code
	var c := ["pow(max(COLOR.g, 0.0), 0.4545)", "pow(COLOR.g, 0.4545)"]
	var n := ["normalize(dot(bosse, bosse) > 1e-24 ? bosse : NORMAL)", "normalize(bosse + NORMAL * 1e-9)"]
	assert(code.contains(c[0]) and code.contains(n[0]))
	var essais := {"corrige": code, "sans_garde_couleur": code.replace(c[0], c[1]), "sans_garde_normale": code.replace(n[0], n[1]),
		"avant": code.replace(c[0], c[1]).replace(n[0], n[1])}
	for nom: String in essais:
		var sh := Shader.new()
		sh.code = essais[nom]
		for m in tous:
			for mat in m._mats:
				mat.shader = sh
		var noirs := 0
		var brules := 0
		for vue: Array in [["loin", Vector3(0, 1.3, 9.0), Vector3(0, 0.9, 0)], ["pres", Vector3(-0.6, 1.7, 2.2), Vector3(-0.6, 1.35, 0)]]:
			await _shot("%s_%s" % [nom, vue[0]], vue[1], vue[2])
			var im := get_viewport().get_texture().get_image()
			for y in im.get_height():
				for x in im.get_width():
					var p := im.get_pixel(x, y)
					noirs += int(p.r + p.g + p.b < 0.012)
					brules += int(minf(p.r, minf(p.g, p.b)) > 0.985)
		print("points, %s : %d pixels noirs, %d pixels brûlés" % [nom, noirs, brules])


func _death(outfit: int, board: bool) -> void:
	var tilt := deg_to_rad(PENTE)
	_floor(Vector3.ZERO, tilt)
	var s := Mort.new()
	s.station = StationData.new()
	s.death_time = -1.0
	s.vel = Vector3(0, -4, -14)
	s.view_yaw = 0.3
	s.normal = Vector3(0, 1, 0).rotated(Vector3.RIGHT, -tilt)
	var m := SkierModel.new()
	_stage.add_child(m)
	m.dress(outfit, board)
	for n in 60:
		m.pose_from(s, Skier.Controls.new(), 1.0 / 60.0)
	s.death_time = 0.0
	s.death_impact = s.vel
	for n in 150:
		m.pose_from(s, Skier.Controls.new(), 1.0 / 60.0)
		if n in [6, 18, 36, 60, 100, 149]:
			await _shot("%03d" % n, Vector3(7, 3.5, 7), Vector3(0, -1.2, -3))
