class_name Ascendances
extends Node3D
## L'air qui monte, et ce qu'on en voit. `souffle` est la seule source : elle pousse la voile, règle la
## vitesse des paillettes dans les colonnes et entraîne les filets de neige le long des pentes au vent.
## Colonnes : versants au soleil (3 à 5 m/s au cœur). Pente face au vent : par tous les temps, nuit comprise.

const MAILLE := 350.0            ## une colonne par carreau
const PLAFOND := 900.0           ## hauteur où elle s'éteint
const LARGE := Vector2(50.0, 0.02)   ## rayon au pied, puis par mètre de hauteur
const PENCHE := 0.10             ## la colonne penche sous le vent (s)
const BRISE := 5.0              ## vent d'altitude minimal : la forêt n'abrite pas qui vole au-dessus
const VUES := 9                 ## colonnes dessinées
const TRACEES := 3               ## dont la spirale est tracée ; les autres n'ont que leurs oiseaux
const LOIN := 1000.0
const PAILLETTES := 450
const FILETS := 240
const PORTEE := 240.0            ## filets de pente, autour du joueur

class Colonne:
	var pied := Vector3.ZERO
	var n := Vector3.UP
	var force := 0.0             ## en plein soleil (m/s)
	var graine := 0.0
	var noeuds: Array = []
	var choisie := false
	var trace := 0.0             ## fondu de la spirale

var ici := 0.0                   ## part des colonnes dans le dernier souffle demandé (m/s)
var station: StationData
var sky: SkyCycle

var _cases := {}                 ## carreau -> Colonne
var _montee := {}                ## Colonne -> chemin parcouru par l'air depuis le début
var _libres: Array = []          ## paires de nœuds
var _proches: Array[Colonne] = []
var _attente := 0.0
var _horloge := 0.0
var _suivant := 0
var _filets := MultiMeshInstance3D.new()
var _mats: Array[ShaderMaterial] = []


func _init() -> void:
	top_level = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	for nom: String in ["paillettes", "oiseaux", "filets", "colonne"]:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/air_%s.gdshader" % nom)
		_mats.append(m)
	var nuage := _lot(quad, PAILLETTES, rng)
	var vol := _lot(_oiseau(), 5, rng)
	var brins := _brins()
	for i in VUES:
		var paire := []
		for k in 3:
			var n: GeometryInstance3D
			if k < 2:
				n = MultiMeshInstance3D.new()
				n.multimesh = nuage if k == 0 else vol
			else:
				n = MeshInstance3D.new()
				n.mesh = brins
			n.material_override = _mats[k if k < 2 else 3]
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.visible = false
			add_child(n)
			paire.append(n)
		_libres.append(paire)
	_filets.multimesh = _lot(quad, FILETS, rng)
	_filets.material_override = _mats[2]
	_filets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_filets.custom_aabb = AABB(Vector3.ONE * -40000.0, Vector3.ONE * 80000.0)
	for i in FILETS:
		_filets.multimesh.set_instance_custom_data(i, Color(0, 0, 0, -100.0))
	add_child(_filets)


func _lot(m: Mesh, n: int, rng: RandomNumberGenerator) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = m
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D())
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	return mm


## Trois filets et deux anneaux, que air_colonne.gdshader enroule autour de la colonne.
static func _brins() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in 5:
		var pas := 260 if n < 3 else 48
		for i in pas:
			for q: Array in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
				st.set_uv(Vector2(q[0], float(i + q[1]) / pas))
				st.set_uv2(Vector2(n, 0))
				st.add_vertex(Vector3.ZERO)
	for i in 24:
		for j in 12:
			for q: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.set_uv(Vector2((i + q[0]) / 24.0, (j + q[1]) / 12.0))
				st.set_uv2(Vector2(5, 0))
				st.add_vertex(Vector3.ZERO)
	return st.commit()


## Deux ailes et un corps, 1 m d'envergure, bec vers -z ; UV.x = part de l'aile, pour le battement.
static func _oiseau() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ajoute := func(l: Array) -> void:
		for p: Vector3 in l:
			st.set_uv(Vector2(absf(p.x) * 2.0, 0))
			st.add_vertex(p)
	for k: float in [-1.0, 1.0]:
		var a := Vector3(0, 0, -0.10)
		var b := Vector3(k * 0.24, 0, -0.13)
		var c := Vector3(k * 0.50, 0, 0.02)
		var d := Vector3(k * 0.22, 0, 0.07)
		var e := Vector3(0, 0, 0.10)
		ajoute.call([a, b, d, b, c, d, a, d, e])
	ajoute.call([Vector3(0, 0, -0.24), Vector3(-0.045, 0, -0.06), Vector3(0.045, 0, -0.06), Vector3(-0.045, 0, -0.06), Vector3(0.045, 0, -0.06), Vector3(0, 0, 0.14),
		Vector3(0, 0, 0.08), Vector3(-0.075, 0, 0.27), Vector3(0.075, 0, 0.27)])
	return st.commit()


## Autre station : ses versants ne sont plus les mêmes.
func lier(s: Skier) -> void:
	if station == s.station and sky == s.sky:
		return
	station = s.station
	sky = s.sky
	for c in _proches:
		_cacher(c)
	_proches.clear()
	_cases.clear()
	_montee.clear()


# ---------------------------------------------------------------- la force

## Mouvement de l'air en `p` (m/s) : vent, pente et colonnes.
func souffle(p: Vector3) -> Vector3:
	if sky == null:
		return Vector3.ZERO
	var w := sky.wind_at(p)
	var haut := maxf(p.y - station.height_at(p.x, p.z), 0.0)
	var col := _colonnes(p, haut)
	ici = col
	var rafale := 1.0 + (sky.gust() - 0.4) * 0.05
	var dedans := clampf(col / 3.0, 0.0, 1.0)
	rafale *= 1.0 - 0.7 * dedans      # l'air qui monte dérive avec sa colonne, moins que le vent
	var x := pente(p, w, haut)
	return Vector3(w.x * rafale, (x if x > 0.0 else x * (1.0 - dedans)) + col, w.z * rafale)


## Le vent remonte la pente qui lui fait face, redescend derrière la crête.
func pente(p: Vector3, w: Vector3, haut: float) -> float:
	var n := station.normal_at(p.x, p.z, 60.0)
	var x := -(w.x * n.x + w.z * n.z) / maxf(n.y, 0.3)
	if x > 0.0:
		x *= maxf(BRISE / maxf(w.length(), 0.1), 1.0)
	return clampf(x * (1.6 if x > 0.0 else 0.5), -2.0, 4.5) * exp(-haut / 140.0)


func _colonnes(p: Vector3, haut: float) -> float:
	var jour := soleil()
	if jour < 0.05:
		return 0.0
	var l := inclinaison()
	var c := Vector2i(((Vector2(p.x, p.z) - l * haut) / MAILLE).floor())
	var total := 0.0
	for i in range(-1, 2):
		for j in range(-1, 2):
			var f := _colonne(c + Vector2i(i, j))
			if f:
				total += dans(f, p, l) * force(f, jour)
	return (total - 0.2 * jour) * smoothstep(3.0, 25.0, haut)


## Part de la force d'une colonne en `p`, 0..1. Mêmes formules dans air_paillettes.gdshader.
static func dans(f: Colonne, p: Vector3, l: Vector2) -> float:
	var h := p.y - f.pied.y
	var r := LARGE.x + LARGE.y * maxf(h, 0.0)
	var d := Vector2(p.x - f.pied.x, p.z - f.pied.z) - l * maxf(h, 0.0)
	return exp(-d.length_squared() / (r * r)) * smoothstep(-35.0, 25.0, h) * (1.0 - smoothstep(PLAFOND * 0.75, PLAFOND, h))


func force(f: Colonne, jour: float) -> float:
	return f.force * jour * (0.55 + 0.45 * smoothstep(0.0, 0.5, f.n.dot(sky.sun_direction())))


## 1 au grand soleil, un tiers sous les nuages, 0 la nuit ; le vent fort déchire les colonnes.
func soleil() -> float:
	return sqrt(sky.clearness()) * smoothstep(0.03, 0.22, sky.sun_height()) * (1.0 - 0.5 * smoothstep(8.0, 15.0, sky.mean_wind().length()))


func inclinaison() -> Vector2:
	return (sky.mean_wind() * PENCHE).limit_length(0.35)


## L'endroit du carreau qui chauffe le mieux à midi ; un carreau sur sept n'en a pas.
func _colonne(c: Vector2i) -> Colonne:
	if _cases.has(c):
		return _cases[c]
	_cases[c] = null
	if _alea(c, 23) < 0.14:
		return null
	var midi := Vector3(0, 0.55, 0.83)      # plein sud, 33° de haut
	var best: Colonne = null
	var chaud := 0.10
	for k in 6:
		var q := (Vector2(c) + Vector2(_alea(c, k), _alea(c, k + 11)) * 0.8 + Vector2(0.1, 0.1)) * MAILLE
		if not station.inside(q.x, q.y, 60.0):
			continue
		var n := station.normal_at(q.x, q.y, 25.0)
		var x := maxf(n.dot(midi), 0.0) * (0.5 + smoothstep(0.99, 0.85, n.y))
		if x > chaud:
			chaud = x
			best = Colonne.new()
			best.pied = station.ground(q.x, q.y)
			best.n = n
	if best:
		best.force = lerpf(3.8, 5.2, smoothstep(0.25, 1.2, chaud))
		best.graine = _alea(c, 40)
	_cases[c] = best
	return best


static func _alea(c: Vector2i, k: int) -> float:
	return fposmod(sin(c.x * 127.1 + c.y * 311.7 + k * 74.7) * 43758.5453, 1.0)


## La colonne la plus proche de `p`, ou null.
func proche(p: Vector3) -> Colonne:
	var c := Vector2i((Vector2(p.x, p.z) / MAILLE).floor())
	var best: Colonne = null
	for i in range(-2, 3):
		for j in range(-2, 3):
			var f := _colonne(c + Vector2i(i, j))
			if f and (best == null or f.pied.distance_squared_to(p) < best.pied.distance_squared_to(p)):
				best = f
	return best


# ---------------------------------------------------------------- l'image

func montrer(p: Vector3, delta: float) -> void:
	if sky == null:
		return
	_horloge += delta
	_attente -= delta
	var jour := soleil()
	var l := inclinaison()
	if _attente <= 0.0:
		_attente = 0.7
		_choisir(p, jour)
	var clair := smoothstep(-0.1, 0.35, sky.sun_height())
	for m in _mats:
		m.set_shader_parameter("clair", clair)
	_mats[2].set_shader_parameter("horloge", _horloge)
	for f in _proches:
		var v := force(f, jour)
		_montee[f] = float(_montee.get(f, f.graine * 7.0)) + v * delta / PLAFOND
		var loin := Vector2(p.x - f.pied.x, p.z - f.pied.z).length()
		var vu := (1.0 - smoothstep(LOIN * 0.8, LOIN, loin)) * smoothstep(0.3, 3.0, v)
		f.trace = move_toward(f.trace, float(f.choisie), delta)
		var axe := Vector2(p.x - f.pied.x, p.z - f.pied.z) - l * maxf(p.y - f.pied.y, 0.0)
		var dehors := lerpf(0.12, 1.0, smoothstep(35.0, 110.0, axe.length()))      # dedans, les bouffées suffisent
		for k in 3:
			var n: GeometryInstance3D = f.noeuds[k]
			if k != 1:
				n.visible = f.trace > 0.0
			n.set_instance_shader_parameter("montee", _montee[f])
			n.set_instance_shader_parameter("force", v)
			n.set_instance_shader_parameter("vu", vu * [f.trace, 1.0, f.trace * dehors][k])
			n.set_instance_shader_parameter("penche", l)
	_filer(p)


func _choisir(p: Vector3, jour: float) -> void:
	var liste: Array[Colonne] = []
	if jour > 0.05:
		var c := Vector2i((Vector2(p.x, p.z) / MAILLE).floor())
		for i in range(-3, 4):
			for j in range(-3, 4):
				var f := _colonne(c + Vector2i(i, j))
				if f and Vector2(f.pied.x - p.x, f.pied.z - p.z).length() < LOIN:
					liste.append(f)
		liste.sort_custom(func(a: Colonne, b: Colonne) -> bool: return a.pied.distance_squared_to(p) < b.pied.distance_squared_to(p))
		liste.resize(mini(liste.size(), VUES))
	for f in _proches:
		if f not in liste:
			_cacher(f)
	for f in liste:
		if f.noeuds.is_empty():
			f.noeuds = _libres.pop_back()
			for k in 3:
				var n: GeometryInstance3D = f.noeuds[k]
				n.position = f.pied
				n.custom_aabb = AABB(Vector3(-400, -40, -400), Vector3(800, PLAFOND + 80, 800))
				n.visible = k == 1
				n.set_instance_shader_parameter("graine", f.graine)
	_proches = liste
	# Les plus utiles : proches, et devant plutôt que derrière ; celles déjà tracées le restent un peu.
	var cam := get_viewport().get_camera_3d()
	var vers := -cam.global_basis.z if cam else Vector3.ZERO
	var cout := func(f: Colonne) -> float:
		var d := Vector3(f.pied.x - p.x, 0, f.pied.z - p.z)
		var devant := d.normalized().dot(Vector3(vers.x, 0, vers.z).normalized())
		return d.length() * (1.0 if devant > 0.5 or d.length() < 120.0 else 2.5) * (0.75 if f.choisie else 1.0)
	var ordre := liste.duplicate()
	ordre.sort_custom(func(a: Colonne, b: Colonne) -> bool: return cout.call(a) < cout.call(b))
	for i in ordre.size():
		ordre[i].choisie = i < TRACEES


func _cacher(f: Colonne) -> void:
	for n: Node3D in f.noeuds:
		n.visible = false
	if not f.noeuds.is_empty():
		_libres.append(f.noeuds)
	f.noeuds = []
	f.choisie = false
	f.trace = 0.0


## Filets de neige portés par la pente au vent : chacun part à la vitesse exacte de l'air où il naît.
func _filer(p: Vector3) -> void:
	for i in 4:
		var a := randf() * TAU
		var q := p + Vector3(cos(a), 0, sin(a)) * PORTEE * sqrt(randf())
		if not station.inside(q.x, q.z, 30.0):
			continue
		var haut := 3.0 + 90.0 * pow(randf(), 1.7)
		q.y = station.height_at(q.x, q.z) + haut
		var w := sky.wind_at(q)
		var v := pente(q, w, haut)
		if v < 0.9:
			continue
		_suivant = (_suivant + 1) % FILETS
		_filets.multimesh.set_instance_transform(_suivant, Transform3D(Basis.from_scale(Vector3.ONE * clampf(v / 3.0, 0.35, 1.0)), q))
		_filets.multimesh.set_instance_custom_data(_suivant, Color(w.x, v, w.z, _horloge))
		return
