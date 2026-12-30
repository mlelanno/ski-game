class_name WaterLake
extends RefCounted
## Un lac gelé : carte des distances à la rive, embouchures, trous ouverts, maillage et tronçons de berge.

const MAX_HOLES := 16
const THIN_AT := 0.36
const OPEN_AT := 0.72
const DRY := 0.8                     ## au-dessus du niveau, le fond est à sec

var name_ := ""
var level := 0.0
var lift := 0.0                      ## de combien le terrain dépasse au loin
var rings: Array[PackedVector2Array] = []
var rect := Rect2()
var px := 2.0
var w := 0
var h := 0
var data := PackedFloat32Array()     ## (rive, ouverture, piste) par point
var tex: ImageTexture
var material := ShaderMaterial.new()
var holes := PackedVector4Array()    ## x, z, rayon, rayon visé
var seed_ := 0
var node: MeshInstance3D
var stencil: Polygon2D               ## empreinte dans la découpe du terrain
var stencil_mat := ShaderMaterial.new()
var _arrays: Array = []
var _dried := false
var _edges: Array[PackedVector2Array] = []   ## rive réelle quand elle quitte le tracé (fond à sec, piste)


## Calculs seuls, sans toucher au rendu : plusieurs lacs avancent en même temps.
## `mouths` : Vector4(x, z, rayon, force) des arrivées d'eau. `pistes` : cellules de 8 m sous une piste.
func setup(d: Dictionary, st: StationData, mouths: Array[Vector4], pistes: Dictionary, id: int) -> void:
	seed_ = id
	name_ = d.get("name", "")
	for r: Array in d.rings:
		var line := PackedVector2Array()
		for p: Array in r:
			line.append(Vector2(p[0], p[1]))
		if line.size() > 3 and line[0].is_equal_approx(line[-1]):
			line.remove_at(line.size() - 1)
		if line.size() >= 3:
			rings.append(WaterMesh.smooth(line, true))
	rect = Rect2(rings[0][0], Vector2.ZERO)
	for p in rings[0]:
		rect = rect.expand(p)
	px = maxf(2.0, maxf(rect.size.x, rect.size.y) / 420.0)
	rect = rect.grow(px * 3.0 + 2.0)
	w = ceili(rect.size.x / px) + 1
	h = ceili(rect.size.y / px) + 1
	rect.size = Vector2(w, h) * px
	_distances()
	_levels(float(d.level), st)
	_mouths(mouths)
	if _pistes(st, pistes) or _dried:
		_trace()
	_arrays = _mesh()


## Fil principal : textures, matière et maillage.
func finish() -> void:
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBF, data.to_byte_array())
	img.convert(Image.FORMAT_RGBH)
	tex = ImageTexture.create_from_image(img)
	node = WaterMesh.instance(_arrays, material, false)
	_arrays = []
	var box := PackedVector2Array([rect.position, rect.position + Vector2(rect.size.x, 0), rect.end, rect.position + Vector2(0, rect.size.y)])
	stencil = Polygon2D.new()
	stencil.polygon = box
	stencil.texture = tex
	stencil.uv = PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)])
	stencil_mat.shader = load("res://shaders/decoupe_lac.gdshader")
	stencil.material = stencil_mat
	for m: ShaderMaterial in [material, stencil_mat]:
		m.set_shader_parameter("lake_tex", tex)
		m.set_shader_parameter("lake_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	material.set_shader_parameter("lift", lift)


func _at(i: int, j: int) -> Vector2:
	return rect.position + (Vector2(i, j) + Vector2(0.5, 0.5)) * px


## Distance signée à la rive : exacte près des bords, propagée de proche en proche ailleurs.
func _distances() -> void:
	var dist := PackedFloat32Array()
	dist.resize(w * h)
	dist.fill(1e9)
	var flips := PackedByteArray()   # parité du nombre de rives croisées sur la ligne
	flips.resize(w * h)
	for ring in rings:
		var n := ring.size()
		for k in n:
			var a := ring[k]
			var b := ring[(k + 1) % n]
			var lo := ((a.min(b) - rect.position) / px - Vector2(2.5, 2.5)).floor()
			var hi := ((a.max(b) - rect.position) / px + Vector2(2.5, 2.5)).ceil()
			for j in range(maxi(int(lo.y), 0), mini(int(hi.y), h)):
				for i in range(maxi(int(lo.x), 0), mini(int(hi.x), w)):
					var c := _at(i, j)
					var d := c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b))
					if d < dist[j * w + i]:
						dist[j * w + i] = d
			if a.y == b.y:
				continue
			for j in range(maxi(ceili((minf(a.y, b.y) - rect.position.y) / px - 0.5), 0), h):
				var y := rect.position.y + (j + 0.5) * px
				if y >= maxf(a.y, b.y):
					break
				var x := a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y)
				var i := ceili((x - rect.position.x) / px - 0.5)
				if i < w:
					flips[j * w + maxi(i, 0)] ^= 1
	_spread(dist)
	data.resize(w * h * 3)
	for j in h:
		var inside := 0
		for i in w:
			var k := j * w + i
			inside ^= flips[k]
			data[k * 3] = clampf(dist[k], 0.0, 400.0) * (1.0 if inside else -1.0)


func _spread(dist: PackedFloat32Array) -> void:
	var s := px
	var g := px * 1.4142
	for j in range(1, h):
		for i in range(1, w - 1):
			var k := j * w + i
			dist[k] = minf(dist[k], minf(minf(dist[k - 1], dist[k - w]) + s, minf(dist[k - w - 1], dist[k - w + 1]) + g))
	for j in range(h - 2, -1, -1):
		for i in range(w - 2, 0, -1):
			var k := j * w + i
			dist[k] = minf(dist[k], minf(minf(dist[k + 1], dist[k + w]) + s, minf(dist[k + w + 1], dist[k + w - 1]) + g))


## Niveau du fichier ; un barrage à moitié vide n'a d'eau que là où le relief est sous ce niveau.
func _levels(wanted: float, st: StationData) -> void:
	# L'eau ne dépasse jamais la rive basse, quelques points de barrage mis à part.
	var rim := PackedFloat32Array()
	for j in h:
		for i in w:
			var e := data[(j * w + i) * 3]
			if e < 0.0 and e > -px * 1.5:
				var p := _at(i, j)
				rim.append(st.height_at(p.x, p.y))
	rim.sort()
	var cap := rim[int(rim.size() * 0.05)] + 0.3 if not rim.is_empty() else wanted
	wanted = minf(wanted, cap)
	var found := PackedFloat32Array()
	var step := maxi(1, int(sqrt(w * h / 900.0)))
	for j in range(0, h, step):
		for i in range(0, w, step):
			if data[(j * w + i) * 3] > 0.0:
				var p := _at(i, j)
				found.append(st.height_at(p.x, p.y))
	if found.is_empty():
		found.append(wanted)
	found.sort()
	var wet := found.bsearch(wanted + DRY)
	if wet < found.size() * 0.04:   # niveau sans rapport avec le relief
		wanted = minf(found[found.size() / 10], cap + 0.3)
		wet = found.bsearch(wanted + DRY)
	level = wanted - 0.22
	lift = clampf(found[int(wet * 0.92)] - level, 0.2, 3.0)
	if wet < found.size():
		_dried = true
		_dry_out(wanted + DRY, st)


## Retire du lac le fond découvert, puis recalcule la distance à la nouvelle rive.
func _dry_out(limit: float, st: StationData) -> void:
	var wet := PackedByteArray()
	wet.resize(w * h)
	var over := PackedFloat32Array()   # hauteur au-dessus de la limite
	over.resize(w * h)
	for j in h:
		for i in w:
			var k := j * w + i
			if data[k * 3] > 0.0:
				var p := _at(i, j)
				over[k] = st.height_at(p.x, p.y) - limit
				wet[k] = int(over[k] < 0.0)
	var dist := PackedFloat32Array()
	dist.resize(w * h)
	for j in h:
		for i in w:
			var k := j * w + i
			var edge := 1e9
			for n: int in [k - 1 if i > 0 else k, k + 1 if i < w - 1 else k, k - w if j > 0 else k, k + w if j < h - 1 else k]:
				if wet[n] != wet[k]:   # la rive passe entre les deux points, au prorata du relief
					var gap := absf(over[k]) + absf(over[n])
					edge = minf(edge, px * (clampf(absf(over[k]) / gap, 0.08, 0.92) if over[k] * over[n] < 0.0 else 0.5))
			dist[k] = minf(absf(data[k * 3]) if wet[k] == int(data[k * 3] > 0.0) else 1e9, edge)
	_spread(dist)
	for k in w * h:
		data[k * 3] = clampf(dist[k], 0.0, 400.0) * (1.0 if wet[k] else -1.0)


func _mouths(mouths: Array[Vector4]) -> void:
	for m in mouths:
		var i0 := clampi(int((m.x - m.z - rect.position.x) / px), 0, w)
		var i1 := clampi(ceili((m.x + m.z - rect.position.x) / px), 0, w)
		var j0 := clampi(int((m.y - m.z - rect.position.y) / px), 0, h)
		var j1 := clampi(ceili((m.y + m.z - rect.position.y) / px), 0, h)
		for j in range(j0, j1):
			for i in range(i0, i1):
				var d := _at(i, j).distance_to(Vector2(m.x, m.y)) / m.z
				var k := (j * w + i) * 3 + 1
				data[k] = maxf(data[k], clampf(1.15 * (1.0 - d), 0.0, 1.0) * m.w)


func _pistes(st: StationData, pistes: Dictionary) -> bool:
	var found := false
	for j in h:
		for i in w:
			var k := (j * w + i) * 3
			if data[k] < -px * 2.0:
				continue
			var p := _at(i, j)
			if st.piste_distance(p.x, p.y) > -4.0 or pistes.has(Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))):
				data[k + 2] = 1.0
				found = true
	return found


## Contour de la glace visible : là où l'eau est assez basse et hors piste.
func _trace() -> void:
	var next := {}   # arête coupée -> (point, arête suivante) ; la glace reste du même côté
	for j in h - 1:
		for i in w - 1:
			var v := PackedFloat32Array()
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var k := ((j + o.y) * w + i + o.x) * 3
				v.append(minf(data[k], (0.5 - data[k + 2]) * px))
			if (v[0] > 0.0) == (v[1] > 0.0) and (v[1] > 0.0) == (v[2] > 0.0) and (v[2] > 0.0) == (v[3] > 0.0):
				continue
			var c := [_at(i, j), _at(i + 1, j), _at(i + 1, j + 1), _at(i, j + 1)]
			var ids := [Vector3i(i, j, 0), Vector3i(i + 1, j, 1), Vector3i(i, j + 1, 0), Vector3i(i, j, 1)]
			for e in 4:
				if v[e] > 0.0 and v[(e + 1) % 4] <= 0.0:     # sortie de la glace
					var g := (e + 1) % 4
					while not (v[g] <= 0.0 and v[(g + 1) % 4] > 0.0):
						g = (g + 1) % 4
					next[ids[e]] = [c[e].lerp(c[(e + 1) % 4], v[e] / (v[e] - v[(e + 1) % 4])), ids[g]]
	while not next.is_empty():
		var line := PackedVector2Array()
		var key: Vector3i = next.keys()[0]
		while next.has(key):
			line.append(next[key][0])
			var to: Vector3i = next[key][1]
			next.erase(key)
			key = to
		if line.size() >= 6:
			_edges.append(WaterMesh.smooth(line, true, 1))


func _mesh() -> Array:
	var step := maxf(clampf(maxf(rect.size.x, rect.size.y) / 24.0, 4.0, 24.0), maxf(rect.size.x, rect.size.y) / 110.0)
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	var known := {}
	for j in ceili(rect.size.y / step):
		for i in ceili(rect.size.x / step):
			var c := rect.position + (Vector2(i, j) + Vector2(0.5, 0.5)) * step
			if sample(c.x, c.y).x < -step * 0.75 - 2.0:
				continue
			var q := PackedInt32Array()
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var key := Vector2i(i, j) + o
				if not known.has(key):
					known[key] = verts.size()
					var p := rect.position + Vector2(key) * step
					verts.append(Vector3(p.x, level, p.y))
				q.append(known[key])
			idx.append_array([q[0], q[1], q[2], q[2], q[1], q[3]])
	if verts.is_empty():
		verts = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
		idx = PackedInt32Array([0, 1, 2])
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	norms.fill(Vector3.UP)
	return WaterMesh.pack(verts, norms, PackedColorArray(), PackedVector2Array(), idx)


## (distance à la rive, ouverture, piste), trous compris.
func sample(x: float, z: float) -> Vector3:
	var fx := clampf((x - rect.position.x) / px - 0.5, 0.0, w - 1.001)
	var fz := clampf((z - rect.position.y) / px - 0.5, 0.0, h - 1.001)
	var i := int(fx)
	var j := int(fz)
	fx -= i
	fz -= j
	var a := (j * w + i) * 3
	var b := a + w * 3
	var out := Vector3.ZERO
	for c in 3:
		out[c] = lerpf(lerpf(data[a + c], data[a + 3 + c], fx), lerpf(data[b + c], data[b + 3 + c], fx), fz)
	for o in holes:
		out.y = maxf(out.y, OPEN_AT + (o.z - Vector2(x - o.x, z - o.y).length()) * 0.30)
	return out


func open_hole(x: float, z: float, radius: float) -> void:
	if holes.size() >= MAX_HOLES:
		holes.remove_at(0)
	holes.append(Vector4(x, z, 0.35, radius))


## Vrai tant qu'un trou s'élargit.
func advance(delta: float) -> bool:
	var moving := false
	for i in holes.size():
		var o := holes[i]
		if o.z < o.w:
			o.z = minf(o.z + delta * maxf((o.w - o.z) * 6.0, 0.4), o.w)
			holes[i] = o
			moving = true
	if moving:
		var full := holes.duplicate()
		full.resize(MAX_HOLES)
		for m: ShaderMaterial in [material, stencil_mat]:
			m.set_shader_parameter("holes", full)
			m.set_shader_parameter("hole_count", holes.size())
	return moving


## Tronçons de rive d'environ 80 m, chargés près du joueur.
func shores() -> Array[WaterShore]:
	var out: Array[WaterShore] = []
	var lines := rings if _edges.is_empty() else _edges
	for r in lines.size():
		var ring := lines[r].duplicate()
		ring.append(ring[0])
		var pts := WaterMesh.resample(ring, 1.0)
		var i := 0
		while i < pts.size() - 1:
			var end := mini(i + 80, pts.size() - 1)
			if pts.size() - 1 - end < 12:
				end = pts.size() - 1
			var s := WaterShore.new()
			s.lake = self
			s.pts = pts.slice(maxi(i - 1, 0), mini(end + 2, pts.size()))
			s.seed_ = seed_ * 31 + r
			s.start = maxi(i - 1, 0)
			s.bound()
			out.append(s)
			i = end
	return out
