class_name PlanScene
extends Control
## Le plan peint en relief : une petite scène 3D à part, dessinée seulement quand la vue change,
## et par-dessus l'encre (pistes, remontées, noms) tracée en 2D, toujours nette.
## La vue tient en cinq valeurs : point visé, largeur de terrain visible, cap, inclinaison, champ.

static var shared: PlanScene       ## une seule peinture en mémoire, prêtée au menu ou à la carte

const FOV := 24.0
const PITCH := 0.96               ## 55° : les montagnes se dressent, les pistes restent lisibles
const LABEL_TICK := 0.14
const BADGES := 5200.0            ## en dessous, chaque remontée porte son pictogramme
const RUN_PRIORITY := {"rouge": 0.2, "noire": 0.25, "bleue": 0.2, "verte": 0.2, "itineraire": 0.0, "liaison": -1.0}

var data: PlanData
var target := Vector3.ZERO
var span := 6000.0                ## mètres visibles en hauteur, au centre
var yaw := 0.0                    ## 0 = nord en haut
var pitch := PITCH
var fov := FOV
var shift := Vector2.ZERO         ## décale le point visé, en fraction d'écran

var ink_alpha := 1.0
var ink_reveal := 1.0             ## part des tracés déjà posés (chargement)
var show_names := true
var names_max := 70
var wide_span := 0.0             ## vue d'ouverture : autour d'elle, moins de noms et plus d'air
var keep_out: Array[Rect2] = []   ## zones prises par l'interface : aucun nom dessous
var hover := -1                   ## piste survolée
var hover_lift := -1
var marker := Vector3.INF         ## destination choisie
var pin := Vector3.INF            ## repère posé par le joueur
var player := Vector3.INF
var player_yaw := 0.0
var trail: Array[PackedVector3Array] = []

var _vp := SubViewport.new()
var _cam := Camera3D.new()
var _env := Environment.new()
var _relief := MeshInstance3D.new()
var _far := MeshInstance3D.new()
var _houses := MultiMeshInstance3D.new()
var _rect := TextureRect.new()
var _under := PlanLines.new(true)
var _over := PlanLines.new(false)
var _wires := Control.new()
var _ink := Control.new()
var _dirty := true
var _labels: Array[Dictionary] = []
var _label_wait := 0.0
var _view := Transform3D.IDENTITY
var _focal := 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.handle_input_locally = false
	add_child(_vp)
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_cam.environment = _env
	_vp.add_child(_cam)
	for n: Node3D in [_relief, _far, _houses]:
		_vp.add_child(n)
	_rect.texture = _vp.get_texture()
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UiKit.full(_rect))
	add_child(UiKit.full(_under))
	_wires.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wires.draw.connect(_paint_wires)
	add_child(UiKit.full(_wires))
	add_child(UiKit.full(_over))
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.draw.connect(_paint_ink)
	add_child(UiKit.full(_ink))
	resized.connect(refresh)
	visibility_changed.connect(refresh)


## Installe la peinture commune chez celui qui l'affiche, tout au fond.
static func take(owner_: Control) -> PlanScene:
	if not is_instance_valid(shared):
		shared = PlanScene.new()
	var from := shared.get_parent()
	if from != owner_:
		if from:
			from.remove_child(shared)
		owner_.add_child(shared)
		owner_.move_child(shared, 0)
		UiKit.full(shared)
	shared.modulate.a = 1.0
	shared.hover = -1
	shared.hover_lift = -1
	shared.marker = Vector3.INF
	shared.pin = Vector3.INF
	shared.player = Vector3.INF
	shared.trail = []
	shared.show_names = true
	shared.ink_alpha = 1.0
	shared.ink_reveal = 1.0
	shared.wide_span = 0.0
	for l in shared._labels:
		l.on = false
		l.alpha = 0.0
	shared.refresh()
	return shared


func show_station(p: PlanData) -> void:
	if data == p:
		return
	data = p
	PlanData.keep(p)
	var tone := Palette.station(p.id)
	_env.background_color = _haze(tone)
	var grid: int = [384, 560, 760, 960][int(Save.settings.quality)]
	_relief.mesh = _plane(p.half * 2.0, grid)
	_relief.material_override = _material(tone, p.height_tex, p.surface_tex, p.half, p.cell)
	_relief.custom_aabb = AABB(Vector3(-p.half.x, -1000, -p.half.y), Vector3(p.half.x * 2.0, 9000, p.half.y * 2.0))
	var h: Dictionary = p.doc.horizon
	var far_half := Vector2.ONE * (int(h.n) - 1) * float(h.cell) * 0.5
	_far.mesh = _plane(far_half * 2.0, int(h.n) - 1)
	var m := _material(tone, p.horizon_tex, null, far_half, float(h.cell))
	m.set_shader_parameter("far_land", 1.0)
	m.set_shader_parameter("hole", p.half)
	_far.material_override = m
	_far.custom_aabb = AABB(Vector3(-far_half.x, -4000, -far_half.y), Vector3(far_half.x * 2.0, 12000, far_half.y * 2.0))
	_build_houses(tone)
	var lines := PlanLines.build(p)
	_under.show_meshes(lines)
	_over.show_meshes(lines)
	_collect_labels()
	refresh()


func _haze(tone: Dictionary) -> Color:
	return (tone.haze as Color).lerp(Palette.SNOW_HALF, 0.35)


func _plane(size_: Vector2, quads: int) -> PlaneMesh:
	var m := PlaneMesh.new()
	m.size = size_
	m.subdivide_width = quads - 1
	m.subdivide_depth = quads - 1
	return m


static func paint(m: ShaderMaterial, id: String, doc: Dictionary) -> void:
	var tone := Palette.station(id)
	var colors := {"lit_col": Palette.SNOW_LIT.lerp(Color.WHITE, 0.35), "half_col": Palette.SNOW_HALF, "shade_col": tone.shade,
		"deep_col": Palette.SNOW_DEEP.lerp(tone.shade, 0.25), "rock_a": tone.rock_a, "rock_b": tone.rock_b,
		"pine_a": Palette.SPRUCE, "pine_b": Palette.SPRUCE_LIT, "birch_a": Palette.BARK.lerp(tone.shade, 0.35),
		"birch_b": Palette.STONE.lerp(Palette.BIRCH, 0.35), "ice_col": Palette.SNOW_SHADE.lerp(Color("7fd0d8"), 0.5).lerp(Color.WHITE, 0.25)}
	for k: String in colors:
		var c: Color = colors[k]
		m.set_shader_parameter(k, Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("birch", float((doc.forest as Dictionary).get("birch", 0.0)))
	m.set_shader_parameter("treeline", (float(doc.treeline_m) - float(doc.base_alt)) * float(doc.exaggeration))


func _material(tone: Dictionary, h: Texture2D, s: Texture2D, half: Vector2, cell: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://ui/plan_relief.gdshader")
	paint(m, data.id, data.doc)
	var z := _haze(tone)
	m.set_shader_parameter("haze_col", Vector3(z.r, z.g, z.b))
	m.set_shader_parameter("height_map", h)
	if s:
		m.set_shader_parameter("surface_map", s)
		if data.water_tex:
			m.set_shader_parameter("water_map", data.water_tex)
			m.set_shader_parameter("has_water", 1.0)
	m.set_shader_parameter("half_size", half)
	m.set_shader_parameter("cell", cell)
	return m


## Les vrais bâtiments, à leur vraie place : murs clairs, toit à deux pans.
func _build_houses(tone: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall := Palette.WOOD_NEW.lerp(Palette.PAPER, 0.25)
	var dark := Palette.WOOD_OLD.lerp(tone.shade, 0.3)
	var roof := Palette.VERMILION.lerp(Palette.WOOD_OLD, 0.35)
	var a := Vector3(-0.5, 0, -0.5)
	var b := Vector3(0.5, 0, -0.5)
	var c := Vector3(0.5, 0, 0.5)
	var d := Vector3(-0.5, 0, 0.5)
	var u := Vector3(0, 0.6, 0)
	var r0 := Vector3(-0.5, 1.0, 0)
	var r1 := Vector3(0.5, 1.0, 0)
	for f: Array in [[[d, c, c + u, d + u], wall], [[b, a, a + u, b + u], dark], [[a, d, d + u, r0, a + u], wall], [[c, b, b + u, r1, c + u], dark],
			[[d + u, c + u, r1, r0], roof], [[b + u, a + u, r0, r1], roof.darkened(0.3)]]:
		var q: Array = f[0]
		st.set_color(f[1])
		for i in range(1, q.size() - 1):
			for v: Vector3 in [q[0], q[i + 1], q[i]]:
				st.add_vertex(v)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	var list: Array = data.doc.buildings
	mm.instance_count = list.size()
	for i in list.size():
		var h: Array = list[i]
		var basis_ := Basis(Vector3.UP, -float(h[4])).scaled_local(Vector3(maxf(h[2], 9.0), float(h[5]) * 1.5, maxf(h[3], 8.0)))
		mm.set_instance_transform(i, Transform3D(basis_, Vector3(h[0], data.height(h[0], h[1]) - 1.0, h[1])))
	_houses.multimesh = mm


# ---------------------------------------------------------------- vue

func refresh() -> void:
	_dirty = true


func distance() -> float:
	return span * 0.5 / tan(deg_to_rad(fov) * 0.5)


func pose() -> Dictionary:
	return {"target": target, "span": span, "yaw": yaw, "pitch": pitch, "fov": fov, "shift": shift}


func put_pose(p: Dictionary) -> void:
	target = p.target
	span = p.span
	yaw = p.yaw
	pitch = p.pitch
	fov = p.fov
	shift = p.get("shift", Vector2.ZERO)
	_dirty = true


## Passage d'une vue à l'autre en puissances : aussi régulier de près que de loin.
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var s := exp(lerpf(log(a.span), log(b.span), t))
	var k := t if is_equal_approx(a.span, b.span) else clampf((s - float(a.span)) / (float(b.span) - float(a.span)), 0.0, 1.0)
	return {"target": (a.target as Vector3).lerp(b.target, k), "span": s, "yaw": lerp_angle(a.yaw, b.yaw, smoothstep(0.0, 1.0, t)),
		"pitch": lerpf(a.pitch, b.pitch, smoothstep(0.0, 0.8, t)), "fov": lerpf(a.fov, b.fov, t),
		"shift": (a.get("shift", Vector2.ZERO) as Vector2).lerp(b.get("shift", Vector2.ZERO), t)}


## Retrouve la vue équivalente d'une caméra du jeu, pour partir exactement de la même image.
static func pose_of(cam: Camera3D, ahead := 14.0) -> Dictionary:
	var f := -cam.global_basis.z
	return {"target": cam.global_position + f * ahead, "span": 2.0 * ahead * tan(deg_to_rad(cam.fov) * 0.5),
		"yaw": atan2(-f.x, -f.z), "pitch": asin(clampf(-f.y, -1.0, 1.0)), "fov": cam.fov}


func camera_transform() -> Transform3D:
	var f := Vector3(-sin(yaw) * cos(pitch), -sin(pitch), -cos(yaw) * cos(pitch))
	var b := Basis.looking_at(f, Vector3.UP if absf(f.y) < 0.999 else Vector3(-sin(yaw), 0, -cos(yaw)))
	var side := Vector3.ZERO
	if shift != Vector2.ZERO:
		side = -b.x * shift.x * span * size.x / maxf(size.y, 1.0) - b.y * shift.y * span
	return Transform3D(b, target - f * distance() + side)


## Vue d'ensemble : regarder vers l'amont, comme les vrais plans, quand la montagne a un côté net.
## `core` laisse les itinéraires non damés hors du cadre s'ils en débordent.
func home(margin := 1.04, core := false) -> Dictionary:
	var up := Vector2.ZERO
	var total := 0.0
	for l in data.lifts:
		var d: Vector3 = l.points[-1] - l.points[0]
		up += Vector2(d.x, d.z)
		total += Vector2(d.x, d.z).length()
	var turn := atan2(-up.x, -up.y) if total > 0.0 and up.length() > total * 0.3 else 0.0
	turn = snappedf(turn, PI / 4.0)
	var box := AABB(data.lifts[0].points[0], Vector3.ZERO) if not data.lifts.is_empty() else AABB()
	for r in data.runs:
		box = box.merge(r.box)
	for l in data.lifts:
		box = box.expand(l.points[0]).expand(l.points[-1])
	var c := box.get_center()
	var s := absf(sin(turn))
	var k := absf(cos(turn))
	var wide := box.size.x * k + box.size.z * s
	var deep := box.size.x * s + box.size.z * k
	var need := maxf(deep * sin(PITCH) + box.size.y * cos(PITCH), wide * size.y / maxf(size.x, 1.0)) * margin
	var out := {"target": Vector3(c.x, data.height(c.x, c.z), c.z), "span": need, "yaw": turn, "pitch": PITCH, "fov": FOV}
	return _fit(out, margin, core)


## Resserre et recentre une vue sur ce que les pistes et remontées occupent vraiment à l'écran.
func _fit(p: Dictionary, margin: float, core: bool) -> Dictionary:
	var before := pose()
	for i in 3:
		put_pose(p)
		_aim()
		var box := Rect2(to_screen(p.target), Vector2.ZERO)
		for r in data.runs:
			if core and r.difficulty == "itineraire":
				continue
			for line: PackedVector3Array in r.lod[2]:
				for q in _flat(line):
					box = box.expand(q)
		for l in data.lifts:
			for q in _flat(PackedVector3Array([l.points[0], l.points[-1]])):
				box = box.expand(q)
		var off := (box.get_center() - size * 0.5) * float(p.span) / size.y
		var t: Vector3 = p.target + Vector3(cos(yaw), 0, -sin(yaw)) * off.x + Vector3(sin(yaw), 0, cos(yaw)) * off.y / sin(pitch)
		p.target = Vector3(t.x, data.height(t.x, t.z), t.z)
		p.span *= maxf(box.size.y / size.y, box.size.x / size.x) * margin
	put_pose(before)
	_aim()
	return p


func _aim() -> void:
	_view = camera_transform().affine_inverse()
	_focal = size.y * 0.5 / tan(deg_to_rad(fov) * 0.5)


func whole(margin := 1.04) -> float:
	var high := data.half.y * 2.0 * sin(PITCH)
	var wide := data.half.x * 2.0 * size.y / maxf(size.x, 1.0)
	return maxf(high, wide) * margin


func _process(delta: float) -> void:
	if data == null or not is_visible_in_tree():
		if _vp.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_label_wait -= delta
	if _dirty:
		_dirty = false
		_apply()
		_place_lines()
		_wires.queue_redraw()
		_ink.queue_redraw()
	if show_names and ink_alpha > 0.4:
		if _label_wait <= 0.0:
			_label_wait = LABEL_TICK
			_place_labels()
		var fresh := 4             # dessiner cinquante noms neufs d'un coup se verrait
		for l in _labels:
			var goal := 1.0 if l.on else 0.0
			if l.alpha != goal:
				if l.alpha == 0.0:
					if fresh == 0:
						continue
					fresh -= 1
				l.alpha = move_toward(l.alpha, goal, delta / UiKit.time(0.16))
				_ink.queue_redraw()


func _apply() -> void:
	var px := size * get_viewport().get_final_transform().get_scale()
	if int(Save.settings.quality) == 0:
		px *= 0.75
	var want := Vector2i(maxi(16, int(px.x)), maxi(16, int(px.y)))
	if _vp.size != want:
		_vp.size = want
	var xf := camera_transform()
	var d := distance()
	_cam.transform = xf
	_cam.fov = fov
	_cam.near = clampf(d * 0.02, 0.1, 400.0)
	_cam.far = 140000.0
	_aim()
	for n: MeshInstance3D in [_relief, _far]:
		var m := n.material_override as ShaderMaterial
		m.set_shader_parameter("up_dir", Vector2(-sin(yaw), -cos(yaw)))
		m.set_shader_parameter("squash", clampf(sin(pitch), 0.35, 1.0))
		m.set_shader_parameter("view_size", float(_vp.size.y))
		m.set_shader_parameter("haze_from", d * 1.12 + 2500.0)
		m.set_shader_parameter("haze_to", d * 1.75 + 14000.0)
	_houses.visible = span < 7000.0
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func to_screen(p: Vector3) -> Vector2:
	var v := _view * p
	if v.z > -0.1:
		return Vector2(-1e5, -1e5)
	return size * 0.5 + Vector2(v.x, -v.y) * (_focal / -v.z)


## Point du sol sous l'écran : on descend le rayon jusqu'au relief.
func to_ground(s: Vector2) -> Vector3:
	var xf := camera_transform()
	var ray := (xf.basis * Vector3((s.x - size.x * 0.5) / _focal, -(s.y - size.y * 0.5) / _focal, -1.0)).normalized()
	if ray.y > -0.02:
		return target
	var p := xf.origin
	var y := target.y
	for i in 7:
		p = xf.origin + ray * ((y - xf.origin.y) / ray.y)
		y = lerpf(y, data.height(p.x, p.z), 0.75)
	return Vector3(p.x, y, p.z)


# ---------------------------------------------------------------- encre

func _flat(line: PackedVector3Array) -> PackedVector2Array:
	var local := _view * line
	var out := PackedVector2Array()
	var mid := size * 0.5
	for v in local:
		if v.z < -0.5:
			var k := _focal / -v.z
			out.append(Vector2(mid.x + v.x * k, mid.y - v.y * k))
	return out


func _seen(box: AABB, zone := Rect2(Vector2.ZERO, size)) -> bool:
	var c := _view * box.get_center()
	if c.z > -1.0:
		return false
	var k := _focal / -c.z
	var r := box.size.length() * 0.5 * k + 20.0
	var p := size * 0.5 + Vector2(c.x, -c.y) * k
	return zone.grow(r).has_point(p)


## Pictogrammes des remontées : pas dès la vue d'ouverture, déjà chargée.
func _badges() -> bool:
	return span < (minf(BADGES, wide_span * 0.8) if wide_span > 0.0 else BADGES)


func _near() -> float:
	return clampf(inverse_lerp(9000.0, 1500.0, span), 0.0, 1.0)


func _run_width() -> float:
	return lerpf(2.4, 7.0, _near())


func _place_lines() -> void:
	var dim := hover >= 0
	var values := {
		"view": Projection(_view), "screen": size, "focal": _focal, "width": _run_width(), "reveal": ink_reveal,
		# Par paliers, pour que les tirets ne glissent pas pendant le zoom.
		"metres_px": pow(2.0, roundf(log(span / maxf(size.y, 1.0)) / log(2.0) * 2.0) * 0.5),
		"streams": 2.0 if span < 4500.0 else (1.0 if span < 9000.0 else 0.0),
		"ink": 0.7 if dim else 1.0, "halo": Color(UiKit.SNOW, 0.9),
	}
	for l: PlanLines in [_under, _over]:
		l.visible = ink_alpha > 0.01
		l.modulate.a = ink_alpha
		l.lod = 0 if span < 2600.0 else (1 if span < 7500.0 else 2)
		l.put(values)


func _paint_wires() -> void:
	if data == null or ink_alpha <= 0.01:
		return
	_wires.modulate.a = ink_alpha
	_paint_lifts(_wires, _near(), hover >= 0)


func _paint_ink() -> void:
	if data == null or ink_alpha <= 0.01:
		return
	var c := _ink
	c.modulate.a = ink_alpha
	var w := _run_width()
	if bool(Save.settings.get("color_shapes", false)):
		for i in ceili(data.runs.size() * ink_reveal):
			var r := data.runs[i]
			if i != hover and _seen(r.box):
				for line: PackedVector3Array in r.lod[2]:
					_beads(c, _flat(line), r.difficulty, lerpf(6.0, 9.0, _near()))
	if hover >= 0 and hover < data.runs.size():
		var r := data.runs[hover]
		for line: PackedVector3Array in r.lines:
			var p := _flat(line)
			if p.size() > 1:
				c.draw_polyline(p, UiKit.INK, w + 11.0, true)
				c.draw_polyline(p, UiKit.HERE, w + 7.0, true)
				_stroke(c, p, r.difficulty, w + 1.0, 1.0)
				_arrows(c, p)
	for line: PackedVector3Array in data.liaisons:    # itinéraires du jeu, jamais confondus avec une vraie piste
		_dashes(c, _flat(line), Color(UiKit.INK, 0.75), maxf(1.8, w * 0.45), 3.0, 5.0)
	for line in trail:
		var p := _flat(line)
		if p.size() > 1:
			c.draw_polyline(p, Color(UiKit.SNOW, 0.8), 4.2, true)
			c.draw_polyline(p, UiKit.PLAYER, 2.0, true)
	if marker != Vector3.INF:
		var m := to_screen(marker)
		c.draw_circle(m, 13.0, UiKit.INK, false, 6.0, true)
		c.draw_circle(m, 13.0, UiKit.HERE, false, 3.0, true)
	if show_names:
		_paint_labels(c)
	if pin != Vector3.INF:
		UiKit.draw_pin(c, to_screen(pin), 38.0)
	if player != Vector3.INF:
		_paint_player(c)


func _stroke(c: Control, p: PackedVector2Array, difficulty: String, w: float, alpha: float) -> void:
	var col := Color(UiKit.run_color(difficulty), alpha)
	match difficulty:
		"itineraire":
			_dashes(c, p, col, w * 0.9, w * 2.6 + 3.0, w * 1.5 + 2.0)
		"liaison":
			_dashes(c, p, Color(UiKit.INK, alpha * 0.55), maxf(1.4, w * 0.35), 3.0, 5.0)
		_:
			c.draw_polyline(p, col, w, true)


func _dashes(c: Control, p: PackedVector2Array, col: Color, w: float, on: float, off: float) -> void:
	var out := PackedVector2Array()
	var pen := on
	var down := true
	for i in p.size() - 1:
		var a := p[i]
		var b := p[i + 1]
		var left := a.distance_to(b)
		if left > 4000.0:
			continue
		while left > 0.01:
			var step := minf(pen, left)
			var n := a.move_toward(b, step)
			if down:
				out.append(a)
				out.append(n)
			a = n
			left -= step
			pen -= step
			if pen <= 0.01:
				down = not down
				pen = on if down else off
	if out.size() > 1:
		c.draw_multiline(out, col, w, true)


## Formes de difficulté semées le long du tracé (réglage pour le daltonisme).
func _beads(c: Control, p: PackedVector2Array, difficulty: String, r: float) -> void:
	if difficulty == "liaison":
		return
	var gap := 70.0
	for i in p.size() - 1:
		var d := p[i].distance_to(p[i + 1])
		while gap < d:
			var q := p[i].lerp(p[i + 1], gap / d)
			if Rect2(Vector2.ZERO, size).has_point(q):
				UiKit.draw_difficulty(c, difficulty, q, r)
			gap += 150.0
		gap -= d


func _arrows(c: Control, p: PackedVector2Array) -> void:
	var gap := 40.0
	for i in p.size() - 1:
		var d := p[i].distance_to(p[i + 1])
		while gap < d:
			var q := p[i].lerp(p[i + 1], gap / d)
			var f := (p[i + 1] - p[i]) / d
			var n := f.orthogonal()
			c.draw_polyline(PackedVector2Array([q - f * 4 + n * 4, q + f * 2, q - f * 4 - n * 4]), UiKit.SNOW, 2.0, true)
			gap += 90.0
		gap -= d


func _paint_lifts(c: Control, near: float, dim: bool) -> void:
	var count := ceili(data.lifts.size() * ink_reveal)
	var a := 0.7 if dim else 1.0
	for i in count:
		var l := data.lifts[i]
		var p := _flat(l.points)
		if p.size() < 2:
			continue
		var here := i == hover_lift
		var col := Color(UiKit.LIFT, 1.0 if here else a)
		if here:
			c.draw_polyline(p, UiKit.HERE, 8.0, true)
		else:
			c.draw_polyline(p, Color(UiKit.SNOW, 0.6 * a), 4.0, true)
		c.draw_polyline(p, col, lerpf(1.5, 2.4, near), true)
		var r := lerpf(3.0, 6.0, near)
		for q: Vector2 in [p[0], p[-1]]:
			c.draw_rect(Rect2(q - Vector2.ONE * (r + 1.5), Vector2.ONE * (r + 1.5) * 2.0), Color(UiKit.SNOW, a))
			c.draw_rect(Rect2(q - Vector2.ONE * r, Vector2.ONE * r * 2.0), col)
		if _badges():
			var m := to_screen((l.points[0] as Vector3).lerp(l.points[-1], 0.5))
			var half := 14.0
			c.draw_rect(Rect2(m - Vector2.ONE * half, Vector2.ONE * half * 2.0), Color(UiKit.INK, a))
			UiKit.draw_icon(c, l.kind, m - Vector2.ONE * 9.5, 19.0, Color(UiKit.SNOW, a))


func _paint_player(c: Control) -> void:
	var m := to_screen(player)
	var ahead := to_screen(player + Vector3(-sin(player_yaw), 0, -cos(player_yaw)) * span * 0.02)
	var f := (ahead - m).normalized() if ahead.distance_to(m) > 0.01 else Vector2.UP
	var n := f.orthogonal()
	var shape := PackedVector2Array([m + f * 19, m - f * 11 + n * 12, m - f * 5, m - f * 11 - n * 12])
	var edge := shape.duplicate()
	edge.append(shape[0])
	c.draw_polyline(edge, UiKit.SNOW, 7.0, true)
	c.draw_colored_polygon(shape, UiKit.PLAYER)
	c.draw_polyline(edge, UiKit.INK, 2.0, true)


# ---------------------------------------------------------------- noms

func _collect_labels() -> void:
	_labels.clear()
	var tops := 0.0
	for p in data.places:
		if p.kind == "sommet":
			tops = maxf(tops, p.alt)
	for p in data.places:
		var top: bool = p.kind == "sommet"
		var ice: bool = p.kind in ["glacier", "cascade", "lac"]
		var prio := 2.0 - (tops - float(p.alt)) / 700.0 if top else (0.5 if ice else (0.15 if p.kind in ["refuge", "panorama"] else -0.2))
		_label(p.name, "sommet" if top else ("eau" if ice else "lieu"), [p.pos], prio, 1e9 if top else (9000.0 if ice else 4200.0),
			{"icon": p.kind, "sub": UiKit.metres(p.alt) if top else ""})
	for s in data.streams:
		if s.name != "":
			_label(s.name, "torrent", [_along(s.points, 0.5), _along(s.points, 0.25), _along(s.points, 0.75)], -0.1 if s.river else -0.6, 4500.0, {})
	var seen := {}
	for i in data.runs.size():
		var r := data.runs[i]
		if r.name == "":
			continue
		var line: PackedVector3Array = r.lines[0]
		var at: Array = []
		for t: float in [0.5, 0.34, 0.66, 0.2, 0.8]:
			at.append(_along(line, t))
		var again := int(seen.get(r.name, 0))
		seen[r.name] = again + 1
		_label(r.name, "piste", at, 0.9 + float(r.info.length_m) / 2600.0 + float(RUN_PRIORITY.get(r.difficulty, 0.0)) - again * 0.7, 12000.0,
			{"difficulty": r.difficulty, "run": i})
	for i in data.lifts.size():
		var l := data.lifts[i]
		if l.name == "":
			continue
		var pts: PackedVector3Array = l.points
		_label(l.name, "remontee", [_along(pts, 0.5), _along(pts, 0.3), _along(pts, 0.7)], 0.35 + float(l.info.length_m) / 5000.0, 5200.0, {"lift": i})
	_labels.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.prio > b.prio)


func _label(content: String, style: String, at: Array, prio: float, far: float, more: Dictionary) -> void:
	var f: Font
	var px := 19
	var col := UiKit.INK
	match style:
		"sommet":
			f = UiKit.display()
			px = 27
		"eau", "torrent":
			f = UiKit.italic()
			col = Palette.SNOW_DEEP.darkened(0.25)
		"piste":
			f = UiKit.font(700)
			col = UiKit.run_color(more.difficulty).darkened(0.32)
		"remontee":
			f = UiKit.font(600)
			px = 18
		_:
			f = UiKit.font(600)
			px = 18
	var w := f.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var sub: String = more.get("sub", "")
	if sub != "":
		w += 6.0 + UiKit.font(600).get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	_labels.append({"text": content, "style": style, "font": f, "px": px, "color": col, "at": at, "prio": prio, "far": far, "w": w,
		"sub": sub, "more": more, "on": false, "alpha": 0.0, "slot": Vector2i(-1, 0), "anchor": Vector3.ZERO, "off": Vector2.ZERO})


static func _along(line: PackedVector3Array, t: float) -> Vector3:
	var total := 0.0
	for i in line.size() - 1:
		total += line[i].distance_to(line[i + 1])
	var want := total * t
	for i in line.size() - 1:
		var d := line[i].distance_to(line[i + 1])
		if want <= d:
			return line[i].lerp(line[i + 1], want / maxf(d, 0.01))
		want -= d
	return line[-1]


## Pose les noms du plus important au moins important ; un nom qui en toucherait un autre attend.
func _place_labels() -> void:
	var airy := clampf(inverse_lerp(0.45, 0.85, span / wide_span), 0.0, 1.0) if wide_span > 0.0 else 0.0
	var most := roundi(lerpf(names_max, 28.0, airy))
	var air := lerpf(5.0, 18.0, airy)
	var used: Array[Rect2] = []
	for k in keep_out:
		used.append(k.grow(8.0))
	if player != Vector3.INF:
		used.append(Rect2(to_screen(player), Vector2.ZERO).grow(22.0))
	if pin != Vector3.INF:
		used.append(Rect2(to_screen(pin) - Vector2(6, 40), Vector2(34, 46)))
	if _badges():
		for l in data.lifts:
			used.append(Rect2(to_screen((l.points[0] as Vector3).lerp(l.points[-1], 0.5)), Vector2.ZERO).grow(15.0))
	var area := Rect2(Vector2.ZERO, size).grow(-10.0)
	var placed := 0
	for l in _labels:
		var was: bool = l.on
		var chosen: bool = (hover >= 0 and l.more.get("run", -1) == hover) or (hover_lift >= 0 and l.more.get("lift", -1) == hover_lift)
		l.on = false
		if placed >= most or span > float(l.far) or chosen:
			continue                   # le nom choisi est déjà dans la fiche
		var slots: Array[Vector2i] = []
		if was:
			slots.append(l.slot)       # un nom déjà lu ne change pas de place sans raison
		for a in (l.at as Array).size():
			for side in 4:
				slots.append(Vector2i(a, side))
		for s in slots:
			var p := to_screen(l.at[s.x])
			if not area.has_point(p):
				continue
			var box := _box(l, p, s.y)
			var icon: bool = l.style in ["sommet", "eau", "lieu"]
			if not area.encloses(box) or _hits(used, box) or (icon and _hits(used, Rect2(p, Vector2.ZERO).grow(11.0))):
				continue
			l.on = true
			l.slot = s
			l.anchor = l.at[s.x]
			l.off = box.position - p
			used.append(box.grow(air))
			if icon:
				used.append(Rect2(p, Vector2.ZERO).grow(11.0))
			placed += 1
			break


func _box(l: Dictionary, p: Vector2, side: int) -> Rect2:
	var w: float = l.w
	var h := float(l.px) + 3.0
	var gap := 13.0
	if l.style == "sommet" and side == 0:
		side = 2
	elif l.style == "sommet" and side == 2:
		side = 0
	match side:
		0: return Rect2(p.x + gap, p.y - h * 0.5, w, h)
		1: return Rect2(p.x - gap - w, p.y - h * 0.5, w, h)
		2: return Rect2(p.x - w * 0.5, p.y - gap - h, w, h)
		_: return Rect2(p.x - w * 0.5, p.y + gap, w, h)


func _hits(used: Array[Rect2], box: Rect2) -> bool:
	for u in used:
		if u.intersects(box):
			return true
	return false


func _paint_labels(c: Control) -> void:
	for l in _labels:
		if l.alpha <= 0.02:
			continue
		var p := to_screen(l.anchor)
		var a: float = l.alpha
		var halo := Color(UiKit.SNOW, 0.92 * a)
		var col := Color(l.color, a)
		var at := (p + (l.off as Vector2) + Vector2(0, float(l.px) * 0.86)).round()
		if l.style in ["sommet", "eau", "lieu"]:
			var k := 9.0
			c.draw_circle(p, k + 2.0, halo, true, -1.0, true)
			UiKit.draw_icon(c, l.more.icon, p - Vector2.ONE * k, k * 2.0, col)
		var f: Font = l.font
		c.draw_string_outline(f, at, l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.px, 7, halo)
		c.draw_string(f, at, l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.px, col)
		if l.sub != "":
			var x := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.px).x + 6.0
			c.draw_string_outline(UiKit.font(600), at + Vector2(x, 0), l.sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 7, halo)
			c.draw_string(UiKit.font(600), at + Vector2(x, 0), l.sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)


# ---------------------------------------------------------------- repérage

## Piste, remontée ou lieu le plus proche d'un point de l'écran.
func pick(at: Vector2, reach := 16.0) -> Dictionary:
	var best := reach
	var out := {}
	for p in data.places:
		var d := to_screen(p.pos).distance_to(at) - 2.0
		if d < best and span < 9000.0:
			best = d
			out = {"kind": "place", "place": p}
	for i in data.lifts.size():
		var l := data.lifts[i]
		var p := _flat(l.points)
		if p.size() < 2:
			continue
		for e in 2:
			var d := p[0 if e == 0 else -1].distance_to(at) - 5.0
			if d < best:
				best = d
				out = {"kind": "lift", "index": i, "end": e}
		var d2 := _line_distance(p, at) + 3.0
		if d2 < best:
			best = d2
			out = {"kind": "lift", "index": i, "end": 0 if at.distance_to(p[0]) < at.distance_to(p[-1]) else 1}
	for i in data.runs.size():
		var r := data.runs[i]
		if r.difficulty == "liaison" or not _seen(r.box, Rect2(at, Vector2.ZERO)):
			continue
		for line: PackedVector3Array in r.lod[0 if span < 2600.0 else 1]:
			var d := _line_distance(_flat(line), at) + (0.0 if r.name != "" else 4.0)
			if d < best:
				best = d
				out = {"kind": "run", "index": i}
	return out


static func _line_distance(p: PackedVector2Array, at: Vector2) -> float:
	var best := 1e9
	for i in p.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(at, p[i], p[i + 1]).distance_to(at))
	return best
