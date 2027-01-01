extends Node
## Snowparks : godot --headless --path game res://tests/v4_parc.tscn [-- station,station…]
## Un site partout, modules dégagés, image égale à la physique, et une vraie descente qui passe chaque tremplin.

var failed := 0
var w: World


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		print("  ÉCHEC ", what)


func _ready() -> void:
	Save.persistent = false
	GameInput.install()
	var a := OS.get_cmdline_user_args()
	var ids := StationData.list_ids()
	if not a.is_empty():
		ids.assign(Array(a[0].split(",")))
	for id in ids:
		var fil := Thread.new()  # comme le jeu
		fil.start(World.build.bind(id))
		while fil.is_alive():
			await get_tree().process_frame
		w = fil.wait_to_finish()
		add_child(w)
		await get_tree().process_frame
		var l := w.parc.sites()
		check(not l.is_empty(), id + " : aucun site")
		for site in l:
			print("%s : %s, %s, %d m, %s" % [id, site.nom, "réel" if site.reel else "ajouté", site.long, " ".join((site.modules as Array).map(func(m: Dictionary) -> String: return m.genre + ":" + m.taille))])
			_libres(site)
			_couloir(site)
			_image(site)
			for pousse in [false, true]:
				_descente(site, pousse)
			_rails(site)
			_pipe(site)
			_chocs(site)
		w.queue_free()
		await get_tree().process_frame
	print("parcs : %d contrôle(s) en échec" % failed)
	get_tree().quit(1 if failed else 0)


func _libres(site: Dictionary) -> void:
	for m: Dictionary in site.modules:
		var r := Vector2(-m.cap.y, m.cap.x)
		var s := 0.0
		var faute := ""
		while s <= float(m.long):
			for c: float in [-float(m.demi), 0.0, float(m.demi)]:
				var q: Vector2 = m.o + m.cap * s + r * c
				if w.station.is_water(q.x, q.y):
					faute = "eau"
				for t: Vector3 in w.station.solids_near(q.x, q.y):
					if Vector2(t.x, t.y).distance_to(q) < t.z + 0.5:
						faute = "arbre"
				if not m.genre in ["rail", "box"] and w.solids.blocks(w.station.ground(q.x, q.y) + Vector3.UP, 0.5):
					faute = "solide"
				for l: Dictionary in w.station.doc.lifts:
					for i in (l.points as Array).size() - 1:
						var u := Vector2(l.points[i][0], l.points[i][2])
						var v := Vector2(l.points[i + 1][0], l.points[i + 1][2])
						if Geometry2D.get_closest_point_to_segment(q, u, v).distance_to(q) < 4.0:
							faute = "remontée"
			s += 2.0
		check(faute == "", "%s %s dans : %s" % [m.genre, m.taille, faute])


## Rien de dur dans l'élan, les réceptions (saut trop long ou de travers compris) et la sortie.
func _couloir(site: Dictionary) -> void:
	var r := Vector2(-site.cap.y, site.cap.x)
	var fautes := {}
	for i in ceili((float(site.long) + 25.0) / 2.0):
		for c: float in [-5.0, -2.5, 0.0, 2.5, 5.0]:
			var q: Vector2 = site.depart + site.cap * (i * 2.0 - 5.0) + r * c
			for t: Vector3 in w.station.solids_near(q.x, q.y):
				if Vector2(t.x, t.y).distance_to(q) < t.z + 0.4:
					fautes["un arbre à %d m" % (i * 2 - 5)] = true
			var hit := w.solids.touch(w.station.ground(q.x, q.y), 0.4)
			if hit:
				fautes["%s à %d m" % [hit.solid.label, i * 2 - 5]] = true
	check(fautes.is_empty(), "obstacle dans la ligne : %s" % ", ".join(fautes.keys()))


## Le panneau du parc et une barrière, percutés à 30, 80 et 120 km/h : de face, en biais, et en l'air à 0,6 m.
func _chocs(site: Dictionary) -> void:
	var cap: Vector2 = site.cap
	var r := Vector2(-cap.y, cap.x)
	var panneau := {"p": site.depart + cap * 3.0 - r * 7.8, "axe": Vector2.from_angle(atan2(-r.y, -r.x) - 0.35)}
	var pire := 0.0
	for kmh: float in [30.0, 80.0, 120.0]:
		for biais: float in [0.0, 1.2]:
			for haut: float in [0.0, 0.6]:
				var axe: Vector2 = panneau.axe
				var face := Vector2(-axe.y, axe.x)
				var d := face.rotated(biais)
				var s := _skieur(panneau.p - d * 3.0, d, kmh / 3.6)
				if haut > 0.0:
					s.airborne = true
					s.pos.y += haut
				var c := Skier.Controls.new()
				var avant := s.vel.length()
				var perce := false
				var saut := 0.0
				for i in 90:
					var la := s.pos
					s.step(1.0 / 60.0, c)
					saut = maxf(saut, la.distance_to(s.pos) - la.distance_to(la + s.vel / 60.0))
					var q := Vector2(s.pos.x, s.pos.z) - (panneau.p as Vector2)
					if q.dot(face) > 0.0 and absf(q.dot(axe)) < 1.1 and s.pos.y < w.station.height_at(s.pos.x, s.pos.z) + 2.0:
						perce = true
				pire = maxf(pire, saut)
				var nom := "%d km/h, %s%s" % [kmh, "biais" if biais else "face", ", en l'air" if haut else ""]
				check(not perce, "panneau traversé : " + nom)
				check(s.vel.length() < avant + 6.0, "éjection : " + nom)
	check(pire < 1.2, "le choc déplace de %.1f m d'un coup" % pire)


## Chaque triangle du dessus du module doit coller à la hauteur lue par la glisse.
func _image(site: Dictionary) -> void:
	for m: Dictionary in site.modules:
		if m.genre in ["rail", "box"]:
			continue
		var tris := ((m.vue as MeshInstance3D).mesh as ArrayMesh).get_faces()
		var pire := 0.0
		for i in range(0, tris.size(), 3):
			if minf(tris[i].distance_to(tris[i + 1]), minf(tris[i + 1].distance_to(tris[i + 2]), tris[i + 2].distance_to(tris[i]))) < 0.1:
				continue                  # un piquet
			var q: Vector3 = (tris[i] + tris[i + 1] + tris[i + 2]) / 3.0 + m.p
			var h := w.parc.hauteur(q.x, q.z)
			var haut := q.y - w.station.height_at(q.x, q.z)
			if h > 0.15 and haut > 0.0 and absf((Vector2(q.x, q.z) - (m.o as Vector2)).cross(m.cap)) < float(m.large) + (100.0 if m.genre == "pipe" else 0.0):
				pire = maxf(pire, absf(haut - h))
		check(pire < 0.15, "%s %s : image à %.2f m de la physique" % [m.genre, m.taille, pire])


func _skieur(q: Vector2, cap: Vector2, v: float) -> Skier:
	var s := Skier.new()
	s.station = w.station
	s.snow = w.snow
	s.solids = w.solids
	s.props = w.props
	s.parc = w.parc
	s.place(q.x, q.y, Vector3(cap.x, 0, cap.y))
	s.vel = Vector3(cap.x, 0, cap.y) * v
	return s


func _tenir(s: Skier, c: Skier.Controls, o: Vector2, cap: Vector2) -> void:
	var r := Vector2(-cap.y, cap.x)
	var e := (Vector2(s.pos.x, s.pos.z) - o).dot(r)
	var vise := atan2(-cap.x, -cap.y) + clampf(e * 0.06, -0.35, 0.35)
	c.steer = clampf(-wrapf(vise - s.yaw, -PI, PI) * 2.5, -1.0, 1.0)


func _descente(site: Dictionary, pousse: bool) -> void:
	var s := _skieur(site.depart, site.cap, 3.0)
	# W tenu depuis l'élan lance un frontflip : ici on veut des sauts droits.
	s.figure_air.garde_vitesse = true
	var c := Skier.Controls.new()
	var etat := {"chute": 0, "choc": 0.0}
	s.landed.connect(func(choc: float, _air: float, _vrille: float) -> void: etat.choc = choc)
	s.crashed.connect(func(r: String) -> void:
		etat.chute += 1
		print("    CHUTE : %s, à %.1f m du départ, axe %.1f, %.1f m/s, en l'air %s" % [r, (Vector2(s.pos.x, s.pos.z) - (site.depart as Vector2)).dot(site.cap), (site.cap as Vector2).cross(Vector2(s.pos.x, s.pos.z) - (site.depart as Vector2)), s.vel.length(), s.airborne]))
	var faits := {}
	var vol := {}
	var t := 0.0
	var arret := 0.0
	while t < 60.0:
		var a := (Vector2(s.pos.x, s.pos.z) - (site.depart as Vector2)).dot(site.cap)
		if a > float(site.long):
			break
		c.tuck = 1.0 if pousse else 0.0
		_tenir(s, c, site.depart, site.cap)
		# Direction tenue sur la lèvre = vrille : on la lâche pour sauter droit.
		for m: Dictionary in site.modules:
			var d := (Vector2(s.pos.x, s.pos.z) - (m.o as Vector2)).dot(m.cap)
			if m.genre == "tremplin" and (s.airborne or (d > -5.0 and d < 1.0)):
				c.steer = 0.0
		var au_sol: bool = not s.airborne
		var vite := s.vel.length()
		var avant := s.pos
		s.step(1.0 / 120.0, c)
		t += 1.0 / 120.0
		if not s.airborne and au_sol and vite - s.vel.length() > 1.5:
			arret = maxf(arret, vite - s.vel.length())
		if au_sol and s.airborne:
			var m := w.parc.levre(avant)
			if m:
				vol = {"m": m, "v": vite, "t": t, "y": s.pos.y, "haut": 0.0}
		if vol and s.airborne:
			vol.haut = maxf(vol.haut, s.pos.y - w.station.height_at(s.pos.x, s.pos.z))
		if vol and not s.airborne and not au_sol:
			var m: Dictionary = vol.m
			var ou := (Vector2(s.pos.x, s.pos.z) - (m.o as Vector2)).dot(m.cap)
			faits[m.p] = true
			var juste := ou > float(m.genou) - 1.5 and ou < float(m.long) + 2.0
			print("    %s %s : %.1f m/s (prévu %.1f), %.2f s en l'air, %.1f m de haut, retombe à %.1f (réception %.1f à %.1f), choc %.1f%s" % ["schuss" if pousse else "debout", m.taille, vol.v, m.allure, t - vol.t, vol.haut, ou, m.genou, m.long, etat.choc, "" if juste else "  À CÔTÉ"])
			check(juste or pousse, "%s : réception manquée" % m.taille)
			vol = {}
	for m: Dictionary in site.modules:
		if m.genre == "tremplin":
			check(faits.has(m.p), "%s non sauté (%s)" % [m.taille, pousse])
	check(etat.chute == 0, "%d chute(s) (%s)" % [etat.chute, pousse])
	check(arret == 0.0, "arrêt net de %.1f m/s" % arret)
	check(t < 60.0, "ligne non finie")


func _rails(site: Dictionary) -> void:
	for m: Dictionary in site.modules:
		if m.genre in ["tremplin", "pipe"]:
			continue
		var s := _skieur(m.o - m.cap * 3.0, m.cap, 7.0)
		var c := Skier.Controls.new()
		var etat := {"chute": 0, "par": ""}
		s.crashed.connect(func(r: String) -> void:
			etat.chute += 1
			etat.par = r)
		var dessus := 0.0
		var t := 0.0
		while t < 8.0 and (Vector2(s.pos.x, s.pos.z) - (m.o as Vector2)).dot(m.cap) < float(m.long) + 6.0:
			_tenir(s, c, m.o, m.cap)
			s.step(1.0 / 120.0, c)
			t += 1.0 / 120.0
			if w.parc.hauteur(s.pos.x, s.pos.z, s.pos.y) > 0.4 and not s.airborne:
				dessus += s.vel.length() / 120.0
		check(etat.chute == 0 and t < 8.0, "%s : chute ou arrêt (%s) à %.1f s, %.1f m/s" % [m.genre, etat.par, t, s.vel.length()])
		if m.genre != "bosses":
			check(dessus > (float(m.long) - Parc.RAIL_ENTREE) * 0.65, "%s : %.1f m de glisse sur %.1f" % [m.genre, dessus, float(m.long) - Parc.RAIL_ENTREE])


func _pipe(site: Dictionary) -> void:
	for m: Dictionary in site.modules:
		if m.genre != "pipe":
			continue
		var r := Vector2(-m.cap.y, m.cap.x)
		var pris := 0
		for i in 26:                       # de quoi s'arrêter après la sortie
			for x: float in [-6.0, -3.0, 0.0, 3.0, 6.0]:
				var q: Vector2 = m.o + m.cap * (float(m.long) + i * 2.0) + r * x
				pris += int(w.solids.blocks(w.station.ground(q.x, q.y) + Vector3.UP, 0.5))
				for a: Vector3 in w.station.solids_near(q.x, q.y):
					pris += int(Vector2(a.x, a.y).distance_to(q) < a.z + 0.5)
		check(pris == 0, "pipe : sortie encombrée sur 50 m (%d)" % pris)
		var s := _skieur(m.o + m.cap * 14.0, (m.cap * 0.55 + r).normalized(), 11.0)
		var c := Skier.Controls.new()
		var etat := {"chute": 0, "par": ""}
		s.crashed.connect(func(r: String) -> void:
			etat.chute += 1
			etat.par = r)
		var haut := 0.0
		var fin := 99.0
		var t := 0.0
		var parti := false
		while t < 5.0:
			s.step(1.0 / 120.0, c)
			t += 1.0 / 120.0
			if s.airborne and (parti or s.pos.y - w.station.height_at(s.pos.x, s.pos.z) > 1.5):
				parti = true
				haut = maxf(haut, s.pos.y - w.station.height_at(s.pos.x, s.pos.z))
			elif parti:
				fin = (Vector2(s.pos.x, s.pos.z) - (m.o as Vector2)).dot(r)
				break
		print("    pipe : monte à %.1f m, retombe à %.1f m de l'axe, chutes %d" % [haut, fin, etat.chute])
		check(haut > 3.0 and absf(fin) < 7.0, "pipe : envol ou retombée")
