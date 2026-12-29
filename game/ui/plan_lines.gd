class_name PlanLines
extends Control
## Une couche d'encre du plan. Le maillage est commun aux deux couches et ne change qu'avec la station.

const KINDS := ["verte", "bleue", "rouge", "noire", "inconnue", "", "itineraire", "liaison"]
const STREAM := 8.0
const RIVER := 9.0

var meshes: Array[ArrayMesh] = []
var lod := 0:
	set(v):
		if v != lod:
			lod = v
			queue_redraw()
var _mat := ShaderMaterial.new()


func _init(under: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat.shader = load("res://ui/plan_lines.gdshader")
	_mat.set_shader_parameter("under", under)
	material = _mat
	var cols := PackedColorArray()
	for k: String in KINDS:
		cols.append(UiKit.run_color(k))
	_mat.set_shader_parameter("colors", cols)
	_mat.set_shader_parameter("water", UiKit.STREAM)
	_mat.set_shader_parameter("link", Color(UiKit.INK, 0.55))
	# Le maillage est en mètres : le moteur ne peut pas en déduire le cadre à l'écran.
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, Rect2(-1e5, -1e5, 2e5, 2e5))


func _draw() -> void:
	if lod < meshes.size() and meshes[lod].get_surface_count() > 0:
		draw_mesh(meshes[lod], null)


func show_meshes(m: Array[ArrayMesh]) -> void:
	meshes = m
	queue_redraw()


func put(values: Dictionary) -> void:
	for k: String in values:
		_mat.set_shader_parameter(k, values[k])


static func build(data: PlanData) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	for k in 3:
		var pen := Pen.new()
		for s in data.streams:
			pen.line(s.points, RIVER if s.river else STREAM, 0.0)
		for i in data.runs.size():
			var kind := KINDS.find(data.runs[i].difficulty)
			for l: PackedVector3Array in data.runs[i].lod[k]:
				pen.line(l, float(kind if kind >= 0 else 4), float(i) / data.runs.size())
		out.append(pen.mesh())
	return out


class Pen:
	var _v := PackedVector3Array()
	var _uv := PackedVector2Array()
	var _at := PackedFloat32Array()
	var _dir := PackedFloat32Array()
	var _tri := PackedInt32Array()

	func line(p: PackedVector3Array, kind: float, order: float) -> void:
		if p.size() < 2:
			return
		var run := 0.0
		for i in p.size():
			var here := p[i]
			if i > 0:
				run += here.distance_to(p[i - 1])
			var d := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
			var n := _v.size()
			for side: float in [-1.0, 1.0]:
				_v.append(Vector3.ZERO)
				_uv.append(Vector2(side, order))
				_at.append_array([here.x, here.y, here.z, run])
				_dir.append_array([d.x, d.y, d.z, kind])
			if i > 0:
				_tri.append_array([n - 2, n - 1, n, n, n - 1, n + 1])

	func mesh() -> ArrayMesh:
		var m := ArrayMesh.new()
		if _tri.is_empty():
			return m
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _v
		a[Mesh.ARRAY_TEX_UV] = _uv
		a[Mesh.ARRAY_CUSTOM0] = _at
		a[Mesh.ARRAY_CUSTOM1] = _dir
		a[Mesh.ARRAY_INDEX] = _tri
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
			(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
		return m
