extends "res://tests/shots.gd"
## Contrôle de l'interface avec de vraies entrées clavier et manette :
## godot --path game --resolution 1280x720 res://tests/ui_check.tscn -- <station> [taille du texte]
## Vérifie le focus, les retours, les débordements, le trajet et le coût d'ouverture du plan.

const DIRS := [KEY_DOWN, KEY_UP, KEY_RIGHT, KEY_LEFT]

var bad := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("  %s : %s" % ["ok" if ok else "ÉCHEC", what])


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.progress = {"derniere": a[0]}
	if a.size() > 1:
		Save.settings.ui_scale = float(a[1])
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	# La station se prépare encore : on demande déjà à partir.
	await wait(0.1)
	main.menu._want_play()
	while main.state == Main.State.MENU:
		await get_tree().process_frame
	check(true, "départ demandé pendant le chargement")
	await wait(3.0)
	main.state = Main.State.MENU
	main.hud.visible = false
	main.menu.visible = true
	await wait(0.6)
	for p: String in ["accueil", "jouer", "epreuves", "depart", "stations"]:
		main.menu.show_page(p)
		await wait(0.1)
		await _walk("menu, page " + p, main.menu)
	main.menu.select(a[0])      # le parcours du menu a changé de station
	await wait(0.5)
	while not main.loaded():
		await get_tree().process_frame
	check(main.world.station.id == a[0], "la station demandée est revenue")
	main.menu.show_page("accueil")
	for s: Array in [["réglages", main.open_settings], ["crédits", main.open_credits], ["vestiaire", main.open_gear], ["carnet", main.open_journal], ["mon skieur", main.open_identite]]:
		s[1].call()
		await wait(0.3)
		await _walk(s[0] + " depuis le menu", main._stack[-1])
		await pad(JOY_BUTTON_B)
		check(main._stack.is_empty() and _focus() != null, s[0] + " : B revient au menu avec un focus")
	main.start()
	await wait(3.0)
	check(not main.ui_open(), "la descente depuis le menu se termine")

	await key(KEY_ESCAPE)
	check(main._stack.size() == 1, "Échap ouvre la pause")
	await _walk("pause", main._stack[-1])
	main.open_settings()
	await wait(0.2)
	for t in 4:
		for c in main._stack[-1].find_children("*", "HBoxContainer", true, false):
			if c is Screens.Tabs:
				c.pick(t)
		await wait(0.1)
		await _walk("réglages, page %d" % (t + 1), main._stack[-1])
	await key(KEY_ESCAPE)
	check(main._stack.size() == 1 and _focus() != null, "Échap revient à la pause avec un focus")
	await key(KEY_ESCAPE)
	check(not main.ui_open(), "Échap referme la pause")
	main.open_gear()
	await wait(0.2)
	await _walk("vestiaire", main._stack[-1])
	await pad(JOY_BUTTON_B)
	check(not main.ui_open(), "B referme le vestiaire")

	await _map()
	print("INTERFACE %s : %d échec(s)" % [a[0], bad])
	get_tree().quit(1 if bad else 0)


func _map() -> void:
	main.map.instant = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await wait(1.0)            # ce changement coûte une longue image, étrangère au plan
	for pass_ in 2:
		var worst := 0.0
		var t0 := Time.get_ticks_usec()
		main.open_map()
		var call_ms := (Time.get_ticks_usec() - t0) / 1000.0
		var n := 0
		var start := Time.get_ticks_msec()
		while main.map._step != MapView.Step.OPEN:
			var t := Time.get_ticks_usec()
			await get_tree().process_frame
			worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
			n += 1
		print("  plan, ouverture %d : appel %.1f ms, pire image %.1f ms, %.0f images/s" % [pass_ + 1, call_ms, worst, n * 1000.0 / maxf(1.0, Time.get_ticks_msec() - start)])
		if pass_ == 0:
			await key(KEY_M)
			while main.map.visible:
				await get_tree().process_frame
			check(main.hud.visible and not get_viewport().disable_3d, "M referme le plan et rend la montagne")
	var frames_ := 0
	var from := Time.get_ticks_msec()
	press(KEY_D, true)
	while Time.get_ticks_msec() - from < 1500:
		await get_tree().process_frame
		frames_ += 1
	press(KEY_D, false)
	print("  plan, déplacement continu : %.0f images/s" % (frames_ / 1.5))
	await key(KEY_C)
	await wait(1.0)
	check(main.map._fly.is_empty(), "C ramène à la vue d'ensemble")
	var run: Dictionary = main.map.data.runs[0]
	for r in main.map.data.runs:
		if r.tracked:
			run = r
			break
	main.map.focus_run(run.name)
	await wait(1.2)
	_fits("fiche de piste", main.map)
	var goal: Vector3 = main.map._goal().pos
	await pad(JOY_BUTTON_A)
	await wait(3.0)
	var off := Vector2(main.skier.pos.x - goal.x, main.skier.pos.z - goal.z).length()
	check(not main.ui_open() and off < 60.0, "A part du haut de la piste (%.0f m d'écart)" % off)


## Parcourt un écran aux flèches : tout ce qui peut recevoir le focus doit être atteint et visible.
func _walk(name_: String, root: Control) -> void:
	_fits(name_, root)
	if root is Wardrobe:
		await _walk_wardrobe(name_, root)
		return
	var all := {}
	for c: Control in root.find_children("*", "Control", true, false):
		if c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is BaseButton and (c as BaseButton).disabled):
			all[c] = false
	if _focus() == null:
		check(false, name_ + " : aucun focus à l'ouverture")
		return
	var todo: Array[Control] = [_focus()]
	while not todo.is_empty():
		var c: Control = todo.pop_back()
		if all.get(c, true):
			continue
		all[c] = true
		for d: Key in DIRS:
			c.grab_focus()
			if c is UiKit.Dial and d in [KEY_LEFT, KEY_RIGHT] or c is Range and d in [KEY_LEFT, KEY_RIGHT]:
				continue
			await key(d, 1)
			var n := _focus()
			if n and n != c:
				todo.append(n)
	var lost := PackedStringArray()
	for c: Control in all:
		if not all[c]:
			lost.append("%s « %s »" % [c.get_class(), c.get("text") if c.get("text") else c.tooltip_text])
	check(lost.is_empty(), "%s : %d éléments atteints aux flèches%s" % [name_, all.size(), "" if lost.is_empty() else ", perdus : " + ", ".join(lost)])


## Vestiaire : les vignettes changent avec la catégorie, on les parcourt donc une catégorie à la fois.
func _walk_wardrobe(name_: String, w: Wardrobe) -> void:
	check(_focus() == w._rail.values()[0], name_ + " : focus sur la première catégorie")
	for i in w._rail.size():
		var rung: Control = w._rail.values()[i]
		check(_focus() == rung and w._family == w._rail.keys()[i], "%s : « %s » atteinte aux flèches" % [name_, rung.get("text")])
		await key(KEY_RIGHT, 1)
		var seen := {}
		var todo: Array[Control] = [_focus()]
		var home := true
		var tint := w._tint == null             # le coloris, s'il y en a, doit être atteint
		while not todo.is_empty():
			var c: Control = todo.pop_back()
			if seen.has(c) or c.get_parent() != w._grid:
				continue
			seen[c] = true
			for d: Key in DIRS:
				c.grab_focus()
				await key(d, 1)
				if d == KEY_LEFT and c.get_index() % w._grid.columns == 0:
					home = home and _focus() == rung
				if _focus() is UiKit.Dial:
					tint = true
				if _focus() and _focus().get_parent() == w._grid:
					todo.append(_focus())
				elif w._family != w._rail.keys()[i]:
					break                       # une flèche a changé de catégorie : les vignettes n'existent plus
			if w._family != w._rail.keys()[i]:
				break
		check(seen.size() == w._grid.get_child_count() and home and tint, "%s : %d vignettes sur %d atteintes, retour à la catégorie" % [rung.get("text"), seen.size(), w._grid.get_child_count()])
		rung.grab_focus()
		await key(KEY_DOWN, 1)
	check(_focus() is Button and (_focus() as Button).text == "Retour", name_ + " : Retour atteint sous la dernière catégorie")


## Rien ne sort de l'écran ni n'est coupé, hors zones qui défilent.
func _fits(name_: String, root: Control) -> void:
	var view := Rect2(Vector2.ZERO, root.get_viewport_rect().size).grow(1.0)
	var out := PackedStringArray()
	for c: Control in root.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or not (c is Label or c is BaseButton or c is UiKit.Dial) or _scrolls(c):
			continue
		if not view.encloses(c.get_global_rect()):
			out.append("%s « %s » %s" % [c.get_class(), c.get("text"), c.get_global_rect()])
	check(out.is_empty(), "%s : tout tient dans l'écran%s" % [name_, "" if out.is_empty() else ", sauf " + ", ".join(out)])


func _scrolls(c: Control) -> bool:
	var p := c.get_parent()
	while p:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func press(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func key(k: Key, n := 3) -> void:
	press(k, true)
	await get_tree().process_frame
	press(k, false)
	for i in n:
		await get_tree().process_frame


func pad(b: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame


## Une épreuve de chaque genre, prise sur plusieurs jours de programme, pour tout essayer d'un coup.
func toutes_les_epreuves() -> void:
	var co := main.courses
	var une := {}
	for j in 6:
		co.composer(j)
		for e in co.liste():
			if not une.has(e.genre):
				une[e.genre] = e
	co.composer(co.jour())
	co._liste.assign(une.values())
