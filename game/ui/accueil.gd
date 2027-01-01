class_name Accueil
extends Control
## Page d'accueil du jeu : une vue peinte par le jeu lui-même, le titre, et les premières commandes en bas.
## La station se charge déjà derrière ; rien ici ne l'attend.

const VUE := "res://assets/accueil/accueil.jpg"
const BAS := 118.0               ## bandeau des commandes

signal jouer
signal continuer

var premier: Button              ## « Jouer »
var reprise: Button              ## « Continuer », absent sans partie en cours
var reprise_texte := UiKit.soft("", UiKit.T_BODY)

var _main: Main
var _vue: Texture2D
var _carte: Carte
var _bas := PanelContainer.new()
var _titre := VBoxContainer.new()
var _t := 0.0


func _init(main: Main) -> void:
	_main = main


func _ready() -> void:
	UiKit.full(self)
	_vue = load(VUE)
	_bas.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK, 0, Vector2(UiKit.S6, UiKit.S5)))
	_bas.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bas.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_bas)
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", UiKit.S4)
	h.add_theme_constant_override("v_separation", UiKit.S2)
	_bas.add_child(h)
	reprise = UiKit.button("Continuer", func() -> void: continuer.emit(), true)
	premier = UiKit.button("Jouer", func() -> void: jouer.emit(), true)
	h.add_child(reprise)
	h.add_child(premier)
	for a: Array in [["Vestiaire", _main.open_gear, "materiel"], ["Réglages", _main.open_settings, "reglages"],
			["Crédits", _main.open_credits, "credits"], ["Quitter", _main.quit_game, "quitter"]]:
		var b := UiKit.button(a[0], a[1], false, a[2])
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)

	_titre.add_theme_constant_override("separation", -10)
	_titre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_titre.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_titre.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_titre)
	var nom := UiKit.title("Grand Domaine", 150)
	nom.add_theme_constant_override("line_spacing", -20)
	_titre.add_child(nom)
	_titre.add_child(reprise_texte)
	for l: Label in [nom, reprise_texte]:
		l.add_theme_color_override("font_outline_color", UiKit.INK)
		l.add_theme_constant_override("outline_size", 14)
		l.add_theme_color_override("font_color", UiKit.SNOW)

	_carte = Carte.new(_main.open_identite)
	add_child(_carte)
	var maj := UpdateBox.new(_main, false)
	maj.custom_minimum_size.x = 330
	var fond := PanelContainer.new()
	fond.add_theme_stylebox_override("panel", UiKit.flat(UiKit.PLATE, UiKit.RADIUS, Vector2(UiKit.S1, UiKit.S2)))
	fond.position = Vector2(UiKit.S6, UiKit.S5)
	fond.add_child(maj)
	add_child(fond)
	_bas.resized.connect(_poser)
	resized.connect(_poser)
	_carte.resized.connect(_poser)
	_poser()


func _poser() -> void:
	_titre.offset_left = UiKit.S6
	_titre.offset_right = UiKit.S6
	_titre.offset_bottom = -_bas.size.y - UiKit.S4
	_titre.offset_top = _titre.offset_bottom
	_carte.position = Vector2(size.x - _carte.size.x - UiKit.S6, UiKit.S5)


## Relit la partie en cours et l'identité ; rend la commande qui prend le focus.
func ecrire() -> Control:
	var d := Main.saved_place()
	reprise.visible = not d.is_empty() and d.station in PlanData.ids()
	reprise_texte.text = ""
	if reprise.visible:
		var h := float(d.hour)
		reprise_texte.text = Langue.t("%s, %d h %02d", [PlanData.brief(d.station).short_name, int(h), int(fposmod(h, 1.0) * 60.0)])
	reprise_texte.visible = reprise.visible
	_carte.ecrire()
	return reprise if reprise.visible else premier


## Un écran s'ouvre par-dessus : seule la vue reste.
func reposer(on: bool) -> void:
	for c: Control in get_children():
		c.visible = not on


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not UiKit.calm():             # la vue respire très lentement
		_t += delta
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiKit.SKY)
	if _vue:
		var k := maxf(size.x / _vue.get_width(), size.y / _vue.get_height()) * (1.025 + 0.025 * sin(_t * 0.07))
		var s := _vue.get_size() * k
		draw_texture_rect(_vue, Rect2((size - s) * 0.5, s), false)


## Le joueur, en haut à droite : drapeau, nom, dossard. Un appui ouvre « Mon skieur ».
class Carte extends Button:
	var _nom := UiKit.title("", 36)
	var _note := UiKit.soft("Modifier mon skieur")
	var _drapeau := TextureRect.new()
	var _dossard := UiKit.title("", 36)
	var _ligne := UiKit.hbox(UiKit.S4)

	func _init(action: Callable) -> void:
		tooltip_text = "Nom, pays, dossard, silhouette, peau et cheveux"
		custom_minimum_size = Vector2(320, 84)
		for s: String in ["normal", "hover", "pressed", "hover_pressed"]:
			add_theme_stylebox_override(s, UiKit.Sign.new(UiKit.PLATE, Vector2(18, 10)))
		_ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ligne.position = Vector2(20, 12)
		add_child(_ligne)
		_drapeau.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_drapeau.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_drapeau.custom_minimum_size = Vector2(60, 44)
		_drapeau.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_drapeau.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ligne.add_child(_drapeau)
		var v := UiKit.vbox(-4)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(_nom)
		v.add_child(_note)
		_ligne.add_child(v)
		_dossard.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_ligne.add_child(_dossard)
		_ligne.resized.connect(func() -> void:
			custom_minimum_size = Vector2(_ligne.size.x + 56.0, maxf(84.0, _ligne.size.y + 20.0))      # le chinois est plus haut
			size = custom_minimum_size
			_ligne.position.y = (size.y - _ligne.size.y) * 0.5)
		mouse_entered.connect(grab_focus)
		focus_entered.connect(_teindre.bind(true))
		focus_exited.connect(_teindre.bind(false))
		pressed.connect(func() -> void:
			Sfx.play("click")
			action.call())

	func ecrire() -> void:
		var j := Identites.joueur()
		_nom.text = j.nom
		_dossard.text = Langue.t("N° %d", [j.dossard])
		_drapeau.texture = Drapeaux.texture(j.pays)
		_ligne.reset_size()

	func _teindre(on: bool) -> void:
		if on:
			Sfx.play("hover")
		for l: Label in [_nom, _note, _dossard]:
			l.add_theme_color_override("font_color", UiKit.INK if on else (UiKit.SNOW_SOFT if l == _note else UiKit.SNOW))
