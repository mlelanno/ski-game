class_name Trafic
extends Node3D
## Routes réelles (OpenStreetMap) et voitures.

var solids: Solids
var station: StationData


func setup(data: StationData) -> void:
	station = data


func advance(_delta: float, _focus: Vector3) -> void:
	pass