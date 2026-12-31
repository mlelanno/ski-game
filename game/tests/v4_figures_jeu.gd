extends "res://tests/v31_replay.gd"
## Figures dans le vrai jeu : caméra, message, ralenti. godot res://tests/v4_figures_jeu.tscn -- <station> <dossier> figures   (avec affichage)


## Un saut de `air` secondes environ ; touches tenues de 0,05 s à `fin`. Une vignette toutes les 0,15 s.
func _saut(nom: String, steer: float, brake: float, tuck: float, grab: bool, fin: float) -> void:
	var s := main.skier
	var c := main.controls
	c.steer = 0.0
	c.tuck = 0.0
	s.fall_timer = 0.0
	s.vel = s.vel.limit_length(15.0)
	s.vel.y += 6.0
	s._take_off(0.0, true)
	var dites := []
	s.figure.connect(func(f: Dictionary) -> void: dites.append(f), CONNECT_ONE_SHOT)
	var planche := Image.create(480 * 4, 270 * 2, false, Image.FORMAT_RGB8)
	var cap := main.cam._yaw.x
	var pire := 0.0
	var roulis := 0.0
	var n := 0
	for i in 110:
		var t := i / 60.0
		var tient := t >= 0.05 and t < fin
		c.steer = steer * float(tient)
		c.brake = brake * float(tient)
		c.tuck = tuck * float(tient)
		c.grab_a = grab and tient
		main._glide_step(1.0 / 60.0)
		main.cam.follow(s.view_pos, s.view_yaw, s.speed(), 1.0 / 60.0)
		film.noter(1.0 / 60.0)
		gardes.append([film.fin(), empreinte(), main.cam.global_transform])
		pire = maxf(pire, absf(wrapf(main.cam._yaw.x - cap, -PI, PI)) * 60.0)
		cap = main.cam._yaw.x
		roulis = maxf(roulis, absf(main.cam.global_basis.x.y))
		if n < 8 and t >= 0.02 + n * 0.17:
			main.world.update_view(main.cam)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(480, 270)
			planche.blit_rect(img, Rect2i(0, 0, 480, 270), Vector2i(n % 4 * 480, n / 4 * 270))
			n += 1
	c.grab_a = false
	planche.save_png("%s/%s_%s.png" % [out, id, nom])
	print("%s : %s" % [nom, dites])
	dit(dites.size() == 1 and dites[0].reussie, "%s annoncé et posé" % nom)
	var lus := []
	for l: Label in main.hud._toasts.find_children("*", "Label", true, false):
		lus.append(l.text)
	print("messages : %s" % [lus])
	dit(dites.size() == 1 and dites[0].nom in lus, "%s : message à l'écran" % nom)
	main.world.update_view(main.cam)
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s_message.png" % [out, id, nom])
	dit(pire < 1.6 and roulis < 0.2, "%s : la caméra ne tourne pas avec le corps (%.2f rad/s, roulis %.2f)" % [nom, pire, roulis])


func _v_figures() -> void:
	_play()
	main._fade.visible = false
	film = main.get("replay")
	await frames(8)
	main.set_process(false)
	joue(6.0, 0.5, 0.0)
	await _saut("backflip", 0.0, 1.0, 0.0, false, 0.80)
	joue(2.0, 0.3, 0.0)
	await _saut("cork", 1.0, 1.0, 0.0, false, 0.85)
	joue(2.0, 0.3, 0.0)
	await _saut("180", -1.0, 0.0, 0.0, true, 0.42)
	var pire := 0.0
	main.set_process(true)
	var v := ReplayView.new(main, film)
	main._push(v)
	v.joue = false
	await frames(3)
	for g: Array in gardes:
		film.poser(g[0], 0.0)
		pire = maxf(pire, ecart(g[1], empreinte()))
	dit(pire < 0.01, "le ralenti rejoue les figures : écart %.4f" % pire)
	main.close_screen()