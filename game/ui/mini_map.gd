class_name MiniMap
extends Control
## Petite carte : le même plan peint, vu d'en haut, cap du joueur vers le haut.
## Les tracés forment un seul maillage : un appel de dessin, quelle que soit la station.

const SPAN := 860.0           ## mètres visibles
const EDGE := 64              ## points du bord, irrégulier comme une touche de pinceau

var _mask := Control.new()
var _ground := ColorRect.new()
var _world := Node2D.new()
var _lines := MeshInstance2D.new()
var _trace := Line2D.new()
var _arrow := Control.new()
var _mat := ShaderMaterial.new()
var _id := ""
var _data: PlanData
var _pin := Vector2.INF        ## repère, à l'écran


func _init(wide := 216.0) -> void:
	custom_minimum_size = Vector2.ONE * wide
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_mask.draw.connect(func() -> void: _mask.draw_colored_polygon(_blob(0.5), Color.WHITE))
	for c: Control in [_mask, _ground, _arrow]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UiKit.full(_mask))
	_mat.shader = load("res://ui/plan_flat.gdshader")
	_ground.material = _mat
	_mask.add_child(UiKit.full(_ground))
	_mask.add_child(_world)
	_world.add_child(_lines)
	_trace.width = 7.0
	_trace.default_color = UiKit.PLAYER
	_world.add_child(_trace)
	_arrow.draw.connect(_draw_arrow)
	add_child(UiKit.full(_arrow))


func _blob(r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in EDGE:
		var a := TAU * i / EDGE
		var wave := sin(a * 3.0 + 0.6) * 0.012 + sin(a * 7.0) * 0.008 + sin(a * 17.0 + 2.0) * 0.006
		out.append(size * 0.5 + Vector2.from_angle(a) * size.x * (r - 0.026 + wave))
	return out


func show_station(station: StationData) -> void:
	if _id == station.id:
		return
	_id = station.id
	_data = PlanData.cached(_id)
	if _data == null:
		_data = PlanData.from_station(station)
	PlanScene.paint(_mat, _id, _data.doc)
	_mat.set_shader_parameter("height_map", _data.height_tex)
	_mat.set_shader_parameter("surface_map", _data.surface_tex)
	_mat.set_shader_parameter("has_water", 1.0 if _data.water_tex else 0.0)
	if _data.water_tex:
		_mat.set_shader_parameter("water_map", _data.water_tex)
	_mat.set_shader_parameter("half_size", _data.half)
	_mat.set_shader_parameter("cell", _data.cell)
	_mat.set_shader_parameter("span", SPAN)
	_mat.set_shader_parameter("squash", 1.0)
	_mat.set_shader_parameter("pixels", size.x)
	_lines.mesh = _ribbons()


func follow(p: Vector3, yaw: float) -> void:
	var k := size.x / SPAN
	_mat.set_shader_parameter("centre", Vector2(p.x, p.z))
	_mat.set_shader_parameter("turn", yaw)
	_mat.set_shader_parameter("up_dir", Vector2(-sin(yaw), -cos(yaw)))
	var pin := Repere.at(_id)
	if pin != Vector2.INF:
		pin = (pin - Vector2(p.x, p.z)).rotated(yaw) * k
		pin = size * 0.5 + pin.limit_length(size.x * 0.42)      # hors du cadre : au bord
	if pin != _pin:
		_pin = pin
		_arrow.queue_redraw()
	_world.transform = Transform2D(yaw, Vector2.ONE * k, 0.0, size * 0.5) * Transform2D(0.0, -Vector2(p.x, p.z))


## Dernier morceau de trace : le reste se lit sur le grand plan.
func trace(station: String) -> void:
	var all := Trail.lines(station)
	var pts := PackedVector2Array()
	if not all.is_empty():
		var l: Array = all[-1]
		for i in range(maxi(0, l.size() - 160), l.size() - 1, 2):
			pts.append(Vector2(l[i], l[i + 1]))
	_trace.points = pts


func _ribbons() -> ArrayMesh:
	var v := PackedVector2Array()
	var c := PackedColorArray()
	for s in _data.streams:
		_ribbon(v, c, s.points, 6.0, UiKit.STREAM)
	for pass_ in 2:
		for r in _data.runs:
			if r.difficulty == "liaison":
				continue
			for line: PackedVector3Array in r.lod[1]:
				_ribbon(v, c, line, 26.0 if pass_ == 0 else 17.0, UiKit.SNOW if pass_ == 0 else UiKit.run_color(r.difficulty))
	for l in _data.lifts:
		_ribbon(v, c, l.points, 7.0, UiKit.LIFT)
	var m := ArrayMesh.new()
	if v.is_empty():
		return m
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_COLOR] = c
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func _ribbon(v: PackedVector2Array, c: PackedColorArray, line: PackedVector3Array, w: float, col: Color) -> void:
	var before_a := Vector2.ZERO
	var before_b := Vector2.ZERO
	for i in line.size():
		var p := Vector2(line[i].x, line[i].z)
		var a := Vector2(line[maxi(i - 1, 0)].x, line[maxi(i - 1, 0)].z)
		var b := Vector2(line[mini(i + 1, line.size() - 1)].x, line[mini(i + 1, line.size() - 1)].z)
		var n := (b - a).normalized().orthogonal() * w * 0.5
		if i > 0:
			v.append_array([before_a, before_b, p + n, before_b, p - n, p + n])
			for k in 6:
				c.append(col)
		before_a = p + n
		before_b = p - n


func _draw_arrow() -> void:
	var edge := _blob(0.5)
	edge.append(edge[0])
	_arrow.draw_polyline(edge, UiKit.INK, 3.0, true)
	var m := size * 0.5
	var p := PackedVector2Array([m + Vector2(0, -14), m + Vector2(10, 10), m + Vector2(0, 5), m + Vector2(-10, 10)])
	_arrow.draw_colored_polygon(p, UiKit.PLAYER)
	p.append(p[0])
	_arrow.draw_polyline(p, UiKit.SNOW, 2.5, true)
	if _pin != Vector2.INF:
		UiKit.draw_pin(_arrow, _pin, 24.0)
