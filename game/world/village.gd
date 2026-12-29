class_name Village
extends Node3D
## Bâtiments d'OpenStreetMap. De loin, une silhouette par volume, en grands lots ;
## de près, les modules détaillés des quartiers voisins, composés en tâche de fond.

const QUARTIER := 64.0      ## côté d'un lot de détails
const LOIN := 512.0        ## côté d'un lot de silhouettes
const FIN := 52.0           ## en deçà, tous les détails ; distances mesurées au centre du bâtiment
const PORTEE := 150.0       ## au-delà, la silhouette ; entre les deux, les modules allégés
## Pièces qui portent ombre de près ; murs, toits et cheminées passent par les silhouettes.
const PORTENT := ["_balcon", "lucarne", "_porte", "hall", "vitrine", "zer_pilotis"]
const BOUFFEES := 7

var _station: StationData
var _cells := {}      ## Vector2i(64 m) -> bâtiments, pour les collisions
var _quartiers := {}  ## Vector2i(64 m) -> bâtiments
var _montes := {}     ## Vector3i(quartier, niveau) -> Node3D
var _taches := {}     ## Vector3i -> {id, lot}
var _archi: Architecture
var _pres: ShaderMaterial
var _moyen: ShaderMaterial
var _loin: ShaderMaterial
var _ici := Vector2.INF


func setup(data: StationData) -> void:
	_station = data
	_archi = Architecture.new(data)
	var g := Architecture.gammes(data.id)
	_pres = Modeles.matiere(g[0], g[1], Vector2(-1.0, FIN))
	_moyen = Modeles.matiere(g[0], g[1], Vector2(FIN, PORTEE))
	_loin = Modeles.matiere(g[0], g[1], Vector2(PORTEE, 1e9))
	var ombre := Modeles.matiere(g[0], g[1])
	ombre.set_shader_parameter("enfonce", 0.35)  # sous la neige réelle, sinon le toit s'ombre lui-même
	for m: ShaderMaterial in [_pres, _moyen, _loin]:
		m.set_shader_parameter("sky_col", Palette.station(data.id).haze)
	var lots := {}
	var quais := _quais(data)
	for b: Array in data.doc.buildings:
		var p := Vector2(b[0], b[1])
		if quais.any(func(q: Vector2) -> bool: return _contient(b, q)):
			continue  # gare de remontée, sculptée par LiftSystem
		_ranger(_cells, Vector2i((p / 64.0).floor()), b)
		_ranger(_quartiers, Vector2i((p / QUARTIER).floor()), b)
		var c := Vector2i((p / LOIN).floor())
		if not lots.has(c):
			lots[c] = Modeles.Lot.new()
		_archi.construire(lots[c], b, 0)
	for lot: Modeles.Lot in lots.values():
		var node := Node3D.new()
		add_child(node)
		lot.noeuds(node, _loin, 40.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		lot.noeuds(node, ombre, 40.0, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		for n: GeometryInstance3D in node.get_children():
			n.visibility_range_end = 7000.0
	_fumees()


## Points occupés par les gares : le bout du câble et l'axe de la halle.
func _quais(data: StationData) -> Array[Vector2]:
	var r: Array[Vector2] = []
	for l: Dictionary in data.doc.lifts:
		if l.kind in ["tapis", "teleski"]:
			continue
		var pts: Array = l.points
		for bout: Array in [[pts[0], pts[1]], [pts[-1], pts[-2]]]:
			var p := Vector2(bout[0][0], bout[0][2])
			var f := (Vector2(bout[1][0], bout[1][2]) - p).normalized()
			r.append_array([p, p + f * 7.0, p - f * 4.0])
	return r


func _contient(b: Array, q: Vector2) -> bool:
	var e := (q - Vector2(b[0], b[1])).rotated(-float(b[4]))
	return absf(e.x) < float(b[2]) * 0.5 + 1.0 and absf(e.y) < float(b[3]) * 0.5 + 1.0 and float(b[2]) * float(b[3]) < 2500.0


func _ranger(d: Dictionary, c: Vector2i, b: Array) -> void:
	if not d.has(c):
		d[c] = []
	d[c].append(b)


func _fumees() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = _archi.fumees.size() * BOUFFEES
	for i in mm.instance_count:
		var f := _archi.fumees[i / BOUFFEES]
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(f.x, f.y, f.z)))
		mm.set_instance_custom_data(i, Color(f.w, float(i % BOUFFEES) / BOUFFEES, 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/fumee.gdshader")
	mat.set_shader_parameter("col", Palette.SNOW_HALF)
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin = 30.0
	add_child(n)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _pres == null:
		return
	var p := cam.global_position
	for m: ShaderMaterial in [_pres, _moyen, _loin]:
		m.set_shader_parameter("cam_pos", p)
	var ici := Vector2(p.x, p.z)
	var saut := ici.distance_to(_ici) > 60.0  # arrivée ailleurs : tout doit être là dès la première image
	_ici = ici
	var c0 := Vector2i((ici / QUARTIER).floor())
	for i in range(-4, 5):
		for j in range(-4, 5):
			var c := c0 + Vector2i(i, j)
			if not _quartiers.has(c):
				continue
			for niveau in [2, 1]:
				var cle := Vector3i(c.x, c.y, niveau)
				if (saut or _taches.size() < 6) and not _montes.has(cle) and not _taches.has(cle) and _ecart(c, ici) < (FIN if niveau == 2 else PORTEE) + 70.0:
					var lot := Modeles.Lot.new()
					_taches[cle] = {"lot": lot, "id": WorkerThreadPool.add_task(_composer.bind(cle, lot))}
	for cle: Vector3i in _taches.keys():
		if saut or WorkerThreadPool.is_task_completed(_taches[cle].id):
			WorkerThreadPool.wait_for_task_completion(_taches[cle].id)
			var node := Node3D.new()
			(_taches[cle].lot as Modeles.Lot).noeuds(node, _pres if cle.z == 2 else _moyen, 14.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, PORTENT if cle.z == 2 else [])
			add_child(node)
			_montes[cle] = node
			_taches.erase(cle)
			if not saut:
				break  # un quartier par image
	for cle: Vector3i in _montes.keys():
		var d := _ecart(Vector2i(cle.x, cle.y), ici)
		var portee := FIN if cle.z == 2 else PORTEE
		_montes[cle].visible = d < portee
		if d > portee + 150.0:
			_montes[cle].queue_free()
			_montes.erase(cle)


## En tâche de fond : des données seulement, jamais d'objet graphique (sinon attente croisée avec le fil principal).
func _composer(cle: Vector3i, lot: Modeles.Lot) -> void:
	for b: Array in _quartiers[Vector2i(cle.x, cle.y)]:
		_archi.construire(lot, b, cle.z)


## Distance d'un point au carré d'un quartier.
func _ecart(c: Vector2i, p: Vector2) -> float:
	var d := (p - (Vector2(c) + Vector2(0.5, 0.5)) * QUARTIER).abs() - Vector2(QUARTIER, QUARTIER) * 0.5
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length()


func _exit_tree() -> void:
	for t: Dictionary in _taches.values():
		WorkerThreadPool.wait_for_task_completion(t.id)
	_taches.clear()


## Engins et abris posés par Props : mêmes collisions que les murs.
func add_solids(liste: Array) -> void:
	for b: Array in liste:
		_ranger(_cells, Vector2i((Vector2(b[0], b[1]) / 64.0).floor()), b)


## Pousse un point hors des murs. Renvoie Vector3.ZERO si aucun contact.
func push_out(p: Vector3, radius := 0.6) -> Vector3:
	var c := Vector2i(floori(p.x / 64.0), floori(p.z / 64.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for b: Array in _cells.get(c + Vector2i(i, j), []):
				var dx := p.x - float(b[0])
				var dz := p.z - float(b[1])
				var ca := cos(float(b[4]))
				var sa := sin(float(b[4]))
				var lx := dx * ca + dz * sa
				var lz := -dx * sa + dz * ca
				var ox := float(b[2]) * 0.5 + radius - absf(lx)
				var oz := float(b[3]) * 0.5 + radius - absf(lz)
				if ox > 0.0 and oz > 0.0:
					var out := Vector2(ox * signf(lx), 0.0) if ox < oz else Vector2(0.0, oz * signf(lz))
					return Vector3(out.x * ca - out.y * sa, 0, out.x * sa + out.y * ca)
	return Vector3.ZERO


## Vrai si le point est dans un bâtiment (toit compris).
func blocks(p: Vector3, radius: float) -> bool:
	if push_out(p, radius) == Vector3.ZERO:
		return false
	var c := Vector2i(floori(p.x / 64.0), floori(p.z / 64.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for b: Array in _cells.get(c + Vector2i(i, j), []):
				if Vector2(p.x - float(b[0]), p.z - float(b[1])).length() < (float(b[2]) + float(b[3])) * 0.5 + radius \
						and p.y < _station.height_at(b[0], b[1]) + minf(b[5], 34.0) + 6.0:
					return true
	return false
