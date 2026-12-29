class_name Water
extends Node3D
## Lacs, torrents et cascades réels (water.json). Contrat : docs/DIRECTION.md, chapitre 8.
## Sans fichier, le jeu continue sans eau.

## `kind` : Kind. `strength` : 0..1. `pos` : point touché.
signal touched(kind: int, strength: float, pos: Vector3)

enum Kind { NONE, ICE, THIN, OPEN }


## Rempli par surface_at() ; le même objet sert à chaque appel, copier ce qu'on garde.
class Surface:
	var kind := Kind.NONE
	var height := 0.0
	var thickness := 0.0        ## épaisseur de glace (m)
	var flow := Vector2.ZERO    ## courant (m/s)
	var snow := 0.0             ## neige sur la glace, 0..1
	var depth := 0.0            ## profondeur d'eau (m)
	var lake: WaterLake         ## lac touché, sinon null


const MISFIT := 4.0                  ## écart toléré entre le tracé et le sol (m)
const LOAD_FAR := 270.0
const CELL := 64.0
const SKIM := 9.0               ## vitesse (m/s) où les skis portent sur l'eau

var station: StationData
var sky: SkyCycle
var snow: SnowField
var lakes: Array[WaterLake] = []
var reaches: Array[WaterReach] = []
var falls: Array[WaterFall] = []
var fx := WaterFx.new()
var cover := 0.5                ## part des lacs sous la neige

var mat_flow := ShaderMaterial.new()
var mat_far := ShaderMaterial.new()
var mat_live := ShaderMaterial.new()
var mat_bank := ShaderMaterial.new()
var mat_rock := ShaderMaterial.new()
var mat_ice := ShaderMaterial.new()
var mat_drape := ShaderMaterial.new()
var mat_floe := ShaderMaterial.new()

var _mats: Array[ShaderMaterial] = []
var _surface := Surface.new()
var _cells := {}                ## Vector2i(CELL) -> Array de lacs et de fenêtres
var _pieces: Array = []         ## berges, fenêtres et cascades chargées près du joueur
var _job := -1
var _building: Object
var _scan := 0
var _turn := 0
var _drift := PackedByteArray()
var _drift_n := 0
var _drift_axis := Vector2(0.93, 0.37).normalized()
var _strain := 0.0              ## fatigue de la glace mince sous le joueur
var _strain_pos := Vector2.ZERO
var _last_touch := 0
var _last_note := 0
var _last_crack := 0


func setup(data: StationData, cycle: SkyCycle, field: SnowField, terrain: Terrain) -> void:
	station = data
	sky = cycle
	snow = field
	_materials(terrain)
	var path := "%s/%s/water.json" % [StationData.ROOT, data.id]
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if doc is Dictionary:
		var pistes := _piste_cells()
		var lake_docs: Array = doc.get("lakes", [])
		var streams: Array = doc.get("streams", [])
		for d: Dictionary in doc.get("falls", []):
			var f := WaterFall.new()
			f.setup(d, falls.size() + 1)
			var drop := station.height_at(f.top.x, f.top.z) - station.height_at(f.bottom.x, f.bottom.z)
			if drop > 1.5 or Vector2(f.top.x - f.bottom.x, f.top.z - f.bottom.z).length() < 2.0:
				falls.append(f)
		_make_lakes(lake_docs, streams, pistes)
		_make_streams(streams, pistes)
	fx.setup(self)
	add_child(fx)
	_pieces.append_array(reaches)
	_pieces.append_array(falls)


func _materials(terrain: Terrain) -> void:
	mat_flow.shader = load("res://shaders/torrent.gdshader")
	mat_far.shader = mat_flow.shader
	mat_far.set_shader_parameter("distant", 1.0)
	mat_live.shader = mat_flow.shader
	mat_live.set_shader_parameter("upright", 1.0)
	mat_bank.shader = load("res://shaders/berge.gdshader")
	mat_rock.shader = load("res://shaders/glace_objet.gdshader")
	mat_ice.shader = mat_rock.shader
	mat_ice.set_shader_parameter("glassy", 1.0)
	mat_drape.shader = mat_rock.shader
	mat_drape.set_shader_parameter("glassy", 1.0)
	mat_floe.shader = mat_rock.shader
	mat_floe.set_shader_parameter("glassy", 1.0)
	mat_floe.set_shader_parameter("frost", 0.12)
	_mats = [mat_flow, mat_far, mat_live, mat_bank, mat_rock, mat_ice, mat_drape, mat_floe]
	var img := (load("res://textures/glace.png") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	_drift_n = 256
	var raw := img.get_data()
	_drift.resize(256 * 256)
	for i in 256 * 256:
		_drift[i] = raw[i * 4 + 3]
	set_all("glace_tex", load("res://textures/glace.png"))
	set_all("height_lin", terrain.height_tex)
	set_all("shade_map", terrain.maps.shade.get_texture())
	mat_drape.set_shader_parameter("facets", 0.0)
	set_all("surface_lin", ImageTexture.create_from_image(station.surface_image))
	set_all("relief_half", station.half)
	set_all("drift_axis", _drift_axis)
	var tint := Palette.station(station.id)
	set_all("snow_blue", tint.shade)
	set_all("snow_col", Palette.SNOW_LIT)
	set_all("forest_col", Palette.SPRUCE)
	set_all("stone_col", tint.rock_a)


func set_all(param: String, value: Variant) -> void:
	for m in _mats:
		m.set_shader_parameter(param, value)


## Cellules de 8 m touchées par le tracé d'une piste ou d'un itinéraire.
func _piste_cells() -> Dictionary:
	var out := {}
	for p: Dictionary in station.doc.pistes:
		for l: Array in p.lines:
			for i in l.size() - 1:
				var a := Vector2(l[i][0], l[i][1])
				var b := Vector2(l[i + 1][0], l[i + 1][1])
				var n := maxi(1, ceili(a.distance_to(b) / 4.0))
				for k in n + 1:
					var q := a.lerp(b, k / float(n)) / 8.0
					for o: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
						out[Vector2i((q + o).floor())] = true
	return out


func _index(o: Object, r: Rect2) -> void:
	for j in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
		for i in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
			var key := Vector2i(i, j)
			if not _cells.has(key):
				_cells[key] = []
			_cells[key].append(o)


func _make_lakes(docs: Array, streams: Array, pistes: Dictionary) -> void:
	var boxes: Array[Rect2] = []
	for s: Dictionary in streams:
		var r := Rect2(s.line[0][0], s.line[0][2], 0, 0) if not s.line.is_empty() else Rect2()
		for p: Array in s.line:
			r = r.expand(Vector2(p[0], p[2]))
		boxes.append(r.grow(8.0))
	var made: Array[WaterLake] = []
	var jobs: Array[Callable] = []
	for d: Dictionary in docs:
		if d.rings.is_empty() or d.rings[0].size() < 4:
			continue
		var box := Rect2(d.rings[0][0][0], d.rings[0][0][1], 0, 0)
		var ring := PackedVector2Array()
		for p: Array in d.rings[0]:
			ring.append(Vector2(p[0], p[1]))
			box = box.expand(ring[-1])
		if box.get_area() < 60.0:
			continue
		var mouths: Array[Vector4] = []
		for n in streams.size():
			var s: Dictionary = streams[n]
			if s.intermittent or not boxes[n].intersects(box):
				continue
			var line: Array = s.line
			var was := false
			for i in line.size():
				var p := Vector2(line[i][0], line[i][2])
				if not box.grow(8.0).has_point(p):
					was = false
					continue
				var now := Geometry2D.is_point_in_polygon(p, ring)
				var ends := i == line.size() - 1 and not now and _near_ring(p, ring) < 8.0
				if (now and not was and i > 0) or ends:   # l'eau qui arrive garde un passage ouvert
					var at := _nearest_on(p, ring)
					mouths.append(Vector4(at.x, at.y, 26.0 if s.kind == "river" else 8.5, 1.0))
				elif was and not now:                    # la sortie amincit seulement la glace
					var at := _nearest_on(p, ring)
					mouths.append(Vector4(at.x, at.y, 16.0 if s.kind == "river" else 6.0, 1.0 if s.kind == "river" else 0.6))
				was = now
		var l := WaterLake.new()
		made.append(l)
		jobs.append(l.setup.bind(d, station, mouths, pistes, made.size()))
	if jobs.is_empty():
		return
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(i: int) -> void: jobs[i].call(), jobs.size()))
	for l in made:
		l.finish()
		l.material.shader = load("res://shaders/ice.gdshader")
		for key: String in ["glace_tex", "height_lin", "shade_map", "surface_lin", "relief_half", "drift_axis", "snow_blue", "snow_col", "forest_col", "stone_col"]:
			l.material.set_shader_parameter(key, mat_flow.get_shader_parameter(key))
		_mats.append(l.material)
		add_child(l.node)
		lakes.append(l)
		_index(l, l.rect)
		_pieces.append_array(l.shores())


static func _nearest_on(p: Vector2, ring: PackedVector2Array) -> Vector2:
	var best := ring[0]
	for i in ring.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, ring[i], ring[i + 1])
		if q.distance_squared_to(p) < best.distance_squared_to(p):
			best = q
	return best


static func _near_ring(p: Vector2, ring: PackedVector2Array) -> float:
	return _nearest_on(p, ring).distance_to(p)


## Où l'eau se montre : souvent sur les rivières, rarement sur les ruisseaux, jamais sous une piste.
func _make_streams(docs: Array, pistes: Dictionary) -> void:
	var far_ := {"v": PackedVector3Array(), "c": PackedColorArray(), "u": PackedVector2Array(), "i": PackedInt32Array()}
	var homes := {}
	for b: Array in station.doc.buildings:
		var turn := Transform2D(float(b[4]), Vector2(b[0], b[1]))
		for i in range(-ceili(b[2] / 12.0), ceili(b[2] / 12.0) + 1):
			for j in range(-ceili(b[3] / 12.0), ceili(b[3] / 12.0) + 1):
				homes[Vector2i((turn * Vector2(i * 6.0, j * 6.0) / 16.0).floor())] = true
	for n in docs.size():
		var s: Dictionary = docs[n]
		if s.intermittent or s.line.size() < 2:
			continue
		var raw := PackedVector2Array()
		var wrong := {}   # tracé loin du sol mesuré : on n'y montre pas d'eau
		for k in s.line.size():
			var p: Array = s.line[k]
			raw.append(Vector2(p[0], p[2]))
			if absf(float(p[1]) - station.height_at(p[0], p[2])) > MISFIT:
				for o in [maxi(k - 1, 0), mini(k + 1, s.line.size() - 1)]:
					var b := Vector2(s.line[o][0], s.line[o][2])
					for j in ceili(raw[k].distance_to(b) / 4.0) + 1:
						wrong[Vector2i((raw[k].move_toward(b, j * 4.0) / 8.0).floor())] = true
		var pts := WaterMesh.resample(WaterMesh.smooth(raw, false, 1), 1.0)
		var width := clampf(float(s.width), 1.6, 50.0)
		var river: bool = s.kind == "river" or width > 7.0
		var most := 90 if river else 21
		var from := -1
		var low := 0.0
		for i in range(0, pts.size() + 5, 5):
			var open := i < pts.size() - 4 and not wrong.has(Vector2i((pts[i] / 8.0).floor())) and _can_open(pts[i], pts[mini(i + 5, pts.size() - 1)], width, i, n, river, pistes, homes)
			var ground := station.height_at(pts[mini(i, pts.size() - 1)].x, pts[mini(i, pts.size() - 1)].y)
			if from >= 0 and ground > low + 1.8:   # le relief mesuré remonte : pas de tranchée pour l'eau
				open = false
			low = minf(low, ground) if from >= 0 else ground
			if open and from < 0:
				from = i
			if from >= 0 and (not open or i - from >= most):
				if i - from >= (15 if river else 7):
					_add_reach(pts.slice(from, mini(i + 1, pts.size())), width, river, n * 977 + from, far_)
				from = -1
	if not far_.i.is_empty():
		var norms := PackedVector3Array()
		norms.resize(far_.v.size())
		norms.fill(Vector3.UP)
		var node := WaterMesh.instance(WaterMesh.pack(far_.v, norms, far_.c, far_.u, far_.i), mat_far, false)
		add_child(node)


func _can_open(a: Vector2, b: Vector2, width: float, i: int, n: int, river: bool, pistes: Dictionary, homes: Dictionary) -> bool:
	if not station.inside(a.x, a.y, 40.0):
		return false
	var below := _under_fall(a)
	if WaterMesh.noise(i / (34.0 if river else 14.0), n) < (0.20 if river else 0.74) and not below:
		return false
	var margin := width * 0.5 + 5.0
	for o: Vector2 in [Vector2.ZERO, Vector2(margin, 0), Vector2(-margin, 0), Vector2(0, margin), Vector2(0, -margin)]:
		var q := a + o
		if station.piste_distance(q.x, q.y) > -4.0 or pistes.has(Vector2i((q / 8.0).floor())) or homes.has(Vector2i((q / 16.0).floor())):
			return false
	for l: Object in _cells.get(Vector2i((a / CELL).floor()), []):
		if l is WaterLake and (l as WaterLake).sample(a.x, a.y).x > -2.0 and (l as WaterLake).rect.has_point(a):
			return false
	var h := station.height_at(a.x, a.y)
	if (h - station.height_at(b.x, b.y)) / maxf(a.distance_to(b), 1.0) > (0.75 if width < 12.0 else 0.20):
		return false
	var side := (b - a).normalized().orthogonal() * (width * 0.5 + 0.5)
	return absf(station.height_at(a.x + side.x, a.y + side.y) - station.height_at(a.x - side.x, a.y - side.y)) < 0.8 + width * 0.22


func _under_fall(p: Vector2) -> bool:
	for f in falls:
		if p.distance_to(Vector2(f.bottom.x, f.bottom.z)) < 16.0:
			return true
	return false


func _add_reach(axis: PackedVector2Array, width: float, river: bool, seed_: int, far_: Dictionary) -> void:
	var r := WaterReach.new()
	r.axis = axis
	r.width = width
	r.river = river
	r.seed_ = seed_
	r.plunge = _under_fall(axis[0])
	r.bound()
	reaches.append(r)
	_index(r, Rect2(r.center - Vector2.ONE * r.radius, Vector2.ONE * r.radius * 2.0))
	if not river:
		return
	var base: int = far_.v.size()
	var last := (axis.size() - 1) / 6
	for k in last + 1:
		var i := mini(k * 6, axis.size() - 1)
		var t := (axis[mini(i + 1, axis.size() - 1)] - axis[maxi(i - 1, 0)]).normalized()
		var side := Vector2(t.y, -t.x) * width * (0.5 if k > 0 and k < last else 0.12)
		for u: float in [1.0, 0.0, -1.0]:
			var p := axis[i] + side * u
			far_.v.append(Vector3(p.x, station.height_at(p.x, p.y), p.y))
			far_.c.append(Color(0.22, 0.4, absf(u), 1.0))
			far_.u.append(Vector2(u * width * 0.5, i))
		if k < last:
			var o := base + k * 3
			far_.i.append_array([o, o + 3, o + 1, o + 1, o + 3, o + 4, o + 1, o + 4, o + 2, o + 2, o + 4, o + 5])


## Sommet visible de la neige à cet endroit.
func snow_top(p: Vector2) -> float:
	var y := station.height_at(p.x, p.y)
	return y + float(snow.call("relief_at", p.x, p.y)) if snow and snow.has_method("relief_at") else y


# ---------------------------------------------------------------- contrat

func surface_at(x: float, z: float) -> Surface:
	var s := _surface
	s.kind = Kind.NONE
	s.thickness = 0.0
	s.flow = Vector2.ZERO
	s.snow = 0.0
	s.depth = 0.0
	s.lake = null
	for o: Object in _cells.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		if o is WaterReach:
			var r := o as WaterReach
			if Vector2(x, z).distance_squared_to(r.center) > r.radius * r.radius:
				continue
			r.profile(station)
			var i := r.index_at(x, z)
			if i >= 0:
				s.kind = Kind.OPEN
				s.height = r.y[i]
				s.flow = r.dir[i] * r.speed[i]
				s.depth = 0.18 + minf(r.width * 0.06, 0.6)
				return s
		else:
			var l := o as WaterLake
			if not l.rect.has_point(Vector2(x, z)):
				continue
			var v := l.sample(x, z)
			if v.x <= 0.0 or v.z > 0.5:   # hors du lac, ou sous une piste damée
				continue
			s.height = l.level
			s.lake = l
			s.kind = Kind.OPEN if v.y > WaterLake.OPEN_AT else (Kind.THIN if v.y > WaterLake.THIN_AT else Kind.ICE)
			if s.kind == Kind.OPEN:
				s.height -= 0.04
				s.depth = clampf(0.25 + v.x * 0.06, 0.25, 0.9)
			else:
				s.thickness = lerpf(0.55, 0.05, smoothstep(0.0, 0.7, v.y))
				s.snow = snow_on(x, z, v)
			return s
	s.height = station.height_at(x, z)
	return s


## Neige sur la glace : même tirage que ice.gdshader.
func snow_on(x: float, z: float, v: Vector3) -> float:
	var q := Vector2(x * _drift_axis.x + z * _drift_axis.y, -x * _drift_axis.y + z * _drift_axis.x)
	var d := _drift_at(q / Vector2(1100, 640)) * 0.42 + _drift_at(q / Vector2(330, 150)) * 0.38 + _drift_at(q / Vector2(74, 37) + Vector2(0.37, 0.37)) * 0.20
	var line := 1.0 - cover - exp(-v.x / 2.2) * 0.22 + smoothstep(0.34, 0.66, v.y) * 0.5
	return smoothstep(line - 0.02, line + 0.03, d)


func _drift_at(uv: Vector2) -> float:
	return _drift[posmod(floori(uv.y * _drift_n), _drift_n) * _drift_n + posmod(floori(uv.x * _drift_n), _drift_n)] / 255.0


## Point de berge sec le plus proche, pour y reposer le joueur.
func bank_near(x: float, z: float) -> Vector3:
	var p := Vector2(x, z)
	for o: Object in _cells.get(Vector2i((p / CELL).floor()), []):
		if o is WaterReach:
			(o as WaterReach).profile(station)
			var i: int = (o as WaterReach).index_at(x, z)
			if i >= 0:
				p = (o as WaterReach).bank_point(i, x, z)
		else:
			var l := o as WaterLake
			for k in 60:   # on remonte la carte des distances jusqu'à la rive, ou jusqu'à la glace épaisse
				var v := l.sample(p.x, p.y)
				if not l.rect.has_point(p) or v.x < -1.2 or (v.y < 0.2 and v.x > 0.0):
					break
				var g := Vector2(l.sample(p.x + 0.5, p.y).x - l.sample(p.x - 0.5, p.y).x, l.sample(p.x, p.y + 0.5).x - l.sample(p.x, p.y - 0.5).x)
				p -= (g.normalized() if g.length_squared() > 1e-6 else Vector2.RIGHT) * 0.7
	var s := surface_at(p.x, p.y)
	return Vector3(p.x, s.height, p.y)


## À appeler tant que les skis touchent la surface. `weight` : appui en g, plus fort à la réception.
func touch(pos: Vector3, velocity: Vector3, weight: float) -> void:
	var s := surface_at(pos.x, pos.z)
	if s.kind == Kind.NONE:
		return
	var now := Time.get_ticks_msec()
	var dt := clampf((now - _last_touch) / 1000.0, 0.0, 0.05)
	_last_touch = now
	var p := Vector2(pos.x, pos.z)
	var flat := Vector2(velocity.x, velocity.z)
	var v := flat.length()
	var at := Vector3(pos.x, s.height, pos.z)
	match s.kind:
		Kind.OPEN:
			# En vitesse les skis portent : la vague est longue et basse. Lent, elle est creuse.
			var skim := smoothstep(SKIM * 0.6, SKIM * 1.2, v)
			fx.ripple(p, lerpf(0.34, 0.55, skim), -clampf(0.015 + v * 0.006, 0.0, 0.055) * minf(weight, 3.0) * lerpf(1.0, 0.6, skim))
			fx.push_floes(p, flat, minf(0.05 + v * 0.02, 0.4) * weight)
			if weight > 1.7:
				fx.ripple(p, 1.0, -0.14 * minf(weight - 1.0, 2.0))
			if now - _last_note > 90 or weight > 1.7:
				_last_note = now
				touched.emit(Kind.OPEN, clampf(v / 16.0 + (weight - 1.0) * 0.4, 0.05, 1.0), at)
		Kind.ICE:
			if weight > 1.45 and now - _last_crack > 350:
				_last_crack = now
				var power := clampf((weight - 1.2) / 2.2, 0.12, 1.0) * (1.0 - s.snow * 0.6)
				fx.crack(at, power, s.lake)
				touched.emit(Kind.ICE, power, at)
		Kind.THIN:
			_on_thin(s, at, p, v, weight, dt, now)


## La glace mince prévient, se fend, puis s'ouvre ; passer vite la charge moins longtemps.
func _on_thin(s: Surface, at: Vector3, p: Vector2, v: float, weight: float, dt: float, now: int) -> void:
	if p.distance_to(_strain_pos) > 2.5:
		_strain *= 0.45
		_strain_pos = p
	var before := _strain
	_strain += dt * weight * lerpf(1.5, 0.35, clampf(v / 14.0, 0.0, 1.0)) * (0.10 / maxf(s.thickness, 0.05)) + maxf(weight - 1.6, 0.0) * 0.5
	for mark: float in [0.25, 0.6]:
		if before < mark and _strain >= mark:
			_last_crack = now
			fx.crack(at, mark * 0.7, s.lake)
			touched.emit(Kind.THIN, mark, at)
	if _strain < 1.0:
		return
	_strain = 0.0
	break_ice(at, clampf(1.1 + weight * 0.35, 1.3, 2.4))


## Ouvre la glace à cet endroit : trou, plaques qui basculent, éclaboussures.
func break_ice(at: Vector3, radius: float) -> void:
	for o: Object in _cells.get(Vector2i(floori(at.x / CELL), floori(at.z / CELL)), []):
		if o is WaterLake and (o as WaterLake).sample(at.x, at.z).x > 0.0:
			var l := o as WaterLake
			fx.crack(at, 0.8, l)
			fx.clear_cracks(Vector2(at.x, at.z), radius * 0.95)
			l.open_hole(at.x, at.z, radius)
			for i in 6:
				var a := TAU * i / 6.0 + randf_range(-0.3, 0.3)
				var d := radius * (0.62 if i > 0 else 0.0)
				fx.add_floe(Vector3(at.x + cos(a) * d, l.level - 0.05, at.z + sin(a) * d), radius * randf_range(0.24, 0.42), l, null)
			fx.push_floes(Vector2(at.x, at.z), Vector2.ZERO, 0.7)
			fx.splash(at, 1.0, false)
			fx.splash(at, 0.8, true)
			fx.ripple(Vector2(at.x, at.z), 1.1, -0.35)
			touched.emit(Kind.OPEN, 1.0, at)
			return


# ---------------------------------------------------------------- vie

func set_quality(q: int) -> void:
	fx.ripples_on = q > 0


func advance(delta: float, focus: Vector3) -> void:
	_weather(delta)
	for l in lakes:
		if not l.holes.is_empty() and l.advance(delta):
			fx.redraw_cut()
	fx.advance(delta, focus)


## Suit la caméra, même quand le jeu est en pause (mode photo).
func update_view(cam: Camera3D) -> void:
	var eye := Vector2(cam.global_position.x, cam.global_position.z)
	_stream_pieces(eye)
	fx.advance_cut(eye)
	_paint()


## La neige recouvre la glace en quelques minutes ; le vent la dégage ensuite.
func _weather(delta: float) -> void:
	var gusts := 3.0
	if sky.has_method("mean_wind"):
		gusts = (sky.call("mean_wind") as Vector2).length()
	var fall := sky.snowfall()
	var goal := lerpf(clampf(0.56 - gusts * 0.018, 0.30, 0.56), 0.86, smoothstep(0.1, 0.8, fall))
	cover = move_toward(cover, goal, delta * (0.004 if fall > 0.1 else 0.0008 + gusts * 0.00012))


## Reflets : ciel, soleil et neige suivent l'heure. Quelques matières par image suffisent.
func _paint() -> void:
	var m := sky.env.sky.sky_material as ShaderMaterial
	var zenith: Color = m.get_shader_parameter("zenith")
	var horizon: Color = m.get_shader_parameter("horizon")
	var dir: Vector3 = m.get_shader_parameter("sun_dir")
	for i in mini(12, _mats.size()):
		_turn = (_turn + 1) % _mats.size()
		_paint_one(_mats[_turn], zenith, horizon, dir)
	fx.set_light(clampf(horizon.get_luminance() * 1.1, 0.06, 1.0), horizon.lerp(Color.WHITE, 0.35 * horizon.get_luminance()))


func _paint_one(m: ShaderMaterial, zenith: Color, horizon: Color, dir: Vector3) -> void:
	m.set_shader_parameter("sky_zenith", zenith)
	m.set_shader_parameter("sky_horizon", horizon)
	m.set_shader_parameter("sun_dir", dir)
	m.set_shader_parameter("cover", cover)


## Charge et libère les pièces détaillées autour de la caméra, une à la fois.
func _stream_pieces(eye: Vector2) -> void:
	if _job >= 0:
		if not WorkerThreadPool.is_task_completed(_job):
			return
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		_finish(_building)
	if Time.get_ticks_msec() < _scan:
		return
	var best: Object
	var near := LOAD_FAR
	for p: Object in _pieces:
		var d: float = eye.distance_to(p.center) - p.radius
		if p.node:
			if d > LOAD_FAR * 1.2:
				p.node.queue_free()
				p.node = null
				fx.redraw_cut()
		elif d < near:
			near = d
			best = p
	if best == null:
		_scan = Time.get_ticks_msec() + 300
		return
	best.prepare(self)
	_building = best
	_job = WorkerThreadPool.add_task(best.build)


func _finish(p: Object) -> void:
	p.finish(self)
	add_child(p.node)
	fx.redraw_cut()
	if p is WaterReach and (p as WaterReach).river:
		var r := p as WaterReach
		for i in 2:
			var k := randi_range(2, r.axis.size() - 3)
			fx.add_floe(Vector3(r.axis[k].x, r.y[k], r.axis[k].y), randf_range(0.22, 0.42), null, r)


## Charge tout de suite ce qui entoure un point (captures et tests).
func load_around(at: Vector3, distance := 200.0) -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		_finish(_building)
	for p: Object in _pieces:
		if p.node == null and Vector2(at.x, at.z).distance_to(p.center) - p.radius < distance:
			p.prepare(self)
			p.build()
			_finish(p)


func _exit_tree() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
