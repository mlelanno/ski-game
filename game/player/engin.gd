class_name Engin
extends Node3D
## Ce que le joueur conduit à la place de ses skis : motoneige, parapente.
## Tant que `skier.engin` est posé, c'est lui qui déplace le skieur ; caméra, son, carte et carnet
## continuent de lire skier.pos, vel, yaw, airborne.

var nom := ""
var camera := Vector2.ZERO   ## recul et hauteur ajoutés à la caméra (m)
var gaz := 0.0               ## commandes filtrées : une touche du clavier est tout ou rien
var frein := 0.0
var barre := 0.0


## Une touche enfoncée monte en `temps` secondes et redescend un peu plus vite ; au stick, on suit la main.
static func doux(ici: float, but: float, temps: float, dt: float) -> float:
	var retour := absf(but) < absf(ici) or but * ici < 0.0
	return move_toward(ici, but, dt / temps * (1.4 if retour else 1.0))


## Barre : départ doux pour qu'un appui bref ne fasse qu'une petite correction, retour amorti au centre.
func _braquer(but: float, temps: float, dt: float) -> void:
	_main = doux(_main, but, temps, dt)
	barre = lerpf(barre, _main * (0.45 + 0.55 * absf(_main)), 1.0 - exp(-14.0 * dt))


var _main := 0.0


## Mains au repos.
func lacher() -> void:
	gaz = 0.0
	frein = 0.0
	barre = 0.0
	_main = 0.0


## Un pas de 1/120 s : met à jour s.pos, s.vel, s.yaw, s.normal, s.airborne.
func tick(_s: Skier, _dt: float, _c: Skier.Controls) -> void:
	pass


## Garde-t-il la main pendant une chute ? Oui sous une voile, encore en l'air.
func tient(_s: Skier) -> bool:
	return false


## Place l'engin et le corps du joueur, une fois par image.
func pose(_s: Skier, _model: SkierModel, _c: Skier.Controls, _delta: float) -> void:
	pass


## Appelé par Sfx.follow : niveaux et hauteurs des boucles de l'engin.
func sons(_s: Skier) -> void:
	pass


## Pièce de assets/models/engins : les modèles ont l'avant vers +z.
static func piece(nom_: StringName, parent: Node3D, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = Modeles.mesh(nom_)
	n.material_override = mat
	parent.add_child(n)
	return n


## Marque écrite en lettres, sans logo.
static func marque(texte: String, parent: Node3D, ou: Transform3D, haut: float, couleur: Color) -> void:
	var t := Label3D.new()
	t.text = texte
	t.font = UiKit.font(800)
	t.font_size = 96
	t.pixel_size = haut / 70.0
	t.modulate = couleur
	t.outline_size = 0
	t.shaded = true
	t.double_sided = false
	t.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	t.transform = ou
	t.visibility_range_end = 60.0
	parent.add_child(t)
