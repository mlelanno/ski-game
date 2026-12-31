class_name Chargement
extends Control
## Écran de chargement : la fiche de la station sous son plan, où les pistes se tracent avec l'avancement réel.
## Il reste jusqu'à ce que le monde soit complet et affiché sans à-coup (Main.loaded).

const CONSEILS := [
	"En poudreuse, reste centré sur tes skis et laisse les spatules flotter, légères.",
	"Regarde toujours où tu veux aller : le corps suit les yeux.",
	"Le skieur en aval est prioritaire : c'est à celui qui arrive par le haut de l'éviter.",
	"Genoux et chevilles souples : ce sont tes amortisseurs.",
	"Sur la glace, pas de gestes brusques. Attends que la carre morde.",
	"Pour freiner fort, mets les skis en travers et garde le buste face à la pente.",
	"Le virage finit ta vitesse : plus tu le prolonges, plus tu ralentis.",
	"Mains devant et visibles : l'équilibre vient tout seul.",
	"À l'approche d'une bosse, plie les jambes pour l'absorber.",
	"À la réception d'un saut, atterris dans la pente et amortis avec les jambes.",
	"Au soleil, la neige du matin est dure. Elle ramollit au fil des heures.",
	"Au printemps, le bon moment, c'est quand la surface vient juste de ramollir.",
	"Dans le brouillard, longe les piquets de la piste : ils donnent la distance.",
	"Les piquets orange plus hauts marquent le bord droit de la piste, en France.",
	"Vert, bleu, rouge, noir : en France, la difficulté monte dans cet ordre.",
	"En hors-piste, sortez à plusieurs, avec DVA, pelle et sonde, et sachez vous en servir.",
	"Le risque d'avalanche va de 1 à 5. À 3, il est déjà marqué.",
	"Après une chute de neige avec du vent, méfie-toi des pentes chargées.",
	"La plupart des plaques partent dans des pentes de plus de 30 degrés.",
	"Un seul skieur à la fois dans une pente douteuse, les autres en lieu sûr.",
	"Pour t'arrêter, choisis le bord de la piste et un endroit bien visible d'en haut.",
	"Sur le plat, garde ta vitesse : skis à plat et position ramassée.",
	"Un ski large flotte mieux. Un ski étroit change de carre plus vite.",
	"Plus le rayon est court, plus le ski aime les petits virages.",
	"En snowboard, regarde par-dessus l'épaule avant : la planche tournera.",
	"À la montée, les peaux tiennent mieux si le talon appuie bien sur la neige.",
	"Au téléski, laisse-toi tirer debout, sans t'asseoir sur la perche.",
	"Lève la barre du télésiège au panneau, spatules hautes à l'arrivée.",
	"Le froid gagne avec l'altitude : environ 6 degrés de moins tous les 1 000 mètres.",
	"Fatigué, on tombe plus. La dernière descente n'est jamais obligatoire.",
	"En carving, incline les skis et laisse-les tailler la courbe, sans déraper.",
	"Entre deux arbres, regarde l'espace libre, jamais le tronc.",
]

signal annule

var _nom := UiKit.title("", 76)
var _lieu := UiKit.soft("", UiKit.T_BODY)
var _drapeaux := UiKit.hbox(UiKit.S1)
var _faits := HFlowContainer.new()
var _degres := UiKit.figure("", "", 46)
var _conseil := UiKit.wrapped("", UiKit.T_STRONG, UiKit.SNOW)
var _etape := UiKit.text("", UiKit.T_BODY)
var _part := UiKit.text("", UiKit.T_BODY, 700)
var _barre := Control.new()
var _bas := PanelContainer.new()
var _station := ""
var _vu := 0.0
var _tour := 0.0

static var _dernier := -1


func _ready() -> void:
	theme = UiKit.theme()
	UiKit.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bas.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK, 0, Vector2(UiKit.S6, UiKit.S5)))
	_bas.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bas.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_bas)
	var v := UiKit.vbox(UiKit.S4)
	_bas.add_child(v)
	var haut := UiKit.hbox(UiKit.S6)
	v.add_child(haut)
	var gauche := UiKit.vbox(UiKit.S1)
	gauche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	haut.add_child(gauche)
	_nom.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gauche.add_child(_nom)
	var ou := UiKit.hbox(UiKit.S2)
	ou.add_child(_drapeaux)
	ou.add_child(_lieu)
	gauche.add_child(ou)
	_faits.add_theme_constant_override("h_separation", UiKit.S5)
	gauche.add_child(_faits)
	var droite := UiKit.vbox(UiKit.S1)
	droite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	haut.add_child(droite)
	droite.add_child(UiKit.soft("Conseil"))
	_conseil.custom_minimum_size.y = 78
	droite.add_child(_conseil)
	_barre.custom_minimum_size.y = 8
	_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barre.draw.connect(func() -> void:
		_barre.draw_rect(Rect2(0, 0, _barre.size.x, 8), UiKit.WELL)
		_barre.draw_rect(Rect2(0, 0, _barre.size.x * _vu, 8), UiKit.HERE))
	v.add_child(_barre)
	var bas := UiKit.hbox(UiKit.S4)
	v.add_child(bas)
	_part.custom_minimum_size.x = 64
	_etape.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_part.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bas.add_child(_part)
	bas.add_child(_etape)
	bas.add_child(UiKit.spacer())
	bas.add_child(UiKit.button("Annuler", func() -> void: annule.emit()))


func hauteur() -> float:
	return _bas.size.y


func montrer(id: String) -> void:
	visible = true
	_station = id
	_vu = 0.0
	_tour = 9.0
	var h := PlanData.brief(id)
	_nom.text = h.name
	_lieu.text = "%s, %s" % [h.region, Langue.t(h.country)]
	for c in _drapeaux.get_children() + _faits.get_children():
		c.get_parent().remove_child(c)
		c.queue_free()
	for c in Drapeaux.station(id, h.country):
		_drapeaux.add_child(Drapeaux.image(c, 24))
	var f := PlanData.facts(id)
	for x: Array in [[UiKit.metres(f.low), "au plus bas"], [UiKit.metres(f.top), "au plus haut"], [UiKit.length_text(float(f.km) * 1000.0), "de pistes"]]:
		_faits.add_child(UiKit.figure(x[0], x[1], 46))
	_degres = UiKit.figure("", "", 46)
	_degres.visible = false
	_faits.add_child(_degres)
	_nouveau_conseil()
	(_bas.find_children("*", "Button", true, false)[0] as Button).grab_focus()


## `releve` : ce que dit MeteoReelle, vide sans connexion.
func suivre(part: float, etape: String, releve: Dictionary, delta: float) -> void:
	_vu = maxf(_vu, move_toward(_vu, part, delta / UiKit.time(0.8)))
	_part.text = "%d\u00a0%%" % floori(_vu * 100.0)
	_etape.text = etape
	_barre.queue_redraw()
	if not releve.is_empty() and not _degres.visible:
		(_degres.get_child(0) as Label).text = "%d\u00a0°C" % roundi(releve.degres)
		(_degres.get_child(1) as Label).text = "là-bas en ce moment"
		_degres.visible = true
	_tour -= delta
	if _tour <= 0.0:
		_tour = 9.0
		_nouveau_conseil()


func _nouveau_conseil() -> void:
	var i := randi() % CONSEILS.size()
	if i == _dernier:
		i = (i + 1) % CONSEILS.size()
	_dernier = i
	_conseil.text = CONSEILS[i]
