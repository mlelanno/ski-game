class_name MapView
extends Control
## Plan du domaine dessiné à partir des données ouvertes. Zoom, déplacement, téléportation.

signal travel(pos: Vector3, heading: Vector3)
signal closed

var station: StationData
var player := Vector3.ZERO
var player_yaw := 0.0
var _tex: Texture2D
var _zoom := 1.0
var _center := Vector2.ZERO     ## point du monde au centre de l'écran
var _runs: Array[Dictionary] = []
var _target := {}
var _canvas := Control.new()
var _go: Button
var _info := UiKit.text("", 26, 800)
var _info_sub := UiKit.wrapped("", 20)
var _drag := false
var _moved := 0.0


func setup(data: StationData) -> void:
	station = data
	_tex = load("%s/%s/map.jpg" % [StationData.ROOT, data.id])
	for p: Dictionary in data.doc.pistes:
		for line: Array in p.lines:
			var pts := PackedVector2Array()
			for q: Array in line:
				pts.append(Vector2(q[0], q[1]))
			_runs.append({"pts": pts, "difficulty": p.difficulty, "name": p.name if p.tracked else "", "mid": pts[pts.size() / 2]})


func _ready() -> void:
	theme = UiKit.theme()
	UiKit.full(self)
	var bg := ColorRect.new()
	bg.color = UiKit.SKY
	add_child(UiKit.full(bg))
	_canvas.clip_contents = true
	_canvas.draw.connect(_paint)
	_canvas.gui_input.connect(_on_canvas_input)
	add_child(UiKit.full(_canvas))
	var side := PanelContainer.new()
	side.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE, Control.PRESET_MODE_MINSIZE, 32)
	side.custom_minimum_size.x = 410
	add_child(side)
	var v := UiKit.vbox(14)
	side.add_child(v)
	v.add_child(UiKit.text(station.doc.short_name, 36, 900))
	v.add_child(UiKit.wrapped("Choisis une remontée ou un lieu, puis pars directement là-bas.", 20))
	v.add_child(HSeparator.new())
	v.add_child(_info)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_info_sub)
	_go = UiKit.button("Y aller", _travel, true)
	v.add_child(_go)
	v.add_child(UiKit.spacer())
	for d: String in ["verte", "bleue", "rouge", "noire", "itineraire"]:
		var h := UiKit.hbox(12)
		h.add_child(UiKit.DiffIcon.new(d, 22))
		h.add_child(UiKit.text(StationData.DIFF_LABELS[d], 19, 700, UiKit.INK_SOFT))
		v.add_child(h)
	v.add_child(UiKit.wrapped("Plan de jeu, relief exagéré. Ne pas utiliser en montagne.", 18))
	v.add_child(UiKit.button("Fermer", func() -> void: closed.emit()))
	visible = false


func open(p: Vector3, yaw: float) -> void:
	player = p
	player_yaw = yaw
	_center = Vector2(p.x, p.z)
	_zoom = maxf(size.y / (station.half.y * 2.0), 0.24)
	_target = {}
	_pick(size * 0.5)
	visible = true
	_go.grab_focus()
	_canvas.queue_redraw()


func to_screen(w: Vector2) -> Vector2:
	return (w - _center) * _zoom + _canvas.size * 0.5 + Vector2(200, 0)


func to_world(s: Vector2) -> Vector2:
	return (s - _canvas.size * 0.5 - Vector2(200, 0)) / _zoom + _center


func _zoom_at(at: Vector2, factor: float) -> void:
	var before := to_world(at)
	_zoom = clampf(_zoom * factor, 0.045, 1.6)
	_center += before - to_world(at)
	_canvas.queue_redraw()


func _on_canvas_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP and b.pressed:
			_zoom_at(b.position, 1.2)
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN and b.pressed:
			_zoom_at(b.position, 1.0 / 1.2)
		elif b.button_index == MOUSE_BUTTON_LEFT:
			_drag = b.pressed
			if b.pressed:
				_moved = 0.0
				if b.double_click and not _target.is_empty():
					_travel()
			elif _moved < 6.0:
				_pick(b.position)
	elif e is InputEventMouseMotion and _drag:
		var rel := (e as InputEventMouseMotion).relative
		_moved += rel.length()
		_center -= rel / _zoom
		_canvas.queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	var move := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	var keys := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	move += keys + Input.get_vector("steer_left", "steer_right", "steer_left", "steer_left") * 0.0
	if move.length() > 0.1:
		_center += move * delta * 620.0 / _zoom
		_pick(_canvas.size * 0.5 + Vector2(200, 0))
	var z := Input.get_axis("brake", "tuck") if Input.get_connected_joypads().size() > 0 and keys == Vector2.ZERO else 0.0
	if absf(z) > 0.2:
		_zoom_at(_canvas.size * 0.5 + Vector2(200, 0), 1.0 + z * delta * 1.4)


## Sélectionne la gare ou le lieu le plus proche du point cliqué.
func _pick(at: Vector2) -> void:
	var w := to_world(at)
	var best := 1e12
	for l: Dictionary in station.doc.lifts:
		for end in 2:
			var p: Array = l.points[0 if end == 0 else -1]
			var q: Array = l.points[1 if end == 0 else -2]
			var d := Vector2(p[0], p[2]).distance_squared_to(w)
			if d < best:
				best = d
				var out := Vector2(float(p[0]) - float(q[0]), float(p[2]) - float(q[2])).normalized()
				var kind: String = Lift.LABELS[l.kind]
				_target = {"pos": Vector2(p[0], p[2]) + out * (7.0 if end == 0 else 12.0), "mark": Vector2(p[0], p[2]),
					"heading": -out if end == 0 else out, "title": l.name if l.name != "" else kind,
					"sub": "%s, %s, %d m d'altitude" % [kind, "départ" if end == 0 else "arrivée", int(l.bottom_m if end == 0 else l.top_m)]}
	for p: Dictionary in station.doc.poi:
		var d := Vector2(p.x, p.z).distance_squared_to(w)
		if d < best:
			best = d
			_target = {"pos": Vector2(float(p.x) + 6.0, float(p.z) + 6.0), "mark": Vector2(p.x, p.z), "heading": Vector2.ZERO,
				"title": p.name, "sub": "%s, %d m d'altitude" % [Props.POI_ICON.get(p.kind, "Lieu"), int(p.alt)]}
	_info.text = _target.get("title", "")
	_info_sub.text = _target.get("sub", "")
	_go.disabled = _target.is_empty()
	_canvas.queue_redraw()


func _travel() -> void:
	if _target.is_empty():
		return
	var p: Vector2 = _target.pos
	var h: Vector2 = _target.heading
	travel.emit(Vector3(p.x, 0, p.y), Vector3(h.x, 0, h.y))


func _paint() -> void:
	var c := _canvas
	var a := to_screen(-station.half)
	var b := to_screen(station.half)
	c.draw_texture_rect(_tex, Rect2(a, b - a), false)
	var view := Rect2(Vector2.ZERO, c.size).grow(80)
	var font := UiKit.font(800)
	var thick := clampf(_zoom * 14.0, 2.2, 8.0)
	for r in _runs:
		var pts := PackedVector2Array()
		var box := Rect2(to_screen(r.pts[0]), Vector2.ZERO)
		for p: Vector2 in r.pts:
			var q := to_screen(p)
			pts.append(q)
			box = box.expand(q)
		if not view.intersects(box):
			continue
		c.draw_polyline(pts, Color(1, 1, 1, 0.75), thick + 2.5, true)
		if r.difficulty == "itineraire":
			for i in pts.size() - 1:
				c.draw_dashed_line(pts[i], pts[i + 1], StationData.DIFF_COLORS[r.difficulty], thick * 0.8, 9.0, true, true)
		else:
			c.draw_polyline(pts, StationData.DIFF_COLORS[r.difficulty], thick, true)
	for l: Dictionary in station.doc.lifts:
		var p0: Array = l.points[0]
		var p1: Array = l.points[-1]
		var s0 := to_screen(Vector2(p0[0], p0[2]))
		var s1 := to_screen(Vector2(p1[0], p1[2]))
		if not view.intersects(Rect2(s0, Vector2.ZERO).expand(s1)):
			continue
		c.draw_line(s0, s1, UiKit.INK, 2.6, true)
		c.draw_circle(s0, 5.5, UiKit.CREAM, true, -1.0, true)
		c.draw_circle(s0, 5.5, UiKit.INK, false, 2.0, true)
		c.draw_circle(s1, 5.5, UiKit.INK, true, -1.0, true)
	var me := to_screen(Vector2(player.x, player.z))
	var used: Array[Rect2] = [Rect2(me, Vector2.ZERO).grow(17.0)]   # évite les noms superposés
	if not _target.is_empty():
		var m := to_screen(_target.mark)
		c.draw_circle(m, 15.0, Color(UiKit.ACCENT, 0.35), true, -1.0, true)
		c.draw_circle(m, 15.0, UiKit.ACCENT, false, 4.0, true)
		var free: Array[Rect2] = []   # la destination choisie garde toujours son nom
		_name(c, font, _target.title, m + Vector2(0, -22), 24, UiKit.INK, free)
		used.append_array(free)
	if _zoom > 0.10:
		for p: Dictionary in station.doc.poi:
			var q := to_screen(Vector2(p.x, p.z))
			if view.has_point(q):
				var col := Color("e8624a") if p.kind == "sommet" else Color("2e9e9b")
				c.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -7), q + Vector2(7, 5), q + Vector2(-7, 5)]), col)
				if _zoom > 0.16:
					_name(c, font, p.name, q + Vector2(0, -11), 18, UiKit.INK, used)
	if _zoom > 0.13:
		for r in _runs:
			var q := to_screen(r.mid)
			if r.name != "" and view.has_point(q):
				_name(c, font, r.name, q, 18, (StationData.DIFF_COLORS[r.difficulty] as Color).darkened(0.35), used)
	var f := Vector2(-sin(player_yaw), -cos(player_yaw))
	var n := Vector2(-f.y, f.x)
	c.draw_circle(me, 17.0, UiKit.CREAM, true, -1.0, true)
	c.draw_colored_polygon(PackedVector2Array([me + f * 13, me - f * 8 + n * 9, me - f * 8 - n * 9]), UiKit.ACCENT_DARK)


func _name(c: Control, font: Font, content: String, at: Vector2, px: int, color: Color, used: Array[Rect2]) -> void:
	var w := font.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var box := Rect2(at - Vector2(w * 0.5 + 4, px), Vector2(w + 8, px + 6))
	for u in used:
		if u.intersects(box):
			return
	used.append(box)
	var p := at - Vector2(w * 0.5, 0)
	c.draw_string_outline(font, p, content, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 8, Color(1, 1, 1, 0.92))
	c.draw_string(font, p, content, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
