class_name Foule
extends Node3D
## Les gens de la station : skieurs de tous niveaux sur les pistes, piétons au village, invités rares.

var solids: Solids
var station: StationData


func setup(data: StationData) -> void:
	station = data


func advance(_delta: float, _focus: Vector3) -> void:
	pass


## Fait venir un skieur précis, qui descend depuis `at` : {nom, tenue, niveau 0..1, style, board}.
## `tenue` a la forme attendue par SkierModel.wear. Rend son nœud (position = ses pieds), ou null.
func invite(_id: String, _fiche: Dictionary, _at: Vector3, _heading: Vector3) -> Node3D:
	return null


func congedie(_id: String) -> void:
	pass