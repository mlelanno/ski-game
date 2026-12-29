class_name WaterFall
extends RefCounted
## Cascade gelée : draperies de glace étagées, stalactites, filet d'eau vivante et brume au pied.

var top := Vector3.ZERO
var bottom := Vector3.ZERO
var width := 5.0
var seed_ := 0
var center := Vector2.ZERO
var radius := 0.0
var node: Node3D
var busy := false
var out_arrays := {}
var _line: Array[Vector2] = []       ## relief (distance vers l'aval, hauteur)
var _axis := Vector2.DOWN
var _icicles: Array[Transform3D] = []


func setup(d: Dictionary, id: int) -> void:
	seed_ = id
	top = Vector3(d.top[0], d.top[1], d.top[2])
	bottom = Vector3(d.bottom[0], d.bottom[1], d.bottom[2])
	width = clampf(float(d.width), 2.5, 14.0)
	center = Vector2(top.x + bottom.x, top.z + bottom.z) * 0.5
	radius = maxf(width, top.distance_to(bottom))


func prepare(water: Water) -> void:
	var st := water.station
	var a := Vector2(top.x, top.z)
	var b := Vector2(bottom.x, bottom.z)
	if a.distance_to(b) < 2.0:   # chute d'aplomb : on suit la pente du relief
		var n := st.normal_at(a.x, a.y, 6.0)
		b = a + Vector2(n.x, n.z).normalized() * 6.0
	_axis = (b - a).normalized()
	var length := a.distance_to(b)
	_line.clear()
	var low := INF
	for i in 41:
		var s := length * i / 40.0
		var p := a + _axis * s
		low = minf(low, st.height_at(p.x, p.y))
		_line.append(Vector2(s, low))


func _ground(h: float) -> float:
	for i in range(1, _line.size()):
		if _line[i].y <= h:
			var a := _line[i - 1]
			var b := _line[i]
			return lerpf(a.x, b.x, clampf(inverse_lerp(a.y, b.y, h), 0.0, 1.0)) if a.y > b.y else a.x
	return _line[-1].x


func build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	_icicles.clear()
	var y1 := _line[0].y
	var y0 := _line[-1].y
	var side := Vector2(_axis.y, -_axis.x)
	var a := Vector2(top.x, top.z)
	# Ressauts irréguliers : chaque paroi a sa largeur, son décalage et ses colonnes.
	var ledges: Array[float] = [y1]
	while ledges[-1] - y0 > 3.0:
		ledges.append(maxf(ledges[-1] - rng.randf_range(3.0, 9.0), y0))
	if ledges[-1] > y0:
		ledges[-1] = y0
	var rows: Array[Vector3] = []    # hauteur, avancée, part de vire
	var pitch := PackedInt32Array()
	var wides := PackedFloat32Array()
	var shifts := PackedFloat32Array()
	for k in ledges.size() - 1:
		var hi := ledges[k]
		var lo := ledges[k + 1]
		var foot := _ground(lo) + 0.15
		var back := _ground(hi)
		var head := maxf(foot - (hi - lo) * rng.randf_range(0.30, 0.55), back + 0.25)
		wides.append(width * 0.5 * rng.randf_range(0.7, 1.25))
		shifts.append(rng.randf_range(-0.22, 0.22) * width)
		var first := rows.size()
		rows.append(Vector3(hi + 0.10, back - 0.3, 1.0))
		rows.append(Vector3(hi + 0.16, lerpf(back, head, 0.6), 1.0))
		rows.append(Vector3(hi - 0.12, head, 0.6))
		var steps := maxi(3, int((hi - lo) / 0.5))
		for j in range(1, steps):
			var t := j / float(steps)
			rows.append(Vector3(lerpf(hi, lo, t), lerpf(head, foot, pow(t, 1.4)), 0.0))
		rows.append(Vector3(lo + 0.25, foot + 0.5, 0.3))
		rows.append(Vector3(lo - 0.3, foot + 1.1, 0.3))
		for j in rows.size() - first:
			pitch.append(k)
	var m := clampi(int(width / 0.17), 24, 60)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for r in rows.size():
		var h := rows[r].x
		var k := pitch[r]
		var rock := _ground(h)
		var tall := ledges[k] - ledges[k + 1]
		var low := clampf((ledges[k] - h) / tall, 0.0, 1.0)
		var wide := wides[k] * (0.92 + 0.25 * low + 0.16 * WaterMesh.noise(h / 1.3, seed_ + k))
		for c in m:
			var u := c / float(m - 1) * 2.0 - 1.0
			var x := u * wide + shifts[k]
			# Colonnes rondes séparées par des plis francs ; elles s'arrêtent à des hauteurs différentes.
			var big := WaterMesh.noise(x / 0.85 + 40.0, seed_ + 9 + k * 5)
			var fine := WaterMesh.noise(x / 0.30 + 40.0, seed_ + 10 + k * 5)
			var column := (1.0 - absf(big * 2.0 - 1.0)) * 0.7 + (1.0 - absf(fine * 2.0 - 1.0)) * 0.3
			var ends := clampf((1.0 - absf(u)) * 3.2, 0.0, 1.0)
			var stop := smoothstep(big * 0.5 + 0.45, big * 0.5 + 0.60, low) * 0.55
			var out_ := lerpf(rock - 0.8, rows[r].y + (column * 1.1 - 0.35 - stop) * (1.0 - rows[r].z * 0.55), sqrt(ends))
			var drop := (big - 0.5) * 0.7 * rows[r].z
			var p := a + _axis * out_ + side * x
			verts.append(Vector3(p.x, h + drop, p.y))
			var tone := Color("e9fbfb").lerp(Color("58bccb"), clampf(1.1 - column * 1.35 + low * 0.25, 0.0, 0.9))
			tone = tone.lerp(Color("2b7aa5"), clampf((0.35 - column) * 2.0, 0.0, 0.65))
			cols.append(Color(tone, 1.0))
			uvs.append(Vector2(x, h))
	for k in ledges.size() - 1:   # rideaux de stalactites, du haut de la paroi jusque dans le vide
		var tall := ledges[k] - ledges[k + 1]
		for g in 4 + int(width * 1.3):
			var u := rng.randf_range(-1.12, 1.12)
			var t := rng.randf() * rng.randf() * 0.7
			var h := lerpf(ledges[k], ledges[k + 1], t) - 0.05
			var size := clampf(tall * rng.randf_range(0.22, 0.62) * (1.15 - t), 0.7, 5.0)
			var row := _front(rows, pitch, k, h)
			var p := a + _axis * (row + rng.randf_range(0.05, 0.45) - absf(u) * 0.5) + side * (u * wides[k] + shifts[k])
			_icicles.append(Transform3D(Basis(Vector3.UP, atan2(_axis.x, _axis.y) + rng.randf_range(-0.5, 0.5)).scaled(Vector3(size * rng.randf_range(0.35, 0.7), size, size * 0.5)), Vector3(p.x, h, p.y)))
	out_arrays = {"ice": WaterMesh.grid(verts, cols, uvs, rows.size(), m), "live": _live(rows, a, side)}


func _front(rows: Array[Vector3], pitch: PackedInt32Array, k: int, h: float) -> float:
	for r in rows.size():
		if pitch[r] == k and rows[r].x <= h and rows[r].z < 1.0:
			return rows[r].y
	return rows[-1].y


## Le filet qui coule encore, devant la glace.
func _live(rows: Array[Vector3], a: Vector2, side: Vector2) -> Array:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var run := 0.0
	for r in rows.size():
		if r > 0:
			run += Vector2(rows[r].x, rows[r].y).distance_to(Vector2(rows[r - 1].x, rows[r - 1].y))
		var mid := (WaterMesh.noise(rows[r].x / 5.0, seed_ + 21) - 0.5) * width * 0.35
		var wide := width * 0.055 * (0.8 + WaterMesh.noise(rows[r].x / 1.5, seed_ + 22) * 0.7)
		for c in 5:
			var u := c / 2.0 - 1.0
			var p := a + _axis * (rows[r].y + 0.80 - u * u * 0.30) + side * (mid + u * wide)
			verts.append(Vector3(p.x, rows[r].x + 0.10, p.y))
			uvs.append(Vector2(u * wide, run))
			cols.append(Color(0.72, 0.85, absf(u) * 0.4, 1.0))
	return WaterMesh.grid(verts, cols, uvs, rows.size(), 5)


func finish(water: Water) -> void:
	node = Node3D.new()
	node.add_child(WaterMesh.instance(out_arrays.ice, water.mat_ice))
	node.add_child(WaterMesh.instance(out_arrays.live, water.mat_live, false))
	out_arrays = {}
	node.add_child(MeshKit.multi(WaterMesh.model("stalactites_%d" % (1 + seed_ % 3)), _icicles, PackedColorArray(), water.mat_ice))
	var foot := Vector2(top.x, top.z) + _axis * (_line[-1].x + 1.2)
	var mist := water.fx.make_mist(width, _line[0].y - _line[-1].y)
	mist.position = Vector3(foot.x, _line[-1].y + 0.4, foot.y)
	node.add_child(mist)
