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
const BANDS := 9

var _line: Array[Vector2] = []       ## relief au milieu (distance vers l'aval, hauteur)
var _bands: Array = []               ## même profil, sur BANDS lignes d'un bord à l'autre
var _half := 3.0                     ## demi-largeur prise par la glace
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
	_half = width * 0.5 + 1.3
	_bands.clear()
	var side := Vector2(_axis.y, -_axis.x)
	for c in BANDS:
		var line: Array[Vector2] = []
		var x := (c / float(BANDS - 1) * 2.0 - 1.0) * _half
		var low := INF
		for i in 49:
			var s := (length + 3.0) * i / 48.0 - 1.0
			var p := a + _axis * s + side * x
			low = minf(low, st.height_at(p.x, p.y))
			line.append(Vector2(s, low))
		_bands.append(line)
	_line = _bands[BANDS / 2]


## Distance du rocher à la hauteur h, sur la ligne x.
func _ground(h: float, x := 0.0) -> float:
	var u := clampf((x / _half + 1.0) * 0.5, 0.0, 1.0) * (BANDS - 1)
	var k := mini(int(u), BANDS - 2)
	return lerpf(_cut(_bands[k], h), _cut(_bands[k + 1], h), u - k)


func _cut(line: Array[Vector2], h: float) -> float:
	for i in range(1, line.size()):
		if line[i].y <= h:
			var a := line[i - 1]
			var b := line[i]
			return lerpf(a.x, b.x, clampf(inverse_lerp(a.y, b.y, h), 0.0, 1.0)) if a.y > b.y else a.x
	return line[-1].x


func build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	_icicles.clear()
	var y1 := _line[0].y
	var y0 := _line[-1].y
	var side := Vector2(_axis.y, -_axis.x)
	var a := Vector2(top.x, top.z)
	# Ressauts : la glace gonfle sous chaque vire, puis rejoint le rocher.
	var ledges: Array[float] = [y1]
	while ledges[-1] - y0 > 2.5:
		ledges.append(maxf(ledges[-1] - rng.randf_range(2.6, 6.5), y0))
	ledges[-1] = y0
	var rows := PackedVector2Array()          # hauteur, gonflement
	var pitch := PackedInt32Array()
	for k in ledges.size() - 1:
		var tall := ledges[k] - ledges[k + 1]
		var puff := clampf(tall * rng.randf_range(0.16, 0.30), 0.35, 1.5)
		var steps := maxi(5, int(tall / 0.32))
		for j in steps:
			var t := j / float(steps)
			rows.append(Vector2(lerpf(ledges[k], ledges[k + 1], t), puff * smoothstep(0.0, 0.16, t) * (1.0 - 0.72 * smoothstep(0.35, 1.0, t))))
			pitch.append(k)
	rows.append(Vector2(y0 - 0.25, 0.9))
	pitch.append(ledges.size() - 2)
	# Tuyaux : largeurs inégales, chacun avec sa saillie, sa teinte et sa fin.
	var pipes := PackedFloat32Array([-_half])
	while pipes[-1] < _half:
		pipes.append(pipes[-1] + rng.randf_range(0.22, 0.62))
	var across := PackedVector2Array()        # position, indice du tuyau
	for i in pipes.size() - 1:
		for j in 6:
			across.append(Vector2(lerpf(pipes[i], pipes[i + 1], j / 6.0), i))
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for r in rows.size():
		var h := rows[r].x
		var k := pitch[r]
		var low := clampf((ledges[k] - h) / (ledges[k] - ledges[k + 1]), 0.0, 1.0)
		var fall := (y1 - h) / maxf(y1 - y0, 1.0)
		var reach := _reach(h, k, fall)
		for v in across:
			var i := int(v.y)
			var f := (v.x - pipes[i]) / (pipes[i + 1] - pipes[i])
			var round_ := sqrt(maxf(1.0 - pow(f * 2.0 - 1.0, 2.0), 0.0))
			var own := WaterMesh.noise(i * 1.7 + k * 0.6, seed_ + 9)
			var ends := smoothstep(0.0, 0.55, reach - absf(v.x) + (own - 0.5) * 0.9)
			var stop := smoothstep(0.35 + own * 0.75, 0.50 + own * 0.75, low)
			var thick := rows[r].y * (0.55 + own * 0.8) * (1.0 - stop * 0.7) + round_ * (pipes[i + 1] - pipes[i]) * 0.55 * (1.0 - stop * 0.5)
			var y := h + _shift(v.x)
			var out_ := _ground(y, v.x) + lerpf(-0.9, 0.12 + thick, ends)
			var p := a + _axis * out_ + side * v.x
			verts.append(Vector3(p.x, y, p.y))
			var tone := Color("dff6f8").lerp(Color("6cc6d4"), clampf(own * 1.1 - 0.15 + low * 0.2, 0.0, 0.85))
			tone = tone.lerp(Color("2b7aa5"), clampf(1.0 - round_ * 1.6, 0.0, 0.7) + stop * 0.18)
			cols.append(Color(tone, 1.0))
			uvs.append(Vector2(v.x, h))
	for r in rows.size():   # stalactites au bas des tuyaux qui s'arrêtent
		var k := pitch[r]
		var low := (ledges[k] - rows[r].x) / (ledges[k] - ledges[k + 1])
		for i in pipes.size() - 1:
			var own := WaterMesh.noise(i * 1.7 + k * 0.6, seed_ + 9)
			var x := (pipes[i] + pipes[i + 1]) * 0.5
			if absf(low - 0.35 - own * 0.75) > 0.04 or absf(x) > _reach(rows[r].x, k, (y1 - rows[r].x) / maxf(y1 - y0, 1.0)) - 0.6 or rng.randf() < 0.35:
				continue
			var size := rng.randf_range(0.35, 1.1)
			var y := rows[r].x + _shift(x)
			var p := a + _axis * (_ground(y, x) + rows[r].y * (0.45 + own * 0.6)) + side * x
			_icicles.append(Transform3D(Basis(Vector3.UP, atan2(_axis.x, _axis.y) + rng.randf_range(-0.3, 0.3)).scaled(Vector3(size * 0.6, size, size * 0.6)), Vector3(p.x, y + 0.1, p.y)))
	out_arrays = {"ice": WaterMesh.grid(verts, cols, uvs, rows.size(), across.size()), "live": _live(rows, a, side)}


## Demi-largeur de la glace, irrégulière et plus ample vers le bas.
func _reach(h: float, k: int, fall: float) -> float:
	return _half * (0.42 + 0.22 * fall + 0.26 * WaterMesh.noise(h / 2.2, seed_ + 3) + 0.34 * WaterMesh.noise(k * 1.37, seed_ + 4))


## Les vires ne sont jamais de niveau d'un bord à l'autre.
func _shift(x: float) -> float:
	return (WaterMesh.noise(x / 2.6, seed_ + 31) - 0.5) * 1.6


## Le filet qui coule encore, devant la glace.
func _live(rows: PackedVector2Array, a: Vector2, side: Vector2) -> Array:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var run := 0.0
	for r in rows.size():
		if r > 0:
			run += Vector2(rows[r].x, rows[r].y).distance_to(Vector2(rows[r - 1].x, rows[r - 1].y))
		var mid := (WaterMesh.noise(rows[r].x / 5.0, seed_ + 21) - 0.5) * width * 0.30
		var wide := clampf(width * 0.09, 0.22, 0.8) * (0.8 + WaterMesh.noise(rows[r].x / 1.5, seed_ + 22) * 0.7)
		for c in 5:
			var u := c / 2.0 - 1.0
			var y := rows[r].x + _shift(mid + u * wide)
			var p := a + _axis * (_ground(y, mid) + rows[r].y * 1.2 + 0.42 - u * u * 0.30) + side * (mid + u * wide)
			verts.append(Vector3(p.x, y, p.y))
			uvs.append(Vector2(u * wide, run))
			cols.append(Color(0.95, 0.85, absf(u) * 0.4, 1.0))
	return WaterMesh.grid(verts, cols, uvs, rows.size(), 5)


func finish(water: Water) -> void:
	node = Node3D.new()
	node.add_child(WaterMesh.instance(out_arrays.ice, water.mat_drape))
	node.add_child(WaterMesh.instance(out_arrays.live, water.mat_live, false))
	out_arrays = {}
	node.add_child(MeshKit.multi(WaterMesh.model("stalactites_%d" % (1 + seed_ % 3)), _icicles, PackedColorArray(), water.mat_ice))
	var foot := Vector2(top.x, top.z) + _axis * (_line[-1].x + 1.2)
	var mist := water.fx.make_mist(width, _line[0].y - _line[-1].y)
	mist.position = Vector3(foot.x, _line[-1].y + 0.4, foot.y)
	node.add_child(mist)
