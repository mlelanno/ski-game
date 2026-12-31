extends "res://tests/v4_depart.gd"
## Rien ne se traverse dans un stade.
## godot --headless --fixed-fps 60 --path game res://tests/v4_chocs.tscn -- <station> tirs|peloton|couloir|images [genre|dossier]

const VITES := [30.0, 80.0, 120.0]


func _essais(a: PackedStringArray) -> void:
	match a[1]:
		"couloir": await _couloir(a[0])
		"tirs": await _tirs(_trouver(a[2] if a.size() > 2 else "slalom"))
		"peloton": await _peloton(_trouver("course"))
		"images": await _images(a[2])


## Le stade seul, sans course : on s'y promène.
func _monter(e: Dictionary) -> void:
	main.courses.lancer(e)
	await get_tree().process_frame
	if e.genre == "sauts":
		return
	main.courses.arreter(true)
	main.courses.stade.durcir()
	main.courses._reste = 1e9
	main.courses._bas = main.skier.pos


func _tirs(e: Dictionary) -> void:
	await _monter(e)
	var st := main.courses.stade
	var s := main.skier
	var par := {}
	for v in st._solides + st._bornes:
		if not par.has(v.label):
			par[v.label] = []
		par[v.label].append(v)
	print("      volumes : ", ", ".join(par.keys().map(func(n: String) -> String: return "%s %d" % [n, par[n].size()])))
	for nom: String in par:
		var faits := 0
		var rate := 0
		var bloque := 0
		var ejecte := 0
		var chutes := 0
		var bilan := {}
		var passe := []
		var liste: Array = par[nom]
		for i in mini(liste.size(), 4):
			var v: Solids.Solid = liste[i * liste.size() / mini(liste.size(), 4)]
			for kmh: float in VITES:
				for biais: float in [0.0, 70.0]:
					for cote: float in [-1.0, 1.0]:
						var n := Vector2(-sin(v.angle), cos(v.angle)) * cote
						var dir := (-n).rotated(deg_to_rad(biais))
						var but := v.center + n * (v.half.y if v.kind == Solids.Kind.BOX else v.half.x)
						var o := but - dir * 3.5
						var y := main.world.foule.sol(o.x, o.y)
						if main.world.solids.touch(Vector3(o.x, y, o.y), 0.5, 1.75) != null or not main.world.station.trees_near(o.x, o.y).is_empty():
							continue
						if y > v.top - 0.35 or main.world.foule.sol(but.x, but.y) > v.top - 0.35:      # d'ici, on passe au-dessus
							continue
						s.place(o.x, o.y, Vector3(dir.x, 0, dir.y))
						main.courses._bas = s.pos
						main.skier.fall_timer = 0.0
						s.balance = 1.0
						var pente := main.world.station.normal_at(o.x, o.y)
						var d3 := Vector3(dir.x, 0, dir.y)
						s.vel = (d3 - pente * d3.dot(pente)).normalized() * kmh / 3.6
						faits += 1
						var avant := s.pos
						var tombe := false
						var perce := false
						for t in 60:
							await get_tree().physics_frame
							tombe = tombe or s.fall_timer > 0.0
							if s.pos.y < v.top - 0.3 and _perce(v, avant, s.pos):
								perce = true
							if (s.pos - avant).length() > maxf(kmh / 3.6, 4.0) / 60.0 + 0.6 or s.vel.length() > kmh / 3.6 + 9.0:
								ejecte += 1
								break
							avant = s.pos
						if perce:
							rate += 1
							passe.append("%d km/h %d°" % [kmh, biais])
						chutes += int(tombe)
						var cas := "%d/%d" % [kmh, biais]
						var b: Array = bilan.get(cas, [0, 0])
						bilan[cas] = [b[0] + int(tombe), b[1] + 1]
						s.fall_timer = 0.0
						bloque += int(main.world.solids.touch(s.pos, 0.3, 1.0) != null)
		if faits == 0:
			print("  NON ESSAYÉ : %s, on passe au-dessus de partout" % nom)
			continue
		check(rate == 0 and bloque == 0 and ejecte == 0, "%s : %d tirs, %d traversées %s, %d coincés, %d éjections, %d chutes %s" % [nom, faits, rate, str(passe), bloque, ejecte, chutes, str(bilan)])


## Le trajet entre deux images coupe-t-il le volume ?
static func _perce(v: Solids.Solid, a: Vector3, b: Vector3) -> bool:
	for i in 9:
		var p := a.lerp(b, i / 8.0)
		if Solids._overlap(v, Vector2(p.x, p.z), 0.12) != null:
			return true
	return false


## Une course entière des rivaux ; le joueur se met en travers de leur route.
func _peloton(e: Dictionary) -> void:
	var co := main.courses
	co.lancer(e)
	var st := co.stade
	var murs := 0
	var entre := 0
	var joueur := 0
	var pire := INF
	var quoi := {}
	var fini := 0
	await _jusqua(3.0)
	var l: PackedVector2Array = e.ligne
	var t := 0.0
	var mis := false
	while t < 260.0 and fini < co.rivaux.size():
		await get_tree().process_frame
		t += 1.0 / 60.0
		if not mis and float(co.rivaux[0].d) > 60.0:     # planté au milieu, dans leur trace
			mis = true
			var q := l[1].lerp(l[2], 0.6) + (l[2] - l[1]).normalized() * 60.0
			for r in co.rivaux:
				if float(r.d) < 100.0:
					q = Vector2(r.pnj.s.pos.x, r.pnj.s.pos.z) + (l[2] - l[1]).normalized() * 30.0
			main.skier.place(q.x, q.y, e.cap.x * Vector3.RIGHT + e.cap.y * Vector3.BACK)
			co._avant = main.skier.pos
			main.controls.brake = 1.0
		fini = 0
		for i in co.rivaux.size():
			var p: Pnj = co.rivaux[i].pnj
			fini += int(float(co.rivaux[i].temps) > 0.0 and p.v < 0.5)
			for v in main.world.solids.near(p.s.pos.x, p.s.pos.z, 0.5):
				if v in st._solides and v.top > p.s.pos.y + 0.3 and Solids._overlap(v, Vector2(p.s.pos.x, p.s.pos.z), 0.15):
					murs += 1
					quoi[v.label] = int(quoi.get(v.label, 0)) + 1
			var d := Vector2(p.s.pos.x, p.s.pos.z).distance_to(Vector2(main.skier.pos.x, main.skier.pos.z))
			joueur += int(d < 0.55 and p.s.fall_timer <= 0.0)
			for j in i:
				var o: Pnj = co.rivaux[j].pnj
				d = Vector2(p.s.pos.x, p.s.pos.z).distance_to(Vector2(o.s.pos.x, o.s.pos.z))
				if p.s.fall_timer <= 0.0 and o.s.fall_timer <= 0.0:
					pire = minf(pire, d)
					entre += int(d < 0.55)
	check(fini == co.rivaux.size(), "%d rivaux sur %d arrivés et arrêtés en %.0f s" % [fini, co.rivaux.size(), t])
	check(murs == 0, "aucun rival dans un mur ni dans le public : %d %s" % [murs, str(quoi)])
	check(entre == 0, "aucun rival dans un autre : %d images, au plus près %.2f m" % [entre, pire])
	check(joueur == 0, "aucun rival dans le joueur : %d images" % joueur)


## Rien de dur là où l'on court, où l'on freine, ni où l'on apparaît, pour tous les stades de plusieurs jours.
func _couloir(nom: String) -> void:
	var co := main.courses
	var vus := {}
	for j in 6:
		co.composer(co.jour() + j)
		for e: Dictionary in co.liste().duplicate():
			if vus.has(e.id):
				continue
			vus[e.id] = true
			await _monter(e)
			var st: Stade = co.stade if co.stade else co.concours.get("stade")
			var pris := {}
			var l: PackedVector2Array = PackedVector2Array([e.depart])
			if co.PAR_PORTES.has(e.genre) or e.genre == "sauts":
				for g: Dictionary in e.portes:
					l.append(Vector2(g.p.x, g.p.z))
			else:
				l = e.ligne
			var bas := Vector2(e.arrivee.x, e.arrivee.z)
			for i in l.size() - 1:
				var n := maxi(ceili(l[i].distance_to(l[i + 1])), 1)
				for k in n:
					_toucher(st, l[i].lerp(l[i + 1], float(k) / n), 1.4, "course", pris)
			for d in range(1, 26):
				for x in range(-5, 6):
					_toucher(st, bas + (co.sortie(e) if e.portes else Vector2(e.cap)) * d + Vector2(co.sortie(e)).orthogonal() * x, 0.5, "freinage", pris)
			_toucher(st, e.depart, 0.5, "apparition", pris)
			if e.genre == "sauts":
				for d in range(-5, 30):
					for x in range(-11, 12):
						_toucher(st, e.depart + e.cap * d + (e.cap as Vector2).orthogonal() * x, 0.5, "élan", pris)
			check(pris.is_empty(), "%s, %s « %s » : couloir libre %s" % [nom, e.genre, e.lieu, str(pris)])
			co.arreter()
			await get_tree().process_frame


func _toucher(st: Stade, p: Vector2, r: float, ou: String, pris: Dictionary) -> void:
	for v in st._solides:
		if v.center.distance_to(p) < v.half.length() + r and Solids._overlap(v, p, r) != null:
			var c := "%s, %s" % [ou, v.label]
			pris[c] = int(pris.get(c, 0)) + 1
			if pris[c] == 1:
				var b: Vector2 = v.center - st._axe.c
				print("        %s à %.0f m devant le départ, %.0f m de côté" % [c, b.dot(st._axe.f), b.dot(st._axe.f.orthogonal())])


## Deux chocs image par image : la barrière en biais, le public de face.
func _images(dossier: String) -> void:
	await _monter(_trouver("slalom"))
	await wait(1.0)
	var st := main.courses.stade
	main.hud.visible = false
	for nom: String in ["Une barrière", "Le public"]:
		var l := st._solides.filter(func(v: Solids.Solid) -> bool: return v.label == nom)
		var v: Solids.Solid = l[l.size() / 4]
		var n := Vector2(-sin(v.angle), cos(v.angle))
		if n.dot(st._axe.c - v.center) < 0.0:
			n = -n
		if nom == "Le public":
			n = -n                      # par derrière, là où aucune barrière ne protège
		var dir := (-n).rotated(deg_to_rad(65.0 if nom == "Une barrière" else 0.0))
		var but := v.center + n * v.half.y
		var o := but - dir * 6.0
		main.skier.place(o.x, o.y, Vector3(dir.x, 0, dir.y))
		main.skier.vel = Vector3(dir.x, 0, dir.y) * 16.0
		var c := Vector3(but.x, main.world.station.height_at(but.x, but.y), but.y)
		var oeil := c + Vector3(n.x, 0, n.y) * 4.5 + Vector3(-n.y, 0, n.x) * 4.0
		oeil.y = maxf(c.y, main.world.station.height_at(oeil.x, oeil.z)) + 2.4
		_fixe = [oeil, c + Vector3(0, 0.9, 0)]
		var planche := Image.create_empty(4 * 640, 2 * 360, false, Image.FORMAT_RGB8)
		for i in 8:
			for k in 8:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			im.resize(640, 360, Image.INTERPOLATE_LANCZOS)
			planche.blit_rect(im, Rect2i(0, 0, 640, 360), Vector2i(i % 4 * 640, i / 4 * 360))
		planche.save_png("%s/choc_%s.png" % [dossier, "barriere" if nom == "Une barrière" else "public"])
		main.skier.fall_timer = 0.0
