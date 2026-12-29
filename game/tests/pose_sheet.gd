extends Node3D
## Planche d'attitudes du skieur : godot res://tests/pose_sheet.tscn -- <image sans extension> [tenue] [snowboard]
## Chaque case fige une situation de glisse sans charger de station, pour juger l'animation.

const CASES := [
	["Glisse", {}], ["Virage droite", {"edge": 0.9, "lean": 0.68, "v": 15.0, "turn": 0.6}], ["Virage gauche", {"edge": -0.9, "lean": -0.68, "v": 15.0, "turn": -0.6}],
	["Vitesse", {"tuck": 1.0, "v": 30.0}], ["Freinage", {"brake": 1.0, "v": 14.0}], ["Chasse-neige", {"brake": 1.0, "v": 2.5}],
	["Planté", {"plant": true, "v": 12.0}], ["Compression", {"leg": -0.32, "v": 18.0}], ["Saut", {"air": true, "v": 16.0}],
	["Poussée avant", {"push": 0.55, "tuck": 1.0, "v": 2.5}], ["Poussée arrière", {"push": 0.30, "tuck": 1.0, "v": 2.5}], ["Déséquilibre", {"balance": 0.3, "v": 18.0}],
	["Chute 0,3 s", {"fall": 0.3, "v": 14.0}], ["Chute 0,7 s", {"fall": 0.7, "v": 9.0}], ["Relevé", {"fall": 1.35, "v": 0.5}],
	["Peaux", {"skins": true, "push": 0.2, "v": 1.2}], ["Télésiège", {"seat": true}], ["De face", {"view": 2.7}],
]


func _ready() -> void:
	Save.persistent = false
	var a := OS.get_cmdline_user_args()
	var outfit := int(a[1]) if a.size() > 1 else 0
	var board := a.size() > 2
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("bcd0ee")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("7f97d8")
	env.environment.ambient_light_energy = 0.75
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, -0.7, 0)
	sun.light_color = Color("fff0c9")
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	add_child(sun)
	var floor_ := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Palette.SNOW_LIT
	mat.roughness = 1.0
	plane.material = mat
	floor_.mesh = plane
	add_child(floor_)
	var station := StationData.new()
	var people: Array[SkierModel] = []
	for i in CASES.size():
		var spec: Dictionary = CASES[i][1]
		var at := Vector3((i % 6 - 2.5) * 2.35, 0, (i / 6 - 1) * 9.0)
		var s := Skier.new()
		s.station = station
		s.pos = at
		s.view_pos = at
		s.view_yaw = spec.get("view", 0.45)
		s.yaw = s.view_yaw
		var v: float = spec.get("v", 9.0)
		s.vel = Vector3(-sin(s.yaw), 0, -cos(s.yaw)) * v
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
		if s.airborne:
			s.view_pos.y += 0.6
			s.leg = -0.16
		if spec.has("fall"):
			s.fall_age = spec.fall
			s.fall_timer = Tuning.FALL_TIME - s.fall_age
			s.fall_side = 1.0
		var c := Skier.Controls.new()
		c.steer = signf(s.edge)
		var m := SkierModel.new()
		add_child(m)
		people.append(m)
		m.dress(outfit if a.size() > 1 else i, board)
		if spec.has("seat"):
			m.pose_seated(Transform3D(Basis(Vector3.UP, 0.45), at + Vector3(0, 0.6, 0)))
		else:
			if spec.has("plant"):
				m._was_edge = -0.5
				s.edge = 0.1
			for n in 90:
				m.pose_from(s, c, 1.0 / 60.0)
				if spec.has("plant"):
					m._plant = 0.55
		var l := Label3D.new()
		l.text = CASES[i][0]
		l.font_size = 34
		l.pixel_size = 0.005
		l.modulate = Palette.INK
		l.outline_size = 0
		l.position = at + Vector3(0, 0.02, 1.25)
		l.rotation.x = -PI * 0.5
		add_child(l)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 20
	get_viewport().msaa_3d = Viewport.MSAA_4X
	for row in 6:
		var x := (row % 2 - 0.5) * 7.05
		var z := (row / 2 - 1) * 9.0
		cam.position = Vector3(x, 2.6, z + 8.2)
		cam.look_at(Vector3(x, 0.72, z))
		for n in people.size():
			people[n].visible = n / 3 == row
		for i in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%d.png" % [a[0], row + 1])
	get_tree().quit()
