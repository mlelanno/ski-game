extends Node
## Le vrai skieur lancé droit sur un échantillon de chaque type d'objet, à 5, 40 et 100 km/h.
## godot --headless --path game res://tests/audit_skieur.tscn -- <station> <cibles.json> <sortie.json>
## cibles.json (audit_monde.py) : nom -> exemplaires -> points [x, y, z] visibles à hauteur de skieur.
## « Traversé » : le centre du skieur passe à moins de 20 cm d'une surface visible.

const ALLURES := [5.0, 40.0, 100.0]
const PRES := 0.2

var w: World
var s: Skier
var chute := ""


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(a[1])) if FileAccess.get_file_as_string(a[1]) else null
	if not lu is Dictionary:
		print("cibles illisibles : lancer d'abord l'étape monde (%s)" % a[1])
		get_tree().quit(1)
		return
	var cibles: Dictionary = lu
	w = World.build(a[0])
	add_child(w)
	while not w.is_node_ready():
		await get_tree().process_frame
	s = Skier.new()
	s.setup(w.station, w.snow, w.sky)
	s.village = w.village
	s.lifts = w.lifts
	s.props = w.props
	s.water = w.water
	s.solids = w.solids
	s.crashed.connect(func(r: String) -> void: chute = r)
	var bilan := {}
	for nom: String in cibles:
		var b := {"essais": 0, "sans_accès": 0, "passe": [0, 0, 0], "essais_par_allure": [0, 0, 0], "exemples": []}
		for nuage: Array in cibles[nom]:
			var depart := _depart(nuage)
			if depart.is_empty():
				b.sans_accès += 1
				continue
			b.essais += 1
			for i in ALLURES.size():
				b.essais_par_allure[i] += 1
				if _traverse(nuage, depart[0], depart[1], ALLURES[i] / 3.6):
					b.passe[i] += 1
					if b.exemples.size() < 6:
						b.exemples.append([ALLURES[i], depart[1].x, depart[1].y, depart[1].z])
		bilan[nom] = b
		print("%s : traversé %s sur %d (sans accès %d)" % [nom, b.passe, b.essais, b.sans_accès])
	FileAccess.open(a[2], FileAccess.WRITE).store_string(JSON.stringify(bilan))
	get_tree().quit()


func _libre(p: Vector3) -> bool:
	return (w.village.push_out(p, 0.6) == Vector3.ZERO and w.lifts.push_out(p, 0.6) == Vector3.ZERO
			and w.solids.touch(p, 0.6) == null
			and not w.station.trees_near(p.x, p.z).any(func(t: Vector3) -> bool: return Vector2(t.x - p.x, t.y - p.z).length() < t.z + 0.6))


## [direction, point visé] : une approche de trois mètres sans autre obstacle, ou vide.
func _depart(nuage: Array) -> Array:
	var c := Vector3.ZERO
	for q: Array in nuage:
		c += Vector3(q[0], q[1], q[2]) / nuage.size()
	for i in 16:
		var d := Vector3(cos(TAU * i / 16.0), 0, sin(TAU * i / 16.0))
		var but := c
		var loin := -INF
		for q: Array in nuage:      # le point le plus proche de l'arrivant
			var v := Vector3(q[0], q[1], q[2])
			if (v - c).dot(-d) > loin:
				loin = (v - c).dot(-d)
				but = v
		var bon := true
		for k in range(2, 7):
			var p := but - d * k * 0.75
			p.y = w.station.height_at(p.x, p.z)
			if not _libre(p) or absf(p.y + 0.9 - but.y) > 0.8 + k * 0.4:
				bon = false
				break
		if bon:
			return [d, but]
	return []


func _traverse(nuage: Array, d: Vector3, but: Vector3, v: float) -> bool:
	var de := but - d * (3.0 + v * 0.05)
	s.place(de.x, de.z, d)
	s.fall_timer = 0.0
	s.balance = 1.0
	s.vel = d * v
	chute = ""
	var c := Skier.Controls.new()
	var avant := s.pos
	var temps := 0.0
	while temps < 6.0 / v + 1.0:
		var allure := Vector2(s.vel.x, s.vel.z).length()
		if temps > 0.0 and (chute != "" or absf(allure - v) > 0.12 * v + 0.35 or Vector2(s.vel.x, s.vel.z).dot(Vector2(d.x, d.z)) < 0.8 * allure):
			return false            # heurté, dévié ou tombé avant la surface
		s.vel = Vector3(d.x * v, s.vel.y, d.z * v)
		s.yaw = atan2(-d.x, -d.z)
		s.step(Tuning.STEP, c)
		temps += Tuning.STEP
		for q: Array in nuage:
			var p := Vector3(q[0], q[1], q[2])
			if absf(p.y - s.pos.y - 0.9) < 0.7 and _ecart(Vector2(avant.x, avant.z), Vector2(s.pos.x, s.pos.z), Vector2(p.x, p.z)) < PRES:
				return true
		avant = s.pos
		if (s.pos - but).dot(d) > 3.0:
			return false
	return false


func _ecart(a: Vector2, b: Vector2, p: Vector2) -> float:
	return Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)