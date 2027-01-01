extends "res://tests/v4_chocs.gd"
## Le stade du concours de sauts ne se traverse pas, et la ligne reste libre.
## godot --headless --fixed-fps 60 --path game res://tests/v4_concours_chocs.tscn -- <station> sauts


func _essais(_a: PackedStringArray) -> void:
	await _tirs(_trouver("sauts"))


## Le couloir d'abord ; puis, pour les tirs, le stade reste sans son concours.
func _monter(e: Dictionary) -> void:
	await super(e)
	var co := main.courses
	var st: Stade = co.concours.stade
	var pris := {}
	for g: Array in [[e.depart, e.cap], [Vector2(e.arrivee.x, e.arrivee.z), e.cap]]:
		for d in range(-5, 26):
			for x in range(-5, 6):
				_toucher(st, g[0] + g[1] * d + (g[1] as Vector2).orthogonal() * x, 0.5, "élan ou sortie", pris)
	var bas := Vector2(e.arrivee.x, e.arrivee.z)
	for i in ceili((e.depart as Vector2).distance_to(bas)):
		for x in range(-5, 6):
			_toucher(st, (e.depart as Vector2).move_toward(bas, i) + (e.cap as Vector2).orthogonal() * x, 0.5, "ligne", pris)
	check(pris.is_empty(), "ligne, élan et sortie libres %s" % str(pris))
	co.concours.stade = null
	co.arreter()
	co.stade = st
	co._reste = 1e9
	co._bas = main.skier.pos
