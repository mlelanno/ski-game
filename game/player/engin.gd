class_name Engin
extends Node3D
## Ce que le joueur conduit à la place de ses skis : motoneige, parapente.
## Tant que `skier.engin` est posé, c'est lui qui déplace le skieur ; caméra, son, carte et carnet
## continuent de lire skier.pos, vel, yaw, airborne.

var nom := ""


## Un pas de 1/120 s : met à jour s.pos, s.vel, s.yaw, s.normal, s.airborne.
func tick(_s: Skier, _dt: float, _c: Skier.Controls) -> void:
	pass


## Place l'engin et le corps du joueur, une fois par image.
func pose(_s: Skier, _model: SkierModel, _c: Skier.Controls, _delta: float) -> void:
	pass