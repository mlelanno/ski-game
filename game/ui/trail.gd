class_name Trail
extends RefCounted
## La trace du joueur dans une station : elle reste sur le plan d'une journée à l'autre.
## Rangée dans la sauvegarde en suites de x, z entiers.

const STEP := 12.0
const JUMP := 70.0          ## au-delà, c'est un trajet instantané : nouvelle ligne
const LIMIT := 6000         ## points gardés par station, les plus vieux s'effacent

static var _open := false


static func lines(station: String) -> Array:
	if not Save.progress.has(station):
		Save.progress[station] = {}
	if not (Save.progress[station] as Dictionary).has("traces"):
		Save.progress[station]["traces"] = []
	return Save.progress[station]["traces"]


static func cut() -> void:
	_open = false


static func add(station: String, p: Vector3) -> void:
	var all := lines(station)
	if _open and not all.is_empty():
		var last: Array = all[-1]
		var d := Vector2(last[-2], last[-1]).distance_to(Vector2(p.x, p.z))
		if d < STEP:
			return
		if d < JUMP:
			last.append(roundi(p.x))
			last.append(roundi(p.z))
			_trim(all)
			return
	_open = true
	if not all.is_empty() and (all[-1] as Array).size() < 4:
		all.pop_back()
	all.append([roundi(p.x), roundi(p.z)])


static func _trim(all: Array) -> void:
	if (all[-1] as Array).size() % 200 != 0:
		return
	var total := 0
	for l: Array in all:
		total += l.size() / 2
	while total > LIMIT and all.size() > 1:
		total -= (all.pop_front() as Array).size() / 2


## Lignes posées sur le relief, prêtes à dessiner.
static func on_relief(data: PlanData) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	for l: Array in lines(data.id):
		var p := PackedVector3Array()
		for i in range(0, l.size() - 1, 2):
			p.append(Vector3(l[i], data.height(l[i], l[i + 1]) + 4.0, l[i + 1]))
		if p.size() > 1:
			out.append(p)
	return out
