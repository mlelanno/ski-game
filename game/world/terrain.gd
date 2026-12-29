class_name Terrain
extends Node3D
## Terrain CDLOD : un quadtree choisit des dalles, un seul MultiMesh les dessine.

const QUADS := 16
const MAX_PATCHES := 3000

var station: StationData
var material := ShaderMaterial.new()
var height_tex: ImageTexture
var base_patch := 32.0
var base_range := 200.0
var patches := 0  ## dalles dessinées à la dernière image

var _mm := MultiMesh.new()
var _buffer := PackedFloat32Array()
var _levels := 0
var _bounds: Array[PackedVector2Array] = []   ## min/max par niveau de blocs
var _bound_cols: Array[int] = []
var _planes: Array[Plane] = []
var _cam := Vector3.ZERO
var _agl := 0.0


func setup(data: StationData) -> void:
	station = data
	height_tex = ImageTexture.create_from_image(data.height_image)
	material.shader = load("res://shaders/terrain.gdshader")
	material.set_shader_parameter("height_map", height_tex)
	material.set_shader_parameter("normal_map", ImageTexture.create_from_image(data.normal_image))
	material.set_shader_parameter("surface_map", ImageTexture.create_from_image(data.surface_image))
	material.set_shader_parameter("detail_map", ImageTexture.create_from_image(data.detail_image))
	material.set_shader_parameter("half_size", data.half)
	material.set_shader_parameter("cell", data.cell)
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = _patch_mesh()
	_mm.instance_count = MAX_PATCHES
	_mm.visible_instance_count = 0
	_buffer.resize(MAX_PATCHES * 12)
	var node := MultiMeshInstance3D.new()
	node.multimesh = _mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-20000, -500, -20000), Vector3(40000, 7000, 40000))
	add_child(node)
	_build_bounds()
	set_quality(Save.settings.quality)
	add_child(_horizon())


func set_quality(q: int) -> void:
	base_patch = [48.0, 32.0, 32.0, 32.0][q]
	base_range = [270.0, 200.0, 240.0, 330.0][q]
	material.set_shader_parameter("base_patch", base_patch)
	material.set_shader_parameter("base_range", base_range)
	_levels = 0
	while base_patch * pow(2, _levels) < maxf(station.half.x, station.half.y) * 2.0:
		_levels += 1


func _patch_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for z in QUADS + 1:
		for x in QUADS + 1:
			v.append(Vector3(x, 0, z))
	for z in QUADS:
		for x in QUADS:
			var a := z * (QUADS + 1) + x
			var b := a + QUADS + 1
			idx.append_array([a, a + 1, b + 1, a, b + 1, b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _build_bounds() -> void:
	var bc := int(station.doc.bounds_cells)
	var w := ceili((station.cols - 1) / float(bc))
	var level := PackedVector2Array()
	for i in range(0, station.block_bounds.size(), 2):
		level.append(Vector2(station.block_bounds[i], station.block_bounds[i + 1]))
	_bounds = [level]
	_bound_cols = [w]
	while level.size() > 1:
		var h := level.size() / w
		var nw := (w + 1) / 2
		var nh := (h + 1) / 2
		var up := PackedVector2Array()
		up.resize(nw * nh)
		up.fill(Vector2(1e9, -1e9))
		for r in h:
			for c in w:
				var k := (r / 2) * nw + c / 2
				var b := level[r * w + c]
				up[k] = Vector2(minf(up[k].x, b.x), maxf(up[k].y, b.y))
		level = up
		w = nw
		_bounds.append(level)
		_bound_cols.append(w)


## Min/max d'altitude d'un carré, lu dans la pyramide de blocs.
func _min_max(x: float, z: float, size: float) -> Vector2:
	var block := float(station.doc.bounds_cells) * station.cell
	var lv := 0
	while block < size and lv < _bounds.size() - 1:
		block *= 2.0
		lv += 1
	var w := _bound_cols[lv]
	var h := _bounds[lv].size() / w
	var out := Vector2(1e9, -1e9)
	var c0 := clampi(int((x + station.half.x) / block), 0, w - 1)
	var c1 := clampi(int((x + size + station.half.x) / block), 0, w - 1)
	var r0 := clampi(int((z + station.half.y) / block), 0, h - 1)
	var r1 := clampi(int((z + size + station.half.y) / block), 0, h - 1)
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			var b := _bounds[lv][r * w + c]
			out = Vector2(minf(out.x, b.x), maxf(out.y, b.y))
	return out


func update_view(cam: Camera3D) -> void:
	_cam = cam.global_position
	_agl = maxf(_cam.y - station.height_at(_cam.x, _cam.z), 0.0)
	_planes = cam.get_frustum()
	patches = 0
	var root := base_patch * pow(2, _levels)
	_select(-root * 0.5, -root * 0.5, root, _levels)
	_mm.buffer = _buffer
	_mm.visible_instance_count = patches
	material.set_shader_parameter("cam_pos", _cam)
	material.set_shader_parameter("cam_agl", _agl)


func _select(x: float, z: float, size: float, level: int) -> void:
	var hx := station.half.x
	var hz := station.half.y
	if x > hx or z > hz or x + size < -hx or z + size < -hz or patches >= MAX_PATCHES:
		return
	var mm := _min_max(x, z, size)
	var center := Vector3(x + size * 0.5, (mm.x + mm.y) * 0.5, z + size * 0.5)
	var ext := Vector3(size * 0.5, (mm.y - mm.x) * 0.5 + 2.0, size * 0.5)
	for p in _planes:
		if p.distance_to(center) - (absf(p.normal.x) * ext.x + absf(p.normal.y) * ext.y + absf(p.normal.z) * ext.z) > 0.0:
			return
	if level > 0:
		var dx := maxf(absf(_cam.x - center.x) - ext.x, 0.0)
		var dz := maxf(absf(_cam.z - center.z) - ext.z, 0.0)
		var reach := base_range * pow(2, level - 1)
		if dx * dx + dz * dz + _agl * _agl < reach * reach:
			var half := size * 0.5
			_select(x, z, half, level - 1)
			_select(x + half, z, half, level - 1)
			_select(x, z + half, half, level - 1)
			_select(x + half, z + half, half, level - 1)
			return
	var s := size / QUADS
	var k := patches * 12
	_buffer[k] = s
	_buffer[k + 3] = x
	_buffer[k + 5] = s
	_buffer[k + 10] = s
	_buffer[k + 11] = z
	patches += 1


func _horizon() -> MeshInstance3D:
	var h: Dictionary = station.doc.horizon
	var n := int(h.n)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (n - 1) * float(h.cell)
	plane.subdivide_width = n - 2
	plane.subdivide_depth = n - 2
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/horizon.gdshader")
	mat.set_shader_parameter("height_map", ImageTexture.create_from_image(station.horizon_image))
	mat.set_shader_parameter("inner_half", station.half)
	var ex := float(station.doc.exaggeration)
	mat.set_shader_parameter("treeline", (float(station.doc.treeline_m) - float(station.doc.base_alt)) * ex)
	mat.set_shader_parameter("sea_level", (1.0 - float(station.doc.base_alt)) * ex)
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-33000, -4000, -33000), Vector3(66000, 9000, 66000))
	return node
