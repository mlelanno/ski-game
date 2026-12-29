class_name WaterReach
extends RefCounted
## Fenêtre d'eau vive entre deux ponts de neige : profil du courant, berges, rochers et glaçons.

const STEP := 1.0

var axis := PackedVector2Array()     ## ligne réelle (OpenStreetMap), un point par mètre environ
var width := 2.0
var river := false
var plunge := false                  ## bassin au pied d'une cascade
var seed_ := 0
var center := Vector2.ZERO
var radius := 0.0
var node: Node3D
var busy := false
var out_arrays := {}
var stencil: Polygon2D

var ready_ := false                  ## profil calculé
var left := PackedFloat32Array()     ## demi-largeurs
var right := PackedFloat32Array()
var dir := PackedVector2Array()
var y := PackedFloat32Array()        ## niveau de l'eau
var speed := PackedFloat32Array()
var foam := PackedFloat32Array()
var _tops_l := PackedVector3Array()
var _tops_r := PackedVector3Array()
var _rocks: Array[Transform3D] = []
var _blocks: Array[Transform3D] = []
var _icicles: Array[Transform3D] = []


func bound() -> void:
	var r := Rect2(axis[0], Vector2.ZERO)
	for p in axis:
		r = r.expand(p)
	center = r.get_center()
	radius = r.size.length() * 0.5 + width


## Fil principal : profil réel du courant à partir du relief.
func profile(st: StationData) -> void:
	if ready_:
		return
	ready_ = true
	var n := axis.size()
	left.resize(n)
	right.resize(n)
	y.resize(n)
	speed.resize(n)
	foam.resize(n)
	dir.resize(n)
	var depth := 0.36 + minf(width * 0.07, 0.45)
	var low := PackedFloat32Array()
	low.resize(n)
	for i in n:
		var t := (axis[mini(i + 1, n - 1)] - axis[maxi(i - 1, 0)]).normalized()
		dir[i] = t
		var ends := minf(i, n - 1 - i) / (width * 0.55 + 1.6)
		var taper := sqrt(clampf(ends * (2.0 - minf(ends, 1.0)), 0.0, 1.0))
		var half := width * 0.5 * (0.90 + 0.20 * WaterMesh.noise(i / 9.0, seed_)) * taper
		left[i] = half * (0.92 + 0.16 * WaterMesh.noise(i / 5.3, seed_ + 1))
		right[i] = half * (0.92 + 0.16 * WaterMesh.noise(i / 5.3, seed_ + 2))
		var side := Vector2(t.y, -t.x)
		var a := axis[i] + side * maxf(left[i], 0.4)
		var b := axis[i] - side * maxf(right[i], 0.4)
		low[i] = minf(st.height_at(axis[i].x, axis[i].y), minf(st.height_at(a.x, a.y), st.height_at(b.x, b.y)))
	# L'eau ne remonte jamais, et ne s'enfonce pas sous un relief mal mesuré.
	var level := low[0] - depth
	for i in n:
		level = maxf(minf(level, low[i] - depth), low[i] - 6.0)
		y[i] = level
	# Bassins et ruptures : l'eau tombe d'un coup puis se repose. Marches douces sur un filet ou une large rivière.
	var rough := clampf(1.0 - (width - 11.0) / 18.0, 0.12, 1.0) * clampf(width / 5.0, 0.45, 1.0)
	var i0 := 0
	var k := 0
	while i0 < n - 1:
		var i1 := mini(i0 + 3 + int(WaterMesh.noise(k * 1.7, seed_ + 5) * (4.0 + width * 0.7)), n - 1)
		var ya := y[i0]
		var yb := y[i1]
		var drop := ya - yb
		var slope := drop / (i1 - i0)
		for i in range(i0, i1 + (1 if i1 == n - 1 else 0)):
			var t := float(i - i0) / (i1 - i0)
			var cut := lerpf(t, smoothstep(0.0, 0.34, t), rough)
			if drop > 0.16:
				y[i] = lerpf(ya, yb, 0.12 * t + 0.88 * cut)
				foam[i] = clampf(drop * 1.5, 0.15, 1.0) * sqrt(rough) * (1.0 - smoothstep(0.35, 0.95, t))
			speed[i] = clampf(7.5 * sqrt(maxf(slope, 0.0008)) * lerpf(1.25, 0.8, t), 0.3, 4.5)
		i0 = i1
		k += 1
	if plunge:
		for i in mini(7, n):
			foam[i] = maxf(foam[i], 1.0 - i / 7.0)


func prepare(water: Water) -> void:
	profile(water.station)
	var n := axis.size()
	_tops_l.resize(n)
	_tops_r.resize(n)
	for i in n:
		var side := Vector2(dir[i].y, -dir[i].x)
		var a := axis[i] + side * left[i]
		var b := axis[i] - side * right[i]
		_tops_l[i] = Vector3(water.snow_top(a), water.snow_top(a + side * 1.9), water.snow_top(a + side * 1.05))
		_tops_r[i] = Vector3(water.snow_top(b), water.snow_top(b - side * 1.9), water.snow_top(b - side * 1.05))


func build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	_scatter(rng)
	var n := axis.size()
	# Berge : une seule boucle, rive gauche à l'aller, rive droite au retour.
	var edge := PackedVector2Array()
	var out_dir := PackedVector2Array()
	var tops := PackedVector3Array()
	var foot := PackedFloat32Array()
	for i in n:
		var side := Vector2(dir[i].y, -dir[i].x)
		edge.append(axis[i] + side * left[i])
		out_dir.append((side - dir[i] * _end(i)).normalized())
		tops.append(_tops_l[i])
		foot.append(y[i])
	for i in range(n - 2, 0, -1):
		var side := Vector2(dir[i].y, -dir[i].x)
		edge.append(axis[i] - side * right[i])
		out_dir.append((-side - dir[i] * _end(i)).normalized())
		tops.append(_tops_r[i])
		foot.append(y[i])
	var bank := WaterMesh.bank(edge, out_dir, tops, foot, true, 0.95 if river else 0.5, seed_)
	_hang(bank[Mesh.ARRAY_VERTEX], rng)
	out_arrays = {"bank": bank, "water": _water()}


## +1 à l'amont, -1 à l'aval : les bouts de la fenêtre regardent vers la terre.
func _end(i: int) -> float:
	var n := axis.size()
	var span := width * 0.5 + 1.2
	return 2.0 * (clampf(1.0 - i / span, 0.0, 1.0) - clampf(1.0 - (n - 1 - i) / span, 0.0, 1.0))


func _water() -> Array:
	var n := axis.size()
	var m := clampi(int(width / 0.45) + 1, 8, 33)
	var sub := 3 if width < 5.0 else (2 if width < 9.0 else 1)
	var rows := (n - 1) * sub + 1
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var deep := PackedVector2Array()
	for row in rows:
		var f := row / float(sub)
		var i := mini(int(f), n - 2)
		var part := f - i
		var flow := dir[i].lerp(dir[i + 1], part).normalized()
		var side := Vector2(flow.y, -flow.x)
		var mid := axis[i].lerp(axis[i + 1], part)
		var l := lerpf(left[i], left[i + 1], part)
		var r_ := lerpf(right[i], right[i + 1], part)
		var lit := smoothstep(0.0, 1.5, minf(f, n - 1 - f))
		for c in m:
			var u := c / float(m - 1)
			var x := lerpf(l + 0.35, -r_ - 0.35, u)
			var p := mid + side * x
			# La rupture dessine une langue irrégulière, jamais une marche droite.
			var bow := (1.0 - pow(u * 2.0 - 1.0, 2.0)) * (WaterMesh.noise(u * 2.7 + f * 0.13, seed_ + 8) - 0.30) * clampf(width * 0.6, 1.0, 2.6)
			var white := _along(foam, f + bow)
			var level := _along(y, f + bow)
			for r in _rocks:   # collerette et sillage derrière chaque rocher
				var q := p - Vector2(r.origin.x, r.origin.z)
				var size := r.basis.x.length()
				var down := q.dot(flow)
				var across := absf(q.dot(side))
				if down > -size * 1.6 and down < 4.5 and across < size * 2.0:
					var wake := exp(-pow(across / (size * (0.8 + maxf(down, 0.0) * 0.22)), 2.0)) * exp(-maxf(down - size, 0.0) * 0.6)
					white = maxf(white, wake * clampf(0.35 + speed[i] * 0.3, 0.0, 0.95))
			verts.append(Vector3(p.x, level, p.y))
			uvs.append(Vector2(x, f * STEP))
			deep.append(Vector2(maxf(lerpf(_tops_l[i].x, _tops_r[i].x, u) - level, 0.0), smoothstep(3.0, 7.5, width)))
			cols.append(Color(white, speed[i] / 5.0, pow(absf(u * 2.0 - 1.0), 3.0), lit))
	var a := WaterMesh.grid(verts, cols, uvs, rows, m)
	a[Mesh.ARRAY_TEX_UV2] = deep
	return a


static func _along(list: PackedFloat32Array, f: float) -> float:
	f = clampf(f, 0.0, list.size() - 1.001)
	return lerpf(list[int(f)], list[int(f) + 1], f - int(f))


func _scatter(rng: RandomNumberGenerator) -> void:
	_rocks.clear()
	_blocks.clear()
	var n := axis.size()
	var i := 1.0
	while i < n - 1:
		var k := int(i)
		var half := minf(left[k], right[k])
		var side := Vector2(dir[k].y, -dir[k].x)
		if half > 0.5:
			var rush := foam[k] > 0.2
			var u := rng.randf_range(-1.0, 1.0)
			if not rush and rng.randf() < 0.6:
				u = signf(u) * rng.randf_range(0.7, 1.05)
			var size := rng.randf_range(0.24, 0.72) * clampf(width * 0.30, 0.65, 1.7) * (1.15 if rush else 1.0)
			var p := axis[k] + side * u * (left[k] if u > 0.0 else right[k])
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.12))
			_rocks.append(Transform3D(b.scaled(Vector3(size, size * rng.randf_range(0.75, 1.15), size)), Vector3(p.x, y[k] - size * 0.04, p.y)))
			if rng.randf() < 0.22:
				var q := axis[k] + side * signf(-u) * half * 0.86
				_blocks.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.25, 0.55)), Vector3(q.x, y[k] + 0.03, q.y)))
		i += rng.randf_range(0.7, 2.4) if river else rng.randf_range(1.2, 3.6)


## Glaçons pendus sous les corniches, au creux exact du surplomb.
func _hang(bank: PackedVector3Array, rng: RandomNumberGenerator) -> void:
	_icicles.clear()
	var n := axis.size()
	for j in range(2, n - 2):
		for s: float in [1.0, -1.0]:
			if rng.randf() > 0.72:
				continue
			var o := (j if s > 0.0 else 2 * n - 2 - j) * WaterMesh.BANK_ROWS
			var nose := bank[o + 4]
			var under := bank[o + 5]
			var wall := bank[o + 6]
			var tall := under.y - y[j]
			if tall < 0.35 or Vector2(nose.x - wall.x, nose.z - wall.z).length() < 0.14:
				continue
			var side := Vector2(dir[j].y, -dir[j].x) * s
			var size := minf(tall * 0.7, 0.75) * rng.randf_range(0.4, 1.0)
			var x := Vector3(side.y, 0.0, -side.x)   # le long de la corniche, incliné avec elle
			var run := bank[o + 5 + WaterMesh.BANK_ROWS] - bank[o + 5 - WaterMesh.BANK_ROWS]
			var flat := run.dot(x)
			if absf(flat) < 0.2:
				continue
			x.y = clampf(run.y / flat, -1.0, 1.0)
			_icicles.append(Transform3D(Basis(x * size, Vector3.UP * size, Vector3(side.x, 0.0, side.y) * size), under.lerp(nose, 0.35) + Vector3.UP * 0.03))


func finish(water: Water) -> void:
	node = Node3D.new()
	node.add_child(WaterMesh.instance(out_arrays.water, water.mat_flow, false))
	node.add_child(WaterMesh.instance(out_arrays.bank, water.mat_bank))
	out_arrays = {}
	var half := _rocks.size() / 2
	_multi(_rocks.slice(0, half), "rocher_%d" % (1 + seed_ % 5), water.mat_rock)
	_multi(_rocks.slice(half), "rocher_%d" % (1 + (seed_ / 5 + 2 + seed_) % 5), water.mat_rock)
	_multi(_blocks, "bloc_%d" % (1 + seed_ % 2), water.mat_ice)
	_multi(_icicles, "stalactites_%d" % (1 + seed_ % 2), water.mat_ice)


func _multi(xf: Array[Transform3D], model: String, material: Material) -> void:
	if not xf.is_empty():
		var m := MeshKit.multi(WaterMesh.model(model), xf, PackedColorArray(), material)
		m.visibility_range_end = 220.0
		node.add_child(m)


## Empreinte dans la découpe du terrain ; la couleur porte le courant.
func draw_stencil() -> Polygon2D:
	if stencil == null:
		stencil = Polygon2D.new()
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var n := axis.size()
		for k in n * 2 - 2:
			var i := k if k < n else 2 * n - 2 - k
			var side := Vector2(dir[i].y, -dir[i].x)
			pts.append(axis[i] + side * (left[i] if k < n else -right[i]))
			var f := dir[i] * speed[i] / 10.0
			cols.append(Color(1.0, 0.5 + f.x, 0.5 + f.y))
		stencil.polygon = pts
		stencil.vertex_colors = cols
	return stencil


## Indice du point du courant sous (x, z), ou -1 si l'on est sur la neige.
func index_at(x: float, z: float) -> int:
	var p := Vector2(x, z)
	if p.distance_squared_to(center) > radius * radius:
		return -1
	var best := -1
	var near := 1e9
	for i in axis.size():
		var d := p.distance_squared_to(axis[i])
		if d < near:
			near = d
			best = i
	var u := (p - axis[best]).dot(Vector2(dir[best].y, -dir[best].x))
	var along := absf((p - axis[best]).dot(dir[best]))
	return best if along < STEP and u < left[best] and u > -right[best] else -1


func bank_point(i: int, x: float, z: float) -> Vector2:
	var side := Vector2(dir[i].y, -dir[i].x)
	var u := (Vector2(x, z) - axis[i]).dot(side)
	return axis[i] + side * (left[i] + 1.1 if u > (left[i] - right[i]) * 0.5 else -right[i] - 1.1)
