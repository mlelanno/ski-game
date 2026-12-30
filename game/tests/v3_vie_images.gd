extends "res://tests/shots.gd"
## Captures de la foule, de la nuit et des routes : -- <station> <dossier> <vue,…>


func _gens(hour := 10.5) -> void:
	_play()
	main.world.foule._part = 1.0
	main._fade.visible = false
	main.world.sky.hour = hour
	main.world.sky.apply()


## Le temps passe pour la foule et les voitures, sans attendre l'affichage.
func _vivre(secondes: float) -> void:
	for i in int(secondes * 30.0):
		main.world.foule.advance(1.0 / 30.0, main.skier.pos)
		main.world.trafic.advance(1.0 / 30.0, main.skier.pos)


func _regarder(o: Vector3, vers: Vector3, champ := 50.0) -> void:
	main.set_process(false)
	main.set_physics_process(false)
	var sol := main.world.foule.sol(o.x, o.z) + 0.8
	main.cam.global_position = Vector3(o.x, maxf(o.y, sol), o.z)
	main.cam.look_at(vers)
	main.cam.fov = champ
	main.hud.visible = false
	main.world.foule.advance(0.001, main.skier.pos)
	main.world.terrain.update_view(main.cam)


## Devant le skieur le plus proche, à hauteur d'homme.
func _v_pres() -> void:
	_gens()
	sim(8.0, 0.3, 0.6)
	_vivre(20.0)
	var f := main.world.foule
	var l := f._pnjs.filter(func(p: Pnj) -> bool: return p.v > 3.0)
	l.sort_custom(func(a: Pnj, b: Pnj) -> bool: return a.s.pos.distance_to(main.skier.pos) < b.s.pos.distance_to(main.skier.pos))
	print("skieurs : %d, le plus proche à %.0f m" % [f._pnjs.size(), l[0].s.pos.distance_to(main.skier.pos)])
	main.skier.pos = l[0].s.pos + l[0].s.vel.normalized() * 14.0
	main.skier.pos.y = f.sol(main.skier.pos.x, main.skier.pos.z)
	for i in 30:
		f.advance(1.0 / 60.0, main.skier.pos)
	var p: Pnj = l[0]
	_regarder(p.s.pos + p.s.vel.normalized() * 6.0 + Vector3(0, 1.6, 0), p.s.pos + Vector3(0, 0.9, 0))


func _v_piste() -> void:
	_gens()
	sim(6.0, 0.3, 0.5)
	_vivre(15.0)
	var f := main.world.foule
	var t: Array = f.autour(Vector2(main.skier.pos.x, main.skier.pos.z), 200.0)
	var d: Vector2 = (t[0][0] as Pnj.Trace).sens(t[0][1])
	_regarder(main.skier.pos + Vector3(0, 5, 0), main.skier.pos + Vector3(d.x, -0.25, d.y) * 60.0, 60.0)


## Planche des silhouettes : une allure par colonne, les trois poses clés.
func _v_allures() -> void:
	_gens()
	main.set_process(false)
	main.set_physics_process(false)
	var o := main.world.spawn()
	var f := main.world.foule
	main.cam.global_position = o + Vector3(0, 4.0, 15.0)
	main.cam.look_at(o + Vector3(0, 0.4, 0))
	main.cam.fov = 60.0
	main.hud.visible = false
	main.model.visible = false
	f._vue = main.cam.global_transform
	f._dos = f._vue.affine_inverse()
	for l in f._listes:
		l.clear()
	for g in Silhouettes.NOMBRE:
		for k in 3:
			var p := o + Vector3((g - 5) * 1.6, 0.0, 3.5 - k * 3.0)
			p.y = f.sol(p.x, p.z) + (0.6 if g in [Silhouettes.ASSIS, Silhouettes.ASSIS_SURF] else 0.0)
			f.montrer(g, Foule._repere(Vector3.UP, 0.7), p, Silhouettes.teintes(Color(Foule.VESTES[(g * 3 + k) % 16]), Color(Foule.PANTALONS[k]), Color(Foule.CASQUES[k]), Color(Foule.SKIS[k])), k - 1.0)
	f._rendre()
	main.world.terrain.update_view(main.cam)


# ---------------------------------------------------------------- planches de mouvement

## Seul sur la piste, suivi par une caméra à distance fixe : douze instants, à lire de gauche à droite.
func _planche(nom: String, p: Pnj, pas: float, recul: Vector3, champ := 32.0, colonnes := 4) -> void:
	var f := main.world.foule
	main.set_process(false)
	main.set_physics_process(false)
	main.hud.visible = false
	main.model.visible = false
	var feuille: Image
	var c := 480
	var avant := p.s.pos
	var chemin := 0.0
	for i in 12:
		for j in roundi(pas * 60.0):
			if _avec_remontee:
				main.world.lifts.advance(1.0 / 60.0, main.skier.pos)
			f.advance(1.0 / 60.0, main.skier.pos)
			chemin += p.s.pos.distance_to(avant)
			avant = p.s.pos
		main.cam.global_position = p.s.pos + recul
		main.cam.global_position.y = maxf(main.cam.global_position.y, f.sol(p.s.pos.x + recul.x, p.s.pos.z + recul.z) + 0.8)
		main.cam.look_at(p.s.pos + Vector3(0, 0.75, 0))
		main.cam.fov = champ
		main.cam.reset_physics_interpolation()
		f._vue = main.cam.global_transform
		f._dos = f._vue.affine_inverse()
		main.world.tracks.advance(main.skier.pos)
		f._choix = 0.0
		f.advance(0.0001, main.skier.pos)
		main.world.terrain.update_view(main.cam)
		await frames(3)
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		var h := im.get_height()
		var g := im.get_region(Rect2i((im.get_width() - h) / 2, 0, h, h))
		g.resize(c, c, Image.INTERPOLATE_LANCZOS)
		g.convert(Image.FORMAT_RGB8)
		if feuille == null:
			feuille = Image.create(c * colonnes, c * ceili(12.0 / colonnes), false, Image.FORMAT_RGB8)
		feuille.blit_rect(g, Rect2i(0, 0, c, c), Vector2i(i % colonnes, i / colonnes) * c)
		print("  %s %2d : %4.1f km/h, inclinaison %3.0f°, skis %3.0f°, allure %s" % [nom, i, p.v * 3.6, rad_to_deg(p.s.lean), rad_to_deg(p.biais), p.arret])
		var mur := main.world.solids.touch(p.s.pos, 0.46, 1.8)
		if mur and not p.assis:
			print("     contre ", mur.solid.label, " ", mur.push, " prudence ", p._prudence)
	feuille.save_jpg("%s/planche_%s.jpg" % [out, nom], 0.9)


func _seul(niveaux: Array, n: float) -> Pnj:
	_gens()
	var f := main.world.foule
	f._part = 0.0
	for p in f._pnjs + f.pietons.gens:
		f._rendre_modele(p)
	f._pnjs.clear()
	f.pietons.gens.clear()
	var mieux: Array = []
	for t in f.traces:
		if t.niveau in niveaux and t.demi > 7.0:
			for k in range(4, t.pts.size() - 45, 5):
				var pente := (main.world.station.ground(t.pts[k].x, t.pts[k].y).y - main.world.station.ground(t.pts[k + 25].x, t.pts[k + 25].y).y) / 200.0
				var voulu := lerpf(0.13, 0.45, n)
				if mieux.is_empty() or absf(pente - voulu) < mieux[2]:
					mieux = [t, k, absf(pente - voulu)]
	var t: Pnj.Trace = mieux[0]
	var o := main.world.station.ground(t.pts[mieux[1]].x, t.pts[mieux[1]].y)
	main.skier.pos = o
	await frames(8)
	main.set_process(false)
	main.set_physics_process(false)
	var p := f.habitant(n)
	p.s.board = false
	p.style = ""
	p.regler(n)
	p._souffle = 1e6
	p.voie = 0.0
	p.poser(t, mieux[1])
	f._pnjs.append(p)
	print("%s : %s, %s" % [n, t.nom, t.niveau])
	for i in 60 * 6:
		if i % 60 == 0:
			main.skier.pos = p.s.pos - Vector3(t.sens(p.k).x, 0, t.sens(p.k).y) * 30.0
		f.advance(1.0 / 60.0, main.skier.pos)
	return p


func _recul(p: Pnj, devant: float, cote: float, haut: float) -> Vector3:
	var d := p.trace.sens(p.k)
	var g := d.orthogonal()
	return Vector3(d.x * devant + g.x * cote, haut, d.y * devant + g.y * cote)


func _v_debutant() -> void:
	var p := await _seul(["verte", "bleue"], 0.08)
	await _planche("debutant", p, 0.7, _recul(p, 8.0, 2.0, 1.0))


func _v_moyen() -> void:
	var p := await _seul(["bleue", "rouge"], 0.5)
	await _planche("intermediaire", p, 0.4, _recul(p, 9.0, 2.0, 0.6))


func _v_expert() -> void:
	var p := await _seul(["noire", "rouge"], 0.95)
	await _planche("expert", p, 0.25, _recul(p, 10.0, 2.0, 0.2))


## Arrêt en dérapage au bord, un regard, puis départ.
func _v_arret() -> void:
	var p := await _seul(["bleue", "rouge"], 0.6)
	p._souffle = 0.0
	await _planche("arret", p, 0.5, _recul(p, 9.0, 2.0, 1.0))


## Les traces laissées, vues de haut.
func _v_traces() -> void:
	var p := await _seul(["rouge"], 0.7)
	var d := p.trace.sens(p.k)
	main.skier.pos = p.s.pos - Vector3(d.x, 0, d.y) * 25.0
	_regarder(p.s.pos + Vector3(d.x, 0, d.y) * 12.0 + Vector3(0, 9, 0), p.s.pos - Vector3(d.x, -0.1, d.y) * 25.0, 60.0)
	for i in 12:
		main.world.tracks.advance(main.skier.pos)
		await frames(1)


func _village() -> void:
	_gens()
	var f := main.world.foule
	var mieux := 0
	var ou := Vector2.ZERO
	for l in f.pietons._lignes:
		for k in range(0, l.size(), 12):
			var n := f.pietons._autour(l[k], 60.0).size()
			if n > mieux:
				mieux = n
				ou = l[k]
	main.skier.pos = main.world.station.ground(ou.x, ou.y)
	await frames(8)
	main.set_process(false)
	main.set_physics_process(false)


func _v_pieton() -> void:
	await _village()
	var f := main.world.foule
	_vivre(3.0)
	var l := f.pietons.gens.duplicate()
	l.sort_custom(func(a: Pieton, b: Pieton) -> bool: return a.s.pos.distance_to(main.skier.pos) < b.s.pos.distance_to(main.skier.pos))
	for p: Pieton in l.slice(0, 2):
		p._pause = 0.0
		p._avant = 1.7
		var g := Vector3(cos(p.s.yaw), 0, -sin(p.s.yaw))
		await _planche("pieton_%s" % ("skis" if p.porte else "libre"), p, 0.16, g * 4.6 + Vector3(0, 0.9, 0))


func _v_village() -> void:
	await _village()
	var f := main.world.foule
	_vivre(8.0)
	print("village : %d personnes" % f._compte())
	# d'où voit-on le plus de monde ?
	var mieux := -1.0
	var oeil := Vector3.ZERO
	var cible := Vector3.ZERO
	var solides := main.world.solids
	for l in f.pietons._autour(Vector2(main.skier.pos.x, main.skier.pos.z), 90.0):
		var q: Vector2 = f.pietons._lignes[l.x][l.y]
		var o := main.world.station.ground(q.x, q.y) + Vector3(0, 3.2, 0)
		if solides.touch(o - Vector3(0, 2.5, 0), 2.0, 3.0):
			continue
		for a in 12:
			var d := Vector3(sin(a * TAU / 12.0), 0, cos(a * TAU / 12.0))
			var n := 0.0
			for p in f._tous():
				var v: Vector3 = p.s.pos + Vector3(0, 1, 0) - o
				if v.length() < 6.0 or v.length() > 70.0 or v.normalized().dot(d) < 0.8:
					continue
				var libre := true
				for k in range(1, 24):
					var x := o + v * (k / 24.0)
					if solides.touch(x, 0.1, 0.2) and k < 22:
						libre = false
						break
				n += (1.0 + 12.0 / v.length()) * float(libre)
			if n > mieux:
				mieux = n
				oeil = o
				cible = o + d * 20.0 - Vector3(0, 3.0, 0)
	_regarder(oeil, cible, 65.0)


func _siege() -> Lift:
	for l: Lift in main.world.lifts._loops:
		if l.kind == "telesiege" and main.world.foule.files._ouvrir(l).places.size() > 6:
			return l
	return null


func _v_sortie() -> void:
	_gens()
	var f := main.world.foule
	var l := _siege()
	main.skier.pos = main.world.lifts.arrivee(l, 1.0).origin + Vector3(6, 0, 0)
	await frames(8)
	var p: Pnj
	for i in 60 * 90:
		main.world.lifts.advance(1.0 / 60.0, main.skier.pos)
		f.advance(1.0 / 60.0, main.skier.pos)
		for q in f.files.gens:
			var d := l.nearest(q.s.pos)
			if q.assis and d.x > l.length - 6.5 and d.x < l.length - 4.5:
				p = q
		if p:
			break
	if p == null:
		print("personne à la sortie de ", l.name)
		return
	_avec_remontee = true
	var g := Vector3(cos(p.s.yaw), 0, -sin(p.s.yaw))
	await _planche("sortie", p, 0.45, g * 6.5 - Vector3(sin(p.s.yaw), 0, cos(p.s.yaw)) * 3.0 + Vector3(0, 1.4, 0), 40.0)
	_avec_remontee = false
var _avec_remontee := false


## Une remontée proche : file d'attente et passagers.
func _v_file() -> void:
	_gens()
	var f := main.world.foule
	var l := _siege()
	var q := f.files._ouvrir(l)
	var travers := q.sens.cross(Vector3.UP)
	main.skier.pos = l.bottom - q.sens * 25.0
	main.skier.pos.y = f.sol(main.skier.pos.x, main.skier.pos.z)
	await frames(8)
	for i in 60 * 40:
		main.world.lifts.advance(1.0 / 60.0, main.skier.pos)
		f.advance(1.0 / 60.0, main.skier.pos)
	print("file : %s, %d personnes en tout, %d à la remontée" % [l.name, f._compte(), f.files.compte()])
	_regarder(l.bottom - q.sens * 20.0 + travers * 10.0 + Vector3(0, 4.0, 0), l.bottom + Vector3(0, 1.5, 0), 60.0)


# ---------------------------------------------------------------- routes et nuit

## Au milieu d'une rue bordée de ce qu'on cherche, le regard dans l'axe de la chaussée.
func _rue(cibles: Array, recul := 0.0) -> void:
	var w := main.world
	var mieux := -1.0
	var ici: Array = []
	for t: Dictionary in w.trafic._troncons:
		if not t.auto or t.long < 50.0 or t.g == "service":
			continue
		for i in range(2, t.pts.size() - 6, 3):
			var a: Vector2 = t.pts[i]
			var d := (t.pts[i + 5] as Vector2 - a).normalized()
			var n := 0.0
			for q: Vector2 in cibles:
				var l := (q - a).dot(d)
				if l > 4.0 and l < 70.0 and absf((q - a).cross(d)) < 16.0:
					n += 1.0
			if n > mieux:
				mieux = n
				ici = [a, d]
	var o := w.station.ground(ici[0].x, ici[0].y)
	var d3 := Vector3(ici[1].x, 0, ici[1].y)
	main.skier.pos = o
	_vivre(12.0)
	main.model.visible = false
	var loin := w.station.ground(o.x + d3.x * 40.0, o.z + d3.z * 40.0)
	_regarder(o - d3 * recul + Vector3(d3.z, 0, -d3.x) * 1.5 + Vector3(0, 2.6, 0), loin + Vector3(0, 1.5, 0), 65.0)
	_allumer_nuit()
	print("rue : %d cibles, %d voitures en route, %d garées, %d lampes allumées" % [mieux, w.trafic.voitures.size(), w.trafic.garees.size(), _allumees()])


func _allumer_nuit() -> void:
	for i in 40:
		main.world.eclairage.advance(0.1, main.skier.pos, main.world.sky)


func _allumees() -> int:
	return main.world.eclairage._lampes.filter(func(l: Light3D) -> bool: return l.visible).size()


func _v_route() -> void:
	_gens(11.0)
	_rue(main.world.trafic.garees.map(func(x: Transform3D) -> Vector2: return Vector2(x.origin.x, x.origin.z)))


func _v_nuit_village() -> void:
	_gens(19.0)
	var l := []
	for c: Vector2i in main.world.eclairage._cases:
		for s: Eclairage.Source in main.world.eclairage._cases[c]:
			if s.vers == Vector3.ZERO:
				l.append(Vector2(s.p.x, s.p.z))
	_rue(l)


func _v_nuit_piste() -> void:
	_gens(18.8)
	var w := main.world
	var mieux := 0
	var ici: Array = []
	for t in w.foule.traces:
		if not t.eclairee or t.niveau == "liaison":
			continue
		for k in range(0, t.pts.size() - 12, 6):
			if w.solids.touch(w.station.ground(t.pts[k].x, t.pts[k].y), 5.0, 5.0):
				continue                              # pas de vue depuis l'intérieur d'une gare
			var n := w.eclairage.masts.filter(func(x: Transform3D) -> bool: return Vector2(x.origin.x, x.origin.z).distance_to(t.pts[k + 10]) < 80.0).size()
			if n > mieux:
				mieux = n
				ici = [t, k]
	var d: Vector2 = ici[0].sens(ici[1])
	var o := w.station.ground(ici[0].pts[ici[1]].x, ici[0].pts[ici[1]].y)
	main.skier.pos = o
	_vivre(15.0)
	main.model.visible = false
	var loin := w.station.ground(o.x + d.x * 45.0, o.z + d.y * 45.0)
	_regarder(o + Vector3(0, 3.0, 0), loin + Vector3(0, 1.0, 0), 65.0)
	_allumer_nuit()
	print("piste %s : %d mâts proches, %d lampes allumées" % [ici[0].nom, mieux, _allumees()])


func _v_frontale() -> void:
	_gens(21.0)
	main.world.eclairage.frontale = true
	var o := main.world.spawn()
	main.skier.pos = o
	_vivre(1.0)
	main.model.visible = false
	var d := main.world.foule.ligne_de_pente(Vector2(o.x, o.z)).sens(0)
	var loin := main.world.station.ground(o.x + d.x * 25.0, o.z + d.y * 25.0)
	_regarder(o + Vector3(0, 2.2, 0) - Vector3(d.x, 0, d.y) * 3.0, loin, 65.0)
	_allumer_nuit()
