class_name Undergrowth
extends RefCounted
## Sous-bois, souches et rochers : de petites scènes composées, puis des tapis de buissons et d'herbes.
## Tout est tiré au sort de façon répétable, cellule par cellule. Rien n'est posé dans l'espace libre
## calculé par pipeline/nature.py (pistes, câbles, bâtiments, itinéraires), ni sur l'eau.

const CELL := 64.0
const FRONT := 4.5           ## rien devant une façade ou une gare à moins de cela
const STREET := 34.0         ## entre deux bâtiments moins écartés que cela : rue ou cour, sans sous-bois
const ROCK := {
	"tignes_val_disere": ["schiste"], "zermatt": ["schiste", "gneiss"], "jackson_hole": ["gneiss", "calcaire"],
	"poiana_brasov": ["calcaire"], "niseko": ["andesite"], "markstein": ["grauwacke"],
	"chamonix": ["gneiss"],
	"val_thorens": ["schiste", "gneiss"],
	"alpe_dhuez": ["gneiss"],
	"la_bresse": ["gneiss"],
	"kitzbuehel": ["schiste"],
	"val_gardena": ["calcaire"],
	"wengen": ["calcaire"],
	"grand_tourmalet": ["schiste"],
	"are": ["schiste"],
	"hemsedal": ["gneiss"],
	"glencoe": ["andesite"],
	"sierra_nevada": ["schiste"],
	"gudauri": ["andesite"],
	"afriski": ["andesite"],
	"jasna": ["gneiss"],
	"whistler": ["andesite"],
	"tremblant": ["gneiss"],
	"aspen": ["calcaire"],
	"valle_nevado": ["andesite"],
	"cerro_catedral": ["andesite"],
	"hakuba": ["schiste"],
	"yongpyong": ["gneiss"],
	"shymbulak": ["gneiss"],
	"cardrona": ["schiste"],
	"thredbo": ["gneiss"],
}
## Plantes basses et jeunes arbres réellement présents à chaque station.
## Tapis et jeunes arbres : stations qui partagent la végétation d'une autre.
const TAPIS := {
	"chamonix": "zermatt",
	"val_thorens": "zermatt",
	"alpe_dhuez": "zermatt",
	"la_bresse": "markstein",
	"kitzbuehel": "zermatt",
	"val_gardena": "zermatt",
	"wengen": "zermatt",
	"grand_tourmalet": "zermatt",
	"are": "markstein",
	"hemsedal": "markstein",
	"glencoe": "markstein",
	"sierra_nevada": "zermatt",
	"gudauri": "poiana_brasov",
	"afriski": "markstein",
	"jasna": "poiana_brasov",
	"whistler": "poiana_brasov",
	"tremblant": "poiana_brasov",
	"aspen": "jackson_hole",
	"valle_nevado": "zermatt",
	"cerro_catedral": "poiana_brasov",
	"hakuba": "niseko",
	"yongpyong": "niseko",
	"shymbulak": "poiana_brasov",
	"cardrona": "markstein",
	"thredbo": "markstein",
}
const JEUNES := {
	"chamonix": "zermatt",
	"val_thorens": "zermatt",
	"alpe_dhuez": "zermatt",
	"la_bresse": "markstein",
	"kitzbuehel": "poiana_brasov",
	"val_gardena": "zermatt",
	"wengen": "zermatt",
	"grand_tourmalet": "zermatt",
	"are": "zermatt",
	"hemsedal": "zermatt",
	"glencoe": "markstein",
	"sierra_nevada": "zermatt",
	"gudauri": "poiana_brasov",
	"afriski": "markstein",
	"jasna": "poiana_brasov",
	"whistler": "jackson_hole",
	"tremblant": "poiana_brasov",
	"aspen": "jackson_hole",
	"valle_nevado": "zermatt",
	"cerro_catedral": "poiana_brasov",
	"hakuba": "niseko",
	"yongpyong": "niseko",
	"shymbulak": "poiana_brasov",
	"cardrona": "markstein",
	"thredbo": "markstein",
}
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
var fixed: Solids            ## copie figée des murs, pylônes et mobilier : on ne pose rien dedans
var _large: Array = []
var _small: Array = []
var _limit := 0.0            ## limite des arbres, en hauteur de jeu
var _banks := {}             ## Vector2i -> [Vector3(x, z, demi-largeur), direction] le long des cours d'eau
var _houses := {}            ## Vector2i -> bâtiments [x, z, longueur, largeur, angle…] à portée de la cellule
var _noise := FastNoiseLite.new()
var _layers := {}            ## modèle -> couche de roche
var _cache := {}             ## Vector2i -> cellule composée
var _bases := {}             ## Vector2i -> grandes pièces d'une cellule
var _lock := Mutex.new()


static func models(id: String, large: bool) -> Array:
	var out := []
	var rocks: Array = ROCK.get(id, ["schiste"])
	if large:
		out = ["chablis"] + SNAG + STUMP + LOG
		for r: String in rocks:
			out += ["roc_%s_b" % r, "roc_%s_c" % r, "roc_%s_d" % r, "eboulis_%s_a" % r, "eboulis_%s_b" % r]
		return out
	out = SHRUB + GRASS + TWIG + BANK + CARPET.get(TAPIS.get(id, id), CARPET.zermatt)
	for m: String in YOUNG.get(JEUNES.get(id, id), YOUNG.zermatt):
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
	for m: String in _large + _small:
		var word := m.split("_")
		_layers[m] = maxi(Models.LAYERS.find(word[1]) if word[0] in ["roc", "eboulis"] else Models.LAYERS.find(ROCK.get(data.id, ["schiste"])[0]), 4)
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
		"tapis": return CARPET.get(TAPIS.get(station.id, station.id), CARPET.zermatt)
		"jeune": return YOUNG.get(JEUNES.get(station.id, station.id), YOUNG.zermatt)
		"arbuste": return SHRUB
		"branche": return TWIG
		"berge": return BANK
	return GRASS


## Cellule composée : {large, small} au format des Scatter, et `hard` : [modèle, base, position] de tout
## ce qui arrête un skieur. Gardée en mémoire : le fil de pose et les volumes durs lisent la même.
func cell(key: Vector2i) -> Dictionary:
	var found := _kept(_cache, key)
	if found.is_empty():
		var b := _base(key)
		found = {"large": b.large, "small": {}, "hard": b.hard.duplicate()}
		if b.inside:
			_carpet(key, Vector2(key) * CELL - station.half, b.trees, b.scenes, b.taken.duplicate(true), found)
		_keep(_cache, key, found)
	return found


## Vrai si aucun arbuste ni jeune arbre ne cache ce point.
func bare(p: Vector2, reach: float) -> bool:
	var a := Vector2i(((p - Vector2.ONE * reach + station.half) / CELL).floor())
	var b := Vector2i(((p + Vector2.ONE * reach + station.half) / CELL).floor())
	for i in range(a.x, b.x + 1):
		for j in range(a.y, b.y + 1):
			var found: Dictionary = cell(Vector2i(i, j)).small
			for m: int in found:
				if not str(_small[m]).get_slice("_", 0) in ["arbuste", "pousse"]:
					continue
				var rows: PackedFloat32Array = found[m]
				for k in range(0, rows.size(), Scatter.STRIDE):
					if p.distance_to(Vector2(rows[k + 3], rows[k + 11])) < reach:
						return false
	return true


## Grandes pièces seules. On les voit de bien plus loin que les plantes : leur tapis n'est semé que de près.
func _base(key: Vector2i) -> Dictionary:
	var found := _kept(_bases, key)
	if not found.is_empty():
		return found
	var corner := Vector2(key) * CELL - station.half
	found = {"large": {}, "hard": [], "taken": {}, "inside": station.inside(corner.x + CELL / 2, corner.y + CELL / 2, CELL)}
	if found.inside:
		var trees := station.trees_in(key)
		for i in range(0, trees.size(), 4):
			_take(found.taken, Vector3(trees[i], trees[i + 1], 0.12 + float(station.nature.trunk[int(trees[i + 3]) >> 3]) * StationData.tree_size(int(trees[i + 2]))))
		found.trees = trees
		found.scenes = _scenes(key, corner, found.taken, found)
	_keep(_bases, key, found)
	return found


func _kept(store: Dictionary, key: Vector2i) -> Dictionary:
	_lock.lock()
	var found: Dictionary = store.get(key, {})
	_lock.unlock()
	return found


func _keep(store: Dictionary, key: Vector2i, found: Dictionary) -> void:
	_lock.lock()
	if store.size() > 1500:
		store.clear()
	store[key] = found
	_lock.unlock()


## Cases de 4 m touchées par un disque au sol (x, z, rayon).
func _tiles(disc: Vector3) -> Rect2i:
	var lo := Vector2i(((Vector2(disc.x, disc.y) - Vector2(disc.z, disc.z)) / 4.0).floor())
	return Rect2i(lo, Vector2i(((Vector2(disc.x, disc.y) + Vector2(disc.z, disc.z)) / 4.0).floor()) - lo + Vector2i.ONE)


## Réserve un disque : il est rangé dans toutes les cases qu'il touche.
func _take(taken: Dictionary, disc: Vector3) -> void:
	var r := _tiles(disc + Vector3(0, 0, 0.12))
	for x in range(r.position.x, r.end.x):
		for z in range(r.position.y, r.end.y):
			var tile := Vector2i(x, z)
			if not taken.has(tile):
				taken[tile] = []
			taken[tile].append(disc)


func large_cell(key: Vector2i) -> Dictionary:
	return _base(key).large


func small_cell(key: Vector2i) -> Dictionary:
	return cell(key).small


## Scènes d'une cellule : grandes pièces posées, et ce qu'il faut pour semer les petites autour.
func _scenes(key: Vector2i, corner: Vector2, taken: Dictionary, out: Dictionary) -> Array:
	var scenes := []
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
		var placed := 0
		for b: Array in plan.big:
			var at := p + Vector2.from_angle(turn + b[2]) * float(b[1])
			var pool := _pool(b[0])
			var model: String = pool[rng.randi() % pool.size()]
			var size := rng.randf_range(0.8, 1.25)
			var cap := turn + (0.0 if b[1] == 0.0 else rng.randf() * TAU)
			if _put(out, true, model, at, cap, size, corner, taken):
				placed += 1
		if placed > 0:
			scenes.append({"pos": p, "plan": plan, "seed": rng.randi()})
	return scenes


## Place libre pour une pièce posée : dans sa cellule, hors des pistes, des rues et de l'eau, sans croiser
## un tronc, une pièce déjà posée (`taken`) ni un objet dur de la station. `spots` : ses disques au sol.
func _fits(spots: Array[Vector3], margin: float, corner: Vector2, taken: Dictionary) -> bool:
	for s in spots:
		var l := Vector2(s.x, s.y) - corner
		if minf(l.x, l.y) < s.z or maxf(l.x, l.y) > CELL - s.z:
			return false
		if station.free_at(s.x, s.y) < s.z + margin or station.is_water(s.x, s.y) or _in_street(Vector2(s.x, s.y)):
			return false
		var r := _tiles(s)
		for x in range(r.position.x, r.end.x):
			for z in range(r.position.y, r.end.y):
				for t: Vector3 in taken.get(Vector2i(x, z), []):
					if Vector2(t.x - s.x, t.y - s.y).length() < t.z + s.z + 0.12:
						return false
		if fixed and fixed.touch(station.ground(s.x, s.y), s.z + 0.3, 2.0) != null:
			return false
	return true


## Contre une façade, ou entre deux bâtiments proches. Les données n'ont pas les rues : on les déduit de
## l'écart entre les murs.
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
	return first < FRONT or first + second < STREET


func _wet(p: Vector2, reach: float) -> bool:
	for d: Vector2 in [Vector2.ZERO, Vector2(reach, 0), Vector2(-reach, 0), Vector2(0, reach), Vector2(0, -reach)]:
		if station.is_water(p.x + d.x, p.y + d.y):
			return true
	return false


## Petites pièces : autour des scènes, au pied des arbres, sur les berges, puis par plaques.
func _carpet(key: Vector2i, corner: Vector2, trees: PackedFloat32Array, scenes: Array, taken: Dictionary, out: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	var grow := _grow.bind(rng, corner, taken, out)
	for scene: Dictionary in scenes:
		rng.seed = scene.seed
		for s: Array in scene.plan.small:
			for i in int(s[1]):
				var a := rng.randf() * TAU
				grow.call(s[0], scene.pos + Vector2.from_angle(a) * rng.randf_range(s[2], s[3]))
	rng.seed = hash([station.id, key, 2])
	for i in range(0, trees.size(), 4):  # au pied des arbres
		var roll := rng.randf()
		if roll > 0.62:
			continue
		var at := Vector2(trees[i], trees[i + 1]) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.0, 2.8)
		grow.call("herbe" if roll < 0.18 else ("tapis" if roll < 0.40 else ("branche" if roll < 0.47 else ("jeune" if roll < 0.56 else "arbuste"))), at)
	for bank: Array in _banks.get(key, []):
		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.55:
				var out_by: float = bank[0].z + rng.randf_range(0.7, 2.2)
				grow.call("berge", Vector2(bank[0].x, bank[0].y) + (bank[1] as Vector2).orthogonal() * side * out_by)
	for i in 17:  # tapis et touffes, par plaques
		for j in 17:
			var p := corner + (Vector2(i, j) + Vector2(rng.randf(), rng.randf())) * CELL / 17.0
			var roll := rng.randf()
			var patch := _noise.get_noise_2d(p.x, p.y) * 1.9
			var wood := station.forest_at(p.x, p.y)
			if station.is_water(p.x, p.y):
				continue
			if roll < 0.5 and _wet(p, 5.0):
				grow.call("berge", p)
			elif wood > 0.4:
				if roll < 0.16 + patch * 0.75:
					grow.call("tapis" if roll < 0.10 + patch * 0.42 else ("herbe" if roll < 0.12 + patch * 0.62 else "arbuste"), p)
			else:
				var below := clampf((_limit + 420.0 - station.height_at(p.x, p.y)) / 420.0, 0.0, 1.0)
				if roll < (0.03 + maxf(patch - 0.15, 0.0) * 0.55) * below:
					grow.call("herbe" if fmod(roll * 97.0, 1.0) < 0.62 else ("tapis" if roll * 50.0 < 9.0 else "roc"), p)


func _grow(role: String, at: Vector2, rng: RandomNumberGenerator, corner: Vector2, taken: Dictionary, out: Dictionary) -> void:
	var pool := _pool(role)
	var model: String = pool[rng.randi() % pool.size()]
	var turn := rng.randf() * TAU
	_put(out, false, model, at, turn, rng.randf_range(0.75, 1.35), corner, taken)


## Pose un modèle s'il a la place. Ce qui pousse reste droit et son pied épouse la pente dans le shader ;
## rochers, éboulis et bois mort se couchent sur elle, puis descendent jusqu'à ne laisser aucun vide.
func _put(out: Dictionary, large: bool, model: String, at: Vector2, turn: float, size: float, corner: Vector2, taken: Dictionary) -> bool:
	var discs := Models.discs(model)
	var solid := not Models.volumes(model).is_empty()
	var hard := solid and not model.begins_with("pousse")   # un jeune arbre plie
	var lean: float = {"roc": 0.8, "eboulis": 1.0, "berge": 1.0 if hard else 0.0, "tronc": 1.0, "chablis": 1.0, "branche": 1.0}.get(model.get_slice("_", 0), 0.0)
	var reach := 0.8
	for d in discs:
		reach = maxf(reach, (Vector2(d.x, d.y).length() + d.z) * size)
	var n := station.normal_at(at.x, at.y, reach * 0.6)
	if n.y < 0.62:
		return false
	var up := Vector3.UP.lerp(n, lean).normalized()
	var frame := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
	var spots: Array[Vector3] = []
	for d in discs:
		var w := frame * Vector3(d.x, 0.0, d.y)
		spots.append(Vector3(at.x + w.x, at.y + w.z, d.z * size))
	if not _fits(spots, 0.8 if hard else 1.3, corner, taken):
		return false
	var pos := station.ground(at.x, at.y)
	if lean > 0.0:
		var sink := 0.0
		for p in Models.feet(model):
			var w := pos + frame * p
			sink = maxf(sink, w.y - station.height_at(w.x, w.z))
		var tall := 0.0
		for v: Array in Models.volumes(model):
			tall = maxf(tall, float(v[-1]) * size)
		if hard and sink > tall * 0.6:   # creux trop marqué : la pièce disparaîtrait
			return false
		pos.y -= sink
	if hard:
		for s in spots:
			_take(taken, s)
		out.hard.append([model, frame, pos])
	var m := (_large if large else _small).find(model)
	var to: Dictionary = out.large if large else out.small
	if not to.has(m):
		to[m] = PackedFloat32Array()
	Scatter.push(to[m], frame, pos, fposmod(turn * 7.31, 1.0), lean > 0.0, _layers[model], hard)
	return true
