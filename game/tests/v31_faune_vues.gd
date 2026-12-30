extends "res://tests/shots.gd"
## Planche de la faune, dans la station : par espèce, au repos, au pas, en alerte et en fuite, puis un rapace.
## godot --path game res://tests/v31_faune_vues.tscn -- <station> <dossier> faune

func _v_faune() -> void:
	_play()
	main.set_process(false)
	main.set_physics_process(false)
	main._fade.visible = false
	main._ui.visible = false
	main.model.visible = false
	var f := main.world.props.faune
	var cam: Camera3D = main.cam
	cam.fov = 30.0
	var vues: Array[Image] = []
	var faits := []
	for h in f._hardes:
		var b: Dictionary = h.betes[0]
		if b.kind in faits:
			continue
		faits.append(b.kind)
		var garrot: float = b.taille * b.echelle
		for etat: int in [Faune.BROUTE, Faune.GRATTE, Faune.MARCHE, Faune.GUETTE, Faune.FUIT]:
			b.etat = etat
			b.attente = 50.0
			var n: Node3D = b.node
			var cote := n.basis.x.normalized() * 0.9 - n.basis.z.normalized() * 0.45
			var loin := n.position + cote * 300.0
			if etat in [Faune.MARCHE, Faune.FUIT]:
				b.but = Vector2(n.position.x, n.position.z) - Vector2(n.basis.z.x, n.basis.z.z).normalized() * 60.0
			f._reveil(loin)
			f._tic = 1e9
			for i in 75:
				f._vivre(b, h, 1.0 / 60.0, n.position + cote * 60.0)
			for k in 3:
				f._vivre(b, h, 1.0 / 60.0, n.position + cote * 60.0)
				var vise := n.position + Vector3(0, garrot * 0.62, 0)
				var de := vise + (n.basis.x.normalized() * 0.85 - n.basis.z.normalized() * 0.5 + Vector3(0, 0.12, 0)) * garrot * 5.2
				de.y = maxf(de.y, main.world.station.height_at(de.x, de.z) + 0.45 + main.world.snow.loose)
				cam.look_at_from_position(de, vise)
				main.world.update_view(cam)
				await get_tree().process_frame
			await _prend(vues, "%s" % b.kind)
	for b in f.betes:
		if b.has("col") and not b.kind in faits:
			faits.append(b.kind)
			var n: Node3D = b.node
			f._reveil(n.position)
			for k in 2:
				for i in 120:
					f._planer(b, 1.0 / 60.0, 3.0 + k * 4.0)
				for i in 3:
					cam.look_at_from_position(n.position + Vector3(8, -5.0 if k else 4.0, 7), n.position)
					main.world.update_view(cam)
					await get_tree().process_frame
				await _prend(vues, b.kind)
	var lignes := ceili(vues.size() / 5.0)
	var planche := Image.create(5 * 480, lignes * 300, false, Image.FORMAT_RGB8)
	for i in vues.size():
		planche.blit_rect(vues[i], Rect2i(0, 0, 480, 300), Vector2i(i % 5 * 480, i / 5 * 300))
	planche.save_png("%s/%s_planche.png" % [out, id])
	print(faits)


func _prend(vues: Array[Image], _nom: String) -> void:
	await RenderingServer.frame_post_draw
	var v := get_viewport().get_texture().get_image()
	v.convert(Image.FORMAT_RGB8)
	var l := int(v.get_height() * 1.6)
	v = v.get_region(Rect2i((v.get_width() - l) / 2, 0, l, v.get_height()))
	v.resize(480, 300, Image.INTERPOLATE_LANCZOS)
	vues.append(v)
