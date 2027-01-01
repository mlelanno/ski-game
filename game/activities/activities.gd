class_name Activities
extends Node
## Suit la progression : pistes, remontées, lieux, bonshommes, slaloms, photos, sauts.

signal toast(title: String, text: String, color: Color, essentiel: bool)
signal progressed

const CHECK := 55.0       ## un point de passage tous les 55 m
const NEEDED := 0.8       ## 80 % des points suffisent
const CATEGORIES := {
	"pistes": "Pistes descendues", "remontees": "Remontées empruntées", "lieux": "Lieux découverts",
	"bonshommes": "Bonshommes de neige", "slaloms": "Slaloms terminés", "photos": "Animaux photographiés",
}
const DECOUVERTES := {
	"sommet": "Sommet découvert", "refuge": "Refuge découvert", "restaurant": "Restaurant découvert", "panorama": "Panorama découvert",
	"cascade": "Cascade découverte", "glacier": "Glacier découvert", "chapelle": "Chapelle découverte",
}

var station: StationData
var props: Props
var runs: Array[Dictionary] = []        ## {key, name, difficulty, points, seen, count}
var current_run := {}
var slalom := -1
var slalom_gate := 0
var slalom_ok := 0
var _grid := {}                          ## Vector2i(64 m) -> Array[[run, index]]
var _tick := 0.0
var _last_slalom_exit := 0.0
var repere := Repere.new()
var objectifs := Objectifs.new()
var objets := Objets.new()
var legendes := Legendes.new()
var secours := Secours.new()
var solids: Solids                       ## registre des murs, donné par World
var sky: SkyCycle
var _pas := 0.0


func setup(data: StationData, p: Props) -> void:
	station = data
	props = p
	add_child(repere)
	add_child(objets)
	objets.solids = solids
	add_child(legendes)
	legendes.setup(data, sky)
	legendes.vue.connect(func(f: Dictionary) -> void:
		toast.emit(f.nom, "En souvenir. Suis sa trace." if f.get("memoire", false) else "Suis sa trace ou prends une photo.", UiKit.ACCENT, false)
		Sfx.play("secret"))
	legendes.croisee.connect(func(f: Dictionary) -> void:
		toast.emit("Dans la collection", f.nom, UiKit.TEAL, false)
		Sfx.play("chime")
		progressed.emit())
	add_child(secours)
	secours.setup(data, sky, solids)
	secours.annonce.connect(func(t: String, d: String, c: Color) -> void: toast.emit(t, d, c, true))
	secours.sauve.connect(func(_exercice: bool, minutes: float) -> void:
		if minutes <= Secours.BUT:
			objectifs.ajoute("dva", 1.0)
		progressed.emit())
	var used := {}
	for r: Dictionary in data.doc.pistes:
		if not r.tracked:
			continue
		var key: String = r.name
		if used.has(key):
			used[key] += 1
			key = "%s (%d)" % [key, used[key]]
		else:
			used[key] = 1
		var run := {"key": key, "name": r.name, "difficulty": r.difficulty, "points": [], "seen": {}, "info": r}
		var walked := CHECK * 0.5
		var line: Array = r.lines[0]
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			var length := a.distance_to(b)
			while walked < length:
				var q := a.lerp(b, walked / length)
				var cell := Vector2i(floori(q.x / 64.0), floori(q.y / 64.0))
				if not _grid.has(cell):
					_grid[cell] = []
				_grid[cell].append([run, run.points.size(), q])
				run.points.append(q)
				walked += CHECK
			walked -= length
		runs.append(run)
	add_child(objectifs)
	objectifs.setup(self)
	objectifs.fini.connect(func(o: Dictionary) -> void:
		toast.emit("Objectif atteint", o.titre, UiKit.TEAL, true)
		Sfx.play("chime")
		progressed.emit())


func total(category: String) -> int:
	match category:
		"pistes": return runs.size()
		"remontees": return (station.doc.lifts as Array).size()
		"lieux": return (station.doc.poi as Array).size()
		"bonshommes": return (station.doc.secrets as Array).size()
		"slaloms": return (station.doc.slaloms as Array).size()
		"photos": return (station.doc.fauna_kinds as Array).size()
	return 0


func count(category: String) -> int:
	return mini(Save.items(station.id, category).size(), total(category))


func percent() -> float:
	var sum := 0.0
	for c: String in CATEGORIES:
		sum += float(count(c)) / maxi(1, total(c))
	return sum / CATEGORIES.size() * 100.0


## Sauts, pistes, enchaînements et slaloms ne comptent qu'à ski ou en snowboard, sans engin.
static func a_ski(s: Skier) -> bool:
	return s.engin == null and s.mode == Skier.Mode.GLISSE


func update(delta: float, s: Skier, riding: bool) -> void:
	_tick -= delta
	_pas += delta
	secours.update(delta, s, riding)
	if repere.follow(station, s.pos):
		toast.emit("Repère atteint", "Pose le suivant sur le plan.", UiKit.ACCENT, false)
		Sfx.play("chime")
	if slalom >= 0:
		_slalom_step(s)
	if _tick > 0.0:
		return
	_tick = 0.15
	var p := Vector2(s.pos.x, s.pos.z)
	if not riding:
		_check_runs(p, s)
		_check_secrets(s)
		if slalom < 0 and a_ski(s) and Time.get_ticks_msec() / 1000.0 - _last_slalom_exit > 4.0:
			_check_slalom_start(p, s)
	_check_places(s)
	legendes.suivre(_pas, s)
	_pas = 0.0
	objectifs.suivre(s, riding, sky != null and sky.is_night())


func _check_runs(p: Vector2, s: Skier) -> void:
	var cell := Vector2i(floori(p.x / 64.0), floori(p.y / 64.0))
	var best := 26.0
	var nearest := {}
	for i in range(-1, 2):
		for j in range(-1, 2):
			for e: Array in _grid.get(cell + Vector2i(i, j), []):
				var d := (e[2] as Vector2).distance_to(p)
				if d < 32.0 and a_ski(s):
					var run: Dictionary = e[0]
					if not run.seen.has(e[1]):
						run.seen[e[1]] = true
						if run.seen.size() == ceili(run.points.size() * NEEDED):
							objectifs.piste_finie()
						if run.seen.size() >= ceili(run.points.size() * NEEDED) and Save.complete(station.id, "pistes", run.key):
							toast.emit("Piste descendue", run.name, StationData.DIFF_COLORS[run.difficulty], true)
							Sfx.play("chime")
							progressed.emit()
				if d < best:
					best = d
					nearest = e[0]
	if nearest.is_empty() and not current_run.is_empty() and s.on_piste:
		return  # entre deux points : on garde le nom affiché
	current_run = nearest


func _check_places(s: Skier) -> void:
	for p: Dictionary in station.doc.poi:
		if absf(float(p.x) - s.pos.x) < 45.0 and absf(float(p.z) - s.pos.z) < 45.0:
			if Save.complete(station.id, "lieux", "%s : %s" % [p.kind, p.name]):
				toast.emit(DECOUVERTES.get(p.kind, "Lieu découvert"), "%s, %d m" % [p.name, int(p.alt)], Color("2e9e9b"), false)
				Sfx.play("chime")
				progressed.emit()


func _check_secrets(s: Skier) -> void:
	var rare := objets.cherche(s.pos)
	if not rare.is_empty():
		toast.emit("Objet rare", Langue.t("%s, %d sur %d ici", [Langue.t(rare.nom), Objets.trouves(station.id), objets.poses.size()]), UiKit.TEAL, false)
		Sfx.play("secret")
		progressed.emit()
	for i in props.snowmen.size():
		var n := props.snowmen[i]
		if n.position.distance_squared_to(s.pos) < 16.0 and Save.complete(station.id, "bonshommes", str(i)):
			toast.emit("Bonhomme de neige trouvé", Langue.t("%d sur %d", [count("bonshommes"), total("bonshommes")]), Color("4aa8d8"), false)
			Sfx.play("secret")
			var tw := n.create_tween()
			tw.tween_property(n, "position:y", n.position.y + 1.2, 0.22).set_ease(Tween.EASE_OUT)
			tw.tween_property(n, "position:y", n.position.y, 0.3).set_trans(Tween.TRANS_BOUNCE)
			progressed.emit()


func _check_slalom_start(p: Vector2, s: Skier) -> void:
	for i in (station.doc.slaloms as Array).size():
		var st: Array = station.doc.slaloms[i].start
		if p.distance_to(Vector2(st[0], st[1])) < 7.0 and s.speed() > 1.0:
			slalom = i
			slalom_gate = 0
			slalom_ok = 0
			props.reset_gates(i)
			toast.emit(station.doc.slaloms[i].name, "Passe entre les piquets, à ton rythme.", Color("ff8a4c"), true)
			Sfx.play("click")
			return


func _slalom_step(s: Skier) -> void:
	var data: Dictionary = station.doc.slaloms[slalom]
	var gates: Array = data.gates
	var g: Array = gates[slalom_gate]
	var dir := Vector2(cos(g[2]), sin(g[2]))
	var off := Vector2(s.pos.x - float(g[0]), s.pos.z - float(g[1]))
	if off.length() > 160.0 or not a_ski(s):
		toast.emit("Slalom abandonné", "Tu peux repartir du portique quand tu veux.", Color("8a97a8"), true)
		_end_slalom()
		return
	if off.dot(dir) > 0.0:
		var ok := absf(off.dot(Vector2(-dir.y, dir.x))) < 3.4
		slalom_ok += int(ok)
		props.pass_gate(slalom, slalom_gate, ok)
		Sfx.play("gate" if ok else "miss")
		slalom_gate += 1
		if slalom_gate >= gates.size():
			var perfect := slalom_ok == gates.size()
			var best := int(Save.items(station.id, "slaloms").get(str(slalom), 0))
			if perfect:
				objectifs.record("slalom_net", 1.0)
			if slalom_ok * 2 >= gates.size():
				Save.complete(station.id, "slaloms", str(slalom), maxi(best, slalom_ok))
				Save.store()
				progressed.emit()
			toast.emit("Slalom parfait" if perfect else "Slalom terminé", Langue.t("%d portes sur %d", [slalom_ok, gates.size()]), Color("ff8a4c"), true)
			Sfx.play("chime")
			_end_slalom()


func _end_slalom() -> void:
	slalom = -1
	_last_slalom_exit = Time.get_ticks_msec() / 1000.0


func lift_taken(l: Lift) -> void:
	if Save.complete(station.id, "remontees", l.key()):
		progressed.emit()


## Après une photo : quels animaux sont dans le cadre ?
func photo_taken(cam: Camera3D) -> Array[String]:
	var found: Array[String] = []
	for a in props.animals:
		var n: Node3D = a.node
		var at := n.position + Vector3(0, 0.8, 0)
		if n.position.distance_to(cam.global_position) < 90.0 and cam.is_position_in_frustum(at) and not a.kind in found:
			found.append(a.kind)
	for k in found:
		if Save.complete(station.id, "photos", k):
			toast.emit("Belle rencontre", Langue.t("Tu as photographié %s.", Langue.t(Props.FAUNA_LABELS[k])), Color("8a6bbf"), false)
			progressed.emit()
	if legendes.dans_le_cadre(cam) and legendes.prendre():
		found.append(str(legendes.fiche.id))
	return found


func landed(air: float, spin: float) -> void:
	if air < 0.75:
		return
	var turns := roundi(absf(spin) / PI) * 180
	var best := float(Save.items(station.id, "records").get("saut", 0.0))
	var text := Langue.t("%.1f s en l'air, rotation %d°", [air, turns]) if turns >= 180 else Langue.t("%.1f s en l'air", air)
	if air > best + 0.05:
		Save.items(station.id, "records")["saut"] = snappedf(air, 0.01)
		toast.emit("Plus long saut ici", text, Color("e84f7a"), false)


## Point de piste le plus proche : {pos, heading, run}. Sert au bouton « revenir sur la piste ».
func nearest_run_point(p: Vector3) -> Dictionary:
	var here := Vector2(p.x, p.z)
	var best := 1e12
	var out := {}
	for r in runs:
		var pts: Array = r.points
		for i in pts.size() - 1:
			var d := here.distance_squared_to(pts[i])
			if d < best:
				best = d
				var h: Vector2 = (pts[i + 1] - pts[i]).normalized()
				out = {"pos": pts[i], "heading": Vector3(h.x, 0, h.y), "run": r}
	return out
