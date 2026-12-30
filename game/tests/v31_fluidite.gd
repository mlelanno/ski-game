extends "res://tests/shots.gd"
## Où passe le temps d'une image : godot --path game res://tests/v31_fluidite.tscn -- <station,...>
## Descente à pas fixe (même trajet d'une version à l'autre), puis caméra fixe où chaque système est coupé et
## rallumé en alternance. Processeur : µs par système. Carte graphique : ms, appels et triangles en moins une fois coupé.

const PAS := 1.0 / 60.0
var _us := {}
var _vp: RID


func _ready() -> void:
	Save.persistent = false
	for id in OS.get_cmdline_user_args()[0].split(","):
		await _station(id)
	get_tree().quit()


var _pause := ""


func _bloc(nom: String, f: Callable) -> void:
	if nom == _pause:
		return
	var t := Time.get_ticks_usec()
	f.call()
	_us.get_or_add(nom, PackedInt32Array()).append(Time.get_ticks_usec() - t)


## Main._process et World.advance, bloc par bloc.
func _image(glisse: bool) -> void:
	var m := main
	var w := m.world
	var s := m.skier
	if glisse:
		m.controls.tuck = 0.5
		m.controls.steer = _follow() + sin(_n * PAS * 1.6) * 0.6
		_n += 1
		_bloc("skieur : physique", func() -> void: s.step(PAS, m.controls))
	_bloc("skieur : modèle", func() -> void: m.model.pose_from(s, m.controls, PAS))
	_bloc("engins", func() -> void: m.engins.suivre(PAS))
	_bloc("neige projetée", func() -> void: m.spray.drive(s, true))
	_bloc("son", func() -> void: Sfx.follow(s, w, PAS))
	w._time += PAS
	var p := s.pos
	_bloc("remontées", func() -> void: w.lifts.advance(PAS, p, null))
	_bloc("décor et faune", func() -> void: w.props.animate(PAS, p, w._time))
	_bloc("ciel", func() -> void: w.sky.advance(PAS, p))
	_bloc("neige", func() -> void: w.snow.advance(PAS, p))
	_bloc("eau", func() -> void: w.water.advance(PAS, p))
	_bloc("routes et voitures", func() -> void: w.trafic.advance(PAS, p))
	_foule(w.foule, p)
	_bloc("lampes", func() -> void: w.eclairage.advance(PAS, p, w.sky))
	w.terrain.set_light(w.sky.light_dir)
	if glisse:
		m.cam.follow(s.view_pos, s.view_yaw, s.speed(), PAS)
	_bloc("gouttes", func() -> void: m.lens.drive(m.cam, w.sky.snowfall(), s.wind - s.vel, PAS))
	_bloc("activités et avalanche", func() -> void: w.activities.update(PAS, s, false))
	if m.get("courses"):
		_bloc("courses", func() -> void: m.get("courses").suivre(PAS))
	_bloc("affichage", func() -> void: m.hud.refresh(s, w.activities, w.sky, w.station, null))
	_bloc("invite", m._update_prompt)
	_bloc("vue", func() -> void: w.update_view(m.cam))
	if m.get("replay"):
		_bloc("ralenti", func() -> void: m.get("replay").noter(PAS))


var _n := 0
var _prep := 0.0      ## ms de préparation du rendu, dernière suite


## Foule.advance, détaillé.
func _foule(f: Foule, p: Vector3) -> void:
	var saut := p.distance_to(f._joueur) > 150.0
	f._elan = Vector3.ZERO if saut else (p - f._joueur) / PAS
	f._joueur = p
	f._temps += PAS
	f._vue = main.cam.global_transform
	f._dos = f._vue.affine_inverse()
	_bloc("foule : volumes", func() -> void:
		for s in f._corps:
			f.solids.retire(s)
		f._corps.clear()
		for l in f._listes:
			l.clear())
	_bloc("foule : invités", func() -> void:
		if f.has_method("_inviter"):
			f._inviter(PAS)
			return
		for q: Pnj in f._invites.values():
			f._avancer(q, PAS)
			q.montrer(PAS)
			f._creuser(q))
	_bloc("foule : files", func() -> void: f.files.advance(PAS))
	_bloc("foule : peupler", func() -> void:
		f._peupler(PAS, saut)
		f.pietons.peupler(PAS, saut, f._plafond() - f._compte()))
	_bloc("foule : mener", func() -> void: f._mener(PAS))
	_bloc("foule : rendre", func() -> void: f._rendre())


## Combien de monde, avec ou sans vrai corps.
func _compte() -> String:
	var f := main.world.foule
	var n := [0, 0, 0, 0]
	for q: Pnj in f._pnjs + f.files.gens + f.pietons.gens:
		n[0] += 1
		n[1] += int(q.model != null)
		n[2] += int(q.assis)
	for id: String in f._invites:
		var q: Pnj = f._invites[id]
		print("  invité %s : v %.1f, à %.0f m, planche %s, chute %.1f, en l'air %s, trace %d points" % [id, q.v, q.s.pos.distance_to(main.skier.pos), q.s.board, q.s.fall_timer, q.s.airborne, q.trace.pts.size()])
	return "  gens %d, avec corps %d, assis ou tirés %d, volumes %d" % [n[0], n[1], n[2], f._corps.size()]


## `n` images ; [ms par image, ms processeur du rendu, ms carte, appels, triangles], en médianes, et la pire à 1 %.
func _suite(n: int, glisse: bool, jeter := 0) -> Array:
	var l := [[], [], [], [], [], []]
	for i in n:
		var t := Time.get_ticks_usec()
		_image(glisse)
		await get_tree().process_frame
		if i < jeter:
			continue
		l[0].append((Time.get_ticks_usec() - t) / 1000.0)
		l[1].append(RenderingServer.viewport_get_measured_render_time_cpu(_vp))
		l[5].append(RenderingServer.get_frame_setup_time_cpu())
		l[2].append(RenderingServer.viewport_get_measured_render_time_gpu(_vp))
		l[3].append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		l[4].append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var r := []
	for c: Array in l:
		c.sort()
		r.append(float(c[c.size() / 2]))
	_prep = r.pop_back()
	r.append(float(l[0][int(l[0].size() * 0.99)]))
	var total := 0.0
	for x: float in l[0]:
		total += x
	r.append(1000.0 * l[0].size() / total)
	return r


func _dire(nom: String, r: Array) -> void:
	print("%-22s %5.1f i/s, médiane %5.2f ms, pire 1 %% %5.2f ms ; rendu processeur %5.2f ms, carte %5.2f ms ; %d appels, %d triangles" % [nom, r[6], r[0], r[5], r[1], r[2], r[3], r[4]])
	var noms := _us.keys()
	var moy := {}
	var tout := 0.0
	for k: String in noms:
		var s := 0
		for x: int in _us[k]:
			s += x
		moy[k] = float(s) / r[7]
		tout += moy[k]
	noms.sort_custom(func(a: String, b: String) -> bool: return moy[a] > moy[b])
	print("  préparation du rendu %.2f ms ; %d objets, %d nœuds, %d ressources" % [_prep, Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)])
	print("  scripts %.0f µs : " % tout, ", ".join(noms.map(func(k: String) -> String: return "%s %.0f" % [k, moy[k]])))
	print(_compte())
	_us.clear()


func _station(id: String) -> void:
	Save.progress = {"derniere": id}
	Save.settings.quality = 2
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_play()
	var w := main.world
	w.sky.auto_weather = false
	w.sky.speed = 0.0
	w.sky.hour = 11.0
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	for i in 90:
		await get_tree().process_frame
	main.set_process(false)
	_n = 0
	print("== ", id)
	await _suite(120, false)
	_us.clear()
	var fixe := await _suite(400, false)
	fixe.append(400.0)
	_dire("départ, arrêt", fixe)
	await _coupures()
	var a := await _suite(900, true)
	a.append(900.0)
	_dire("descente", a)
	var b := await _suite(400, false)
	b.append(400.0)
	_dire("bas, arrêt", b)
	main.queue_free()
	for i in 5:
		await get_tree().process_frame


## Trois tours avec puis sans ; écarts médians.
func _alterner(nom: String, regler: Callable) -> void:
	var d := [[], []]
	for tour in 3:
		for k in 2:
			regler.call(k == 0)
			var r := await _suite(40, false, 8)
			r[6] = _prep
			d[k].append(r)
	regler.call(true)
	var e := []
	for c in [0, 1, 6, 2, 3, 4]:
		var v := [0.0, 0.0]
		for k in 2:
			var l: Array = d[k].map(func(r: Array) -> float: return r[c])
			l.sort()
			v[k] = l[1]
		e.append(v[0] - v[1])
	print("  %-26s image %+.2f ms, dessin %+.2f, préparation %+.2f, carte %+.2f, appels %+d, triangles %+d" % ([nom] + e))


func _coupures() -> void:
	var w := main.world
	var vus: Array[Node] = []
	for n: Node in main.get_children() + w.get_children() + main._ui.get_children():
		if n != w and n != main._ui and "visible" in n and n.get("visible") and not n is Camera3D:
			vus.append(n)
	var geo := {}
	for n: Node3D in vus.filter(func(x: Node) -> bool: return x is Node3D):
		var l := n.find_children("*", "GeometryInstance3D", true, false).filter(func(g: GeometryInstance3D) -> bool: return g.is_visible_in_tree())
		geo[n.get_script().resource_path.get_file() if n.get_script() else str(n.name)] = l.size()
	print("  objets dessinables visibles : ", geo)
	var choix := OS.get_cmdline_user_args()
	if choix.size() < 2:
		return
	if choix[1] != "tout":
		vus = vus.filter(func(n: Node) -> bool: return n.get_script() and n.get_script().resource_path.get_file().get_basename() in choix[1].split(","))
	for n in vus:
		await _alterner("caché " + (n.name if not n.get_script() else n.get_script().resource_path.get_file().get_basename()), func(oui: bool) -> void: n.set("visible", oui))
	if choix[1] != "tout":
		return
	await _alterner("caché TOUT", func(oui: bool) -> void:
		for n in vus:
			n.set("visible", oui))
	for o: CompositorEffect in w.sky._lens.compositor_effects:
		await _alterner("effet " + o.get_script().resource_path.get_file(), func(oui: bool) -> void: o.enabled = oui)
	var noms := _us.keys()
	for nom: String in noms:
		await _alterner("pause " + nom, func(oui: bool) -> void: _pause = "" if oui else nom)
	var actifs := get_tree().root.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n != self and n.is_processing() and n.get_script())
	print("  boucles : ", ", ".join(actifs.map(func(n: Node) -> String: return n.get_script().resource_path.get_file())))
	await _alterner("pause boucles", func(oui: bool) -> void:
		for n: Node in actifs:
			n.set_process(oui))
	_us.clear()