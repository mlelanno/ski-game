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
const PASSAGE := 3.0        ## place laissée de chaque côté de l'axe d'une piste

var solids: Solids   ## volumes durs de la station, fournis par World

var _station: StationData
var _cells := {}      ## Vector2i(64 m) -> bâtiments, pour les collisions
var _quartiers := {}  ## Vector2i(64 m) -> bâtiments
var _debord := {}     ## Vector2i(64 m) -> distance dont un bâtiment dépasse de son quartier
var _montes := {}     ## Vector3i(quartier, niveau) -> Node3D
var _taches := {}     ## Vector3i -> {id, lot}
var _archi: Architecture
var _pres: ShaderMaterial
var _moyen: ShaderMaterial
var _loin: ShaderMaterial
var _ici := Vector2.INF


func setup(data: StationData) -> void:
	_station = data
	var gares := []  # sculptées par LiftSystem : elles restent dans la liste, sans maison
	var poses := _degager(data.doc, Lift.quais(data.doc), gares)
	poses = _demeler(poses)
	data.doc.buildings = gares + poses
	var auberges := _auberges(data.doc.poi, poses)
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
	for b: Array in poses:
		var p := Vector2(b[0], b[1])
		_ranger(_cells, Vector2i((p / 64.0).floor()), b)
		var q := Vector2i((p / QUARTIER).floor())
		_ranger(_quartiers, q, b)
		var bord := _ecart_interieur(q, p)
		_debord[q] = maxf(_debord.get(q, 0.0), Vector2(b[2], b[3]).length() * 0.5 - bord)
	_archi.cases = _cells.duplicate(true)  # figé : lu par les tâches de fond
	_durcir(poses)
	for b: Array in poses:
		var c := Vector2i((Vector2(b[0], b[1]) / LOIN).floor())
		_ranger(lots, c, b)
	var cles := lots.keys()
	var silhouettes: Array[Modeles.Lot] = []
	for c: Vector2i in cles:
		silhouettes.append(Modeles.Lot.new())
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(i: int) -> void:
		for b: Array in lots[cles[i]]:
			_archi.construire(silhouettes[i], b, 0), cles.size()))
	for lot: Modeles.Lot in silhouettes:
		var node := Node3D.new()
		add_child(node)
		lot.noeuds(node, _loin, 40.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		lot.noeuds(node, ombre, 40.0, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		for n: GeometryInstance3D in node.get_children():
			n.visibility_range_end = 7000.0
	_fumees()
	for a: Array in auberges:
		_enseigne(a[0], a[1])


## Bâtiment de chaque auberge nommée, marqué pour que sa cheminée fume : [bâtiment, nom].
func _auberges(lieux: Array, poses: Array) -> Array:
	var r := []
	for p: Dictionary in lieux:
		if p.kind != "restaurant" or not String(p.name).containsn("auberge"):
			continue
		var mieux := []
		var pres := 14.0
		for b: Array in poses:
			var d := Vector2(b[0], b[1]).distance_to(Vector2(p.x, p.z))
			if d < pres and float(b[2]) * float(b[3]) > 60.0:
				pres = d
				mieux = b
		if not mieux.is_empty() and mieux.size() < 8:
			mieux.append(true)
			for b: Array in poses:  # une ferme et sa grange : un seul étage
				if Vector2(b[0], b[1]).distance_to(Vector2(mieux[0], mieux[1])) < 32.0:
					b[5] = minf(b[5], 6.8)
			r.append([mieux, p.name])
	return r


## Grande planche peinte au nom de l'auberge, sur la façade la plus au sud.
func _enseigne(b: Array, nom: String) -> void:
	var v: Dictionary = _archi.fiche(b).volumes[0]
	var face := Transform3D()
	for k in 4:
		var tour := Basis(Vector3.UP, k * PI / 2)
		var f: Transform3D = v.xf * Transform3D(tour, tour * Vector3(0, 0, (v.w if k % 2 == 0 else v.l) * 0.5))
		if k == 0 or f.basis.z.z > face.basis.z.z:
			face = f
	var kit := MeshKit.new()
	var large := 6.4
	kit.at(Vector3.ZERO, Vector3(large, 0.95, 0.1), Palette.WOOD_NEW)
	kit.at(Vector3(0, 0, 0.06), Vector3(large - 0.24, 0.71, 0.04), Palette.WOOD_OLD)
	var n := MeshKit.instance(kit.mesh())
	n.transform = face * Transform3D(Basis(), Vector3(0, Architecture.ETAGE + 0.05, 0.42))
	n.visibility_range_end = 400.0
	add_child(n)
	var t := Label3D.new()
	var font := UiKit.font(900)
	var place := font.get_string_size(nom, HORIZONTAL_ALIGNMENT_CENTER, -1, 64)
	Texte3D.regler(t, {text = nom, font = font, font_size = 64, outline_size = 0, modulate = Palette.PAPER, double_sided = false, shaded = true,
		pixel_size = minf(0.62 / place.y, (large - 0.5) / place.x), texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC})
	t.position.z = 0.09
	n.add_child(t)


## Inscrit chaque volume visible (murs, toits, balcons, perrons, annexes, clochers) dans le registre commun.
func _durcir(poses: Array) -> void:
	Modeles.mesh(&"corps")  # chargé avant les tâches
	if solids == null:
		return
	var parts := []
	var lots := ceili(poses.size() / 64.0)
	for i in lots:
		parts.append([])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(i: int) -> void:
		for j in range(i * 64, mini((i + 1) * 64, poses.size())):
			_archi.construire(null, poses[j], 2, parts[i]), lots))
	for part: Array in parts:
		for d: Array in part:
			solids.add_box(d[0], d[1], d[2], d[3], d[4], d[5], d[6], d[7])


## Les emprises sont des rectangles autour des vrais contours : quand l'axe d'une piste en traverse un,
## la piste a raison et le bâtiment s'arrête au bord du passage.
func _degager(doc: Dictionary, quais: Dictionary, gares: Array) -> Array:
	var axes := {}  # case de 64 m -> points de piste, tous les 2 m
	for p: Dictionary in doc.pistes:
		for l: Array in p.lines:
			for i in l.size() - 1:
				var a := Vector2(l[i][0], l[i][1])
				var b := Vector2(l[i + 1][0], l[i + 1][1])
				var n := ceili(a.distance_to(b) / 2.0)
				for k in n + 1:
					var q := a.lerp(b, float(k) / maxi(n, 1))
					_ranger(axes, Vector2i((q / 64.0).floor()), q)
	var r := []
	for b: Array in doc.buildings:
		if Lift.couvre(quais, b):
			gares.append(b)
			continue
		for m: Array in _tailler(b, axes, 2):
			(gares if not is_same(m, b) and Lift.couvre(quais, m) else r).append(m)
	return r


## Les rectangles autour de deux contours voisins se recouvrent parfois : le plus petit bâtiment s'arrête au mur du plus
## grand, ou disparaît s'il est presque tout entier dedans. Une église n'est jamais coupée.
func _demeler(liste: Array) -> Array:
	var suite := liste.duplicate()
	var poids := func(b: Array) -> float: return float(b[2]) * float(b[3]) + (1e7 if b.size() > 6 and int(b[6]) == 4 else 0.0)
	suite.sort_custom(func(a: Array, b: Array) -> bool: return poids.call(a) > poids.call(b))
	var cases := {}
	var r := []
	for b: Array in suite:
		var morceaux := [b]
		for essai in 6:
			var net := true
			var apres := []
			for m: Array in morceaux:
				var a := _genant(cases, m)
				if a.is_empty():
					apres.append(m)
				else:
					net = false
					apres.append_array(_rogner(m, a))
			morceaux = apres
			if net:
				break
		for m: Array in morceaux:
			if float(m[2]) * float(m[3]) < float(b[2]) * float(b[3]) * 0.25 and morceaux.size() == 1:
				continue  # reste d'un doublon
			r.append(m)
			_ranger(cases, Vector2i((Vector2(m[0], m[1]) / 64.0).floor()), m)
	return r


static func _contour(b: Array, retrait := 0.0) -> PackedVector2Array:
	var d := Vector2(b[2], b[3]) * 0.5 - Vector2(retrait, retrait)
	var r := PackedVector2Array()
	for s: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		r.append(Vector2(b[0], b[1]) + (d * s).rotated(b[4]))
	return r


## Premier bâtiment déjà placé que celui-ci traverse de plus de 8 cm.
static func _genant(cases: Dictionary, b: Array) -> Array:
	var p := Vector2(b[0], b[1])
	var c := Vector2i((p / 64.0).floor())
	var d := Vector2(b[2], b[3]).length() * 0.5
	for i in range(-3, 4):
		for j in range(-3, 4):
			for a: Array in cases.get(c + Vector2i(i, j), []):
				if p.distance_to(Vector2(a[0], a[1])) < d + Vector2(a[2], a[3]).length() * 0.5 \
						and not Geometry2D.intersect_polygons(_contour(b, 0.04), _contour(a, 0.04)).is_empty():
					return a
	return []


## Morceaux de `b` de part et d'autre de `a`, selon la coupe qui en laisse le plus.
static func _rogner(b: Array, a: Array) -> Array:
	var bas := Vector2.INF
	var haut := -Vector2.INF
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(_contour(b), _contour(a)):
		for q in poly:
			var v := (q - Vector2(b[0], b[1])).rotated(-float(b[4]))
			bas = bas.min(v)
			haut = haut.max(v)
	return _couper(b, bas, haut)


## Garde les morceaux du bâtiment situés de part et d'autre du passage, selon la coupe qui en laisse le plus.
func _tailler(b: Array, axes: Dictionary, reste: int) -> Array:
	var demi := Vector2(b[2], b[3]) * 0.5
	var bas := Vector2.INF
	var haut := -Vector2.INF
	var c := Vector2i(floori(float(b[0]) / 64.0), floori(float(b[1]) / 64.0))
	var tour := ceili((demi.length() + PASSAGE) / 64.0)
	for i in range(-tour, tour + 1):
		for j in range(-tour, tour + 1):
			for q: Vector2 in axes.get(c + Vector2i(i, j), []):
				var v := (q - Vector2(b[0], b[1])).rotated(-float(b[4]))
				if absf(v.x) < demi.x + PASSAGE and absf(v.y) < demi.y + PASSAGE:
					bas = bas.min(v)
					haut = haut.max(v)
	if bas == Vector2.INF:
		return [b]
	var mieux := _couper(b, bas - Vector2(PASSAGE, PASSAGE), haut + Vector2(PASSAGE, PASSAGE))
	if mieux.is_empty() and reste > 0 and maxf(demi.x, demi.y) > 8.0:
		# Traversée en biais : on coupe en deux dans la longueur et chaque moitié s'adapte.
		var axe := 0 if demi.x > demi.y else 1
		for s: float in [-0.5, 0.5]:
			var d := Vector2.ZERO
			d[axe] = demi[axe] * s
			d = d.rotated(b[4])
			var m := b.duplicate()
			m[0] = float(b[0]) + d.x
			m[1] = float(b[1]) + d.y
			m[2 + axe] = demi[axe]
			mieux.append_array(_tailler(m, axes, reste - 1))
	return mieux


## Ce qui reste de `b` hors de la bande [bas, haut] de son repère, selon l'axe qui en laisse le plus.
static func _couper(b: Array, bas: Vector2, haut: Vector2) -> Array:
	var demi := Vector2(b[2], b[3]) * 0.5
	var mieux := []
	var aire := 0.0
	for axe in 2:
		var morceaux := []
		var garde := 0.0
		for bout: Vector2 in [Vector2(-demi[axe], bas[axe]), Vector2(haut[axe], demi[axe])]:
			if bout.y - bout.x < 4.0:
				continue
			var d := Vector2.ZERO
			d[axe] = (bout.x + bout.y) * 0.5
			d = d.rotated(b[4])
			var m := b.duplicate()
			m[0] = float(b[0]) + d.x
			m[1] = float(b[1]) + d.y
			m[2 + axe] = bout.y - bout.x
			morceaux.append(m)
			garde += bout.y - bout.x
		garde /= demi[axe] * 2.0
		if garde > aire:
			aire = garde
			mieux = morceaux
	return mieux


func _ranger(d: Dictionary, c: Vector2i, b: Variant) -> void:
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
				if (saut or _taches.size() < 6) and not _montes.has(cle) and not _taches.has(cle) and _ecart(c, ici) - _debord[c] < (FIN if niveau == 2 else PORTEE) + 70.0:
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
		var q := Vector2i(cle.x, cle.y)
		var d := _ecart(q, ici) - maxf(_debord[q], 0.0)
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


## Distance d'un point au bord de son propre quartier.
func _ecart_interieur(c: Vector2i, p: Vector2) -> float:
	var d := Vector2(QUARTIER, QUARTIER) * 0.5 - (p - (Vector2(c) + Vector2(0.5, 0.5)) * QUARTIER).abs()
	return minf(d.x, d.y)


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
	return repousse(_cells, p, radius)


## `cases` : cases de 64 m -> volumes [x, z, longueur, largeur, angle, hauteur].
static func repousse(cases: Dictionary, p: Vector3, radius: float) -> Vector3:
	var c := Vector2i(floori(p.x / 64.0), floori(p.z / 64.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for b: Array in cases.get(c + Vector2i(i, j), []):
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
