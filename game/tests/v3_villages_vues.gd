extends "res://tests/shots.gd"
## Bâtiments vus de près, six par planche :
## godot res://tests/v3_villages_vues.tscn -- <station> <dossier> <heure> [genre,genre…]
## Genres : eglise, chapelle, grand, chalet, pente (la plus raide), petit, entree ; ou « x:z » pour un lieu précis.

const VIGNETTE := Vector2i(960, 540)


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	id = a[0]
	out = a[1]
	var heure := float(a[2])
	var genres: PackedStringArray = (a[3] if a.size() > 3 else "grand,chalet,pente,entree,petit,eglise").split(",")
	Save.persistent = false
	Save.progress = {"derniere": id}
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	var t0 := Time.get_ticks_msec()
	while not main.loaded():
		await get_tree().process_frame
	print("chargement %s : %d ms" % [id, Time.get_ticks_msec() - t0])
	main.world.sky.auto_weather = false
	await frames(8)
	_play()
	main._fade.visible = false
	main.hud.visible = false
	main.model.visible = false
	var planche := Image.create(VIGNETTE.x * 2, VIGNETTE.y * ceili(genres.size() / 2.0), false, Image.FORMAT_RGB8)
	for i in genres.size():
		var b := _choix(genres[i])
		if b.is_empty():
			continue
		await _cadre(b, heure, genres[i])
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.resize(VIGNETTE.x, VIGNETTE.y, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(im, Rect2i(Vector2i.ZERO, VIGNETTE), Vector2i(i % 2, i / 2) * VIGNETTE)
		print("%s : (%.0f, %.0f) %.0f x %.0f m, haut %.0f, usage %d" % [genres[i], b[0], b[1], b[2], b[3], b[5], b[6]])
	planche.save_png("%s/%s_%s_%s.png" % [out, id, a[2], genres[0].replace(":", "_")])
	get_tree().quit()


func _choix(genre: String) -> Array:
	var tous := []
	for c: Array in main.world.village._quartiers.values():
		tous.append_array(c)
	var mieux := []
	var note := -INF
	var but := Vector2.INF
	if genre.contains(":"):
		but = Vector2(float(genre.get_slice(":", 0)), float(genre.get_slice(":", 1)))
	for b: Array in tous:
		var aire: float = b[2] * b[3]
		var e := main.world.station.footprint(b[0], b[1], b[2], b[3], b[4])
		var seul := 0.0 if main.world.village._archi._voisins(b).is_empty() else -30.0
		var n := -INF
		if but != Vector2.INF:
			n = -but.distance_to(Vector2(b[0], b[1]))
		elif genre == "eglise" and b[6] == 4 and minf(b[2], b[3]) > 6.0:
			n = e.y - e.x + aire * 0.01
		elif genre == "chapelle" and b[6] == 4 and minf(b[2], b[3]) <= 6.0:
			n = e.y - e.x
		elif genre == "grand" and aire > 600.0 and aire < 1800.0:
			n = seul + b[5]
		elif genre == "chalet" and aire > 110.0 and aire < 260.0 and b[6] != 4:
			n = seul - absf(e.y - e.x - 1.5)
		elif genre == "entree" and aire > 100.0 and aire < 400.0 and b[6] != 4:
			n = seul - absf(e.y - e.x - 0.6)
		elif genre == "pente" and aire > 90.0 and aire < 400.0:
			n = seul + e.y - e.x
		elif genre == "petit" and aire < 45.0:
			n = seul - absf(e.y - e.x - 1.0)
		if n > note:
			note = n
			mieux = b
	return mieux


## Vue de trois quarts : côté de l'entrée pour « entree », sinon côté aval.
func _cadre(b: Array, heure: float, genre: String) -> void:
	main.set_process(false)
	main.set_physics_process(false)
	var st := main.world.station
	var archi := main.world.village._archi
	var c := Vector3(b[0], 0, b[1])
	var pente := st.normal_at(c.x, c.z, 8.0)
	var vers := Vector3(pente.x, 0, pente.z).normalized() if pente.y < 0.999 else Vector3.BACK
	if genre == "entree":
		var f := archi.fiche(b)
		var v: Dictionary = f.volumes[0]
		var e := archi._entree(f, v, 0)
		if e.x >= 0:
			vers = (v.xf as Transform3D).basis * (Basis(Vector3.UP, e.x * PI / 2) * Vector3(0, 0, 1))
	vers = vers.rotated(Vector3.UP, 0.6)
	var haut := minf(b[5], 26.0)
	var de := c + vers * (Vector2(b[2], b[3]).length() * 0.55 + haut * 0.75 + 3.0)
	de.y = st.height_at(de.x, de.z) + 2.2
	c.y = st.height_at(c.x, c.z) + haut * 0.42
	de.y = maxf(de.y, c.y - haut * 0.45)
	main.world.sky.hour = heure
	main.world.sky.set_weather(0, true)
	var cam := get_viewport().get_camera_3d()
	for i in 14:
		cam.look_at_from_position(de, c)
		main.world.advance(0.1, de)
		main.world.update_view(cam)
		await get_tree().process_frame
