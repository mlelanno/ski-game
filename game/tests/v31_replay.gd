extends "res://tests/shots.gd"
## Ralentis et vidéos : godot res://tests/v31_replay.tscn -- <station> <dossier> [ralenti]   (avec affichage)
## Ski, chute, motoneige et parapente sont enregistrés, rejoués, comparés, puis filmés.

var film: Replay
var bon := 0
var mauvais := 0
var temoins := []
var gardes := []                 ## [instant, empreinte de ce qui était affiché]


func dit(ok: bool, quoi: String) -> void:
	bon += int(ok)
	mauvais += int(not ok)
	print("%s %s" % ["OK   " if ok else "ÉCHEC", quoi])


## Os, matériel et engins tels qu'ils sont affichés, dans le repère du monde.
func empreinte() -> Array:
	var o := []
	var sq := main.model._skeleton
	for i in sq.get_bone_count():
		o.append(sq.global_transform * sq.get_bone_global_pose(i))
	for n: Node3D in main.model.find_children("*", "MeshInstance3D", true, false) + main.engins.find_children("*", "Node3D", true, false):
		if n.is_visible_in_tree() and not (n is VisualInstance3D and n.layers == 0):
			o.append(n.global_transform)
	return o


func ecart(x: Array, y: Array) -> float:
	if x.size() != y.size():
		return INF
	var e := 0.0
	for i in x.size():
		e = maxf(e, (x[i] as Transform3D).origin.distance_to(y[i].origin) + (x[i].basis.x - y[i].basis.x).length())
	return e


func joue(secondes: float, tuck: float, zigzag: float, suivre := true) -> void:
	for i in roundi(secondes * 60.0):
		main.controls.tuck = tuck
		main.controls.steer = (_follow() if suivre else 0.0) + sin(i / 60.0 * 1.6) * zigzag
		main._glide_step(1.0 / 60.0)
		main.world.advance(1.0 / 60.0, main.skier.pos, null)
		main.cam.follow(main.skier.view_pos, main.skier.view_yaw, main.skier.speed(), 1.0 / 60.0)
		film.noter(1.0 / 60.0)
		if i % 47 == 0:
			gardes.append([film.fin(), empreinte(), main.cam.global_transform])


## Image de la partie, à comparer avec le même instant rejoué.
func temoin(nom: String) -> void:
	main.hud.visible = false
	for i in 4:
		main.world.tracks.advance(main.skier.pos)
		main.world.update_view(main.cam)
		await get_tree().process_frame
	await image("vrai_" + nom)
	temoins.append([nom, film.fin()])


## Durée d'une image avec et sans enregistrement, en alternance dans la même descente.
func _cout() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var t := [[], []]
	for tour in 12:
		film.set_process(tour % 2 == 1)
		for i in 60:
			main.controls.steer = _follow()
			var t0 := Time.get_ticks_usec()
			await get_tree().process_frame
			if i > 5:
				t[tour % 2].append(Time.get_ticks_usec() - t0)
	for l: Array in t:
		l.sort()
	print("image sans / avec enregistrement : médiane %d / %d µs, 95 %% sous %d / %d µs" % [t[0][t[0].size() / 2], t[1][t[1].size() / 2], t[0][int(t[0].size() * 0.95)], t[1][int(t[1].size() * 0.95)]])
	film.set_process(true)
	var u := [Time.get_ticks_usec()]
	for i in 100:
		film._lister()
	u.append(Time.get_ticks_usec())
	for i in 100:
		film._relever()
	u.append(Time.get_ticks_usec())
	for i in 100:
		film._relever_gens(Replay.Instant.new(), film._images[-1])
	u.append(Time.get_ticks_usec())
	print("liste %d µs, relevé %d µs dont gens %d µs, %d nœuds, %d os, %d modèles" % [(u[1] - u[0]) / 100, (u[2] - u[1]) / 100, (u[3] - u[2]) / 100, film._noeuds.size(), main.model._skeleton.get_bone_count(), main.world.foule._pnjs.size()])
	Graphics.apply_window(get_window())


func image(nom: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, nom])


func _v_ralenti() -> void:
	_play()
	main._fade.visible = false
	film = main.get("replay")
	if film == null:                                    # tant que main.gd ne le porte pas
		film = Replay.new(main)
		main.add_child(film)
	await frames(8)
	# Coût en vraie partie, image par image.
	main.controls.tuck = 0.7
	for i in 240:
		main.controls.steer = _follow()
		await get_tree().process_frame
	print("coût d'une image gardée : %.0f µs, %d images, %.1f s" % [film.cout, film.nombre(), film.duree()])
	dit(film.nombre() > 100, "enregistre pendant la partie")
	await _cout()
	main.set_process(false)

	var avant := OS.get_static_memory_usage()
	joue(40.0, 0.6, 0.7)
	joue(12.0, 0.8, 0.8)
	var t_chute := film.fin()
	await temoin("ski")
	main.skier._crash("Un arbre")
	joue(1.1, 0.0, 0.0)
	await temoin("chute")
	joue(4.9, 0.0, 0.0)
	main.skier.fall_timer = 0.0
	joue(8.0, 0.4, 0.4)
	# Motoneige
	main.skier.vel = Vector3.ZERO
	main.skier.airborne = false
	main.engins._appeler()
	joue(0.3, 0.0, 0.0, false)
	main.engins._monter()
	var t_moto := film.fin()
	joue(12.0, 0.8, 0.3)
	print("moto : ", main.skier.engin == main.engins.moto, ", ", film.instant(film.fin()).etat[Replay.ENGIN])
	# Parapente, à 40 m du sol
	main.engins.quitter()
	joue(1.0, 0.0, 0.0)
	var s := main.skier
	main.engins._deployer()
	if main.engins.voile == null:
		main.engins.voile = Parapente.new()
		main.engins.add_child(main.engins.voile)
	main.engins.voile.deployer()
	main.engins.voile.gonfle = 1.0
	s.engin = main.engins.voile
	s.pos += Vector3.UP * 40.0
	s.airborne = true
	s.vel = s.forward() * 10.0
	var t_vol := film.fin()
	joue(14.0, 0.0, 0.3, false)
	dit(film.duree() > 88.0 and film.duree() < 90.1, "garde 90 s et pas plus : %.2f s, %d images" % [film.duree(), film.nombre()])
	var son := 0
	for n in film._images:
		son += n.son.size() if n else 0
	print("mémoire de l'enregistrement : %.0f Mo + son %.0f Mo prévus" % [(OS.get_static_memory_usage() - avant) / 1048576.0, film._taux * 90.0 * 8.0 / 1048576.0])

	# Ouverture : l'état avant doit être rendu exactement.
	var fige := empreinte()
	var cam := main.cam.global_transform
	var phases := main.world.lifts.lifts.map(func(l: Lift) -> float: return l.phase)
	var etat := Replay.ETAT.map(func(n: StringName) -> Variant: return s.get(n))
	main.set_process(true)
	var v := ReplayView.new(main, film)
	v.dossier = out + "/videos"
	main._push(v)
	v.joue = false
	await frames(3)

	var pire := 0.0
	var vus := 0
	for g: Array in gardes:
		if g[0] < film.debut():
			continue
		film.poser(g[0], 0.0)
		var e := ecart(g[1], empreinte())
		if e > pire:
			pire = e
			print("  t %.2f : écart %.4f" % [g[0], e])
		vus += 1
	dit(pire < 0.002, "relecture fidèle sur %d instants : écart maximal %.5f" % [vus, pire])

	v.visible = false
	for x: Array in temoins:
		v.t = x[1]
		v._pose_a = -1.0
		await frames(8)
		await image("rejeu_" + x[0])
	v.visible = true
	for x: Array in [["ski", film.debut() + 25.0], ["chute", t_chute + 0.9], ["moto", t_moto + 6.0], ["vol", t_vol + 7.0]]:
		for vue in 4:
			v.changer_vue(vue)
			v.aller(x[1] - 1.2)
			v.joue = true
			while v.t < x[1]:
				await get_tree().process_frame
			v.joue = false
			await frames(2)
			await image("%s_%d" % [x[0], vue])
	v.changer_vue(ReplayView.Vue.LIBRE)
	await frames(4)
	await image("libre")
	# Bord de piste : jamais un mur devant le skieur plus de 0,4 s (ligne de vue regardée tous les 25 cm).
	var us := Time.get_ticks_usec()
	v._spots.clear()
	v._reperer()
	us = Time.get_ticks_usec() - us
	var suivi := 0
	var de_suite := 0
	var masque := 0
	var u := v.film.debut()
	while u < v.film.fin():
		var o: Variant = v._poste(u)
		var mur := false
		if o == null:
			suivi += 1
		else:
			var q := v.film.position(u) + Vector3.UP
			var pas := ceili((o as Vector3).distance_to(q) / 0.25)
			for i in pas:
				mur = mur or main.cam._hits((o as Vector3).lerp(q, i / float(pas)), 0.1)
		de_suite = de_suite + 1 if mur else 0
		masque = maxi(masque, de_suite)
		u += 0.1
	dit(masque <= 4, "bord de piste dégagé : %d plans choisis en %.0f ms, caché %.1f s de suite au pire, suivi %.1f s" % [v._spots.size(), us / 1000.0, masque * 0.1, suivi * 0.1])
	v.changer_vue(ReplayView.Vue.BORD)
	for i in 16:
		v.aller(lerpf(v.film.debut(), v.film.fin(), (i + 0.5) / 16.0))
		await image("bord_%02d" % i)

	# Vidéo : 3 s autour de la chute, au ralenti, puis 2 s normales à 60 images.
	v.changer_vue(ReplayView.Vue.BORD)
	v.vitesse = 0.5
	v.couper(t_chute - 0.8, t_chute + 1.7)
	var t0 := Time.get_ticks_msec()
	v.exporter()
	await frames(8)
	for i in 60:
		await get_tree().process_frame
	await image("export")
	var fait: PackedStringArray = await v.finie
	dit(fait.size() == 1 and FileAccess.file_exists(fait[0]), "vidéo 30 i/s au ralenti : %s en %.1f s" % [fait, (Time.get_ticks_msec() - t0) / 1000.0])
	v.vitesse = 1.0
	v.cadence = 60
	v.changer_vue(ReplayView.Vue.DRONE)
	v.couper(t_moto + 4.0, t_moto + 7.0)
	t0 = Time.get_ticks_msec()
	v.exporter()
	fait = await v.finie
	dit(fait.size() == 1, "vidéo 60 i/s : %s en %.1f s" % [fait, (Time.get_ticks_msec() - t0) / 1000.0])
	var la := DirAccess.get_files_at(v.dossier).size()
	v.exporter()
	await frames(8)
	for i in 40:
		await get_tree().process_frame
	v._annule = true
	fait = await v.finie
	dit(fait.is_empty() and DirAccess.get_files_at(v.dossier).size() == la, "annulation : rien ne reste")

	main.set_process(false)
	main.back()
	await frames(3)
	dit(ecart(fige, empreinte()) < 0.0005, "sortie : personnage et engins comme avant (%.6f)" % ecart(fige, empreinte()))
	dit(cam.is_equal_approx(main.cam.global_transform), "sortie : caméra comme avant")
	dit(phases == main.world.lifts.lifts.map(func(l: Lift) -> float: return l.phase), "sortie : remontées comme avant")
	dit(etat == Replay.ETAT.map(func(n: StringName) -> Variant: return s.get(n)) and Engine.time_scale == 1.0, "sortie : skieur et temps comme avant")
	joue(0.5, 0.0, 0.0, false)
	main.set_process(true)
	await frames(8)
	print("RESULTAT %d bons, %d échecs" % [bon, mauvais])
