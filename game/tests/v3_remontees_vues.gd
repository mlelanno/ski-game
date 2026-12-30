extends "res://tests/shots.gd"
## Une vue de chaque sorte de remontée d'une station : les deux gares, un pylône, le véhicule, la voie, le tunnel.
## godot --path game res://tests/v3_remontees_vues.tscn -- <station> <dossier> [x,z,recul,haut ...]
## Avec des coordonnées, seulement ces points-là. Images en JPEG.

var _n := 0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	id = a[0]
	out = a[1]
	Save.persistent = false
	Save.progress = {"derniere": id}
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	main.world.sky.auto_weather = false
	_play()
	main._fade.visible = false
	main.start_photo()
	main._photo_hint.visible = false
	main.hud.visible = false
	main.model.visible = false
	if a.size() > 2:
		for s in a.slice(2):
			var c := s.split_floats(",")
			await _vue(main.world.station.ground(c[0], c[1]) + Vector3(0, 3.0, 0), c[2], c[3], "point")
		get_tree().quit()
		return
	var vus := {}
	for l in main.world.lifts.lifts:
		var sorte := "%s_%s%s" % [Lift.type_label(l.info), l.info.get("seats", 0), "d" if l.detachable else ""]
		if vus.has(sorte) or l.length < 30.0:
			continue
		vus[sorte] = true
		await _vue(l.at(4.0).origin - Vector3(0, 1.5, 0), 21.0 if l.kind != "telepherique" else 38.0, 3.0, sorte + "_bas")
		await _vue(l.at(l.length - 4.0).origin - Vector3(0, 1.5, 0), 21.0 if l.kind != "telepherique" else 38.0, 3.0, sorte + "_haut")
		if not l.pylons.is_empty():
			var p := l.supports[l.pylons[l.pylons.size() / 2]]
			var h := p.y - main.world.station.height_at(p.x, p.z)
			await _vue(p - Vector3(0, h * 0.35, 0), h * 0.9 + 12.0, 1.0, sorte + "_pylone")
			main.world.sky.hour = 20.5
			main.world.sky.apply()
			await _vue(l.at(4.0).origin - Vector3(0, 1.5, 0), 24.0, 3.0, sorte + "_nuit")
			main.world.sky.hour = 10.5
			main.world.sky.apply()
		elif l.kind == "funiculaire":
			var sous := main.world.lifts._sous_terre(l, 0.0)
			var portails := 0
			for d in range(5, int(l.length) - 5, 5):
				if main.world.lifts._sous_terre(l, d) != sous:
					sous = not sous
					portails += 1
					if portails <= 2:
						await _vue(main.world.lifts._sur_rail(l, d - 5.0 if sous else d + 5.0) + Vector3(0, 2, 0), 20.0, 3.0, sorte + "_portail")
			await _vue(main.world.lifts._sur_rail(l, l.length * 0.4) + Vector3(0, 1, 0), 18.0, 5.0, sorte + "_voie")
	get_tree().quit()


## Regarde `but` depuis l'azimut le mieux dégagé, soleil plutôt dans le dos.
func _vue(but: Vector3, recul: float, haut: float, nom: String) -> void:
	var st := main.world.station
	var mieux := -INF
	var ou := but
	var l := main.world.sky.light_dir
	for i in 24:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0)
		var p := but + d * recul
		p.y = maxf(but.y + haut, st.height_at(p.x, p.z) + 1.7)
		var note := d.dot(Vector3(l.x, 0, l.z).normalized()) * 1.5 - absf(p.y - but.y - haut) * 0.15
		for k in range(1, 12):
			var q := but.lerp(p, k / 12.0 + 0.08)
			if st.height_at(q.x, q.z) > q.y - 0.4 or main.world.village.blocks(q, 1.0):
				note -= 2.0
			if k > 3 and main.world.solids.blocks(q, 0.5):
				note -= 1.0
			for t in st.trees_near(q.x, q.z):
				if Vector2(t.x - q.x, t.y - q.z).length() < 2.5:
					note -= 1.0
		if note > mieux:
			mieux = note
			ou = p
	main.cam.global_position = ou
	main.cam.look_at(but)
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s_%02d_%s.jpg" % [out, id, _n, nom.replace(" ", "_").replace("é", "e").replace("è", "e").replace("à", "a")], 0.9)
	_n += 1
