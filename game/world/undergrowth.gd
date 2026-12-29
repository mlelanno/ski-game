class_name Undergrowth
extends RefCounted
## Sous-bois, souches et rochers : de petites scènes composées, puis des tapis de buissons et d'herbes.
## Tout est tiré au sort de façon répétable, cellule par cellule. Rien n'est posé dans l'espace libre
## calculé par pipeline/nature.py (pistes, câbles, bâtiments, itinéraires), ni sur l'eau.

const CELL := 64.0
const STREET := 34.0         ## entre deux bâtiments moins écartés que cela : rue ou cour, sans sous-bois
const ROCK := {
	"tignes_val_disere": ["schiste"], "zermatt": ["schiste", "gneiss"], "jackson_hole": ["gneiss", "calcaire"],
	"poiana_brasov": ["calcaire"], "niseko": ["andesite"], "markstein": ["grauwacke"],
}
## Plantes basses et jeunes arbres réellement présents à chaque station.
const CARPET := {
	"tignes_val_disere": ["rhododendron_a", "rhododendron_b", "genevrier_a", "myrtille"],
	"zermatt": ["rhododendron_a", "rhododendron_b", "genevrier_a", "myrtille"],
	"jackson_hole": ["armoise_a", "armoise_b", "genevrier_b"],
	"poiana_brasov": ["genevrier_a", "genevrier_b", "myrtille"],
	"niseko": ["sasa_a", "sasa_b", "sasa_c"],
	"markstein": ["myrtille", "genevrier_b"],
}
const YOUNG := {
	"tignes_val_disere": ["pousse_meleze", "pousse_epicea_a", "pousse_pin"], "zermatt": ["pousse_meleze", "pousse_pin", "pousse_epicea_b"],
	"jackson_hole": ["pousse_epicea_a", "pousse_epicea_c"], "poiana_brasov": ["pousse_epicea_a", "pousse_epicea_b", "arbuste_hetre"],
	"niseko": ["pousse_epicea_b", "arbuste_givre_c"], "markstein": ["arbuste_hetre", "pousse_epicea_b"],
}
const SHRUB := ["arbuste_givre_a", "arbuste_givre_b", "arbuste_sorbier"]
const GRASS := ["herbe_a", "herbe_b", "herbe_c"]
const LOG := ["tronc_couche_a", "tronc_couche_b", "tronc_couche_c"]
const STUMP := ["souche_coupee", "souche_eclatee", "souche_vieille"]
const SNAG := ["chandelle_a", "chandelle_b"]
const TWIG := ["branche_verte", "branche_seche"]
const BANK := ["berge_galets_a", "berge_galets_b", "berge_roseaux", "berge_carex"]

## Rayon d'encombrement (m) des grandes pièces, et rayon qui arrête le skieur (0 = se franchit).
const BULK := {"chablis": [3.4, 0.7], "chandelle": [1.6, 0.8], "souche": [1.4, 0.45], "tronc": [2.8, 0.0], "gros": [3.0, 1.7], "bloc": [1.8, 0.9], "eboulis": [2.4, 0.0]}

## Scènes : [grande pièce, distance, angle] ; puis petites pièces [rôle, nombre, distance min, max].
const WOODS := [
	{"big": [["chablis", 0.0, 0.0], ["bloc", 3.2, 2.4]], "small": [["roc", 2, 1.4, 3.0], ["tapis", 4, 1.2, 3.6], ["herbe", 6, 0.9, 4.0], ["arbuste", 1, 2.0, 3.6]]},
	{"big": [["souche", 0.0, 0.0], ["tronc", 3.4, 0.7]], "small": [["tapis", 4, 1.0, 2.6], ["herbe", 5, 0.8, 3.0], ["jeune", 2, 2.2, 4.0], ["roc", 1, 1.6, 2.4]]},
	{"big": [["chandelle", 0.0, 0.0], ["souche", 4.2, 2.0]], "small": [["branche", 4, 1.4, 3.4], ["herbe", 5, 1.0, 3.2], ["tapis", 3, 1.4, 3.0], ["roc", 2, 1.6, 3.2]]},
	{"big": [["gros", 0.0, 0.0], ["bloc", 3.6, 0.5], ["bloc", 3.9, 3.8]], "small": [["roc", 3, 2.6, 5.0], ["arbuste", 2, 2.4, 3.8], ["herbe", 7, 2.0, 4.6], ["jeune", 1, 3.0, 4.6]]},
	{"big": [["tronc", 0.0, 0.0]], "small": [["arbuste", 4, 1.0, 3.4], ["herbe", 5, 0.8, 3.6], ["jeune", 2, 1.6, 3.6], ["branche", 2, 1.0, 3.0]]},
]
const OPEN := [
	{"big": [["gros", 0.0, 0.0], ["eboulis", 4.0, 0.6], ["bloc", 3.8, 2.8]], "small": [["roc", 4, 2.6, 6.0], ["herbe", 7, 2.0, 5.0], ["tapis", 2, 2.4, 4.0]]},
	{"big": [["eboulis", 0.0, 0.0], ["bloc", 3.0, 4.0]], "small": [["roc", 4, 1.6, 4.2], ["herbe", 5, 1.2, 4.0]]},
	{"big": [["bloc", 0.0, 0.0]], "small": [["tapis", 4, 1.2, 3.2], ["herbe", 8, 1.0, 3.6], ["roc", 2, 1.4, 2.6]]},
]

var station: StationData
var _large: Array = []
var _small: Array = []
var _limit := 0.0            ## limite des arbres, en hauteur de jeu
var _banks := {}             ## Vector2i -> [Vector3(x, z, demi-largeur), direction] le long des cours d'eau
var _houses := {}            ## Vector2i -> bâtiments [x, z, longueur, largeur, angle…] à portée de la cellule
var _noise := FastNoiseLite.new()


static func models(id: String, large: bool) -> Array:
	var out := []
	var rocks: Array = ROCK.get(id, ["schiste"])
	if large:
		out = ["chablis"] + SNAG + STUMP + LOG
		for r: String in rocks:
			out += ["roc_%s_b" % r, "roc_%s_c" % r, "roc_%s_d" % r, "eboulis_%s_a" % r, "eboulis_%s_b" % r]
		return out
	out = SHRUB + GRASS + TWIG + BANK + CARPET.get(id, CARPET.zermatt)
	for m: String in YOUNG.get(id, YOUNG.zermatt):
		if not out.has(m):
			out.append(m)
	for r: String in rocks:
		out.append("roc_%s_a" % r)
	return out


func setup(data: StationData) -> void:
	station = data
	_large = models(data.id, true)
	_small = models(data.id, false)
	_limit = (float(data.doc.treeline_m) - float(data.doc.base_alt)) * float(data.doc.exaggeration)
	_noise.seed = hash(data.id)
	_noise.frequency = 1.0 / 26.0
	_noise.fractal_octaves = 2
	_read_streams("%s/%s/water.json" % [StationData.ROOT, data.id])
	for b: Array in data.doc.buildings:
		var reach := Vector2.ONE * (Vector2(b[2], b[3]).length() * 0.5 + STREET)
		var at := Vector2(b[0], b[1]) + data.half
		var lo := Vector2i(((at - reach) / CELL).floor())
		var hi := Vector2i(((at + reach) / CELL).floor())
		for j in range(lo.y, hi.y + 1):
			for i in range(lo.x, hi.x + 1):
				var key := Vector2i(i, j)
				if not _houses.has(key):
					_houses[key] = []
				_houses[key].append(b)


func _read_streams(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for s: Dictionary in doc.streams:
		var line: Array = s.line
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][2])
			var b := Vector2(line[i + 1][0], line[i + 1][2])
			for k in maxi(1, int(a.distance_to(b) / 5.0)):
				var p := a.lerp(b, k * 5.0 / maxf(a.distance_to(b), 5.0))
				var key := Vector2i(((p + station.half) / CELL).floor())
				if not _banks.has(key):
					_banks[key] = []
				_banks[key].append([Vector3(p.x, p.y, float(s.width) * 0.5), (b - a).normalized()])


func _pool(role: String) -> Array:
	var rocks: Array = ROCK.get(station.id, ["schiste"])
	match role:
		"chablis": return ["chablis"]
		"chandelle": return SNAG
		"souche": return STUMP
		"tronc": return LOG
		"gros": return rocks.map(func(r: String) -> String: return "roc_%s_c" % r)
		"bloc": return rocks.map(func(r: String) -> String: return "roc_%s_b" % r) + rocks.map(func(r: String) -> String: return "roc_%s_d" % r)
		"eboulis": return rocks.map(func(r: String) -> String: return "eboulis_%s_a" % r) + rocks.map(func(r: String) -> String: return "eboulis_%s_b" % r)
		"roc": return rocks.map(func(r: String) -> String: return "roc_%s_a" % r)
		"tapis": return CARPET.get(station.id, CARPET.zermatt)
		"jeune": return YOUNG.get(station.id, YOUNG.zermatt)
		"arbuste": return SHRUB
		"branche": return TWIG
		"berge": return BANK
	return GRASS


## Scènes d'une cellule : {pos, turn, plan, parts: [modèle, position, cap, taille, rayon d'obstacle]}.
func _scenes(key: Vector2i) -> Array:
	var out := []
	var corner := Vector2(key) * CELL - station.half
	if not station.inside(corner.x + CELL / 2, corner.y + CELL / 2, CELL):
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([station.id, key])
	for i in 7:
		var p := corner + Vector2(rng.randf(), rng.randf()) * CELL
		var turn := rng.randf() * TAU
		var luck := rng.randf()
		var choice := rng.randf()
		var free := station.free_at(p.x, p.y)
		if free < 3.6 or _wet(p, 5.0) or _in_street(p):
			continue
		var y := station.height_at(p.x, p.y)
		var steep := station.normal_at(p.x, p.y, 3.0).y
		if steep < 0.72:
			continue
		var wood := station.forest_at(p.x, p.y)
		var wooded := wood > 0.4 and y < _limit + 60.0
		# Plus nombreuses au bord des passages, là où on les voit ; rares sur les grands champs de neige.
		var chance := (0.85 if free < 16.0 else 0.42) if wooded else (0.20 if free < 16.0 else 0.10) + 0.35 * clampf(0.94 - steep, 0.0, 0.2) / 0.2
		if luck > chance:
			continue
		var plan: Dictionary = WOODS[int(choice * WOODS.size())] if wooded else OPEN[int(choice * OPEN.size())]
		var parts := []
		for b: Array in plan.big:
			var bulk: Array = BULK[b[0]]
			var at := p + Vector2.from_angle(turn + b[2]) * float(b[1])
			var pool := _pool(b[0])
			var model: String = pool[rng.randi() % pool.size()]
			var size := rng.randf_range(0.8, 1.25)
			var cap := turn + (0.0 if b[1] == 0.0 else rng.randf() * TAU)
			if not _room(b[0], at, cap, size, bulk[0]):
				continue
			parts.append([model, at, cap, size, float(bulk[1]) * size])
		if not parts.is_empty():
			out.append({"pos": p, "turn": turn, "plan": plan, "parts": parts, "seed": rng.randi()})
	return out


## Les pièces longues sont vérifiées sur toute leur longueur.
func _room(role: String, at: Vector2, cap: float, size: float, bulk: float) -> bool:
	if station.free_at(at.x, at.y) < bulk * 0.8 + 0.8 or _in_street(at):
		return false
	var reach := {"chablis": 9.5, "tronc": 7.5}.get(role, 0.0) as float
	for s: float in [0.5, 1.0]:
		var d := Vector2(cos(cap), -sin(cap)) * reach * size * s
		for q: Vector2 in [at + d, at - d]:
			if station.free_at(q.x, q.y) < 1.6:
				return false
	return true


## Entre deux bâtiments proches. Les données n'ont pas les rues : on les déduit de l'écart entre les murs.
func _in_street(p: Vector2) -> bool:
	var first := 1e9
	var second := 1e9
	for b: Array in _houses.get(Vector2i(((p + station.half) / CELL).floor()), []):
		var d := (p - Vector2(b[0], b[1])).rotated(-float(b[4])).abs() - Vector2(b[2], b[3]) * 0.5
		var gap := d.max(Vector2.ZERO).length()
		if gap < first:
			second = first
			first = gap
		elif gap < second:
			second = gap
	return first + second < STREET


func _wet(p: Vector2, reach: float) -> bool:
	for d: Vector2 in [Vector2.ZERO, Vector2(reach, 0), Vector2(-reach, 0), Vector2(0, reach), Vector2(0, -reach)]:
		if station.is_water(p.x + d.x, p.y + d.y):
			return true
	return false


## Obstacles de la cellule pour le skieur : Vector3(x, z, rayon).
func solids(key: Vector2i) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for scene: Dictionary in _scenes(key):
		for part: Array in scene.parts:
			if part[4] > 0.0:
				out.append(Vector3(part[1].x, part[1].y, part[4]))
	return out


func large_cell(key: Vector2i) -> Dictionary:
	var out := {}
	for scene: Dictionary in _scenes(key):
		for part: Array in scene.parts:
			var lean := 1.0 if (part[0] as String).begins_with("tronc") else 0.55
			_put(out, _large, part[0], part[1], part[2], part[3], lean if not (part[0] as String).begins_with("cha") else 0.0)
	return out


func small_cell(key: Vector2i) -> Dictionary:
	var out := {}
	var corner := Vector2(key) * CELL - station.half
	if not station.inside(corner.x + CELL / 2, corner.y + CELL / 2, CELL):
		return out
	var rng := RandomNumberGenerator.new()
	for scene: Dictionary in _scenes(key):
		rng.seed = scene.seed
		for s: Array in scene.plan.small:
			for i in int(s[1]):
				var a := rng.randf() * TAU
				_grow(out, s[0], scene.pos + Vector2.from_angle(a) * rng.randf_range(s[2], s[3]), rng)
	rng.seed = hash([station.id, key, 2])
	var trees := station.trees_in(key)
	for i in range(0, trees.size(), 4):  # au pied des arbres
		var roll := rng.randf()
		if roll > 0.62:
			continue
		var at := Vector2(trees[i], trees[i + 1]) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.0, 2.8)
		_grow(out, "herbe" if roll < 0.18 else ("tapis" if roll < 0.40 else ("branche" if roll < 0.47 else ("jeune" if roll < 0.56 else "arbuste"))), at, rng)
	for bank: Array in _banks.get(key, []):
		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.55:
				var out_by: float = bank[0].z + rng.randf_range(0.7, 2.2)
				_grow(out, "berge", Vector2(bank[0].x, bank[0].y) + (bank[1] as Vector2).orthogonal() * side * out_by, rng)
	for i in 17:  # tapis et touffes, par plaques
		for j in 17:
			var p := corner + (Vector2(i, j) + Vector2(rng.randf(), rng.randf())) * CELL / 17.0
			var roll := rng.randf()
			var patch := _noise.get_noise_2d(p.x, p.y) * 1.9
			var wood := station.forest_at(p.x, p.y)
			if station.is_water(p.x, p.y):
				continue
			if roll < 0.5 and _wet(p, 5.0):
				_grow(out, "berge", p, rng)
			elif wood > 0.4:
				if roll < 0.16 + patch * 0.75:
					_grow(out, "tapis" if roll < 0.10 + patch * 0.42 else ("herbe" if roll < 0.12 + patch * 0.62 else "arbuste"), p, rng)
			else:
				var below := clampf((_limit + 420.0 - station.height_at(p.x, p.y)) / 420.0, 0.0, 1.0)
				if roll < (0.03 + maxf(patch - 0.15, 0.0) * 0.55) * below:
					_grow(out, "herbe" if fmod(roll * 97.0, 1.0) < 0.62 else ("tapis" if roll * 50.0 < 9.0 else "roc"), p, rng)
	return out


func _grow(out: Dictionary, role: String, at: Vector2, rng: RandomNumberGenerator) -> void:
	var pool := _pool(role)
	var model: String = pool[rng.randi() % pool.size()]
	var turn := rng.randf() * TAU
	var size := rng.randf_range(0.75, 1.35)
	if station.free_at(at.x, at.y) < 1.6 or station.is_water(at.x, at.y) or _in_street(at):
		return
	_put(out, _small, model, at, turn, size, 0.7 if role in ["roc", "branche"] else 0.35)


func _put(out: Dictionary, names: Array, model: String, at: Vector2, turn: float, size: float, lean: float) -> void:
	var up := Vector3.UP
	if lean > 0.0:
		var n := station.normal_at(at.x, at.y, 1.6)
		if n.y < 0.62:
			return
		up = Vector3.UP.lerp(n, lean).normalized()
	var frame := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
	var m := names.find(model)
	if not out.has(m):
		out[m] = PackedFloat32Array()
	Scatter.push(out[m], frame, station.ground(at.x, at.y), fposmod(turn * 7.31, 1.0))
