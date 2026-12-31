class_name StationData
extends RefCounted
## Données d'une station générées par le pipeline Python.
## Repère : x = est, z = sud, y = altitude au-dessus de base_alt, échelle 1. Origine au centre.

const ROOT := "res://data/stations"
const FICHIERS: Array[String] = ["height", "surface", "detail", "nature", "libre", "horizon", "bounds"]   ## lus ensemble, les plus gros d'abord
const DIFF_COLORS := {
	"verte": Color("3aa66a"), "bleue": Color("3b7fd9"), "rouge": Color("e0503f"),
	"noire": Color("2b2f3a"), "itineraire": Color("f2963a"), "liaison": Color("9aa7b8"),
	"inconnue": Color("6f7f92"),
}
const DIFF_LABELS := {
	"verte": "Verte", "bleue": "Bleue", "rouge": "Rouge", "noire": "Noire",
	"itineraire": "Itinéraire non damé", "liaison": "Liaison",
	"inconnue": "Difficulté non renseignée",
}

var id := ""
var doc: Dictionary = {}
var cols := 0
var rows := 0
var cell := 8.0
var half := Vector2.ZERO            ## demi-taille en mètres (x, z)
var heights := PackedFloat32Array()
var surface := PackedByteArray()    ## RGBA : piste, forêt, eau, glace
var nature: Dictionary = {}         ## modèles et blocs de forêt (pipeline/nature.py)
var trees := PackedByteArray()      ## 4 octets par arbre : x, z, taille + rotation, modèle + nuance
var free := PackedByteArray()       ## quarts de mètre libres avant piste, câble, bâtiment ou itinéraire
var undergrowth: Undergrowth        ## souches et rochers : eux aussi arrêtent le skieur
var block_bounds := PackedFloat32Array()
var height_image: Image
var surface_image: Image
var detail_image: Image
var tree_image: Image
var horizon_image: Image

var visitor := Vector2.INF           ## dernier passage du skieur parmi les arbres, lu par Forest

var _tree_blocks := {}              ## Vector2i(256 m) -> [début, nombre]
var _tree_cells := {}               ## Vector2i(16 m) -> Array[Vector3(x, z, rayon)]
var _tree_loaded := {}


static func list_ids() -> Array[String]:
	var found: Array[Dictionary] = []
	for dir in DirAccess.get_directories_at(ROOT):
		var head := read_header(dir)
		if not head.is_empty():
			found.append(head)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order < b.order)
	var ids: Array[String] = []
	for h in found:
		ids.append(h.id)
	return ids


static func read_header(station_id: String) -> Dictionary:
	var text := FileAccess.get_file_as_string("%s/%s/station.json" % [ROOT, station_id])
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	if not parsed is Dictionary:
		return {}
	# Sans niveau dans OpenStreetMap, le fichier dit « bleue » par défaut : le jeu ne l'affirme pas.
	for p: Dictionary in parsed.get("pistes", []):
		if p.get("difficulty_unknown", false):
			p.difficulty = "inconnue"
	return parsed


static func load_station(station_id: String) -> StationData:
	var s := StationData.new()
	s.id = station_id
	s.doc = read_header(station_id)
	if s.doc.is_empty():
		push_error("Station illisible : " + station_id)
		return null
	s.cols = int(s.doc.cols)
	s.rows = int(s.doc.rows)
	s.cell = s.doc.cell
	s.half = Vector2(s.doc.size[0], s.doc.size[1]) * 0.5
	var lus := {}
	for f in FICHIERS:
		lus[f] = PackedByteArray()
	var groupe := WorkerThreadPool.add_group_task(func(i: int) -> void: lus[FICHIERS[i]] = octets("%s/%s/%s.bin" % [ROOT, station_id, FICHIERS[i]]), FICHIERS.size(), -1, true, "Lecture de la station")
	s.nature = JSON.parse_string(FileAccess.get_file_as_string("%s/%s/nature.json" % [ROOT, station_id]))
	WorkerThreadPool.wait_for_group_task_completion(groupe)
	s.heights = lus.height.to_float32_array()
	s.surface = lus.surface
	s.surface_image = Image.create_from_data(s.cols, s.rows, false, Image.FORMAT_RGBA8, s.surface)
	s.surface_image.generate_mipmaps()
	var detail: PackedByteArray = lus.detail
	s.block_bounds = lus.bounds.to_float32_array()
	Terrassement.gares(s)   # avant l'image : le relief affiché est celui qu'on touche
	s.height_image = Image.create_from_data(s.cols, s.rows, false, Image.FORMAT_RF, s.heights.to_byte_array())
	s.trees = lus.nature
	s.free = lus.libre
	Trafic.marquer(s, detail)   # routes damées, arbres écartés
	s.detail_image = Image.create_from_data(s.cols, s.rows, false, Image.FORMAT_RGBA8, detail)
	var width := 2048
	s.tree_image = Image.create_from_data(width, s.trees.size() / 4 / width, false, Image.FORMAT_RGBA8, s.trees)
	var n := int(s.doc.horizon.n)
	s.horizon_image = Image.create_from_data(n, n, false, Image.FORMAT_RF, lus.horizon)
	for c: Array in s.nature.blocks:
		s._tree_blocks[Vector2i(int(c[0]), int(c[1]))] = [int(c[2]), int(c[3])]
	return s


## Contenu d'un fichier de données : image WebP sans perte (4 octets par case) ou gzip. Écrits par pipeline/formats.py.
static func octets(chemin: String) -> PackedByteArray:
	var brut := FileAccess.get_file_as_bytes(chemin)
	if brut.size() > 4 and brut.decode_u32(0) == 0x46464952:   # RIFF
		var im := Image.new()
		im.load_webp_from_buffer(brut)
		im.convert(Image.FORMAT_RGBA8)
		return im.get_data()
	return brut.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)


## Document JSON compressé (eau, routes) ; vide si le fichier manque.
static func document(chemin: String) -> Dictionary:
	if not FileAccess.file_exists(chemin):
		return {}
	var d: Variant = JSON.parse_string(octets(chemin).get_string_from_utf8())
	return d if d is Dictionary else {}


## Hauteur lissée (B-spline cubique), identique à celle du shader de terrain.
func height_at(x: float, z: float) -> float:
	var c := clampf((x + half.x) / cell, 1.0, cols - 3.001)
	var r := clampf((z + half.y) / cell, 1.0, rows - 3.001)
	var i := int(c)
	var j := int(r)
	var t := c - i
	var u := r - j
	var a0 := (1.0 - t) * (1.0 - t) * (1.0 - t) / 6.0
	var a1 := (3.0 * t * t * t - 6.0 * t * t + 4.0) / 6.0
	var a3 := t * t * t / 6.0
	var a2 := 1.0 - a0 - a1 - a3
	var b0 := (1.0 - u) * (1.0 - u) * (1.0 - u) / 6.0
	var b1 := (3.0 * u * u * u - 6.0 * u * u + 4.0) / 6.0
	var b3 := u * u * u / 6.0
	var k := (j - 1) * cols + i
	var h0 := heights[k - 1] * a0 + heights[k] * a1 + heights[k + 1] * a2 + heights[k + 2] * a3
	k += cols
	var h1 := heights[k - 1] * a0 + heights[k] * a1 + heights[k + 1] * a2 + heights[k + 2] * a3
	k += cols
	var h2 := heights[k - 1] * a0 + heights[k] * a1 + heights[k + 1] * a2 + heights[k + 2] * a3
	k += cols
	var h3 := heights[k - 1] * a0 + heights[k] * a1 + heights[k + 1] * a2 + heights[k + 2] * a3
	return h0 * b0 + h1 * b1 + h2 * (1.0 - b0 - b1 - b3) + h3 * b3


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


## Sol le plus bas (x) et le plus haut (y) sous une emprise tournée : un objet descend au plus bas.
func footprint(x: float, z: float, length: float, width: float, angle := 0.0) -> Vector2:
	var r := Vector2(INF, -INF)
	var nx := maxi(ceili(length / 2.0), 2)
	var nz := maxi(ceili(width / 2.0), 2)
	for i in nx + 1:
		for j in nz + 1:
			var d := Vector2((float(i) / nx - 0.5) * length, (float(j) / nz - 0.5) * width).rotated(angle)
			var y := height_at(x + d.x, z + d.y)
			r = Vector2(minf(r.x, y), maxf(r.y, y))
	return r


func normal_at(x: float, z: float, step := 1.2) -> Vector3:
	return Vector3(
		height_at(x - step, z) - height_at(x + step, z), 2.0 * step,
		height_at(x, z - step) - height_at(x, z + step)).normalized()


## Altitude réelle affichée au joueur (au-dessus de la mer).
func real_altitude(y: float) -> float:
	return y / float(doc.exaggeration) + float(doc.base_alt)


func _surface_byte(x: float, z: float, channel: int) -> int:
	var c := clampi(roundi((x + half.x) / cell), 0, cols - 1)
	var r := clampi(roundi((z + half.y) / cell), 0, rows - 1)
	return surface[(r * cols + c) * 4 + channel]


## Distance au bord de piste en mètres (positif = sur la piste).
func piste_distance(x: float, z: float) -> float:
	return (_surface_byte(x, z, 0) / 255.0 - 0.5) * 64.0


func is_water(x: float, z: float) -> bool:
	return _surface_byte(x, z, 2) > 128


func inside(x: float, z: float, margin := 0.0) -> bool:
	return absf(x) < half.x - margin and absf(z) < half.y - margin


## Mètres libres avant la première chose à laisser dégagée (63 au plus, 0 = interdit).
func free_at(x: float, z: float) -> float:
	var c := clampf((x + half.x) / cell, 0.0, cols - 1.001)
	var r := clampf((z + half.y) / cell, 0.0, rows - 1.001)
	var k := int(r) * cols + int(c)
	var t := c - int(c)
	var u := r - int(r)
	return (lerpf(free[k], free[k + 1], t) * (1.0 - u) + lerpf(free[k + cols], free[k + cols + 1], t) * u) * 0.25


func forest_at(x: float, z: float) -> float:
	return _surface_byte(x, z, 1) / 255.0


## Arbres d'une cellule de 64 m : [x, z, octet taille + rotation, octet modèle + nuance] à la suite.
func trees_in(key: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var block := Vector2i((Vector2(key) / 4.0).floor())
	if not _tree_blocks.has(block):
		return out
	var lo_x := posmod(key.x, 4) * 64
	var lo_z := posmod(key.y, 4) * 64
	var base := Vector2(block) * 256.0 - half
	var start: int = _tree_blocks[block][0] * 4
	for i in range(start, start + int(_tree_blocks[block][1]) * 4, 4):
		var x := trees[i] - lo_x
		if x < 0 or x >= 64:
			continue
		var z := trees[i + 1] - lo_z
		if z < 0 or z >= 64:
			continue
		out.append_array(PackedFloat32Array([base.x + trees[i], base.y + trees[i + 1], trees[i + 2], trees[i + 3]]))
	return out


## Échelle d'un arbre d'après son troisième octet, comme dans tree_far.gdshader.
static func tree_size(code: int) -> float:
	return lerpf(0.70, 1.30, floorf(code / 16.0) / 15.0)


## Obstacles dans un rayon de quelques mètres : Vector3(x, z, rayon) des arbres debout.
## Rochers, souches et troncs couchés sont dans World.solids.
## Appelé par le skieur : son passage est noté pour que Forest secoue les branches.
func trees_near(x: float, z: float) -> Array:
	visitor = Vector2(x, z)
	return solids_near(x, z)


func solids_near(x: float, z: float) -> Array:
	for dx: float in [-8.0, 8.0]:
		for dz: float in [-8.0, 8.0]:
			_index_trees(Vector2i(floori((x + dx + half.x) / 64.0), floori((z + dz + half.y) / 64.0)))
	var out := []
	var c := Vector2i(floori(x / 16.0), floori(z / 16.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			out.append_array(_tree_cells.get(c + Vector2i(i, j), []))
	return out


func _index_trees(key: Vector2i) -> void:
	if _tree_loaded.has(key):
		return
	_tree_loaded[key] = true
	var found := trees_in(key)
	for i in range(0, found.size(), 4):
		var trunk: float = nature.trunk[int(found[i + 3]) >> 3]
		_add_solid(Vector3(found[i], found[i + 1], 0.12 + trunk * tree_size(int(found[i + 2]))))


func _add_solid(s: Vector3) -> void:
	var key := Vector2i(floori(s.x / 16.0), floori(s.y / 16.0))
	if not _tree_cells.has(key):
		_tree_cells[key] = []
	_tree_cells[key].append(s)
