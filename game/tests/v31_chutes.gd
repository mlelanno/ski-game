extends "res://tests/shots.gd"
## Lot « chutes » de la version 3.1 : godot res://tests/v31_chutes.tscn -- <station> <dossier> teleski,archet,tires,choc,heurt,mur,poudre,remblai
## Chaque scène mesure ce qu'elle montre (OK / ÉCHEC) et range une planche d'images successives.

const DT := 1.0 / 60.0
const CASE := Vector2i(480, 360)
var _feuille: Image
var _k := 0


func dit(bon: bool, quoi: String) -> void:
	print("%s %s" % ["OK   " if bon else "ÉCHEC", quoi])


func _debut() -> void:
	_play()
	main.set_process(false)
	main.set_physics_process(false)
	main.hud.visible = false
	main._fade.visible = false
	main.cam.fov = 32
	_feuille = Image.create(CASE.x * 5, CASE.y * 4, false, Image.FORMAT_RGB8)
	_k = 0


func _vue(de: Vector3, vers: Vector3) -> void:
	main.cam.global_position = de
	main.cam.look_at(vers)
	main.world.update_view(main.cam)
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(CASE.y * img.get_width() / img.get_height(), CASE.y, Image.INTERPOLATE_LANCZOS)
	_feuille.blit_rect(img, Rect2i(Vector2i((img.get_width() - CASE.x) / 2, 0), CASE), Vector2i(_k % 5, _k / 5) * CASE)
	_k += 1


func _fin(nom: String) -> void:
	_feuille.save_png("%s/%s_%s_suite.png" % [out, id, nom])


func _pas() -> void:
	if main.riding:
		main._ride_step(DT)
	else:
		main._glide_step(DT)
	main.world.advance(DT, main.skier.pos, main.riding)


func _ligne(archet: bool) -> Lift:
	for l in main.world.lifts.lifts:
		if l.kind == "teleski" and l.length > 250.0 and l.info.get("osm", "") != "rope_tow" and (main.world.lifts._loops[l].nom == "perche_t") == archet:
			return l
	return null


func _v_teleski() -> void:
	await _monte(false, "teleski")


func _v_archet() -> void:
	await _monte(true, "archet")


func _monte(archet: bool, nom: String) -> void:
	var l := _ligne(archet)
	if l == null:
		print("pas de téléski de ce genre ici")
		return
	_debut()
	main.board_lift(l, 0)
	var pire := 0.0
	for i in 600:
		_pas()
		if i % 60 == 0:
			await get_tree().process_frame
		if i > 20:
			var m := main.model
			var corps: Vector3 = m.position + m._root.basis * (Vector3(0, 0, 0))
			var t: Array = main.world.lifts._tires[l][0]
			pire = maxf(pire, (t[0] as Vector3 - corps - m._root.basis * (main.world.lifts.PERCHES[main.world.lifts._loops[l].nom][3] as Vector3)).length())
		if (i >= 420 and i % 9 == 0) and _k < 20:
			var b := main.model._root.basis
			var o := main.model.position
			var angle: Vector3 = [Vector3(4.6, 1.5, 0.0), Vector3(3.2, 1.7, 3.4), Vector3(-3.4, 1.6, -3.0), Vector3(2.0, 1.2, 0.6)][_k / 5]
			await _vue(o + b * angle, o + Vector3(0, 1.0 if _k < 15 else 0.85, 0))
	dit(pire < 0.05, "%s : appui de la perche à %.1f cm au plus de sa place" % [nom, pire * 100.0])
	_fin(nom)
	main._leave_lift()


## Une ligne chargée, de part et d'autre d'un pylône : chaque skieur tiré a sa rondelle (ou son archet) contre lui.
func _v_ligne() -> void:
	var l := _ligne(false) if _ligne(false) else _ligne(true)
	_debut()
	var lifts := main.world.lifts
	var d: float = l.length * 0.4
	for k in l.pylons:
		if absf(l.dist[k] - l.length * 0.4) < absf(d - l.length * 0.4) or d == l.length * 0.4:
			d = l.dist[k]
	var xf := l.at(d)
	main.place(main.world.station.ground((xf * Vector3(9, 0, 0)).x, (xf * Vector3(9, 0, 0)).z), -xf.basis.z)
	var pire := 0.0
	var moins := 9.0
	for i in 5:
		_pas()
	var charges: Dictionary = main.world.foule.files._lignes[l].charges
	for v: int in charges:       # pleine : une personne à chaque perche
		if charges[v].is_empty():
			charges[v].append(main.world.foule.habitant(0.4))
	var cable := 0.0
	var nus := 0
	var plus := 0
	var tires := {}
	var trajet: Image = lifts._loops[l].pres.material_override.get_shader_parameter("trajet").get_image()
	var n: int = lifts._loops[l].nombre
	for i in 60 * 24:
		_pas()
		if i < 60:
			continue
		if i % 15 == 0:
			await get_tree().process_frame
			var hauts: PackedVector4Array = lifts._loops[l].pres.material_override.get_shader_parameter("hauts")
			var ensemble := 0
			for v: int in main.world.foule.files._lignes[l].charges:
				for p: Pnj in main.world.foule.files._lignes[l].charges[v]:
					if not p.assis:
						continue
					tires[p] = true
					ensemble += 1
					nus += int(hauts[v].w < 0.5)
					var u := fposmod(l.phase + float(v) / n, 1.0) * lifts.PAS
					var a := trajet.get_pixel(int(u), 0).lerp(trajet.get_pixel(int(u) + 1, 0), fposmod(u, 1.0))
					cable = maxf(cable, Vector3(a.r, a.g, a.b).distance_to(p.perche[1] + Vector3(0, 0.1, 0)))
					if p.model and p.fondu >= 1.0:
						var m := p.model
						var bassin: Vector3 = m._au_monde() * m._skeleton.transform * m._skeleton.get_bone_pose(m._bone.bassin[0]).origin
						var e := bassin.distance_to(lifts._tires[l][v][0])
						pire = maxf(pire, e)
						moins = minf(moins, e)
			plus = maxi(plus, ensemble)
		if i % 72 == 0 and _k < 20:
			var o := xf * Vector3(0, 0, 0)
			var sol := main.world.station.ground(o.x, o.z)
			match _k / 5:
				0:
					await _vue(sol + xf.basis * Vector3(9, 3.0, 9), sol + xf.basis * Vector3(0, 2.6, -2))
				1:
					await _vue(sol + xf.basis * Vector3(11, 2.2, 0), sol + xf.basis * Vector3(0, 2.6, 0))
				_:
					var pres: Pnj = null
					for p: Pnj in main.world.foule.files.gens:
						if p.tire and p.model and p.siege.origin.y > -1e6 and (pres == null or p.s.view_pos.distance_to(sol) < pres.s.view_pos.distance_to(sol)):
							pres = p
					if pres:
						var c := pres.siege.basis.orthonormalized()
						await _vue(pres.s.view_pos + c * (Vector3(3.6, 1.5, 0.2) if _k < 15 else Vector3(-2.4, 1.6, 3.0)), pres.s.view_pos + Vector3(0, 1.1, 0))
	print("%s, %s : %d perches, %d skieurs tirés suivis, %d à la fois" % [l.name, lifts._loops[l].nom, n, tires.size(), plus])
	dit(plus > 8 and nus == 0, "ligne chargée : %d skieur(s) sans perche" % nus)
	dit(cable < 0.10, "ligne chargée : tige à %.1f cm au plus de son attache" % (cable * 100.0))
	dit(pire < 0.35, "ligne chargée : appui à %.0f-%.0f cm du centre du bassin" % [moins * 100.0, pire * 100.0])
	_fin("ligne")
	# En pleine image : de près, puis à la distance d'un joueur qui passe à côté.
	var vu: Pnj = null
	for p: Pnj in main.world.foule.files.gens:
		if p.tire and p.model and (vu == null or p.s.view_pos.distance_to(main.skier.pos) < vu.s.view_pos.distance_to(main.skier.pos)):
			vu = p
	main.cam.fov = 60
	for k in 2:
		var c := vu.siege.basis.orthonormalized()
		main.cam.global_position = vu.s.view_pos + c * [Vector3(1.9, 1.5, 1.6), Vector3(7.0, 2.4, 11.0)][k]
		main.cam.look_at(vu.s.view_pos + c * [Vector3(0, 1.1, -0.3), Vector3(0, 2.6, 0)][k])
		main.world.update_view(main.cam)
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_perche_%s.png" % [out, id, ["pres", "loin"][k]])


## La prise au départ et le lâcher en haut : ni la perche ni le skieur ne sautent.
func _v_prise() -> void:
	var l := _ligne(false) if _ligne(false) else _ligne(true)
	_debut()
	var lifts := main.world.lifts
	var n: int = lifts._loops[l].nombre
	for bout in 2:
		var q0 := l.at(l.length * (0.06 if bout == 0 else 0.93))
		main.place(main.world.station.ground((q0 * Vector3(9, 0, 0)).x, (q0 * Vector3(9, 0, 0)).z), -q0.basis.z)
		for i in 5:
			_pas()
		var q: Variant = main.world.foule.files._lignes[l]
		var seuil: float = q.monte if bout == 0 else q.descend
		var v := 0
		for w in n:
			var tot: float = seuil - [9.0, 0.6][bout] / l.period - l.phase
			if fposmod(tot - float(w) / n, 1.0) < fposmod(tot - float(v) / n, 1.0):
				v = w
		var qui: Pnj = main.world.foule.habitant(0.4)
		q.charges[v] = [qui]
		var corps_de := func() -> Vector3:
			var m := qui.model
			return m._au_monde() * m._skeleton.transform * m._skeleton.get_bone_pose(m._bone.bassin[0]).origin if m else qui.s.view_pos
		var saut := 0.0
		var corps := 0.0
		var vu: SkierModel = null
		var avant := Vector3.INF
		var ici := Vector3.INF
		var depart := -1
		for i in 60 * 40:
			_pas()
			await get_tree().process_frame
			var u := fposmod(l.phase + float(v) / n - seuil, 1.0)
			var cable := l.boucle(l.phase + float(v) / n)
			var t: Variant = lifts._tires.get(l, {}).get(v)
			var bas: Vector3 = t[0] if t else cable.origin + cable.basis.orthonormalized() * (lifts.PERCHES[lifts._loops[l].nom][0] as Vector3)
			if depart < 0 and u < 0.5:
				depart = i
			if depart >= 0 or i > 20:
				if avant != Vector3.INF and vu == qui.model:
					saut = maxf(saut, bas.distance_to(avant))
					corps = maxf(corps, (corps_de.call() as Vector3).distance_to(ici))
			avant = bas
			ici = corps_de.call()
			vu = qui.model
			if depart >= 0 and (i - depart) % 8 == 0:
				var o := qui.s.view_pos if bout == 0 or i - depart < 24 else main.world.station.ground(bas.x, bas.z)
				await _vue(o + cable.basis.orthonormalized() * (Vector3(1.6, 1.8, -4.2) if bout == 0 else Vector3(4.6, 1.8, 0.6)), o + Vector3(0, 1.4, 0))
				if _k % 10 == 0:
					break
		dit(depart >= 0 and saut < 0.16 and corps < 0.16, "%s : la perche bouge de %.0f cm par image au plus, le skieur de %.0f cm" % [["prise", "lâcher"][bout], saut * 100.0, corps * 100.0])
	_fin("prise")


## Le joueur s'arrête près d'un skieur : son drapeau, son nom et son âge, puis plus rien quand il repart.
func _v_etiquette() -> void:
	_debut()
	_plat()
	var f := main.world.foule
	var p: Pnj = f.habitant(0.4)
	var o := main.skier.pos
	var b := Basis(Vector3.UP, main.skier.yaw)
	p.placer(main.world.station.ground((o + b * Vector3(1.5, 0, -3.5)).x, (o + b * Vector3(1.5, 0, -3.5)).z), Vector3(b.x))
	p.trace = f.ligne_de_pente(Vector2(o.x, o.z))
	f._pnjs.append(p)
	for i in 100:
		p.v = 0.0
		p.bloque = 0.0
		p.s.pos = main.world.station.ground((o + b * Vector3(1.5, 0, -3.5)).x, (o + b * Vector3(1.5, 0, -3.5)).z)
		p.s.view_pos = p.s.pos
		main.skier.vel = Vector3.ZERO
		main.skier.pos = o
		_pas()
		if i % 20 == 19:
			await _vue(o + b * Vector3(0, 2.6, 5.0), o + b * Vector3(0.6, 1.2, -3.0))
	var e := f.etiquette
	var i := p.identite()
	dit(e.visible and e.qui != null, "à l'arrêt : %s" % e._nom.text)
	dit(i == Identites.pnj(p.graine, str(main.world.station.id), str(main.world.station.doc.country)), "même personne : %s" % i.nom)
	for k in 60:
		e.suivre(DT, [p], o, 5.0, f._vue)
	dit(not e.visible, "en route : pas d'étiquette")
	_fin("etiquette")


## Les autres skieurs tirés, vus de côté.
func _v_tires() -> void:
	var l := _ligne(true) if _ligne(true) else _ligne(false)
	_debut()
	var q := l.at(l.length * 0.4).origin
	main.place(main.world.station.ground(q.x, q.z) + l.at(l.length * 0.4).basis.x * 9.0, -l.at(l.length * 0.4).basis.z)
	var f := main.world.foule
	for i in 5:
		_pas()
	var ligne = f.files._lignes.get(l)
	for v: int in ligne.charges.keys():
		f.files.perdre((ligne.charges[v] as Array)[0]) if not (ligne.charges[v] as Array).is_empty() else null
	var nombre: int = main.world.lifts._loops[l].nombre
	var v0 := posmod(roundi((l.phase_of(l.length * 0.36, 1.0) - l.phase) * nombre), nombre)
	ligne.charges[v0] = [f.habitant(0.4)]
	var p: Pnj = ligne.charges[v0][0]
	for i in 120:
		_pas()
		if i % 6 == 0:
			var o := p.s.view_pos
			var b := p.siege.basis.orthonormalized()
			await _vue(o + b * (Vector3(4.6, 1.5, 0.0) if _k < 10 else Vector3(3.0, 1.7, 3.2)), o + Vector3(0, 1.0, 0))
	dit(p.assis and p.tire and p.model != null, "skieur tiré : modèle et perche")
	# On le renverse sur sa perche.
	dit(p.renverser(Vector3(4, 0, 1), 0.6, 0.06) and not p.assis, "renversé, il lâche la perche")
	for i in 60 * 6:
		_pas()
	dit(p.s.fall_timer <= 0.0 and p in f._pnjs, "il s'est relevé et repart")
	_fin("tires")


func _plat() -> void:
	main.place(main.world.spawn(), main.world.spawn_heading())
	for i in 30:
		_pas()


func _en_moto(vite: float) -> Skier:
	var s := main.skier
	main.engins._garer(s.pos, s.yaw)
	main.engins._monter()
	var f := s.forward()
	s.vel = (f - s.normal * f.dot(s.normal)).normalized() * vite
	main.engins.moto.bande = vite
	return s


func _devant(s: Skier, loin: float) -> Pnj:
	var f := main.world.foule
	var o := s.pos + s.forward() * loin
	var p := f.habitant(0.4)
	p.poser(f.ligne_de_pente(Vector2(o.x, o.z)), 0)
	p.arret = Pnj.Arret.POSE
	p.attente = 3.0
	p.v = 0.0
	f._pnjs.append(p)
	return p


func _v_choc() -> void:
	await _heurter(true, 13.0, "choc")


func _v_heurt() -> void:
	await _heurter(false, 9.0, "heurt")


func _heurter(moto: bool, vite: float, nom: String) -> void:
	_debut()
	_plat()
	var s := main.skier
	if moto:
		_en_moto(vite)
	else:
		s.vel = s.forward() * vite
	var p := _devant(s, vite * 0.45)
	var avant := vite
	var apres := -1.0
	var tombe := -1
	var fin := -1
	var o := p.s.pos
	for i in 60 * 7:
		avant = s.speed() if tombe < 0 else avant
		main.controls.tuck = 1.0 if moto and tombe < 0 else 0.0
		_pas()
		if tombe < 0 and p.s.fall_timer > 0.0:
			tombe = i
			apres = s.speed()
		if tombe >= 0 and fin < 0 and p.s.fall_timer <= 0.0:
			fin = i
			dit(true, "%s : à terre %.1f s, projeté de %.1f m" % [nom, (fin - tombe) * DT, o.distance_to(p.s.pos)])
		if tombe >= 0 and _k < 20 and (i - tombe) % (9 if i - tombe < 90 else 20) == 0:
			var c := p.s.view_pos
			var b := Basis(Vector3.UP, s.view_yaw if _k == 0 else main.cam.get_meta("cap", 0.0))
			main.cam.set_meta("cap", b.get_euler().y)
			await _vue(c + b * Vector3(6.2, 2.2, -1.0), c + Vector3(0, 0.6, 0))
	dit(tombe >= 0, "%s : la personne tombe" % nom)
	dit(apres > avant * (0.7 if moto else 0.3) and (not moto or s.engin != null), "%s : %.1f puis %.1f m/s, sans être arrêté" % [nom, avant, apres])
	dit(fin >= 0, "%s : elle se relève" % nom)
	main.controls.tuck = 0.0
	_fin(nom)
	main.engins.quitter()


## Pleine vitesse dans un mur : la machine s'arrête, sans repartir en arrière.
func _v_mur() -> void:
	_debut()
	for vite: float in [6.0, 12.0]:
		_plat()
		var s := _en_moto(vite)
		var o := s.pos + s.forward() * 6.0
		var mur := main.world.solids.add_box(o.x, o.z, 8.0, 1.0, -s.yaw, o.y - 3.0, o.y + 3.0, "Un mur")
		var f := s.forward()
		var recul := 0.0
		var ejecte := false
		for i in 90:
			_pas()
			ejecte = ejecte or s.engin == null
			recul = maxf(recul, -s.vel.dot(f))
			if i % 9 == 0 and _k < 20:
				await _vue(s.pos.lerp(o, 0.5) + Basis(Vector3.UP, atan2(-f.x, -f.z)) * Vector3(9, 3.0, 2.0), s.pos.lerp(o, 0.5) + Vector3(0, 0.6, 0))
		dit(recul < 1.0, "mur à %.0f m/s : recul %.2f m/s au plus" % [vite, recul])
		dit(ejecte == (vite > 9.0), "mur à %.0f m/s : pilote %s" % [vite, "éjecté" if ejecte else "en selle"])
		main.world.solids.retire(mur)
		main.engins.quitter()
	_fin("mur")


func _v_poudre() -> void:
	_debut()
	_off_piste()
	main.set_process(false)
	for i in 20:
		_pas()
	var s := _en_moto(4.0)
	var fond := 0.0
	for i in 60 * 6:
		main.controls.tuck = 0.8 if i < 240 else 0.0
		main.controls.steer = 0.5 * sin(i * 0.02)
		_pas()
		fond = maxf(fond, s.sink)
		if i % 18 == 0 and _k < 20:
			var b := Basis(Vector3.UP, s.view_yaw)
			await _vue(s.view_pos + b * (Vector3(4.6, 1.6, 1.6) if _k < 10 else Vector3(-3.6, 1.5, -4.2)), s.view_pos + Vector3(0, 0.5, 0))
	dit(fond < 0.34, "poudreuse : enfoncement %.2f m au plus, trou %.2f" % [fond, main.engins.moto.trou])
	_fin("poudre")
	main.engins.quitter()


## Le remblai et le tablier d'une voie bloquent de côté et portent par-dessus.
func _v_remblai() -> void:
	_debut()
	var sol := main.world.solids
	var vus := {}
	for l in main.world.lifts.lifts:
		if (l.kind != "funiculaire" and l.kind != "tapis") or l.info.get("osm", "") == "rope_tow":
			continue
		var pas := l.length / maxi(1, int(l.length / 5.0))
		for k in int(l.length / 5.0):
			var a := main.world.lifts._sur_rail(l, (k + 0.5) * pas)
			var h := a.y - main.world.station.height_at(a.x, a.z)
			if h < 0.6 or main.world.lifts._deja_pose(l, a) or range(3).any(func(j: int) -> bool: return main.world.lifts._sous_terre(l, (k + j * 0.5) * pas)):
				continue
			var dur := sol.near(a.x, a.z, 0.3).any(func(x: Solids.Solid) -> bool: return x.label in ["Un remblai", "Un viaduc"] and Solids._overlap(x, Vector2(a.x, a.z), 0.1) != null and absf(x.top - a.y) < 0.8)
			vus[dur] = vus.get(dur, 0) + 1
			if not dur and vus[dur] < 8:
				print("  sans appui : %s à %d m sur %d, %.1f m de vide, double %s, %s" % [l.name, k * 5, l.length, h, main.world.lifts._deja_pose(l, a), sol.near(a.x, a.z, 0.3).map(func(x: Solids.Solid) -> String: return "%s %.1f" % [x.label, x.top - a.y])])
	dit(not vus.has(false) and vus.has(true), "voies au-dessus du sol : %s" % [vus])


## Chute dans une paroi : le corps glisse le long du rocher, sans virer au blanc.
func _v_falaise() -> void:
	_debut()
	var d := main.world.station
	var o := main.world.spawn()
	var s := main.skier
	for r in range(100, 4000, 25):
		for i in 24:
			var q := Vector2(o.x, o.z) + Vector2.from_angle(TAU * i / 24.0) * r
			if not d.inside(q.x, q.y, 300.0) or not d.trees_near(q.x, q.y).is_empty():
				continue
			var n := d.normal_at(q.x, q.y, 6.0)
			var bas := q + Vector2(n.x, n.z).normalized() * 25.0
			if n.y > 0.45 and n.y < 0.62 and d.normal_at(bas.x, bas.y, 6.0).y < 0.75:
				main.place(Vector3(q.x, 0, q.y), Vector3(n.x, 0, n.z))
				s.place(q.x, q.y, Vector3(n.x, 0, n.z))
				for k in 4:
					_pas()
					main.model.position = s.view_pos
				if s._rock_here() > 0.7:
					s._crash("La roche nue")
					var parcours := 0.0
					var loin := 0.0
					var dessous := 0.0
					var blanc := 0.0
					for k in 60 * 3:
						var ici := s.pos
						_pas()
						parcours += ici.distance_to(s.pos)
						blanc = maxf(blanc, main.model._powder)
						if main.model._doll:
							for g: Vector3 in main.model._doll.points.values():
								dessous = maxf(dessous, d.height_at(g.x, g.z) - g.y)
						if main.model._doll:
							loin = maxf(loin, (main.model._doll.points.bassin as Vector3).distance_to(s.view_pos))
						if k % 9 == 0 and _k < 20:
							var h := Vector3(n.x, 0, n.z).normalized()
							await _vue(s.view_pos + h * 6.0 + Vector3(h.z, 0, -h.x) * 4.0 + Vector3(0, 1.0, 0), s.view_pos + Vector3(0, 0.3, 0))
					print("falaise à %s, pente %.0f°, %s" % [q, rad_to_deg(acos(n.y)), "mort" if s.death_time >= 0.0 else "vivant"])
					dit(parcours > 5.0 and dessous < 0.30 and loin < 1.8, "falaise : glisse de %.0f m, corps à %.1f m au plus de sa place, %.2f m au plus sous la roche, neige collée %.2f" % [parcours, loin, dessous, blanc])
					_fin("falaise")
					return
	print("pas de paroi rocheuse ici")
