class_name PlanData
extends RefCounted
## Ce que le plan peint a besoin de savoir d'une station : relief, surfaces, pistes, remontées, lieux.
## Se lit seul (menu, avant le chargement du monde) ou depuis une StationData déjà ouverte.

const KEEP := 2                       ## stations gardées en mémoire vidéo
const SKYLINE := 72
const MONDE := "res://data/monde/"

static var _order: Array[String] = []

static var _heads := {}               ## id -> fiche station.json
static var _index := {}               ## résumés de data/monde/stations.json
static var _briefs := {}
static var _ready: Array[PlanData] = []
static var _lock := Mutex.new()

var id := ""
var doc: Dictionary = {}
var half := Vector2.ZERO
var cell := 8.0
var cols := 0
var rows := 0
var heights := PackedFloat32Array()
var height_tex: ImageTexture
var surface_tex: ImageTexture
var horizon_tex: ImageTexture
var runs: Array[Dictionary] = []      ## {name, difficulty, tracked, lines, lod, box, info, top, bottom, mean}
var lifts: Array[Dictionary] = []     ## {name, kind, points, info}
var places: Array[Dictionary] = []    ## {name, kind, pos, alt}
var liaisons: Array[PackedVector3Array] = []    ## itinéraires balisés propres au jeu
var water_tex: ImageTexture           ## lacs réels (OpenStreetMap), absent si la station n'a pas de fichier
var streams: Array[Dictionary] = []   ## {name, river, points, box}


static func header(station_id: String) -> Dictionary:
	_lock.lock()
	if not _heads.has(station_id):
		_heads[station_id] = StationData.read_header(station_id)
	var h: Dictionary = _heads[station_id]
	_lock.unlock()
	return h


static func ids() -> Array[String]:
	var out: Array[String] = []
	if _order.is_empty():
		for d in DirAccess.get_directories_at(StationData.ROOT):
			if not brief(d).is_empty():
				_order.append(d)
		_order.sort_custom(func(a: String, b: String) -> bool:
			var x: Dictionary = brief(a)
			var y: Dictionary = brief(b)
			return x.order < y.order if x.order != y.order else a < b)
	out.assign(_order)
	return out


## Ce que le menu et la carte du monde montrent d'une station, sans lire sa fiche complète : le résumé
## d'outils/index_stations.py, ou la fiche elle-même si elle a changé depuis.
static func brief(station_id: String) -> Dictionary:
	if _briefs.has(station_id):
		return _briefs[station_id]
	if _index.is_empty():
		_index = _read_json(MONDE + "stations.json")
	var f := FileAccess.open("%s/%s/station.json" % [StationData.ROOT, station_id], FileAccess.READ)
	if f == null:
		return {}
	var b: Dictionary = _index.get(station_id, {})
	if b.get("taille", -1) != f.get_length():
		b = header(station_id)
		if b.is_empty():
			return {}
		b = b.duplicate()
		b.facts = _count(b)
		for heavy: String in ["pistes", "lifts", "buildings", "areas", "tree_chunks"]:
			b.erase(heavy)
	_briefs[station_id] = b
	return b


static func _read_json(path: String) -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return d if d is Dictionary else {}


static func cached(station_id: String) -> PlanData:
	for p in _ready:
		if p.id == station_id:
			return p
	return null


static func keep(p: PlanData) -> void:
	_ready.erase(p)
	_ready.append(p)
	while _ready.size() > KEEP:
		_ready.pop_front()


## Lecture légère, faite pour tourner dans un fil.
static func read(station_id: String) -> PlanData:
	var p := PlanData.new()
	p.id = station_id
	p.doc = header(station_id)
	p.cols = int(p.doc.cols)
	p.rows = int(p.doc.rows)
	var raw := _gz(station_id, "height.bin")
	p.heights = raw.to_float32_array()
	var n := int(p.doc.horizon.n)
	p._finish(Image.create_from_data(p.cols, p.rows, false, Image.FORMAT_RF, raw),
		Image.create_from_data(p.cols, p.rows, false, Image.FORMAT_RGBA8, _gz(station_id, "surface.bin")),
		Image.create_from_data(n, n, false, Image.FORMAT_RF, _gz(station_id, "horizon.bin")))
	return p


static func from_station(s: StationData) -> PlanData:
	var p := PlanData.new()
	p.id = s.id
	p.doc = s.doc
	p.cols = s.cols
	p.rows = s.rows
	p.heights = s.heights
	p._finish(s.height_image, s.surface_image, s.horizon_image)
	return p


static func _gz(station_id: String, file: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes("%s/%s/%s" % [StationData.ROOT, station_id, file]).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)


func _finish(h: Image, s: Image, far: Image) -> void:
	cell = doc.cell
	half = Vector2(doc.size[0], doc.size[1]) * 0.5
	height_tex = ImageTexture.create_from_image(h)
	if not s.has_mipmaps():
		s.generate_mipmaps()
	surface_tex = ImageTexture.create_from_image(s)
	horizon_tex = ImageTexture.create_from_image(far)
	for r: Dictionary in doc.pistes:
		_add_run(r)
	for l: Dictionary in doc.lifts:
		var pts := PackedVector3Array()
		for q: Array in l.points:
			pts.append(Vector3(q[0], height(q[0], q[2]) + 6.0, q[2]))
		lifts.append({"name": l.name, "kind": l.kind, "points": pts, "info": l})
	for l: Dictionary in doc.get("liaisons", []):
		var pts := PackedVector3Array()
		for q: Array in l.line:
			pts.append(Vector3(q[0], height(q[0], q[1]) + 3.0, q[1]))
		liaisons.append(pts)
	for q: Dictionary in doc.poi:
		places.append({"name": q.name, "kind": q.kind, "pos": Vector3(q.x, height(q.x, q.z) + 4.0, q.z), "alt": float(q.alt)})
	for q: Dictionary in Parc.fiches(id):
		places.append({"name": q.nom, "kind": "snowpark", "pos": Vector3(q.x, height(q.x, q.z) + 4.0, q.z), "alt": altitude(height(q.x, q.z)), "reel": q.reel, "cap": Vector3(q.cx, 0, q.cz)})
	_read_water()


## Lacs et torrents réels. Fichier absent ou vide : le plan se contente de la couche satellite.
func _read_water() -> void:
	var path := "%s/%s/water.json" % [StationData.ROOT, id]
	if not FileAccess.file_exists(path):
		return
	var w: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not w is Dictionary:
		return
	var lakes: Array = w.get("lakes", [])
	if not lakes.is_empty():
		var mask := PackedByteArray()
		mask.resize(cols * rows)
		for l: Dictionary in lakes:
			_fill_lake(mask, l.rings)
			if str(l.get("name", "")) != "":
				var box := Rect2(l.rings[0][0][0], l.rings[0][0][1], 0, 0)
				for q: Array in l.rings[0]:
					box = box.expand(Vector2(q[0], q[1]))
				var c := box.get_center()
				places.append({"name": l.name, "kind": "lac", "pos": Vector3(c.x, float(l.level) + 1.0, c.y), "alt": altitude(l.level)})
		water_tex = ImageTexture.create_from_image(Image.create_from_data(cols, rows, false, Image.FORMAT_R8, mask))
	for s: Dictionary in w.get("streams", []):
		var pts := PackedVector3Array()
		for q: Array in s.line:
			pts.append(Vector3(q[0], height(q[0], q[2]) + 2.0, q[2]))
		if pts.size() < 2:
			continue
		var box := AABB(pts[0], Vector3.ZERO)
		for v in pts:
			box = box.expand(v)
		streams.append({"name": str(s.get("name", "")), "river": s.kind == "river", "points": pts, "box": box})


## Remplit un lac et ses îles (règle pair-impair), avec un bord adouci sur quatre sous-lignes.
func _fill_lake(mask: PackedByteArray, rings: Array) -> void:
	var low := rows
	var high := -1
	for q: Array in rings[0]:
		low = mini(low, floori((float(q[1]) + half.y) / cell))
		high = maxi(high, ceili((float(q[1]) + half.y) / cell))
	for j in range(maxi(low, 0), mini(high, rows - 1) + 1):
		for sub in 4:
			var y := j - 0.375 + sub * 0.25
			var cuts := PackedFloat32Array()
			for ring: Array in rings:
				var n := ring.size()
				for i in n:
					var a: Array = ring[i]
					var b: Array = ring[(i + 1) % n]
					var ya := (float(a[1]) + half.y) / cell
					var yb := (float(b[1]) + half.y) / cell
					if (ya > y) != (yb > y):
						cuts.append((lerpf(a[0], b[0], (y - ya) / (yb - ya)) + half.x) / cell)
			cuts.sort()
			for k in range(0, cuts.size() - 1, 2):
				for i in range(maxi(0, floori(cuts[k])), mini(cols - 1, ceili(cuts[k + 1])) + 1):
					var part := clampf(minf(cuts[k + 1], i + 0.5) - maxf(cuts[k], i - 0.5), 0.0, 1.0)
					mask[j * cols + i] = mini(255, mask[j * cols + i] + int(part * 63.75))


func _add_run(r: Dictionary) -> void:
	var lines: Array[PackedVector3Array] = []
	var lod: Array = [[], [], []]
	var box := AABB()
	var top := -1e9
	var low := 1e9
	for l: Array in r.lines:
		var flat := PackedVector2Array()
		for q: Array in l:
			flat.append(Vector2(q[0], q[1]))
		if flat.size() < 2:
			continue
		for k in 3:
			var pts := PackedVector3Array()
			for q in _simplify(flat, [1.5, 9.0, 28.0][k]):
				pts.append(Vector3(q.x, height(q.x, q.y) + 4.0, q.y))
			lod[k].append(pts)
			if k == 0:
				lines.append(pts)
				for v in pts:
					top = maxf(top, v.y)
					low = minf(low, v.y)
					box = AABB(v, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(v)
	if lines.is_empty():
		return
	runs.append({"name": r.name if r.tracked else "", "difficulty": r.difficulty, "tracked": r.tracked, "lines": lines, "lod": lod,
		"box": box, "info": r, "top": altitude(top - 4.0), "bottom": altitude(low - 4.0),
		"mean": 100.0 * float(r.vertical_m) / maxf(1.0, float(r.length_m))})


## Douglas-Peucker : moins de points de loin, sans déplacer le tracé de plus de `gap` mètres.
static func _simplify(p: PackedVector2Array, gap: float) -> PackedVector2Array:
	var keep_ := PackedByteArray()
	keep_.resize(p.size())
	keep_[0] = 1
	keep_[-1] = 1
	var stack := [Vector2i(0, p.size() - 1)]
	while not stack.is_empty():
		var s: Vector2i = stack.pop_back()
		var far := gap
		var at := -1
		for i in range(s.x + 1, s.y):
			var d := p[i].distance_to(Geometry2D.get_closest_point_to_segment(p[i], p[s.x], p[s.y]))
			if d > far:
				far = d
				at = i
		if at >= 0:
			keep_[at] = 1
			stack.append(Vector2i(s.x, at))
			stack.append(Vector2i(at, s.y))
	var out := PackedVector2Array()
	for i in p.size():
		if keep_[i]:
			out.append(p[i])
	return out


func height(x: float, z: float) -> float:
	var c := clampf((x + half.x) / cell, 0.0, cols - 1.001)
	var r := clampf((z + half.y) / cell, 0.0, rows - 1.001)
	var i := int(c)
	var j := int(r)
	var k := j * cols + i
	return lerpf(lerpf(heights[k], heights[k + 1], c - i), lerpf(heights[k + cols], heights[k + cols + 1], c - i), r - j)


func altitude(y: float) -> float:
	return y / float(doc.exaggeration) + float(doc.base_alt)


## Altitudes le long d'une ligne, à pas régulier : la vraie coupe de la piste.
func profile(line: PackedVector3Array, samples := 96) -> PackedFloat32Array:
	var total := 0.0
	for i in line.size() - 1:
		total += Vector2(line[i].x, line[i].z).distance_to(Vector2(line[i + 1].x, line[i + 1].z))
	var out := PackedFloat32Array()
	var walked := 0.0
	var i := 0
	for k in samples:
		var want := total * k / (samples - 1)
		while i < line.size() - 2:
			var d := Vector2(line[i].x, line[i].z).distance_to(Vector2(line[i + 1].x, line[i + 1].z))
			if walked + d >= want:
				break
			walked += d
			i += 1
		var a := line[i]
		var b := line[i + 1]
		var t := clampf((want - walked) / maxf(0.01, Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))), 0.0, 1.0)
		out.append(altitude(height(lerpf(a.x, b.x, t), lerpf(a.z, b.z, t))))
	return out


## Chiffres du domaine, comptés dans les données et nulle part ailleurs.
static func facts(station_id: String) -> Dictionary:
	return brief(station_id).get("facts", {"named": 0, "km": 0.0, "lifts": 0, "top": 0.0, "low": 0.0, "colors": {}})


static func _count(d: Dictionary) -> Dictionary:
	var f := {"named": 0, "km": 0.0, "lifts": (d.lifts as Array).size(), "top": 0.0, "low": 1e9, "colors": {}}
	for p: Dictionary in d.pistes:
		if p.difficulty != "liaison":
			f.km += float(p.length_m) / 1000.0
		if p.tracked:
			f.named += 1
			f.colors[p.difficulty] = int(f.colors.get(p.difficulty, 0)) + 1
	for l: Dictionary in d.lifts:
		f.top = maxf(f.top, l.top_m)
		f.low = minf(f.low, l.bottom_m)
	return f


## Silhouette de la montagne vue du sud : le point le plus haut de chaque colonne de relief.
static func skyline(station_id: String) -> PackedFloat32Array:
	var known: Array = brief(station_id).get("skyline", [])
	if not known.is_empty():
		return PackedFloat32Array(known)
	var d := header(station_id)
	var h := _gz(station_id, "height.bin").to_float32_array()
	var c := int(d.cols)
	var r := int(d.rows)
	var out := PackedFloat32Array()
	if h.size() < c * r:                 # relief en cours de fabrication : silhouette plate
		out.resize(SKYLINE)
		return out
	for k in SKYLINE:
		var top := -1e9
		for x in range(k * c / SKYLINE, (k + 1) * c / SKYLINE, 4):
			for z in range(0, r, 10):
				top = maxf(top, h[z * c + x])
		out.append(top)
	return out
