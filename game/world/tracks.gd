class_name Tracks
extends Node3D
## Traces en creux dans la neige. Chaque passage devient un ruban, dessiné vu de dessus dans deux
## cartes de profondeur (une fine autour du joueur, une large) que le shader de terrain creuse vraiment.
## Les rubans sont gardés pour toute la partie, station par station.
##
## Pour le plan : `lines()` rend la liste des tracés, en mètres (x = est, z = sud).

const STEP := 0.45            ## écart entre deux points (m)
const POINTS := 24            ## points par ruban
const NEAR_SIZE := 1024
const FAR_SIZE := 1536
const NEAR_METERS := 46.0
const FAR_METERS := 460.0
const MARGIN := 0.42          ## place laissée aux bourrelets (m)

## Ce qui survit au rechargement d'une station : id -> {strokes, lines}.
static var memory := {}

var station: StationData
var near := SubViewport.new()
var far := SubViewport.new()
var near_rect := Vector3(0, 0, NEAR_METERS)
var far_rect := Vector3(0, 0, FAR_METERS)

var _root := Node2D.new()
var _material := ShaderMaterial.new()
var _strokes: Array = []                     ## rubans finis : Array[Array de points]
var _lines: Array[PackedVector2Array] = []
var _live := MeshInstance2D.new()
var _points: Array = []                      ## [centre, axe latéral, écart, demi-largeur, creux, bourrelet, côté, total]
var _last := Vector3.INF
var _dirty := false
var _age := 999                              ## images depuis le dernier dessin de la grande carte


func setup(data: StationData) -> void:
	station = data
	_material.shader = load("res://shaders/trace.gdshader")
	_material.set_shader_parameter("brush", load("res://textures/pinceau.png"))
	for v: SubViewport in [near, far]:
		v.disable_3d = true
		v.use_hdr_2d = true
		v.transparent_bg = true
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		v.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
		add_child(v)
	near.size = Vector2i.ONE * NEAR_SIZE
	far.size = Vector2i.ONE * FAR_SIZE
	near.add_child(_root)
	far.world_2d = near.world_2d
	_live.material = _material
	_live.mesh = ArrayMesh.new()
	_root.add_child(_live)
	if not memory.has(data.id):
		memory[data.id] = {"strokes": [], "lines": [] as Array[PackedVector2Array]}
	_strokes = memory[data.id].strokes
	_lines = memory[data.id].lines
	for s: Array in _strokes:
		_add_mesh(s)


func set_quality(q: int) -> void:
	near.size = Vector2i.ONE * (NEAR_SIZE if q > 0 else NEAR_SIZE / 2)
	far.size = Vector2i.ONE * (FAR_SIZE if q > 1 else FAR_SIZE / 2)
	_age = 999


## Tracés de la partie, du plus ancien au plus récent, en mètres (x, z). Lecture seule.
func lines() -> Array[PackedVector2Array]:
	return _lines


## Coupe la trace (saut, téléportation) sans rien effacer.
func cut() -> void:
	_commit()
	_points.clear()
	_last = Vector3.INF


## Voir SnowField.carve(). `total` : neige tombée depuis le début (m). Rend vrai si un point est posé.
func mark(p: Vector3, right: Vector3, edge: float, sink: float, board: bool, total: float) -> bool:
	if _last != Vector3.INF:
		var d := Vector2(p.x - _last.x, p.z - _last.z).length()
		if d < STEP:
			return false
		if d > 6.0:
			cut()
	var here := Vector2(p.x, p.z)
	var side := Vector2(right.x, right.z).normalized()
	var skid := 0.0
	if _last == Vector3.INF:
		_lines.append(PackedVector2Array([here]))
	else:
		# Dérapage = angle entre le déplacement réel et l'axe des skis.
		var travel := (here - Vector2(_last.x, _last.z)).normalized()
		skid = travel.dot(side)
		var across := Vector2(-travel.y, travel.x)
		side = across if across.dot(side) >= 0.0 else -across
		var line := _lines[-1]
		if line[-1].distance_to(here) > 3.0:
			line.append(here)
			_lines[-1] = line
	_last = p
	var turned := absf(skid)
	var length := 1.55 if board else 1.65
	var half := (0.13 if board else 0.05) + length * 0.5 * turned
	var spread := 0.0 if board else 0.19 * sqrt(1.0 - turned * turned)
	var deep := sink > 0.13                       # en poudreuse, les deux skis ouvrent un seul sillon
	var cut_depth := maxf(sink, 0.0) * (1.0 - turned * 0.35) + (0.030 * absf(edge) + 0.012) * (1.0 - turned)
	if deep:
		half = maxf(half, 0.24)
		spread *= 0.35
	else:
		half = maxf(half - 0.02 * absf(edge), 0.04)
	var rim := clampf(0.012 + sink * 0.30 + absf(edge) * 0.035 + turned * 0.07, 0.0, 0.16)
	# Le bourrelet part vers l'extérieur du virage, ou du côté où l'on dérape.
	var out := clampf(-edge * 1.3 + skid * 2.5, -0.9, 0.9)
	_points.append([here, side, spread, half, cut_depth, rim, out, total])
	_dirty = true
	if _points.size() >= POINTS:
		_commit()
	return true


func _commit() -> void:
	if _points.size() < 2:
		return
	var s := _points.duplicate()
	_strokes.append(s)
	_add_mesh(s)
	_points = [s[-1]]
	(_live.mesh as ArrayMesh).clear_surfaces()
	_dirty = false


func _add_mesh(points: Array) -> void:
	var n := MeshInstance2D.new()
	n.material = _material
	n.mesh = ArrayMesh.new()
	_build(n.mesh as ArrayMesh, points)
	_root.add_child(n)


func _build(m: ArrayMesh, points: Array) -> void:
	m.clear_surfaces()
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var idx := PackedInt32Array()
	for lane: float in [-1.0, 1.0]:
		var base := v.size()
		for i in points.size():
			var q: Array = points[i]
			var reach: float = q[3] + MARGIN
			var mid: Vector2 = q[0] + q[1] * (q[2] * lane)
			for s: float in [-1.0, 1.0]:
				v.append(mid + q[1] * (reach * s))
				uv.append(Vector2(reach * s, 0.0))
				# Deux skis se partagent le creux quand leurs rubans se recouvrent.
				var share: float = clampf(0.5 + q[2] / maxf(q[3] * 2.0, 0.01), 0.5, 1.0)
				c0.append_array([q[3], q[4] * share, q[5] * share, q[6]])
				c1.append(q[7])
			if i > 0:
				var k := base + i * 2
				idx.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_CUSTOM0] = c0
	arrays[Mesh.ARRAY_CUSTOM1] = c1
	arrays[Mesh.ARRAY_INDEX] = idx
	var format := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)


## Recentre les deux cartes sur le point suivi, au pixel près pour ne pas trembler.
func advance(focus: Vector3) -> void:
	var changed := _dirty and _points.size() > 1
	if changed:
		_build(_live.mesh as ArrayMesh, _points)
		_dirty = false
	near_rect = _aim(near, NEAR_METERS, focus)
	var old := far_rect
	far_rect = _aim(far, FAR_METERS, focus)
	# La grande carte n'est redessinée que si elle change ; la neige qui tombe la recouvre par à-coups invisibles.
	_age += 1
	if changed or old != far_rect or _age > 30:
		_age = 0
		far.render_target_update_mode = SubViewport.UPDATE_ONCE


func _aim(v: SubViewport, meters: float, focus: Vector3) -> Vector3:
	var texel := meters / v.size.x * 4.0
	var c := Vector2(snappedf(focus.x, texel), snappedf(focus.z, texel))
	var k := v.size.x / meters
	v.canvas_transform = Transform2D(Vector2(k, 0), Vector2(0, k), (Vector2.ONE * meters * 0.5 - c) * k)
	return Vector3(c.x, c.y, meters)
