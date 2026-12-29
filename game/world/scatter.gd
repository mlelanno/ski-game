class_name Scatter
extends Node3D
## Objets proches de la caméra, par cellules de 64 m. Les cellules sont préparées dans un fil séparé,
## puis réunies en un MultiMesh par modèle (près) ou par modèle et quart d'horizon (plus loin).

const CELL := 64.0
const SLACK := 16.0   ## avance prise sur le déplacement de la caméra
const STRIDE := 16    ## transformation (12) + données libres (4)

var materials: Array[ShaderMaterial] = []   ## [près, loin, ombre]
var near := 45.0
var far := 170.0
var shade := 60.0                           ## portée des ombres vraies
var count := 0                              ## exemplaires en place, pour les mesures

var origin := Vector2.ZERO                  ## coin de la cellule (0, 0)

var _source: Callable                       ## (Vector2i) -> Dictionary {modèle: PackedFloat32Array}
var _nodes: Array[Array] = [[], [], []]   ## près, loin par quart d'horizon, ombres seules
var _cells := {}
var _task := -1
var _step := 3                              ## niveau à poser à la prochaine image, 3 = tout est posé
var _result: Array = []
var _built := Vector3(1e9, 0, 0)
var _stamp := -1


## `models` : noms des modèles ; `source` est appelée hors du fil principal.
func setup(models: Array, source: Callable, shader_setup: Callable) -> void:
	_source = source
	for lod in 3:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/tree.gdshader")
		shader_setup.call(m)
		materials.append(m)
		for model: String in models:
			var mesh := Models.mesh(model, mini(lod, 1))
			for quarter in (4 if lod == 1 else 1):
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_custom_data = true
				mm.mesh = mesh
				var node := MultiMeshInstance3D.new()
				node.multimesh = mm
				node.material_override = m
				node.visible = false
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if lod == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(node)
				_nodes[lod].append(node)


func set_range(near_: float, far_: float, shade_: float) -> void:
	near = near_
	far = far_
	shade = shade_
	var soft := minf(near * 0.3, 7.0)
	materials[0].set_shader_parameter("band", Vector4(-2, -1, near - soft, near))
	materials[1].set_shader_parameter("band", Vector4(near - soft, near, far * 0.86, far))
	materials[2].set_shader_parameter("band", Vector4(-2, -1, shade - 6.0, shade))
	_built = Vector3(1e9, 0, 0)


func update_view(cam: Vector3) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_step = 0
		count = 0
	if _step < 3:  # un niveau par image : pas d'à-coup
		_apply(_step)
		_step += 1
		return
	if Vector2(cam.x - _built.x, cam.z - _built.z).length() > 8.0:
		_built = cam
		_task = WorkerThreadPool.add_task(_gather.bind(cam), true, "végétation proche")


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _gather(cam: Vector3) -> void:
	var eye := Vector2(cam.x, cam.z) - origin
	_stamp += 1
	var out: Array = [[], [], []]
	for lod in 3:
		for i in _nodes[lod].size():
			out[lod].append(PackedFloat32Array())
	var home := Vector2i((eye / CELL).floor())
	var span := ceili((far + SLACK) / CELL)
	for j in range(home.y - span, home.y + span + 1):
		for i in range(home.x - span, home.x + span + 1):
			var lo := Vector2(i, j) * CELL
			var gap := (lo - eye).max(eye - lo - Vector2(CELL, CELL)).max(Vector2.ZERO).length()
			if gap > far + SLACK:
				continue
			var key := Vector2i(i, j)
			if not _cells.has(key):
				_cells[key] = [0, _source.call(key)]
			_cells[key][0] = _stamp
			var quarter := (1 if i >= home.x else 0) + (2 if j >= home.y else 0)
			var content: Dictionary = _cells[key][1]
			for m: int in content:
				if gap < near + SLACK:
					_within(content[m], cam, 0.0, near + SLACK, out[0][m])
				_within(content[m], cam, near * 0.7 - SLACK, far + SLACK, out[1][m * 4 + quarter])
				if shade > 0.0 and gap < shade + SLACK:
					_within(content[m], cam, 0.0, shade + SLACK, out[2][m])
	if _cells.size() > 400:
		for key: Vector2i in _cells.keys():
			if _stamp - int(_cells[key][0]) > 20:
				_cells.erase(key)
	_result = [out, cam]


func _within(items: PackedFloat32Array, cam: Vector3, from: float, reach: float, to: PackedFloat32Array) -> void:
	var limit := reach * reach
	var least := maxf(from, 0.0) ** 2
	for i in range(0, items.size(), STRIDE):
		var dx := items[i + 3] - cam.x
		var dy := items[i + 7] - cam.y
		var dz := items[i + 11] - cam.z
		var d := dx * dx + dy * dy + dz * dz
		if d < limit and d >= least:
			to.append_array(items.slice(i, i + STRIDE))


func _apply(lod: int) -> void:
	var out: Array = _result[0]
	var cam: Vector3 = _result[1]
	var eye := Vector2(cam.x, cam.z)
	var home := ((eye - origin) / CELL).floor() * CELL + origin
	var reach := [near, far, shade][lod] as float + SLACK + 12.0
	for i in _nodes[lod].size():
		var node: MultiMeshInstance3D = _nodes[lod][i]
		var buffer: PackedFloat32Array = out[lod][i]
		var n := buffer.size() / STRIDE
		node.visible = n > 0
		if n == 0:
			continue
		var box := AABB(Vector3(eye.x - reach, cam.y - reach, eye.y - reach), Vector3(2 * reach, 2 * reach, 2 * reach))
		if lod == 1:  # quart d'horizon : l'arrière de la caméra n'est pas dessiné
			var x0 := home.x - 12.0 if i % 2 == 1 else eye.x - reach
			var x1 := eye.x + reach if i % 2 == 1 else home.x + 12.0
			var z0 := home.y - 12.0 if i % 4 >= 2 else eye.y - reach
			var z1 := eye.y + reach if i % 4 >= 2 else home.y + 12.0
			box = AABB(Vector3(x0, cam.y - reach, z0), Vector3(x1 - x0, 2 * reach, z1 - z0))
			count += n
		var mm := node.multimesh
		mm.custom_aabb = box
		if mm.instance_count < n or mm.instance_count > n * 3 + 64:
			mm.instance_count = n + n / 4 + 8
		buffer.resize(mm.instance_count * STRIDE)
		mm.buffer = buffer
		mm.visible_instance_count = n


## Ajoute un exemplaire à un tableau au format MultiMesh.
static func push(to: PackedFloat32Array, basis_: Basis, at: Vector3, seed_: float) -> void:
	to.append_array(PackedFloat32Array([
		basis_.x.x, basis_.y.x, basis_.z.x, at.x,
		basis_.x.y, basis_.y.y, basis_.z.y, at.y,
		basis_.x.z, basis_.y.z, basis_.z.z, at.z,
		seed_, 0, 0, 0]))
