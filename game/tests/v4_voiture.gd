extends "res://tests/v3_glisse_vues.gd"
## La voiture de l'auberge : essais chiffrés et vues.
## godot res://tests/v4_voiture.tscn -- la_bresse <dossier> mesures   (sans écran possible)
## Vues : parking, avant, profil, arriere, ombre, habitacle, conduite, glissade, nuit, nuit_feux,
##   gens (skieurs heurtés), tenues, decor (avec et sans la voiture), cadence (images par seconde)

const DT := 1.0 / 60.0
var _rate := 0


func _logan() -> Logan:
	return main.engins.logan


func _au_volant(p: Vector3, cap: Vector3, kmh: float) -> void:
	_play()
	main._fade.visible = false
	main.skier.fall_timer = 0.0
	main.skier.death_time = -1.0
	main.engins.quitter()
	main.skier.vel = Vector3.ZERO
	main.skier.airborne = false
	main.skier.rescue = 0.0
	main.skier.water_kind = Skier.Wet.NONE
	main.engins._garer_logan(main.world.station.ground(p.x, p.z), atan2(-cap.x, -cap.z))
	main.engins._prendre_logan()
	var s := main.skier
	s.vel = s.forward() * kmh / 3.6
	var v := _logan()
	v.rapport = clampi(int(kmh / 27.0) + 1, 1, 5)
	v._route_t = 0
	main.cam.snap(s.pos, s.yaw)


func _pas(avance: float, frein: float, cote: float, saut := false) -> void:
	main.controls.tuck = avance
	main.controls.brake = frein
	main.controls.steer = cote
	main.controls.jump_held = saut
	main._glide_step(DT)
	main.cam.follow(main.skier.view_pos, main.skier.view_yaw, main.skier.speed(), DT)


func _joue(secondes: float, avance: float, frein: float, cote: float) -> void:
	for i in int(secondes * 60.0):
		_pas(avance, frein, cote)


func _voit(nom: String, juste: bool, detail: String) -> void:
	print("  %s %s : %s" % ["ok  " if juste else "RATÉ", nom, detail])
	if not juste:
		_rate += 1


func _v_mesures() -> void:
	_play()
	main.set_process(false)
	main.set_physics_process(false)
	var s := main.skier
	var v := _logan()
	_voit("voiture au parking", v != null and v.visible, str(v.position) if v else "absente")
	var depart := v.position
	var cap0 := v.rotation.y
	var flanc := v.position - v.basis.x * 1.7
	s.place(flanc.x, flanc.z, -v.basis.z)
	_voit("invite à la portière", main.engins.invite() == ["machine", "Prendre le volant"], str(main.engins.invite()))
	s.mode = Skier.Mode.MARCHE
	main.engins.motoneige()
	_voit("au volant", s.engin == v, "engin %s" % s.engin)
	_joue(0.5, 0, 0, 0)
	main.engins.motoneige()
	_voit("descendu à pied à côté", s.engin == null and s.mode == Skier.Mode.MARCHE and s.pos.distance_to(v.position) < 2.4, "%.2f m" % s.pos.distance_to(v.position))

	# --- sur sol plat : l'état est posé à la main, sans la station
	for sol: String in ["route", "neige damée", "poudreuse", "glace"]:
		_banc(sol, 0.0)
		var t := 0.0
		var t50 := 0.0
		var t100 := 0.0
		while t < 45.0:
			_banc_pas(sol, 1, 0, 0)
			t += DT
			if t50 == 0.0 and s.speed() > 50.0 / 3.6: t50 = t
			if t100 == 0.0 and s.speed() > 100.0 / 3.6: t100 = t
		var pointe := s.speed() * 3.6
		print("  %s : 0-50 %.1f s, 0-100 %.1f s, à 45 s %.0f km/h, rapport %d, %.0f tr/min" % [sol, t50, t100, pointe, v.rapport, v.regime])
		if sol == "route":
			_voit("0-100 comme la vraie (14,3 s)", absf(t100 - 14.3) < 1.5, "%.1f s" % t100)
		for kmh: float in [50.0, 100.0]:
			_banc(sol, kmh)
			var x := s.pos
			t = 0.0
			while s.speed() > 0.3 and t < 30.0:
				_banc_pas(sol, 0, 1, 0)
				t += DT
				if v.recule: break
			print("  %s : freinage %d km/h en %.1f m, %.1f s" % [sol, kmh, s.pos.distance_to(x), t])
		for kmh: float in [10.0, 30.0, 60.0, 90.0]:
			_banc(sol, kmh)
			var tourne := 0.0
			var glisse := 0.0
			var y := s.yaw
			for i in 180:
				_banc_pas(sol, 0.35 if s.speed() < kmh / 3.6 else 0.0, 0, 1)
				tourne = maxf(tourne, absf(s.turn))
				glisse = maxf(glisse, absf(rad_to_deg(s.vel.signed_angle_to(s.forward(), Vector3.UP))) if s.speed() > 1.0 else 0.0)
			var rayon := s.speed() / maxf(absf(s.turn), 0.001)
			var angle := rad_to_deg(absf(s.yaw - y))
			var k := 0
			while k < 120 and (absf(s.turn) > 0.04 or absf(s.vel.dot(s.forward().cross(Vector3.UP))) > 0.3):
				_banc_pas(sol, 0.2, 0, 0)
				k += 1
			print("  %s : virage à %d km/h, rayon %.1f m, %.0f° en 3 s, dérive max %.0f°, redressée en %.2f s, sortie %.0f km/h" % [sol, kmh, rayon, angle, glisse, k * DT, s.speed() * 3.6])
			_voit("  se redresse seule", k < 110, "%.2f s" % (k * DT))
		_banc(sol, 45.0)
		var ang := 0.0
		for i in 90:
			_banc_pas(sol, 0, 0, 1, true)
			ang = maxf(ang, absf(rad_to_deg(s.vel.signed_angle_to(s.forward(), Vector3.UP))))
		var k2 := 0
		while k2 < 240 and absf(s.vel.dot(s.forward().cross(Vector3.UP))) > 0.4:
			_banc_pas(sol, 0.5, 0, 0)
			k2 += 1
		print("  %s : frein à main à 45 km/h, dérive %.0f°, rattrapée en %.1f s" % [sol, ang, k2 * DT])
	# --- montée
	for sol: String in ["route", "neige damée", "poudreuse"]:
		var dernier := 0
		for pc: int in [5, 10, 15, 20, 25, 30, 35, 40, 50]:
			_banc(sol, 0.0, pc / 100.0)
			for i in 480:
				_banc_pas(sol, 1, 0, 0)
			if s.vel.dot(s.forward()) > 0.8:
				dernier = pc
		print("  %s : démarre en montée jusqu'à %d %%" % [sol, dernier])
	_banc("neige damée", 0.0, 0.10)
	var x0 := s.pos
	for i in 240:
		_banc_pas("neige damée", 0, 0, 0)
	_voit("tient à l'arrêt dans 10 %", s.pos.distance_to(x0) < 0.1, "%.2f m" % s.pos.distance_to(x0))
	_banc("route", 0.0)
	for i in 180:
		_banc_pas("route", 0, 1, 0)
	_voit("marche arrière", s.vel.dot(s.forward()) < -3.0, "%.1f km/h" % (s.vel.dot(s.forward()) * 3.6))
	_banc_fin()

	# --- dans la vraie station
	_terrain()
	main.engins.quitter()
	main.engins._logan_au_parking()
	_voit("revient au parking", v.position.distance_to(depart) < 0.1 and absf(wrapf(v.rotation.y - cap0, -PI, PI)) < 0.1, str(v.position))
	# --- une épreuve lancée au volant fait descendre, et la portière ne répond plus
	main.engins._prendre_logan()
	for e: Dictionary in main.courses.liste():
		if e.genre != "motoneige":
			main.courses.lancer(e)
			break
	var hors: bool = s.engin != v
	s.engin = null
	s.pos = v.to_global(Vector3(-1.7, 0, 0))
	s.vel = Vector3.ZERO
	s.airborne = false
	_voit("interdite en épreuve", hors and main.courses.phase != Courses.Phase.LIBRE and not main.engins._logan_pres(), "descendu %s, phase %d" % [hors, main.courses.phase])
	main.courses.arreter()
	_voit("de nouveau permise après", main.engins._logan_pres(), "")
	_objectifs(v)
	print("  %d essai(s) raté(s)" % _rate)
	if DisplayServer.get_name() == "headless":      # pas d'image à enregistrer ensuite
		get_tree().quit()


## Saut, piste, enchaînement et slalom : à ski seulement. Bonshommes et lieux : toujours. Motoneige et parapente gardent
## leur propre objectif. La progression est remise comme avant.
func _objectifs(v: Logan) -> void:
	var s := main.skier
	var a := main.world.activities
	var id: String = a.station.id
	var garde := Save.progress.duplicate(true)
	var run: Dictionary = a.runs[0]
	var porte: Array = a.station.doc.slaloms[0].start if not (a.station.doc.slaloms as Array).is_empty() else []
	var lieu: Dictionary = a.station.doc.poi[0]
	var voile := Parapente.new()
	var bonhomme := Node3D.new()             # la station peut ne pas en avoir
	main.add_child(bonhomme)
	a.props.snowmen.append(bonhomme)
	for cas: Array in [["voiture", v, 0], ["motoneige", main.engins.moto, 0], ["parapente", voile, 0], ["à pied", null, Skier.Mode.MARCHE], ["à ski", null, 0]]:
		Save.progress = garde.duplicate(true)
		for lot: String in ["records", "compteurs", "bonshommes", "lieux"]:
			Save.items(id, lot).clear()
		s.engin = cas[1]
		s.mode = cas[2]
		s.fall_timer = 0.0
		s.airborne = false
		run.seen.clear()
		a.slalom = -1
		a._last_slalom_exit = INF
		s.landed.emit(0.0, 1.5, 0.0)
		for q: Vector2 in run.points:
			_passe(a, q.x, q.y)
		bonhomme.position = a.station.ground(run.points[0].x + 40.0, run.points[0].y)
		_passe(a, bonhomme.position.x, bonhomme.position.z)
		var trouves := Save.items(id, "bonshommes").size()
		_passe(a, lieu.x, lieu.z)
		s.airborne = cas[1] == voile
		_passe(a, float(lieu.x) + 8.0, lieu.z)
		s.airborne = false
		a._last_slalom_exit = -10.0
		if porte:
			s.vel = Vector3.FORWARD * 5.0
			_passe(a, porte[0], porte[1])
		var part := a.slalom >= 0
		a.slalom = 0 if porte else -1
		if porte:
			a.slalom_gate = 0
			_passe(a, porte[0], porte[1])
		var reste := a.slalom >= 0
		var n := Save.items(id, "compteurs")
		var saut := float(Save.items(id, "records").get("saut", 0.0))
		var ski: bool = cas[0] == "à ski"
		var juste: bool = (saut > 0.0) == ski and (run.seen.size() == run.points.size() if ski else run.seen.is_empty()) \
				and (float(n.get("enchaine", 0.0)) > 0.0) == ski and part == (ski and not porte.is_empty()) and reste == part
		juste = juste and (float(n.get("moto", 0.0)) > 0.0) == (cas[0] == "motoneige") and (float(n.get("vol", 0.0)) > 0.0) == (cas[0] == "parapente")
		juste = juste and trouves > 0 and a.count("lieux") > 0
		_voit("objectifs, %s" % cas[0], juste, "saut %.1f, piste %d/%d, slalom part %s, continue %s, bonshommes %d, lieux %d, %s" % [saut, run.seen.size(), run.points.size(), part, reste, trouves, a.count("lieux"), n])
	# Voile froissée en plein vol, après 30 s en l'air : on retombe debout, le vol ne devient pas un saut.
	Save.items(id, "records").clear()
	var ancienne := main.engins.voile
	main.engins.voile = voile
	var d: Array = _piste()
	s.place(d[0].x, d[0].z, d[1])
	s.mode = Skier.Mode.GLISSE
	s.fall_timer = 0.0
	s.engin = voile
	s.pos.y += 1.5
	s.vel = d[1] * 6.0
	s.airborne = true
	s.air_time = 30.0
	voile.gonfle = 0.0
	var poses: Array[float] = []
	var note := func(_i: float, air: float, _t: float) -> void: poses.append(air)
	s.landed.connect(note)
	main.engins.chute()
	var replie: bool = s.engin == null and s.airborne
	for i in 300:
		_pas(0, 0, 0)
		if not s.airborne:
			break
	s.landed.disconnect(note)
	var garde_saut := float(Save.items(id, "records").get("saut", 0.0))
	_voit("voile repliée en l'air", replie and poses.size() == 1 and poses[0] < 3.0 and garde_saut < 3.0, "repliée %s, réceptions %s, chute %.1f, saut noté %.1f" % [replie, poses, s.fall_timer, garde_saut])
	main.engins.voile = ancienne
	voile.free()
	a.props.snowmen.erase(bonhomme)
	bonhomme.queue_free()
	s.engin = null
	a.slalom = -1
	run.seen.clear()
	Save.progress = garde


func _passe(a: Activities, x: float, z: float) -> void:
	main.skier.pos = a.station.ground(x, z)
	a._tick = 0.0
	a.update(DT, main.skier, false)


var _vraie: StationData
var _solides: Solids
var _sol_x := {"route": [0.0, 0.8, 0.0], "neige damée": [0.05, 0.5, 0.0], "poudreuse": [0.45, 0.08, 0.0], "glace": [0.02, 1.0, 0.0]}


class Rampe extends StationData:
	var pente := 0.0
	func height_at(_x: float, z: float) -> float:
		return -z * pente


func _banc(sol: String, kmh: float, pente := 0.0) -> void:
	var s := main.skier
	var v := _logan()
	if _vraie == null:
		_vraie = s.station
		_solides = s.solids
	var r := Rampe.new()
	r.pente = pente
	s.station = r
	s.solids = null
	s._trees = []
	s.water_kind = Skier.Wet.NONE
	s._deck = -INF
	s.airborne = false
	s.pos = Vector3.ZERO
	s.yaw = 0.0
	s.turn = 0.0
	s.vel = Vector3.ZERO
	s.engin = v
	v.position = Vector3.ZERO
	v.basis = Basis()
	v.prendre(s)
	v.parking = Vector3(INF, 0, INF)
	s.vel = Vector3(0, 0, -kmh / 3.6)
	v.rapport = clampi(int(kmh / 27.0) + 1, 1, 5)
	v.adherence = Logan.ROUTE if sol == "route" else Tuning.by_hardness(Logan.NEIGE, _sol_x[sol][1])


func _banc_pas(sol: String, avance: float, frein: float, cote: float, saut := false) -> void:
	var s := main.skier
	var v := _logan()
	var c := main.controls
	c.tuck = avance
	c.brake = frein
	c.steer = cote
	c.jump_held = saut
	for i in 2:
		s.depth = _sol_x[sol][0]
		s.hardness = _sol_x[sol][1]
		s.wet = 0.0
		s.rock = 0.0
		v._sur_route = sol == "route"
		v._route_t = 99
		v.tick(s, DT * 0.5, c)


func _banc_fin() -> void:
	main.skier.station = _vraie
	main.skier.solids = _solides
	_logan().parking = main.engins._place_logan().origin


## Pistes, hors-piste, murs, arbres, gens : rien ne doit coincer ni éjecter.
func _terrain() -> void:
	var s := main.skier
	var v := _logan()
	var p := _piste()
	_au_volant(p[0], p[1], 0.0)
	_joue(6.0, 1, 0, 0)
	print("  piste, descente : %.0f km/h après 6 s, chute %.1f, pente %.0f %%, glisse %.1f, bute %.1f" % [s.speed() * 3.6, s.fall_timer, 100.0 * tan(acos(s.normal.y)), s.slip, v.bute])
	_au_volant(p[0], -p[1], 0.0)
	_joue(6.0, 1, 0, 0)
	print("  piste, montée (pente %.0f %%) : %.0f km/h, bute %.1f" % [100.0 * tan(acos(s.normal.y)), s.vel.dot(s.forward()) * 3.6, v.bute])
	# contre un mur
	var n := 0
	for liste: Array in main.world.solids._cells.values():
		for b: Solids.Solid in liste:
			if n >= 6 or b.half.x < 4.0 or b.qui or b.top - main.world.station.height_at(b.center.x, b.center.y) < 2.5:
				continue
			var cote := Vector2.from_angle(b.angle + PI * 0.5)
			var d := b.center + cote * (b.half.y + 14.0)
			if main.world.solids.touch(main.world.station.ground(d.x, d.y), 2.5) or not main.engins._sans_arbre(main.world.station.ground(d.x, d.y), 2.5):
				continue
			n += 1
			_au_volant(Vector3(d.x, 0, d.y), Vector3(-cote.x, 0, -cote.y), 50.0)
			_joue(2.0, 1, 0, 0.0)
			var avant := s.pos
			_joue(0.1, 0, 0, 0)
			_joue(2.5, 0, 1, 0.3)
			_voit("mur « %s » à 50 km/h" % b.label, s.engin == v and s.death_time <= 0.0 and s.pos.distance_to(avant) > 1.5, "au volant %s, recule de %.1f m" % [s.engin == v, s.pos.distance_to(avant)])
	# cent départs au hasard dans le domaine, pied au plancher : on doit toujours pouvoir repartir
	var bloque := 0
	var ejecte := 0
	var tonneaux := 0
	var essais := 0
	seed(5)
	while essais < 60:
		var h := main.world.station.half - Vector2(150, 150)
		var q := main.world.station.ground(randf_range(-h.x, h.x), randf_range(-h.y, h.y))
		if main.world.station.normal_at(q.x, q.z, 3.0).y < 0.85 or main.world.solids.touch(q, 3.0) or not main.engins._sans_arbre(q, 3.0) or int(main.world.water.surface_at(q.x, q.z).kind) != Skier.Wet.NONE:
			continue
		essais += 1
		_au_volant(q, Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU), 20.0)
		var couchee := false
		for i in 900:
			_pas(1, 0, sin(i * 0.02), v.renversee > 1.0 or v.bute > 2.6)
			couchee = couchee or v.renversee > 0.0
			if s.engin != v:
				break
		tonneaux += int(couchee)
		if s.engin != v:
			ejecte += 1
			print("    sortie : mort %.1f, eau %d, chute %.1f" % [s.death_time, s.water_kind, s.fall_timer])
			main.respawn() if main.has_method("respawn") else null
			continue
		if v.bute > 5.0 or not s.pos.is_finite():
			bloque += 1
	_voit("60 trajets au hasard", bloque == 0, "%d bloqués, %d sorties de voiture, %d tonneaux" % [bloque, ejecte, tonneaux])


## Chocs avec de vrais skieurs, la foule en marche : hauteur du corps, et temps passé sous la caisse.
func _v_gens() -> void:
	_play()
	main.set_process(false)
	main.set_physics_process(false)
	var s := main.skier
	var foule := main.world.foule
	var essais := 0
	var ou: Array = _piste()
	for kmh: float in [15.0, 30.0, 60.0, 90.0]:
		for biais: float in [-0.7, 0.0, 0.7]:
			_au_volant(ou[0], ou[1], 0.0)
			for i in 240:
				main.world.advance(DT, s.pos, null)
			var q: Pnj = null
			for o: Pnj in foule._pnjs:
				if o.s.fall_timer <= 0.0 and not o.assis and (q == null or o.s.pos.distance_to(s.pos) < q.s.pos.distance_to(s.pos)):
					q = o
			if q == null:
				continue
			var cap: Vector3 = Vector3(q.s.vel.x, 0, q.s.vel.z).normalized() if q.s.speed() > 1.0 else ou[1]
			_au_volant(q.s.pos - cap * 5.0 + cap.cross(Vector3.UP) * biais, cap, kmh + q.s.speed() * 3.6)
			var haut := 0.0
			var dessous := 0
			var touche := false
			var image := 0
			for i in 240:
				_pas(0.3, 0, 0)
				main.world.advance(DT, s.pos, null)
				if q.s.fall_timer > 0.0 and q.model and q.model._doll:
					touche = true
					image += 1
					var c: Vector3 = (q.model._doll as SkierChute)._centre()
					haut = maxf(haut, c.y - foule.sol(c.x, c.z))
					var l := _logan().to_local(c)
					dessous += int(absf(l.x) < 0.80 and absf(l.z) < 2.1 and l.y < 1.5)
					if kmh == 30.0 and biais == 0.0 and image in [4, 14, 30, 60]:
						for k in 4:
							main.world.update_view(main.cam)
							await get_tree().process_frame
						await RenderingServer.frame_post_draw
						if DisplayServer.get_name() != "headless":
							get_viewport().get_texture().get_image().save_png("%s/%s_choc%d.png" % [out, id, image])
			if touche:
				essais += 1
				_voit("skieur heurté, +%d km/h, décalé de %.1f m" % [kmh, biais], haut < 1.8 and dessous == 0, "bassin à %.2f m au plus, %d images sous la caisse" % [haut, dessous])
			else:
				print("  +%d km/h, %.1f m : pas de contact" % [kmh, biais])
	_voit("assez de contacts", essais >= 6, str(essais))


## Le conducteur ne doit pas traverser la caisse : même vue avec et sans lui, pour plusieurs tenues.
func _v_tenues() -> void:
	_devant_auberge()
	for t in SkierModel.OUTFITS.size():
		main.model.dress(t, false)
		_joue(0.2, 0, 0, 0)
		for cote: float in [-1.0, 1.0]:
			await _cote(Vector3(4.2 * cote, 1.5, -0.6), 0.75, 40.0)
			for avec: bool in [true, false]:
				main.model.visible = avec
				for i in 12:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/tenue_%d_%s_%d.png" % [out, t, "g" if cote < 0.0 else "d", int(avec)])
			main.model.visible = true


## Les mêmes cadrages sans voiture ni conducteur : ce qui reste appartient au décor.
func _v_decor() -> void:
	for v: Array in [["profil", Vector3(-7.0, 1.2, 0.0)], ["avant", Vector3(-3.0, 1.5, -5.0)], ["arriere", Vector3(2.8, 1.5, 5.2)]]:
		_devant_auberge()
		await _cote(v[1], 0.75 if v[0] == "avant" else 0.8)
		for avec: bool in [true, false]:
			_logan().visible = avec
			main.model.visible = avec
			for i in 6:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/decor_%s_%d.png" % [out, v[0], int(avec)])
	_logan().visible = true
	main.model.visible = true


func _cadence(nom: String, au_volant: bool, roule: bool) -> void:
	var total := {true: [], false: []}
	var gpu := {true: 0.0, false: 0.0}
	var ecran := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(ecran, true)
	for tour in 6:
		var avec := tour % 2 == 0
		if roule:
			var p := _piste()
			_au_volant(p[0], p[1], 35.0)
		else:
			var p: Transform3D = main.engins._place_logan()
			_au_volant(p.origin, -p.basis.z, 0.0)
			if not au_volant:
				main.engins.motoneige()
		main.controls.tuck = 0.4 if roule else 0.0
		main.controls.steer = 0.0
		main.controls.brake = 0.0
		main.controls.jump_held = false
		_logan().visible = avec
		if au_volant:
			main.model.visible = avec
		for i in 90:
			await get_tree().process_frame
		var debut := Time.get_ticks_usec()
		var avant := debut
		while avant - debut < 4_000_000:
			await get_tree().process_frame
			var t := Time.get_ticks_usec()
			total[avec].append((t - avant) / 1000.0)
			gpu[avec] += RenderingServer.viewport_get_measured_render_time_gpu(ecran)
			avant = t
	_logan().visible = true
	main.model.visible = true
	for avec: bool in [true, false]:
		var l: Array = total[avec]
		l.sort()
		var somme: float = l.reduce(func(a: float, b: float) -> float: return a + b, 0.0)
		print("  %s, %s : %.0f images/s, 1 %% lentes %.0f, carte graphique %.2f ms, %d images" % [nom, "avec voiture" if avec else "sans voiture", 1000.0 * l.size() / somme, 1000.0 / l[int(l.size() * 0.99)], gpu[avec] / l.size(), l.size()])


func _v_cadence() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	print("  fenêtre %s, qualité %s" % [get_viewport().get_visible_rect().size, Save.settings.quality])
	await _cadence("à pied au parking", false, false)
	await _cadence("au volant au parking", true, false)
	await _cadence("au volant sur piste", true, true)


# ---------------------------------------------------------------- vues

func _still() -> void:
	main.set_process(false)
	for i in 25:
		main.world.advance(DT, main.skier.pos, null)
		await get_tree().process_frame
	await super()


func _cote(d: Vector3, vise: float, angle := 40.0) -> void:
	await _still()
	var v := _logan()
	main.cam.global_position = v.to_global(d)
	main.cam.look_at(v.to_global(Vector3(0, vise, 0)))
	main.cam.fov = angle
	for i in 30:
		main.world.update_view(main.cam)
		await get_tree().process_frame


func _devant_auberge() -> void:
	main.world.sky.hour = 11.0
	var p: Transform3D = main.engins._place_logan()
	_au_volant(p.origin, -p.basis.z, 0.0)
	_joue(1.0, 0, 0, 0)
	main.hud.visible = false


func _v_parking() -> void:
	_devant_auberge()
	await _cote(Vector3(9, 5, -11), 0.8, 55.0)


func _v_avant() -> void:
	_devant_auberge()
	await _cote(Vector3(-3.0, 1.5, -5.0), 0.75)


func _v_profil() -> void:
	_devant_auberge()
	await _cote(Vector3(-7.0, 1.2, 0.0), 0.8)


func _v_arriere() -> void:
	_devant_auberge()
	await _cote(Vector3(2.8, 1.5, 5.2), 0.8)


func _v_ombre() -> void:
	_devant_auberge()
	await _cote(Vector3(3.6, 1.5, -4.6), 0.75)


func _v_habitacle() -> void:
	_devant_auberge()
	await _cote(Vector3(-1.9, 1.35, -1.0), 1.0, 50.0)


func _v_conduite() -> void:
	var p := _piste()
	_au_volant(p[0], p[1], 35.0)
	_joue(2.0, 0.6, 0, 0)
	_joue(0.8, 0.6, 0, 0.7)
	await _still()


func _v_glissade() -> void:
	var p := _piste()
	_au_volant(p[0], p[1], 50.0)
	_joue(0.6, 0.6, 0, 0)
	for i in 50:
		_pas(0.3, 0, 1, true)
	_joue(0.3, 1, 0, 0.6)
	await _still()


func _v_nuit_feux() -> void:
	var p := _piste()
	_au_volant(p[0], p[1], 20.0)
	main.change_sky(22.0, 0, 0.0)
	_joue(1.8, 0.3, 0, 0)
	await _still()


func _v_nuit() -> void:
	var p := _piste()
	_au_volant(p[0], p[1], 20.0)
	main.change_sky(22.0, 0, 0.0)
	_joue(1.5, 0.3, 0, 0)
	_joue(0.3, 0, 1, 0)
	await _still()
