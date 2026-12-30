class_name SnowAir
extends Node3D
## Neige en l'air : flocons proches, rideau lointain et panaches arrachés aux vraies crêtes.

const FLAKES := 6000
const CURTAIN := 5000
const PLUMES := 360               ## bouffées réparties sur les crêtes les plus proches
const FALL := Vector3(0, -1.5, 0)

var _near: MeshInstance3D
var _far: MeshInstance3D
var _plumes := MultiMesh.new()
var _plume_node := MultiMeshInstance3D.new()
var _travel := Vector3.ZERO
var _blown := 0.0
var _ridges := PackedVector3Array()
var _share := 1.0
var _pick_timer := 0.0
var _last_cam := Vector3.INF


func setup(data: StationData, axis: Vector2) -> void:
	_near = _cloud(FLAKES, 30.0, 0.021, 0.95)
	_far = _cloud(CURTAIN, 120.0, 0.050, 0.55)
	_find_ridges(data, axis)
	_plumes.transform_format = MultiMesh.TRANSFORM_3D
	_plumes.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_plumes.mesh = quad
	_plumes.instance_count = PLUMES
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/panache.gdshader")
	m.set_shader_parameter("nuage", load("res://textures/nuage.webp"))
	m.render_priority = 5
	_plume_node.multimesh = _plumes
	_plume_node.material_override = m
	_plume_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plume_node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	_plume_node.visible = false
	add_child(_plume_node)


func apply_graphics(g: Dictionary) -> void:
	set_quality(int(g.particles))


func set_quality(q: int) -> void:
	_share = [0.35, 0.6, 1.0, 1.0][q]
	_plumes.visible_instance_count = int(PLUMES * _share)


func _cloud(n: int, box: float, size: float, opacity: float) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = n
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in n:
		var p := Vector3(rng.randf(), rng.randf(), rng.randf())
		var r := Vector2(rng.randf(), 0)
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			v.append(p)
			uv.append(c)
			uv2.append(r)
		var k := i * 4
		idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/flocons.gdshader")
	m.render_priority = 10
	m.set_shader_parameter("box", box)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("opacity", opacity)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	node.visible = false
	add_child(node)
	return node


## Arêtes réelles exposées au vent : plus hautes que leurs voisines, avec un versant sous le vent.
func _find_ridges(d: StationData, axis: Vector2) -> void:
	var step := maxi(2, int(26.0 / d.cell))
	var side := maxi(2, int(34.0 / d.cell))
	var ax := roundi(axis.x * side)
	var az := roundi(axis.y * side)
	for r in range(side + 1, d.rows - side - 1, step):
		for c in range(side + 1, d.cols - side - 1, step):
			var k := r * d.cols + c
			var h := d.heights[k]
			var lee := h - d.heights[k + az * d.cols + ax]
			if lee < 13.0 or h - d.heights[k - az * d.cols - ax] < 5.0:
				continue
			# Une nervure en pleine paroi monte encore le long de son fil : ce n'est pas une crête.
			var up := maxf(d.heights[k + ax * d.cols - az], d.heights[k - ax * d.cols + az]) - h
			if up < side * d.cell * 0.6:
				_ridges.append(Vector3(c * d.cell - d.half.x, h, r * d.cell - d.half.y))


func _place(cam: Vector3) -> void:
	var near: Array = []
	for p in _ridges:
		var d := p.distance_squared_to(cam)
		if d < 1700.0 * 1700.0:
			near.append([d, p])
	if near.is_empty():
		_plume_node.visible = false
		return
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in PLUMES:
		# Quatre bouffées par point d'arête sur les plus proches : une vraie traîne, pas des flocons isolés.
		var j := (i / 4) % near.size()
		var p: Vector3 = near[j][1]
		var jit := Vector3(fmod(i * 7.13, 18.0) - 9.0, 0, fmod(i * 11.7, 18.0) - 9.0)
		_plumes.set_instance_transform(i, Transform3D(Basis.IDENTITY, p + jit))
		_plumes.set_instance_custom_data(i, Color(fmod(i * 0.618, 1.0), 0.7 + fmod(i * 0.37, 0.9), fmod(i * 0.29, 1.0), fmod(i * 0.83, 1.0)))


func advance(delta: float, local_wind: Vector3, fall: float, force: float, gust: float) -> void:
	var air := local_wind * (1.0 + gust * 0.4) + FALL * (1.0 + fall * 0.8)
	_travel += air * delta
	_blown += force * (1.0 + gust * 0.6) * delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var show := fall > 0.02
	_near.visible = show
	_far.visible = show
	if cam == null:
		return
	var here := cam.global_position
	var move := (here - _last_cam) / maxf(delta, 1e-3) if _last_cam != Vector3.INF else Vector3.ZERO
	if move.length() > 80.0:
		move = Vector3.ZERO
	_last_cam = here
	if show:
		var amount := pow(fall, 0.6) * _share
		for n: MeshInstance3D in [_near, _far]:
			var m := n.material_override as ShaderMaterial
			m.set_shader_parameter("travel", _travel)
			m.set_shader_parameter("streak", (air - move) * 0.009)
			m.set_shader_parameter("ratio", amount)
	var power := smoothstep(6.5, 14.0, force * (0.85 + gust * 0.5))
	_plume_node.visible = power > 0.02 and not _ridges.is_empty()
	if _plume_node.visible:
		_pick_timer -= delta
		if _pick_timer <= 0.0:
			_pick_timer = 4.0
			_place(here)
		var pm := _plume_node.material_override as ShaderMaterial
		pm.set_shader_parameter("power", power)
		pm.set_shader_parameter("travel", _blown)


## Il neige sous un ciel couvert : les flocons prennent sa lumière diffuse, presque sans la teinte du soleil.
func tint(lit: Color, far: Color) -> void:
	var grey := lit.get_luminance()
	var soft := lit.lerp(Color(grey, grey, grey), 0.8)
	(_near.material_override as ShaderMaterial).set_shader_parameter("near_col", soft)
	(_far.material_override as ShaderMaterial).set_shader_parameter("near_col", soft.lerp(far, 0.3))
	(_plume_node.material_override as ShaderMaterial).set_shader_parameter("near_col", lit)
