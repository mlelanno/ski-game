class_name WaterFx
extends Node3D
## Ce qui bouge : découpe du terrain, rides sur l'eau, fissures, plaques flottantes, brume et éclats.

const CUT_SIDE := 256.0
const CUT_PX := 1024
const FOCUS := 110.0
const RIPPLE_SIDE := 36.0
const MAX_CRACKS := 48
const MAX_FLOES := 24

var water: Water
var ripples_on := true
var floes: Array[Dictionary] = []
var _cut := SubViewport.new()
var _cut_root := Node2D.new()
var _cut_center := Vector2(INF, INF)
var _cut_dirty := true
var _waves: Array[SubViewport] = []
var _wave_mats: Array[ShaderMaterial] = []
var _wave_center := Vector2(INF, INF)
var _wave_i := 0
var _wave_time := 0.0
var _wave_left := 0.0               ## secondes de calcul restantes sans nouvelle vague
var _hits := PackedVector4Array()
var _cracks: Array[MeshInstance3D] = []
var _mat_crack := ShaderMaterial.new()
var _floe_mm: Array[MultiMesh] = []
var _shards: GPUParticles3D
var _drops: GPUParticles3D
var _mat_mist: StandardMaterial3D


func setup(w: Water) -> void:
	water = w
	_cut.size = Vector2i(CUT_PX, CUT_PX)
	_cut.disable_3d = true
	_cut.transparent_bg = true
	_cut.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_cut.add_child(_cut_root)
	add_child(_cut)
	for i in 2:
		var v := SubViewport.new()
		v.size = Vector2i(256, 256)
		v.disable_3d = true
		v.use_hdr_2d = true
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var quad := ColorRect.new()
		quad.size = Vector2(256, 256)
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/rides.gdshader")
		m.set_shader_parameter("side", RIPPLE_SIDE)
		quad.material = m
		v.add_child(quad)
		add_child(v)
		_waves.append(v)
		_wave_mats.append(m)
	_mat_crack.shader = load("res://shaders/fissure.gdshader")
	for i in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = WaterMesh.model("plaque_%d" % (i + 1))
		mm.instance_count = MAX_FLOES
		mm.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = water.mat_floe
		node.custom_aabb = AABB(Vector3(-20000, -500, -20000), Vector3(40000, 7000, 40000))
		add_child(node)
		_floe_mm.append(mm)
	_drops = _burst(Color(0.90, 0.97, 1.0), 0.045, 260)
	_shards = _burst(Color(0.62, 0.86, 0.92), 0.075, 160)


func _burst(col: Color, size: float, amount: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.3
	p.emitting = false
	p.one_shot = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-20000, -500, -20000), Vector3(40000, 7000, 40000))
	var m := ParticleProcessMaterial.new()
	m.gravity = Vector3(0, -9.8, 0)
	m.angular_velocity_min = -300.0
	m.angular_velocity_max = 300.0
	var curve := CurveTexture.new()
	curve.curve = Curve.new()
	curve.curve.add_point(Vector2(0, 1))
	curve.curve.add_point(Vector2(1, 0.2))
	m.scale_curve = curve
	p.process_material = m
	var kit := MeshKit.new()
	kit.cone(Vector3(0, -size, 0), size, 0.0, size * 2.0, 4, col)
	p.draw_pass_1 = kit.mesh()
	p.material_override = MeshKit.paint()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## Embruns au pied d'une chute : bouffées larges et fines, portées par le vent.
func make_mist(width: float, tall: float) -> GPUParticles3D:
	if _mat_mist == null:
		_mat_mist = StandardMaterial3D.new()
		_mat_mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_mist.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_mat_mist.vertex_color_use_as_albedo = true
		_mat_mist.proximity_fade_enabled = true
		_mat_mist.proximity_fade_distance = 1.5
		var g := GradientTexture2D.new()
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(1.0, 0.5)
		g.gradient = Gradient.new()
		g.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.30), Color(1, 1, 1, 0)])
		g.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		_mat_mist.albedo_texture = g
	var p := GPUParticles3D.new()
	p.amount = 60
	p.lifetime = 5.0
	p.preprocess = 5.0
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(width * 0.4, 0.3, width * 0.4)
	m.direction = Vector3.UP
	m.spread = 50.0
	m.initial_velocity_min = 0.4
	m.initial_velocity_max = clampf(tall * 0.06, 0.7, 1.8)
	m.gravity = Vector3(0, -0.05, 0)
	m.scale_min = 2.0
	m.scale_max = 5.0
	m.angle_max = 360.0
	var ramp := GradientTexture1D.new()
	ramp.gradient = Gradient.new()
	ramp.gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.09), Color(1, 1, 1, 0)])
	ramp.gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	m.color_ramp = ramp
	p.process_material = m
	var quad := QuadMesh.new()
	quad.material = _mat_mist
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-15, -5, -15), Vector3(30, 25, 30))
	p.visibility_range_end = 400.0
	return p


## `light` : éclairement d'un sol plat. Traits et brume n'ont pas d'ombrage : ils renvoient cette lumière, de jour comme de nuit.
func set_light(light: Vector3) -> void:
	_mat_crack.set_shader_parameter("light_level", light * 0.85)
	if _mat_mist:
		_mat_mist.albedo_color = Color(light.x, light.y, light.z).linear_to_srgb()


# ---------------------------------------------------------------- découpe du terrain

func redraw_cut() -> void:
	_cut_dirty = true


func advance_cut(focus: Vector2) -> void:
	RenderingServer.global_shader_parameter_set("water_cut_focus", Vector4(focus.x, focus.y, FOCUS, 0))
	if not _cut_dirty and focus.distance_to(_cut_center) < 14.0:
		return
	_cut_dirty = false
	_cut_center = focus.snapped(Vector2(4, 4))
	for c in _cut_root.get_children():
		_cut_root.remove_child(c)
	var box := Rect2(_cut_center - Vector2.ONE * CUT_SIDE * 0.5, Vector2.ONE * CUT_SIDE)
	for l in water.lakes:
		if l.rect.intersects(box):
			_cut_root.add_child(l.stencil)
	for r in water.reaches:
		if r.node and r.center.distance_to(_cut_center) < CUT_SIDE * 0.71 + r.radius:
			_cut_root.add_child(r.draw_stencil())
	var k := CUT_PX / CUT_SIDE
	_cut_root.transform = Transform2D(Vector2(k, 0), Vector2(0, k), -box.position * k)
	_cut.render_target_update_mode = SubViewport.UPDATE_ONCE
	var on := 1.0 if _cut_root.get_child_count() > 0 else 0.0
	var rect := Vector4(_cut_center.x, _cut_center.y, CUT_SIDE, on)
	RenderingServer.global_shader_parameter_set("water_cut", _cut.get_texture())
	RenderingServer.global_shader_parameter_set("water_cut_rect", rect)
	for m in _wave_mats:
		m.set_shader_parameter("cut", _cut.get_texture())
		m.set_shader_parameter("cut_rect", rect)


# ---------------------------------------------------------------- rides

## Enfonce (ou soulève) la surface : les ondes partent toutes seules.
func ripple(p: Vector2, radius: float, height: float) -> void:
	if _hits.size() < 12:
		_hits.append(Vector4(p.x, p.y, radius, height))
	_wave_left = 9.0


func _advance_waves(delta: float, focus: Vector2) -> void:
	if not ripples_on or _wave_left <= 0.0:
		if _wave_center.x != INF:
			_wave_center = Vector2(INF, INF)
			water.set_all("ripple_rect", Vector4.ZERO)
		return
	_wave_left -= delta
	_wave_time += delta
	if _wave_time < 1.0 / 61.0:
		return
	_wave_time = fmod(_wave_time, 1.0 / 60.0)
	var px := RIPPLE_SIDE / 256.0
	var c := focus.snapped(Vector2(px, px))
	var shift := Vector2.ZERO if _wave_center.x == INF else (c - _wave_center) / RIPPLE_SIDE
	if _wave_center.x == INF:
		shift = Vector2(10, 10)   # repart d'une eau calme
	_wave_center = c
	var m := _wave_mats[_wave_i]
	m.set_shader_parameter("before", _waves[1 - _wave_i].get_texture())
	m.set_shader_parameter("center", c)
	m.set_shader_parameter("shift", shift)
	m.set_shader_parameter("hit_count", _hits.size())
	_hits.resize(12)
	m.set_shader_parameter("hits", _hits)
	_hits = PackedVector4Array()
	_waves[_wave_i].render_target_update_mode = SubViewport.UPDATE_ONCE
	water.set_all("ripple_tex", _waves[_wave_i].get_texture())
	water.set_all("ripple_rect", Vector4(c.x, c.y, RIPPLE_SIDE, 1.0))
	_wave_i = 1 - _wave_i


# ---------------------------------------------------------------- fissures

## Étoile de fissures qui court dans la glace depuis `at`, puis reste.
func crack(at: Vector3, power: float, lake: WaterLake) -> void:
	var rng := RandomNumberGenerator.new()
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var rays := 4 + int(power * 4.0)
	var start := rng.randf() * TAU
	var todo: Array = []             # point, cap, longueur, distance déjà courue, force
	var seen := {}                   # traits déjà posés, rangés par mètre carré
	var others: Array[Dictionary] = [seen]
	for c in _cracks:
		if c.get_aabb().grow(9.0).has_point(Vector3(at.x, c.get_aabb().get_center().y, at.z)):
			others.append(c.get_meta("traits"))
	for i in rays:
		todo.append([Vector2(at.x, at.z), start + TAU * (i + rng.randf_range(-0.3, 0.3)) / rays, rng.randf_range(0.5, 1.0) * (1.5 + power * 6.5), 0.0, 1.0])
	var far_ := 0.0
	while not todo.is_empty():
		var t: Array = todo.pop_back()
		var p: Vector2 = t[0]
		var home: float = t[1]       # la glace casse droit : le trait zigzague autour de son cap
		var turn := 1.0 if rng.randf() < 0.5 else -1.0
		var left: float = t[2]
		var run: float = t[3]
		var force: float = t[4]
		var total := left
		var was := 1.0 - 0.94 * water.snow_on(p.x, p.y, lake.sample(p.x, p.y))
		while left > 0.0:
			var step := rng.randf_range(0.25, 0.80)
			turn = -turn
			var a := home + turn * rng.randf_range(0.04, 0.40)
			var q := p + Vector2(cos(a), sin(a)) * step
			var k0 := force * maxf(left / total, 0.0)
			var k1 := force * maxf((left - step) / total, 0.0)
			var on := lake.sample(q.x, q.y)
			if on.x < 0.2 or on.y > WaterLake.OPEN_AT:   # s'arrête à la rive et à l'eau libre
				break
			if _crosses(p.lerp(q, 0.12), q + (q - p) * 0.35, others):   # une fissure s'arrête avant d'en fermer une autre
				break
			var spot := Vector2i(((p + q) * 0.5).floor())
			seen.get_or_add(spot, []).append([p, q])
			var bare := 1.0 - 0.94 * water.snow_on(q.x, q.y, on)
			_crack_piece(verts, cols, uvs, idx, p, q, at.y + 0.012, run, run + step, Vector2(k0, k1), Vector2(was, bare))
			was = bare
			p = q
			run += step
			left -= step
			if rng.randf() < 0.17 and k1 > 0.2 and todo.size() < 30:
				todo.append([p, home + rng.randf_range(0.45, 0.95) * (1.0 if rng.randf() < 0.5 else -1.0), left * rng.randf_range(0.3, 0.7), run, k1 * 0.7])
		far_ = maxf(far_, run)
	if verts.is_empty():
		return
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	norms.fill(Vector3.UP)
	var node := WaterMesh.instance(WaterMesh.pack(verts, norms, cols, uvs, idx), _mat_crack, false)
	node.visibility_range_end = 120.0
	node.set_meta("traits", seen)
	add_child(node)
	node.set_instance_shader_parameter("reach", 0.0)
	create_tween().tween_method(func(r: float) -> void: node.set_instance_shader_parameter("reach", r), 0.2, far_ + 0.8, 0.25 + far_ * 0.07).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_cracks.append(node)
	if _cracks.size() > MAX_CRACKS:
		_cracks.pop_front().queue_free()


static func _crosses(p: Vector2, q: Vector2, others: Array[Dictionary]) -> bool:
	var c := Vector2i(((p + q) * 0.5).floor())
	for seen in others:
		for j in range(-1, 2):
			for i in range(-1, 2):
				for s: Array in seen.get(c + Vector2i(i, j), []):
					if Geometry2D.segment_intersects_segment(p, q, s[0], s[1]) != null:
						return true
	return false


## L'eau libre efface les traits tracés sur la glace disparue.
func clear_cracks(p: Vector2, radius: float) -> void:
	for c in _cracks:
		if c.get_aabb().grow(radius).has_point(Vector3(p.x, c.get_aabb().get_center().y, p.y)):
			c.set_instance_shader_parameter("hole", Vector3(p.x, p.y, radius))


func _crack_piece(verts: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, idx: PackedInt32Array, p: Vector2, q: Vector2, y: float, r0: float, r1: float, k: Vector2, bare: Vector2) -> void:
	var d := (q - p).normalized()
	var s0 := Vector2(d.y, -d.x) * (0.004 + 0.020 * k.x)
	var s1 := Vector2(d.y, -d.x) * (0.004 + 0.020 * k.y)
	var base := verts.size()
	for v: Vector2 in [p + s0, p - s0, q + s1, q - s1]:
		verts.append(Vector3(v.x, y, v.y))
	for f: Vector2 in [Vector2(k.x, bare.x), Vector2(k.x, bare.x), Vector2(k.y, bare.y), Vector2(k.y, bare.y)]:
		cols.append(Color(0, 0, 0, (0.35 + 0.65 * f.x) * f.y))
	uvs.append_array([Vector2(r0, 0), Vector2(r0, 0), Vector2(r1, 0), Vector2(r1, 0)])
	for v: Vector2 in [p, p, q, q]:
		verts.append(Vector3(v.x, y - 0.002, v.y))
	for f: float in [k.x * bare.x, k.x * bare.x, k.y * bare.y, k.y * bare.y]:
		cols.append(Color(1, 0, 0, f))
	uvs.append_array([Vector2(r0, 0), Vector2(r0, 1), Vector2(r1, 0), Vector2(r1, 1)])
	for o: int in [base, base + 4]:
		idx.append_array([o, o + 2, o + 1, o + 1, o + 2, o + 3])


# ---------------------------------------------------------------- plaques flottantes

## `reach` : la plaque descend le courant ; sinon elle flotte dans un trou de `lake`.
func add_floe(at: Vector3, size: float, lake: WaterLake, reach: WaterReach) -> void:
	if floes.size() >= MAX_FLOES:
		floes.pop_front()
	floes.append({"p": Vector2(at.x, at.z), "y": at.y, "v": Vector2.ZERO, "a": randf() * TAU, "w": randf_range(-0.3, 0.3),
		"tilt": Vector2.ZERO, "tv": Vector2.ZERO, "size": size, "kind": randi() % 3, "lake": lake, "reach": reach})


func push_floes(p: Vector2, vel: Vector2, force: float) -> void:
	for f in floes:
		var to: Vector2 = f.p - p
		var d := to.length()
		if d < 3.5:
			var k := (1.0 - d / 3.5) * force
			f.v += (to.normalized() * 1.3 + vel * 0.12) * k / (0.4 + f.size)
			f.tv += to.normalized() * k * 1.6
			f.w += randf_range(-1.0, 1.0) * k


func _advance_floes(delta: float, focus: Vector2) -> void:
	var count := PackedInt32Array([0, 0, 0])
	var i := 0
	while i < floes.size():
		var f := floes[i]
		if f.p.distance_to(focus) > 260.0 or (f.reach and not f.reach.node):
			floes.remove_at(i)
			continue
		i += 1
		var pull := Vector2.ZERO
		if f.reach:
			var r: WaterReach = f.reach
			var k := r.index_at(f.p.x, f.p.y)
			if k < 0 or k > r.axis.size() - 3:
				var next := water.beside(r, 1)
				if next and next.node:   # la plaque continue dans le tronçon suivant
					k = maxi(next.index_at(f.p.x, f.p.y), 0)
				else:                    # partie sous la neige ou au loin : elle revient par l'amont, hors de vue
					next = r
					while water.beside(next, -1) and water.beside(next, -1).node:
						next = water.beside(next, -1)
					k = 0
					f.p = next.axis[0]
					f.y = next.y[0]
					f.v = Vector2.ZERO
				r = next
				f.reach = r
			pull = (r.dir[k] * r.speed[k] * 0.55 - f.v) * 1.5 + (r.axis[k] - f.p) * 0.25
			f.y = lerpf(f.y, r.y[k], minf(delta * 5.0, 1.0))
		else:
			pull = f.v * -0.7
			var s: Vector3 = f.lake.sample(f.p.x, f.p.y)
			if s.y < WaterLake.OPEN_AT + 0.10:   # bord de glace : la plaque rebondit
				var e := 0.4
				var g := Vector2(f.lake.sample(f.p.x + e, f.p.y).y - s.y, f.lake.sample(f.p.x, f.p.y + e).y - s.y)
				pull += g.normalized() * 1.4
		f.v += pull * delta
		f.p += f.v * delta
		f.w *= 1.0 - delta * 0.6
		f.a += f.w * delta
		f.tv += (-f.tilt * 14.0 - f.tv * 1.8) * delta
		f.tilt += f.tv * delta
		var t: Vector2 = f.tilt.limit_length(0.4)
		var bob := sin(Time.get_ticks_msec() * 0.0013 + f.size * 40.0) * 0.012
		var b := Basis(Vector3(t.y, 0, -t.x).normalized(), t.length()) if t.length() > 0.001 else Basis.IDENTITY
		var n: int = count[f.kind]
		count[f.kind] = n + 1
		_floe_mm[f.kind].set_instance_transform(n, Transform3D(b * Basis(Vector3.UP, f.a).scaled(Vector3.ONE * f.size), Vector3(f.p.x, f.y + bob, f.p.y)))
	for k in 3:
		_floe_mm[k].visible_instance_count = count[k]


# ---------------------------------------------------------------- éclats

func splash(at: Vector3, power: float, ice: bool) -> void:
	var p := _shards if ice else _drops
	for i in int((14 if ice else 34) * clampf(power, 0.2, 1.5)):
		var a := randf() * TAU
		var v := Vector3(cos(a) * randf_range(0.4, 2.4), randf_range(1.2, 5.0), sin(a) * randf_range(0.4, 2.4)) * sqrt(power)
		var b := Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, 0)) * randf_range(0.5, 1.7)
		p.emit_particle(Transform3D(b, at + Vector3(cos(a), 0.05, sin(a)) * 0.3), v, Color.WHITE, Color.WHITE, 7)


func advance(delta: float, focus: Vector3) -> void:
	_advance_waves(delta, Vector2(focus.x, focus.z))
	_advance_floes(delta, Vector2(focus.x, focus.z))


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("water_cut_rect", Vector4(0, 0, 1, 0))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and water:   # empreintes hors de l'arbre au moment de quitter
		for o: Object in water.lakes + water.reaches:
			var s: Node2D = o.get("stencil")
			if is_instance_valid(s) and s.get_parent() == null:
				s.free()
