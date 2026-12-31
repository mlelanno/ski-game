class_name Identite
extends Control
## « Mon skieur » : nom, dossard, silhouette, peau, cheveux et pays, avec le skieur en grand à droite.
## Chaque choix se voit et se garde tout de suite.

const TEINTS := ["Très claire", "Claire", "Mate", "Brune", "Foncée", "Très foncée"]
const COUPES := ["Noirs", "Bruns", "Châtains", "Blond foncé", "Blonds", "Roux", "Gris"]

var _main: Main
var _j := {}
var _panel := PanelContainer.new()
var _stage: Wardrobe.Stage
var _pays := UiKit.text("", UiKit.T_BODY, 700)
var _drapeau := TextureRect.new()
var _liste := GridContainer.new()


func _init(main: Main) -> void:
	_main = main
	theme = UiKit.theme()


func _ready() -> void:
	UiKit.full(self)
	_j = Identites.joueur()
	_stage = Wardrobe.Stage.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_stage)
	_panel.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK, 0, Vector2(UiKit.S5, UiKit.S4)))
	_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	add_child(_panel)
	var v := UiKit.vbox(UiKit.S2)
	_panel.add_child(v)
	v.add_child(UiKit.title("Mon skieur", UiKit.T_SCREEN))

	var ligne := UiKit.hbox(UiKit.S4)
	v.add_child(ligne)
	var mot := UiKit.text("Nom", UiKit.T_BODY)
	mot.custom_minimum_size.x = 82
	var retrait := UiKit.margins(18, 0, 0, 0)
	retrait.add_child(mot)
	retrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ligne.add_child(retrait)
	var nom := UiKit.champ("" if _j.nom == "Toi" else _j.nom, "Ton nom", 22)
	nom.text_changed.connect(func(t: String) -> void: _garder("nom", t.strip_edges()))
	ligne.add_child(nom)

	var dossard := UiKit.Dial.new("Dossard", _j.dossard, [], Vector3(1, 99, 1), func(x: float) -> String: return str(int(x)))
	dossard.changed.connect(func(x: float) -> void: _garder("dossard", int(x)))
	v.add_child(dossard)
	var corps := UiKit.Dial.new("Silhouette", _j.silhouette, SkierGear.SILHOUETTES)
	corps.changed.connect(func(x: float) -> void:
		_garder("silhouette", int(x))
		_stage.frame("tenue"))
	v.add_child(corps)
	for t: Array in [["Peau", "peau", SkierGear.PEAUX, TEINTS], ["Cheveux", "cheveux", SkierGear.CHEVEUX, COUPES]]:
		var vue: String = "masque" if t[1] == "peau" else "nuque"
		var n := Nuancier.new(t[0], _j[t[1]], t[2], t[3])
		n.changed.connect(func(x: float) -> void:
			_garder(t[1], int(x))
			_stage.frame(vue))
		n.focus_entered.connect(_stage.frame.bind(vue))
		n.focus_exited.connect(_stage.frame.bind("tenue"))
		v.add_child(n)

	v.add_child(UiKit.rule())
	var ou := UiKit.hbox(UiKit.S3)
	v.add_child(ou)
	_drapeau.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_drapeau.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_drapeau.custom_minimum_size = Vector2(48, 34)
	_drapeau.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bord := UiKit.margins(18, 0, 0, 0)
	bord.add_child(_drapeau)
	ou.add_child(bord)
	_pays.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pays.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pays.clip_text = true
	ou.add_child(_pays)
	var cherche := UiKit.champ("", "Chercher un pays")
	cherche.clear_button_enabled = true
	cherche.text_changed.connect(_filtrer)
	cherche.text_submitted.connect(func(_t: String) -> void:
		for b: Button in _liste.get_children():
			if b.visible:
				b.pressed.emit()
				return)
	ou.add_child(cherche)
	_liste.columns = 2
	_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_liste.add_theme_constant_override("h_separation", UiKit.S1)
	_liste.add_theme_constant_override("v_separation", 0)
	v.add_child(Screens._scroller(_liste))
	for p: Array in Identites.pays():
		var b := UiKit.button(p[1], func() -> void:
			_garder("pays", p[0])
			_ecrire_pays())
		b.icon = Drapeaux.texture(p[0])
		b.add_theme_constant_override("icon_max_width", 32)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.set_meta("nom", Menu._plain(p[1]))
		_liste.add_child(b)
	_ecrire_pays()

	var pied := UiKit.hbox(UiKit.S4)
	v.add_child(pied)
	pied.add_child(UiKit.button("Terminé", _main.back, true))
	var suite: Array[Control] = [nom]
	for c in v.get_children():
		if c is UiKit.Dial:
			suite.append(c)
	suite.append(cherche)
	for i in suite.size() - 1:
		suite[i].focus_neighbor_bottom = suite[i].get_path_to(suite[i + 1])
		suite[i + 1].focus_neighbor_top = suite[i + 1].get_path_to(suite[i])
	resized.connect(_fit)
	_fit()
	_stage.habiller()
	_stage.frame("tenue")
	get_tree().root.disable_3d = true


func _exit_tree() -> void:
	_main.regler_3d()
	Save.store()


func _fit() -> void:
	var w := clampf(size.x * 0.44, 620.0, 760.0)
	_panel.custom_minimum_size.x = w
	_panel.offset_right = w
	_stage.offset_left = w


func _garder(cle: String, valeur: Variant) -> void:
	_j[cle] = valeur
	Save.settings.joueur = _j.duplicate()
	for m: SkierModel in [_stage.model, _main.model]:
		SkierGear.corps(m, Identites.joueur())


func _ecrire_pays() -> void:
	_pays.text = Identites.nom_pays(_j.pays)
	_drapeau.texture = Drapeaux.texture(_j.pays)


func _filtrer(quoi: String) -> void:
	var q := Menu._plain(quoi.strip_edges())
	for b: Button in _liste.get_children():
		b.visible = q == "" or q in str(b.get_meta("nom"))


## Réglette de couleurs : gauche et droite, ou un clic sur la teinte.
class Nuancier extends UiKit.Dial:
	var _teintes: Array = []

	func _init(content: String, start: float, teintes: Array, noms: Array) -> void:
		super(content, start, noms)
		_teintes = teintes

	func _case(i: int) -> Rect2:
		var z := _zone()
		var w := minf(z.size.x / _teintes.size(), 44.0)
		return Rect2(z.end.x - w * (_teintes.size() - i) + 3.0, size.y * 0.5 - 17.0, w - 6.0, 34.0)

	func _gui_input(e: InputEvent) -> void:
		var b := e as InputEventMouseButton
		if b and b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				for i in _teintes.size():
					if _case(i).grow(3.0).has_point(b.position):
						Sfx.play("click")
						put(i)
			accept_event()
		else:
			super(e)

	func _draw() -> void:
		var on := has_focus()
		var encre := UiKit.INK if on else UiKit.SNOW
		if on:
			draw_style_box(UiKit.Sign.new(UiKit.HERE), Rect2(Vector2.ZERO, size))
		var base := size.y * 0.5 + 8.0
		draw_string(UiKit.font(600), Vector2(18, base), label, HORIZONTAL_ALIGNMENT_LEFT, 100.0, UiKit.T_BODY, encre)
		draw_string(UiKit.font(600), Vector2(118, base - 1.0), names[int(value)], HORIZONTAL_ALIGNMENT_LEFT, _zone().position.x - 60.0, UiKit.T_SMALL, UiKit.INK if on else UiKit.SNOW_SOFT)
		for i in _teintes.size():
			var r := _case(i)
			if i == int(value):
				draw_rect(r.grow(4.0), encre)
				draw_rect(r.grow(2.0), UiKit.HERE if on else UiKit.INK)
			draw_rect(r, Color(str(_teintes[i])))
