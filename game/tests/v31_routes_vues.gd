extends "res://tests/v3_vie_images.gd"
## Images des routes : -- <station> <dossier> <vue,…>. Avec --avant=<ancien trafic.gd>, chaque endroit est repris avec l'ancien ruban.

var _vieux: Node3D


func _garde(nom: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, nom])


func _ancien() -> Node3D:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--avant=") and _vieux == null:
			var g := GDScript.new()
			g.source_code = FileAccess.get_file_as_string(a.trim_prefix("--avant=")).replace("class_name Trafic", "")
			if g.reload() == OK:
				_vieux = g.new()
				_vieux.monde = main.world
				_vieux.solids = Solids.new()
				_vieux.setup(main.world.station)
				add_child(_vieux)
	return _vieux


## Le même endroit avec l'ancien ruban, puis le nouveau.
func _deux(nom: String, oeil: Vector3, vers: Vector3, champ := 55.0) -> void:
	var w := main.world
	main.skier.pos = vers
	main.model.visible = false
	w.trafic.advance(0.03, vers)
	w.trafic.preparer(vers)
	var v := _ancien()
	if v:
		v.advance(0.03, vers)
		w.trafic.visible = false
		v.visible = true
		_regarder(oeil, vers, champ)
		w.update_view(main.cam)
		await _garde(nom + "_avant")
		v.visible = false
		w.trafic.visible = true
	_regarder(oeil, vers, champ)
	w.update_view(main.cam)
	await _garde(nom + "_apres")


## Bouts de route, carrefours, virages serrés à bourrelets, forêt.
func _v_ruban() -> void:
	_gens(11.0)
	var t := main.world.trafic
	var lieux := []
	var seaux := {"bout": [], "carrefour": [], "virage": [], "foret": []}
	for x: Dictionary in t._troncons:
		var n: int = x.pts.size()
		if x.long < 25.0:
			continue
		for e in 2:
			var l: int = t._bouts[x.b if e else x.a].size()
			var o: Vector2 = x.pts[-1 if e else 0]
			var d: Vector2 = Trafic._sortant(x, e)
			if l == 1:
				seaux.bout.append([o, -d, 1.0])
			elif l > 2:
				seaux.carrefour.append([o, -d, float(l)])
		for i in range(2, n - 2):
			var c := absf((x.pts[i] - x.pts[i - 1]).angle_to(x.pts[i + 1] - x.pts[i]))
			if x.m.length() > i and int(x.m[i]) > 0:
				seaux.virage.append([x.pts[i], (x.pts[i - 2] - x.pts[i]).normalized() * -1.0, c])
				seaux.foret.append([x.pts[i], (x.pts[i - 2] - x.pts[i]).normalized() * -1.0, main.world.station.forest_at(x.pts[i].x, x.pts[i].y) + c * 0.3])
	for s: String in seaux:
		seaux[s].sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
		for k in 2:
			if k * 7 < seaux[s].size():
				lieux.append([s + str(k), seaux[s][k * 7]])
	for l: Array in lieux:
		var q: Vector2 = l[1][0]
		var d: Vector2 = l[1][1]
		var g := main.world.station.ground(q.x, q.y)
		var c := q - d * 9.0 + Vector2(-d.y, d.x) * 3.0
		await _deux(l[0], main.world.station.ground(c.x, c.y) + Vector3(0, 2.4, 0), g + Vector3(0, 0.3, 0))


## Le skieur glisse sur une route : skis visibles, traces dessus.
func _v_glisse_route() -> void:
	_gens(11.0)
	var w := main.world
	var mieux: Array = []
	var pente := 0.0
	for x: Dictionary in w.trafic._troncons:
		for i in range(0, x.pts.size() - 6, 3):
			var a := w.station.ground(x.pts[i].x, x.pts[i].y)
			var b := w.station.ground(x.pts[i + 5].x, x.pts[i + 5].y)
			var p := (a.y - b.y) / maxf(a.distance_to(b), 1.0)
			if absf(p) > pente and absf(p) < 0.09 and a.distance_to(b) > 26.0:
				pente = absf(p)
				mieux = [a, b] if p > 0.0 else [b, a]
	var cap: Vector3 = mieux[1] - mieux[0]
	main.place(mieux[0], cap.normalized())
	main._fade.visible = false
	main.model.visible = true
	w.trafic.advance(0.03, mieux[0])
	w.trafic.preparer(mieux[0])
	for i in 200:
		main.controls.steer = clampf(wrapf(main.skier.yaw - atan2(-cap.x, -cap.z), -PI, PI), -1.0, 1.0)
		main.controls.tuck = 0.3
		main._glide_step(1.0 / 60.0)
		w.snow.advance(1.0 / 60.0, main.skier.pos)
		w.trafic.advance(1.0 / 60.0, main.skier.pos)
		if i % 4 == 0:
			await get_tree().process_frame
	var p := main.skier.pos
	print("skieur à %.3f m du sol nu, route %.3f, descente du modèle %.3f, en l'air %s, modèle %.3f, trace profonde de %.3f" % [p.y - w.station.height_at(p.x, p.z), w.trafic.relief(p.x, p.z), main.skier.dip(), main.skier.airborne, main.model.global_position.y - w.station.height_at(p.x, p.z), w.snow.sample(p.x, p.z).depth])
	cap = cap.normalized()
	_regarder(p - cap * 2.6 + Vector3(-cap.z, 0, cap.x) * 1.8 + Vector3(0, 1.7, 0), p + Vector3(0, 0.3, 0), 50.0)
	main.model.visible = true
	w.update_view(main.cam)
	await _garde("skis")
	_regarder(p + cap * 3.0 + Vector3(0, 2.6, 0), p - cap * 7.0, 60.0)
	await _garde("traces")


## Une voiture qui roule, quatre images de suite, puis une qui braque.
func _v_roues() -> void:
	_gens(11.0)
	var w := main.world
	main.model.visible = false
	var t := w.trafic
	for nom: String in ["roule", "braque"]:
		var a: Trafic.Voiture = null
		for essai in 60 * 30:
			t.advance(1.0 / 30.0, main.skier.pos)
			for v in t.voitures:
				if v.v > 3.0 if nom == "roule" else absf(v.braque) > 0.22:
					a = v
			if a:
				break
			if essai % 300 == 299:                     # rien ici : ailleurs
				var x: Dictionary = t._troncons.filter(func(y: Dictionary) -> bool: return y.auto and y.long > 60.0 and y.pts.size() > 5)[-1 - essai / 300]
				main.skier.pos = w.station.ground(x.pts[3].x, x.pts[3].y)
		if a == null:
			print("aucune voiture : ", nom)
			continue
		for k in 4:
			var d := Vector3(a.cap.x, 0, a.cap.y)
			var g := Vector3(d.z, 0, -d.x)
			_regarder(a.xf.origin + g * 4.2 + d * (0.6 if nom == "roule" else 3.4) + Vector3(0, 1.0, 0), a.xf.origin + Vector3(0, 0.5, 0), 55.0)
			w.update_view(main.cam)
			await _garde("%s%d" % [nom, k])
			print("%s %d : %s, %.1f m/s, roues %.2f rad, braquage %.2f" % [nom, k, a.nom, a.v, a.tourne, a.braque])
			t.advance(1.0 / 60.0, main.skier.pos)


## Pied des bâtiments : la caméra avance de 1 cm par image, on cherche ce qui saute d'une image à l'autre.
## Quand un point saute au moins trois fois sur cinq, les pièces sont masquées tour à tour pour trouver la coupable.
func _v_clignote() -> void:
	_gens(11.0)
	var w := main.world
	main.model.visible = false
	w.trafic.visible = false
	w.foule.visible = false
	Engine.time_scale = 0.0
	var liste: Array = w.station.doc.buildings.filter(func(b: Array) -> bool: return b[2] > 8.0 and Vector2(b[0], b[1]).length() < 4000.0)
	var r := RandomNumberGenerator.new()
	r.seed = 4
	var total := 0
	for recul: float in [7.0, 9.0, 30.0, 90.0, 220.0]:
		for essai in 6:
			var b: Array = liste[r.randi() % liste.size()]
			var o := w.station.ground(b[0], b[1])
			var oeil := Vector3.INF
			for k in 16:
				var c := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0)) * (recul + maxf(b[2], b[3]) * 0.5)
				var e := w.station.ground(o.x + c.x, o.z + c.z) + Vector3(0, 1.8 + recul * 0.04, 0)
				var libre := w.station.forest_at(e.x, e.z) < 0.2
				for s in range(1, 9):
					libre = libre and not w.village.blocks(e.lerp(o + Vector3(0, 1, 0), s / 9.0 * (recul / (recul + maxf(b[2], b[3]) * 0.6))), 0.6)
				if libre:
					oeil = e
					break
			if oeil == Vector3.INF:
				continue
			main.skier.pos = oeil
			_regarder(oeil, o + Vector3(0, 0.8, 0), 40.0)
			w.update_view(main.cam)
			for i in 45:
				await get_tree().process_frame
			var cap := (o - oeil).normalized()
			var carte := await _saute(cap, PackedInt32Array())
			total += carte.size()
			var nom := "cligne%03d_%d" % [int(recul), essai]
			await _garde(nom)
			var im := get_viewport().get_texture().get_image()
			for k in carte:
				im.set_pixel(k % im.get_width(), k / im.get_width(), Color.RED)
			im.save_png("%s/%s_%s_carte.png" % [out, id, nom])
			print("%s : %d points qui sautent" % [nom, carte.size()])
			if carte.size() < 600 or not OS.get_cmdline_user_args().has("--cherche"):
				continue
			var groupes := {}
			for n: MultiMeshInstance3D in w.village.find_children("*", "MultiMeshInstance3D", true, false):
				for q: StringName in Modeles.noms():
					if n.visible and Modeles.mesh(q) == n.multimesh.mesh:
						groupes.get_or_add(q, []).append(n)
			for q: StringName in groupes:
				for n: Node3D in groupes[q]:
					n.visible = false
				var reste := (await _saute(cap, carte)).size()
				for n: Node3D in groupes[q]:
					n.visible = true
				if reste < carte.size() * 0.75:
					print("    sans %s : %d" % [q, reste])
	print("CLIGNOTEMENT %s : %d" % [id, total])
	Engine.time_scale = 1.0


## Points (parmi `ou`, ou partout) dont la clarté fait l'aller-retour au moins trois fois en sept images.
func _saute(cap: Vector3, ou: PackedInt32Array) -> PackedInt32Array:
	var vues: Array[PackedByteArray] = []
	var depart := main.cam.global_position
	for i in 7:
		main.cam.global_position = depart + cap * 0.01 * i
		main.world.update_view(main.cam)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im.convert(Image.FORMAT_L8)
		vues.append(im.get_data())
	main.cam.global_position = depart
	var r := PackedInt32Array()
	for j in (vues[0].size() if ou.is_empty() else ou.size()):
		var k := j if ou.is_empty() else ou[j]
		var n := 0
		for i in range(1, 6):
			n += int(absi(2 * vues[i][k] - vues[i - 1][k] - vues[i + 1][k]) > 24)
		if n >= 3:
			r.append(k)
	return r
