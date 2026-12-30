class_name Texte3D
## Règle un Label3D ou un Sprite3D sans danger depuis le fil de chargement. Chacun de leurs réglages
## demande au fil principal de redessiner : fait pendant la construction, les deux fils écrivent
## dans le même objet et la mémoire se corrompt. Hors du fil principal, on attend l'entrée en scène.

static func regler(l: GeometryInstance3D, champs: Dictionary) -> void:
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		_poser(l, champs)
	else:
		l.tree_entered.connect(_poser.bind(l, champs), CONNECT_ONE_SHOT)


static func _poser(l: GeometryInstance3D, champs: Dictionary) -> void:
	for c: StringName in champs:
		l.set(c, champs[c])
