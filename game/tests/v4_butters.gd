extends Node3D
## Planches de profil des butters, une vue toutes les 0,15 s : godot res://tests/v4_butters.tscn -- <dossier>

const TESTS := preload("res://tests/v4_figures.gd")
const COLS := 10
const CASE := Vector2i(190, 190)


func _ready() -> void:
	Save.persistent = false
	var ciel := WorldEnvironment.new()
	ciel.environment = Environment.new()
	ciel.environment.background_mode = Environment.BG_COLOR
	ciel.environment.background_color = Color(0.45, 0.62, 0.8)
	ciel.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ciel.environment.ambient_light_color = Color(0.7, 0.8, 1.0)
	ciel.environment.ambient_light_energy = 0.4
	add_child(ciel)
	var soleil := DirectionalLight3D.new()
	soleil.rotation = Vector3(-0.9, 0.7, 0.0)
	soleil.shadow_enabled = true
	soleil.light_energy = 0.7
	add_child(soleil)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.5
	add_child(cam)
	cam.make_current()
	get_window().size = Vector2i(760, 760)
	var dossier := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(dossier)
	for board: bool in [false, true]:
		for x: Array in [["nose", 0.0, 1.0, 0.0], ["tail", 12.0, -1.0, 0.0], ["nose_360", 0.0, 1.0, 1.0], ["tail_180", 12.0, -1.0, -0.55]]:
			await _planche(cam, x, board, "%s/%s_%s.png" % [dossier, "surf" if board else "ski", x[0]])
	get_tree().quit()


func _planche(cam: Camera3D, x: Array, board: bool, nom: String) -> void:
	var sol := TESTS.Rampe.new(x[1], 0.0)
	var neige: SnowField = TESTS.SIM.Fixed.new("damée")
	add_child(neige)
	var piste := MeshInstance3D.new()
	piste.mesh = PlaneMesh.new()
	(piste.mesh as PlaneMesh).size = Vector2(60, 200)
	piste.rotation.x = deg_to_rad(x[1])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.6, 0.7)
	piste.material_override = mat
	add_child(piste)
	var s := TESTS.Essai.new()
	s.board = board
	s.setup(sol, neige)
	s.place(0.0, 5.0, Vector3(0, 0, 1))
	s.vel = (s.forward() - s.normal * s.forward().dot(s.normal)).normalized() * 9.0
	var corps := SkierModel.new()
	add_child(corps)
	corps.dress(0, board)
	var c := Skier.Controls.new()
	var feuille := Image.create(CASE.x * COLS, CASE.y * 2, false, Image.FORMAT_RGB8)
	var n := 0
	for i in 400:
		var t := i / 60.0
		c.jump_held = t > 0.2 and t < 0.4
		c.jump_released = i == 24
		var tenue := t > 0.5 and t < 2.9
		c.tuck = float(tenue and x[2] > 0.0)
		c.brake = float(tenue and x[2] < 0.0)
		c.steer = x[3] if t > 1.1 and t < 2.75 else 0.0
		s.step(1.0 / 60.0, c)
		corps.pose_from(s, c, 1.0 / 60.0)
		if t >= 0.35 + n * 0.15 and n < COLS * 2:
			var vers := s.view_pos + Vector3(0, 0.75, 0)
			cam.position = vers + Vector3(-9.0, 0.9, 1.6)
			cam.look_at(vers)
			for k in 2:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
			feuille.blit_rect(img, Rect2i(Vector2i.ZERO, CASE), Vector2i(n % COLS * CASE.x, n / COLS * CASE.y))
			n += 1
	feuille.save_png(nom)
	corps.free()
	piste.free()
	neige.free()
