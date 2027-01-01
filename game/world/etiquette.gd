class_name Etiquette
extends Node3D
## Drapeau, nom et âge du skieur ou du piéton près de qui le joueur s'arrête. Une seule à la fois.

const PRES := 8.0            ## m
const ATTENTE := 0.6         ## s à l'arrêt avant qu'elle vienne
const TAILLE := 0.00046      ## d'un pixel de lettre, à taille constante à l'écran

var qui: Pnj
var _arret := 0.0
var _vue := 0.0
var _nom := Label3D.new()
var _drapeau := Sprite3D.new()


func _init() -> void:
	Texte3D.regler(_nom, {
		font = UiKit.font(700), font_size = 64, outline_size = 18, outline_modulate = Color(UiKit.INK, 0.85),
		modulate = UiKit.SNOW, pixel_size = TAILLE, fixed_size = true, billboard = BaseMaterial3D.BILLBOARD_ENABLED,
	})
	Texte3D.regler(_drapeau, {fixed_size = true, billboard = BaseMaterial3D.BILLBOARD_ENABLED})
	add_child(_nom)
	add_child(_drapeau)
	visible = false


func suivre(delta: float, gens: Array, joueur: Vector3, allure: float, vue: Transform3D) -> void:
	_arret = _arret + delta if allure < 0.7 else 0.0
	var elu: Pnj = null
	if _arret > ATTENTE:
		var mieux := PRES
		for p: Pnj in gens:
			var d := p.s.view_pos.distance_to(joueur) - (2.0 if p == qui else 0.0)
			if d < mieux and not p.assis and p.s.fall_timer <= 0.0 and (vue.affine_inverse() * p.s.view_pos).z < -1.0:
				mieux = d
				elu = p
	if elu and elu != qui and _vue <= 0.0:
		_ecrire(elu)
	_vue = move_toward(_vue, 1.0 if elu and elu == qui else 0.0, delta * 5.0)
	visible = _vue > 0.0
	if not visible:
		qui = null
		return
	_nom.modulate.a = _vue
	_nom.outline_modulate.a = 0.85 * _vue
	_drapeau.modulate.a = _vue
	position = qui.s.view_pos + Vector3(0, 2.12 * qui.taille, 0)


func _ecrire(p: Pnj) -> void:
	qui = p
	var i := p.identite()
	_nom.text = Langue.t("%s, %d ans", [i.nom, i.age])
	var t := Drapeaux.texture(i.pays)
	_drapeau.texture = t
	var large := _nom.font.get_string_size(_nom.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	if t == null:
		_nom.offset.x = 0.0
		return
	var f := 46.0 / t.get_height()          # hauteur du drapeau, en pixels de lettre
	var l := t.get_width() * f + 18.0
	_drapeau.pixel_size = TAILLE * f
	_drapeau.offset.x = -(large + 18.0) * 0.5 / f
	_nom.offset.x = l * 0.5
