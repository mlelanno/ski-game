extends "res://tests/v4_parc.gd"
## Figures sur les vrais tremplins : mesures, ou planches de profil toutes les 0,1 s (avec affichage).
## godot res://tests/v4_figures_parc.tscn -- <station> [dossier] [planche]


func _ready() -> void:
	Save.persistent = false
	GameInput.install()
	var a := OS.get_cmdline_user_args()
	w = World.build(a[0])
	add_child(w)
	await get_tree().process_frame
	if a.size() > 1:
		await _planches(a[1], a.size() > 2)
		get_tree().quit()
		return
	for m: Dictionary in w.parc.sites()[0].modules:
		if m.genre == "tremplin":
			print("%s : angle lèvre %.2f, haut %.2f, rayon %.0f, allure %.1f, air prévu %.2f, table %.1f à %.1f" % [m.taille, m.tan, m.haut, m.rayon, m.allure, m.air, m.genou, m.long])
			for saut: float in [0.0, 1.0, 2.5, 5.0]:
				_mesure(m, saut)
			for cas: Array in [["S", 1.0, 0.0], ["W", -1.0, 0.0], ["D", 0.0, 1.0], ["S+D", 1.0, 1.0], ["W+A", -1.0, -1.0]]:
				_fenetre(m, cas)
	get_tree().quit()


func _mesure(m: Dictionary, elan: float) -> void:
	var s := _skieur(m.o - m.cap * 12.0, m.cap, sqrt(pow(float(m.allure), 2.0) + 12.0 * float(m.haut)))
	var c := Skier.Controls.new()
	var t := 0.0
	var haut := 0.0
	var vl := 0.0
	var vy := 0.0
	while t < 6.0:
		var ou := (Vector2(s.pos.x, s.pos.z) - (m.o as Vector2)).dot(m.cap)
		_tenir(s, c, m.o, m.cap)
		c.jump_held = elan > 0.0 and ou > float(m.levre) - elan
		if not s.airborne:
			vl = s.speed()
		s.step(1.0 / 120.0, c)
		t += 1.0 / 120.0
		if s.airborne and s.air_time < 0.01:
			vy = s.vel.y
		if s.airborne:
			haut = maxf(haut, s.pos.y - w.station.height_at(s.pos.x, s.pos.z))
		elif ou > float(m.levre) + 2.0:
			print("   élan %.1f m : lèvre %.1f m/s, vy %.1f, air %.2f s, haut %.1f m, retombe à %.1f, chute %s" % [elan, vl, vy, s.air_time, haut, ou, s.fall_timer > 0.0])
			return

## La même figure, touche relâchée de plus en plus tard : combien de temps la réception reste-t-elle bonne ?
func _fenetre(m: Dictionary, cas: Array) -> void:
	print("   ", cas[0])
	for ouvre: float in [0.3, 0.6, 0.8, 1.0, 1.2, 1.4, 1.6, 2.5]:
		var r := joue(m, cas[1], cas[2], ouvre)
		print("      %.1f %s | %.0f° cap %.0f° | %.2f t %.0f° | air %.2f | %.1f rad/s, %.0f rad/s² | %s%s" % [ouvre, r.nom, rad_to_deg(r.penche), r.cap, r.flips, r.vrilles, r.air, r.vite, r.accel, r.etat, r.tour])


func joue(m: Dictionary, salto: float, cote: float, ouvre: float) -> Dictionary:
	var s := _skieur(m.o - m.cap * 12.0, m.cap, sqrt(pow(float(m.allure), 2.0) + 12.0 * float(m.haut)))
	var c := Skier.Controls.new()
	var out := {"nom": "", "penche": 0.0, "cap": 0.0, "flips": 0.0, "vrilles": 0.0, "air": 0.0, "vite": 0.0, "accel": 0.0, "etat": "", "tour": ""}
	s.figure.connect(func(f: Dictionary) -> void: out.nom = f.nom)
	var w0 := Vector3.ZERO
	for i in 900:
		var ou := (Vector2(s.pos.x, s.pos.z) - (m.o as Vector2)).dot(m.cap)
		_tenir(s, c, m.o, m.cap)
		c.jump_held = ou > float(m.levre) - 4.0
		var tenue := ou > float(m.levre) - 1.5 and (ou < float(m.levre) or s.air_time < ouvre)
		if tenue or s.airborne:
			c.steer = cote if tenue else 0.0
		c.brake = float(tenue and salto > 0.0)
		c.tuck = float(tenue and salto < 0.0)
		var vol := s.airborne
		s.step(1.0 / 120.0, c)
		var a := s.figure_air
		if s.airborne and ou > float(m.levre) - 2.0:
			if vol:
				out.accel = maxf(out.accel, (a.vitesse - w0).length() * 120.0)
			w0 = a.vitesse
			out.vite = maxf(out.vite, w0.length())
			out.penche = a.penche()
			out.flips = a.flip / TAU
			out.vrilles = rad_to_deg(a.vrille)
			out.air = s.air_time
			if absf(a.flip) < TAU and absf(a.vrille) < TAU:
				out.tour = ""
			elif out.tour == "":
				out.tour = ", 1er tour %.2f" % s.air_time
		elif vol and ou > float(m.levre) + 2.0:
			out.cap = rad_to_deg(s.yaw)
			out.etat = "CHUTE" if s.fall_timer > 0.0 else "main" if s.recu_main > 0.0 else "flexion" if s.recu.length() > Tuning.FIG_PROPRE else "propre"
			break
	return out

const COLS := 13
const CASE := Vector2i(150, 190)

func _planches(dossier: String, board: bool) -> void:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.3
	add_child(cam)
	cam.make_current()
	get_window().size = Vector2i(600, 760)
	for taille: String in ["moyen", "grand"]:
		var m: Dictionary
		for x: Dictionary in w.parc.sites()[0].modules:
			if x.genre == "tremplin" and x.taille == taille:
				m = x
		# touche relâchée à, puis grab
		var cas := [["backflip", 1.0, 0.0, 0.8, ""], ["360", 0.0, 1.0, 0.7, ""], ["cork", 1.0, 1.0, 0.75, ""], ["frontflip", -1.0, 0.0, 0.8, ""], ["grab", 0.0, 0.0, 0.0, "a"], ["grab_b", 0.0, 1.0, 0.3, "b"]]
		if taille == "grand":
			cas = [["backflip", 1.0, 0.0, 0.7, ""], ["cork", 1.0, 1.0, 0.65, ""], ["540", 0.0, 1.0, 1.5, "a"], ["rate", 1.0, 0.0, 0.95, ""]]
		for x: Array in cas:
			await _planche(cam, m, x, "%s/%s_%s_%s.png" % [dossier, "surf" if board else "ski", taille, x[0]], board)


func _planche(cam: Camera3D, m: Dictionary, x: Array, nom: String, board: bool) -> void:
	var s := _skieur(m.o - m.cap * 12.0, m.cap, sqrt(pow(float(m.allure), 2.0) + 12.0 * float(m.haut)))
	s.board = board
	var corps := SkierModel.new()
	add_child(corps)
	corps.dress(0, board)
	var c := Skier.Controls.new()
	var feuille := Image.create(CASE.x * COLS, CASE.y * 2, false, Image.FORMAT_RGB8)
	var n := 0
	var t := -1.0
	var cap := Vector3(m.cap.x, 0.0, m.cap.y)
	while n < COLS * 2 and t < 4.0:
		var ou := (Vector2(s.pos.x, s.pos.z) - (m.o as Vector2)).dot(m.cap)
		_tenir(s, c, m.o, m.cap)
		c.jump_held = ou > float(m.levre) - 4.0 and not (s.airborne and ou > float(m.levre))
		var tenue: bool = ou > float(m.levre) - 1.5 and (ou < float(m.levre) or s.airborne and s.air_time < x[3])
		if tenue or s.airborne:
			c.steer = x[2] if tenue else 0.0
		c.brake = float(tenue and x[1] > 0.0)
		c.tuck = float(tenue and x[1] < 0.0)
		var tient: bool = x[4] != "" and s.airborne and s.air_time > 0.25 and s.figure_air.reste > 0.4
		c.grab_a = tient and x[4] == "a"
		c.grab_b = tient and x[4] == "b"
		s.step(1.0 / 60.0, c)
		corps.pose_from(s, c, 1.0 / 60.0)
		if ou > float(m.levre) - 2.6:
			t = maxf(t, 0.0) + 1.0 / 60.0
		if t >= n * 0.1:
			var vers := s.view_pos + Vector3(0, 0.75, 0)
			cam.position = vers + Basis(Vector3.UP, 0.25) * cap.cross(Vector3.UP) * 9.0 + Vector3(0, 0.8, 0)
			cam.look_at(vers)
			for i in 2:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
			feuille.blit_rect(img, Rect2i(Vector2i.ZERO, CASE), Vector2i(n % COLS * CASE.x, n / COLS * CASE.y))
			n += 1
	feuille.save_png(nom)
	corps.free()