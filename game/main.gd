class_name Main
extends Node3D
## Chef d'orchestre : menu, glisse, remontées, carte, photo et écrans.

enum State { MENU, GLISSE, REMONTEE, PHOTO }

const RIDE_BOOST := 2.2      ## les remontées vont un peu plus vite que dans la réalité
const RIDE_FAST := 6.0       ## en gardant la touche « pousser »

var state := State.MENU
var _walked := false      ## l'aide de la marche n'est donnée qu'une fois
var world: World
var skier := Skier.new()
var controls := Skier.Controls.new()
var model := SkierModel.new()
var spray := Spray.new()
var cam := ChaseCamera.new()
var lens := Lens.new()
var hud := Hud.new()
var gear := GearStats.new()      ## effets du matériel porté
var engins := Engins.new(self)   ## motoneige et parapente
var courses := Courses.new(self)   ## programme d'épreuves
var replay := Replay.new(self)   ## les 90 dernières secondes
var meteo := MeteoReelle.new(self)
var menu: Menu
var map: MapView
var riding: Lift
var ride_d := 0.0
var ride_side := 1.0
var scripted := false        ## vrai pendant les tests : `controls` est piloté par le script

var _ui := CanvasLayer.new()
var _fade := ColorRect.new()
var _stack: Array[Control] = []
var _thread: Thread
var _calcul: Thread            ## épreuves de la station, calculées derrière l'écran de chargement
var _calcul_debut := 0
var _hauteurs: Array[float] = []      ## vues d'en haut encore à préparer
var _closing := false
var _loading := ""
var _wanted := ""
var _pad := false
var _photo_hint: PanelContainer
var _fps := UiKit.text("", UiKit.T_SMALL, 700)
var _fps_time := 0.0
var _fps_count := 0
var _built_with := {}        ## réglages graphiques au début du chargement
var _chauffe := -1.0         ## depuis combien de temps le monde posé finit de s'afficher ; négatif : c'est fini
var _calme := 0.0


func _ready() -> void:
	get_tree().auto_accept_quit = false   # voir quit_game
	GameInput.install()
	add_child(model)
	add_child(engins)
	add_child(courses)
	courses.finie.connect(func(r: Dictionary) -> void:
		if not Direct.actif(r.epreuve) and not r.epreuve.has("circuit"):
			_push(CoursesUi.resultat(self, r)))
	if courses.get("circuit"):
		CircuitUi.circuit = courses.get("circuit")
	if CircuitUi.circuit:
		CircuitUi.circuit.connect("ecran", open_ecran_circuit)
	add_child(replay)
	add_child(meteo)
	add_child(spray)
	add_child(cam)
	add_child(lens)
	cam.skier = skier
	cam.current = true
	add_child(_ui)
	_ui.add_child(hud)
	_ui.add_child(CoursesUi.Live.new(courses))
	_ui.add_child(Direct.new(courses))
	menu = Menu.new(self)
	_ui.add_child(menu)
	_fade.color = UiKit.SKY
	_fade.modulate.a = 0.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(UiKit.full(_fade))
	_photo_hint = _make_photo_hint()
	_photo_hint.visible = false
	_make_fps()
	hud.visible = false
	model.visible = false
	model.dress(Save.settings.outfit, Save.settings.gear == "snowboard")
	_wear_all()
	skier.board = Save.settings.gear == "snowboard"
	skier.landed.connect(_on_landed)
	skier.crashed.connect(_on_crashed)
	skier.jumped.connect(func() -> void: Sfx.play("jump", 0.7))
	skier.rescued.connect(_on_rescued)
	if skier.has_signal("figure"):
		skier.connect("figure", hud.figure)
	skier.died.connect(_on_died)
	menu.chosen.connect(request_station)
	menu.play.connect(start)
	get_window().size_changed.connect(_fit_text)
	apply_settings()
	var last: String = Save.progress.get("derniere", "")
	menu.select(last if last in PlanData.ids() else PlanData.ids()[0])
	if not scripted and str(Save.settings.get("langue", "")) == "":
		var l := ChoixLangue.new()
		l.fini.connect(back)
		_push.call_deferred(l)


# ---------------------------------------------------------------- chargement

func request_station(id: String) -> void:
	_wanted = id
	menu.set_state(true, 0.0)
	if _thread == null:
		_begin_load()


func _begin_load() -> void:
	_loading = _wanted
	_built_with = Graphics.values()
	_thread = Thread.new()
	_thread.start(World.build.bind(_loading))


func _poll_load() -> void:
	if _calcul and not _closing:
		if _calcul.is_alive():
			return
		_calcul.wait_to_finish()
		_calcul = null
		courses.call("dresser")
		_ouvrir()
	if _closing or _thread == null or _thread.is_alive():
		return
	var built: World = _thread.wait_to_finish()
	_thread = null
	if _loading != _wanted:  # le joueur a changé d'avis pendant le chargement
		if built:
			built.free()
		_begin_load()
		return
	if built == null:
		menu.panne()
		return
	if world:
		world.queue_free()
		remove_child(world)
	world = built
	add_child(world)
	world.sky.speed = Save.settings.day_speed
	if _built_with != Graphics.values():   # réglages changés pendant le chargement
		world.set_quality(Save.settings.quality)
	world.activities.toast.connect(func(titre: String, texte: String, teinte: Color, bref: bool) -> void:
		if courses.phase == Courses.Phase.LIBRE and courses.stade == null:      # pas de conseil de balade en pleine épreuve
			hud.toast(titre, texte, teinte, bref))
	skier.setup(world.station, world.snow, world.sky)
	skier.village = world.village
	skier.lifts = world.lifts
	skier.water = world.get("water")
	skier.props = world.props
	skier.parc = world.parc
	skier.solids = world.solids
	engins.monde()
	cam.setup(world.station)
	cam.village = world.village
	cam.lifts = world.lifts
	cam.solids = world.solids
	cam.tour(world.spawn(), 0.0)
	if scripted or not courses.has_method("calculer"):
		courses.monde()
		_ouvrir()
	else:
		courses.arreter()
		_calcul_debut = Time.get_ticks_msec()
		_calcul = Thread.new()
		_calcul.start(Callable(courses, "calculer"))


func _ouvrir() -> void:
	if map:
		map.queue_free()
	map = MapView.new()
	map.setup(world.station)
	map.courses = courses
	_ui.add_child(map)
	_ui.move_child(map, _fade.get_index())
	map.travel.connect(_on_travel)
	map.closed.connect(close_screen)
	map.instant = scripted
	if scripted:
		menu.set_state(false, world.activities.percent())
	elif _thread == null:      # sinon le joueur a déjà choisi une autre station
		preparer(menu.reprise, menu.epreuve)


## Le monde de la station choisie est là, même s'il finit encore de s'afficher.
func pose() -> bool:
	return world != null and _thread == null and _calcul == null


func loaded() -> bool:
	return pose() and _chauffe < 0.0


## Place le joueur à son départ derrière l'écran de chargement, le temps que tout s'affiche sans à-coup.
## Faux : rien à attendre (tests).
func preparer(resume: bool, epreuve: Dictionary) -> bool:
	if scripted:
		return not loaded()
	if pose():
		_au_depart(resume, epreuve)
		model.visible = true
		_chauffe = 0.0
		_calme = 0.0
		_hauteurs = [5000.0, 3500.0, 2400.0, 1600.0, 1000.0, 600.0, 300.0, 120.0]
		regler_3d()
	return true


func _finir_affichage(delta: float) -> void:
	world.advance(minf(delta, 0.1), skier.pos, null)
	if _hauteurs.is_empty():
		world.update_view(cam)
	else:                        # la descente du plan au départ montrera la montagne d'en haut
		var h: float = _hauteurs.pop_front()
		cam.global_transform = Transform3D(Basis.IDENTITY, skier.pos + Vector3(0.0, h, h * 0.7)).looking_at(skier.pos)
		world.update_view(cam)
		if _hauteurs.is_empty():
			cam.snap(skier.pos, skier.yaw)
		_calme = 0.0
		return
	hud.visible = true           # caché par la fiche : ses textes et sa carte se préparent aussi
	hud.refresh(skier, world.activities, world.sky, world.station, null)
	_chauffe += delta
	var pret: bool = not world.has_method("pret") or world.call("pret")
	_calme = _calme + delta if pret and delta < 0.07 else 0.0
	if _calme < 0.35 and _chauffe < 12.0:
		return
	_chauffe = -1.0
	hud.visible = false
	model.visible = false
	regler_3d()
	menu.set_state(false, world.activities.percent())


## Le menu cache la montagne : elle n'est dessinée que pour finir de se préparer.
func regler_3d() -> void:
	get_viewport().disable_3d = menu.visible and _chauffe < 0.0


## Avancement réel du chargement, 0 à 1. `World.avance` et `World.etape` sont écrits pendant la construction.
func avancement() -> float:
	if _thread == null and _calcul:
		return 0.70 + 0.16 * (1.0 - exp((_calcul_debut - Time.get_ticks_msec()) / 3000.0))
	if _thread == null:
		return 1.0 if _chauffe < 0.0 else 0.86 + 0.13 * (1.0 - exp(-_chauffe * 1.2))
	var a: Variant = (load("res://world/world.gd") as Object).get("avance")
	if a == null:
		return 0.70 * minf(menu.depuis() / maxf(1500.0, float(Save.progress.get("chargement", 5000))), 1.0)
	return 0.70 * float(a) if _loading == _wanted else 0.0


func etape() -> String:
	if _thread == null and _calcul:
		return "On trace les épreuves du jour"
	if _thread == null:
		return "Le skieur rejoint le départ"
	var e: Variant = (load("res://world/world.gd") as Object).get("etape")
	return str(e) if e and _loading == _wanted else "On prépare les pistes"


## Voile clair qui se dissipe : cache les changements de lieu.
func _flash(duration := 0.6) -> void:
	_fade.modulate.a = 1.0
	create_tween().tween_property(_fade, "modulate:a", 0.0, duration)


func _exit_tree() -> void:
	if _calcul:
		_calcul.wait_to_finish()
	if _thread:
		var w: World = _thread.wait_to_finish()
		if w:
			w.free()


# ---------------------------------------------------------------- états

## `resume` : reprend là où le joueur s'était arrêté, sinon départ du village.
## `epreuve` : va droit à son départ.
func start(resume := false, epreuve := {}) -> void:
	if not loaded():
		return
	Save.progress["derniere"] = world.station.id
	Save.store()
	var from := menu.pose()
	menu.visible = false
	hud.visible = true
	model.visible = true
	_au_depart(resume, epreuve)
	state = State.GLISSE
	if not epreuve.is_empty():
		courses.lancer(epreuve)
	elif from.is_empty():
		_flash()
	else:
		map.descend_from(from, skier.pos, skier.yaw)
	_mouse()


func _au_depart(resume: bool, epreuve: Dictionary) -> void:
	var last := saved_place(world.station.id) if resume else {}
	if not last.is_empty():
		change_sky(float(last.hour), int(last.weather), 0.0)
		place(Vector3(last.x, 0.0, last.z), Vector3(last.fx, 0.0, last.fz))
		return
	change_sky(Menu.HOURS[menu.hour][1], menu.weather - 1, 0.0)
	if epreuve.is_empty():
		place(world.spawn(), world.spawn_heading())
	else:
		place(Vector3(epreuve.depart.x, 0.0, epreuve.depart.y), Vector3(epreuve.cap.x, 0.0, epreuve.cap.y))


## Endroit de la dernière partie, vide s'il n'y en a pas (ou pas dans cette station).
static func saved_place(station := "") -> Dictionary:
	var d: Variant = Save.progress.get("reprise")
	if not d is Dictionary or not (d as Dictionary).has_all(["station", "x", "z", "fx", "fz", "hour", "weather"]):
		return {}
	return d if station == "" or d.station == station else {}


## Retient l'endroit, l'heure et le temps pour « Continuer ».
func _remember() -> void:
	if state == State.MENU or world == null or dead():
		return
	var p := skier.pos
	var f := skier.forward()
	if riding:
		var out := _exit_of(riding, ride_side)
		p = out[0]
		f = out[1]
	elif skier.engin and skier.airborne:     # on reprendra debout, sur la neige
		var spot := cam.landing_spot(p, f)
		p = spot.pos
		f = spot.heading
	var sky := world.sky
	Save.progress["reprise"] = {"station": world.station.id, "x": p.x, "z": p.z, "fx": f.x, "fz": f.z,
		"hour": sky.hour, "weather": -1 if sky.auto_weather else int(sky.weather)}
	Save.store()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


## Heure et météo : le ciel fond de l'un à l'autre. Heure négative : inchangée ; météo -1 : changeante.
func change_sky(hour: float, weather: int, seconds := 6.0) -> void:
	world.sky.fade_to(hour, weather, seconds)


func to_menu() -> void:
	courses.arreter()
	_remember()
	_clear_stack()
	_leave_lift()
	state = State.MENU
	hud.visible = false
	model.visible = false
	spray.stop()
	menu.visible = true
	menu.set_state(not loaded(), world.activities.percent())
	Sfx.quiet()
	_flash()
	_mouse()
	Save.store()


func save_now() -> void:
	_remember()
	Save.store()


## Le chargement a besoin du fil principal : l'attendre sans rendre la main bloquait le jeu pour de bon.
## La fenêtre se réduit tout de suite, puis le jeu s'arrête dès que la station en cours est lue.
func quit_game() -> void:
	if _closing:
		return
	_closing = true
	save_now()
	if _thread or _calcul:
		get_window().mode = Window.MODE_MINIMIZED
		Sfx.quiet()
		while _thread and _thread.is_alive() or _calcul and _calcul.is_alive():
			await get_tree().process_frame
	get_tree().quit()


func place(p: Vector3, heading: Vector3) -> void:
	engins.quitter()
	world.tracks.cut()
	p = cam.clear_spot(p, heading)  # ni bâtiment ni gare sur le skieur ou la caméra
	skier.place(p.x, p.z, heading)
	model.pose_from(skier, Skier.Controls.new(), 1.0)
	cam.snap(skier.pos, skier.yaw)


func ui_open() -> bool:
	return not _stack.is_empty() or (map != null and map.visible)


func _mouse() -> void:
	hud.visible = state != State.MENU and state != State.PHOTO and not ui_open()
	if scripted:
		return
	var captured := state != State.MENU and not ui_open()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	_count_fps(delta)
	_poll_load()
	if world == null:
		return
	if state == State.MENU:      # le menu montre le plan peint, le monde attend
		if _chauffe >= 0.0 and _thread == null:
			_finir_affichage(delta)
		return
	delta = minf(delta, 0.1)
	if state == State.PHOTO:
		_photo_step(delta)
	elif not ui_open():
		if not scripted:
			_read_controls()
		if state == State.REMONTEE:
			_ride_step(delta)
		elif not courses.retient(delta):
			_glide_step(delta)
		world.advance(delta, skier.pos, riding)
		if state != State.MENU:
			if riding:
				cam.follow(skier.pos, skier.yaw, 0.0, delta)
			else:
				cam.follow(skier.view_pos, skier.view_yaw, skier.speed(), delta)
			lens.drive(cam, world.sky.snowfall(), skier.wind - skier.vel, delta)
			world.activities.update(delta, skier, riding != null)
			courses.suivre(delta)
			hud.en_epreuve = not courses.epreuve.is_empty()
			hud.refresh(skier, world.activities, world.sky, world.station, riding)
			_update_prompt()
	world.update_view(cam)


func _read_controls() -> void:
	controls.lire()
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick.length() > 0.1:
		cam.look(stick * get_process_delta_time() * 620.0)


func _glide_step(delta: float) -> void:
	skier.step(delta, controls)
	if skier.engin:
		skier.engin.pose(skier, model, controls, delta)
	else:
		model.pose_from(skier, controls, delta)
	engins.suivre(delta)
	spray.drive(skier, true)
	if skier.airborne or skier.water_kind != Skier.Wet.NONE:   # la trace elle-même est creusée par skier.gd
		world.tracks.cut()
	Sfx.follow(skier, world, delta)
	GameInput.rumble(skier, delta)


func _on_landed(impact: float, air: float, spin: float) -> void:
	spray.burst(skier, clampf((impact - 1.2) / 9.0, 0.0, 1.0))
	if impact > 2.0:
		Sfx.play("land", clampf(impact / 10.0, 0.2, 1.0))
		cam.shake(clampf(impact / 18.0, 0.0, 0.6))
	if skier.fall_timer <= 0.0 and Activities.a_ski(skier):
		world.activities.landed(air, spin)
		courses.atterri(air, spin)


func _on_crashed(reason: String) -> void:
	Sfx.play({"Un arbre": "tree", "Un mur": "wall"}.get(reason, "crash"))
	spray.burst(skier, 0.9)
	cam.shake(0.8)
	hud.toast("Petite chute", reason, UiKit.ACCENT, false)
	engins.chute()


func dead() -> bool:
	return skier.death_time >= 0.0


func _on_died(cause: String) -> void:
	Sfx.play("tree" if cause == "Un arbre" else "crash")
	spray.burst(skier, 1.0)
	cam.shake(1.0)
	hud.mourn(cause)
	engins.chute()


func _on_rescued() -> void:
	_flash(0.5)
	hud.mourn("")
	if world:
		world.tracks.cut()
		cam.snap(skier.pos, skier.yaw)


# ---------------------------------------------------------------- remontées

func board_lift(l: Lift, end: int) -> void:
	engins.quitter()
	world.activities.lift_taken(l)
	world.tracks.cut()
	if l.kind == "funiculaire":  # trajet en tunnel : on passe directement à l'autre gare
		_arrive(l, 1.0 if end == 0 else -1.0)
		return
	riding = l
	ride_side = 1.0 if end == 0 else -1.0
	ride_d = 0.0 if end == 0 else l.length
	skier.vel = Vector3.ZERO
	if skier.mode != Skier.Mode.MARCHE:
		skier.mode = Skier.Mode.GLISSE
	spray.stop()
	state = State.REMONTEE
	Sfx.play("click")


func _ride_step(delta: float) -> void:
	var l := riding
	ride_d += ride_side * delta * l.speed * (RIDE_FAST if controls.tuck > 0.3 else RIDE_BOOST) * l.pace(ride_d)
	if ride_d <= 0.0 or ride_d >= l.length:
		_arrive(l, ride_side)
		return
	var xf := world.lifts.ride(l, ride_d, ride_side)
	var standing := l.kind in ["teleski", "tapis"]
	model.visible = not l.kind in ["telecabine", "telepherique"]
	if standing:
		var g := world.station.ground(xf.origin.x, xf.origin.z)
		xf.origin = world.lifts.dessus(l, ride_d) if l.kind == "tapis" else g
		var up := world.station.normal_at(g.x, g.z)
		var f := -xf.basis.z
		f = (f - up * f.dot(up)).normalized()
		xf.basis = Basis(f.cross(up), up, -f)
	elif l.kind == "telesiege":
		xf = xf.translated_local(Vector3(0.0 if int(l.info.seats) in [1, 3] else 0.26, -2.93, 0.0))   # sur un siège, pas entre deux
	else:
		xf = xf.translated_local(Vector3(0, -float(Lift.HANG[l.kind]), 0))
	if "perche" in model and "perche" in world.lifts:
		model.set("perche", world.lifts.get("perche"))
	model.pose_seated(xf, standing)
	skier.pos = xf.origin
	skier.yaw = atan2(xf.basis.z.x, xf.basis.z.z)
	Sfx.ride(l.speed, xf.origin, standing, not model.visible, world, delta)


func _arrive(l: Lift, side: float) -> void:
	var out := _exit_of(l, side)
	_leave_lift()
	place(out[0], out[1])
	if l.kind == "funiculaire":
		_flash(1.0)


## Sortie de la gare d'arrivée : [position, direction].
func _exit_of(l: Lift, side: float) -> Array[Vector3]:
	var ou := world.lifts.arrivee(l, side)      # devant la gare, sur un endroit plat et dégagé
	return [ou.origin, -ou.basis.z]


func _leave_lift() -> void:
	riding = null
	model.visible = true
	if state == State.REMONTEE:
		state = State.GLISSE


func _update_prompt() -> void:
	if dead():
		hud.prompt("", "")
		return
	if riding:
		hud.prompt("interact", "Arriver tout de suite")
		return
	var geste := engins.invite() if courses.phase == Courses.Phase.LIBRE or courses.epreuve.genre in ["vol", "motoneige"] else []
	if not geste.is_empty():
		hud.prompt(geste[0], geste[1])
		return
	if courses.pres_du_tableau():
		hud.prompt("interact", "Voir les épreuves")
		return
	var ici := courses.inscription()
	if not ici.is_empty():
		hud.prompt("interact", Langue.t("S'inscrire et partir : %s", Langue.t(ici.titre)))
		return
	var near := world.lifts.nearest_station(skier.pos, skier.forward())
	if near.is_empty() or skier.speed() > 9.0 or skier.airborne or courses.phase != Courses.Phase.LIBRE:
		hud.prompt("", "")
		return
	var l: Lift = near.lift
	if _needs_skis(l):
		hud.prompt("walk", Langue.t("Rechausser pour prendre %s", l.title()))
		return
	hud.prompt("interact", Langue.t("Monter : %s" if near.end == 0 else "Descendre : %s", l.title()))


func _needs_skis(l: Lift) -> bool:
	return skier.mode == Skier.Mode.MARCHE and l.kind in ["telesiege", "teleski"]


func _interact() -> void:
	if courses.repondre():
		return
	if riding:
		_flash(0.5)
		_arrive(riding, ride_side)
		return
	if courses.pres_du_tableau():
		open_courses()
		return
	var ici := courses.inscription()
	if not ici.is_empty():
		courses.lancer(ici)
		return
	var near := world.lifts.nearest_station(skier.pos, skier.forward())
	if near.is_empty() or courses.interdit("remontee"):
		return
	if _needs_skis(near.lift):
		hud.toast("Skis aux pieds", "Télésièges et téléskis se prennent chaussé.", UiKit.TEAL)
		return
	if skier.speed() <= 9.0 and not skier.airborne:
		board_lift(near.lift, near.end)


# ---------------------------------------------------------------- entrées

func _input(e: InputEvent) -> void:
	var was := _pad
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf((e as InputEventJoypadMotion).axis_value) > 0.4):
		_pad = true
	elif e is InputEventKey or e is InputEventMouseButton:
		_pad = false
	if was != _pad:
		hud.set_pad(_pad)
		_write_photo_hint()


func _unhandled_input(e: InputEvent) -> void:
	if world == null:
		if not _stack.is_empty() and (e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel")):
			get_viewport().set_input_as_handled()
			back()
		return
	if e.is_action_pressed("pause") or (e.is_action_pressed("ui_cancel") and ui_open()):
		get_viewport().set_input_as_handled()
		if map.visible:
			close_screen()
		elif not _stack.is_empty():
			back()
		elif state == State.PHOTO:
			_end_photo()
		elif state != State.MENU:
			open_pause()
		return
	if state == State.MENU:
		return
	if map.visible and e.is_action_pressed("map"):
		close_screen()
		return
	if ui_open():
		return
	if e is InputEventMouseMotion:
		var rel := (e as InputEventMouseMotion).relative
		if state == State.PHOTO:
			cam.fly_look(rel)
		else:
			cam.look(rel)
	elif state == State.PHOTO:
		if e.is_action_pressed("photo"):
			_end_photo()
		elif e.is_action_pressed("jump") or e.is_action_pressed("ui_accept") or (e is InputEventMouseButton and e.is_pressed() and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
			take_photo()
	elif dead():
		# un court délai : la touche tenue au moment du choc ne doit pas faire sauter l'écran
		var go := ["jump", "interact", "respawn", "ui_accept"].any(func(a: String) -> bool: return e.is_action_pressed(a))
		var click := e as InputEventMouseButton
		if skier.death_time > 0.5 and (go or (click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT)):
			skier.revive()
	elif courses.refuse(e):
		pass
	elif e.is_action_pressed("interact"):
		_interact()
	elif e.is_action_pressed("map"):
		open_map()
	elif e.is_action_pressed("journal"):
		open_journal()
	elif e.is_action_pressed("photo"):
		start_photo()
	elif e.is_action_pressed("camera"):
		cam.preset = (cam.preset + 1) % ChaseCamera.PRESETS.size()
	elif e.is_action_pressed("skins"):
		toggle_skins()
	elif e.is_action_pressed("walk"):
		toggle_walk()
	elif e.is_action_pressed("machine") and e.is_action_pressed("glider"):      # manette : un seul bouton pour les deux
		toggle_machine()
	elif e.is_action_pressed("machine"):
		engins.motoneige()
	elif e.is_action_pressed("glider"):
		engins.parapente()
	elif e.is_action_pressed("replay"):
		open_replay()
	elif e.is_action_pressed("lamp"):
		toggle_lamp()
	elif e.is_action_pressed("respawn"):
		respawn()
	elif e.is_action_pressed("help"):
		hud.recall()


func toggle_skins() -> void:
	if riding or skier.airborne or skier.engin:
		return
	if skier.mode == Skier.Mode.GLISSE and skier.speed() > 4.0:
		hud.toast("Un peu vite", "Ralentis avant de mettre les peaux.", UiKit.TEAL)
		return
	skier.mode = Skier.Mode.PEAUX if skier.mode != Skier.Mode.PEAUX else Skier.Mode.GLISSE
	Sfx.play("click")


## Enlever ou remettre les skis.
func toggle_walk() -> void:
	if riding or skier.airborne or skier.engin or skier.fall_timer > 0.0 or skier.water_kind == Skier.Wet.OPEN:
		return
	var walking := skier.mode == Skier.Mode.MARCHE
	if skier.speed() > (0.4 if walking else 1.5):
		hud.toast("Un instant", "Arrête-toi pour rechausser." if walking else "Arrête-toi avant d'enlever les skis.", UiKit.TEAL)
		return
	skier.mode = Skier.Mode.GLISSE if walking else Skier.Mode.MARCHE
	skier.push_phase = 0.0
	world.tracks.cut()
	Sfx.play("click")
	if not walking and not _walked:
		_walked = true
		hud.toast("À pied", "Garde la touche de saut pour courir.", UiKit.TEAL, false)


## Bouton de manette commun à la motoneige et au parapente.
func toggle_machine() -> void:
	engins.bascule()


## Lampe frontale.
func toggle_lamp() -> void:
	world.eclairage.frontale = not world.eclairage.frontale
	Sfx.play("click")


func respawn() -> void:
	if riding or courses.demander():
		return
	var near := world.activities.nearest_run_point(skier.pos)
	if near.is_empty():
		place(world.spawn(), world.spawn_heading())
	else:
		place(Vector3(near.pos.x, 0, near.pos.y), near.heading)
	_flash(0.4)


# ---------------------------------------------------------------- écrans

func _push(c: Control) -> void:
	for s in _stack:
		s.visible = false
	if _stack.is_empty() and state == State.MENU:
		menu.rest(true)
	_stack.append(c)
	_ui.add_child(c)
	_ui.move_child(c, _fade.get_index())
	Screens.focus_first(c)
	Sfx.quiet()
	_mouse()


func back() -> void:
	if _stack.is_empty():
		return
	(_stack.pop_back() as Control).queue_free()
	if _stack.is_empty():
		_after_screens()
	else:
		_stack[-1].visible = true
		Screens.focus_first(_stack[-1])


func close_screen() -> void:
	_clear_stack()
	_after_screens()


func _clear_stack() -> void:
	for s in _stack:
		s.queue_free()
	_stack.clear()
	if map:
		map.leave()


func _after_screens() -> void:
	if state == State.MENU:
		menu.visible = true
		menu.rest(false)
		menu.set_state(not loaded(), world.activities.percent() if world else 0.0)
	Save.store()
	_mouse()


func open_pause() -> void:
	_remember()
	_push(Screens.pause(self))
func open_settings() -> void: _push(SettingsScreen.build(self))
func open_gear() -> void: _push(Wardrobe.new(self))
func open_identite() -> void: _push(Identite.new(self))
func open_credits() -> void: _push(Screens.credits(self))
func open_replay() -> void:
	if replay.duree() > 1.0:
		_push(ReplayView.new(self, replay))


func open_journal() -> void:
	if loaded():  # sinon le carnet lirait la station qui s'en va
		_push(Screens.journal(self, world.activities))


func open_courses() -> void:
	if pose():
		_push(CoursesUi.programme(self))


func open_circuit() -> void: _push(CircuitUi.saison(self))
func open_ecran_circuit(nom: String) -> void: _push(CircuitUi.ecran(self, nom))


func open_objectifs() -> void:
	if loaded():
		_push(Collection.objectifs(self, world.activities))


func open_collection() -> void:
	if loaded():
		_push(Collection.page(self, world.activities))


func open_map() -> void:
	_clear_stack()
	Sfx.quiet()
	map.open(skier.pos, skier.yaw)
	_mouse()


func _on_travel(p: Vector3, heading: Vector3) -> void:
	_leave_lift()
	var spot := cam.landing_spot(p, heading)
	place(spot.pos, spot.heading)
	close_screen()


func set_gear(gear: String, outfit: int) -> void:
	Save.settings.gear = gear
	if outfit != Save.settings.outfit:      # un nouvel ensemble remplace les pièces choisies une à une
		Save.settings.wear = {}
	Save.settings.outfit = outfit
	skier.board = gear == "snowboard"
	model.dress(outfit, skier.board)
	_wear_all()
	if state != State.MENU:
		model.pose_from(skier, Skier.Controls.new(), 1.0)
	Save.store()


## Une pièce de vrai matériel ; id vide : celle de la tenue.
func wear(family: String, article: String) -> void:
	var worn: Dictionary = Save.settings.wear
	worn.erase(family)
	if article != "":
		worn[family] = article
	_wear_all()
	if state != State.MENU:
		model.pose_from(skier, Skier.Controls.new(), 1.0)
	Save.store()


func _wear_all() -> void:
	model.wear(Wardrobe.look())
	SkierGear.corps(model, Identites.joueur())
	gear = GearStats.of(Wardrobe.look(), Save.settings.gear == "snowboard")
	skier.gear = gear
	model.tenue = gear.tenue


## Qualité générale : règle toutes les lignes d'un coup.
func set_quality(q: int) -> void:
	Graphics.preset(q)
	Graphics.apply_window(get_viewport(), not scripted)
	if world:
		world.set_quality(q)
	_spray_graphics()
	Save.store()


## Une ligne de la page Image, appliquée tout de suite.
func set_graphic(key: String, value: Variant) -> void:
	Graphics.put(key, value)
	if key in Graphics.WINDOW:
		Graphics.apply_window(get_viewport(), not scripted)
	else:
		_spray_graphics()
		if world:
			world.apply_graphics(Graphics.values())
	Save.store()


## Les gerbes vivent hors du monde.
func _spray_graphics() -> void:
	spray.apply_graphics(Graphics.values())


## Touches changées : tout ce qui en affiche une se réécrit.
func keys_changed() -> void:
	hud.set_pad(_pad)
	_write_photo_hint()
	Save.store()


## Taille du texte choisie, un peu relevée dans les petites fenêtres.
func _fit_text() -> void:
	get_window().content_scale_factor = Save.settings.ui_scale * clampf(900.0 / maxf(get_window().size.y, 1.0), 1.0, 1.15)


func apply_settings() -> void:
	_fit_text()
	_fps.visible = false
	Graphics.apply_window(get_viewport(), not scripted)
	_spray_graphics()
	if not scripted:
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if Save.settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		var now := DisplayServer.window_get_mode()
		if Save.settings.fullscreen != (now == DisplayServer.WINDOW_MODE_FULLSCREEN):
			DisplayServer.window_set_mode(mode)
	if world:
		world.sky.speed = Save.settings.day_speed
		world.sky.update_blur()
	Save.store()


## Compteur d'images, à droite sous l'heure et l'altitude.
func _make_fps() -> void:
	_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	_fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps.offset_right = -UiKit.S5
	_fps.offset_top = UiKit.S5 + 62
	_fps.add_theme_font_override("font", UiKit.font(700))
	_fps.add_theme_color_override("font_outline_color", UiKit.INK)
	_fps.add_theme_constant_override("outline_size", 8)
	_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_fps)


func _count_fps(delta: float) -> void:
	_fps.visible = bool(Save.settings.show_fps) and state in [State.GLISSE, State.REMONTEE]
	_fps_time += delta
	_fps_count += 1
	if _fps_time < 0.5:
		return
	_fps.text = Langue.t("%d images/s", roundi(_fps_count / _fps_time))
	_fps_time = 0.0
	_fps_count = 0


# ---------------------------------------------------------------- photo

func _make_photo_hint() -> PanelContainer:
	var root := Control.new()
	root.theme = UiKit.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(UiKit.full(root))
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.flat(UiKit.PLATE, UiKit.RADIUS, Vector2(UiKit.S4, UiKit.S3)))
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 40)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(p)
	return p


func _write_photo_hint() -> void:
	for c in _photo_hint.get_children():
		_photo_hint.remove_child(c)
		c.queue_free()
	var list := [[UiKit.key_name("jump", _pad), "Prendre la photo"], [UiKit.key_name("skins", _pad), "Descendre"],
		[UiKit.key_name("interact", _pad), "Monter"], [UiKit.key_name("photo", _pad), "Quitter"]]
	_photo_hint.add_child(UiKit.key_row(list, _pad))
	_photo_hint.reset_size()


func start_photo() -> void:
	if state == State.REMONTEE or skier.airborne:
		return
	state = State.PHOTO
	hud.visible = false
	_write_photo_hint()
	_photo_hint.visible = true
	Sfx.quiet()


func _end_photo() -> void:
	state = State.GLISSE
	hud.visible = true
	_photo_hint.visible = false
	cam.snap(skier.pos, skier.yaw)


func _photo_step(delta: float) -> void:
	var up := Input.get_action_strength("interact") - Input.get_action_strength("skins")
	cam.fly(Vector3(Input.get_axis("steer_left", "steer_right"), up, Input.get_axis("tuck", "brake")), delta)
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick.length() > 0.1:
		cam.fly_look(stick * delta * 500.0)


func take_photo() -> void:
	_ui.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_ui.visible = true
	var folder := Save.path.get_base_dir().path_join("photos")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var file := folder.path_join("%s_%s.png" % [world.station.id, Time.get_datetime_string_from_system().replace(":", "-")])
	var ok := Save.persistent and img.save_png(file) == OK
	Sfx.play("photo")
	hud.visible = true
	if world.activities.photo_taken(cam).is_empty():
		hud.toast("Photo prise", "Rangée dans le dossier photos." if ok else "Non enregistrée.", UiKit.TEAL, not ok)
	get_tree().create_timer(2.5).timeout.connect(func() -> void: hud.visible = state != State.PHOTO and state != State.MENU)
