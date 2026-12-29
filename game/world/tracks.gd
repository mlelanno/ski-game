class_name Tracks
extends Node3D
## Traces laissées dans la neige : rubans découpés en segments recyclés.

const POINTS := 48
const SEGMENTS := 26
const STEP := 0.55

var station: StationData
var _material := ShaderMaterial.new()
var _left: Array[PackedVector3Array] = []
var _points: Array[Vector3] = []
var _sides: Array[Vector3] = []
var _segments: Array[MeshInstance3D] = []
var _live: MeshInstance3D
var _last := Vector3.INF
var _board := false


func setup(data: StationData) -> void:
	station = data
	_material.shader = load("res://shaders/track.gdshader")
	_live = _node()


func _node() -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = ArrayMesh.new()
	n.material_override = _material
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n


func cut() -> void:
	if _points.size() > 2:
		_commit()
	_points.clear()
	_sides.clear()
	_last = Vector3.INF


func add_point(p: Vector3, right: Vector3, board: bool) -> void:
	_board = board
	if _last != Vector3.INF and _last.distance_to(p) < STEP:
		return
	if _last != Vector3.INF and _last.distance_to(p) > 6.0:
		cut()
	_last = p
	_points.append(p)
	_sides.append(right)
	if _points.size() >= POINTS:
		_commit()
		_points = [_points[-1]]
		_sides = [_sides[-1]]
	elif _points.size() > 1:
		_build(_live.mesh as ArrayMesh)


func _commit() -> void:
	var n := _live
	_build(n.mesh as ArrayMesh)
	_segments.append(n)
	if _segments.size() > SEGMENTS:
		_live = _segments.pop_front()
		(_live.mesh as ArrayMesh).clear_surfaces()
	else:
		_live = _node()


func _build(m: ArrayMesh) -> void:
	m.clear_surfaces()
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var lanes: Array = [[0.0, 0.17]] if _board else [[-0.2, 0.075], [0.2, 0.075]]
	for lane: Array in lanes:
		var base := v.size()
		for i in _points.size():
			for s: float in [-1.0, 1.0]:
				var q := _points[i] + _sides[i] * (float(lane[0]) + s * float(lane[1]))
				q.y = station.height_at(q.x, q.z) + 0.035
				v.append(q)
				uv.append(Vector2(s, 0))
			if i > 0:
				var k := base + i * 2
				idx.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
