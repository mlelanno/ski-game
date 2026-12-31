class_name ReliefMaps
extends Node
## Formes du relief (creux, crêtes, ciel visible) et ombre portée des montagnes,
## calculées par la carte graphique : une fois au chargement, puis quand le soleil a tourné.

const SIZE := 1024
const MASK_CELLS := 4         ## mailles du relief par maille de l'écran d'occlusion
const SUN_STEP := 0.1         ## degrés entre deux calculs de l'ombre des montagnes, aux bords très doux

var forms: SubViewport
var shade: SubViewport
var ready_frames := 0
var _last := Vector3.ZERO
var _screen := OccluderInstance3D.new()
var _task := -1


func setup(data: StationData, height_tex: Texture2D) -> void:
	forms = _view(data, height_tex, 0)
	shade = _view(data, height_tex, 1)
	add_child(_screen)
	_task = WorkerThreadPool.add_task(_mask.bind(data), false, "écran d'occlusion")


func _enter_tree() -> void:
	get_viewport().use_occlusion_culling = true


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Relief grossier, toujours sous le vrai sol : ce qu'il cache est derrière une montagne et n'est pas dessiné.
## Bâti hors du fil principal : une seconde de moins au chargement.
func _mask(data: StationData) -> void:
	var nx := (data.cols - 1) / MASK_CELLS
	var nz := (data.rows - 1) / MASK_CELLS
	var low := PackedFloat32Array()   # minimum de chaque maille, bords compris
	low.resize(nx * nz)
	for j in nz:
		for i in nx:
			var least := 1e9
			for r in MASK_CELLS + 1:
				var k := (j * MASK_CELLS + r) * data.cols + i * MASK_CELLS
				for c in MASK_CELLS + 1:
					least = minf(least, data.heights[k + c])
			low[j * nx + i] = least
	var points := PackedVector3Array()
	var index := PackedInt32Array()
	for j in nz + 1:
		for i in nx + 1:
			var a := maxi(i - 1, 0)
			var b := mini(i, nx - 1)
			var up := maxi(j - 1, 0) * nx
			var down := mini(j, nz - 1) * nx
			var y := minf(minf(low[up + a], low[up + b]), minf(low[down + a], low[down + b]))
			points.append(Vector3(i * MASK_CELLS * data.cell - data.half.x, y - 1.5, j * MASK_CELLS * data.cell - data.half.y))
			if i < nx and j < nz:
				var k := j * (nx + 1) + i
				index.append_array(PackedInt32Array([k, k + 1, k + nx + 1, k + 1, k + nx + 2, k + nx + 1]))
	var out := ArrayOccluder3D.new()
	out.set_arrays(points, index)
	_screen.set_deferred("occluder", out)


func _view(data: StationData, height_tex: Texture2D, pass_: int) -> SubViewport:
	var v := SubViewport.new()
	v.size = Vector2i(SIZE, SIZE)
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new()
	rect.size = Vector2(SIZE, SIZE)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/relief_maps.gdshader")
	m.set_shader_parameter("height_lin", height_tex)
	m.set_shader_parameter("half_size", data.half)
	m.set_shader_parameter("cell", data.cell)
	m.set_shader_parameter("pass_", pass_)
	rect.material = m
	v.add_child(rect)
	add_child(v)
	return v


func update_light(to_light: Vector3) -> void:
	ready_frames += 1
	if _last.distance_to(to_light) < deg_to_rad(SUN_STEP):
		return
	_last = to_light
	((shade.get_child(0) as ColorRect).material as ShaderMaterial).set_shader_parameter("to_light", to_light)
	shade.render_target_update_mode = SubViewport.UPDATE_ONCE
