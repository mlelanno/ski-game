extends "res://tests/camera_tests.gd"
## Première image de tous les départs possibles (piste, remontée, lieu, retour sur la piste) :
## caméra hors des murs et vue dégagée. Second argument « avant » : ancien placement, pour comparer.

func _station(id: String) -> void:
	var before := OS.get_cmdline_user_args().size() > 1
	var w := World.build(id)
	add_child(w)
	var s := Skier.new()
	s.setup(w.station, w.snow, w.sky)
	s.village = w.village
	s.lifts = w.lifts
	s.props = w.props
	s.water = w.get("water")
	s.solids = w.solids
	var cam := ChaseCamera.new()
	add_child(cam)
	cam.setup(w.station)
	cam.village = w.village
	cam.lifts = w.lifts
	cam.solids = w.solids
	cam.skier = s
	var bad := {"caméra dans un mur": 0, "skieur dans un mur": 0, "skieur caché": 0, "vue bouchée": 0, "vue à la verticale": 0}
	var shown := 0
	var moved := 0.0
	var worst := 0
	var all := _departures(w)
	for d: Array in all:
		var p: Vector3 = d[1]
		var h: Vector3 = d[2]
		if h == Vector3.ZERO:
			var n := w.station.normal_at(p.x, p.z, 8.0)
			h = Vector3(n.x, 0, n.z).normalized()
		var t0 := Time.get_ticks_usec()
		if before:
			s.place(p.x, p.z, h)
			for i in 6:
				var push := w.village.push_out(s.pos, 1.5)
				if push == Vector3.ZERO:
					break
				s.place(s.pos.x + push.x, s.pos.z + push.z, h)
		else:
			var q := cam.clear_spot(p, h)
			s.place(q.x, q.z, h)
		worst = maxi(worst, Time.get_ticks_usec() - t0)
		moved = maxf(moved, Vector2(s.pos.x - p.x, s.pos.z - p.z).length())
		for view in 3:
			cam.preset = view
			cam.snap(s.pos, s.yaw)
			var at := cam.global_position
			var why := ""
			if _solid(w, at, 0.12):
				why = "caméra dans un mur"
			elif w.village.push_out(s.pos, 0.4) != Vector3.ZERO or w.lifts.blocks(s.pos + Vector3.UP, 0.2):
				why = "skieur dans un mur"
			elif _reach(w, at, s.pos + Vector3(0, 1.2, 0)) < 0.98:
				why = "skieur caché"
			elif _stuffed(w, cam) > 0.5:
				why = "vue bouchée"
			elif view < 2 and cam.global_basis.z.y > 0.85:
				why = "vue à la verticale"
			if why != "":
				bad[why] += 1
				shown += 1
				if shown <= 40:
					print("  %s : %s, vue %d, en (%.0f, %.0f) ; recul %.2f, tourne %.2f, monte %.2f, à %.1f m, gêne %.1f, posé à %.0f m" % [d[0], why, view, s.pos.x, s.pos.z,
							cam._reach, cam._swing.x, cam._raise.x, at.distance_to(s.pos), cam._crowding(s.pos, h, s.pos.y), Vector2(s.pos.x - p.x, s.pos.z - p.z).length()])
	print("%s : %d départs, 3 vues : %s ; déplacement maximal %.0f m, %.1f ms au pire" % [id, all.size(), bad, moved, worst / 1000.0])
	for k: String in bad:
		check(bad[k] == 0, "%s : %s au départ (%d)" % [id, k, bad[k]])
	cam.free()
	remove_child(w)
	w.free()


func _solid(w: World, p: Vector3, r: float) -> bool:
	var over := 0.9 if p.y > w.station.height_at(p.x, p.z) + 2.6 else 0.0   # débord des toits
	return w.village.blocks(p, r + over) or w.lifts.blocks(p, r) or w.solids.blocks(p, r)


## Part du trajet sans mur, 0..1.
func _reach(w: World, a: Vector3, b: Vector3) -> float:
	var n := ceili(a.distance_to(b) / 0.25)
	for i in n + 1:
		if _solid(w, a.lerp(b, float(i) / n), 0.0):
			return float(i) / n
	return 1.0


## Part de l'image occupée par un mur ou un sol à moins de 5 m de la caméra.
func _stuffed(w: World, cam: Camera3D) -> float:
	var hit := 0
	var up := tan(deg_to_rad(cam.fov * 0.5))
	for x in range(-4, 5):
		for y in range(-2, 3):
			var ray := (cam.global_basis * Vector3(x / 4.5 * up * 16.0 / 9.0, y / 2.5 * up, -1)).normalized()
			var free_ := _reach(w, cam.global_position, cam.global_position + ray * 5.0)
			var low := cam.global_position + ray * 1.5
			hit += int(free_ < 1.0 or low.y < w.station.height_at(low.x, low.z))
	return hit / 45.0


## [nom, position, direction] de tout ce que le jeu propose comme départ.
func _departures(w: World) -> Array:
	var out := [["Départ", w.spawn(), w.spawn_heading()]]
	var full := Vector2i.ZERO                  # le cœur du village, comme la vue « village » de shots.gd
	for c: Vector2i in w.village._cells:
		if not w.village._cells.has(full) or w.village._cells[c].size() > w.village._cells[full].size():
			full = c
	var mid := Vector3(full.x * 64.0 + 32.0, 0, full.y * 64.0 + 32.0)
	out.append(["Cœur du village", mid, -mid.normalized()])
	for r: Dictionary in w.activities.runs:
		var line: Array = r.info.lines[0]
		var a := Vector3(line[0][0], 0, line[0][1])
		out.append(["Piste " + str(r.name), a, (Vector3(line[1][0], 0, line[1][1]) - a).normalized()])
		var pts: Array = r.points
		for i in range(0, pts.size() - 1, 4):
			var h: Vector2 = (pts[i + 1] - pts[i]).normalized()
			out.append(["Retour sur " + str(r.name), Vector3(pts[i].x, 0, pts[i].y), Vector3(h.x, 0, h.y)])
	for l: Lift in w.lifts.lifts:
		for side: float in [-1.0, 1.0]:
			var f := -l.at(l.length if side > 0.0 else 0.0, side).basis.z
			var p := l.top if side > 0.0 else l.bottom
			out.append(["Arrivée " + l.title(), p + f * ((24.0 if l.kind == "telepherique" else 18.0) if l.aerial() else 6.0), f])
			var a := l.supports[-1 if side > 0.0 else 0]   # choisie sur le plan
			var q := l.supports[-2 if side > 0.0 else 1]
			var away := Vector3(a.x - q.x, 0, a.z - q.z).normalized()
			out.append(["Plan " + l.title(), a + away * (12.0 if side > 0.0 else 7.0), away * side])
	for p: Dictionary in w.station.doc.poi:
		out.append(["Lieu " + str(p.name), Vector3(p.x + 6.0, 0, p.z + 6.0), Vector3.ZERO])
	return out
