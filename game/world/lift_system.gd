class_name LiftSystem
extends Node3D
## Dessine et anime les remontées ; ne met à jour que celles proches de la caméra.

const ACTIVE_RANGE := 1300.0
const METAL := Color(0.52, 0.58, 0.66)
const DARK := Color(0.23, 0.27, 0.35)
const PAINTS := [Color("e8624a"), Color("f0a53c"), Color("3d8fd1"), Color("3da58a"), Color("8a6bbf"), Color("d9577f")]

var lifts: Array[Lift] = []
var station: StationData
var _movers := {}   ## Lift -> Array[MultiMesh]
var _time := 0.0
var _solids: Array[Dictionary] = []   ## volumes des gares, pour que la caméra n'y entre pas


func setup(data: StationData) -> void:
	station = data
	var pylons := {}
	for i in (data.doc.lifts as Array).size():
		var l := Lift.create(data.doc.lifts[i], i, data)
		lifts.append(l)
		add_child(_static_parts(l))
		_add_movers(l)
	for l in lifts:
		if l.aerial() or l.kind == "teleski":
			for k in range(1, l.supports.size() - 1):
				var chunk := Vector2i(floori(l.supports[k].x / 1024.0), floori(l.supports[k].z / 1024.0))
				if not pylons.has(chunk):
					pylons[chunk] = MeshKit.new()
				_pylon(pylons[chunk], l, k)
	for kit: MeshKit in pylons.values():
		var node := MeshKit.instance(kit.mesh())
		node.visibility_range_end = 5000.0
		add_child(node)


func _pylon(kit: MeshKit, l: Lift, k: int) -> void:
	var top := l.supports[k]
	var base := station.ground(top.x, top.z) - Vector3(0, 0.6, 0)
	var dir := (l.supports[k + 1] - l.supports[k - 1])
	var right := Vector3(dir.x, 0, dir.z).normalized().cross(Vector3.UP)
	var w := float(Lift.SIDE[l.kind])
	var thick := 0.95 if l.kind == "telepherique" else (0.6 if l.aerial() else 0.3)
	if l.kind == "telepherique":  # pylône en treillis stylisé
		for s: float in [-1.0, 1.0]:
			kit.box(MeshKit.between(base + right * s * 4.5, top + right * s * 1.2, thick), Vector3.ONE, METAL)
	else:
		kit.box(MeshKit.between(base, top + Vector3(0, 0.3, 0), thick), Vector3.ONE, METAL)
	kit.box(MeshKit.between(top - right * (w + 0.5), top + right * (w + 0.5), thick * 0.7), Vector3.ONE, PAINTS[l.index % PAINTS.size()])
	kit.at(base + Vector3(0, 0.5, 0), Vector3.ONE * thick * 2.2, Color(0.78, 0.80, 0.85), Color(0.96, 0.97, 1.0))


func _static_parts(l: Lift) -> Node3D:
	var root := Node3D.new()
	var kit := MeshKit.new()
	var paint: Color = PAINTS[l.index % PAINTS.size()]
	if l.aerial() or l.kind == "teleski":
		var w := float(Lift.SIDE[l.kind])
		for side: float in [-1.0, 1.0]:
			for k in l.pts.size() - 1:
				var flat := Vector3(l.pts[k + 1].x - l.pts[k].x, 0, l.pts[k + 1].z - l.pts[k].z).normalized()
				var off := flat.cross(Vector3.UP) * w * side
				kit.box(MeshKit.between(l.pts[k] + off, l.pts[k + 1] + off, 0.09), Vector3.ONE, DARK)
	elif l.kind == "tapis":
		for k in range(0, l.pts.size() - 1):
			var a := station.ground(l.pts[k].x, l.pts[k].z)
			var b := station.ground(l.pts[k + 1].x, l.pts[k + 1].z)
			var xf := Transform3D(Basis.looking_at(b - a), (a + b) * 0.5 + Vector3(0, 0.08, 0))
			kit.box(xf, Vector3(1.3, 0.22, a.distance_to(b) + 0.1), DARK, Color(0.35, 0.39, 0.48))
	if kit.verts.size() > 0:
		var cable := MeshKit.instance(kit.mesh())
		cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cable.visibility_range_end = 2600.0
		root.add_child(cable)
	# Gares
	var sheds := MeshKit.new()
	for end in 2:
		var p := l.bottom if end == 0 else l.top
		var q := l.pts[1] if end == 0 else l.pts[-2]
		var flat := Vector3(q.x - p.x, 0, q.z - p.z).normalized()
		_shed(sheds, l, p, flat, paint)
		var sign := Label3D.new()
		sign.text = l.title()
		sign.font = UiKit.font(900)
		sign.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		sign.font_size = 96
		sign.outline_size = 26
		sign.modulate = Color.WHITE
		sign.outline_modulate = paint.darkened(0.45)
		sign.pixel_size = 0.009
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.position = p + Vector3(0, (13.0 if l.kind == "telepherique" else 9.5) if l.aerial() else 6.4, 0)
		sign.visibility_range_end = 260.0
		sign.visibility_range_begin = 22.0   # trop près, le texte remplirait l'écran
		root.add_child(sign)
	var shed_node := MeshKit.instance(sheds.mesh())
	shed_node.visibility_range_end = 4000.0
	root.add_child(shed_node)
	return root


func _shed(kit: MeshKit, l: Lift, p: Vector3, forward: Vector3, paint: Color) -> void:
	var b := Basis(forward.cross(Vector3.UP), Vector3.UP, -forward)
	var snow := Color(0.96, 0.97, 1.0)
	if not l.aerial():
		var side := b.x * 3.4
		kit.box(Transform3D(b, p + side + Vector3(0, 1.1, 0)), Vector3(2.0, 2.6, 2.4), Color(0.80, 0.60, 0.44))
		kit.box(Transform3D(b, p + side + Vector3(0, 2.55, 0)), Vector3(2.6, 0.35, 3.0), paint, snow)
		_solids.append({"at": Transform3D(b, p).affine_inverse(), "half": Vector2(1.9, 1.9), "top": 5.6})
		if l.kind == "teleski":
			kit.box(MeshKit.between(p - Vector3(0, 0.5, 0), p + Vector3(0, 5.0, 0), 0.5), Vector3.ONE, METAL)
			kit.box(Transform3D(b, p + Vector3(0, 5.0, 0)), Vector3(3.2, 0.35, 3.2), paint)
		return
	var big := 1.7 if l.kind == "telepherique" else (1.25 if l.kind == "telecabine" else 1.0)
	var back := p - forward * 5.0 * big
	_solids.append({"at": Transform3D(b, back + forward * 1.5).affine_inverse(), "half": Vector2(3.9, 5.2) * big, "top": 5.3 * big + 1.6})
	for sx: float in [-1.0, 1.0]:
		kit.box(MeshKit.between(back + b.x * sx * 0.7 - Vector3(0, 1.0, 0), back + b.x * sx * 0.7 + Vector3(0, 4.6 * big, 0), 0.7), Vector3.ONE, METAL)
	kit.box(Transform3D(b, back + forward * 1.5 + Vector3(0, 5.3 * big, 0)), Vector3(7.4 * big, 1.5, 10.0 * big), paint, paint)
	kit.box(Transform3D(b, back + forward * 1.5 + Vector3(0, 5.3 * big + 0.95, 0)), Vector3(6.8 * big, 0.5, 9.4 * big), snow)
	kit.box(Transform3D(b, back + forward * 1.5 + Vector3(0, 5.3 * big - 0.2, 0)), Vector3(7.5 * big, 0.35, 10.1 * big), Color(1, 0.96, 0.88))
	var hut := back + b.x * (5.6 * big)
	_solids.append({"at": Transform3D(b, hut).affine_inverse(), "half": Vector2(1.7, 1.9), "top": 3.4})
	kit.box(Transform3D(b, hut + Vector3(0, 1.2, 0)), Vector3(2.6, 3.2, 3.0), Color(0.80, 0.60, 0.44))
	kit.box(Transform3D(b, hut + Vector3(0, 1.6, 0) + forward * 1.52), Vector3(1.6, 1.0, 0.06), Color(0.36, 0.50, 0.62, 0.0))
	kit.box(Transform3D(b, hut + Vector3(0, 3.0, 0)), Vector3(3.2, 0.5, 3.6), snow)


## Vrai si le point est dans une gare de remontée.
func blocks(p: Vector3, radius: float) -> bool:
	for s in _solids:
		var q: Vector3 = (s.at as Transform3D) * p
		if absf(q.x) < s.half.x + radius and absf(q.z) < s.half.y + radius and q.y < s.top + radius and q.y > -30.0:
			return true
	return false


func _add_movers(l: Lift) -> void:
	if not l.aerial() and l.kind != "teleski":
		return
	var count := 2 if l.kind == "telepherique" else maxi(4, int(l.length * 2.0 / float(Lift.GAP[l.kind])))
	var list: Array[MultiMesh] = []
	for variant in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _carrier(l, variant == 1)
		mm.instance_count = ceili(count / 2.0) if variant == 0 else count / 2
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = MeshKit.paint()
		var box := AABB(l.pts[0], Vector3.ZERO)
		for p in l.pts:
			box = box.expand(p)
		node.custom_aabb = box.grow(12.0)
		node.visibility_range_end = 2200.0 if l.kind != "telepherique" else 6000.0
		add_child(node)
		list.append(mm)
	_movers[l] = list
	_place(l)


func _carrier(l: Lift, busy: bool) -> ArrayMesh:
	var k := MeshKit.new()
	var paint: Color = PAINTS[l.index % PAINTS.size()]
	match l.kind:
		"telesiege":
			k.at(Vector3(0, -1.3, 0), Vector3(0.12, 2.6, 0.12), METAL)
			k.at(Vector3(0, -3.05, 0.0), Vector3(2.4, 0.16, 0.65), paint)
			k.at(Vector3(0, -2.62, 0.38), Vector3(2.4, 0.8, 0.14), paint.lightened(0.12))
			k.at(Vector3(0, -2.3, 0.38), Vector3(2.6, 0.12, 0.2), DARK)
			if busy:
				for s in 2:
					passenger(k, Vector3(-0.6 + s * 1.15, -2.95, 0.0), PAINTS[(l.index + s * 2 + 1) % PAINTS.size()])
		"telecabine":
			k.at(Vector3(0, -0.8, 0), Vector3(0.14, 1.6, 0.14), METAL)
			_cabin(k, Vector3(0, -2.9, 0), Vector3(2.1, 2.3, 2.3), paint)
		"telepherique":
			k.at(Vector3(0, -1.6, 0), Vector3(0.3, 3.2, 0.3), METAL)
			k.at(Vector3(0, 0, 0), Vector3(0.5, 0.4, 3.4), DARK)
			_cabin(k, Vector3(0, -4.9, 0), Vector3(3.6, 3.4, 5.6), Color("d8433b"))
		"teleski":
			k.at(Vector3(0, -1.6, 0), Vector3(0.05, 3.2, 0.05), DARK)
			k.cone(Vector3(0, -3.3, 0), 0.24, 0.24, 0.08, 6, paint)
	return k.mesh()


func _cabin(k: MeshKit, c: Vector3, s: Vector3, paint: Color) -> void:
	var glass := Color(0.40, 0.56, 0.68, 0.0)
	k.at(c - Vector3(0, s.y * 0.28, 0), Vector3(s.x, s.y * 0.44, s.z), paint)
	k.at(c + Vector3(0, s.y * 0.17, 0), Vector3(s.x * 0.95, s.y * 0.46, s.z * 0.95), glass)
	k.at(c + Vector3(0, s.y * 0.45, 0), Vector3(s.x * 1.03, s.y * 0.12, s.z * 1.03), paint.darkened(0.1), Color(0.96, 0.97, 1.0))
	for sx: float in [-0.48, 0.48]:
		for sz: float in [-0.48, 0.48]:
			k.at(c + Vector3(s.x * sx, s.y * 0.17, s.z * sz), Vector3(0.12, s.y * 0.48, 0.12), paint)


## Petit personnage assis, aussi utilisé dans les cabines ouvertes.
static func passenger(k: MeshKit, p: Vector3, coat: Color) -> void:
	k.at(p + Vector3(0, 0.38, 0.05), Vector3(0.46, 0.66, 0.34), coat)
	k.at(p + Vector3(0, 0.08, -0.32), Vector3(0.40, 0.2, 0.55), Color(0.25, 0.29, 0.38))
	k.at(p + Vector3(0, -0.26, -0.56), Vector3(0.38, 0.6, 0.2), Color(0.25, 0.29, 0.38))
	k.at(p + Vector3(0, -0.58, -0.78), Vector3(0.36, 0.05, 1.5), coat.lightened(0.35))
	k.blob(p + Vector3(0, 0.92, 0.02), Vector3(0.25, 0.27, 0.25), Color(0.95, 0.78, 0.66), coat.lightened(0.25))


## Distance le long de la boucle (montée puis descente) du siège `i`.
func _loop(l: Lift, i: int, count: int) -> float:
	return fposmod(l.phase + float(i) / count * l.length * 2.0, l.length * 2.0)


func _place(l: Lift) -> void:
	var list: Array[MultiMesh] = _movers[l]
	var count := list[0].instance_count + list[1].instance_count
	for i in count:
		var xf: Transform3D
		if l.kind == "telepherique":  # va-et-vient
			var d := pingpong(l.phase, l.length)
			xf = l.at(d, 1.0) if i == 0 else l.at(l.length - d, -1.0)
		else:
			var d := _loop(l, i, count)
			xf = l.at(d, 1.0) if d < l.length else l.at(l.length * 2.0 - d, -1.0)
		list[i % 2].set_instance_transform(i / 2, xf)


## `boost` : la remontée empruntée par le joueur accélère avec lui.
func advance(delta: float, cam: Vector3, ridden: Lift = null) -> void:
	_time += delta
	for l: Lift in _movers:
		if l == ridden:
			continue
		l.phase += delta * l.speed
		var mid := l.pts[l.pts.size() / 2]
		if Vector2(cam.x - mid.x, cam.z - mid.z).length() < ACTIVE_RANGE + l.length * 0.5:
			_place(l)


## Cale un siège sur le joueur et renvoie sa position.
func ride(l: Lift, d: float, side: float) -> Transform3D:
	if _movers.has(l):
		if l.kind == "telepherique":
			l.phase = d if side > 0.0 else l.length * 2.0 - (l.length - d)
			if side < 0.0:
				l.phase = l.length + (l.length - d)
				var other := l.at(d, -1.0)
				_place(l)
				(_movers[l][0] as MultiMesh).set_instance_transform(0, other)
				(_movers[l][1] as MultiMesh).set_instance_transform(0, l.at(l.length - d, 1.0))
				return other
		else:
			l.phase = d if side > 0.0 else l.length * 2.0 - d  # siège 0 = joueur
		_place(l)
	return l.at(d, side)


## Gare la plus proche : {lift, end} ou vide.
func nearest_station(p: Vector3, radius := 17.0) -> Dictionary:
	var best := {}
	var best_d := radius
	for l in lifts:
		for end in 2:
			var s := l.bottom if end == 0 else l.top
			var d := Vector2(p.x - s.x, p.z - s.z).length()
			if d < best_d and (end == 0 or l.kind in ["telecabine", "telepherique", "funiculaire"]):
				best_d = d
				best = {"lift": l, "end": end}
	return best
