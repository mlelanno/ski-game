class_name ReplayView
extends Control
## Revoir les 90 dernières secondes, choisir ses caméras et en faire une vidéo.
## La partie est arrêtée pendant ce temps ; en sortant, tout revient où c'était.

enum Vue { SUIVI, DRONE, BORD, SKIEUR, LIBRE }
const VUES := ["Suivi", "Drone", "Bord de piste", "Vue du skieur", "Libre"]
const VITESSES := [0.25, 0.5, 1.0]
const TAILLE := Vector2i(1920, 1080)
const ELAN := 24                 ## images jouées avant la première écrite : neige en l'air, traces dessinées
const QUALITE := 0.9
const BUS := ["Glisse", "Ambiance", "Effets", "Musique"]

signal finie(chemins: PackedStringArray)   ## vide si la vidéo est abandonnée

var main: Main
var film: Replay
var t := 0.0
var joue := true
var vitesse := 1.0
var vue := Vue.SUIVI
var de := 0.0                    ## coupe
var a := 0.0
var cadence := 30
var export := false
var dossier := ""

var _avant := 0
var _pose_a := -1.0              ## instant déjà affiché
var _spots: Array = []           ## bord de piste : [jusqu'à, position, ou null : suivi]
var _drone := Vector2(5.0, 0.0)  ## hauteur, cap lissé
var _regard := Quaternion.IDENTITY
var _coupe := true               ## caméra à placer sans lissage
var _garde := {}
var _tetes: Array[VisualInstance3D] = []
var _annule := false

var _bande: Array = []
var _voix := AudioStreamPlayer.new()
var _flux: AudioStreamGeneratorPlayback
var _lu := 0.0

var _barre: Barre
var _bas: PanelContainer
var _lecture: Button
var _d_vue: UiKit.Dial
var _d_vitesse: UiKit.Dial
var _commandes: Array[Control] = []
var _b_video: Button
var _b_dossier: Button
var _etat := UiKit.text("", UiKit.T_SMALL, 600)


class Barre extends Control:
	## Barre de temps : clic ou glisser, gauche et droite d'une seconde.
	signal choisi(t: float)
	var v: ReplayView
	var _tient := false

	func _init(vue_: ReplayView) -> void:
		v = vue_
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = Vector2(0, 46)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _x(temps: float) -> float:
		return clampf((temps - v.film.debut()) / maxf(v.film.duree(), 0.01), 0.0, 1.0) * size.x

	func _gui_input(e: InputEvent) -> void:
		if v.export:
			return
		if e.is_action_pressed("ui_left", true) or e.is_action_pressed("ui_right", true):
			choisi.emit(v.t + (1.0 if e.is_action_pressed("ui_right", true) else -1.0))
			accept_event()
		elif e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_tient = e.is_pressed()
			if _tient:
				_viser((e as InputEventMouseButton).position.x)
			accept_event()
		elif e is InputEventMouseMotion and _tient:
			_viser((e as InputEventMouseMotion).position.x)

	func _viser(x: float) -> void:
		choisi.emit(v.film.debut() + clampf(x / size.x, 0.0, 1.0) * v.film.duree())

	func _draw() -> void:
		var y := size.y * 0.5
		draw_rect(Rect2(0, y - 5, size.x, 10), UiKit.WELL)
		draw_rect(Rect2(_x(v.de), y - 5, _x(v.a) - _x(v.de), 10), UiKit.SNOW_SOFT)
		for c: float in [v.de, v.a]:
			var sens := 1.0 if c == v.de else -1.0
			draw_rect(Rect2(_x(c) - 2.0, y - 16, 4, 32), UiKit.SNOW)
			draw_rect(Rect2(_x(c) + (0.0 if sens > 0.0 else -10.0), y - 16, 10, 4), UiKit.SNOW)
			draw_rect(Rect2(_x(c) + (0.0 if sens > 0.0 else -10.0), y + 12, 10, 4), UiKit.SNOW)
		draw_circle(Vector2(_x(v.t), y), 12.0, UiKit.HERE if has_focus() else UiKit.PLAYER)


func _init(m: Main, f: Replay) -> void:
	main = m
	film = f
	dossier = Save.path.get_base_dir().path_join("videos")


func _ready() -> void:
	theme = UiKit.theme()
	UiKit.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_garde = {"cam": main.cam.global_transform, "fov": main.cam.fov, "near": main.cam.near, "temps": Engine.time_scale, "lentille": main.lens.visible, "muets": []}
	for b: String in BUS:
		var i := AudioServer.get_bus_index(b)
		_garde.muets.append(AudioServer.is_bus_mute(i))
		AudioServer.set_bus_mute(i, true)
	main.lens.visible = false
	film.entrer()
	de = film.debut()
	a = film.fin()
	t = maxf(de, a - 12.0)
	for n: String in main.model._parts:
		for mot: String in ["Tete", "Casque", "Masque", "Bonnet", "Cheveux", "Lunettes", "Cagoule"]:
			if n.begins_with(mot):
				_tetes.append(main.model._parts[n])
	_bande = film.bande()
	var g := AudioStreamGenerator.new()
	g.mix_rate = film._taux
	g.buffer_length = 0.12
	_voix.stream = g
	add_child(_voix)
	_construire()
	_avant = Time.get_ticks_usec()


func _exit_tree() -> void:
	Engine.time_scale = _garde.temps
	film.sortir()
	if is_instance_valid(main.cam):
		main.cam.global_transform = _garde.cam
		main.cam.fov = _garde.fov
	main.lens.visible = _garde.lentille
	for i in BUS.size():
		AudioServer.set_bus_mute(AudioServer.get_bus_index(BUS[i]), _garde.muets[i])


# ---------------------------------------------------------------- écran

func _construire() -> void:
	_bas = PanelContainer.new()
	_bas.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK_DEEP, 0, Vector2(UiKit.S6, UiKit.S4)))
	_bas.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bas.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_bas)
	var v := UiKit.vbox(UiKit.S2)
	_bas.add_child(v)
	_barre = Barre.new(self)
	_barre.choisi.connect(aller)
	v.add_child(_barre)
	var h := UiKit.hbox(UiKit.S4)
	v.add_child(h)
	_lecture = _bouton(h, "Pause", basculer, true)
	_lecture.custom_minimum_size.x = 150
	_d_vue = _cadran(h, "Caméra", 0.0, VUES, func(x: float) -> void: changer_vue(int(x)))
	_d_vitesse = _cadran(h, "Vitesse", 2.0, ["x0,25", "x0,5", "x1"], func(x: float) -> void: vitesse = VITESSES[int(x)])
	_bouton(h, "Début ici", func() -> void: couper(t, a))
	_bouton(h, "Fin ici", func() -> void: couper(de, t))
	h = UiKit.hbox(UiKit.S4)
	v.add_child(h)
	_b_video = UiKit.button("Enregistrer la vidéo", _video)
	_b_video.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	h.add_child(_b_video)
	_cadran(h, "Fluidité", 0.0, ["30 images/s", "60 images/s"], func(x: float) -> void: cadence = 60 if x > 0.5 else 30)
	_b_dossier = _bouton(h, "Ouvrir le dossier", ouvrir_dossier)
	_etat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_etat.clip_text = true
	_etat.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(_etat)
	_bouton(h, "Reprendre le jeu", main.close_screen)
	_ecrire_aide()


func _bouton(ou: Container, texte: String, action: Callable, premier := false) -> Button:
	var b := UiKit.button(texte, action, premier)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ou.add_child(b)
	_commandes.append(b)
	return b


func _cadran(ou: Container, texte: String, valeur: float, choix: Array, action: Callable) -> UiKit.Dial:
	var d := UiKit.Dial.new(texte, valeur, choix)
	d.changed.connect(action)
	d.custom_minimum_size.x = 400
	ou.add_child(d)
	_commandes.append(d)
	return d


func _ecrire_aide() -> void:
	var pad := main._pad
	var touches: Array = [["X" if pad else "Espace", "Lire, arrêter"], ["Y" if pad else "C", "Caméra"], ["LB RB" if pad else ", .", "Image par image"]]
	if vue == Vue.LIBRE:
		touches.append_array([["Sticks", "Voler"], ["LT RT", "Descendre, monter"]] if pad else [["ZQSD", "Voler"], ["A E", "Descendre, monter"], ["Clic droit", "Regarder"]])
	var fond := PanelContainer.new()
	fond.add_theme_stylebox_override("panel", UiKit.flat(UiKit.PLATE, UiKit.RADIUS, Vector2(UiKit.S4, UiKit.S2)))
	fond.add_child(UiKit.key_row(touches, pad))
	fond.position = Vector2(UiKit.S6, UiKit.S5)
	add_child(fond)
	var vieux := get_node_or_null("Aide")
	if vieux:
		vieux.name = "Vieille"
		vieux.queue_free()
	fond.name = "Aide"


func basculer() -> void:
	if export:
		return
	joue = not joue
	if joue and t >= a - 0.02:
		aller(de)
	_couper_son()


func aller(quand: float) -> void:
	if export:
		return
	t = clampf(quand, film.debut(), film.fin())
	_pose_a = -1.0
	_coupe = true
	_couper_son()


func couper(debut: float, fin_: float) -> void:
	if fin_ - debut < 0.2:
		_etat.text = "Le début doit rester avant la fin."
		return
	de = debut
	a = fin_
	_etat.text = Langue.t("Extrait de %s s", _virgule(a - de))


func changer_vue(v: int) -> void:
	if posmod(v, VUES.size()) == Vue.LIBRE and vue == Vue.SKIEUR:   # partir d'à côté du skieur, pas de sa tête
		vue = Vue.DRONE
		_coupe = true
		filmer(main.cam, t, 0.0)
	vue = posmod(v, VUES.size()) as Vue
	_d_vue.value = vue
	_d_vue.queue_redraw()
	_coupe = true
	_pose_a = -1.0
	_ecrire_aide()


func _virgule(x: float) -> String:
	return Langue.decimal(x, 1)


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var prise := true
	if export:
		if e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause"):
			_annule = true
		elif not (e is InputEventMouse or e.is_action("ui_accept")):
			return
		else:
			prise = false
	elif e is InputEventKey and e.is_pressed():
		match (e as InputEventKey).keycode:
			KEY_SPACE when not e.is_echo(): basculer()
			KEY_C when not e.is_echo(): changer_vue(vue + 1)
			KEY_COMMA, KEY_SEMICOLON: _une_image(-1)
			KEY_PERIOD, KEY_COLON: _une_image(1)
			KEY_I: couper(t, a)
			KEY_O: couper(de, t)
			_: prise = false
	elif e is InputEventJoypadButton and e.is_pressed():
		match (e as InputEventJoypadButton).button_index:
			JOY_BUTTON_X: basculer()
			JOY_BUTTON_Y: changer_vue(vue + 1)
			JOY_BUTTON_LEFT_SHOULDER: _une_image(-1)
			JOY_BUTTON_RIGHT_SHOULDER: _une_image(1)
			_: prise = false
	elif e is InputEventJoypadMotion and vue == Vue.LIBRE and (e as InputEventJoypadMotion).axis < 2:
		pass                                            # le stick vole, il ne parcourt pas les boutons
	elif e is InputEventMouseMotion and vue == Vue.LIBRE and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		main.cam.fly_look((e as InputEventMouseMotion).relative)
	else:
		prise = false
	if prise:
		get_viewport().set_input_as_handled()


func _une_image(sens: int) -> void:
	joue = false
	aller(t + sens / 60.0 + 0.0001)


# ---------------------------------------------------------------- lecture

func _process(_d: float) -> void:
	var ici := Time.get_ticks_usec()
	var reel := minf((ici - _avant) * 1e-6, 0.1)
	_avant = ici
	if export:
		return
	var avance := 0.0
	if joue and is_visible_in_tree():
		avance = minf(reel * vitesse, a - t) if t < a else 0.0
		t += avance
		if t >= a - 0.001:
			joue = false
	Engine.time_scale = vitesse if joue else 0.0001
	if t != _pose_a or vue == Vue.LIBRE:
		if t != _pose_a:
			film.poser(t, avance)
		_pose_a = t
		if vue == Vue.LIBRE:
			_voler(reel)
		filmer(main.cam, t, reel)
	_parler()
	_lecture.text = "Pause" if joue else "Lecture"
	_barre.queue_redraw()


func _voler(reel: float) -> void:
	var p := Vector3(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), 0, Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if p.length() < 0.18:
		p = Vector3.ZERO
	p.y = Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	p.x += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	p.z += float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	p.y += float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	var r := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if r.length() > 0.18:
		main.cam.fly_look(r * reel * 900.0)
	main.cam.fly(p, reel)


func _couper_son() -> void:
	_voix.stop()
	_flux = null


## Donne au haut-parleur la suite du son enregistré, au même ralenti que l'image.
func _parler() -> void:
	if not joue:
		if _voix.playing:
			_couper_son()
		return
	if _flux == null:
		_voix.play()
		_flux = _voix.get_stream_playback() as AudioStreamGeneratorPlayback
		_lu = film.echantillon(_bande, t)
		if _flux == null:
			return
	_voix.pitch_scale = vitesse
	var cible := film.echantillon(_bande, t)
	if absf(_lu - cible) > film._taux * 0.25:
		_lu = cible
	var n := mini(_flux.get_frames_available(), (_bande[0] as PackedVector2Array).size() - int(_lu))
	if n > 0:
		_flux.push_buffer((_bande[0] as PackedVector2Array).slice(int(_lu), int(_lu) + n))
		_lu += n


# ---------------------------------------------------------------- caméras

## Place `c` pour l'instant `quand`. `pas` : durée de l'image, pour les lissages.
func filmer(c: Camera3D, quand: float, pas: float) -> void:
	var avant := c.global_transform
	_cadrer(c, quand, pas)
	# Changement de plan : terrain, forêt et eau sont choisis d'après la vue, sinon une image sort avec le sol troué.
	if avant.origin.distance_to(c.global_position) > 3.0 or avant.basis.z.dot(c.global_basis.z) < 0.9:
		main.world.update_view(c)


func _cadrer(c: Camera3D, quand: float, pas: float) -> void:
	var vol := film.en_vol(quand)
	c.near = _garde.near
	match vue:
		Vue.SUIVI:
			var s := film.camera(quand)
			c.global_transform = s[0]
			c.fov = s[1]
		Vue.DRONE:
			_filmer_drone(c, quand, pas, vol)
		Vue.BORD:
			var poste: Variant = _poste(quand)
			if poste == null:          # rien de dégagé ici : caméra de suivi
				var suivi := film.camera(quand)
				c.global_transform = suivi[0]
				c.fov = suivi[1]
				_coupe = false
				return
			var p: Vector3 = poste
			var cible := _lisse(quand, 0.12) + Vector3.UP * (3.0 if vol else 1.0)
			c.global_position = p
			c.look_at(cible)
			c.fov = clampf(rad_to_deg(2.0 * atan((7.5 if vol else 3.4) / maxf(p.distance_to(cible), 1.0))), 12.0, 62.0)
		Vue.SKIEUR:
			var sq := main.model._skeleton
			var tete := sq.global_transform * sq.get_bone_global_pose(main.model._bone.tete[0])
			var q := (tete.basis * (main.model._bone.tete[1] as Transform3D).basis.inverse()).get_rotation_quaternion()
			_regard = q if _coupe else _regard.slerp(q, 1.0 - exp(-pas * vitesse * 14.0))
			var b := Basis(_regard)     # le personnage regarde vers -z
			var oeil := tete.origin + b * Vector3(0, 0.12, -0.14)
			oeil.y = maxf(oeil.y, main.world.station.height_at(oeil.x, oeil.z) + 0.35)     # visage dans la neige après une chute
			c.global_transform = Transform3D(b, oeil)
			c.fov = 82.0
			c.near = 0.05
			for n in _tetes:
				n.layers = 0
	_coupe = false


func _poste(quand: float) -> Variant:
	if _spots.is_empty():
		_reperer()
	for s: Array in _spots:
		if quand < s[0]:
			return s[1]
	return _spots[-1][1]


func _lisse(quand: float, large: float) -> Vector3:
	var p := Vector3.ZERO
	for i in 7:
		p += film.position(clampf(quand + (i - 3) / 3.0 * large, film.debut(), film.fin()))
	return p / 7.0


func _filmer_drone(c: Camera3D, quand: float, pas: float, vol: bool) -> void:
	var p := _lisse(quand, 0.5) + Vector3.UP * (2.5 if vol else 1.0)
	var va := film.position(minf(quand + 1.2, film.fin())) - film.position(maxf(quand - 1.2, film.debut()))
	var cap := atan2(va.x, va.z) if Vector2(va.x, va.z).length() > 1.5 else _drone.y
	var recul := 17.0 if vol else 8.5
	var haut := 24.0
	var vers := Vector3.ZERO
	for h: float in [4.0, 6.0, 9.0, 13.0, 18.0, 24.0]:
		var angle := (cap if _coupe else _drone.y) + PI * 0.82 + sin((quand - film.debut()) * 0.22) * 0.9
		vers = Vector3(sin(angle), 0, cos(angle)) * recul
		if _vue_libre(p + vers + Vector3.UP * h, p):
			haut = h
			break
	if _coupe:
		_drone = Vector2(haut, cap)
	else:
		var k := pas * (vitesse if not export else 1.0)
		_drone.x = lerpf(_drone.x, haut, 1.0 - exp(-k * (3.5 if haut > _drone.x else 0.7)))
		_drone.y = lerp_angle(_drone.y, cap, 1.0 - exp(-k * 0.8))
	var o := p + vers + Vector3.UP * _drone.x
	o.y = maxf(o.y, main.cam._floor(o.x, o.z) + 1.5)
	c.global_position = o
	c.look_at(p)
	c.fov = 52.0


## Aucun mur sur la ligne de vue : une boule large d'abord, puis moitié par moitié là où elle touche.
func _sans_mur(o: Vector3, p: Vector3) -> bool:
	var long := o.distance_to(p)
	if not main.cam._hits((o + p) * 0.5, long * 0.5 + (0.2 if long < 0.5 else 1.1)):
		return true
	if long < 0.5:
		return false
	var m := (o + p) * 0.5
	return _sans_mur(o, m) and _sans_mur(m, p)


## Ni relief, ni mur, ni tronc entre la caméra et le skieur.
func _vue_libre(o: Vector3, p: Vector3) -> bool:
	if main.cam._hits(o, 0.6):
		return false
	var st := main.world.station
	var n := clampi(int(o.distance_to(p) / 3.0), 4, 14)
	for i in n:
		var q := o.lerp(p, i / float(n))
		var sol := st.height_at(q.x, q.z)
		if q.y < sol + 0.5:
			return false
		if i % 3 == 1 and q.y < sol + 25.0 and main.cam._hits(q, 0.2):
			return false
		if q.y < sol + 7.0:                               # branches comprises
			for s: Vector3 in st.trees_near(q.x, q.z):
				if Vector2(q.x - s.x, q.z - s.y).length() < 1.3 + s.z:
					return false
	return true


## Choisit d'avance où poser le trépied : au bord du passage, sur la neige, le skieur bien en vue.
func _reperer() -> void:
	var t0 := film.debut()
	var bout := film.fin()
	while t0 < bout - 0.05 and _spots.size() < 100:
		var devant := minf(t0 + 2.4, bout)
		var p := film.position(devant)
		var va := film.position(minf(devant + 0.6, bout)) - film.position(maxf(devant - 0.6, t0))
		va.y = 0.0
		var allure := va.length() / 1.2
		var f := va.normalized() if va.length() > 0.5 else -main.skier.forward()
		var choix := Vector3.ZERO
		var mieux := 3.5               # au moins 4 instants dégagés sur 5
		var essais: Array = []
		for large: float in [5.0, 8.0, 12.0, 18.0]:
			for cote: float in [1.0, -1.0]:
				for avant: float in [0.0, 6.0, -5.0]:
					essais.append([absf(large - 8.0) * 0.03 + absf(avant) * 0.02, large, cote, avant])
		essais.sort()
		for e: Array in essais:
			var o: Vector3 = p + f.cross(Vector3.UP) * e[2] * (e[1] + allure * 0.12) + f * e[3]
			o.y = main.cam._floor(o.x, o.z) + 1.55
			if main.cam._hits(o, 0.7):
				continue
			var note := 5
			for i in 5:
				var q := film.position(minf(lerpf(t0 + 0.2, devant + 0.8, i / 4.0), bout)) + Vector3.UP
				note -= int(not _bien_vu(o, q))
				if note <= mieux:
					break
			if note > mieux:
				mieux = note
				choix = o
				if note == 5:
					break
		if mieux <= 3.5:
			_au_suivi(devant)
			t0 = devant
			continue
		# On garde ce point de vue jusqu'à ce que le skieur l'ait dépassé, ou qu'un obstacle le cache 0,4 s.
		var u := t0
		var passe := INF
		var cache := 0.0
		while u < bout and u - t0 < 14.0:
			u += 0.2
			var q := film.position(minf(u, bout))
			var d := Vector2(q.x - choix.x, q.z - choix.z).length()
			passe = minf(passe, d)
			cache = 0.0 if _bien_vu(choix, q + Vector3.UP) else cache + 0.2
			if cache > 0.35:
				u -= cache
				break
			if u > devant and d > maxf(passe + 9.0, 22.0):
				break
		if u - t0 < 1.2 and u < bout:          # trop court pour un plan
			_au_suivi(devant)
			t0 = devant
			continue
		_spots.append([u if u < bout else INF, choix])
		t0 = u
	if _spots.is_empty():
		_spots.append([INF, null])


## Assez près (brouillard, parapente haut) et rien devant.
func _bien_vu(o: Vector3, p: Vector3) -> bool:
	return o.distance_to(p) < 80.0 and _sans_mur(o, p) and _vue_libre(o, p)


func _au_suivi(jusque: float) -> void:
	if not _spots.is_empty() and _spots[-1][1] == null:
		_spots[-1][0] = jusque
	else:
		_spots.append([jusque, null])


# ---------------------------------------------------------------- vidéo

func ouvrir_dossier() -> void:
	DirAccess.make_dir_recursive_absolute(dossier)
	OS.shell_open(ProjectSettings.globalize_path(dossier))


func _video() -> void:
	if export:
		_annule = true
	else:
		exporter()


## Nom libre dans le dossier : station, date, heure.
func _nom() -> String:
	var d := Time.get_datetime_dict_from_system()
	var base := "%s/%s_%04d-%02d-%02d_%02dh%02d" % [dossier, main.world.station.id, d.year, d.month, d.day, d.hour, d.minute]
	var n := base
	var k := 2
	while FileAccess.file_exists(n + ".avi"):
		n = "%s_%d" % [base, k]
		k += 1
	return n


## Écrit l'extrait image par image. Chaque image attend la précédente : le film est fluide quel que soit le PC.
func exporter() -> void:
	if export:
		return
	export = true
	_annule = false
	joue = false
	_couper_son()
	for c in _commandes:
		c.visible = false
	_b_video.text = "Annuler"
	_b_video.grab_focus()
	var erreur := DirAccess.make_dir_recursive_absolute(dossier)
	var base := _nom()
	var chemins := PackedStringArray([base + ".avi"])
	var avi := Avi.new()
	if erreur == OK:
		erreur = avi.ouvrir(chemins[0], TAILLE, cadence, int(film._taux))
	var ecran := get_viewport()
	var scene := SubViewport.new()
	scene.size = TAILLE
	scene.world_3d = ecran.find_world_3d()
	scene.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	scene.use_occlusion_culling = ecran.use_occlusion_culling
	scene.positional_shadow_atlas_size = ecran.positional_shadow_atlas_size
	scene.mesh_lod_threshold = ecran.mesh_lod_threshold
	Graphics.apply_window(scene, false)
	scene.scaling_3d_scale = maxf(scene.scaling_3d_scale, 1.0)
	add_child(scene)
	var c := Camera3D.new()
	scene.add_child(c)
	c.far = main.cam.far
	c.cull_mask = main.cam.cull_mask
	c.attributes = main.cam.attributes
	c.environment = main.cam.environment
	c.compositor = main.cam.compositor
	c.current = true
	var apercu := TextureRect.new()
	apercu.texture = scene.get_texture()
	apercu.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	apercu.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	UiKit.full(apercu)
	add_child(apercu)
	move_child(apercu, 0)
	(get_node("Aide") as Control).visible = false
	var limite := Engine.max_fps
	var synchro := DisplayServer.window_get_vsync_mode()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	ecran.disable_3d = true

	var pas := vitesse / cadence
	var total := maxi(1, floori((a - de) / pas))
	var attente: Array[Array] = []                       # [tâche, [jpeg], son]
	var son := film.echantillon(_bande, de)
	var depart := Time.get_ticks_msec()
	var avant := Time.get_ticks_usec()
	_coupe = true
	for i in range(-ELAN, total):
		if _annule or erreur != OK:
			break
		t = clampf(de + i * pas, film.debut(), film.fin())
		film.poser(t, pas)
		filmer(main.cam, t, 1.0 / cadence)
		c.global_transform = main.cam.global_transform
		c.fov = main.cam.fov
		c.near = main.cam.near
		var ici := Time.get_ticks_usec()
		Engine.time_scale = clampf(pas / maxf((ici - avant) * 1e-6, 0.002), 0.001, 4.0)
		avant = ici
		await RenderingServer.frame_post_draw
		if i >= 0:
			var img := scene.get_texture().get_image()
			var boite: Array[PackedByteArray] = [PackedByteArray()]
			var tache := WorkerThreadPool.add_task(func() -> void:
				img.convert(Image.FORMAT_RGB8)
				boite[0] = img.save_jpg_to_buffer(QUALITE))
			var ideal := film.echantillon(_bande, t)
			if absf(son - ideal) > film._taux * 0.1:
				son = ideal
			var n := int((i + 1) * film._taux / cadence) - int(i * film._taux / cadence)
			attente.append([tache, boite, _pcm(son, n)])
			son += n * vitesse
			while not attente.is_empty() and (attente.size() > 10 or WorkerThreadPool.is_task_completed(attente[0][0])):
				_ecrire(avi, attente.pop_front())
			if avi.plein():
				while not attente.is_empty():
					_ecrire(avi, attente.pop_front())
				erreur = avi.fermer()
				chemins.append("%s_partie%d.avi" % [base, chemins.size() + 1])
				avi = Avi.new()
				if erreur == OK:
					erreur = avi.ouvrir(chemins[-1], TAILLE, cadence, int(film._taux))
			if avi.erreur != OK:
				erreur = avi.erreur
			var passe := (Time.get_ticks_msec() - depart) * 0.001
			var reste := passe / (i + 1) * (total - i - 1)
			_barre.queue_redraw()
			_etat.text = Langue.t("Image %d sur %d. Encore %d s environ.", [i + 1, total, ceili(reste)])
		await get_tree().process_frame

	while not attente.is_empty():
		_ecrire(avi, attente.pop_front())
	if erreur == OK and not _annule:
		erreur = avi.fermer()
	if erreur != OK or _annule:
		avi.jeter()
		for p in chemins:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		_etat.text = "Vidéo abandonnée." if _annule else Langue.t("Écriture impossible (%s). Reste-t-il de la place sur le disque ?", error_string(erreur))
		chemins.clear()
	else:
		_etat.text = Langue.t("Vidéo prête : %s", ", ".join(Array(chemins).map(func(p: String) -> String: return p.get_file())))
	ecran.disable_3d = false
	Engine.max_fps = limite
	DisplayServer.window_set_vsync_mode(synchro)
	c.compositor = null
	apercu.queue_free()
	scene.queue_free()
	for b in _commandes:
		b.visible = true
	(get_node("Aide") as Control).visible = true
	_b_video.text = "Enregistrer la vidéo"
	export = false
	_b_dossier.grab_focus()
	aller(de)
	finie.emit(chemins)


func _ecrire(avi: Avi, x: Array) -> void:
	WorkerThreadPool.wait_for_task_completion(x[0])
	avi.image(x[1][0])
	avi.son(x[2])


## `n` échantillons 16 bits stéréo à partir de `d`, étirés avec le ralenti.
func _pcm(d: float, n: int) -> PackedByteArray:
	var s: PackedVector2Array = _bande[0]
	var o := PackedByteArray()
	o.resize(n * 4)
	var bout := s.size() - 1
	for i in n:
		var x := d + i * vitesse
		var j := int(x)
		if j < 0 or j >= bout:
			continue
		var e := s[j].lerp(s[j + 1], x - j)
		o.encode_s16(i * 4, int(clampf(e.x, -1.0, 1.0) * 32767.0))
		o.encode_s16(i * 4 + 2, int(clampf(e.y, -1.0, 1.0) * 32767.0))
	return o
