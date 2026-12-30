class_name WaterFall
extends RefCounted
## Cascade gelée : vires de rocher enneigées, colonnes et draperies de glace, filet d'eau vivante et brume au pied.

var top := Vector3.ZERO
var bottom := Vector3.ZERO
var width := 5.0
var seed_ := 0
var center := Vector2.ZERO
var radius := 0.0
var node: Node3D
var busy := false
var out_arrays := {}
const BANDS := 13
const STEEP := 14                    ## rangs par ressaut

var _line: Array[Vector2] = []       ## relief au milieu (distance vers l'aval, hauteur)
var _bands: Array = []               ## même profil, sur BANDS lignes d'un bord à l'autre
var _half := 3.0                     ## demi-largeur prise par la glace
var _axis := Vector2.DOWN
var _icicles: Array[Transform3D] = []
var _ledges := PackedFloat32Array()
var _columns: Array = []             ## par ressaut : (position, rayon, fin, teinte)
var _span := 5.0                     ## demi-largeur du rocher


func setup(d: Dictionary, id: int) -> void:
	seed_ = id
	top = Vector3(d.top[0], d.top[1], d.top[2])
	bottom = Vector3(d.bottom[0], d.bottom[1], d.bottom[2])
	width = clampf(float(d.width), 2.5, 14.0)
	center = Vector2(top.x + bottom.x, top.z + bottom.z) * 0.5
	radius = maxf(width, top.distance_to(bottom))


## Tant que la paroi plonge sous le pied donné par la carte, la glace la suit : une chute ne s'arrête pas en l'air.
func settle(st: StationData) -> void:
	var a := Vector2(top.x, top.z)
	var b := Vector2(bottom.x, bottom.z)
	if a.distance_to(b) < 2.0:
		return
	var way := (b - a).normalized()
	for i in 25:
		var next := b + way * 2.0
		var after := b + way * 8.0      # une petite vire n'est pas le pied de la paroi
		if not st.inside(after.x, after.y, 40.0) or st.height_at(b.x, b.y) - st.height_at(after.x, after.y) < 5.0:
			break
		b = next
	bottom = Vector3(b.x, st.height_at(b.x, b.y), b.y)
	center = (a + b) * 0.5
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
	_half = width * 0.5 + 0.9
	_span = _half + 2.6
	_bands.clear()
	var side := Vector2(_axis.y, -_axis.x)
	for c in BANDS:
		var line: Array[Vector2] = []
		var x := (c / float(BANDS - 1) * 2.0 - 1.0) * _span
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
	var u := clampf((x / _span + 1.0) * 0.5, 0.0, 1.0) * (BANDS - 1)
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
	_columns.clear()
	var y1 := _line[0].y
	var y0 := _line[-1].y
	_ledges = PackedFloat32Array([y1])
	while _ledges[-1] - y0 > 3.0:
		_ledges.append(maxf(_ledges[-1] - rng.randf_range(2.4, 7.5), y0))
	if _ledges.size() < 2:
		_ledges.append(y0)
	_ledges[-1] = y0
	for k in _ledges.size() - 1:
		var list: Array[Vector4] = []
		var tall := _ledges[k] - _ledges[k + 1]
		var x := -_half
		while x < _half:   # du glaçon au gros pilier, serrés puis espacés
			var big := pow(rng.randf(), 2.2)
			var r := lerpf(0.10, minf(0.75, _half * 0.42), big)
			var full := rng.randf() < 0.62 + big * 0.38
			list.append(Vector4(x + r, r, 9.0 if full else clampf(rng.randf_range(0.5, 2.6) / tall, 0.18, 0.9), rng.randf()))
			x += r * rng.randf_range(0.8, 1.6)
		_columns.append(list)
	var rock := _sheet(0.34, _span, true)
	out_arrays = {"rock": rock, "ice": _sheet(0.085, _half + 0.3, false), "live": _live()}
	for k in range(1, _ledges.size() - 1):
		for c: Vector4 in _columns[k]:
			if c.z < 1.0 and rng.randf() < 0.55 and absf(c.x) < _reach(k) - 0.3:
				var p := _place(c.x, k, 0.10, _thick(c.x, k, 0.10) * 0.8)
				var size := rng.randf_range(0.30, 0.85)
				_icicles.append(Transform3D(Basis(Vector3.UP, atan2(_axis.x, _axis.y) + rng.randf_range(-0.3, 0.3)).scaled(Vector3(size * 0.6, size, size * 0.6)), p))


## Hauteur de la vire k : jamais de niveau d'un bord à l'autre, ni plus haute que le relief au bord.
func _ledge(k: int, x: float) -> float:
	var free := 0.0 if k == 0 or k == _ledges.size() - 1 else 1.0
	var u := clampf((x / _span + 1.0) * 0.5, 0.0, 1.0) * (BANDS - 1)
	var b := mini(int(u), BANDS - 2)
	var head := lerpf(_bands[b][0].y, _bands[b + 1][0].y, u - b)
	return minf(_ledges[k] + (WaterMesh.noise(x / 1.9 + k * 7.3, seed_ + 31) - 0.5) * 2.3 * free, head - k * 0.05)


## Distance du rocher au point (x, t) du ressaut k ; t va de la vire du haut (0) à celle du bas (1).
func _rock(x: float, k: int, t: float) -> float:
	var h := lerpf(_ledge(k, x), _ledge(k + 1, x), t)
	var g := _ground(h, x)
	var step := minf(_ground(_ledge(k + 1, x), x) - g, 1.7) * (1.0 - smoothstep(0.42, 0.85, absf(x) / _span))
	var chip := (WaterMesh.noise(x / 0.8 + k * 3.1, seed_ + 41) - 0.5) * 0.5 + (WaterMesh.noise(h / 0.9 + floorf(x / 0.9) * 5.0, seed_ + 42) - 0.5) * 0.35
	# Les côtés rentrent dans la pente, en bord déchiré.
	var u := absf(x) / _span
	var way := k + t + (90.0 if x > 0.0 else 0.0)
	var torn := (WaterMesh.noise(way * 2.3, seed_ + 61) - 0.5) * 0.34 + (WaterMesh.noise(way * 7.1, seed_ + 65) - 0.5) * 0.12
	var bare := lerpf(0.30, 0.70, smoothstep(0.50, 0.90, WaterMesh.noise(way * 0.83, seed_ + 62)))   # ici un pan de roche, là rien que la neige
	var sunk := smoothstep(bare - 0.10, bare + 0.14, u + torn) * 1.6 + smoothstep(0.66, 0.92, u) * 3.0
	var foot := smoothstep(0.25, 1.0, t + chip * 0.3) if k == _ledges.size() - 2 else 0.0   # la pente peut continuer sous la chute
	return g + smoothstep(0.0, 0.10, t) * (step * 0.85 + chip) * (1.0 - foot) + 0.05 - sunk - foot * 0.5


## Épaisseur de la glace : la plus saillante des colonnes ; négative là où le rocher reste nu.
func _thick(x: float, k: int, t: float) -> float:
	var out := 0.03 + 0.09 * WaterMesh.noise(x / 0.6 + k * 2.3, seed_ + 52)   # verglas entre les colonnes
	var edge := _reach(k) * (0.80 + 0.35 * WaterMesh.noise(t * 4.0 + k * 5.1 + (50.0 if x > 0.0 else 0.0), seed_ + 53))
	var bare := smoothstep(edge - 0.45, edge + 0.1, absf(x))
	for c: Vector4 in _columns[k]:
		var wave := (WaterMesh.noise(t * 3.0 + c.w * 40.0, seed_ + 51) - 0.5) * 0.18
		var r := c.y
		if c.z < 1.0:
			r *= sqrt(clampf(1.0 - t / c.z, 0.0, 1.0))
		else:
			r *= 1.0 - 0.32 * sin(PI * t) + 0.5 * smoothstep(0.80, 1.0, t)
		var u := absf(x - c.x - wave) / maxf(r, 0.001)
		if u < 1.0 and r > 0.02:
			out = maxf(out, 0.04 + sqrt(1.0 - u * u) * r * 0.85)
	return lerpf(out, -0.30, bare)


func _reach(k: int) -> float:
	return _half * (0.62 + 0.38 * WaterMesh.noise(k * 1.37, seed_ + 4))


func _place(x: float, k: int, t: float, lift: float) -> Vector3:
	var h := lerpf(_ledge(k, x), _ledge(k + 1, x), t)
	var o := _rock(x, k, t) + lift
	return Vector3(top.x + _axis.x * o + _axis.y * x, h, top.z + _axis.y * o - _axis.x * x)


## Nappe de rocher ou de glace. Le premier rang, le dernier et les bords passent sous la neige.
func _sheet(step: float, half: float, rock: bool) -> Array:
	var m := ceili(half * 2.0 / step) + 1
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var last := _ledges.size() - 2
	var rows := 0
	for k in last + 1:
		for j in STEEP + (1 if k == last else 0):
			var t := pow(j / float(STEEP), 1.25)   # rangs serrés sur le nez de la vire
			var end := 1.0 if (k == 0 and j == 0) or (k == last and j == STEEP) else 0.0
			rows += 1
			for i in m:
				var x := lerpf(half, -half, i / float(m - 1))
				var lift := 0.0
				if rock:
					var y_ := _ledge(k, x) - t * 3.0
					var powder := WaterMesh.noise(x / 0.9 + floorf(y_ / 1.1) * 3.7, seed_ + 63) * 0.6 + WaterMesh.noise(k * 1.9 + t * 1.3 + signf(x) * 20.0, seed_ + 64) * 0.4
					cols.append(Color(0.42, 0.37, 0.43, 1.0).lerp(Color(0.92, 0.94, 0.97, 1.0), smoothstep(0.50, 0.62, powder)))
				else:
					var toe := smoothstep(0.72, 1.0, t) if k == last else 0.0
					lift = _thick(x, k, t) * (1.0 - toe) - toe * 0.4   # le pied se perd dans la neige
					var tone := Color("e2f6f8").lerp(Color("58b4cb"), clampf(0.85 - lift * 1.7 + t * 0.15, 0.0, 0.9))
					cols.append(Color(tone.lerp(Color("2b7aa5"), clampf(0.5 - lift * 4.0, 0.0, 0.6)), 1.0))
				var p := _place(x, k, t, lift - end * 1.1)
				verts.append(p)
				uvs.append(Vector2(x, p.y))
	return WaterMesh.grid(verts, cols, uvs, rows, m)


## Le filet qui coule encore, plaqué sur la glace.
func _live() -> Array:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var run := 0.0
	var rows := 0
	var before := Vector3.ZERO
	for k in _ledges.size() - 1:
		for j in STEEP:
			var t := pow(j / float(STEEP), 1.25)
			var h := lerpf(_ledges[k], _ledges[k + 1], t)
			var mid := (WaterMesh.noise(h / 5.0, seed_ + 21) - 0.5) * width * 0.35
			var wide := clampf(width * 0.06, 0.13, 0.6) * (0.7 + WaterMesh.noise(h / 1.5, seed_ + 22) * 0.8)
			var lift := 0.0
			for c in 5:
				lift = maxf(lift, _thick(mid + (c / 2.0 - 1.0) * wide, k, t))
			for c in 5:
				var u := 1.0 - c / 2.0
				var p := _place(mid + u * wide, k, t, lift + 0.10 - u * u * 0.12)
				if c == 2:
					run += p.distance_to(before) if rows > 0 else 0.0
					before = p
				verts.append(p)
				uvs.append(Vector2(u * wide, run))
				cols.append(Color(0.95, 0.85, absf(u) * 0.4, 1.0))
			rows += 1
	return WaterMesh.grid(verts, cols, uvs, rows, 5)


func finish(water: Water) -> void:
	node = Node3D.new()
	node.add_child(WaterMesh.instance(out_arrays.rock, water.mat_rock))
	node.add_child(WaterMesh.instance(out_arrays.ice, water.mat_drape))
	node.add_child(WaterMesh.instance(out_arrays.live, water.mat_live, false))
	out_arrays = {}
	node.add_child(MeshKit.multi(WaterMesh.model("stalactites_%d" % (1 + seed_ % 3)), _icicles, PackedColorArray(), water.mat_ice))
	var foot := Vector2(top.x, top.z) + _axis * (_line[-1].x + 1.2)
	var mist := water.fx.make_mist(width, _line[0].y - _line[-1].y)
	mist.position = Vector3(foot.x, _line[-1].y + 0.4, foot.y)
	node.add_child(mist)
