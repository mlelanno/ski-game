class_name Eclairage
extends Node3D
## Lumières de la nuit : lampadaires, pistes éclairées, gares, lampe frontale du joueur.

var station: StationData
var frontale := false


func setup(data: StationData) -> void:
	station = data


func advance(_delta: float, _focus: Vector3, _sky: SkyCycle) -> void:
	pass

## Vrai quand des pistes sont éclairées et ouvertes ce soir.
func ouvert() -> bool:
	return false
