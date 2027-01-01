class_name Forest
extends Node3D
## Arbres : vrais modèles près de la caméra, imposteurs jusqu'à l'horizon, sous-bois et rochers.
## Les positions viennent de pipeline/nature.py et restent dans une texture lue par le shader.

const BATCH := 64            ## images par exemplaire, comme dans tree_far.gdshader
## Distances (m) par réglage : modèle fin, moyen, simple, puis imposteurs.
const NEAR := [10.0, 15.0, 22.0, 32.0]
const MID := [32.0, 48.0, 70.0, 110.0]
const LAST := [80.0, 120.0, 170.0, 250.0]
const FAR := [900.0, 1200.0, 1500.0, 2400.0]
const HORIZON := [2600.0, 3600.0, 5200.0, 8000.0]
const SMALL := [45.0, 80.0, 120.0, 170.0]
const LARGE := [130.0, 220.0, 340.0, 480.0]
const SHADE := [0.0, 26.0, 40.0, 70.0]      ## portée des ombres en vraie géométrie
const DENSITY := [0.35, 0.6, 0.85, 1.0]     ## part des plantes du sous-bois
const LABELS := {"roc": "Un rocher", "eboulis": "Un rocher", "berge": "Une pierre", "souche": "Une souche", "chandelle": "Un arbre mort"}

var station: StationData
var solids: Solids
var undergrowth := Undergrowth.new()
var trees := Scatter.new()
var small := Scatter.new()
var large := Scatter.new()

var _quality := 2
var _hard := {}              ## cellules dont les objets durs sont inscrits
var _far: Array[ShaderMaterial] = []
var _far_nodes: Array[Array] = [[], []]
var _shakes: Array[Vector4] = []
var _next := 0
var _bursts: Array[GPUParticles3D] = []
var _sigh := 4.0
var _last_usec := 0


func setup(data: StationData, height_tex: Texture2D) -> void:
	station = data
	undergrowth.setup(data)
	data.undergrowth = undergrowth
	var rock := Palette.station(data.id)
	var dress := func(m: ShaderMaterial) -> void:
		m.set_shader_parameter("height_map", height_tex)
		m.set_shader_parameter("half_size", data.half)
		m.set_shader_parameter("cell", data.cell)
		m.set_shader_parameter("snow_col", Palette.SNOW_LIT)
		m.set_shader_parameter("rock_a", rock.rock_a)
		m.set_shader_parameter("rock_b", rock.rock_b)
		m.set_shader_parameter("twig_tint", load(Models.FOLDER + "rameaux_teinte.res"))
		m.set_shader_parameter("twig_relief", load(Models.FOLDER + "rameaux_relief.res"))
		m.set_shader_parameter("bark_tint", load(Models.FOLDER + "matieres_teinte.jpg"))
		m.set_shader_parameter("bark_relief", load(Models.FOLDER + "matieres_relief.jpg"))
	for s: Scatter in [trees, small, large]:
		s.origin = -data.half
		add_child(s)
	trees.setup(data.nature.models, _tree_cell, dress)
	small.setup(Undergrowth.models(data.id, false), undergrowth.small_cell, dress)
	large.setup(Undergrowth.models(data.id, true), undergrowth.large_cell, dress)
	_shakes.resize(8)
	_shakes.fill(Vector4(0, 0, -100, 0))
	trees.materials[0].set_shader_parameter("lively", true)
	for s: Scatter in [small, large]:
		s.materials[2].set_shader_parameter("shrinks", true)
	_setup_far(dress)
	for i in 4:
		_bursts.append(_burst())
		add_child(_bursts[i])
	set_quality(Save.settings.quality)


func _tree_cell(key: Vector2i) -> Dictionary:
	var out := {}
	var found := station.trees_in(key)
	for i in range(0, found.size(), 4):
		var a := int(found[i + 2])
		var b := int(found[i + 3])
		var m := b >> 3
		if not out.has(m):
			out[m] = PackedFloat32Array()
		var turn := Basis(Vector3.UP, (a % 16) / 16.0 * TAU).scaled(Vector3.ONE * StationData.tree_size(a))
		Scatter.push(out[m], turn, station.ground(found[i], found[i + 1]), ((a % 16) * 8 + b % 8) / 128.0)
	return out


# --- imposteurs ---------------------------------------------------------------

func _setup_far(dress: Callable) -> void:
	var data := ImageTexture.create_from_image(station.tree_image)
	var frames: Array[Vector4] = []
	for model: String in station.nature.models:
		var c: Dictionary = Models.catalogue()[model]
		frames.append(Vector4(c.tile, c.half, c.tall, 0))
	frames.resize(32)
	for lod in 2:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/tree_far.gdshader")
		dress.call(m)
		m.set_shader_parameter("tree_data", data)
		m.set_shader_parameter("atlas_tint", load(Models.FOLDER + "atlas_teinte.res"))
		m.set_shader_parameter("atlas_relief", load(Models.FOLDER + "atlas_relief.res"))
		m.set_shader_parameter("frames", frames)
		m.set_shader_parameter("grow", 1.0 if lod == 0 else 1.45)
		_far.append(m)
	var quads := _quads()
	var pools := {}
	var size: float = station.nature.block
	for b: Array in station.nature.blocks:
		var corner := Vector2(b[0], b[1]) * size - station.half
		var lo := 1e9
		var hi := -1e9
		for i in 5:
			for j in 5:
				var h := station.height_at(corner.x + i * size / 4, corner.y + j * size / 4)
				lo = minf(lo, h)
				hi = maxf(hi, h)
		for lod in 2:
			var n := int(b[3]) if lod == 0 else ceili(int(b[3]) / 3.0)
			var bucket := 1
			while bucket * BATCH < n:  # paliers 1, 2, 3, 4, 6, 8, 12… : peu de MultiMesh, peu de gaspillage
				bucket = bucket * 3 / 2 if bucket > 1 and bucket & (bucket - 1) == 0 else (bucket * 4 / 3 if bucket > 2 else bucket + 1)
			if not pools.has(bucket):
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = quads
				mm.instance_count = bucket
				for i in bucket:
					mm.set_instance_transform(i, Transform3D.IDENTITY)
				pools[bucket] = mm
			var node := MultiMeshInstance3D.new()
			node.multimesh = pools[bucket]
			node.material_override = _far[lod]
			node.position = Vector3(corner.x, 0, corner.y)
			node.custom_aabb = AABB(Vector3(-6, lo - 25, -6), Vector3(size + 12, hi - lo + 70, size + 12))
			node.set_instance_shader_parameter("first", int(b[2]))
			node.set_instance_shader_parameter("count", n)
			if lod == 1:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			_far_nodes[lod].append(node)


func _quads() -> ArrayMesh:
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	for i in BATCH:
		uv.append_array(PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]))
		index.append_array(PackedInt32Array([i * 4, i * 4 + 1, i * 4 + 2, i * 4, i * 4 + 2, i * 4 + 3]))
	var points := PackedVector3Array()
	points.resize(uv.size())
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = points
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh


# --- réglages et vue ----------------------------------------------------------

## Renvoie la distance où la couleur du sol remplace les arbres.
func set_quality(q: int) -> float:
	_quality = q
	_set_ranges(q)
	return HORIZON[q]


func apply_graphics(g: Dictionary) -> void:
	small.density = DENSITY[int(g.vegetation)]
	_set_ranges(int(g.view_distance))
	if solids and undergrowth.fixed == null:   # la station est complète : ses murs et son mobilier sont connus
		undergrowth.fixed = solids.snapshot()
		solids.source = _harden


func _set_ranges(d: int) -> void:
	var shade: float = SHADE[_quality]
	trees.set_range(NEAR[d], MID[d], LAST[d], shade)
	small.set_range(NEAR[d] * 0.6, SMALL[d] * 0.4, SMALL[d], shade * 0.5)
	large.set_range(NEAR[d] * 1.3, MID[d] * 1.2, LARGE[d], shade * 1.6)
	var last: float = LAST[d]
	var far: float = FAR[d]
	var end: float = HORIZON[_quality]
	_far[0].set_shader_parameter("band", Vector4(last * 0.84, last * 0.92, far * 0.92, far))
	_far[0].set_shader_parameter("cast_from", shade - 3.0)
	_far[1].set_shader_parameter("band", Vector4(far * 0.85, far * 0.92, end * 0.85, end))
	for lod in 2:
		for node: MultiMeshInstance3D in _far_nodes[lod]:
			# Godot mesure jusqu'au centre du bloc : son demi-encombrement suffit pour ne perdre aucun arbre.
			var margin := node.custom_aabb.size.length() * 0.5
			node.visibility_range_begin = 0.0 if lod == 0 else maxf(far * 0.85 - margin, 0.0)
			node.visibility_range_end = ([far, end][lod] as float) + margin
			if lod == 0:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _quality > 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Inscrit dans `solids` les objets durs des cellules touchées par une recherche.
func _harden(from: Vector2, to: Vector2) -> void:
	var a := Vector2i(((from + station.half) / Undergrowth.CELL).floor())
	var b := Vector2i(((to + station.half) / Undergrowth.CELL).floor())
	for i in range(a.x, b.x + 1):
		for j in range(a.y, b.y + 1):
			var key := Vector2i(i, j)
			if _hard.has(key):
				continue
			_hard[key] = true
			for part: Array in undergrowth.cell(key).hard:
				_inscribe(part[0], part[1], part[2])


## Volumes d'un exemplaire. Une boîte couchée sur une pente est découpée pour en suivre l'inclinaison ;
## elle est centrée sur sa partie hors de terre.
func _inscribe(model: String, frame: Basis, pos: Vector3) -> void:
	var label: String = LABELS.get(model.get_slice("_", 0), "Un tronc couché")
	var size := frame.y.length()
	for v: Array in Models.volumes(model):
		var high := float(v[-1])
		var low := float(v[-2])
		var mid := (maxf(low, minf(0.0, high)) + high) * 0.5
		var rise := (high - mid) * frame.y.y
		var drop := (mid - low) * frame.y.y
		if v[0] == "rond":
			var c := pos + frame * Vector3(v[1], mid, v[2])
			solids.add_round(c.x, c.z, float(v[3]) * size, c.y - drop, c.y + rise, label)
			continue
		var steps := Vector2i.ONE
		if frame.y.y < 0.97 * size:
			steps = Vector2i(ceili(float(v[3]) * size / 1.6), ceili(float(v[4]) * size / 1.6))
		var side := frame * Vector3(cos(float(v[5])), 0.0, sin(float(v[5])))
		for i in steps.x:
			for j in steps.y:
				var l := Vector2(((i + 0.5) / steps.x - 0.5) * float(v[3]), ((j + 0.5) / steps.y - 0.5) * float(v[4])).rotated(v[5])
				var c := pos + frame * Vector3(float(v[1]) + l.x, mid, float(v[2]) + l.y)
				if c.y + rise > station.height_at(c.x, c.z) + 0.2:   # plus bas, les skis passent dessus
					solids.add_box(c.x, c.z, float(v[3]) * size / steps.x, float(v[4]) * size / steps.y, atan2(side.z, side.x), c.y - drop, c.y + rise, label)


func update_view(cam_pos: Vector3) -> void:
	for s: Scatter in [trees, small, large]:
		s.update_view(cam_pos)
	var now := Time.get_ticks_usec()
	var delta := minf((now - _last_usec) / 1e6, 0.1)
	_last_usec = now
	_brush_past()
	_sigh -= delta
	if _sigh < 0.0:  # de temps en temps, un arbre se déleste seul
		_sigh = randf_range(5.0, 13.0)
		var at := cam_pos + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(12.0, 40.0)
		shed_near(at.x, at.z, 0.7)


# --- neige qui tombe des branches ---------------------------------------------

## Une rafale déleste quelques arbres autour d'un point ; `force` 0..1.
func gust(at: Vector3, force: float) -> void:
	for i in int(1 + force * 3.0):
		shed_near(at.x + randf_range(-30, 30), at.z + randf_range(-30, 30), force)


func shed_near(x: float, z: float, force: float) -> void:
	var best := Vector3.INF
	var gap := 8.0
	for t: Vector3 in station.solids_near(x, z):
		var d := Vector2(t.x - x, t.y - z).length()
		if d < gap:
			gap = d
			best = t
	if best != Vector3.INF:
		_shake(best, force)


## Le skieur frôle un arbre : `station.visitor` est tenu à jour par ses propres collisions.
func _brush_past() -> void:
	if station.visitor == Vector2.INF:
		return
	for t: Vector3 in station.solids_near(station.visitor.x, station.visitor.y):
		if Vector2(t.x, t.y).distance_to(station.visitor) < 2.3 + t.z:
			_shake(t, 1.0)
	station.visitor = Vector2.INF


func _shake(t: Vector3, force: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for s in _shakes:
		if s.x == t.x and s.y == t.y and now - s.z < 20.0:
			return
	_shakes[_next] = Vector4(t.x, t.y, now, force)
	trees.materials[0].set_shader_parameter("shakes", _shakes)
	var burst := _bursts[_next % _bursts.size()]
	_next = (_next + 1) % 8
	burst.position = station.ground(t.x, t.y) + Vector3(0, 3.2, 0)
	burst.amount_ratio = 0.4 + 0.6 * force
	burst.restart()


func _burst() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 1.8
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.75
	p.visibility_aabb = AABB(Vector3(-5, -5, -5), Vector3(10, 11, 10))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(1.4, 2.2, 1.4)
	m.gravity = Vector3(0, -6.0, 0)
	m.initial_velocity_max = 0.8
	m.damping_min = 0.6
	m.damping_max = 1.6
	m.scale_min = 0.4
	m.scale_max = 1.7
	m.angle_max = 180.0
	var curve := CurveTexture.new()
	curve.curve = Curve.new()
	curve.curve.add_point(Vector2(0, 1))
	curve.curve.add_point(Vector2(0.6, 0.8))
	curve.curve.add_point(Vector2(1, 0))
	m.scale_curve = curve
	p.process_material = m
	var chip := BoxMesh.new()
	chip.size = Vector3(0.10, 0.07, 0.09)
	var look := StandardMaterial3D.new()
	look.albedo_color = Palette.SNOW_LIT
	look.roughness = 1.0
	look.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	chip.material = look
	p.draw_pass_1 = chip
	return p
