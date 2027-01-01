class_name MapView
extends Control
## Le plan du domaine, plein écran. L'ouvrir fait monter la caméra du jeu jusqu'à ce que la
## montagne devienne le plan peint ; le fermer redescend au même endroit.

signal travel(pos: Vector3, heading: Vector3)
signal closed

enum Step { AWAY, RISING, OPEN, LANDING }

const NEAR := 260.0                 ## largeur de terrain au plus près, en mètres
const FADE := Vector2(320.0, 1050.0) ## la 3D laisse la place à la peinture entre ces deux hauteurs
const PAD_DEAD := 0.2

var instant := false                ## captures et tests : pas d'attente
var station: StationData
var data: PlanData
var player := Vector3.ZERO
var player_yaw := 0.0

var _plan: PlanScene
var _step := Step.AWAY
var _t := 0.0
var _from := {}
var _to := {}
var _home := Transform3D.IDENTITY   ## caméra du jeu avant de monter
var _home_fov := 58.0
var _moved := false                 ## la caméra du jeu suit le vol
var _picked := {}                   ## élément montré dans la fiche
var _pinned := false                ## choisi d'un clic : le survol ne le remplace plus
var _pad := false
var _aiming := false                ## le viseur central sert au clavier et à la manette
var _drag := 0                      ## bouton tenu
var _drag_len := 0.0
var _drag_pin := false              ## le repère suit la souris
var _idle := 0.0
var _fly := {}                      ## déplacement animé dans le plan

var _frame := Control.new()
var _card := PanelContainer.new()
var _card_box := UiKit.vbox(UiKit.S3)
var _strip := PanelContainer.new()
var _keys := UiKit.hbox(0)
var _legend := UiKit.hbox(UiKit.S4)
var _compass := Control.new()
var _reticle := Control.new()
var _go: Button
var courses: Courses               ## donné par Main
var _events := Control.new()
var _spots: Array[Dictionary] = []    ## {i, at, foot}


func setup(source: StationData) -> void:
	station = source


func _ready() -> void:
	theme = UiKit.theme()
	UiKit.full(self)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_events.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_events.draw.connect(_draw_events)
	add_child(UiKit.full(_events))
	add_child(UiKit.full(_frame))

	var head := PanelContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_stylebox_override("panel", UiKit.Sign.new(UiKit.INK_DEEP, Vector2(UiKit.S5, UiKit.S2), 22.0))
	head.position = Vector2(UiKit.S5, UiKit.S5)
	head.add_child(UiKit.title(station.doc.name, UiKit.T_TITLE))
	_frame.add_child(head)

	_card.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK_DEEP, UiKit.RADIUS, Vector2(UiKit.S5, UiKit.S4)))
	_card.position = Vector2(UiKit.S5, 112)
	_card.custom_minimum_size.x = 420
	_card.add_child(_card_box)
	_card.visible = false
	_card.resized.connect(_block_names)
	_frame.add_child(_card)

	_strip.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK_DEEP, 0, Vector2(UiKit.S5, UiKit.S3)))
	_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_frame.add_child(_strip)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", UiKit.S6)
	row.add_theme_constant_override("v_separation", UiKit.S2)
	_strip.add_child(row)
	row.add_child(_legend)
	row.add_child(_keys)
	for d: String in ["verte", "bleue", "rouge", "noire", "itineraire", "inconnue"]:
		var has := false
		for r in station.doc.pistes:
			has = has or r.difficulty == d
		if has:
			var h := UiKit.hbox(UiKit.S2)
			h.add_child(UiKit.DiffIcon.new(d, 24))
			h.add_child(UiKit.soft(str(UiKit.run_label(d)).trim_prefix("Piste ").to_upper().left(1) + str(UiKit.run_label(d)).trim_prefix("Piste ").substr(1)))
			_legend.add_child(h)

	_compass.custom_minimum_size = Vector2(64, 64)
	_compass.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, UiKit.S5)
	_compass.tooltip_text = "Remettre le nord en haut"
	_compass.draw.connect(_draw_compass)
	_compass.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.is_pressed():
			_north())
	_frame.add_child(_compass)

	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_reticle.draw.connect(func() -> void:
		for c: Array in [[UiKit.SNOW, 7.0], [UiKit.INK, 3.0]]:
			for a in 4:
				var v := Vector2.from_angle(a * PI * 0.5)
				_reticle.draw_line(v * 10.0, v * 24.0, c[0], c[1]))
	_frame.add_child(_reticle)
	_write_keys()


# ---------------------------------------------------------------- ouvrir, fermer

func open(p: Vector3, yaw: float) -> void:
	_bring(p, yaw)
	var cam := _cam()
	_home = cam.global_transform
	_home_fov = cam.fov
	_from = PlanScene.pose_of(cam)
	_to = _overview_near(p)
	_plan.wide_span = _to.span
	_moved = true
	_start(Step.RISING)


## Descente depuis une vue du plan (départ du menu) jusqu'à la caméra du jeu.
func descend_from(pose: Dictionary, p: Vector3, yaw: float) -> void:
	_bring(p, yaw)
	_plan.show_names = false
	_plan.put_pose(pose)
	_moved = false
	leave()


func _bring(p: Vector3, yaw: float) -> void:
	player = p
	player_yaw = yaw
	data = PlanData.cached(station.id)
	if data == null:
		data = PlanData.from_station(station)
	_plan = PlanScene.take(self)
	_plan.show_station(data)
	_plan.size = size
	_plan.player = p
	_plan.player_yaw = yaw
	_plan.trail = Trail.on_relief(data)
	_show_pin()
	_plan.names_max = 90
	visible = true
	_picked = {}
	_pinned = false
	_aiming = _pad
	_write_keys()          # les touches ont pu changer depuis la dernière fois
	_fly = {}
	_drag = 0
	_show_card()


func leave() -> void:
	if not visible or _step == Step.LANDING:
		return
	var cam := _cam()
	if not _moved:           # posée par le jeu, peut-être ailleurs après un trajet
		_home = cam.global_transform
		_home_fov = cam.fov
	_from = _plan.pose()
	var fov := cam.fov
	cam.global_transform = _home
	cam.fov = _home_fov
	_to = PlanScene.pose_of(cam)
	cam.fov = fov
	_moved = true
	_start(Step.LANDING)


func _start(step: Step) -> void:
	_step = step
	_t = 0.0
	Sfx.play("click")
	if instant:
		_t = 1.0
	_advance(0.0)


func _advance(delta: float) -> void:
	var long := UiKit.D_PLAN if _step == Step.RISING else UiKit.D_PLAN * 0.85
	if UiKit.calm():
		long = 0.3
	_t = minf(1.0, _t + delta / long)
	var k := smoothstep(0.0, 1.0, _t)
	var calm := UiKit.calm()
	var pose := PlanScene.blend(_from, _to, k if not calm else (1.0 if _step == Step.RISING else 0.0))
	var paint := smoothstep(log(FADE.x), log(FADE.y), log(pose.span))
	if calm:
		paint = k if _step == Step.RISING else 1.0 - k
	_plan.put_pose(pose)
	_plan.modulate.a = paint
	_plan.visible = paint > 0.0
	_plan.ink_alpha = smoothstep(0.5, 1.0, paint)
	if _step == Step.RISING:
		_plan.show_names = _t > 0.85   # inutile de poser des noms qui bougent encore
	_frame.modulate.a = clampf((_t - 0.7) / 0.3, 0.0, 1.0) if _step == Step.RISING else clampf(1.0 - _t * 5.0, 0.0, 1.0)
	var cam := _cam()
	get_viewport().disable_3d = paint >= 1.0
	if paint < 1.0 and not calm:
		cam.global_transform = _plan.camera_transform()
		cam.fov = pose.fov
	elif calm or _step == Step.RISING:
		_give_back()
	if _t >= 1.0:
		_give_back()
		if _step == Step.RISING:
			_step = Step.OPEN
			_repick()
		else:
			_step = Step.AWAY
			visible = false
			get_viewport().disable_3d = false
			closed.emit()


## Rend la caméra du jeu là où elle était : un trajet peut alors la reposer ailleurs.
func _give_back() -> void:
	_cam().global_transform = _home
	_cam().fov = _home_fov
	_moved = false


func _cam() -> Camera3D:
	return get_viewport().get_camera_3d()


func _exit_tree() -> void:
	if visible:
		get_viewport().disable_3d = false


## Première vue : le domaine entier s'il tient bien, sinon le secteur du joueur, sans bord vide.
func _overview_near(p: Vector3) -> Dictionary:
	var h := _plan.home(1.1, true)
	var bar := _strip.size.y              # le bandeau du bas ne doit rien cacher
	h.span *= size.y / maxf(size.y - bar, 1.0)
	h.target += Vector3(sin(h.yaw), 0.0, cos(h.yaw)) * bar * 0.5 * h.span / size.y / sin(h.pitch)
	if h.span > 6800.0:
		h.span = 6800.0
		h.target = p.lerp(h.target, 0.5)
	return _inside(h)


func _inside(pose: Dictionary) -> Dictionary:
	var t: Vector3 = pose.target
	t.x = clampf(t.x, -data.half.x, data.half.x)
	t.z = clampf(t.z, -data.half.y, data.half.y)
	pose.target = Vector3(t.x, data.height(t.x, t.z), t.z)
	return pose


## Montre une piste choisie dans le carnet.
func focus_run(name_: String) -> void:
	for i in data.runs.size():
		if data.runs[i].name == name_:
			var box: AABB = data.runs[i].box
			var h := _plan.home()
			h.target = box.get_center()
			h.span = clampf(box.size.length() * 1.5, 900.0, 6000.0)
			_to = _inside(h)
			_picked = {"kind": "run", "index": i}
			_pinned = true
			if _step == Step.OPEN:
				_fly_to(_to)
			_show_card()
			return


# ---------------------------------------------------------------- manœuvre

func _process(delta: float) -> void:
	if not visible:
		return
	if _card.size.y > _card.get_combined_minimum_size().y + 1.0:
		_card.reset_size()       # les textes à la ligne se mesurent en deux temps
	_events.visible = _step == Step.OPEN
	if _step != Step.OPEN:
		_advance(minf(delta, 0.05))
		return
	_place_events()
	_block_names()
	if not _fly.is_empty():
		_fly.t = minf(1.0, _fly.t + delta / UiKit.time(_fly.time))
		_plan.put_pose(PlanScene.blend(_fly.from, _fly.to, smoothstep(0.0, 1.0, _fly.t)))
		_compass.queue_redraw()
		if _fly.t >= 1.0:
			var then: Callable = _fly.then
			_fly = {}
			if then.is_valid():
				then.call()
		return
	var move := Vector2(_held("steer_right", KEY_RIGHT) - _held("steer_left", KEY_LEFT), _held("brake", KEY_DOWN) - _held("tuck", KEY_UP))
	var zoom := _key(KEY_KP_ADD, KEY_PAGEUP) - _key(KEY_KP_SUBTRACT, KEY_PAGEDOWN)
	var turn := 0.0
	for pad in Input.get_connected_joypads():
		var stick := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		if stick.length() > PAD_DEAD:
			move += stick * stick.length()
		zoom += Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT)
		var r := Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X)
		turn += r if absf(r) > PAD_DEAD else 0.0
	if move.length() > 0.1 or absf(zoom) > 0.1 or absf(turn) > 0.1:
		_aiming = true
		if _pinned:
			_pinned = false
		_pan(-move.limit_length(1.0) * delta * size.y * 0.75)
		_zoom(size * 0.5, exp(zoom * delta * 1.5))
		_turn(turn * delta * 1.6)
		_repick()


func _key(a: Key, b: Key) -> float:
	return float(Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b))


## Touches de déplacement du joueur, et toujours les flèches.
func _held(action: String, arrow: Key) -> float:
	return maxf(GameInput.held(action), float(Input.is_key_pressed(arrow)))


func _pan(px: Vector2) -> void:
	var m := _plan.span / size.y
	var right := Vector3(cos(_plan.yaw), 0, -sin(_plan.yaw))
	var ahead := Vector3(-sin(_plan.yaw), 0, -cos(_plan.yaw))
	_plan.target += (-right * px.x + ahead * px.y / sin(_plan.pitch)) * m
	_settle()


func _zoom(at: Vector2, factor: float) -> void:
	var before := _plan.to_ground(at)
	_plan.span = clampf(_plan.span / factor, NEAR, _plan.whole() * 0.9)
	var after := _plan.to_ground(at)
	_plan.target += Vector3(before.x - after.x, 0, before.z - after.z)
	_settle()


func _turn(a: float) -> void:
	_plan.yaw = wrapf(_plan.yaw + a, -PI, PI)
	_plan.refresh()
	_compass.queue_redraw()


func _settle() -> void:
	_plan.put_pose(_inside(_plan.pose()))


func _north() -> void:
	var p := _plan.pose()
	p.yaw = 0.0
	_fly_to(p, 0.5)


func _fly_to(pose: Dictionary, seconds := 0.8, then := Callable()) -> void:
	if instant:
		_plan.put_pose(pose)
		if then.is_valid():
			then.call()
		return
	_fly = {"from": _plan.pose(), "to": pose, "t": 0.0, "time": seconds, "then": then}


func _gui_input(e: InputEvent) -> void:
	if _step != Step.OPEN:
		return
	if e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		_use_mouse()
		if b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_fly = {}
			_zoom(b.position, 1.18 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18)
		elif b.pressed:
			_drag = b.button_index
			_drag_len = 0.0
			_fly = {}
			_drag_pin = b.button_index == MOUSE_BUTTON_LEFT and _on_pin(b.position, 16.0)
			if b.double_click and b.button_index == MOUSE_BUTTON_LEFT and not _picked.is_empty():
				_travel()
		elif b.button_index == _drag:
			_drag = 0
			if _drag_pin and _drag_len >= 6.0:
				_drop_pin(_plan.pin)
			elif _drag_len < 6.0 and b.button_index == MOUSE_BUTTON_RIGHT:
				_drop_pin(_plan.to_ground(b.position))
			elif _drag_len < 6.0 and b.button_index == MOUSE_BUTTON_LEFT:
				var reading := _pinned
				_pinned = false
				_pick_at(b.position)
				_pinned = not _picked.is_empty()
				if _pinned:
					Sfx.play("click")
				elif not reading:          # terrain nu : le repère se pose là
					_drop_pin(_plan.to_ground(b.position))
			_drag_pin = false
	elif e is InputEventMouseMotion:
		var m := e as InputEventMouseMotion
		if _drag:
			_drag_len += m.relative.length()
			if _drag_pin:
				if _drag_len >= 6.0:
					_plan.pin = _on_map(_plan.to_ground(m.position))
					_plan.refresh()
			elif _drag == MOUSE_BUTTON_LEFT:
				_pan(m.relative)
			else:
				_turn(m.relative.x * 0.005)
		elif m.relative.length() > 0.5:
			_use_mouse()
			if not _pinned:
				_pick_at(m.position)


func _use_mouse() -> void:
	_aiming = false
	_set_pad(false)


func _set_pad(on: bool) -> void:
	_reticle.visible = _aiming and not _pinned
	if _pad != on:
		_pad = on
		_write_keys()


func _unhandled_input(e: InputEvent) -> void:
	if _step != Step.OPEN:
		return
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf((e as InputEventJoypadMotion).axis_value) > 0.4):
		_aiming = true
		_set_pad(true)
	elif e is InputEventKey:
		_set_pad(false)
	var used := true
	if e.is_action_pressed("jump") or e.is_action_pressed("ui_accept"):
		_travel()
	elif e.is_action_pressed("interact"):
		_toggle_pin()
	elif e.is_action_pressed("camera"):
		_toggle_overview()
	elif e.is_action_pressed("skins") or (e is InputEventKey and e.is_pressed() and (e as InputEventKey).keycode == KEY_N):
		_north()
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()


func _toggle_overview() -> void:
	var h := _plan.home()
	if _plan.span > h.span * 0.85:
		h.span = 1500.0
		h.target = player
	_fly_to(_inside(h))


# ---------------------------------------------------------------- choix et fiche

func _repick() -> void:
	if _aiming and not _pinned:
		_pick_at(size * 0.5, 34.0)


func _pick_at(at: Vector2, reach := 16.0) -> void:
	var got: Dictionary = {"kind": "pin"} if _on_pin(at, reach) else _event_at(at, reach)
	if got.is_empty():
		got = _plan.pick(at, reach)
	if got.hash() != _picked.hash():
		_picked = got
		_show_card()


func _show_card() -> void:
	_plan.hover = _picked.index if _picked.get("kind", "") == "run" else -1
	_plan.hover_lift = _picked.index if _picked.get("kind", "") == "lift" else -1
	_plan.marker = Vector3.INF if _picked.is_empty() else (_goal().mark as Vector3)
	_plan.refresh()
	_reticle.visible = _aiming and not _pinned
	for c in _card_box.get_children():
		_card_box.remove_child(c)
		c.queue_free()
	_card.visible = not _picked.is_empty()
	if _card.visible:
		match _picked.kind:
			"run": _run_card(data.runs[_picked.index])
			"lift": _lift_card(data.lifts[_picked.index], _picked.end)
			"place": _place_card(_picked.place)
			"pin": _pin_card()
			"event": _event_card(courses.liste()[_picked.index])
		_go = UiKit.button(_go_text(), _travel, true)
		_go.focus_mode = Control.FOCUS_NONE
		_card_box.add_child(_go)
		var mark := UiKit.button({"pin": "Enlever le repère", "event": "Y aller à skis"}.get(_picked.kind, "Poser le repère"), _toggle_pin, false, "repere")
		mark.focus_mode = Control.FOCUS_NONE
		_card_box.add_child(mark)
		_card.reset_size()
	_block_names.call_deferred()


func _go_text() -> String:
	return {"run": "Partir du haut", "event": "Partir tout de suite"}.get(_picked.kind, "Y aller")


func _card_head(icon: Control, name_: String, sub: String) -> void:
	var h := UiKit.hbox(UiKit.S3)
	_card_box.add_child(h)
	h.add_child(icon)
	var v := UiKit.vbox(-2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var t := UiKit.title(name_, 38)
	t.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	v.add_child(UiKit.wrapped(sub))


func _figures(list: Array) -> void:
	var h := UiKit.hbox(UiKit.S5)
	_card_box.add_child(h)
	for f: Array in list:
		h.add_child(UiKit.figure(f[0], f[1], 36))


func _run_card(r: Dictionary) -> void:
	var label := UiKit.run_label(r.difficulty)
	var sub := Langue.t(label)
	if r.tracked:
		sub = Langue.t("%s, déjà descendue" if Save.done(station.id, "pistes", r.name) else "%s, à descendre", sub)
	_card_head(UiKit.DiffIcon.new(r.difficulty, 40), r.name if r.name != "" else Langue.t("Piste sans nom"), sub)
	_figures([[UiKit.length_text(r.info.length_m), "longueur"], [UiKit.metres(r.info.vertical_m), "dénivelé"],
		["%d\u00a0%%" % roundi(r.info.max_slope_pct), "pente max."]])
	var p := RunProfile.new()
	p.put(data, r.lines[0], r.difficulty)
	_card_box.add_child(p)
	_card_box.add_child(UiKit.soft(Langue.t("Pente moyenne\u00a0: %d\u00a0%%", roundi(r.mean))))


func _lift_card(l: Dictionary, end: int) -> void:
	var kind: String = Lift.type_label(l)
	_card_head(UiKit.Icon.new(l.kind, 40), l.name if l.name != "" else Langue.t(kind), Langue.t("%s, gare de départ" if end == 0 else "%s, gare d'arrivée", Langue.t(kind)))
	_figures([[UiKit.length_text(l.info.length_m), "longueur"], [UiKit.metres(l.info.vertical_m), "dénivelé"],
		[UiKit.metres(l.info.bottom_m if end == 0 else l.info.top_m), "altitude ici"]])


func _place_card(p: Dictionary) -> void:
	var kind: String = {"lac": "Lac", "snowpark": "Snowpark"}.get(p.kind, Props.POI_ICON.get(p.kind, "Lieu"))
	_card_head(UiKit.Icon.new(p.kind, 40), p.name, Langue.t("%s, %s d'altitude", [Langue.t(kind), UiKit.metres(p.alt)]))
	if p.kind == "snowpark":
		_card_box.add_child(UiKit.soft("Vraie zone de snowpark, modules du jeu." if p.reel else "Ajouté pour le jeu."))


# ---------------------------------------------------------------- épreuves

func _event_card(e: Dictionary) -> void:
	_card_head(UiKit.DiffIcon.new(e.niveau, 40), Langue.t(e.titre), "%s, %s, %s" % [e.lieu, Courses.heure_texte(e.heure), Langue.bas(str(Courses.NIVEAUX.get(e.niveau, "Moyen")))])
	_card_box.add_child(UiKit.wrapped(Courses.GENRES[e.genre][1]))
	var non := courses.annulee(e)
	if non != "":
		_card_box.add_child(UiKit.wrapped(non, UiKit.T_BODY, UiKit.HERE))
	_card_box.add_child(UiKit.soft(Langue.t("%s, %d m de dénivelé", [UiKit.length_text(e.long), int(e.chute)])))
	CoursesUi._medals(_card_box, e)
	var best := courses.meilleur(e)
	_card_box.add_child(UiKit.soft("Pas encore courue." if best.is_empty() else Langue.t("Ton meilleur : %s", Courses.valeur_texte(e.genre, best.valeur))))


## Un rond par départ. Ceux qui se touchent s'écartent, reliés à leur vrai point par un trait.
func _place_events() -> void:
	_spots.clear()
	if courses == null:
		return
	var zone := Rect2(Vector2.ZERO, size).grow(20.0)
	var used: Array[Vector2] = []
	var list := courses.liste()
	for i in list.size():
		var e := list[i]
		var foot := _plan.to_screen(Vector3(e.depart.x, data.height(e.depart.x, e.depart.y), e.depart.y))
		if not zone.has_point(foot):
			continue
		var at := foot + Vector2(0, -34)
		for k in 40:
			var ring := (k + 7) / 8
			at = foot + Vector2(0, -34) + (Vector2.ZERO if k == 0 else Vector2.from_angle(-PI * 0.5 + (k % 8) * TAU / 8.0) * 42.0 * ring)
			if used.all(func(u: Vector2) -> bool: return u.distance_to(at) > 40.0):
				break
		used.append(at)
		_spots.append({"i": i, "at": at, "foot": foot})
	_events.queue_redraw()


func _event_at(at: Vector2, reach: float) -> Dictionary:
	var out := {}
	var low := 18.0 + reach * 0.25
	for s in _spots:
		var d := (s.at as Vector2).distance_to(at)
		if d < low:
			low = d
			out = {"kind": "event", "index": s.i}
	return out


func _draw_events() -> void:
	if courses == null:
		return
	var c := _events
	var next: String = courses.prochaine().get("id", "")
	var f := UiKit.font(700)
	for s in _spots:
		c.draw_line(s.foot, s.at, UiKit.INK, 2.5, true)
		c.draw_circle(s.foot, 4.0, UiKit.INK, true, -1.0, true)
	var devant := func(s) -> bool:      # l'étiquette passe devant les marqueurs voisins
		return courses.liste()[s.i].id == next or (_picked.get("kind", "") == "event" and _picked.index == s.i)
	var ordre: Array = _spots.filter(func(s) -> bool: return not devant.call(s)) + _spots.filter(devant)
	for s in ordre:
		var e: Dictionary = courses.liste()[s.i]
		var hot: bool = e.id == next
		var on: bool = _picked.get("kind", "") == "event" and _picked.index == s.i
		var m := int(courses.meilleur(e).get("medaille", 0))
		var p: Vector2 = s.at
		c.draw_circle(p, 20.0, Courses.COULEURS[m] if m > 0 else UiKit.INK, true, -1.0, true)
		c.draw_circle(p, 16.0, UiKit.HERE if hot else (UiKit.SNOW if on else UiKit.INK), true, -1.0, true)
		CoursesUi.draw_kind(c, e.genre, p, 21.0, UiKit.INK if hot or on else UiKit.SNOW)
		if hot or on:
			var t: String = Langue.t("%s, à suivre", Courses.heure_texte(e.heure)) if hot else Courses.heure_texte(e.heure)
			var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL).x
			var x := p.x + 24.0 if p.x + w + 40.0 < size.x else p.x - 36.0 - w
			c.draw_rect(Rect2(x, p.y - 15, w + 12, 30), UiKit.INK_DEEP)
			c.draw_string(f, Vector2(x + 6, p.y + 7), t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL, UiKit.SNOW)
		elif _plan.pose().span < 2600.0:
			var t := Courses.heure_texte(e.heure)
			c.draw_string_outline(f, p + Vector2(-40, 35), t, HORIZONTAL_ALIGNMENT_CENTER, 80, 17, 7, UiKit.SNOW)
			c.draw_string(f, p + Vector2(-40, 35), t, HORIZONTAL_ALIGNMENT_CENTER, 80, 17, UiKit.INK)


# ---------------------------------------------------------------- repère

func _show_pin() -> void:
	var p := Repere.at(station.id)
	_plan.pin = Vector3.INF if p == Vector2.INF else Vector3(p.x, data.height(p.x, p.y) + 2.0, p.y)
	_plan.refresh()


func _on_map(p: Vector3) -> Vector3:
	var x := clampf(p.x, 30.0 - data.half.x, data.half.x - 30.0)
	var z := clampf(p.z, 30.0 - data.half.y, data.half.y - 30.0)
	return Vector3(x, data.height(x, z) + 2.0, z)


## Le fanion ou son pied sont-ils sous ce point de l'écran ?
func _on_pin(at: Vector2, reach: float) -> bool:
	if _plan.pin == Vector3.INF:
		return false
	var foot := _plan.to_screen(_plan.pin)
	return Rect2(foot - Vector2(4, 38), Vector2(26, 40)).grow(reach * 0.35).has_point(at)


func _drop_pin(p: Vector3) -> void:
	p = _on_map(p)
	Repere.put(station.id, Vector2(p.x, p.z))
	Sfx.play("gate")
	_show_pin()
	_picked = {}
	_pinned = false
	_show_card()


## Touche ou bouton de la fiche : enlève le repère choisi, sinon le pose sur ce qui est visé.
func _toggle_pin() -> void:
	if _picked.get("kind", "") == "pin":
		Repere.clear(station.id)
		Sfx.play("click")
		_show_pin()
		_picked = {}
		_pinned = false
		_show_card()
	elif _picked.get("kind", "") == "event":      # le repère guide jusqu'au départ
		_drop_pin(_goal().mark)
		closed.emit()
	elif not _picked.is_empty():
		_drop_pin(_goal().mark)
	else:
		_drop_pin(_plan.to_ground(size * 0.5 if _aiming else get_local_mouse_position()))


func _pin_card() -> void:
	var p := _plan.pin
	_card_head(UiKit.Icon.new("repere", 40, UiKit.PLAYER), Langue.t("Ton repère"), Langue.t("%s d'altitude", UiKit.metres(data.altitude(p.y - 2.0))))


## Où l'on arrive : marque sur le plan, position et direction.
func _goal() -> Dictionary:
	match _picked.kind:
		"run":
			var line: PackedVector3Array = data.runs[_picked.index].lines[0]
			var a := line[0]
			var b := line[1]
			if line[0].y < line[-1].y:
				a = line[-1]
				b = line[-2]
			return {"mark": a, "pos": a, "heading": Vector3(b.x - a.x, 0, b.z - a.z).normalized()}
		"lift":
			var p: PackedVector3Array = data.lifts[_picked.index].points
			var start: bool = _picked.end == 0
			var a := p[0 if start else -1]
			var q := p[1 if start else -2]
			var out := Vector3(a.x - q.x, 0, a.z - q.z).normalized()
			return {"mark": a, "pos": a + out * (7.0 if start else 12.0), "heading": -out if start else out}
	if _picked.kind == "event":
		var e := courses.liste()[_picked.index]
		var o := _on_map(Vector3(e.depart.x, 0, e.depart.y))
		return {"mark": o, "pos": o, "heading": Vector3(e.cap.x, 0, e.cap.y)}
	if _picked.kind == "pin":
		return {"mark": _plan.pin, "pos": _plan.pin, "heading": Vector3.ZERO}
	var at: Vector3 = _picked.place.pos
	if _picked.place.kind == "snowpark":      # face au premier module
		return {"mark": at, "pos": at - _picked.place.cap * 8.0, "heading": _picked.place.cap}
	var beside := Vector3(6, 0, 6)
	if _picked.place.kind == "lac":
		beside = _shore(at) - at
	return {"mark": at, "pos": at + beside, "heading": Vector3.ZERO}


## Rive la plus proche du centre d'un lac.
func _shore(at: Vector3) -> Vector3:
	for r in range(1, 120):
		for a in 16:
			var p := at + Vector3(cos(a * TAU / 16.0), 0, sin(a * TAU / 16.0)) * r * 10.0
			if station.inside(p.x, p.z, 40.0) and not station.is_water(p.x, p.z) and absf(data.height(p.x, p.z) - at.y) > 1.5:
				return p
	return at


func _travel() -> void:
	if _picked.is_empty() or not _fly.is_empty():
		return
	if _picked.kind == "event":
		courses.lancer(courses.liste()[_picked.index])
		return
	var g := _goal()
	Sfx.play("click")
	_plan.marker = Vector3.INF
	var pose := _plan.pose()
	pose.target = g.pos
	pose.span = 1100.0
	_fly_to(_inside(pose), 0.7, func() -> void:
		_plan.player = Vector3.INF
		travel.emit(g.pos, g.heading))


# ---------------------------------------------------------------- habillage

func _write_keys() -> void:
	for c in _keys.get_children():
		c.queue_free()
	var pairs: Array
	if _pad:
		pairs = [["Stick G", "Déplacer"], ["LT", ""], ["RT", "Zoom"], [UiKit.key_name("camera", true), "Vue d'ensemble"], [UiKit.key_name("interact", true), "Repère"], ["A", "Y aller"], ["B", "Fermer"]]
	else:
		pairs = [["Glisser", "Déplacer"], ["Molette", "Zoom"], [UiKit.key_name("interact", false), "Repère"], [UiKit.key_name("camera", false), "Vue d'ensemble"], [UiKit.key_name("map", false), "Fermer"]]
	_keys.add_child(UiKit.key_row(pairs, _pad))


func _block_names() -> void:
	if not is_instance_valid(_plan):
		return
	var out: Array[Rect2] = []
	for c: Control in [_card, _strip, _compass, _frame.get_child(0)]:
		if c.visible:
			out.append(c.get_rect().grow(6.0))
	_plan.keep_out = out


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and visible:
		_block_names.call_deferred()


func _draw_compass() -> void:
	var c := _compass
	var m := c.size * 0.5
	c.draw_circle(m, 31.0, UiKit.INK_DEEP, true, -1.0, true)
	var up := Vector2.UP.rotated(_plan.yaw if _plan else 0.0)
	var side := up.orthogonal()
	c.draw_colored_polygon(PackedVector2Array([m + up * 25, m + side * 8, m - side * 8]), UiKit.PLAYER)
	c.draw_colored_polygon(PackedVector2Array([m - up * 25, m + side * 8, m - side * 8]), UiKit.SNOW)
