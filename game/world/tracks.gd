class_name Tracks
extends Node3D
## Traces en creux dans la neige. Chaque passage devient un ruban par ski, dessiné vu de dessus dans trois
## cartes de profondeur (proche, moyenne, large) que le shader de terrain creuse vraiment.
## Un passage remplace ce qu'il recouvre au lieu de s'y ajouter : repasser dix fois ne creuse pas une tranchée.
## Les rubans sont gardés pour toute la partie, station par station.
##
## Pour le plan : `lines()` rend la liste des tracés, en mètres (x = est, z = sud).

const STEP := 0.25            ## écart entre deux points (m)
const POINTS := 24            ## points par ruban
const NEAR_METERS := 28.0
const MID_METERS := 112.0
const FAR_METERS := 460.0
const NEAR_SIZE := [1024, 1536, 2048, 3072]   ## 1,4 cm par point en qualité haute : une carre se dessine
const MID_SIZE := [1024, 1024, 2048, 2048]
const FAR_SIZE := [768, 1024, 1536, 2048]
const STANCE := 0.19          ## demi-écart entre les skis (m)
const CAP := 0.22             ## arrondi au bout d'un ruban (m)
const TURN := 0.64            ## cosinus au-delà duquel un demi-tour ouvre un nouveau ruban

class Point:
	var at: Vector2
	var side: Vector2         ## axe en travers du déplacement
	var spread: float         ## écart de chaque ski au milieu
	var half: float           ## demi-largeur du creux
	var depth: float
	var rim: float            ## hauteur du bourrelet
	var out: float            ## côté du bourrelet, -1..1
	var skid: float           ## 0 = carre, 1 = plein travers
	var total: float          ## neige tombée à cet instant
	var opens := false        ## premier point d'une marque seule

class Stroke:
	var points: Array[Point] = []
	var starts := true        ## bouts arrondis ; faux quand le ruban continue le précédent
	var ends := false
	var steps := false        ## marques seules bout à bout : empreintes, traits de patineur, trous de bâton

## Ce qui survit au rechargement d'une station : id -> {strokes, lines}.
static var memory := {}

var station: StationData
var near := SubViewport.new()
var mid := SubViewport.new()
var far := SubViewport.new()
var near_rect := Vector3(0, 0, NEAR_METERS)
var mid_rect := Vector3(0, 0, MID_METERS)
var far_rect := Vector3(0, 0, FAR_METERS)

var _root := Node2D.new()
var _material := ShaderMaterial.new()
var _strokes: Array = []
var _lines: Array[PackedVector2Array] = []
var _live := MeshInstance2D.new()
var _now := Stroke.new()
var _last := Vector2.INF
var _skis: Array = [[], []]   ## trait en cours de chaque ski du patineur
var _travel := Vector2.ZERO
var _dirty := false
var _stale: Array[int] = [999, 999, 999]     ## images depuis le dernier dessin de chaque carte
var _behind: Array[bool] = [true, true, true]   ## la carte a manqué un changement


func setup(data: StationData) -> void:
	station = data
	_material.shader = load("res://shaders/trace.gdshader")
	_material.set_shader_parameter("brush", load("res://textures/pinceau.png"))
	for v: SubViewport in [near, mid, far]:
		v.disable_3d = true
		v.use_hdr_2d = true
		v.transparent_bg = true
		v.render_target_update_mode = SubViewport.UPDATE_ONCE
		v.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
		add_child(v)
	near.add_child(_root)
	mid.world_2d = near.world_2d
	far.world_2d = near.world_2d
	set_quality(2)
	_live.material = _material
	_live.mesh = ArrayMesh.new()
	_root.add_child(_live)
	if not memory.has(data.id):
		memory[data.id] = {"strokes": [], "lines": [] as Array[PackedVector2Array]}
	_strokes = memory[data.id].strokes
	_lines = memory[data.id].lines
	for s: Stroke in _strokes:
		_add_mesh(s)


## Finesse des cartes, 0..3 (`snow_detail` des réglages graphiques).
func set_quality(q: int) -> void:
	var cotes := [NEAR_SIZE[q], MID_SIZE[q], FAR_SIZE[q]]
	var cartes: Array[SubViewport] = [near, mid, far]
	var cadres := [near_rect, mid_rect, far_rect]
	for i in 3:
		if cartes[i].size.x != int(cotes[i]):
			cartes[i].size = Vector2i.ONE * int(cotes[i])
			_dessiner(cartes[i], cadres[i])   # tout de suite : le jeu peut être en pause
			_stale[i] = 999


func apply_graphics(g: Dictionary) -> void:
	set_quality(int(g.snow_detail))


## Tracés de la partie, du plus ancien au plus récent, en mètres (x, z). Lecture seule.
func lines() -> Array[PackedVector2Array]:
	return _lines


## Coupe la trace (saut, téléportation) sans rien effacer.
func cut() -> void:
	for i in 2:
		lift(i)
	_commit(true)
	_now = Stroke.new()
	_last = Vector2.INF
	_travel = Vector2.ZERO


## Voir SnowField.carve(). `total` : neige tombée depuis le début (m). Rend vrai si un point est posé.
func mark(p: Vector3, right: Vector3, edge: float, sink: float, board: bool, total: float, large := 0.0) -> bool:
	if _now.steps or not (_skis[0].is_empty() and _skis[1].is_empty()):
		cut()
	var here := Vector2(p.x, p.z)
	if _last != Vector2.INF:
		var d := here.distance_to(_last)
		if d < STEP:
			return false
		if d > 6.0:
			cut()
	if _last == Vector2.INF:
		_lines.append(PackedVector2Array([here]))
		_last = here
		return true                           # le premier point attend le suivant pour connaître son cap
	var travel := (here - _last).normalized()
	var first := _now.points.is_empty()
	if not first and travel.dot(_travel) < TURN:
		_commit(true)
		_now = Stroke.new()
		first = true
	var line := _lines[-1]
	if line[-1].distance_to(here) > 3.0:
		line.append(here)
		_lines[-1] = line
	if first:
		_now.points.append(_shape(_last, travel, right, edge, sink, board, total, large))
	_now.points.append(_shape(here, travel, right, edge, sink, board, total, large))
	_last = here
	_travel = travel
	_dirty = true
	if _now.points.size() >= POINTS:
		_commit(false)
	return true


## Marque seule, d'un point à l'autre : empreinte ou trou de bâton.
func step(from: Vector2, to: Vector2, sink: float, half: float, total: float) -> void:
	_alone(to)
	var ahead := (to - from).normalized()
	for at: Vector2 in [from, to]:
		var q := _shape(at, ahead, Vector3(-ahead.y, 0, ahead.x), 0.0, sink, false, total)
		q.half = half + 0.02 * smoothstep(0.05, 0.16, sink)
		q.spread = 0.0
		q.opens = at == from
		_now.points.append(q)
	_dirty = true
	if _now.points.size() >= POINTS * 2:
		_commit(true)


## Trait d'un seul ski de patineur, tant qu'il est posé. `edge` : appui sur la carre intérieure, 0..1.
func ski(i: int, at: Vector2, heading: float, edge: float, sink: float, total: float) -> void:
	var line: Array = _skis[i]
	if not line.is_empty() and at.distance_to(line[-1].at) < STEP:
		return
	_alone(at)
	var ahead := Vector2(-sin(heading), -cos(heading))
	var q := _shape(at, ahead, Vector3(-ahead.y, 0, ahead.x), 0.0, sink * (1.0 + 0.8 * edge), false, total)
	q.half = lerpf(0.042, 0.055, edge) + 0.045 * smoothstep(0.05, 0.16, sink)
	q.spread = 0.0
	q.rim += 0.012 * edge
	q.out = (-0.9 if i == 0 else 0.9) * edge
	q.opens = line.is_empty()
	line.append(q)
	_dirty = true


## Le ski quitte la neige : son trait est fini.
func lift(i: int) -> void:
	if _skis[i].size() > 1:
		_now.points.append_array(_skis[i])
	_skis[i].clear()
	if _now.steps and _now.points.size() >= POINTS * 2:
		_commit(true)


## Passe aux marques seules, et note le passage pour le plan.
func _alone(at: Vector2) -> void:
	if not _now.steps:
		cut()
		_now.steps = true
	if _last == Vector2.INF or at.distance_to(_last) > 6.0:
		_lines.append(PackedVector2Array([at]))
		_last = at
	elif _last.distance_to(at) > 3.0:
		var line := _lines[-1]
		line.append(at)
		_lines[-1] = line
		_last = at


## Section de la trace en un point : fine et nette sur la carre, large et peu profonde en dérapage,
## ronde et profonde en poudreuse.
func _shape(at: Vector2, travel: Vector2, right: Vector3, edge: float, sink: float, board: bool, total: float, large := 0.0) -> Point:
	var q := Point.new()
	q.at = at
	q.total = total
	var axis := Vector2(right.x, right.z).normalized()
	var skid := travel.dot(axis)              # sinus de l'angle entre les skis et le déplacement
	q.side = Vector2(-travel.y, travel.x)
	if q.side.dot(axis) < 0.0:
		q.side = -q.side
	q.skid = absf(skid)
	var powder := smoothstep(0.05, 0.16, sink)
	var foot := 0.13 + 0.20 * powder if board else 0.050 + 0.045 * powder
	if large > 0.0:      # chenille de motoneige : demi-largeur imposée
		foot = large
	q.half = foot + (1.45 if board else 1.55) * 0.5 * q.skid * smoothstep(0.06, 0.25, q.skid)
	q.spread = 0.0 if board else STANCE * sqrt(1.0 - q.skid * q.skid)
	# Sur la neige dure le ski racle ; en poudreuse il déplace tout ce qu'il touche.
	q.depth = maxf(sink, 0.010) * lerpf(lerpf(1.0, 0.40, q.skid), 1.0 - 0.3 * q.skid, powder)
	q.rim = clampf(0.004 + q.depth * 0.32 + 0.010 * absf(edge) + q.skid * lerpf(0.030, 0.075, powder), 0.0, 0.14)
	# La neige part vers l'extérieur du virage, ou du côté où l'on dérape.
	q.out = clampf(-edge * 1.1 + skid * 2.5, -0.92, 0.92)
	return q


func _commit(ends: bool) -> void:
	if _now.points.size() < 2:
		return
	_now.ends = ends
	_strokes.append(_now)
	_add_mesh(_now)
	var next := Stroke.new()
	next.steps = _now.steps
	if not next.steps:
		next.starts = false
		next.points.append(_now.points[-1])
	_now = next
	(_live.mesh as ArrayMesh).clear_surfaces()
	_dirty = false
	_behind = [true, true, true]


func _add_mesh(s: Stroke) -> void:
	var n := MeshInstance2D.new()
	n.material = _material
	n.mesh = ArrayMesh.new()
	_build(n.mesh as ArrayMesh, s)
	_root.add_child(n)


func _build(m: ArrayMesh, s: Stroke) -> void:
	m.clear_surfaces()
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var idx := PackedInt32Array()
	var points := s.points
	if s == _now and s.steps:
		points = s.points.duplicate()
		for line: Array in _skis:
			if line.size() > 1:
				points.append_array(line)
	var last := points.size() - 1
	for lane: float in ([0.0] if s.steps else [-1.0, 1.0]):
		var along := 0.0
		var rows := 0
		var base := v.size()
		for i in last + 1:
			var q := points[i]
			var opens := s.steps and q.opens
			var closes := i == last or points[i + 1].opens if s.steps else i == last and s.ends
			if i > 0:
				along += q.at.distance_to(points[i - 1].at)
			var ahead := Vector2(q.side.y, -q.side.x)
			var a := i if opens else maxi(i - 1, 0)
			var b := i if closes else mini(i + 1, last)
			if ahead.dot(points[b].at - points[a].at) < 0.0:
				ahead = -ahead
			var stops := [0.0]
			if opens or (i == 0 and s.starts):
				stops = [-1.0, 0.0]
			elif closes:
				stops = [0.0, 1.0]
			if opens:
				base = v.size()
				rows = 0
			for stop: float in stops:
				var reach := q.half + 0.10 + q.rim * 2.5
				var center := q.at + q.side * (q.spread * lane) + ahead * stop * CAP
				for e: float in [-1.0, 1.0]:
					v.append(center + q.side * (reach * e))
					uv.append(Vector2(reach * e, along + stop * CAP))
					c0.append_array([q.half, q.depth, q.rim, q.out])
					c1.append_array([q.total, q.skid, absf(stop) * reach, 0.0])
				if rows > 0:
					var k := base + rows * 2
					idx.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
				rows += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_CUSTOM0] = c0
	arrays[Mesh.ARRAY_CUSTOM1] = c1
	arrays[Mesh.ARRAY_INDEX] = idx
	var format := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)


## Suit le joueur. Une carte n'est redessinée que si elle a changé, les plus larges moins souvent.
func advance(focus: Vector3) -> void:
	if _dirty and (_now.points.size() > 1 or _skis[0].size() > 1 or _skis[1].size() > 1):
		_build(_live.mesh as ArrayMesh, _now)
		_dirty = false
		_behind = [true, true, true]
	near_rect = _aim(0, near, near_rect, 0.6, 1, focus)
	mid_rect = _aim(1, mid, mid_rect, 10.0, 5, focus)
	far_rect = _aim(2, far, far_rect, 45.0, 20, focus)


## `slack` : distance dont le joueur peut s'écarter du centre ; `wait` : images entre deux dessins.
func _aim(i: int, v: SubViewport, rect: Vector3, slack: float, wait: int, focus: Vector3) -> Vector3:
	_stale[i] += 1
	var moved := maxf(absf(focus.x - rect.x), absf(focus.z - rect.y)) > slack
	# La neige qui tombe recouvre les traces par à-coups invisibles.
	if not moved and not (_behind[i] and _stale[i] >= wait) and _stale[i] < 40:
		return rect
	_stale[i] = 0
	_behind[i] = false
	if moved:
		var texel := rect.z / v.size.x * 4.0   # au pixel près, pour ne pas trembler
		rect = Vector3(snappedf(focus.x, texel), snappedf(focus.z, texel), rect.z)
	_dessiner(v, rect)
	return rect


func _dessiner(v: SubViewport, rect: Vector3) -> void:
	if not v.is_inside_tree():
		return   # réglage fait avant l'entrée en scène : _aim() dessinera
	var k := v.size.x / rect.z
	v.canvas_transform = Transform2D(Vector2(k, 0), Vector2(0, k), (Vector2.ONE * rect.z * 0.5 - Vector2(rect.x, rect.y)) * k)
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
