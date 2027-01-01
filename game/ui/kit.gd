class_name UiKit
extends RefCounted
## Système d'interface : plaques d'encre lisibles sur la neige, une seule couleur vive.
## Jaune = « tu es ici » (focus). Vermillon = le joueur et sa trace. Rien d'autre n'est vif,
## sauf les couleurs officielles des pistes. Toute couleur part de Palette.

# --- couleurs
const INK := Palette.INK
const INK_DEEP := Color(Palette.INK, 0.97)        ## fond des volets
const PLATE := Color(Palette.INK, 0.86)           ## plaques posées sur le jeu
const SNOW := Color("f2f6ff")                     ## texte principal sur encre
const SNOW_SOFT := Color("b9c6e6")                ## texte secondaire sur encre (7,6:1)
const RULE := Color("f2f6ff", 0.16)
const WELL := Color("f2f6ff", 0.09)
const HERE := Palette.YELLOW
const PLAYER := Palette.VERMILION
const SKY := Palette.SNOW_HALF
const LIFT := Palette.INK
const STREAM := Color("3f86b8")                  ## torrents du plan
# noms attendus par main.gd
const CREAM := PLATE
const ACCENT := Palette.VERMILION
const TEAL := Palette.SNOW_SHADE

# --- tailles de texte (base 1080)
const T_SMALL := 21
const T_BODY := 24
const T_STRONG := 29
const T_TITLE := 46
const T_SCREEN := 68
const T_SPEED := 92

# --- espacements
const S1 := 4
const S2 := 8
const S3 := 12
const S4 := 18
const S5 := 28
const S6 := 44
const RADIUS := 3
const TARGET := 50                                 ## hauteur minimale d'une commande

# --- mouvement (secondes)
const D_MICRO := 0.12
const D_SHORT := 0.22
const D_LONG := 0.42
const D_PLAN := 1.5

static var _theme: Theme
static var _fonts := {}
static var _verrou := Mutex.new()


static func calm() -> bool:
	return bool(Save.settings.get("reduce_motion", false))


## Durée d'un mouvement, presque nulle si le joueur réduit les animations.
static func time(seconds: float) -> float:
	return 0.01 if calm() else seconds


static func run_color(difficulty: String) -> Color:
	return Palette.RUNS.get(difficulty, Palette.STEEL)


static func run_label(difficulty: String) -> String:
	return StationData.DIFF_LABELS.get(difficulty, "Piste")


# ---------------------------------------------------------------- polices

static func _face(file: String, weight: int) -> Font:
	# Une police garde ses mesures en mémoire : le fil de chargement a la sienne, jamais celle du menu.
	var key := file + str(weight) + ("" if OS.get_thread_caller_id() == OS.get_main_thread_id() else " fil")
	_verrou.lock()
	if not _fonts.has(key):
		var f := FontVariation.new()
		f.base_font = load("res://fonts/%s.ttf" % file)
		var ts := TextServerManager.get_primary_interface()
		f.variation_opentype = {ts.name_to_tag("wght"): weight}
		f.opentype_features = {ts.name_to_tag("tnum"): 1}
		_fonts[key] = f
	var police: Font = _fonts[key]
	_verrou.unlock()
	return police


## Texte courant ; à partir de 800, la version étroite des panneaux.
static func font(weight := 600) -> Font:
	return display() if weight >= 800 else _face("SofiaSans", weight)


static func display() -> Font:
	return _face("SofiaSansExtraCondensed", 800)


static func italic() -> Font:
	return _face("SofiaSans-Italic", 600)


# ---------------------------------------------------------------- surfaces

static func flat(color: Color, radius := RADIUS, pad := Vector2(S5, S4)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(mini(radius, 6))
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	s.anti_aliasing_size = 0.7
	return s


## Plaque de direction : la pointe à droite dit « ça mène quelque part ».
class Sign extends StyleBox:
	var fill := Color.WHITE
	var point := 16.0

	func _init(color: Color, pad := Vector2(20, 10), tip := 16.0) -> void:
		fill = color
		point = tip
		content_margin_left = pad.x
		content_margin_right = pad.x + tip
		content_margin_top = pad.y
		content_margin_bottom = pad.y

	func _draw(ci: RID, r: Rect2) -> void:
		var p := PackedVector2Array([r.position, Vector2(r.end.x - point, r.position.y),
			Vector2(r.end.x, r.get_center().y), Vector2(r.end.x - point, r.end.y), Vector2(r.position.x, r.end.y)])
		RenderingServer.canvas_item_add_polygon(ci, p, PackedColorArray([fill]))
		p.append(p[0])
		RenderingServer.canvas_item_add_polyline(ci, p, PackedColorArray([fill]), 1.0, true)


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font(600)
	t.default_font_size = T_BODY
	t.set_color("font_color", "Label", SNOW)
	t.set_constant("line_spacing", "Label", 4)
	t.set_stylebox("panel", "PanelContainer", flat(PLATE))
	var pad := Vector2(18, 9)
	var clear := flat(Color.TRANSPARENT, RADIUS, Vector2(pad.x, pad.y))
	clear.content_margin_right = pad.x + 16.0
	var chosen := flat(WELL, RADIUS, pad)
	chosen.content_margin_right = pad.x + 16.0
	t.set_stylebox("normal", "Button", clear)
	t.set_stylebox("hover", "Button", clear)
	t.set_stylebox("disabled", "Button", clear)
	t.set_stylebox("pressed", "Button", chosen)
	t.set_stylebox("hover_pressed", "Button", chosen)
	t.set_stylebox("focus", "Button", Sign.new(HERE, pad))
	t.set_font("font", "Button", font(600))
	t.set_font_size("font_size", "Button", T_BODY)
	for c: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", SNOW)
	t.set_color("font_focus_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(SNOW, 0.45))
	t.set_type_variation("Primary", "Button")
	var big := Vector2(26, 11)
	t.set_stylebox("normal", "Primary", Sign.new(SNOW, big, 20.0))
	t.set_stylebox("hover", "Primary", Sign.new(SNOW, big, 20.0))
	t.set_stylebox("pressed", "Primary", Sign.new(HERE.darkened(0.12), big, 20.0))
	t.set_stylebox("disabled", "Primary", Sign.new(WELL, big, 20.0))
	t.set_stylebox("focus", "Primary", Sign.new(HERE, big, 20.0))
	t.set_font("font", "Primary", display())
	t.set_font_size("font_size", "Primary", 36)
	for c: String in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "Primary", INK)
	var bar := flat(Color(SNOW, 0.35), 2, Vector2(4, 4))
	t.set_stylebox("grabber", "VScrollBar", bar)
	t.set_stylebox("grabber_highlight", "VScrollBar", flat(HERE, 2, Vector2(4, 4)))
	t.set_stylebox("grabber_pressed", "VScrollBar", flat(HERE, 2, Vector2(4, 4)))
	t.set_stylebox("scroll", "VScrollBar", flat(WELL, 2, Vector2(4, 4)))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	_theme = t
	return t


# ---------------------------------------------------------------- briques

static func text(content: String, size := T_BODY, weight := 600, color := SNOW) -> Label:
	var l := Label.new()
	l.text = content
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func title(content: String, size := T_TITLE, color := SNOW) -> Label:
	var l := text(content, size, 800, color)
	l.add_theme_constant_override("line_spacing", -6)
	return l


static func soft(content: String, size := T_SMALL) -> Label:
	return text(content, size, 500, SNOW_SOFT)


static func wrapped(content: String, size := T_SMALL, color := SNOW_SOFT) -> Label:
	var l := text(content, size, 500, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func button(content: String, action: Callable, primary := false, icon := "") -> Button:
	var b := Button.new()
	b.text = content
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = TARGET
	if primary:
		b.theme_type_variation = "Primary"
	if icon != "":
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		Langue.suivre(b, func() -> void: b.text = "        " + Langue.t(content))
		var i := Icon.new(icon, 26.0)
		i.position = Vector2(16, (TARGET - 26) * 0.5)
		b.add_child(i)
		b.resized.connect(func() -> void: i.position.y = (b.size.y - 26.0) * 0.5)
		b.focus_entered.connect(func() -> void: i.tint(INK))
		b.focus_exited.connect(func() -> void: i.tint(SNOW))
	b.pressed.connect(func() -> void:
		Sfx.play("click")
		action.call())
	b.focus_entered.connect(func() -> void: Sfx.play("hover"))
	b.mouse_entered.connect(func() -> void:
		if not b.disabled and b.focus_mode != Control.FOCUS_NONE:
			b.grab_focus())
	return b


static func vbox(gap := S3) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v


static func hbox(gap := S3) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return h


static func margins(left: float, top := -1.0, right := -1.0, bottom := -1.0) -> MarginContainer:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", int(left))
	m.add_theme_constant_override("margin_top", int(top if top >= 0.0 else left))
	m.add_theme_constant_override("margin_right", int(right if right >= 0.0 else left))
	m.add_theme_constant_override("margin_bottom", int(bottom if bottom >= 0.0 else (top if top >= 0.0 else left)))
	return m


static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = RULE
	r.custom_minimum_size = Vector2(0, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Un chiffre et ce qu'il mesure.
static func figure(value: String, label: String, size := T_TITLE) -> VBoxContainer:
	var v := vbox(-4)
	v.add_child(title(value, size))
	v.add_child(soft(label))
	return v


# ---------------------------------------------------------------- nombres français

static func number(n: float) -> String:
	var s := str(roundi(absf(n)))
	var out := ""
	while s.length() > 3:
		out = "\u202f" + s.right(3) + out
		s = s.left(-3)
	return ("-" if n < -0.5 else "") + s + out


static func metres(n: float) -> String:
	return Langue.t("%s\u00a0m", [number(n)])


static func length_text(m: float) -> String:
	if m < 1000.0:
		return metres(m)
	return Langue.t("%s\u00a0km", [Langue.decimal(m / 1000.0, 1)])


# ---------------------------------------------------------------- pistes : couleur et forme

## Symbole de difficulté : la forme change avec la couleur, jamais la couleur seule.
class DiffIcon extends Control:
	var difficulty := "bleue"

	func _init(d := "bleue", size_ := 26.0) -> void:
		difficulty = d
		custom_minimum_size = Vector2.ONE * size_
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_difficulty(d: String) -> void:
		difficulty = d
		queue_redraw()

	func _draw() -> void:
		UiKit.draw_difficulty(self, difficulty, size * 0.5, minf(size.x, size.y) * 0.5 - 1.0)


static func draw_difficulty(c: CanvasItem, difficulty: String, m: Vector2, r: float) -> void:
	var col := run_color(difficulty)
	var p := PackedVector2Array()
	match difficulty:
		"verte":
			for i in 28:
				p.append(m + Vector2.from_angle(TAU * i / 28.0) * r * 0.92)
		"bleue":
			var h := r * 0.82
			p = PackedVector2Array([m + Vector2(-h, -h), m + Vector2(h, -h), m + Vector2(h, h), m + Vector2(-h, h)])
		"rouge":
			p = PackedVector2Array([m + Vector2(0, -r), m + Vector2(r, r * 0.78), m + Vector2(-r, r * 0.78)])
		"noire":
			p = PackedVector2Array([m + Vector2(0, -r), m + Vector2(r, 0), m + Vector2(0, r), m + Vector2(-r, 0)])
		"itineraire":
			var a := r * 0.36
			p = PackedVector2Array([m + Vector2(-r, r * 0.55), m + Vector2(-r * 0.1, -r * 0.55 - a * 0.4), m + Vector2(r, -r * 0.55),
				m + Vector2(r, -r * 0.55 + a * 2.0), m + Vector2(r * 0.1, r * 0.55 - a * 0.6), m + Vector2(-r, r * 0.55 + a)])
		_:
			p = PackedVector2Array([m + Vector2(-r, -r * 0.2), m + Vector2(r, -r * 0.2), m + Vector2(r, r * 0.2), m + Vector2(-r, r * 0.2)])
	c.draw_colored_polygon(p, col)
	p.append(p[0])
	c.draw_polyline(p, SNOW, maxf(1.6, r * 0.16), true)


# ---------------------------------------------------------------- touches

static func key_name(action: String, pad: bool) -> String:
	return GameInput.name_of(action, pad)


## Capuchon de touche : carré au clavier, rond ou gélule à la manette.
class KeyCap extends Control:
	var label := ""
	var round_ := false
	const PX := 21

	func _init(content: String, pad := false) -> void:
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		put(content, pad)

	func put(content: String, pad: bool) -> void:
		label = content
		round_ = pad
		var w := UiKit.font(700).get_string_size(Langue.t(content), HORIZONTAL_ALIGNMENT_LEFT, -1, PX).x
		custom_minimum_size = Vector2(maxf(36.0, w + 20.0), 36.0)
		queue_redraw()

	func _draw() -> void:
		var s := StyleBoxFlat.new()
		s.bg_color = UiKit.SNOW
		s.set_corner_radius_all(18 if round_ else 4)
		draw_style_box(s, Rect2(Vector2.ZERO, size))
		var f := UiKit.font(700)
		var mot := Langue.t(label)
		var w := f.get_string_size(mot, HORIZONTAL_ALIGNMENT_LEFT, -1, PX).x
		draw_string(f, Vector2((size.x - w) * 0.5, size.y * 0.5 + PX * 0.35), mot, HORIZONTAL_ALIGNMENT_LEFT, -1, PX, UiKit.INK)


## Suite « touche + ce qu'elle fait ».
static func key_row(pairs: Array, pad: bool) -> HBoxContainer:
	var h := hbox(S2)
	for p: Array in pairs:
		h.add_child(KeyCap.new(p[0], pad))
		var l := soft(p[1])
		h.add_child(l)
		if p != pairs[-1]:
			var gap := Control.new()
			gap.custom_minimum_size.x = S3
			h.add_child(gap)
	return h


# ---------------------------------------------------------------- icônes

## Icônes du jeu : traits droits, coupes à 45°, une seule épaisseur, grille de 24.
class Icon extends Control:
	var kind := ""
	var color := UiKit.SNOW

	func _init(k: String, size_ := 26.0, c := UiKit.SNOW) -> void:
		kind = k
		color = c
		custom_minimum_size = Vector2.ONE * size_
		size = custom_minimum_size
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func tint(c: Color) -> void:
		color = c
		queue_redraw()

	func put(k: String) -> void:
		if k != kind:
			kind = k
			queue_redraw()

	func _draw() -> void:
		UiKit.draw_icon(self, kind, Vector2.ZERO, size.x, color)


## Champ de saisie du jeu.
static func champ(content: String, attente := "", longueur := 0) -> LineEdit:
	var c := LineEdit.new()
	c.text = content
	c.placeholder_text = attente
	c.max_length = longueur
	c.custom_minimum_size.y = TARGET
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for s: String in ["normal", "focus"]:
		var box := flat(WELL, RADIUS, Vector2(18, 8))
		if s == "focus":
			box.bg_color = Color.TRANSPARENT
			box.border_color = HERE
			box.set_border_width_all(3)
		c.add_theme_stylebox_override(s, box)
	c.add_theme_color_override("font_color", SNOW)
	c.add_theme_color_override("font_placeholder_color", SNOW_SOFT)
	c.add_theme_color_override("caret_color", HERE)
	c.gui_input.connect(func(e: InputEvent) -> void:       # haut et bas changent de ligne, Échap ferme l'écran
		if e.is_action_pressed("ui_cancel"):
			c.unedit()
		for s: Side in [SIDE_TOP, SIDE_BOTTOM]:
			if e.is_action_pressed("ui_up" if s == SIDE_TOP else "ui_down"):
				var n := c.find_valid_focus_neighbor(s)
				if n:
					n.grab_focus()
					c.accept_event())
	return c


# Traits : suites de x, y sur 24. "f" = plein.
const ICONS := {
	"telesiege": [[3, 4, 21, 2], [12, 3, 12, 9, 7, 9, 7, 17, 18, 17], [7, 13, 16, 13], [17, 17, 17, 21]],
	"telecabine": [[3, 5, 21, 2], [12, 4, 12, 8], [7, 8, 17, 8, 20, 12, 20, 19, 17, 21, 7, 21, 4, 19, 4, 12, 7, 8], [4, 14, 20, 14]],
	"telepherique": [[2, 4, 22, 2], [12, 3, 7, 9], [12, 3, 17, 9], [3, 9, 21, 9, 21, 20, 3, 20, 3, 9], [3, 15, 21, 15], [9, 9, 9, 15], [15, 9, 15, 15]],
	"teleski": [[3, 4, 21, 2], [13, 3, 10, 17], [4, 16, 16, 19]],
	"tapis": [[2, 19, 22, 11], [2, 23, 22, 15], [2, 19, 2, 23], [22, 11, 22, 15], [9, 14, 11, 4], [11, 4, 14, 8, 14, 13]],
	"funiculaire": [[2, 22, 22, 14], [4, 17, 4, 11, 10, 8.5, 10, 14.5, 4, 17], [12, 13.7, 12, 7.7, 19, 5, 19, 11, 12, 13.7]],
	"sommet": [[2, 20, 10, 5, 14, 12, 16.5, 9, 22, 20, 2, 20], [7.5, 10, 10, 12, 12.5, 9.5]],
	"refuge": [[2, 12, 12, 4, 22, 12], [5, 10, 5, 20, 19, 20, 19, 10], [10, 20, 10, 14, 14, 14, 14, 20]],
	"restaurant": [[6, 3, 6, 21], [3, 3, 3, 9, 9, 9, 9, 3], [17, 21, 17, 3, 14, 7, 14, 13, 17, 13]],
	"panorama": [[2, 12, 7, 7, 17, 7, 22, 12, 17, 17, 7, 17, 2, 12], [12, 9.5, 14.5, 12, 12, 14.5, 9.5, 12, 12, 9.5]],
	"chapelle": [[12, 2, 12, 8], [9.5, 4.5, 14.5, 4.5], [6, 21, 6, 13, 12, 8, 18, 13, 18, 21, 6, 21], [12, 21, 12, 16]],
	"glacier": [[3, 5, 9, 9, 15, 5, 21, 9], [3, 12, 9, 16, 15, 12, 21, 16], [3, 19, 9, 22, 15, 19, 21, 22]],
	"lac": [[2, 9, 6, 6.5, 10, 9, 14, 6.5, 18, 9, 22, 6.5], [4, 14, 8, 11.5, 12, 14, 16, 11.5, 20, 14], [8, 19, 12, 16.5, 16, 19]],
	"cascade": [[3, 4, 10, 4, 10, 17], [14, 6, 14, 20], [18, 4, 18, 15], [6, 20, 9, 22], [18, 19, 21, 21]],
	"snowpark": [[2, 21, 9, 20, 14, 16, 17, 9, 17, 21, 2, 21], [6, 13, 11, 7, 16, 3], [20, 4, 20, 9]],
	"soleil": [[12, 7, 16, 9, 17, 13, 14, 16.5, 10, 16.5, 7, 13, 8, 9, 12, 7], [12, 1.5, 12, 4], [12, 20, 12, 22.5], [1.5, 12, 4, 12], [20, 12, 22.5, 12], [4.5, 4.5, 6.2, 6.2], [17.8, 17.8, 19.5, 19.5], [19.5, 4.5, 17.8, 6.2], [6.2, 17.8, 4.5, 19.5]],
	"lune": [[14, 3, 8, 6, 6, 12, 8, 18, 14, 21, 18.5, 19, 14, 16.5, 12, 12, 14, 7, 18.5, 5, 14, 3]],
	"neige": [[12, 2, 12, 22], [3.3, 7, 20.7, 17], [20.7, 7, 3.3, 17], [9, 3.5, 12, 6.5, 15, 3.5], [9, 20.5, 12, 17.5, 15, 20.5]],
	"brouillard": [[2, 7, 15, 7], [18, 7, 22, 7], [2, 12, 5, 12], [8, 12, 22, 12], [2, 17, 12, 17], [15, 17, 20, 17]],
	"vent": [[2, 9, 15, 9, 18, 6, 15, 3, 12, 4.5], [2, 14, 19, 14, 22, 17, 19, 20.5, 16, 19]],
	"voyageur": [[12, 2, 15.5, 4.5, 15.5, 8.5, 12, 11, 8.5, 8.5, 8.5, 4.5, 12, 2], [3, 22, 4.5, 16, 9, 13.5, 15, 13.5, 19.5, 16, 21, 22, 3, 22]],
	"nuage": [[5, 19, 2, 15, 5, 11, 8, 11, 11, 6, 16, 6.5, 18.5, 11, 22, 14, 20, 19, 5, 19]],
	"plan": [[2, 6, 9, 3, 15, 6, 22, 3, 22, 18, 15, 21, 9, 18, 2, 21, 2, 6], [9, 3, 9, 18], [15, 6, 15, 21]],
	"carnet": [[5, 2, 19, 2, 19, 22, 5, 22, 5, 2], [9, 2, 9, 22], [12, 7, 16, 7], [12, 11, 16, 11]],
	"reglages": [[2, 7, 11, 7], [17, 7, 22, 7], [14, 4, 17, 7, 14, 10, 11, 7, 14, 4], [2, 17, 5, 17], [11, 17, 22, 17], [8, 14, 11, 17, 8, 20, 5, 17, 8, 14]],
	"materiel": [[7, 22, 7, 5, 8.5, 2, 10, 5, 10, 22, 7, 22], [14, 22, 14, 5, 15.5, 2, 17, 5, 17, 22, 14, 22], [7, 14, 10, 14], [14, 14, 17, 14]],
	"stations": [[2, 20, 7, 11, 10, 16, 15, 5, 22, 20, 2, 20]],
	"credits": [[3, 4, 21, 4, 21, 17, 13, 17, 8, 21.5, 8, 17, 3, 17, 3, 4], [7, 8.5, 17, 8.5], [7, 12.5, 14, 12.5]],
	"quitter": [[14, 3, 4, 3, 4, 21, 14, 21], [10, 12, 21, 12], [17, 8, 21, 12, 17, 16]],
	"reprendre": [[6, 3, 19, 12, 6, 21, 6, 3]],
	"fait": [[4, 13, 9.5, 18.5, 20, 6]],
	"horloge": [[8, 2.5, 16, 2.5, 21.5, 8, 21.5, 16, 16, 21.5, 8, 21.5, 2.5, 16, 2.5, 8, 8, 2.5], [12, 7, 12, 12, 16, 14]],
	"repere": [[6, 22, 6, 2, 19, 7, 6, 12]],
	"nord": [[12, 2, 18, 21, 12, 17, 6, 21, 12, 2]],
}


## Écrit une ligne en la réduisant s'il le faut : les autres langues sont souvent plus longues.
static func draw_fit(c: CanvasItem, f: Font, at: Vector2, texte: String, w: float, taille: int, color: Color, mini := 14) -> void:
	while taille > mini and f.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x > w:
		taille -= 1
	c.draw_string(f, at, texte, HORIZONTAL_ALIGNMENT_LEFT, w, taille, color)


static func draw_icon(c: CanvasItem, kind: String, at: Vector2, size: float, color: Color) -> void:
	var k := size / 24.0
	for stroke: Array in ICONS.get(kind, []):
		var p := PackedVector2Array()
		for i in range(0, stroke.size(), 2):
			p.append(at + Vector2(stroke[i], stroke[i + 1]) * k)
		c.draw_polyline(p, color, maxf(1.5, 2.0 * k), true)


## Fanion du repère posé par le joueur ; `foot` = la pointe, sur le point visé.
static func draw_pin(c: CanvasItem, foot: Vector2, tall := 30.0) -> void:
	var top := foot - Vector2(0, tall)
	var flag := PackedVector2Array([top, top + Vector2(tall * 0.62, tall * 0.22), top + Vector2(0, tall * 0.46)])
	c.draw_circle(foot, tall * 0.11, SNOW, true, -1.0, true)
	c.draw_line(foot, top, SNOW, 6.0, true)
	var edge := flag.duplicate()
	edge.append(flag[0])
	c.draw_polyline(edge, SNOW, 5.0, true)
	c.draw_line(foot, top, INK, 2.5, true)
	c.draw_colored_polygon(flag, PLAYER)


# ---------------------------------------------------------------- réglette

## Une commande réglable : gauche et droite au clavier ou à la manette, clic ou glissé à la souris.
class Dial extends Control:
	signal changed(value: float)
	var label := ""
	var names: Array = []        ## choix nommés ; vide = curseur
	var lo := 0.0
	var hi := 1.0
	var step := 0.05
	var value := 0.0
	var format := Callable()
	var help := ""              ## une phrase d'explication sous la ligne
	var suffix := ""            ## ajouté au choix affiché
	var _hold := false

	func _init(content: String, start: float, choices: Array = [], range_ := Vector3(0, 1, 0.05), writer := Callable()) -> void:
		label = content
		names = choices
		value = start
		format = writer
		lo = range_.x
		hi = range_.y if choices.is_empty() else float(choices.size() - 1)
		step = range_.z if choices.is_empty() else 1.0
		if not choices.is_empty():
			lo = 0.0
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = Vector2(360, UiKit.TARGET)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_entered.connect(grab_focus)
		focus_entered.connect(func() -> void:
			Sfx.play("hover")
			queue_redraw())
		focus_exited.connect(queue_redraw)

	func put(v: float) -> void:
		var n := clampf(snappedf(v, step), lo, hi)
		if is_equal_approx(n, value):
			return
		value = n
		queue_redraw()
		changed.emit(value)

	func _nudge(way: float) -> void:
		Sfx.play("click")
		if names.is_empty():
			put(value + way * step)
		else:
			put(fposmod(value + way, names.size()))

	func explain(content: String) -> void:
		help = content
		if not resized.is_connected(_measure):
			resized.connect(_measure)
		_measure()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED and help != "":
			_measure()

	func _measure() -> void:
		var tall := UiKit.font(500).get_multiline_string_size(Langue.t(help), HORIZONTAL_ALIGNMENT_LEFT, maxf(size.x - 54.0, 200.0), UiKit.T_SMALL).y
		custom_minimum_size.y = UiKit.TARGET + tall + 10.0
		queue_redraw()

	## Hauteur de la ligne de réglage, sans l'explication.
	func _line() -> float:
		return size.y if help == "" else float(UiKit.TARGET)

	## Le réglage occupe la moitié droite, au plus 340 unités.
	func _zone() -> Rect2:
		var w := minf(340.0, size.x * 0.52)
		return Rect2(size.x - w - 22.0, 0, w, _line())

	func _gui_input(e: InputEvent) -> void:
		if e.is_action_pressed("ui_left", true):
			_nudge(-1.0)
			accept_event()
		elif e.is_action_pressed("ui_right", true):
			_nudge(1.0)
			accept_event()
		elif e.is_action_pressed("ui_accept") and not names.is_empty():
			_nudge(1.0)
			accept_event()
		elif e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var b := e as InputEventMouseButton
			_hold = b.pressed and names.is_empty() and _zone().has_point(b.position)
			if b.pressed and not names.is_empty():
				_nudge(-1.0 if b.position.x < _zone().get_center().x and _zone().has_point(b.position) else 1.0)
			_slide(b.position)
			accept_event()
		elif e is InputEventMouseMotion:
			_slide((e as InputEventMouseMotion).position)

	func _slide(at: Vector2) -> void:
		if _hold:
			var b := _track()
			put(lerpf(lo, hi, clampf((at.x - b.x) / (b.y - b.x), 0.0, 1.0)))

	func _track() -> Vector2:
		var z := _zone()
		return Vector2(z.position.x + 6.0, z.end.x - 84.0)

	func _draw() -> void:
		var on := has_focus()
		var ink := UiKit.INK if on else UiKit.SNOW
		if on:
			draw_style_box(UiKit.Sign.new(UiKit.HERE), Rect2(Vector2.ZERO, size))
		var f := UiKit.font(600)
		var base := _line() * 0.5 + 8.0
		var z := _zone()
		UiKit.draw_fit(self, f, Vector2(18, base), Langue.t(label), z.position.x - 24.0, UiKit.T_BODY, ink)
		if help != "":
			draw_multiline_string(UiKit.font(500), Vector2(18, UiKit.TARGET + 16), Langue.t(help), HORIZONTAL_ALIGNMENT_LEFT, size.x - 54.0, UiKit.T_SMALL, -1, UiKit.INK if on else UiKit.SNOW_SOFT)
		if names.is_empty():
			var t := _track()
			var y := _line() * 0.5
			var k := (value - lo) / (hi - lo)
			draw_line(Vector2(t.x, y), Vector2(t.y, y), Color(ink, 0.35), 3.0)
			draw_line(Vector2(t.x, y), Vector2(lerpf(t.x, t.y, k), y), ink, 5.0)
			var x := lerpf(t.x, t.y, k)
			draw_colored_polygon(PackedVector2Array([Vector2(x - 6, y - 12), Vector2(x + 6, y - 12), Vector2(x + 6, y + 7), Vector2(x, y + 14), Vector2(x - 6, y + 7)]), ink)
			var s: String = Langue.t(format.call(value)) if format.is_valid() else "%d\u00a0%%" % roundi(value * 100.0)
			var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_BODY).x
			draw_string(f, Vector2(z.end.x - w, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_BODY, ink)
		else:
			var s: String = Langue.t(suffix, Langue.t(names[int(value)])) if suffix else Langue.t(names[int(value)])
			var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_BODY).x
			var fit := minf(1.0, (z.size.x - 48.0) / w)        # un nom long rapetisse au lieu de toucher les flèches
			draw_string(f, Vector2(z.get_center().x - w * fit * 0.5, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, floori(UiKit.T_BODY * fit), ink)
			for side: float in [-1.0, 1.0]:
				var x := z.position.x + 10.0 if side < 0.0 else z.end.x - 10.0
				var y := _line() * 0.5
				draw_polyline(PackedVector2Array([Vector2(x - side * 5, y - 8), Vector2(x + side * 4, y), Vector2(x - side * 5, y + 8)]), Color(ink, 1.0 if on else 0.6), 2.5, true)
