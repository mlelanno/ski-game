extends "res://tests/ui_check.gd"
## Interface de la V3, avec de vraies entrées clavier et manette :
## godot --path game res://tests/v3_interface.tscn -- <station> [dossier de captures]
## Chaque réglage et chaque touche sont changés un par un depuis la page des réglages, puis on vérifie
## leur effet. Avec un dossier : captures de chaque page, trois tailles d'écran, deux tailles de texte.

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const SPARE := [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F12, KEY_INSERT, KEY_HOME, KEY_PAGEDOWN, KEY_PAGEUP, KEY_END, KEY_DELETE, KEY_KP_MULTIPLY, KEY_KP_ADD, KEY_KP_SUBTRACT, KEY_KP_DIVIDE]


## Écoute ce que le monde transmet à ses systèmes.
class Probe extends Node:
	var got := {}
	func apply_graphics(g: Dictionary) -> void:
		got = g.duplicate()


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.settings = Save.DEFAULTS.duplicate(true)
	Save.progress = {"derniere": a[0]}
	GameInput.install()
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	await wait(0.1)
	while not main.loaded():
		await get_tree().process_frame
	main.map.instant = true
	if a.size() > 1:
		await _captures(a[1], a.size() > 2)          # troisième mot : le vestiaire seulement
	else:
		_save_file()
		await _keys()
		await _souris()
		await _image()
		await _others()
		await _wardrobe()
		await _resume()
		await _death()
		print("INTERFACE V3 %s : %d échec(s)" % [a[0], bad])
	get_tree().quit(1 if bad else 0)


# ---------------------------------------------------------------- sauvegarde

func _save_file() -> void:
	print("Sauvegarde")
	var was := Save.path
	Save.path = "res://tests/v3_interface_save.json"
	var old := FileAccess.open(Save.path, FileAccess.WRITE)      # une sauvegarde de la V2, sans touches
	old.store_string(JSON.stringify({"settings": {"volume": 0.5, "quality": 1}, "progress": {}}))
	old.close()
	Save.persistent = true
	Save.load_file()
	GameInput.set_key("jump", _event(KEY_F1))
	Graphics.put("shadows", 3)
	Save.settings.show_fps = true
	Save.store()
	Save.settings = Save.DEFAULTS.duplicate(true)
	Save.load_file()
	check(is_equal_approx(Save.settings.volume, 0.5) and int(Save.settings.keys.jump) == KEY_F1 and Graphics.values().shadows == 3 and Save.settings.show_fps,
		"une sauvegarde de la V2 accepte touches et réglages, relus au lancement suivant")
	Save.persistent = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.path))
	Save.path = was
	Save.settings = Save.DEFAULTS.duplicate(true)
	GameInput.install()


# ---------------------------------------------------------------- touches

func _event(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


func _page(i: int) -> void:
	main.close_screen()
	main.open_settings()
	await wait(0.3)
	for c in main._stack[-1].find_children("*", "HBoxContainer", true, false):
		if c is Screens.Tabs:
			c.pick(i)
	await wait(0.1)


func _slot(action: String, pad_: bool) -> Button:
	for b in main._stack[-1].find_children("*", "Button", true, false):
		if b is SettingsScreen.KeySlot and b.action == action and b.pad == pad_:
			return b
	return null


func _button(text: String) -> Button:
	for b: Button in main._stack[-1].find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			return b
	return null


func _clic(bouton: MouseButton, ou: Vector2, bas: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = bouton
	e.pressed = bas
	e.position = ou
	e.global_position = ou
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


## Appuie sur le bouton ou l'axe désigné par son code.
func _pad_code(code: int, down: bool) -> void:
	var e := GameInput.pad_event(code)
	e.device = 0
	if e is InputEventJoypadButton:
		e.pressed = down
	elif not down:
		e.axis_value = 0.0
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


func _works(action: String, code: int, pad_: bool) -> bool:
	var before := Input.is_action_pressed(action)
	if pad_:
		await _pad_code(code, true)
	elif code < 0:
		await _clic(-code as MouseButton, Vector2.ZERO, true)
	else:
		press(code as Key, true)
		await get_tree().process_frame
	var on := Input.is_action_pressed(action)
	if pad_:
		await _pad_code(code, false)
	elif code < 0:
		await _clic(-code as MouseButton, Vector2.ZERO, false)
	else:
		press(code as Key, false)
		await get_tree().process_frame
	return on and not before and not Input.is_action_pressed(action)


func _usuelle(action: String) -> int:
	return GameInput.MOVES.get(action, GameInput.LETTERS.get(action, -int(GameInput.SOURIS.get(action, 0))))


## Boutons de souris, boutons de manette partagés et anciennes sauvegardes.
func _souris() -> void:
	print("Souris")
	await _page(2)
	var saut := _slot("jump", false)
	saut.grab_focus()
	await key(KEY_ENTER)
	await _clic(MOUSE_BUTTON_RIGHT, saut.get_global_rect().get_center(), true)
	await _clic(MOUSE_BUTTON_RIGHT, saut.get_global_rect().get_center(), false)
	check(_button("Échanger") != null, "clic droit déjà pris par un grab : échange proposé")
	if _button("Échanger"):
		_button("Échanger").pressed.emit()
	check(GameInput.name_of("jump", false) == "Clic droit" and GameInput.name_of("grab_b", false) == "Espace" and int(Save.settings.keys.jump) == -2, "le saut passe au clic droit, le grab à Espace")
	check(await _works("jump", -2, false) and await _works("grab_b", KEY_SPACE, false), "les deux marchent")
	GameInput.reset("jump")
	check(Save.settings.keys.is_empty(), "retour à l'origine")
	main._pad = true
	check(GameInput.user_of_pad(JOY_BUTTON_RIGHT_SHOULDER, "glider") == "", "manette : motoneige et parapente partagent RB")
	GameInput.swap("jump", "machine", true)
	check(GameInput.pad_code("jump") == JOY_BUTTON_RIGHT_SHOULDER and GameInput.pad_code("machine") == JOY_BUTTON_A and GameInput.pad_code("glider") == JOY_BUTTON_A and GameInput.pad_code("grab_b") == JOY_BUTTON_A, "un échange déplace tout le groupe")
	GameInput.reset_all()
	Save.settings.keys = {"jump": float(KEY_N)}      # sauvegarde 3.1, relue en JSON
	Save.settings.pad = {"jump": float(JOY_BUTTON_RIGHT_SHOULDER), "machine": float(JOY_BUTTON_A)}
	GameInput.install()
	check(GameInput.name_of("jump", false) == "N" and GameInput.name_of("glider", false) == "X", "ancienne sauvegarde : N reste au saut, le parapente prend X")
	check(GameInput.pad_code("glider") == JOY_BUTTON_A and GameInput.user_of_pad(JOY_BUTTON_RIGHT_SHOULDER, "jump") == "", "ancienne manette : aucun bouton en double")
	GameInput.reset_all()
	main._pad = false
	main.close_screen()


func _keys() -> void:
	print("Touches")
	main.start()
	await wait(0.5)
	await _page(2)
	main._pad = true               # manette simulée : aucune n'est branchée
	var good := 0
	var n := 0
	for action: String in GameInput.ACTIONS:
		if action == "pause":
			continue
		n += 1
		var s := _slot(action, false)
		s.grab_focus()
		await key(KEY_ENTER)
		await key(SPARE[n - 1])
		var held := await _works(action, SPARE[n - 1], false)
		var free := GameInput.MOVES.has(action) or not await _works(action, _usuelle(action), false)
		if held and free and GameInput.name_of(action, false) == OS.get_keycode_string(SPARE[n - 1]) or GameInput.KEY_NAMES.has(SPARE[n - 1]):
			good += 1
		else:
			print("    %s : prise %s, ancienne libérée %s, nom %s" % [action, held, free, GameInput.name_of(action, false)])
	check(good == n, "%d actions sur %d changées une par une au clavier" % [good, n])
	good = 0
	var i := 0
	for action: String in GameInput.ACTIONS:
		if action == "pause":
			continue
		var code := 100 + i          # boutons qui n'existent pas ailleurs
		i += 1
		_slot(action, true).grab_focus()
		await pad(JOY_BUTTON_A)
		await _pad_code(code, true)
		await _pad_code(code, false)
		if GameInput.pad_code(action) == code and await _works(action, code, true):
			good += 1
		else:
			print("    manette, %s : code %d" % [action, GameInput.pad_code(action)])
	check(good == n, "%d actions sur %d changées une par une à la manette" % [good, n])
	_button("Remettre toutes les touches d'origine").pressed.emit()
	good = 0
	for action: String in GameInput.ACTIONS:
		good += int(await _works(action, _usuelle(action), false) and await _works(action, GameInput.PAD[action], true))
	check(good == GameInput.ACTIONS.size() and Save.settings.keys.is_empty() and Save.settings.pad.is_empty(), "retour général : %d actions sur %d à l'origine" % [good, GameInput.ACTIONS.size()])

	# Conflit : la touche d'une autre action (l'essai d'Échap vient de fermer la page).
	await _page(2)
	main._pad = true
	_slot("jump", false).grab_focus()
	await key(KEY_ENTER)
	await key(KEY_E)
	check(_button("Échanger") != null and _focus() == _button("Échanger") and GameInput.name_of("jump", false) == "Espace", "touche déjà prise : rien ne change, l'échange est proposé")
	await _shown(_button("Échanger"))
	await key(KEY_ENTER)
	check(GameInput.name_of("jump", false) == "E" and GameInput.name_of("interact", false) == "Espace", "l'échange donne E au saut et Espace à la remontée")
	check(_focus() == _slot("jump", false), "le focus revient sur la ligne")
	main.hud.prompt("interact", "Essai")
	main.close_screen()
	await wait(0.2)
	main.start_photo()
	check(_texts(main._photo_hint).contains("Prendre la photo") and _caps(main._photo_hint).has("E"), "l'aide du mode photo cite la nouvelle touche")
	main._end_photo()
	await _page(2)
	for b: Button in main._stack[-1].find_children("*", "Button", true, false):
		if b.text == "D'origine" and not b.disabled:
			b.pressed.emit()
			break
	check(Save.settings.keys.is_empty(), "retour à l'origine d'une ligne, l'autre reprend la sienne")
	_slot("jump", false).grab_focus()
	await key(KEY_ENTER)
	await key(KEY_ESCAPE)
	check(main._stack.size() == 1 and Save.settings.keys.is_empty(), "Échap annule la capture sans fermer la page")
	print("  noms sur ce clavier : %s" % ", ".join(GameInput.ACTIONS.keys().map(func(x: String) -> String: return GameInput.name_of(x, false))))
	main._pad = false
	main.close_screen()


func _shown(c: Control) -> void:
	await wait(0.1)
	var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	check(view.encloses(c.get_global_rect()), "la question du conflit est visible à l'écran")


func _texts(c: Node) -> String:
	var t := ""
	for l: Label in c.find_children("*", "Label", true, false):
		t += l.text + "|"
	return t


func _caps(c: Node) -> Array:
	var list := []
	for k in c.find_children("*", "Control", true, false):
		if k is UiKit.KeyCap:
			list.append(k.label)
	return list


# ---------------------------------------------------------------- image

func _dials() -> Dictionary:
	var d := {}
	for c in main._stack[-1].find_children("*", "Control", true, false):
		if c is UiKit.Dial:
			d[c.label] = c
	return d


## Image de la montagne seule, en petit, pour comparer deux réglages.
## Le flou de vitesse se juge caméra en mouvement, les flocons une fois tombés.
func _shot(what := "") -> Image:
	main._ui.visible = false
	var cam := main.cam
	var home := cam.global_position
	if what == "particles":
		await wait(1.5)
	for i in 12:
		if what == "motion_blur":
			cam.global_position = home + cam.global_basis.x * (i - 11) * 0.4
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	main._ui.visible = true
	img.convert(Image.FORMAT_RGB8)
	return img


func _gap(a: Image, b: Image) -> float:
	var x := a.get_data()
	var y := b.get_data()
	var sum := 0
	var n := 0
	for i in range(0, mini(x.size(), y.size()), 7):
		sum += absi(x[i] - y[i])
		n += 1
	return float(sum) / maxf(n, 1.0)


func _image() -> void:
	print("Page Image")
	main.scripted = false          # la fenêtre suit aussi les réglages
	var probe := Probe.new()
	main.world.add_child(probe)
	main.world.sky.speed = 0.0
	await _page(0)
	var dials := _dials()
	var view := get_viewport()
	var seen := PackedStringArray()
	var mute := PackedStringArray()
	for group: Array in SettingsScreen.IMAGE:
		for row: Array in group[1]:
			var k: String = row[0]
			var d: UiKit.Dial = dials.get(row[1])
			if d == null:
				check(false, row[1] + " : ligne absente")
				continue
			var list: Array = row[3]
			var wrong := 0
			var steps: Array = range(d.names.size()) if not d.names.is_empty() else [d.lo, 1.0 if d.hi > 1.0 else 0.5, d.hi]
			var first: Image
			if k == "particles":
				main.change_sky(-1.0, SkyCycle.Weather.NEIGE, 0.0)
			for x: float in steps:
				d.put(x)
				await get_tree().process_frame
				if x == steps[0]:
					first = await _shot(k)
				var ok := true
				var want: Variant = list[int(x)] if not list.is_empty() else x
				match k:
					"fullscreen": ok = (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN) == (x > 0.5)
					"show_fps":
						await wait(0.7)
						ok = main._fps.visible == (x > 0.5)
					"depth_of_field": ok = Save.settings.depth_of_field == (x > 0.5)
					"fps_limit": ok = Engine.max_fps == want
					"vsync": ok = DisplayServer.window_get_vsync_mode() == (DisplayServer.VSYNC_ENABLED if x > 0.5 else DisplayServer.VSYNC_DISABLED)
					"render_scale": ok = is_equal_approx(view.scaling_3d_scale, x)
					"antialiasing": ok = [view.screen_space_aa, view.msaa_3d, view.use_taa] == [[0, 0, false], [Viewport.SCREEN_SPACE_AA_SMAA, 0, false], [0, Viewport.MSAA_4X, false], [0, Viewport.MSAA_4X, false], [0, 0, true]][int(want)]
					_: ok = is_equal_approx(float(probe.got.get(k, -1)), float(want))
				wrong += int(not ok)
			check(wrong == 0, "%s : %d valeurs essayées, toutes transmises" % [row[1], steps.size()])
			if not k in ["fullscreen", "show_fps", "fps_limit", "vsync"]:
				var last := await _shot(k)
				var diff := _gap(first, last)
				var views := OS.get_environment("OST_VUES")          # dossier où garder les paires d'images, sur demande
				if views:
					first.save_png("%s/%s_%s_min.png" % [views, main.world.station.id, k])
					last.save_png("%s/%s_%s_max.png" % [views, main.world.station.id, k])
				if k == "particles":
					main.change_sky(-1.0, SkyCycle.Weather.CLAIR, 0.0)
				(seen if diff > 0.15 else mute).append("%s (%.2f)" % [row[1], diff])
			d.put(float(list.find(Graphics.PRESETS[k][2])) if Graphics.PRESETS.has(k) and not list.is_empty() else (0.0 if Save.DEFAULTS.has(k) else ({"fps_limit": 5.0, "vsync": 1.0, "motion_blur": 0.25}.get(k, 1.0))))
			await get_tree().process_frame
	check(not Graphics.customized(), "les lignes remises à leur valeur suivent de nouveau la qualité générale")
	print("  image changée entre le minimum et le maximum : %s" % ", ".join(seen))
	print("  image identique (système pas encore branché, ou rien de concerné dans la vue) : %s" % ", ".join(mute))
	# Limite réellement tenue.
	Save.settings.graphics["vsync"] = 0
	for limit: int in [30, 60, 90]:
		main.set_graphic("fps_limit", limit)
		await wait(0.3)
		var t0 := Time.get_ticks_usec()
		for i in limit:
			await get_tree().process_frame
		var fps := limit * 1e6 / (Time.get_ticks_usec() - t0)
		check(fps < limit * 1.06, "limite à %d : %.0f images/s mesurées" % [limit, fps])
	main.set_graphic("fps_limit", 0)
	main.set_graphic("vsync", 1)
	main.set_quality(0)
	check(is_equal_approx(view.scaling_3d_scale, 0.8) and probe.got.shadows == 0, "qualité Légère : toutes les lignes suivent")
	main.set_quality(2)
	probe.queue_free()
	main.scripted = true
	main.close_screen()


# ---------------------------------------------------------------- son, commandes, confort

func _others() -> void:
	print("Son, commandes, confort")
	for page in [1, 2, 3]:
		await _page(page)
		var dials := _dials()
		for label: String in dials:
			var d: UiKit.Dial = dials[label]
			var was := JSON.stringify(Save.settings)
			var start := d.value
			d._nudge(1)
			if is_equal_approx(d.value, start):
				d._nudge(-1)
			check(JSON.stringify(Save.settings) != was and d.help != "", "%s : réglage pris, phrase présente" % label)
			d.put(start)
	Save.settings.ui_scale = 1.5
	main.apply_settings()
	check(get_window().content_scale_factor > 1.49, "la taille des textes agit tout de suite")
	Save.settings.ui_scale = 1.0
	Save.settings.day_speed = 0.0
	main.apply_settings()
	check(main.world.sky.speed == 0.0, "journée arrêtée : le ciel reçoit la vitesse")
	Save.settings.day_speed = 1.0
	Save.settings.volume = 0.0
	main.apply_settings()
	await wait(0.2)
	check(AudioServer.get_bus_volume_db(0) < -50.0 or AudioServer.is_bus_mute(0), "volume à zéro : bus principal à %.0f dB" % AudioServer.get_bus_volume_db(0))
	Save.settings.volume = 0.8
	main.apply_settings()
	main.close_screen()
	main.close_screen()
	for mode in 3:
		Save.settings.hud_mode = mode
		await wait(0.3)
		check(main.hud._map.visible == (mode < 2), "informations en skiant, choix %d : petite carte %s" % [mode, "montrée" if mode < 2 else "cachée"])
	Save.settings.hud_mode = 0
	await _effects()


## Ce que changent vraiment les réglages de son, de caméra et de confort.
func _effects() -> void:
	var s := Save.settings
	Save.settings.music = 0.0
	await wait(2.5)
	var silent := not Sfx._music.playing
	Save.settings.music = 0.5
	await wait(0.6)
	check(silent and Sfx._music.playing, "musique à zéro : coupée, puis elle revient")
	var cam := main.cam
	var turned := []
	for x: Array in [[1.0, false], [2.0, false], [1.0, true]]:
		s.sensitivity = x[0]
		s.invert_y = x[1]
		cam.orbit = Vector2.ZERO
		cam.look(Vector2(20, 20))
		turned.append(cam.orbit)
	s.sensitivity = 1.0
	s.invert_y = false
	check(is_equal_approx(turned[1].x, turned[0].x * 2.0), "vitesse de la caméra × 2 : elle tourne deux fois plus")
	check(turned[2].y == -turned[0].y and turned[2].x == turned[0].x, "haut et bas inversés, gauche et droite inchangées")
	get_tree().paused = true
	var moved := []
	for on: bool in [false, true]:
		s.camera_shake = on
		var seen := []
		for trauma: float in [0.0, 1.0]:
			cam.snap(main.skier.pos, main.skier.yaw)
			cam._trauma = trauma
			cam.follow(main.skier.pos, main.skier.yaw, 0.0, 1.0 / 60.0)
			seen.append(cam.global_transform)
		moved.append(seen[0].origin.distance_to(seen[1].origin) + seen[0].basis.z.distance_to(seen[1].basis.z) + seen[0].basis.x.distance_to(seen[1].basis.x))
	check(moved[0] < 1e-4 and moved[1] > 1e-3, "secousses coupées : %.4f ; permises : %.4f" % moved)
	get_tree().paused = false
	main.open_map()
	var plans: Array[Image] = []
	for on: bool in [false, true]:
		s.color_shapes = on
		main.map.queue_redraw()
		for c in main.map.find_children("*", "CanvasItem", true, false):
			(c as CanvasItem).queue_redraw()
		await wait(0.3)
		await RenderingServer.frame_post_draw
		plans.append(get_viewport().get_texture().get_image())
	s.color_shapes = false
	check(_gap(plans[0], plans[1]) > 0.02, "les symboles apparaissent sur le plan (écart %.2f)" % _gap(plans[0], plans[1]))
	main.close_screen()
	main.open_gear()
	await wait(1.5)
	var stage: Wardrobe.Stage = (main._stack[-1] as Wardrobe)._stage
	var left := []
	for calm: bool in [false, true]:
		s.reduce_motion = calm
		stage.turn(1.0)
		await get_tree().process_frame
		await get_tree().process_frame
		left.append(absf(stage._yaw_to - stage._yaw))
	s.reduce_motion = false
	check(left[0] > 0.1 and left[1] < 1e-3, "animations coupées : le mouvement est immédiat")
	main.close_screen()


# ---------------------------------------------------------------- vestiaire

func _wardrobe() -> void:
	print("Vestiaire")
	Save.settings.outfit = 3                  # tenue d'une sauvegarde de la V2, sans pièces
	Save.settings.wear = {"casque": "article_disparu"}
	main.set_gear("ski", 3)
	main.open_gear()
	await wait(0.3)
	var w := main._stack[-1] as Wardrobe
	check(w._worn_card().article.id == "3", "l'ancienne tenue enregistrée est retrouvée")
	var sets: Array = Wardrobe.stock().tenues
	if not sets.is_empty():
		check(Wardrobe.look().casque == sets[3].choix.casque, "une pièce qui n'existe plus rend celle de l'ensemble")
	for f: Dictionary in w._families:
		(w._rail[f.id] as Control).grab_focus()
		await wait(0.1)
		var good := 0
		var cards := w._grid.get_children()
		for c: Wardrobe.Card in cards:
			c.grab_focus()
			await key(KEY_ENTER, 1)
			var ok := c.on and w._name.text == str(c.article.modele)
			if f.id == "tenue":
				ok = ok and int(Save.settings.outfit) == int(c.article.id)
			else:
				ok = ok and str(Wardrobe.look()[f.id]).get_slice("/", 0) == c.article.id and (not f.id in ["ski", "snowboard"] or Save.settings.gear == f.id)
			if ok and w._tint:
				for i in w._tint.names.size():
					w._tint._nudge(1)
					ok = ok and Wardrobe.look()[f.id] == "%s/%s" % [c.article.id, Wardrobe.tints(c.article)[int(w._tint.value)].id]
			good += int(ok)
		check(good == cards.size(), "%s : %d articles sur %d essayés, portés et décrits" % [f.nom, good, cards.size()])
	var yaw := w._stage._yaw_to
	press(KEY_D, true)
	await wait(0.3)
	press(KEY_D, false)
	check(absf(w._stage._yaw_to - yaw) > 0.2, "le skieur tourne au clavier")
	main.close_screen()
	await wait(0.1)
	check(not get_viewport().disable_3d, "la montagne revient après le vestiaire")
	main.set_gear("ski", 0)


func _wardrobe_shots(dir: String, tag: String, all: bool) -> void:
	main.open_gear()
	await wait(1.5)
	var w := main._stack[-1] as Wardrobe
	_fits(tag + " vestiaire", w)
	for f: Dictionary in w._families if all else w._families.slice(0, 2):
		(w._rail[f.id] as Control).grab_focus()
		await wait(1.4)
		await _save(dir, "%s_vestiaire_%s" % [tag, f.id])
		if w._can_isolate():
			w._alone = true
			w._refresh_alone()
			await wait(0.9)
			await _save(dir, "%s_vestiaire_%s_seul" % [tag, f.id])
			w._alone = false
			w._refresh_alone()
	main.close_screen()


# ---------------------------------------------------------------- reprise et mort

func _resume() -> void:
	print("Continuer")
	var spot: Dictionary = main.world.activities.nearest_run_point(main.world.spawn() + Vector3(900, 0, 900))
	main.place(Vector3(spot.pos.x, 0, spot.pos.y), spot.heading)
	main.change_sky(15.5, 1, 0.0)
	await wait(0.3)
	main.open_pause()
	var p := main.skier.pos
	main.to_menu()
	await wait(0.3)
	check(main.menu._home.reprise.is_visible_in_tree() and _focus() == main.menu._home.reprise, "le menu propose « Continuer », déjà choisi (%s)" % main.menu._home.reprise_texte.text.strip_edges())
	var full := main.menu.size
	main.menu.size = Vector2.ZERO             # menu pas encore mis en page, comme au rechargement d'une station
	main.menu._frame_plan()
	var held := main.menu.pose()
	check(held.is_empty() or ((held.target as Vector3).is_finite() and is_finite(held.span)), "plan du menu : cadrage valide avant la mise en page")
	main.menu.size = full
	main.menu._frame_plan()
	await key(KEY_ENTER)
	await wait(1.5)
	var off := Vector2(main.skier.pos.x - p.x, main.skier.pos.z - p.z).length()
	check(main.state == Main.State.GLISSE and off < 40.0, "« Continuer » reprend à %.0f m de l'endroit quitté" % off)
	Save.settings.show_fps = true
	await wait(0.6)
	var shown := main._fps.visible
	main.start_photo()
	await get_tree().process_frame
	await get_tree().process_frame
	check(shown and not main._fps.visible, "images/s affichées en glisse, masquées en photo")
	main._end_photo()
	Save.settings.show_fps = false
	check(absf(main.world.sky.hour - 15.5) < 0.2 and int(main.world.sky.weather) == 1, "même heure et même météo")
	main.to_menu()
	await wait(0.2)
	main.menu.show_page("depart")
	await key(KEY_ESCAPE)
	check(main.menu._page == "jouer", "Échap revient au choix Libre ou Épreuves")
	await key(KEY_ESCAPE)
	check(main.menu._page == "accueil", "Échap revient à l'accueil du menu")
	main.start()
	await wait(0.5)


func _death() -> void:
	print("Mort")
	main.skier.death_time = 0.0
	main.skier.died.emit("Un arbre")
	await key(KEY_SPACE)
	check(main.dead() and main.hud._end.visible, "l'appui des premières images ne coupe pas l'écran de mort")
	await wait(0.7)
	await key(KEY_M)
	check(not main.map.visible, "le plan ne s'ouvre pas pendant l'écran de mort")
	await key(KEY_SPACE)
	check(not main.dead() and not main.hud._end.visible, "Espace fait repartir")


# ---------------------------------------------------------------- captures

func _save(dir: String, name_: String) -> void:
	await wait(0.35)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name_])


func _captures(dir: String, wardrobe_only: bool) -> void:
	Save.progress["reprise"] = {"station": main.world.station.id, "x": 0.0, "z": 0.0, "fx": 1.0, "fz": 0.0, "hour": 14.4, "weather": -1}
	for size_: Vector2i in SIZES:
		for scale_: float in [1.0, 1.5]:
			var tag := "%d_%s" % [size_.y, "x15" if scale_ > 1.0 else "x1"]
			get_window().size = size_
			Save.settings.ui_scale = scale_
			main.apply_settings()
			await wait(0.6)
			if wardrobe_only:
				await _wardrobe_shots(dir, tag, size_.y == 1080 and scale_ == 1.0)
				continue
			if main.state != Main.State.MENU:
				main.to_menu()
			for p: String in ["accueil", "jouer", "epreuves", "depart", "stations"]:
				main.menu.show_page(p)
				await wait(0.5)
				await _save(dir, "%s_menu_%s" % [tag, p])
				_fits("%s menu %s" % [tag, p], main.menu)
			main.start()
			await wait(0.8)
			main.world.sky.auto_weather = false
			main.open_pause()
			await _save(dir, tag + "_pause")
			for i in 4:
				await _page(i)
				await _scrolls_through(dir, "%s_reglages_%d" % [tag, i + 1])
			await _conflict_shot(dir, tag)
			main.close_screen()
			await _wardrobe_shots(dir, tag, size_.y == 1080 and scale_ == 1.0)
			main._on_died("Un arbre")
			Save.settings.show_fps = true
			await wait(0.6)
			await _save(dir, tag + "_mort")
			main._on_rescued()
			Save.settings.show_fps = false
			main.start_photo()
			await _save(dir, tag + "_photo")
			main._end_photo()
	main.close_screen()
	print("CAPTURES V3 : %d échec(s)" % bad)


func _conflict_shot(dir: String, tag: String) -> void:
	await _page(2)
	_slot("jump", false).grab_focus()
	await key(KEY_ENTER)
	await key(KEY_E)
	await _save(dir, tag + "_conflit")


## Une capture par hauteur de page ; vérifie au passage les débordements.
func _scrolls_through(dir: String, name_: String) -> void:
	await wait(0.2)
	_fits(name_, main._stack[-1])
	var s: ScrollContainer = main._stack[-1].find_children("*", "ScrollContainer", true, false)[0]
	var n := 0
	while n < 8:
		s.scroll_vertical = int(n * s.size.y * 0.92)
		await _save(dir, "%s_%d" % [name_, n])
		n += 1
		if n * s.size.y * 0.92 >= s.get_v_scroll_bar().max_value - s.size.y * 0.08:
			break
