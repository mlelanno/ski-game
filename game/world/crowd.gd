class_name Crowd
extends Node3D
## Autres skieurs : ils descendent les pistes voisines en enchaînant les virages.

const COUNT := 26
const NEAR := 420.0

var station: StationData
var _lines: Array[Dictionary] = []
var _people: Array[Dictionary] = []


func setup(data: StationData) -> void:
	station = data
	for p: Dictionary in data.doc.pistes:
		if not p.tracked or p.difficulty == "itineraire":
			continue
		for line: Array in p.lines:
			var pts := PackedVector2Array()
			for q: Array in line:
				pts.append(Vector2(q[0], q[1]))
			var length := 0.0
			for i in pts.size() - 1:
				length += pts[i].distance_to(pts[i + 1])
			if length > 200.0:
				_lines.append({"pts": pts, "length": length, "mid": pts[pts.size() / 2]})
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in COUNT:
		var node := MeshKit.instance(_mesh(SkierModel.OUTFITS[i % SkierModel.OUTFITS.size()], i % 4 == 0))
		node.visible = false
		node.visibility_range_end = 700.0
		add_child(node)
		_people.append({"node": node, "line": null, "d": 0.0, "speed": rng.randf_range(5.5, 11.0), "phase": rng.randf() * TAU, "wide": rng.randf_range(4.0, 9.0)})


func _mesh(o: Dictionary, board: bool) -> ArrayMesh:
	var k := MeshKit.new()
	for s: float in [-1.0, 1.0]:
		if not board:
			k.at(Vector3(s * 0.15, 0.03, 0), Vector3(0.11, 0.05, 1.7), o.skis)
		k.box(MeshKit.between(Vector3(s * 0.15, 0.1, 0), Vector3(s * 0.13, 0.42, -0.14), 0.17), Vector3.ONE, o.pants)
		k.box(MeshKit.between(Vector3(s * 0.13, 0.42, -0.14), Vector3(s * 0.1, 0.78, 0.08), 0.18), Vector3.ONE, o.pants)
		k.box(MeshKit.between(Vector3(s * 0.26, 1.15, -0.02), Vector3(s * 0.42, 0.92, -0.34), 0.13), Vector3.ONE, o.coat)
		if not board:
			k.box(MeshKit.between(Vector3(s * 0.42, 0.95, -0.34), Vector3(s * 0.5, 0.1, 0.3), 0.03), Vector3.ONE, Color("e8edf5"))
	if board:
		k.at(Vector3(0, 0.04, 0), Vector3(0.27, 0.05, 1.5), o.skis)
	k.box(MeshKit.between(Vector3(0, 0.76, 0.08), Vector3(0, 1.32, -0.1), 0.42), Vector3.ONE, o.coat)
	k.blob(Vector3(0, 1.52, -0.14), Vector3(0.22, 0.24, 0.22), SkierModel.SKIN, o.hat)
	k.at(Vector3(0, 1.55, -0.33), Vector3(0.32, 0.12, 0.08), Color("24324a"))
	return k.mesh()


func _sample(line: Dictionary, d: float) -> Array:
	var pts: PackedVector2Array = line.pts
	for i in pts.size() - 1:
		var seg := pts[i].distance_to(pts[i + 1])
		if d <= seg or i == pts.size() - 2:
			return [pts[i].lerp(pts[i + 1], clampf(d / maxf(seg, 0.01), 0.0, 1.0)), (pts[i + 1] - pts[i]).normalized()]
		d -= seg
	return [pts[0], Vector2.RIGHT]


func advance(delta: float, player: Vector3) -> void:
	var here := Vector2(player.x, player.z)
	for p in _people:
		var node: MeshInstance3D = p.node
		if p.line == null:
			if randf() < delta * 1.5:
				_spawn(p, here)
			continue
		p.d += p.speed * delta
		p.phase += delta * 0.95
		var s := _sample(p.line, p.d)
		var c: Vector2 = s[0]
		if p.d >= float(p.line.length) - 3.0 or c.distance_to(here) > NEAR * 1.7:
			p.line = null
			node.visible = false
			continue
		var dir: Vector2 = s[1]
		var n := Vector2(-dir.y, dir.x)
		var q := c + n * sin(p.phase) * float(p.wide)
		var to := q - here
		if to.length() < 4.0:  # laisse passer le joueur
			q += to.normalized() * (4.0 - to.length())
		var heading := (dir * float(p.speed) + n * cos(p.phase) * float(p.wide) * 0.95).normalized()
		var up := station.normal_at(q.x, q.y, 2.0)
		var f := Vector3(heading.x, 0, heading.y)
		f = (f - up * f.dot(up)).normalized()
		var basis_ := Basis(f.cross(up), up, -f).rotated(f, -sin(p.phase) * -0.38)
		var goal := station.ground(q.x, q.y)
		node.transform = Transform3D(basis_, goal if not node.visible else node.position.lerp(goal, minf(delta * 12.0, 1.0)))
		node.position.y = station.height_at(node.position.x, node.position.z)
		node.visible = true


func _spawn(p: Dictionary, here: Vector2) -> void:
	for attempt in 8:
		var line: Dictionary = _lines.pick_random() if not _lines.is_empty() else {}
		if line.is_empty():
			return
		if (line.mid as Vector2).distance_to(here) > NEAR + float(line.length) * 0.5:
			continue
		var d := randf() * float(line.length) * 0.85
		var c: Vector2 = _sample(line, d)[0]
		var gap := c.distance_to(here)
		if gap > 45.0 and gap < NEAR:
			p.line = line
			p.d = d
			return
