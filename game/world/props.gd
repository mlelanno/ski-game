class_name Props
extends Node3D
## Petits objets : balises de piste, panneaux, lieux, bonshommes de neige, animaux, portes, tremplins.

const WOOD := Color("a56f4c")
const SNOW := Color(0.97, 0.98, 1.0)
const POI_ICON := {"sommet": "Sommet", "refuge": "Refuge", "restaurant": "Restaurant", "panorama": "Panorama",
	"cascade": "Cascade", "glacier": "Glacier", "chapelle": "Chapelle"}
const RAMP_LEN := 8.0
const RAMP_WIDTH := 5.0
const RAMP_HEIGHT := 1.5

var station: StationData
var font: Font = UiKit.font(900)
var snowmen: Array[Node3D] = []
var animals: Array[Dictionary] = []      ## {node, kind, home, target}
var gates: Array = []                     ## par slalom : Array[MeshInstance3D]
var ramps: Array[Dictionary] = []         ## {pos, dir}


func setup(data: StationData) -> void:
	station = data
	for i in (data.doc.pistes as Array).size():
		_piste(data.doc.pistes[i])
	for p: Dictionary in data.doc.poi:
		_poi(p)
	for i in (data.doc.secrets as Array).size():
		snowmen.append(_snowman(data.doc.secrets[i], i))
	for i in (data.doc.fauna as Array).size():
		_herd(data.doc.fauna[i], i)
	for s: Dictionary in data.doc.slaloms:
		_slalom(s)
	for r: Array in data.doc.kickers:
		_ramp(r)


func label(text: String, pos: Vector3, size := 80, color := Color.WHITE, outline := Color("24324a"), reach := 240.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = size
	l.outline_size = 20
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.modulate = color
	l.outline_modulate = outline
	l.pixel_size = 0.010
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos
	l.visibility_range_end = reach
	l.visibility_range_begin = 9.0
	add_child(l)
	return l


func _place(kit: MeshKit, reach: float, pos := Vector3.ZERO, yaw := 0.0) -> MeshInstance3D:
	var n := MeshKit.instance(kit.mesh())
	n.position = pos
	n.rotation.y = yaw
	n.visibility_range_end = reach
	add_child(n)
	return n


func _piste(p: Dictionary) -> void:
	var color: Color = StationData.DIFF_COLORS[p.difficulty]
	var width := {"verte": 15.0, "bleue": 16.0, "rouge": 17.0, "noire": 15.0, "inconnue": 16.0}.get(p.difficulty, 0.0) as float
	if width > 0.0 and p.tracked:
		var spots: Array[Transform3D] = []
		var box := AABB()
		for line: Array in p.lines:
			var walked := 30.0
			for i in line.size() - 1:
				var a := Vector2(line[i][0], line[i][1])
				var b := Vector2(line[i + 1][0], line[i + 1][1])
				var d := b - a
				var n := Vector2(-d.y, d.x).normalized()
				while walked < d.length():
					var c := a + d.normalized() * walked
					for side: float in [-1.0, 1.0]:
						var q := c + n * side * (width + 0.8)
						# Une balise au milieu d'une autre piste gênerait : on la saute.
						if station.piste_distance(q.x, q.y) < 2.5:
							var g := station.ground(q.x, q.y)
							spots.append(Transform3D(Basis.IDENTITY, g))
							box = AABB(g, Vector3.ZERO) if box.size == Vector3.ZERO and spots.size() == 1 else box.expand(g)
					walked += 60.0
				walked -= d.length()
		if not spots.is_empty():
			var node := MeshKit.multi(_pole_mesh(p.difficulty), spots)
			node.custom_aabb = box.grow(4.0)
			node.visibility_range_end = 700.0 + box.size.length() * 0.5
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
	if p.tracked:
		var s: Array = p.lines[0][0]
		var t: Array = p.lines[0][1]
		var dir := Vector2(float(t[0]) - float(s[0]), float(t[1]) - float(s[1])).normalized()
		var side_pos := Vector2(s[0], s[1]) + dir * 12.0 + Vector2(-dir.y, dir.x) * (maxf(width, 7.0) - 3.0)
		var g := station.ground(side_pos.x, side_pos.y)
		var k := MeshKit.new()
		k.at(Vector3(-1.1, 1.2, 0), Vector3(0.16, 2.8, 0.16), WOOD)
		k.at(Vector3(1.1, 1.2, 0), Vector3(0.16, 2.8, 0.16), WOOD)
		k.at(Vector3(0, 2.1, 0.1), Vector3(3.0, 0.95, 0.14), color, SNOW)
		_place(k, 500.0, g, atan2(-dir.x, -dir.y))
		label(p.name, g + Vector3(0, 3.7, 0), 88, Color.WHITE, color.darkened(0.35), 230.0)


var _poles := {}

func _pole_mesh(diff: String) -> ArrayMesh:
	if not _poles.has(diff):
		var k := MeshKit.new()
		var color: Color = StationData.DIFF_COLORS[diff]
		k.at(Vector3(0, 0.8, 0), Vector3(0.09, 2.0, 0.09), color)
		k.at(Vector3(0, 1.85, 0), Vector3(0.12, 0.3, 0.12), Color("ff9b4a"))
		k.at(Vector3(0, 1.5, 0), Vector3(0.46, 0.46, 0.07), color)
		_poles[diff] = k.mesh()
	return _poles[diff]


func _poi(p: Dictionary) -> void:
	var g := station.ground(p.x, p.z)
	var k := MeshKit.new()
	var tint := Color("2e9e9b")
	match p.kind:
		"sommet":
			tint = Color("e8624a")
			k.cone(Vector3(0, -0.6, 0), 1.7, 0.9, 1.3, 7, Color("8d8290"), SNOW)
			k.cone(Vector3(0, 0.6, 0), 0.9, 0.35, 0.9, 6, Color("a89aa2"), SNOW)
			k.at(Vector3(0, 2.6, 0), Vector3(0.1, 3.0, 0.1), WOOD)
			k.at(Vector3(0.65, 3.7, 0), Vector3(1.2, 0.75, 0.06), tint)
		"restaurant", "refuge":
			tint = Color("f0a53c")
			for i in 3:  # terrasse : tables et parasols
				var c := Vector3(9.0 + i * 3.2, 0, 7.0 + (i % 2) * 2.5)
				c.y = station.height_at(float(p.x) + c.x, float(p.z) + c.z) - g.y
				k.at(c + Vector3(0, 0.75, 0), Vector3(1.6, 0.12, 0.9), WOOD, SNOW)
				k.at(c + Vector3(0, 1.3, 0), Vector3(0.09, 2.7, 0.09), WOOD)
				k.cone(c + Vector3(0, 2.4, 0), 1.6, 0.0, 0.7, 8, [Color("e8624a"), Color("f0a53c"), Color("3da58a")][i])
		"panorama":
			tint = Color("8a6bbf")
			k.at(Vector3(0, 0.5, 0), Vector3(2.4, 0.16, 0.7), WOOD, SNOW)
			k.at(Vector3(0, 1.0, 0.34), Vector3(2.4, 0.6, 0.12), WOOD)
			k.at(Vector3(-0.9, 0.1, 0), Vector3(0.16, 0.8, 0.6), WOOD)
			k.at(Vector3(0.9, 0.1, 0), Vector3(0.16, 0.8, 0.6), WOOD)
		"cascade":
			tint = Color("4aa8d8")
			for i in 7:
				k.cone(Vector3(i * 0.9 - 2.7, 5.0 - absf(i - 3) * 0.5, 0), 0.0, 0.5, 0.4, 5, Color("bfe6f5"))
				k.cone(Vector3(i * 0.9 - 2.7, -0.5, 0), 0.7, 0.15, 5.4 - absf(i - 3) * 0.5, 5, Color("a9dcf0"))
		"glacier":
			tint = Color("4aa8d8")
			for i in 4:
				k.cone(Vector3(cos(i * 1.6) * 2.2, -0.5, sin(i * 1.6) * 2.2), 1.1, 0.0, 2.4 + i * 0.6, 5, Color("a9dcf0"))
		"chapelle":
			tint = Color("8a6bbf")
			k.at(Vector3(5, 2.4, 5), Vector3(0.2, 5.0, 0.2), WOOD)
			k.at(Vector3(5, 3.9, 5), Vector3(1.6, 0.2, 0.2), WOOD)
	# Poteau indicateur commun
	k.at(Vector3(2.2, 1.0, 0), Vector3(0.14, 2.4, 0.14), WOOD)
	k.at(Vector3(2.6, 1.9, 0), Vector3(1.5, 0.45, 0.1), tint, SNOW)
	_place(k, 900.0, g)
	label(p.name, g + Vector3(0, 6.0, 0), 80, Color("fff8ec"), tint.darkened(0.45), 320.0)


func _snowman(s: Array, i: int) -> Node3D:
	var k := MeshKit.new()
	var scarf: Color = LiftSystem.PAINTS[i % LiftSystem.PAINTS.size()]
	k.blob(Vector3(0, 0.55, 0), Vector3(0.85, 0.8, 0.85), SNOW)
	k.blob(Vector3(0, 1.55, 0), Vector3(0.62, 0.58, 0.62), SNOW)
	k.blob(Vector3(0, 2.3, 0), Vector3(0.44, 0.42, 0.44), SNOW)
	k.cone(Vector3(0, 1.86, 0), 0.5, 0.44, 0.18, 8, scarf)
	k.at(Vector3(0.28, 1.6, 0.5), Vector3(0.2, 0.6, 0.1), scarf)
	k.box(MeshKit.between(Vector3(0, 2.3, 0.4), Vector3(0, 2.26, 0.85), 0.12), Vector3.ONE, Color("ff8a3c"))
	for x: float in [-0.15, 0.15]:
		k.at(Vector3(x, 2.42, 0.39), Vector3(0.08, 0.08, 0.08), Color("24324a"))
		k.box(MeshKit.between(Vector3(x * 3.5, 1.6, 0), Vector3(x * 8.5, 2.1, 0.1), 0.07), Vector3.ONE, WOOD)
	k.cone(Vector3(0, 2.58, 0), 0.5, 0.5, 0.08, 8, Color("24324a"))
	k.cone(Vector3(0, 2.62, 0), 0.32, 0.30, 0.5, 8, scarf.darkened(0.2))
	return _place(k, 600.0, station.ground(s[0], s[1]), float(i) * 1.7)


## Animaux low-poly paramétrés : taille, robe, bois ou cornes.
const FAUNA := {
	"bouquetin": [0.95, Color("9a7d62"), "cornes"], "chamois": [0.8, Color("7d5f4c"), "cornes_courtes"],
	"wapiti": [1.35, Color("a37b57"), "bois"], "cerf": [1.1, Color("94694a"), "bois"], "chevreuil": [0.75, Color("a87c58"), "cornes_courtes"],
	"renard": [0.5, Color("e07b3c"), "oreilles"], "lievre": [0.36, Color("f4f2f2"), "longues"], "lagopede": [0.3, Color("fafafa"), "oiseau"],
}
const FAUNA_LABELS := {"bouquetin": "un bouquetin", "chamois": "un chamois", "wapiti": "un wapiti", "cerf": "un cerf sika",
	"chevreuil": "un chevreuil", "renard": "un renard", "lievre": "un lièvre", "lagopede": "un lagopède"}


func _animal_mesh(kind: String) -> ArrayMesh:
	var def: Array = FAUNA[kind]
	var coat: Color = def[1]
	var k := MeshKit.new()
	if def[2] == "oiseau":
		k.blob(Vector3(0, 0.55, 0), Vector3(0.5, 0.45, 0.7), coat)
		k.blob(Vector3(0, 1.05, -0.5), Vector3(0.27, 0.27, 0.3), coat)
		k.at(Vector3(0, 1.02, -0.85), Vector3(0.1, 0.1, 0.2), Color("24324a"))
		k.at(Vector3(0, 0.6, 0.75), Vector3(0.4, 0.1, 0.5), Color("3a4050"))
		return k.mesh()
	k.at(Vector3(0, 1.15, 0.05), Vector3(0.58, 0.66, 1.5), coat, coat.lightened(0.08))
	for x: float in [-0.2, 0.2]:
		for z: float in [-0.52, 0.6]:
			k.at(Vector3(x, 0.4, z), Vector3(0.16, 0.95, 0.18), coat.darkened(0.25))
	k.box(MeshKit.between(Vector3(0, 1.25, -0.6), Vector3(0, 1.95, -0.98), 0.36), Vector3.ONE, coat)
	k.at(Vector3(0, 2.05, -1.15), Vector3(0.34, 0.36, 0.62), coat.lightened(0.05))
	k.at(Vector3(0, 1.98, -1.48), Vector3(0.22, 0.22, 0.2), Color("f3e6d3") if def[2] != "longues" else Color("f0c9c0"))
	for x: float in [-1.0, 1.0]:
		match def[2]:
			"cornes":
				k.box(MeshKit.between(Vector3(x * 0.1, 2.2, -1.0), Vector3(x * 0.26, 2.85, -0.7), 0.13), Vector3.ONE, Color("5d5048"))
				k.box(MeshKit.between(Vector3(x * 0.26, 2.85, -0.7), Vector3(x * 0.36, 2.75, -0.2), 0.1), Vector3.ONE, Color("5d5048"))
			"cornes_courtes":
				k.box(MeshKit.between(Vector3(x * 0.09, 2.2, -1.05), Vector3(x * 0.14, 2.6, -1.0), 0.07), Vector3.ONE, Color("3a3230"))
			"bois":
				k.box(MeshKit.between(Vector3(x * 0.1, 2.2, -1.0), Vector3(x * 0.55, 2.9, -0.8), 0.09), Vector3.ONE, Color("c9a880"))
				k.box(MeshKit.between(Vector3(x * 0.55, 2.9, -0.8), Vector3(x * 0.45, 3.4, -1.0), 0.07), Vector3.ONE, Color("c9a880"))
				k.box(MeshKit.between(Vector3(x * 0.42, 2.7, -0.86), Vector3(x * 0.75, 3.1, -1.15), 0.07), Vector3.ONE, Color("c9a880"))
			"oreilles":
				k.cone(Vector3(x * 0.13, 2.18, -1.0), 0.12, 0.0, 0.32, 4, coat.darkened(0.3))
			"longues":
				k.at(Vector3(x * 0.1, 2.6, -1.0), Vector3(0.13, 0.95, 0.1), coat, Color("3a4050"))
	if def[2] == "oreilles":
		k.box(MeshKit.between(Vector3(0, 1.2, 0.8), Vector3(0, 0.85, 1.75), 0.36), Vector3.ONE, coat)
		k.at(Vector3(0, 0.82, 1.85), Vector3(0.28, 0.28, 0.28), SNOW)
	return k.mesh()


func _herd(spot: Array, i: int) -> void:
	var kinds: Array = station.doc.fauna_kinds
	var kind: String = kinds[i % kinds.size()]
	var m := _animal_mesh(kind)
	var size: float = FAUNA[kind][0]
	for j in (2 if kind == "renard" or kind == "lievre" else 4):
		var a := float(i * 7 + j * 5)
		var p := Vector2(spot[0], spot[1]) + Vector2(cos(a), sin(a)) * (2.0 + j * 2.2)
		var n := MeshKit.instance(m)
		n.scale = Vector3.ONE * size
		n.position = station.ground(p.x, p.y)
		n.rotation.y = a
		n.visibility_range_end = 650.0
		add_child(n)
		animals.append({"node": n, "kind": kind, "home": p, "target": p, "wait": randf_range(1.0, 6.0), "herd": i})


func animate(delta: float, player: Vector3, t: float) -> void:
	for a in animals:
		var n: MeshInstance3D = a.node
		if n.position.distance_squared_to(player) > 400.0 * 400.0:
			continue
		var here := Vector2(n.position.x, n.position.z)
		var away := here - Vector2(player.x, player.z)
		if away.length() < 11.0:  # s'écarte tranquillement
			a.target = here + away.normalized() * 14.0
			a.wait = 5.0
		var to: Vector2 = a.target - here
		if to.length() > 0.4:
			var pace := 5.5 if away.length() < 18.0 else 0.9
			here += to.normalized() * minf(pace * delta, to.length())
			n.position = station.ground(here.x, here.y)
			n.position.y += absf(sin(t * pace * 2.4)) * 0.07 * pace * 0.4
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-to.x, -to.y), minf(delta * 5.0, 1.0))
		else:
			a.wait -= delta
			if a.wait < 0.0:
				a.wait = randf_range(3.0, 9.0)
				a.target = (a.home as Vector2) + Vector2.from_angle(randf() * TAU) * randf_range(1.0, 8.0)


func _slalom(s: Dictionary) -> void:
	var nodes: Array[MeshInstance3D] = []
	for i in (s.gates as Array).size():
		var g: Array = s.gates[i]
		var k := MeshKit.new()
		var color := Color("e8483c") if i % 2 == 0 else Color("3b7fd9")
		for x: float in [-3.0, 3.0]:
			k.at(Vector3(x, 0.9, 0), Vector3(0.09, 2.2, 0.09), color)
			k.at(Vector3(x, 1.55, 0), Vector3(0.75, 0.6, 0.05), color)
		var n := _place(k, 650.0, station.ground(g[0], g[1]), -float(g[2]) - PI / 2)
		nodes.append(n)
	gates.append(nodes)
	var st: Array = s.start
	var k2 := MeshKit.new()
	for x: float in [-5.0, 5.0]:
		k2.at(Vector3(x, 1.9, 0), Vector3(0.3, 4.6, 0.3), WOOD)
	k2.at(Vector3(0, 4.3, 0), Vector3(10.6, 1.0, 0.24), Color("ff8a4c"), SNOW)
	var g0 := station.ground(st[0], st[1])
	_place(k2, 900.0, g0, -float(st[2]) - PI / 2)
	label(s.name, g0 + Vector3(0, 6.0, 0), 96, Color.WHITE, Color("a8481c"), 350.0)


func reset_gates(index: int) -> void:
	for n: MeshInstance3D in gates[index]:
		n.scale = Vector3.ONE
		n.visible = true


func pass_gate(index: int, gate: int, ok: bool) -> void:
	var n: MeshInstance3D = gates[index][gate]
	var tw := create_tween()
	if ok:
		tw.tween_property(n, "scale", Vector3(1.15, 1.3, 1.15), 0.12)
		tw.tween_property(n, "scale", Vector3.ONE, 0.25)
	else:
		tw.tween_property(n, "scale", Vector3(1, 0.25, 1), 0.3)


func _ramp(r: Array) -> void:
	var g := station.ground(r[0], r[1])
	var dir := Vector3(cos(r[2]), 0, sin(r[2]))
	var right := dir.cross(Vector3.UP)
	ramps.append({"pos": g, "dir": dir, "right": right})
	var k := MeshKit.new()
	var steps := 6
	for i in steps:
		var a0 := float(i) / steps
		var a1 := float(i + 1) / steps
		for part in 1:
			var p: Array[Vector3] = []
			for a: float in [a0, a1]:
				for s: float in [-1.0, 1.0]:
					var q := g + dir * (a - 0.5) * RAMP_LEN + right * s * RAMP_WIDTH * 0.5
					q.y = station.height_at(q.x, q.z)
					p.append(q + Vector3(0, RAMP_HEIGHT * a * a + 0.02, 0))
			var d := Vector3(0, -RAMP_HEIGHT - 0.6, 0)
			var mid := (p[0] + p[3]) * 0.5 + d * 0.5
			k.quad_out(p[0], p[1], p[3], p[2], mid, SNOW)
			k.quad_out(p[0], p[2], p[2] + d, p[0] + d, mid, Color("cfe0f2"))
			k.quad_out(p[1], p[3], p[3] + d, p[1] + d, mid, Color("cfe0f2"))
			if i == steps - 1:
				k.quad_out(p[2], p[3], p[3] + d, p[2] + d, mid, Color("b9d0ea"))
				k.quad_out(p[2] + Vector3.UP * 0.02, p[3] + Vector3.UP * 0.02, p[3] - dir * 0.35 + Vector3.UP * 0.02, p[2] - dir * 0.35 + Vector3.UP * 0.02, mid, Color("ff8a4c"))
	_place(k, 700.0)


## Surélévation due aux tremplins au point donné.
func ramp_height(x: float, z: float) -> float:
	for r in ramps:
		var dx: float = x - (r.pos as Vector3).x
		var dz: float = z - (r.pos as Vector3).z
		if absf(dx) < RAMP_LEN and absf(dz) < RAMP_LEN:
			var dir: Vector3 = r.dir
			var f := (dx * dir.x + dz * dir.z) / RAMP_LEN + 0.5
			var s := absf(dx * (r.right as Vector3).x + dz * (r.right as Vector3).z)
			if f >= 0.0 and f <= 1.0 and s < RAMP_WIDTH * 0.5:
				return RAMP_HEIGHT * f * f
	return 0.0
