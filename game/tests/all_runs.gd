extends "res://tests/run_tests.gd"
## Descend toutes les pistes de toutes les stations avec le pilote de run_tests, et mesure
## la place laissée à un joueur : godot --headless --path game res://tests/all_runs.tscn [-- station,…]
## Pour chaque échec : position d'arrêt, obstacle voisin, plus large passage libre sur la piste.

const WIDTHS := [4.0, 3.0, 2.0, 1.5, 1.0, 0.45]


func _ready() -> void:
	Save.persistent = false
	Save.progress = {}
	var a := OS.get_cmdline_user_args()
	var ids := StationData.list_ids()
	if not a.is_empty():
		ids.assign(Array(a[0].split(",")))
	var only := a.slice(1)      # quelques pistes seulement : leur trajet est détaillé
	trace = not only.is_empty()
	var all := 0
	var good := 0
	var ended := 0
	for id in ids:
		var w := World.build(id)
		add_child(w)
		_hurdles = {}
		var gates := 0
		var lost := 0
		var n := 0
		var whole := 0
		var of := 0
		var skins := PackedStringArray()
		for run in w.activities.runs:
			if trace and not run.key in only:
				continue
			of += 1
			for r in w.activities.runs:   # chaque piste repart de zéro
				r.seen = {}
			Save.progress = {}
			if trace:
				print("== ", run.key)
			var ok := _descend(w, run)
			var end: bool = _next >= run.points.size() or run.points.size() < 2
			gates += run.points.size()
			lost += _missed
			if _climbs > 0:
				skins.append("%s ×%d" % [run.name, _climbs])
			if run.points.size() < 2:
				print("TROP COURTE, validée sans descente : %s | %s" % [id, run.key])
			n += int(ok)
			whole += int(end)
			if ok and end:
				continue
			if ok:
				print("PAS AU BOUT %s | %s : porte %d/%d, en (%.0f, %.0f)" % [id, run.key, _next, run.points.size(), _last.pos.x, _last.pos.z])
				continue
			var p := _last.pos
			var wall := w.village.push_out(p, 1.5) != Vector3.ZERO or w.lifts.push_out(p, 1.5) != Vector3.ZERO
			var trunk := 99.0
			for t: Vector3 in w.station.trees_near(p.x, p.z):
				trunk = minf(trunk, Vector2(p.x - t.x, p.z - t.y).length() - t.z)
			print("BLOQUÉ %s | %s | %.0f m, porte %d/%d, en (%.0f, %.0f), %.1f m/s, à %.0f m de l'axe, mur %s, tronc à %.1f m, damée %s, chutes %d" % [id, run.key,
				run.info.length_m, _next, run.points.size(), p.x, p.z, _last.speed(), _off_axis(run, p), wall, trunk, run.info.get("groomed"), _falls])
			print("  passage libre sur la piste : ", _room(w, run))
		all += of
		good += n
		ended += whole
		print("BILAN %s : %d validées, %d jusqu'au bout, sur %d ; portes manquées %d sur %d" % [id, n, whole, of, lost, gates])
		print("  avec les peaux : ", ", ".join(skins))
		w.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	print("TOTAL : %d validées, %d jusqu'au bout, sur %d" % [good, ended, all])
	get_tree().quit(0 if good == all else 1)


func _off_axis(run: Dictionary, p: Vector3) -> float:
	var best := INF
	var q := Vector2(p.x, p.z)
	var pts: Array = _line(run)
	for i in pts.size() - 1:
		best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, pts[i], pts[i + 1])))
	return best


func _line(run: Dictionary) -> Array:
	var out := [Vector2(run.info.lines[0][0][0], run.info.lines[0][0][1])]
	out.append_array(run.points)
	return out


## Cherche un chemin sans mur ni tronc du départ à la dernière porte, à moins de 15 m puis 30 m de l'axe.
func _room(w: World, run: Dictionary) -> String:
	var pts := _line(run)
	for side: float in [15.0, 30.0]:
		var near := {}
		for i in pts.size() - 1:
			var ab: Vector2 = pts[i + 1] - pts[i]
			for k in ceili(ab.length()) + 1:
				var q: Vector2 = pts[i] + ab.normalized() * minf(k, ab.length())
				var r := int(side)
				if k % 3 == 0:
					for x in range(-r, r + 1):
						for y in range(-r, r + 1):
							if x * x + y * y <= r * r:
								near[Vector2i(q.round()) + Vector2i(x, y)] = true
		for width: float in WIDTHS:
			if _path(w, near, pts, width):
				return "oui, rayon libre %.2f m à moins de %.0f m de l'axe" % [width, side]
	return "non"


func _path(w: World, near: Dictionary, pts: Array, radius: float) -> bool:
	var goal: Vector2 = pts[-1]
	var todo: Array[Vector2i] = []
	var seen := {}
	for x in range(-12, 13):
		for y in range(-12, 13):
			var c := Vector2i((pts[0] as Vector2).round()) + Vector2i(x, y)
			if near.has(c) and _open(w, c, radius):
				todo.append(c)
				seen[c] = true
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if goal.distance_to(c) < 18.0:
			return true
		for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n := c + d
			if near.has(n) and not seen.has(n):
				seen[n] = true
				if _open(w, n, radius):
					todo.append(n)
	return false


func _open(w: World, c: Vector2i, radius: float) -> bool:
	if w.village.push_out(Vector3(c.x, 0, c.y), radius) != Vector3.ZERO or w.lifts.push_out(Vector3(c.x, 0, c.y), radius) != Vector3.ZERO:
		return false
	for t: Vector3 in w.station.trees_near(c.x, c.y):
		if Vector2(c.x - t.x, c.y - t.y).length() < t.z + radius:
			return false
	return true