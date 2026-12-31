class_name VoitureModele
extends Node3D

var corps := Node3D.new()


func _init() -> void:
	add_child(corps)


func contact(_marche: bool) -> void:
	pass


func claque() -> void:
	pass


func ronfler(_regime: float, _gaz: float, _passage: bool) -> void:
	pass


func animer(_e: Dictionary, _delta: float) -> void:
	pass


func assise() -> Dictionary:
	return {"pieds": [Vector3(-0.46, 0.33, -0.62), Vector3(-0.27, 0.33, -0.66)], "pique": 0.0, "bassin": Vector3(-0.36, 0.60, 0.12),
		"buste": -0.22, "penche": 0.0, "regard": 0.0, "mains": [Vector3(-0.53, 0.98, -0.30), Vector3(-0.19, 0.98, -0.30)]}
