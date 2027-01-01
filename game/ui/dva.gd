class_name Dva
extends CanvasLayer
## Appareil de recherche (DVA), consigne de touche et voile blanc de l'ensevelissement.

var manette := false
var _ecran := Ecran.new()
var _invite := PanelContainer.new()
var _touche := UiKit.KeyCap.new("")
var _texte := UiKit.soft("")
var _barre := ProgressBar.new()
var _voile := ColorRect.new()


func _init() -> void:
	layer = 1
	_voile.color = Color(0.86, 0.91, 0.97, 0.0)
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile.hide()
	add_child(_voile)
	add_child(_ecran)
	_invite.add_theme_stylebox_override("panel", UiKit.flat(UiKit.PLATE, 4, Vector2(UiKit.S4, UiKit.S3)))
	_invite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_invite.hide()
	add_child(_invite)
	var v := UiKit.vbox(UiKit.S2)
	var h := UiKit.hbox(UiKit.S3)
	_invite.add_child(v)
	v.add_child(h)
	h.add_child(_touche)
	h.add_child(_texte)
	_barre.max_value = 1.0
	_barre.show_percentage = false
	_barre.custom_minimum_size.y = 8.0
	_barre.add_theme_stylebox_override("background", UiKit.flat(Color(1, 1, 1, 0.18), 2, Vector2.ZERO))
	_barre.add_theme_stylebox_override("fill", UiKit.flat(UiKit.ACCENT, 2, Vector2.ZERO))
	v.add_child(_barre)
	_ecran.hide()


func _ready() -> void:
	_voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ecran.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_KEEP_SIZE)
	_ecran.position.x = UiKit.S5
	_invite.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_invite.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_invite.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_invite.offset_top = -150.0
	_invite.offset_bottom = -150.0


func _input(e: InputEvent) -> void:
	if e is InputEventKey:
		manette = false
	elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		manette = true


## Distance en mètres (< 0 : aucun signal), angle par rapport à la marche, minutes écoulées.
func montre(distance: float, angle: float, minutes: float) -> void:
	_ecran.distance = distance
	_ecran.angle = angle
	_ecran.minutes = minutes
	_ecran.show()
	_ecran.queue_redraw()


func cache() -> void:
	_ecran.hide()


## Vide = rien à faire. `part` de 0 à 1 dessine une barre d'avancement.
func invite(action: String, texte: String, part := -1.0) -> void:
	_invite.visible = action != ""
	if action == "":
		return
	var nom := UiKit.key_name(action, manette)
	if _touche.label != nom or _touche.round_ != manette:
		_touche.put(nom, manette)
	_texte.text = texte
	_barre.visible = part >= 0.0
	_barre.value = part


func voile(force: float) -> void:
	_voile.visible = force > 0.001
	_voile.color.a = force


## Boîtier : flèche sur sept directions, distance, temps écoulé.
class Ecran extends Control:
	var distance := -1.0
	var angle := 0.0
	var minutes := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(196, 292)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _centre(texte: String, y: float, corps: int, gras: int, c: Color) -> void:
		texte = Langue.t(texte)
		var f := UiKit.font(gras)
		var w := f.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, corps).x
		draw_string(f, Vector2((size.x - w) * 0.5, y), texte, HORIZONTAL_ALIGNMENT_LEFT, -1, corps, c)

	func _draw() -> void:
		draw_style_box(UiKit.flat(Color("22262e"), 22, Vector2.ZERO), Rect2(Vector2.ZERO, size))
		draw_style_box(UiKit.flat(Color("e8741e"), 6, Vector2.ZERO), Rect2(58, 276, 80, 8))
		draw_style_box(UiKit.flat(Color("cfd9cf"), 8, Vector2.ZERO), Rect2(14, 16, size.x - 28, 246))
		var encre := Color("1b2420")
		var faible := Color(encre, 0.16)
		if distance < 0.0:
			_centre("Aucun signal", 132, UiKit.T_SMALL, 700, encre)
			_centre("Portée 50 m", 160, 18, 600, Color(encre, 0.7))
		else:
			var c := Vector2(size.x * 0.5, 118)
			if distance >= 3.0:
				var cran := clampi(roundi(angle / 0.45), -3, 3)
				for i in range(-3, 4):
					_fleche(c, i * 0.45, encre if i == cran and absf(angle) < 2.2 else faible)
				if absf(angle) >= 2.2:
					_centre("Demi-tour", 100, 18, 700, encre)
			else:
				# Recherche au sol : plus de flèche, seule la distance compte.
				for k: float in [22.0, 34.0]:
					draw_arc(Vector2(c.x, 76), k, 0, TAU, 40, Color(encre, 0.45), 3.0, true)
				draw_line(Vector2(c.x - 40, 76), Vector2(c.x + 40, 76), encre, 3.0)
				draw_line(Vector2(c.x, 36), Vector2(c.x, 116), encre, 3.0)
			_centre(Langue.decimal(distance, 1) if distance < 10.0 else str(roundi(distance)), 190, 66, 900, encre)
			_centre("mètres", 212, 18, 600, Color(encre, 0.7))
		draw_line(Vector2(26, 224), Vector2(size.x - 26, 224), Color(encre, 0.3), 1.5)
		_centre(Langue.t("%d min", floori(minutes)), 250, 22, 700, encre if minutes < 10.0 else Color("b3261e"))

	func _fleche(c: Vector2, a: float, teinte: Color) -> void:
		var d := Vector2.UP.rotated(a)
		var n := Vector2(-d.y, d.x)
		var p := c + d * 66.0
		draw_colored_polygon(PackedVector2Array([p + d * 14.0, p + n * 11.0 - d * 6.0, p - n * 11.0 - d * 6.0]), teinte)
