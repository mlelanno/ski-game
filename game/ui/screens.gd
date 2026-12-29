class_name Screens
extends RefCounted
## Pause, matériel, carnet, crédits (les réglages sont dans settings.gd). Un volet d'encre à gauche, la montagne reste visible.
## Chaque fonction renvoie un Control prêt.

const DISCLAIMER := "Relief, pistes et remontées viennent de données réelles, à l'échelle 1. Ce jeu n'est ni un plan officiel, ni un guide de montagne ou de hors-piste."

const DATA_CREDITS := [
	["Pistes, remontées, bâtiments, lieux et eaux", "© les contributeurs d'OpenStreetMap, ODbL 1.0. openstreetmap.org/copyright"],
	["Forêts, lacs et glaciers vus du ciel", "© ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium, CC BY 4.0. esa-worldcover.org"],
]
const COPERNICUS := "Produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018, provided under COPERNICUS by the European Union and ESA; all rights reserved."
const RELIEF := {
	"lidar_hd": "IGN, MNT LiDAR HD, Licence Ouverte 2.0",
	"swissalti3d": "© swisstopo, swissALTI3D",
	"mapterhorn": "Regione Autonoma Valle d'Aosta, via Mapterhorn, CC BY 4.0",
	"usgs_3dep": "U.S. Geological Survey, 3DEP, domaine public",
	"gsi": "地理院タイル（標高タイル）を加工して作成 / Created by editing GSI Tiles (elevation tiles), PDL 1.0. maps.gsi.go.jp",
	"fabdem": "Neal et Hawker (2023), FABDEM V1-2, CC BY-NC-SA 4.0, usage non commercial. doi.org/10.5523/bris.s5hqmjcdj8yo2ibzi9b4ew3sn",
}
const GAME_CREDITS := [
	["Moteur", "Godot Engine, licence MIT. godotengine.org"],
	["Polices", "Sofia Sans, © The Sofia Sans Project Authors, SIL Open Font License 1.1"],
	["Dessins, icônes, sons et musique", "Créés pour ce jeu"],
	["Projet", "Personnel et non commercial, sans lien avec les stations représentées. Leurs noms appartiennent à leurs exploitants."],
]


# ---------------------------------------------------------------- charpente

## Volet : [racine, colonne principale, pied]. Le contenu défile si l'écran est petit.
static func sheet(title: String, width: float, scroll := true) -> Array:
	var root := Control.new()
	root.theme = UiKit.theme()
	UiKit.full(root)
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK_DEEP, 0, Vector2(UiKit.S6, UiKit.S5)))
	side.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	side.custom_minimum_size.x = width
	root.add_child(side)
	var all := UiKit.vbox(UiKit.S4)
	side.add_child(all)
	all.add_child(UiKit.title(title, UiKit.T_SCREEN))
	var body := UiKit.vbox(UiKit.S2)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if scroll:
		all.add_child(_scroller(body))
	else:
		all.add_child(body)
	var foot := UiKit.hbox(UiKit.S4)
	all.add_child(foot)
	if not UiKit.calm():
		side.position.x = -40.0
		side.modulate.a = 0.0
		side.ready.connect(func() -> void:
			var tw := side.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(side, "position:x", 0.0, UiKit.D_SHORT)
			tw.tween_property(side, "modulate:a", 1.0, UiKit.D_SHORT), CONNECT_ONE_SHOT)
	return [root, body, foot]


static func _scroller(body: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.follow_focus = true
	var m := UiKit.margins(0, 0, UiKit.S3, 0)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_child(body)
	s.add_child(m)
	return s


static func _group(v: VBoxContainer, name_: String) -> void:
	var m := UiKit.margins(0, UiKit.S3, 0, 0)
	m.add_child(UiKit.text(name_, UiKit.T_STRONG, 700))
	v.add_child(m)


## Donne le focus à la commande principale (indispensable au clavier et à la manette).
static func focus_first(c: Control) -> void:
	for b in c.find_children("*", "Button", true, false):
		if b.theme_type_variation == "Primary" and b.is_visible_in_tree():
			b.grab_focus.call_deferred()
			return


# ---------------------------------------------------------------- pause

static func pause(main: Node) -> Control:
	var m := sheet("Pause", 560)
	var v: VBoxContainer = m[1]
	v.add_child(UiKit.button("Reprendre", main.close_screen, true))
	v.add_child(UiKit.button("Plan des pistes", main.open_map, false, "plan"))
	v.add_child(UiKit.button("Carnet", main.open_journal, false, "carnet"))
	v.add_child(UiKit.button("Matériel et tenue", main.open_gear, false, "materiel"))
	v.add_child(UiKit.button("Réglages", main.open_settings, false, "reglages"))
	v.add_child(UiKit.button("Menu principal", main.to_menu, false, "stations"))
	v.add_child(UiKit.rule())
	var sky: SkyCycle = main.world.sky
	var now: float = sky.call("target_hour") if sky.has_method("target_hour") else sky.hour
	var near := 0
	for i in Menu.HOURS.size():
		if absf(now - Menu.HOURS[i][1]) < absf(now - Menu.HOURS[near][1]):
			near = i
	var hours := UiKit.Dial.new("Heure", near, Menu.HOURS.map(func(h: Array) -> String: return h[0]))
	hours.changed.connect(func(x: float) -> void:
		main.change_sky(Menu.HOURS[int(x)][1], -1 if sky.auto_weather else int(sky.weather)))
	v.add_child(hours)
	var w := UiKit.Dial.new("Météo", 0 if sky.auto_weather else int(sky.weather) + 1, ["Changeante"] + SkyCycle.WEATHER_NAMES)
	w.changed.connect(func(x: float) -> void:
		main.change_sky(-1.0, int(x) - 1))
	v.add_child(w)
	return m[0]


# ---------------------------------------------------------------- matériel

static func gear(main: Node) -> Control:
	var stock := _stock()
	var families: Array = stock.get("familles", [])
	var pieces: Array[PieceDial] = []
	var m := sheet("Matériel et tenue", 560 if families.is_empty() else 860)
	var v: VBoxContainer = m[1]
	var kit := UiKit.Dial.new("Matériel", 1 if Save.settings.gear == "snowboard" else 0, ["Skis", "Snowboard"])
	kit.changed.connect(func(x: float) -> void: main.set_gear(["ski", "snowboard"][int(x)], Save.settings.outfit))
	v.add_child(kit)
	_group(v, "Tenue")
	var signs: Array[OutfitSign] = []
	for i in SkierModel.OUTFITS.size():
		var o := OutfitSign.new(SkierModel.OUTFITS[i], int(Save.settings.outfit) == i)
		signs.append(o)
		o.pressed.connect(func() -> void:
			for s in signs:
				s.choose(s == o)
			main.set_gear(Save.settings.gear, i)
			for p in pieces:
				p.reread())
		v.add_child(o)
	if not families.is_empty():
		_group(v, "Pièce par pièce")
	for f: Dictionary in families:
		var p := PieceDial.new(f, stock.get("tenues", []), main)
		pieces.append(p)
		v.add_child(p)
	var out := UiKit.button("Retour", main.back, true)
	(m[2] as Container).add_child(out)
	# Page de lecture : les flèches et la croix font défiler le texte, le focus reste sur Retour.
	out.gui_input.connect(func(e: InputEvent) -> void:
		var way := int(e.is_action_pressed("ui_down", true)) - int(e.is_action_pressed("ui_up", true))
		if way != 0:
			var p := v.get_parent()
			while not p is ScrollContainer:
				p = p.get_parent()
			(p as ScrollContainer).scroll_vertical += way * 90
			out.accept_event())
	return m[0]


## Vrai matériel, lu dans data/materiel.json : ses familles qui se portent et ses ensembles.
static func _stock() -> Dictionary:
	const FILE := "res://data/materiel.json"
	if not FileAccess.file_exists(FILE):
		return {}
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	d.familles = (d.familles as Array).filter(func(f: Dictionary) -> bool: return bool(f.get("portable", false)))
	return d


## Une pièce : marque et modèle réels. Au départ celle de la tenue, dont on peut s'écarter.
class PieceDial extends UiKit.Dial:
	var _family: Dictionary
	var _sets: Array

	func _init(family: Dictionary, sets: Array, main: Main) -> void:
		_family = family
		_sets = sets
		super(family.nom, 0, (family.articles as Array).map(func(a: Dictionary) -> String: return ("%s %s" % [a.marque, a.modele]).strip_edges()))
		widest = 560.0
		reread()
		changed.connect(func(_x: float) -> void:
			var a: String = _article().id
			main.wear(family.id, "" if a == _usual() else a)
			explain(_article().get("detail", "")))

	func _article() -> Dictionary:
		return _family.articles[int(value)]

	## Article prévu par la tenue choisie.
	func _usual() -> String:
		var i := int(Save.settings.outfit)
		return str((_sets[i].choix as Dictionary).get(_family.id, "")) if i < _sets.size() else ""

	func reread() -> void:
		var worn: String = Save.settings.wear.get(_family.id, _usual())
		value = 0.0
		for i in (_family.articles as Array).size():
			if _family.articles[i].id == worn:
				value = float(i)
		explain(_article().get("detail", ""))

	func _draw() -> void:
		super()
		var x := 18.0 + UiKit.font(600).get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_BODY).x + 16.0
		for c: String in _article().get("couleurs", []):
			if x + 20.0 > _zone().position.x:
				break
			draw_rect(Rect2(x, 16, 18, 18), Color(c))
			draw_rect(Rect2(x, 16, 18, 18), UiKit.INK if has_focus() else UiKit.SNOW, false, 1.5)
			x += 22.0


## Une tenue : ses trois tissus et son nom, le choix marqué par une coche.
class OutfitSign extends Button:
	var fit: Dictionary
	var on := false

	func _init(f: Dictionary, chosen: bool) -> void:
		fit = f
		on = chosen
		custom_minimum_size.y = 58
		mouse_entered.connect(grab_focus)
		focus_entered.connect(func() -> void: Sfx.play("hover"))
		pressed.connect(func() -> void: Sfx.play("click"))
		for s: String in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())

	func choose(yes: bool) -> void:
		on = yes
		queue_redraw()

	func _draw() -> void:
		var ink := UiKit.INK if has_focus() else UiKit.SNOW
		if has_focus():
			draw_style_box(UiKit.Sign.new(UiKit.HERE), Rect2(Vector2.ZERO, size))
		var y := size.y * 0.5
		var x := 18.0
		for k: String in ["hat", "coat", "pants"]:
			var w: float = {"hat": 26.0, "coat": 54.0, "pants": 40.0}[k]
			draw_rect(Rect2(x, y - 15, w, 30), fit[k])
			x += w
		draw_rect(Rect2(18, y - 15, x - 18, 30), ink, false, 2.0)
		draw_string(UiKit.font(700 if on else 600), Vector2(x + 20, y + 8), fit.name, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_BODY, ink)
		if on:
			UiKit.draw_icon(self, "fait", Vector2(size.x - 62, y - 13), 26, ink)


# ---------------------------------------------------------------- onglets

## Onglets : clic, gauche et droite quand ils ont le focus, LB et RB partout.
class Tabs extends HBoxContainer:
	signal picked(index: int)
	var index := 0
	var _buttons: Array[Button] = []

	func _init(names: Array) -> void:
		add_theme_constant_override("separation", UiKit.S1)
		for i in names.size():
			var b := UiKit.button(names[i], pick.bind(i))
			b.toggle_mode = true
			b.draw.connect(func() -> void:
				if i == index:
					b.draw_rect(Rect2(18, b.size.y - 5, b.size.x - 52, 4), UiKit.INK if b.has_focus() else UiKit.SNOW))
			_buttons.append(b)
			add_child(b)
		_mark()

	func pick(i: int) -> void:
		var fresh := i != index
		index = i
		_mark()
		if fresh:
			picked.emit(i)
			if is_inside_tree() and get_viewport().gui_get_focus_owner() == null:   # il était dans l'ancienne page
				_buttons[i].grab_focus()

	func _mark() -> void:
		for i in _buttons.size():
			_buttons[i].set_pressed_no_signal(i == index)
			_buttons[i].queue_redraw()

	func _input(e: InputEvent) -> void:
		if not is_visible_in_tree() or not e is InputEventJoypadButton or not e.is_pressed():
			return
		var way: int = {JOY_BUTTON_LEFT_SHOULDER: -1, JOY_BUTTON_RIGHT_SHOULDER: 1}.get((e as InputEventJoypadButton).button_index, 0)
		if way != 0:
			pick(posmod(index + way, _buttons.size()))
			_buttons[index].grab_focus()
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- carnet

static func journal(main: Node, act: Activities) -> Control:
	var m := sheet("Carnet, %s" % act.station.doc.short_name, 1080, false)
	var body: VBoxContainer = m[1]
	var cols := UiKit.hbox(UiKit.S6)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(cols)
	var left := UiKit.vbox(UiKit.S2)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	var done := 0
	for r in act.runs:
		done += int(Save.done(act.station.id, "pistes", r.key))
	var tabs := Tabs.new(["Toutes", "À descendre", "Descendues"])
	left.add_child(tabs)
	var list := UiKit.vbox(0)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_scroller(list))
	var right := UiKit.vbox(UiKit.S3)
	right.custom_minimum_size.x = 390
	cols.add_child(right)
	var fill := func(which: int) -> void:
		for c in list.get_children():
			list.remove_child(c)
			c.queue_free()
		for r in act.runs:
			var ok := Save.done(act.station.id, "pistes", r.key)
			if (which == 1 and ok) or (which == 2 and not ok):
				continue
			var row := RunRow.new(r, ok)
			row.focus_entered.connect(_run_detail.bind(right, r, ok, main, act))
			row.pressed.connect(func() -> void:
				main.open_map()
				main.map.focus_run(r.name))
			list.add_child(row)
		if list.get_child_count() == 0:
			list.add_child(UiKit.wrapped("Aucune piste descendue pour l'instant. Une piste compte quand tu en as suivi l'essentiel." if which == 2 else "Tout est descendu dans cette station.", UiKit.T_BODY))
	tabs.picked.connect(fill)
	fill.call(0)
	_day_summary(right, act, done)
	var foot: HBoxContainer = m[2]
	foot.add_child(UiKit.button("Fermer", main.back, true))
	return m[0]


static func _day_summary(v: VBoxContainer, act: Activities, done: int) -> void:
	v.add_child(UiKit.figure("%d sur %d" % [done, act.runs.size()], "pistes descendues", UiKit.T_SCREEN))
	v.add_child(UiKit.rule())
	for c: String in Activities.CATEGORIES:
		if c == "pistes" or act.total(c) == 0:
			continue
		var h := UiKit.hbox(UiKit.S2)
		h.add_child(UiKit.soft(Activities.CATEGORIES[c]))
		h.add_child(UiKit.spacer())
		h.add_child(UiKit.text("%d sur %d" % [act.count(c), act.total(c)], UiKit.T_SMALL, 700))
		v.add_child(h)
	var jump := float(Save.items(act.station.id, "records").get("saut", 0.0))
	if jump > 0.0:
		var h := UiKit.hbox(UiKit.S2)
		h.add_child(UiKit.soft("Plus long saut"))
		h.add_child(UiKit.spacer())
		h.add_child(UiKit.text(("%.1f\u00a0s" % jump).replace(".", ","), UiKit.T_SMALL, 700))
		v.add_child(h)


static func _run_detail(v: VBoxContainer, r: Dictionary, ok: bool, main: Node, act: Activities) -> void:
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	var h := UiKit.hbox(UiKit.S3)
	v.add_child(h)
	h.add_child(UiKit.DiffIcon.new(r.difficulty, 40))
	var t := UiKit.title(r.name, 42)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var part := mini(99, roundi(100.0 * r.seen.size() / maxf(1.0, r.points.size() * Activities.NEEDED)))
	v.add_child(UiKit.soft("%s, %s" % [UiKit.run_label(r.difficulty), "descendue" if ok else ("à descendre" if part == 0 else "parcourue à %d\u00a0%%" % part)]))
	var f := UiKit.hbox(UiKit.S5)
	v.add_child(f)
	f.add_child(UiKit.figure(UiKit.length_text(r.info.length_m), "longueur", 38))
	f.add_child(UiKit.figure(UiKit.metres(r.info.vertical_m), "dénivelé", 38))
	f.add_child(UiKit.figure("%d\u00a0%%" % roundi(r.info.max_slope_pct), "pente max.", 38))
	var data := PlanData.cached(act.station.id)
	if data:
		for x in data.runs:
			if x.info == r.info:
				var p := RunProfile.new(150)
				p.put(data, x.lines[0], r.difficulty)
				v.add_child(p)
				break
	var pad: bool = main._pad
	v.add_child(UiKit.key_row([["A" if pad else "Entrée", "Voir sur le plan"]], pad))


## Une piste du carnet : forme et couleur, nom, longueur, coche si elle est descendue.
class RunRow extends Button:
	var run: Dictionary
	var ok := false

	func _init(r: Dictionary, done: bool) -> void:
		run = r
		ok = done
		custom_minimum_size.y = 46
		mouse_entered.connect(grab_focus)
		focus_entered.connect(func() -> void: Sfx.play("hover"))
		pressed.connect(func() -> void: Sfx.play("click"))
		for s: String in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())

	func _draw() -> void:
		var ink := UiKit.INK if has_focus() else UiKit.SNOW
		if has_focus():
			draw_style_box(UiKit.Sign.new(UiKit.HERE), Rect2(Vector2.ZERO, size))
		var base := size.y * 0.5 + 8.0
		UiKit.draw_difficulty(self, run.difficulty, Vector2(26, size.y * 0.5), 12.0)
		var f := UiKit.font(600)
		var end := UiKit.length_text(run.info.length_m)
		var w := f.get_string_size(end, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL).x
		draw_string(f, Vector2(size.x - 70 - w, base), end, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL, Color(ink, 0.85))
		if ok:
			UiKit.draw_icon(self, "fait", Vector2(size.x - 56, size.y * 0.5 - 11), 22, ink)
		var line := TextLine.new()
		line.add_string(run.name, f, UiKit.T_BODY)
		line.width = size.x - 146 - w
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.draw(get_canvas_item(), Vector2(50, base - line.get_line_ascent()), ink)


# ---------------------------------------------------------------- crédits

## Sources lues dans les fiches des stations : une nouvelle source apparaît ici sans toucher au code.
static func credits(main: Node) -> Control:
	var m := sheet("Données et crédits", 900)
	var v: VBoxContainer = m[1]
	v.add_theme_constant_override("separation", UiKit.S3)
	v.add_child(UiKit.wrapped(DISCLAIMER, UiKit.T_BODY, UiKit.SNOW))
	_group(v, "Relief")
	var extra := {}
	for id in PlanData.ids():
		var d := PlanData.header(id)
		var sources := PackedStringArray()
		for source: String in d.get("relief_sources", {d.get("relief_source", ""): 1.0}):
			var key := "gsi" if source.begins_with("gsi_") else source
			var text: String = RELIEF.get(key, key)
			if not text in sources:
				sources.append(text)
		_credit(v, d.name, "\n".join(sources))
		for c: Variant in d.get("credits", []):
			extra[str(c.get("text", c.get("name", ""))) if c is Dictionary else str(c)] = true
	_credit(v, "Horizons et versants voisins", COPERNICUS)
	v.add_child(UiKit.soft("Données transformées pour le jeu : grille, découpage, damage léger."))
	_group(v, "Terrain")
	for c: Array in DATA_CREDITS:
		_credit(v, c[0], c[1])
	for t: String in extra:
		if t != "":
			_credit(v, "Autre source", t)
	_group(v, "Jeu")
	for c: Array in GAME_CREDITS:
		_credit(v, c[0], c[1])
	var out := UiKit.button("Retour", main.back, true)
	(m[2] as Container).add_child(out)
	# Page de lecture : les flèches et la croix font défiler le texte, le focus reste sur Retour.
	out.gui_input.connect(func(e: InputEvent) -> void:
		var way := int(e.is_action_pressed("ui_down", true)) - int(e.is_action_pressed("ui_up", true))
		if way != 0:
			var p := v.get_parent()
			while not p is ScrollContainer:
				p = p.get_parent()
			(p as ScrollContainer).scroll_vertical += way * 90
			out.accept_event())
	return m[0]


static func _credit(v: VBoxContainer, what: String, who: String) -> void:
	var h := UiKit.hbox(UiKit.S4)
	var a := UiKit.wrapped(what, UiKit.T_SMALL, UiKit.SNOW)
	a.size_flags_stretch_ratio = 0.62
	a.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(a)
	h.add_child(UiKit.wrapped(who))
	v.add_child(h)
