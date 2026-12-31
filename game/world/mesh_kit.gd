class_name MeshKit
extends RefCounted
## Petites formes low-poly à facettes, colorées par sommet. Tout le décor vient d'ici.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()


func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	for v: Vector3 in [a, b, c]:
		verts.append(v)
		norms.append(n)
		cols.append(color)


## Triangle orienté vers l'extérieur d'une forme convexe de centre `inside`.
func tri_out(a: Vector3, b: Vector3, c: Vector3, inside: Vector3, color: Color) -> void:
	if (c - a).cross(b - a).dot((a + b + c) / 3.0 - inside) < 0.0:
		tri(a, c, b, color)
	else:
		tri(a, b, c, color)


func quad_out(a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3, color: Color) -> void:
	tri_out(a, b, c, inside, color)
	tri_out(a, c, d, inside, color)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	tri(a, b, c, color)
	tri(a, c, d, color)


## Tronc de cône vertical ; r1 = 0 donne un cône. `top_color` peint les flancs du haut.
func cone(base: Vector3, r0: float, r1: float, height: float, sides: int, color: Color, cap := Color.TRANSPARENT, twist := 0.0) -> void:
	var top := base + Vector3(0, height, 0)
	var mid := base + Vector3(0, height * 0.4, 0)
	for i in sides:
		var a := TAU * i / sides + twist
		var b := TAU * (i + 1) / sides + twist
		var p := Vector3(cos(a), 0, sin(a))
		var q := Vector3(cos(b), 0, sin(b))
		quad_out(base + p * r0, top + p * r1, top + q * r1, base + q * r0, mid, color)
		if r1 > 0.0:
			tri_out(top, top + q * r1, top + p * r1, mid, cap if cap.a > 0.0 else color)
		tri_out(base, base + p * r0, base + q * r0, mid, color.darkened(0.25))


## Boîte orientée. `xf` place la boîte, `size` ses dimensions.
func box(xf: Transform3D, size: Vector3, color: Color, top := Color.TRANSPARENT) -> void:
	var h := size * 0.5
	var p: Array[Vector3] = []
	for y: float in [-h.y, h.y]:
		p.append(xf * Vector3(-h.x, y, -h.z))
		p.append(xf * Vector3(h.x, y, -h.z))
		p.append(xf * Vector3(h.x, y, h.z))
		p.append(xf * Vector3(-h.x, y, h.z))
	quad_out(p[4], p[5], p[6], p[7], xf.origin, top if top.a > 0.0 else color)
	quad_out(p[3], p[2], p[1], p[0], xf.origin, color.darkened(0.2))
	for i in 4:
		var j := (i + 1) % 4
		quad_out(p[i], p[j], p[j + 4], p[i + 4], xf.origin, color)


func at(pos: Vector3, size: Vector3, color: Color, top := Color.TRANSPARENT) -> void:
	box(Transform3D(Basis.IDENTITY, pos), size, color, top)


## Boule à facettes (icosaèdre), aplatie par `scale_`.
func blob(center: Vector3, scale_: Vector3, color: Color, top := Color.TRANSPARENT) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var raw := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var faces := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	for i in range(0, faces.size(), 3):
		var a: Vector3 = (raw[faces[i]] as Vector3).normalized()
		var b: Vector3 = (raw[faces[i + 1]] as Vector3).normalized()
		var c: Vector3 = (raw[faces[i + 2]] as Vector3).normalized()
		var up := (a.y + b.y + c.y) / 3.0
		tri_out(center + a * scale_, center + c * scale_, center + b * scale_, center, top if top.a > 0.0 and up > 0.35 else color)


## `franches` : couleurs de la palette rendues telles quelles ; sinon la matière commune les pâlit.
func mesh(franches := false) -> ArrayMesh:
	if franches:
		for i in cols.size():
			cols[i] = cols[i].srgb_to_linear()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static var _paint: ShaderMaterial

## Matière commune : couleur de sommet, lumière enveloppante.
static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = load("res://shaders/paint.gdshader")
	return _paint


static func instance(m: Mesh, material: Material = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = m
	node.material_override = material if material else paint()
	return node


static func multi(m: Mesh, xforms: Array[Transform3D], tints: PackedColorArray = PackedColorArray(), material: Material = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not tints.is_empty()
	mm.mesh = m
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, tints[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material if material else paint()
	return node


## Boîte tendue entre deux points (membres, câbles, poteaux).
static func between(a: Vector3, b: Vector3, thickness: float) -> Transform3D:
	var d := b - a
	var length := maxf(d.length(), 0.001)
	var y := d / length
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x * thickness, y * length, x.cross(y) * thickness), (a + b) * 0.5)
