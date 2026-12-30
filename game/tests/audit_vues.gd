extends Node
## Photographie des points du monde réel, sous deux azimuts, et les range en planches.
## godot res://tests/audit_vues.tscn -- <station> <points.json> <préfixe des planches>
## points.json : [{"nom": "...", "x": 0, "y": 0, "z": 0, "r": 8, "a": 40}] ; r = recul en mètres, a = azimut (facultatif).

const CASE := Vector2i(470, 330)
const COLONNES := 4
const LIGNES := 4

var main: Main


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var points: Array = JSON.parse_string(FileAccess.get_file_as_string(a[1]))
	Save.persistent = false
	Save.progress = {"derniere": a[0]}
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	var w := main.world
	w.sky.auto_weather = false
	main.start()
	main.close_screen()
	main.start_photo()
	main.set_process(false)
	main.set_physics_process(false)
	for c in main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for c in main.find_children("*", "Control", true, false):
		(c as Control).visible = false
	w.sky.hour = 11.5
	w.sky.set_weather(0, true)
	var couche := CanvasLayer.new()
	var mot := Label.new()
	mot.add_theme_font_size_override("font_size", 26)
	mot.add_theme_color_override("font_outline_color", Color.BLACK)
	mot.add_theme_constant_override("outline_size", 8)
	mot.position = Vector2(8, 4)
	couche.add_child(mot)
	add_child(couche)
	var cam := get_viewport().get_camera_3d()
	cam.near = 0.1
	var feuille: Image
	var k := 0
	for p: Dictionary in points:
		w.sky.hour = 11.5
		w.sky.set_weather(0, true)
		var but := Vector3(p.x, p.y, p.z)
		var r: float = p.get("r", 8.0)
		var pris: Array[float] = []
		for cote in 2:
			var az := _azimut(but, r, deg_to_rad(float(p.get("a", 35.0)) + 180.0 * cote), pris)
			pris.append(az)
			var de := _oeil(but, r, az)
			mot.text = "%s  %.0f %.0f %.0f" % [p.nom, p.x, p.y, p.z]
			for i in 14:
				cam.look_at_from_position(de, but)
				w.advance(0.1, de)
				w.update_view(cam)
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var n := k % (COLONNES * LIGNES)
			if n == 0:
				feuille = Image.create(CASE.x * COLONNES, CASE.y * LIGNES, false, Image.FORMAT_RGB8)
			var im := get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			im.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
			feuille.blit_rect(im, Rect2i(Vector2i.ZERO, CASE - Vector2i(3, 3)), Vector2i(n % COLONNES * CASE.x, n / COLONNES * CASE.y))
			k += 1
			if n == COLONNES * LIGNES - 1 or k == points.size() * 2:
				feuille.save_jpg("%s_%02d.jpg" % [a[2], (k - 1) / (COLONNES * LIGNES) + 1], 0.88)
	print("AUDIT vues %s : %d points" % [a[0], points.size()])
	get_tree().quit()

func _oeil(but: Vector3, r: float, az: float) -> Vector3:
	var de := but + Vector3(cos(az), 0.32, sin(az)) * r
	de.y = maxf(de.y, main.world.station.height_at(de.x, de.z) + 1.0)
	return de


## L'azimut le plus dégagé, le plus près possible de celui demandé et loin de ceux déjà pris.
func _azimut(but: Vector3, r: float, voulu: float, pris: Array[float]) -> float:
	var note := -1e9
	var choix := voulu
	for i in 16:
		var az := voulu + TAU * i / 16.0
		var de := _oeil(but, r, az)
		var n := -absf(wrapf(az - voulu, -PI, PI)) * 0.5
		for a in pris:
			n -= maxf(0.0, 1.2 - absf(wrapf(az - a, -PI, PI))) * 4.0
		var d := 0.0
		while d < r - 1.0:
			var q := de.lerp(but, d / r)
			if main.world.village.blocks(q, 0.4):
				n -= 1.0
			if main.world.station.trees_near(q.x, q.z).any(func(t: Vector3) -> bool: return Vector2(t.x - q.x, t.y - q.z).length() < 2.0):
				n -= 0.6
			d += 1.0
		if n > note:
			note = n
			choix = az
	return choix