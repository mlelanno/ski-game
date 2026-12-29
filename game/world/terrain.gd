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
var maps := ReliefMaps.new()
var patches := 0  ## dalles dessinées à la dernière image

var _mm := MultiMesh.new()
var _buffer := PackedFloat32Array()
var _levels := 0
var _bounds: Array[PackedVector2Array] = []   ## min/max par niveau de blocs
var _bound_cols: Array[int] = []
var _planes: Array[Plane] = []
var _cam := Vector3.ZERO
var _agl := 0.0
var _block := 0.0
var _heights_of := {}                         ## carré -> min/max, gardé d'une image à l'autre
var _horizon_mat: ShaderMaterial


func setup(data: StationData) -> void:
	station = data
	_mark_ungroomed(data)
	height_tex = ImageTexture.create_from_image(data.height_image)
	material.shader = load("res://shaders/terrain.gdshader")
	material.set_shader_parameter("height_map", height_tex)
	material.set_shader_parameter("height_lin", height_tex)
	material.set_shader_parameter("surface_map", ImageTexture.create_from_image(data.surface_image))
	material.set_shader_parameter("detail_map", ImageTexture.create_from_image(data.detail_image))
	material.set_shader_parameter("half_size", data.half)
	material.set_shader_parameter("cell", data.cell)
	maps.setup(data, height_tex)
	add_child(maps)
	material.set_shader_parameter("form_map", maps.forms.get_texture())
	material.set_shader_parameter("shade_map", maps.shade.get_texture())
	material.set_shader_parameter("treeline", (float(data.doc.treeline_m) - float(data.doc.base_alt)) * float(data.doc.exaggeration))
	_paint(material)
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
	# Le premier niveau descend à 12 cm entre deux sommets en qualité haute : les sillons sont en relief.
	base_patch = [12.0, 4.0, 2.0, 2.0][q]
	base_range = [63.0, 21.0, 10.6, 16.0][q]   # au moins 5,1 dalles, sinon le fondu de niveau casse
	material.set_shader_parameter("detail", [0.0, 0.7, 1.0, 1.0][q])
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
	_block = bc * station.cell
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
	_select(-root * 0.5, -root * 0.5, root, _levels, Vector2.ZERO, _planes.size())
	_mm.buffer = _buffer
	_mm.visible_instance_count = patches
	material.set_shader_parameter("cam_pos", _cam)
	material.set_shader_parameter("cam_agl", _agl)
	_horizon_mat.set_shader_parameter("cam_pos", _cam)


## Direction de l'astre qui éclaire : ombre portée des montagnes et côté sombre des hachures.
func set_light(to_light: Vector3) -> void:
	maps.update_light(to_light)
	material.set_shader_parameter("has_maps", 1.0 if maps.ready_frames > 2 else 0.0)
	material.set_shader_parameter("to_sun", to_light)
	_horizon_mat.set_shader_parameter("to_sun", to_light)


## Pigments de la station.
func _paint(m: ShaderMaterial) -> void:
	var c := Palette.station(station.id)
	m.set_shader_parameter("rock_a", c.rock_a)
	m.set_shader_parameter("rock_b", c.rock_b)
	m.set_shader_parameter("snow_col", Palette.SNOW_LIT)
	m.set_shader_parameter("forest_col", Palette.SPRUCE)
	m.set_shader_parameter("shade_col", c.shade)


## Canal alpha de detail.bin : 1 sur les pistes que les données disent non damées (bosses).
## `damee` prime s'il existe ; sinon seuls les itinéraires, affichés « non damés », sont concernés.
## Aux croisements, la piste damée l'emporte.
func _mark_ungroomed(data: StationData) -> void:
	for groomed: bool in [false, true]:
		for p: Dictionary in data.doc.pistes:
			if bool(p.get("damee", p.difficulty != "itineraire")) == groomed:
				for line: Array in p.lines:
					for i in range(1, line.size()):
						_stamp(data, Vector2(line[i - 1][0], line[i - 1][1]), Vector2(line[i][0], line[i][1]), groomed)


func _stamp(data: StationData, a: Vector2, b: Vector2, erase: bool) -> void:
	var img := data.detail_image
	var reach := ceili(17.0 / data.cell)
	var n := maxi(1, ceili(a.distance_to(b) / data.cell))
	for k in n:
		var q := (a.lerp(b, k / float(n)) + data.half) / data.cell
		var c := Vector2i(q.round())
		if c.x < reach or c.y < reach or c.x >= data.cols - reach or c.y >= data.rows - reach:
			continue
		if erase and img.get_pixelv(c).a == 0.0:
			continue
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var o := c + Vector2i(dx, dz)
				var near := clampf(2.4 - Vector2(o).distance_to(q) * data.cell / 7.0, 0.0, 1.0)
				var px := img.get_pixelv(o)
				var next := minf(px.a, 1.0 - near) if erase else maxf(px.a, near)
				if next != px.a:
					px.a = next
					img.set_pixelv(o, px)


## `cuts` : nombre de plans de vue, en tête de `_planes`, que le carré peut encore traverser.
func _select(x: float, z: float, size: float, level: int, mm: Vector2, cuts: int) -> void:
	var hx := station.half.x
	var hz := station.half.y
	if x > hx or z > hz or x + size < -hx or z + size < -hz or patches >= MAX_PATCHES:
		return
	# Sous la taille d'un bloc de bornes, l'intervalle d'altitude du parent suffit.
	if size >= _block or mm == Vector2.ZERO:
		var key := Vector3(x, z, size)
		var known: Variant = _heights_of.get(key)
		if known == null:
			known = _min_max(x, z, size)
			_heights_of[key] = known
		mm = known
	var center := Vector3(x + size * 0.5, (mm.x + mm.y) * 0.5, z + size * 0.5)
	var ext := Vector3(size * 0.5, (mm.y - mm.x) * 0.5 + 2.0, size * 0.5)
	var left := 0
	for i in cuts:
		var p := _planes[i]
		var d := p.distance_to(center)
		var r := p.normal.abs().dot(ext)
		if d > r:
			return
		if d >= -r:
			left = i + 1
	if level > 0:
		var dx := maxf(absf(_cam.x - center.x) - ext.x, 0.0)
		var dz := maxf(absf(_cam.z - center.z) - ext.z, 0.0)
		var reach := base_range * pow(2, level - 1)
		if dx * dx + dz * dz + _agl * _agl < reach * reach:
			var half := size * 0.5
			_select(x, z, half, level - 1, mm, left)
			_select(x + half, z, half, level - 1, mm, left)
			_select(x, z + half, half, level - 1, mm, left)
			_select(x + half, z + half, half, level - 1, mm, left)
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
	var tex := ImageTexture.create_from_image(station.horizon_image)
	mat.set_shader_parameter("height_map", tex)
	mat.set_shader_parameter("height_lin", tex)
	mat.set_shader_parameter("grid_step", float(h.cell))
	mat.set_shader_parameter("grid_half", (n - 1) * float(h.cell) * 0.5)
	_paint(mat)
	_horizon_mat = mat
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
