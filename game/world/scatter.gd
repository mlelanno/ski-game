class_name Scatter
extends Node3D
## Objets proches de la caméra, par cellules de 64 m. Les cellules sont préparées dans un fil séparé,
## puis réunies en un MultiMesh par modèle, niveau de détail et quart d'horizon : Godot écarte les
## quarts qui sont derrière la caméra.

const CELL := 64.0
const HASTE := 60      ## millisecondes de composition avant de montrer ce qui est déjà prêt
const SLACK := 12.0   ## avance prise sur le déplacement de la caméra
const STRIDE := 16    ## transformation (12) + données libres (4)
const LEVELS := 4     ## trois niveaux de détail, puis les ombres seules
const SHADE := 3
const WIDE := 13.0    ## débord des plus grands arbres hors de leur pied

var materials: Array[ShaderMaterial] = []   ## un par niveau
var count := 0                              ## exemplaires en place, pour les mesures
var origin := Vector2.ZERO                  ## coin de la cellule (0, 0)
var density := 1.0                          ## part des exemplaires montrés, hors objets durs

var _reach := PackedFloat32Array([24.0, 60.0, 140.0, 40.0])   ## fin de chaque niveau
var _from := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])         ## début de chaque niveau
var _source: Callable                       ## (Vector2i) -> Dictionary {modèle: PackedFloat32Array}
var _nodes: Array[Array] = [[], [], [], []]
var _cells := {}
var _task := -1
var _step := LEVELS                         ## niveau à poser à la prochaine image
var _result: Array = []
var _built := Vector3(1e9, 0, 0)
var _stamp := -1
var _partial := false                       ## des cellules lointaines restent à composer


## `models` : noms des modèles ; `source` est appelée hors du fil principal.
func setup(models: Array, source: Callable, shader_setup: Callable) -> void:
	_source = source
	for level in LEVELS:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/tree.gdshader")
		shader_setup.call(m)
		m.set_shader_parameter("detail", level < 2)
		materials.append(m)
		for model: String in models:
			var mesh := Models.mesh(model, 1 if level == SHADE else level)
			for quarter in 4:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_custom_data = true
				mm.mesh = mesh
				var node := MultiMeshInstance3D.new()
				node.multimesh = mm
				node.material_override = m
				node.visible = false
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if level == SHADE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(node)
				_nodes[level].append(node)


## Fin de chaque niveau de détail, puis portée des ombres vraies, en mètres.
func set_range(near: float, mid: float, far: float, shade: float) -> void:
	_reach = PackedFloat32Array([near, mid, far, shade])
	# Le niveau suivant apparaît dans la première moitié de la bande, le précédent part dans la seconde.
	var a := minf(near * 0.3, 6.0)
	var b := minf(mid * 0.2, 10.0)
	_from = PackedFloat32Array([0.0, near - a, mid - b, 0.0])
	materials[0].set_shader_parameter("band", Vector4(-2, -1, near - a * 0.5, near))
	materials[1].set_shader_parameter("band", Vector4(near - a, near - a * 0.5, mid - b * 0.5, mid))
	materials[2].set_shader_parameter("band", Vector4(mid - b, mid - b * 0.5, far * 0.92, far))
	materials[SHADE].set_shader_parameter("band", Vector4(-2, -1, shade - 6.0, shade))
	refresh()


## Refait la pose à la prochaine image, même sans déplacement de la caméra.
func refresh() -> void:
	_built = Vector3(1e9, 0, 0)


## Tout ce qui entoure ce point est en place.
func settled(cam: Vector3) -> bool:
	return _task < 0 and _step >= LEVELS and not _partial and Vector2(cam.x - _built.x, cam.z - _built.z).length() <= SLACK * 0.5


func update_view(cam: Vector3) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_step = 0
		count = 0
	if _step < LEVELS:  # un niveau par image : pas d'à-coup
		_apply(_step)
		_step += 1
		return
	if _partial or Vector2(cam.x - _built.x, cam.z - _built.z).length() > SLACK * 0.5:
		_built = cam
		_task = WorkerThreadPool.add_task(_gather.bind(cam), true, "végétation proche")


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _gather(cam: Vector3) -> void:
	var eye := Vector2(cam.x, cam.z) - origin
	_stamp += 1
	var out: Array = [[], [], [], []]
	for level in LEVELS:
		for i in _nodes[level].size():
			out[level].append(PackedFloat32Array())
	var home := Vector2i((eye / CELL).floor())
	var far := _reach[2] + SLACK
	var span := ceili(far / CELL)
	var near: Array[Vector3] = []   # distance, puis case : les plus proches d'abord
	for j in range(home.y - span, home.y + span + 1):
		for i in range(home.x - span, home.x + span + 1):
			var lo := Vector2(i, j) * CELL
			var gap := (lo - eye).max(eye - lo - Vector2(CELL, CELL)).max(Vector2.ZERO).length()
			if gap <= far:
				near.append(Vector3(gap, i, j))
	near.sort()
	var start := Time.get_ticks_msec()
	_partial = false
	for c in near:
		var key := Vector2i(int(c.y), int(c.z))
		if not _cells.has(key):
			if Time.get_ticks_msec() - start > HASTE:
				_partial = true
				continue
			_cells[key] = [0, _source.call(key)]
		_cells[key][0] = _stamp
		var content: Dictionary = _cells[key][1]
		for m: int in content:
			_share(content[m], cam, m * 4, c.x, out)
	if _cells.size() > 400:
		for key: Vector2i in _cells.keys():
			if _stamp - int(_cells[key][0]) > 20:
				_cells.erase(key)
	_result = [out, cam]


## Répartit les exemplaires d'un modèle par niveau et quart d'horizon ; `gap` : distance de leur cellule.
func _share(items: PackedFloat32Array, cam: Vector3, slot: int, gap: float, out: Array) -> void:
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	for level in LEVELS:
		lo.append(maxf(_from[level] - SLACK, 0.0) ** 2 if _from[level] > 0.0 else -1.0)
		hi.append((_reach[level] + SLACK) ** 2 if _reach[level] > 0.0 and gap < _reach[level] + SLACK else -1.0)
	for i in range(0, items.size(), STRIDE):
		if density < 1.0 and items[i + 15] < 0.5 and fmod(items[i + 12] * 91.7, 1.0) > density:
			continue
		var dx := items[i + 3] - cam.x
		var dy := items[i + 7] - cam.y
		var dz := items[i + 11] - cam.z
		var d := dx * dx + dy * dy + dz * dz
		if d > hi[2] and d > hi[SHADE]:
			continue
		var place := slot + (1 if dx >= 0.0 else 0) + (2 if dz >= 0.0 else 0)
		for level in LEVELS:
			if d < hi[level] and d >= lo[level]:
				# Sans « as » : la conversion ferait une copie, et l'ajout serait perdu.
				out[level][place].append_array(items.slice(i, i + STRIDE))


func _apply(level: int) -> void:
	var out: Array = _result[0]
	var cam: Vector3 = _result[1]
	var reach := _reach[level] + SLACK + WIDE
	for i in _nodes[level].size():
		var node: MultiMeshInstance3D = _nodes[level][i]
		var buffer: PackedFloat32Array = out[level][i]
		var n := buffer.size() / STRIDE
		node.visible = n > 0
		if n == 0:
			continue
		if level < SHADE:
			count += n
		var x := cam.x - (WIDE if i % 2 == 1 else reach)
		var z := cam.z - (WIDE if i % 4 >= 2 else reach)
		var mm := node.multimesh
		mm.custom_aabb = AABB(Vector3(x, cam.y - reach, z), Vector3(reach + WIDE, 2.0 * reach + 30.0, reach + WIDE))
		if mm.instance_count < n or mm.instance_count > n * 3 + 64:
			mm.instance_count = n + n / 4 + 8
		buffer.resize(mm.instance_count * STRIDE)
		mm.buffer = buffer
		mm.visible_instance_count = n


## Ajoute un exemplaire à un tableau au format MultiMesh. `stiff` : posé selon son propre axe, le shader
## ne plie pas son pied sur la pente ; `layer` : couche de roche ; `always` : montré à toute densité.
static func push(to: PackedFloat32Array, basis_: Basis, at: Vector3, seed_: float, stiff := false, layer := 0, always := false) -> void:
	to.append_array(PackedFloat32Array([
		basis_.x.x, basis_.y.x, basis_.z.x, at.x,
		basis_.x.y, basis_.y.y, basis_.z.y, at.y,
		basis_.x.z, basis_.y.z, basis_.z.z, at.z,
		seed_, 1.0 if stiff else 0.0, layer, 1.0 if always else 0.0]))
