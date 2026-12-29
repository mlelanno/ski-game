class_name Screens
extends RefCounted
## Écrans simples : pause, réglages, journal, crédits. Chaque fonction renvoie un Control prêt.

const DISCLAIMER := "Jeu de balade. Le relief est exagéré et les tracés sont simplifiés : ce n'est ni un plan officiel, ni un guide de hors-piste."
const CREDITS := """Pistes, remontées, bâtiments et lieux : © les contributeurs d'OpenStreetMap, licence ODbL, en partie via OpenSkiMap.
openstreetmap.org/copyright, openskimap.org

Relief de Tignes – Val d'Isère et du Markstein : RGE ALTI, IGN, Licence Ouverte Etalab 2.0.
Relief de Zermatt : swissALTI3D, © swisstopo.
Relief de Jackson Hole : 3DEP, U.S. Geological Survey, domaine public.
Relief de Poiana Brașov, de Niseko, du versant italien de Zermatt et des horizons : produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018, provided under COPERNICUS by the European Union and ESA; all rights reserved.
Forêts, lacs et glaciers : © ESA WorldCover project 2021, contains modified Copernicus Sentinel data (2021), CC BY 4.0.

Police Nunito, SIL Open Font License 1.1. Moteur Godot, licence MIT. Sons et musique synthétisés pour ce jeu.

Projet personnel non commercial, sans lien avec les stations représentées. Les noms de stations appartiennent à leurs exploitants."""


static func modal(title: String, width := 720.0) -> Array:
	var root := ColorRect.new()
	root.color = Color(UiKit.INK, 0.38)
	root.theme = UiKit.theme()
	UiKit.full(root)
	var center := CenterContainer.new()
	root.add_child(UiKit.full(center))
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	center.add_child(panel)
	var v := UiKit.vbox(16)
	panel.add_child(v)
	v.add_child(UiKit.text(title, 40, 900))
	return [root, v]


static func pause(main: Node) -> Control:
	var m := modal("Pause", 620)
	var v: VBoxContainer = m[1]
	v.add_child(UiKit.button("Reprendre", main.close_screen, true))
	v.add_child(UiKit.button("Carte", main.open_map))
	v.add_child(UiKit.button("Journal", main.open_journal))
	v.add_child(UiKit.text("Moment de la journée", 21, 800, UiKit.INK_SOFT))
	var h := UiKit.hbox(10)
	v.add_child(h)
	for t: Array in [["Matin", 8.6], ["Midi", 12.4], ["Couchant", 16.9], ["Nuit", 21.0]]:
		var b := UiKit.button(t[0], func() -> void: main.world.sky.hour = t[1]; main.world.sky.apply())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
	v.add_child(UiKit.text("Météo", 21, 800, UiKit.INK_SOFT))
	var w := UiKit.hbox(10)
	v.add_child(w)
	for i in 3:
		var b := UiKit.button(SkyCycle.WEATHER_NAMES[i], func() -> void:
			main.world.sky.auto_weather = false
			main.world.sky.set_weather(i, true))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		w.add_child(b)
	v.add_child(UiKit.button("Matériel et tenue", main.open_gear))
	v.add_child(UiKit.button("Réglages", main.open_settings))
	v.add_child(UiKit.button("Changer de station", main.to_menu))
	return m[0]


static func gear(main: Node) -> Control:
	var m := modal("Matériel et tenue", 760)
	var v: VBoxContainer = m[1]
	v.add_child(UiKit.text("Matériel", 21, 800, UiKit.INK_SOFT))
	var h := UiKit.hbox(12)
	v.add_child(h)
	var gears := ButtonGroup.new()
	for g: Array in [["ski", "Skis"], ["snowboard", "Snowboard"]]:
		var b := UiKit.button(g[1], func() -> void: main.set_gear(g[0], Save.settings.outfit))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_group = gears
		b.set_pressed_no_signal(Save.settings.gear == g[0])
		h.add_child(b)
	v.add_child(UiKit.text("Tenue", 21, 800, UiKit.INK_SOFT))
	var o := UiKit.hbox(12)
	v.add_child(o)
	var outfits := ButtonGroup.new()
	for i in SkierModel.OUTFITS.size():
		var fit: Dictionary = SkierModel.OUTFITS[i]
		var box := UiKit.vbox(6)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		o.add_child(box)
		var sw := UiKit.hbox(0)
		sw.custom_minimum_size.y = 30
		box.add_child(sw)
		for key: String in ["coat", "pants", "hat"]:
			var c := ColorRect.new()
			c.color = fit[key]
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sw.add_child(c)
		var b := UiKit.button(fit.name, func() -> void: main.set_gear(Save.settings.gear, i))
		b.add_theme_font_size_override("font_size", 20)
		b.toggle_mode = true
		b.button_group = outfits
		b.set_pressed_no_signal(int(Save.settings.outfit) == i)
		box.add_child(b)
	v.add_child(UiKit.button("Retour", main.back, true))
	return m[0]


static func settings(main: Node) -> Control:
	var m := modal("Réglages", 860)
	var v: VBoxContainer = m[1]
	_slider(v, "Volume général", "volume", 0.0, 1.0, main)
	_slider(v, "Musique", "music", 0.0, 1.0, main)
	_slider(v, "Sensibilité de la caméra", "sensitivity", 0.3, 2.5, main)
	_slider(v, "Vitesse du temps qui passe", "day_speed", 0.0, 4.0, main)
	var row := UiKit.hbox(10)
	v.add_child(UiKit.text("Qualité graphique", 22, 800))
	v.add_child(row)
	var group := ButtonGroup.new()
	for i in 4:
		var b := UiKit.button(["Légère", "Moyenne", "Belle", "Ultra"][i], func() -> void: main.set_quality(i))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = int(Save.settings.quality) == i
		b.add_theme_stylebox_override("pressed", UiKit.flat(Color("ffd3b8"), 16, Vector2(24, 13)))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	_toggle(v, "Plein écran", "fullscreen", main)
	_toggle(v, "Inverser l'axe vertical", "invert_y", main)
	_toggle(v, "Secousses de caméra", "camera_shake", main)
	v.add_child(UiKit.button("Retour", main.back, true))
	return m[0]


static func _slider(v: VBoxContainer, title: String, key: String, lo: float, hi: float, main: Node) -> void:
	var h := UiKit.hbox(18)
	var l := UiKit.text(title, 22, 800)
	l.custom_minimum_size.x = 350
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 20.0
	s.value = Save.settings[key]
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size.y = 34
	h.add_child(s)
	var n := UiKit.text("", 22, 700, UiKit.INK_SOFT)
	n.custom_minimum_size.x = 80
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(n)
	var write := func(x: float) -> void: n.text = "%d %%" % roundi(x * 100.0) if hi <= 1.0 else ("x %.1f" % x).replace(".", ",")
	write.call(s.value)
	s.value_changed.connect(func(x: float) -> void:
		Save.settings[key] = x
		write.call(x)
		main.apply_settings())
	v.add_child(h)


static func _toggle(v: VBoxContainer, title: String, key: String, main: Node) -> void:
	var b := UiKit.button("", func() -> void: pass)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var write := func() -> void: b.text = "%s : %s" % [title, "oui" if Save.settings[key] else "non"]
	write.call()
	b.pressed.connect(func() -> void:
		Save.settings[key] = not Save.settings[key]
		write.call()
		main.apply_settings())
	v.add_child(b)


static func journal(main: Node, act: Activities) -> Control:
	var m := modal("Journal, %s" % act.station.doc.short_name, 1240)
	var v: VBoxContainer = m[1]
	v.add_child(UiKit.text("Exploré à %d %%" % roundi(act.percent()), 24, 700, UiKit.INK_SOFT))
	var cols := UiKit.hbox(40)
	v.add_child(cols)
	var left := UiKit.vbox(16)
	left.custom_minimum_size.x = 430
	cols.add_child(left)
	for c: String in Activities.CATEGORIES:
		if act.total(c) == 0:
			continue
		var h := UiKit.hbox(8)
		h.add_child(UiKit.text(Activities.CATEGORIES[c], 21, 800))
		h.add_child(UiKit.spacer())
		h.add_child(UiKit.text("%d / %d" % [act.count(c), act.total(c)], 21, 700, UiKit.INK_SOFT))
		left.add_child(h)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 14
		bar.max_value = act.total(c)
		bar.value = act.count(c)
		left.add_child(bar)
	var jump := float(Save.items(act.station.id, "records").get("saut", 0.0))
	left.add_child(UiKit.text("Plus long saut : %s s" % ("%.1f" % jump).replace(".", ","), 21, 700, UiKit.INK_SOFT))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(680, 560)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(scroll)
	var list := UiKit.vbox(6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for r in act.runs:
		var done := Save.done(act.station.id, "pistes", r.key)
		var h := UiKit.hbox(14)
		h.add_child(UiKit.DiffIcon.new(r.difficulty, 24))
		var n := UiKit.text(r.name, 22, 800, UiKit.INK if done else UiKit.INK_SOFT)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.add_child(n)
		h.add_child(UiKit.text("%s, %d m de dénivelé" % [Hud.length_text(r.info.length_m), int(r.info.vertical_m)], 19, 600, UiKit.INK_SOFT))
		var state := UiKit.text("Descendue" if done else "%d %%" % mini(99, roundi(100.0 * r.seen.size() / maxf(1.0, r.points.size() * Activities.NEEDED))), 19, 800, UiKit.TEAL if done else UiKit.INK_SOFT)
		state.custom_minimum_size.x = 112
		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(state)
		list.add_child(h)
	v.add_child(UiKit.button("Fermer", main.close_screen, true))
	return m[0]


static func credits(main: Node) -> Control:
	var m := modal("Données et crédits", 1080)
	var v: VBoxContainer = m[1]
	v.add_child(UiKit.wrapped(DISCLAIMER, 21, UiKit.INK))
	v.add_child(UiKit.wrapped(CREDITS, 19))
	v.add_child(UiKit.button("Retour", main.back, true))
	return m[0]


## Donne le focus au premier bouton (indispensable à la manette).
static func focus_first(c: Control) -> void:
	for b in c.find_children("*", "Button", true, false):
		if b.theme_type_variation == "Primary":
			b.grab_focus()
			return
