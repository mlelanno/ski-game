class_name WaterReach
extends RefCounted
## Tronçon d'eau vive : ruban continu, berges, rochers et glaçons.
## Une rivière est un long ruban coupé en tronçons qui partagent niveaux et largeurs à leurs jointures.
## Un ruisseau ne se montre que par trouées dans la neige.

enum End { FLOW, BRIDGE, HOLE }      ## suite de l'eau, passage sous la neige, bout de trouée

const STEP := 1.0
const UNDER := 6                     ## mètres d'eau prolongés sous un pont de neige

var axis := PackedVector2Array()     ## ligne réelle (OpenStreetMap), un point par mètre environ
var width := 2.0
var river := false
const PIT := 1.6                     ## profondeur d'une berge de ruisseau au-delà de laquelle il reste couvert (m)
var rank := 0                        ## place dans Water.reaches : les tronçons d'une rivière s'y suivent
var plunge := false                  ## bassin au pied d'une cascade
var seed_ := 0
var start := 0                       ## rang du premier point dans tout le cours d'eau
var up := End.HOLE
var down := End.HOLE
var center := Vector2.ZERO
var radius := 0.0
var node: Node3D
var busy := false
var out_arrays := {}
var stencil: MeshInstance2D

var ready_ := false                  ## profil calculé
var left := PackedFloat32Array()     ## demi-largeurs
var right := PackedFloat32Array()
var dir := PackedVector2Array()
var y := PackedFloat32Array()        ## niveau de l'eau
var speed := PackedFloat32Array()
var foam := PackedFloat32Array()
var _tops_l := PackedVector3Array()
var _tops_r := PackedVector3Array()
var _mids := PackedFloat32Array()        ## neige au milieu du lit : ce que l'eau franchit au loin
var _tops_up := PackedVector3Array()     ## neige au-dessus d'un passage couvert, de gauche à droite
var _tops_down := PackedVector3Array()
var _lids: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]   ## neige au-dessus des ponts, amont puis aval
var _room_l := PackedFloat32Array()      ## place avant l'eau d'un autre bras
var _room_r := PackedFloat32Array()
var _others: Array[WaterReach] = []
var _rocks: Array[Transform3D] = []
var _blocks: Array[Transform3D] = []
var _icicles: Array[Transform3D] = []
var _known := false                  ## rochers déjà inscrits dans `solids`


func bound() -> void:
	var r := Rect2(axis[0], Vector2.ZERO)
	for p in axis:
		r = r.expand(p)
	center = r.get_center()
	radius = r.size.length() * 0.5 + width


## Sens du courant et demi-largeurs. Dans un virage serré, la rive intérieure se resserre : elle ne se replie pas.
func _shape() -> void:
	var n := axis.size()
	left.resize(n)
	right.resize(n)
	dir.resize(n)
	speed.resize(n)
	foam.resize(n)
	var span := maxi(1, int(width * 0.35))
	for i in n:
		dir[i] = (axis[mini(i + span, n - 1)] - axis[maxi(i - span, 0)]).normalized()
	for i in n:
		var g := start + i
		var half := width * 0.5 * (0.90 + 0.20 * WaterMesh.noise(g / 9.0, seed_))
		if up == End.HOLE or down == End.HOLE:
			var ends := minf(i, n - 1 - i) / (width * 0.55 + 1.6)
			half *= sqrt(clampf(ends * (2.0 - minf(ends, 1.0)), 0.0, 1.0))
		left[i] = half * (0.92 + 0.16 * WaterMesh.noise(g / 5.3, seed_ + 1))
		right[i] = half * (0.92 + 0.16 * WaterMesh.noise(g / 5.3, seed_ + 2))
		# Un filet d'eau ne coule jamais en ligne droite : il serpente dans son propre lit, sans quitter le tracé réel.
		var wander := (WaterMesh.noise(g / 6.5, seed_ + 3) - 0.5) * minf(half, 1.6) * (1.0 - smoothstep(6.0, 12.0, width))
		left[i] += wander
		right[i] -= wander
	# La rive s'arrête là où un autre point du courant deviendrait plus proche.
	var hop := maxi(1, int(width / 9.0))
	var wide := ceili(width * 1.6 / hop)
	for i in n:
		var side := Vector2(dir[i].y, -dir[i].x)
		for k in range(-wide, wide + 1):
			var j := i + k * hop
			if k == 0 or j < 0 or j >= n:
				continue
			var d := axis[j] - axis[i]
			var u := d.dot(side)
			if u > 0.01:
				left[i] = minf(left[i], _limit(d.length_squared() / u))
			elif u < -0.01:
				right[i] = minf(right[i], _limit(-d.length_squared() / u))
	if river:
		left = _calm(left)
		right = _calm(right)


## Mi-chemin d'une autre boucle du courant, moins la place d'une berge.
static func _limit(gap: float) -> float:
	return maxf(minf(gap * 0.43, gap * 0.5 - 0.35), 0.05)


## Adoucit une rive sans jamais l'élargir au-delà de sa limite.
static func _calm(list: PackedFloat32Array) -> PackedFloat32Array:
	var low := list.duplicate()
	var out := list.duplicate()
	var n := list.size()
	for i in n:
		for k in range(-2, 3):
			low[i] = minf(low[i], list[clampi(i + k, 0, n - 1)])
	for i in n:
		var s := 0.0
		for k in range(-2, 3):
			s += low[clampi(i + k, 0, n - 1)]
		out[i] = s / 5.0
	return out


## Vitesse et écume suivent la pente du courant : calme sur le plat, blanche dans les rapides.
func _current() -> void:
	var n := y.size()
	for i in n:
		var a := maxi(i - 4, 0)
		var b := mini(i + 4, n - 1)
		var slope := maxf(y[a] - y[b], 0.0) / maxf(b - a, 1.0)
		speed[i] = clampf(7.5 * sqrt(maxf(slope, 0.0008)), 0.3, 4.5)
		foam[i] = clampf((slope - 0.025) * 4.5, 0.0, 0.85) * (0.55 + 0.45 * WaterMesh.noise((start + i) / 3.7, seed_ + 5))


## Rivière : profil lu dans les données, déjà lissé et raccordé au relief par pipeline/rivers.py.
func set_profile(levels: PackedFloat32Array) -> void:
	y = levels
	_shape()
	_current()
	ready_ = true


func slice(from: int, to: int) -> WaterReach:
	var r := WaterReach.new()
	r.width = width
	r.river = river
	r.seed_ = seed_
	r.start = start + from
	r.up = up if from == 0 else End.FLOW
	r.down = down if to == axis.size() else End.FLOW
	r.axis = axis.slice(from, to)
	r.left = left.slice(from, to)
	r.right = right.slice(from, to)
	r.dir = dir.slice(from, to)
	r.y = y.slice(from, to)
	r.speed = speed.slice(from, to)
	r.foam = foam.slice(from, to)
	r.ready_ = true
	r.bound()
	return r


## Ruisseau : fil principal, à la demande, d'après le relief.
func profile(st: StationData) -> void:
	if ready_:
		return
	ready_ = true
	_shape()
	var n := axis.size()
	var depth := 0.36 + minf(width * 0.07, 0.45)
	var low := PackedFloat32Array()
	low.resize(n)
	y.resize(n)
	for i in n:
		var side := Vector2(dir[i].y, -dir[i].x)
		var a := axis[i] + side * maxf(left[i], 0.4)
		var b := axis[i] - side * maxf(right[i], 0.4)
		low[i] = minf(st.height_at(axis[i].x, axis[i].y), minf(st.height_at(a.x, a.y), st.height_at(b.x, b.y))) - depth
	for i in range(1, n):
		low[i] = minf(low[i], low[i - 1])
	for i in n:   # moyenne centrée d'un profil descendant, bornée par lui : descend toujours, sans creuser les pentes
		var s := 0.0
		for k in range(-4, 5):
			s += low[clampi(i + k, 0, n - 1)]
		y[i] = minf(s / 9.0, low[i])
	_current()
	if plunge:
		for i in mini(7, n):
			foam[i] = maxf(foam[i], 1.0 - i / 7.0)


## Plus longue suite de points où l'eau n'est pas au fond d'une fosse : premier rang et longueur.
func shallow(st: StationData) -> Vector2i:
	profile(st)
	var best := Vector2i.ZERO
	var from := 0
	for i in axis.size():
		var side := Vector2(dir[i].y, -dir[i].x)
		var a := axis[i] + side * (left[i] + 0.4)
		var b := axis[i] - side * (right[i] + 0.4)
		if minf(st.height_at(a.x, a.y), st.height_at(b.x, b.y)) > y[i] + PIT:
			from = i + 1
		elif i + 1 - from > best.y:
			best = Vector2i(from, i + 1 - from)
	return best


func prepare(water: Water) -> void:
	profile(water.station)
	var n := axis.size()
	_tops_l.resize(n)
	_tops_r.resize(n)
	_mids.resize(n)
	_room_l.resize(n)
	_room_r.resize(n)
	_others = water.around(self)
	for i in n:
		_mids[i] = water.snow_top(axis[i])
		var side := Vector2(dir[i].y, -dir[i].x)
		_room_l[i] = Water.room(axis[i] + side * left[i], _outward(i, side), _others)
		_room_r[i] = Water.room(axis[i] - side * right[i], _outward(i, -side), _others)
		_tops_l[i] = _top(water, axis[i] + side * left[i], _outward(i, side) * WaterMesh.share(_room_l[i]))
		_tops_r[i] = _top(water, axis[i] - side * right[i], _outward(i, -side) * WaterMesh.share(_room_r[i]))
	_tops_up = _front_tops(water, 0, -dir[0]) if up == End.BRIDGE else PackedVector3Array()
	_tops_down = _front_tops(water, n - 1, dir[n - 1]) if down == End.BRIDGE else PackedVector3Array()
	_lids = [_lid(water, 0, -dir[0]) if up == End.BRIDGE else PackedFloat32Array(),
		_lid(water, n - 1, dir[n - 1]) if down == End.BRIDGE else PackedFloat32Array()]


## Dessus de la neige au-delà d'un pont, mètre par mètre : dans une chute, le versant passe sous le niveau de l'eau.
func _lid(water: Water, i: int, out: Vector2) -> PackedFloat32Array:
	var list := PackedFloat32Array()
	for r in UNDER + 1:
		var low := INF
		for k in 5:
			low = minf(low, water.snow_top(_across(i, k / 4.0) + out * r))
		list.append(low - 0.35)
	return list


## Hauteur à ne pas dépasser à `far` mètres sous un pont, pour ne jamais ressortir de la neige.
func _under(e: int, far: float) -> float:
	var list := _lids[e]
	if far < 0.5 or list.is_empty():
		return INF
	return minf(list[mini(int(far), list.size() - 1)], list[mini(ceili(far), list.size() - 1)])


func _outward(i: int, side: Vector2) -> Vector2:
	return (side - dir[i] * _turn(i)).normalized()


func _top(water: Water, p: Vector2, out: Vector2) -> Vector3:
	return Vector3(water.snow_top(p), water.snow_top(p + out * WaterMesh.BANK_OUT), water.snow_top(p + out * WaterMesh.BANK_MID))


func _front_count() -> int:
	return clampi(int(width / 0.9), 5, 40)


func _front_tops(water: Water, i: int, out: Vector2) -> PackedVector3Array:
	var list := PackedVector3Array()
	var m := _front_count()
	for k in range(1, m):
		var p := _across(i, k / float(m))
		list.append(_top(water, p, out * WaterMesh.share(Water.room(p, out, _others))))
	return list


## Point de la ligne i, de la rive gauche (0) à la rive droite (1).
func _across(i: int, u: float) -> Vector2:
	return axis[i] + Vector2(dir[i].y, -dir[i].x) * lerpf(left[i], -right[i], u)


func build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ + start
	_scatter(rng)
	_icicles.clear()
	var n := axis.size()
	var strips: Array[Array] = [[]]      # [bord, vers la terre, hauteurs, pied, rang pour le bruit]
	for i in n:
		var side := Vector2(dir[i].y, -dir[i].x)
		strips[-1].append([axis[i] + side * left[i], _outward(i, side), _tops_l[i], y[i], float(start + i), _room_l[i]])
	if down == End.FLOW:
		strips.append([])
	elif down == End.BRIDGE:
		_front(strips[-1], n - 1, dir[n - 1], _tops_down, false)
	for i in range(n - 1, -1, -1):
		if (i == 0 and up == End.HOLE) or (i == n - 1 and down == End.HOLE):
			continue
		var side := Vector2(dir[i].y, -dir[i].x)
		strips[-1].append([axis[i] - side * right[i], _outward(i, -side), _tops_r[i], y[i], float(start + i) + 7000.5, _room_r[i]])
	if up == End.BRIDGE:
		_front(strips[-1], 0, -dir[0], _tops_up, true)
	var closed := up != End.FLOW and down != End.FLOW
	if up != End.FLOW and down == End.FLOW:   # la rive droite tourne et rejoint la gauche à l'amont
		strips = [strips[1] + strips[0]]
	var banks: Array[Array] = []
	for s in strips:
		if s.size() > 1:
			banks.append(_bank(s, closed, rng))
	out_arrays = {"banks": banks, "water": _water(), "vaults": _vaults()}


func _bank(s: Array, closed: bool, rng: RandomNumberGenerator) -> Array:
	var edge := PackedVector2Array()
	var out_dir := PackedVector2Array()
	var tops := PackedVector3Array()
	var foot := PackedFloat32Array()
	var along := PackedFloat32Array()
	var rooms := PackedFloat32Array()
	for e: Array in s:
		edge.append(e[0])
		out_dir.append(e[1])
		tops.append(e[2])
		foot.append(e[3])
		along.append(e[4])
		rooms.append(e[5])
	var bank := WaterMesh.bank(edge, out_dir, tops, foot, closed, 0.95 if river else 0.5, seed_, false, along, rooms)
	_hang(bank[Mesh.ARRAY_VERTEX], out_dir, foot, rooms, rng)
	return bank


## Façade d'un pont de neige : la lèvre reste au-dessus de l'eau, qui passe dessous.
func _front(list: Array, i: int, out: Vector2, tops: PackedVector3Array, back: bool) -> void:
	var m := tops.size() + 1
	for j in range(1, m):
		var k := m - j if back else j
		list.append([_across(i, k / float(m)), out, tops[k - 1], y[i] + _arch(k / float(m), tops[k - 1].x - y[i]), 9000.0 + start + k, Water.room(_across(i, k / float(m)), out, _others)])


## Hauteur libre sous la voûte, nulle sur les rives.
func _arch(u: float, tall: float) -> float:
	return clampf(tall - 0.45, 0.0, 1.5) * pow(1.0 - pow(absf(u * 2.0 - 1.0), 3.0), 0.7)


## Pente de l'eau à son bout aval : sous un pont de neige, elle suit le versant au lieu d'en ressortir à plat.
func _drop() -> float:
	var n := y.size()
	var k := mini(4, n - 1)
	return maxf(y[n - 1 - k] - y[n - 1], 0.0) / maxi(k, 1)


## Le dessous de la neige : une voûte sombre qui descend jusqu'à l'eau.
func _vaults() -> Array:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for e in 2:
		if (up if e == 0 else down) != End.BRIDGE:
			continue
		var i := 0 if e == 0 else axis.size() - 1
		var out := -dir[i] if e == 0 else dir[i]
		var tops := _tops_up if e == 0 else _tops_down
		var m := _front_count()
		var base := verts.size()
		for r in 4:
			var t := r / 3.0
			for k in m + 1:
				var u := k / float(m)
				var tall: float = _arch(u, tops[clampi(k - 1, 0, tops.size() - 1)].x - y[i])
				var p := _across(i, u) + out * (0.06 + t * (UNDER - 1.0))
				var far := 0.06 + t * (UNDER - 1.0)
				verts.append(Vector3(p.x, minf(y[i] - _drop() * e * far - 0.3 + (tall + 0.34) * sqrt(1.0 - t * t), _under(e, far)), p.y))
				norms.append(Vector3(-out.x, -0.6, -out.y).normalized())
				cols.append(Color(1.0, 0.25 * (1.0 - t), 1.0, 0.42 * (1.0 - t)))
				uvs.append(Vector2(t, start + k))
				if r < 3 and k < m:
					var o := base + r * (m + 1) + k
					idx.append_array([o, o + m + 1, o + 1, o + 1, o + m + 1, o + m + 2])
	return [] if idx.is_empty() else WaterMesh.pack(verts, norms, cols, uvs, idx)


## Aux bouts fermés, la normale de la rive tourne vers l'amont (+) ou vers l'aval (-).
func _turn(i: int) -> float:
	var span := width * 0.5 + 1.2
	var a := clampf(1.0 - i / span, 0.0, 1.0) if up == End.HOLE else (0.7 if up == End.BRIDGE and i == 0 else 0.0)
	var last := axis.size() - 1
	var b := clampf(1.0 - (last - i) / span, 0.0, 1.0) if down == End.HOLE else (0.35 if down == End.BRIDGE and i == last else 0.0)
	return 2.0 * (a - b)


func _water() -> Array:
	var n := axis.size()
	var m := clampi(int(width / 0.45) + 1, 8, 33)
	var sub := 3 if width < 5.0 else (2 if width < 9.0 else 1)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var deep := PackedVector2Array()
	var from := -UNDER * sub if up == End.BRIDGE else 0
	var to := (n - 1 + (UNDER if down == End.BRIDGE else 0)) * sub
	for row in range(from, to + 1):
		var f := row / float(sub)
		var i := clampi(floori(f), 0, n - 2)
		var part := f - i
		var in_ := clampf(part, 0.0, 1.0)
		var flow := dir[i].lerp(dir[i + 1], in_).normalized()
		var side := Vector2(flow.y, -flow.x)
		var mid := axis[i].lerp(axis[i + 1], in_) + flow * (part - in_)
		var l := lerpf(left[i], left[i + 1], in_)
		var r_ := lerpf(right[i], right[i + 1], in_)
		var lit := 1.0
		if up != End.FLOW:
			lit = minf(lit, smoothstep(-2.5, 1.5, f) if up == End.BRIDGE else smoothstep(0.0, 1.5, f))
		if down != End.FLOW:
			lit = minf(lit, smoothstep(-2.5, 1.5, n - 1 - f) if down == End.BRIDGE else smoothstep(0.0, 1.5, n - 1 - f))
		var level := _along(y, f) - _drop() * maxf(f - (n - 1), 0.0)
		level = minf(level, _under(0, -f) if f < 0.0 else _under(1, f - (n - 1)))
		# Interpolés comme le reste : deux tronçons voisins se rejoignent aussi quand l'eau est rehaussée au loin.
		var mid_top := _along(_mids, f)
		var top_l := lerpf(_tops_l[i].x, _tops_l[i + 1].x, in_)
		var top_r := lerpf(_tops_r[i].x, _tops_r[i + 1].x, in_)
		var free_l := smoothstep(WaterMesh.NO_BANK, 1.2, lerpf(_room_l[i], _room_l[i + 1], in_))
		var free_r := smoothstep(WaterMesh.NO_BANK, 1.2, lerpf(_room_r[i], _room_r[i + 1], in_))
		for c in m:
			var u := c / float(m - 1)
			var x := lerpf(l + 0.35, -r_ - 0.35, u)
			var p := mid + side * x
			var white := _along(foam, f)
			for r in _rocks:   # collerette et sillage derrière chaque rocher
				var q := p - Vector2(r.origin.x, r.origin.z)
				if absf(q.x) > 6.0 or absf(q.y) > 6.0:
					continue
				var size := r.basis.x.length()
				var ahead := q.dot(flow)
				var across := absf(q.dot(side))
				if ahead > -size * 1.6 and ahead < 4.5 and across < size * 2.0:
					var wake := exp(-pow(across / (size * (0.8 + maxf(ahead, 0.0) * 0.22)), 2.0)) * exp(-maxf(ahead - size, 0.0) * 0.6)
					white = maxf(white, wake * clampf(0.15 + speed[i] * 0.3, 0.0, 0.95))
			verts.append(Vector3(p.x, level, p.y))
			uvs.append(Vector2(x, (start + f) * STEP))
			deep.append(Vector2(clampf(lerpf(mid_top, top_l if u < 0.5 else top_r, absf(u * 2.0 - 1.0)) - level, 0.0, maxf(mid_top - level, 0.0) + 0.5), smoothstep(3.0, 7.5, width)))
			cols.append(Color(white, speed[i] / 5.0, pow(absf(u * 2.0 - 1.0), 3.0) * (free_l if u < 0.5 else free_r), lit))
	var a := WaterMesh.grid(verts, cols, uvs, to - from + 1, m)
	a[Mesh.ARRAY_TEX_UV2] = deep
	return a


static func _along(list: PackedFloat32Array, f: float) -> float:
	f = clampf(f, 0.0, list.size() - 1.001)
	return lerpf(list[int(f)], list[int(f) + 1], f - int(f))


## Rochers : serrés dans les rapides, rares et contre la rive quand l'eau est calme.
func _scatter(rng: RandomNumberGenerator) -> void:
	_rocks.clear()
	_blocks.clear()
	var n := axis.size()
	var i := 1.0
	while i < n - 1:
		var k := int(i)
		var half := minf(left[k], right[k])
		var side := Vector2(dir[k].y, -dir[k].x)
		var rush := smoothstep(0.6, 2.2, speed[k])
		if half > 0.5:
			var u := rng.randf_range(-1.0, 1.0)
			if rng.randf() > rush * 0.8:
				u = signf(u) * rng.randf_range(0.78, 1.04)
			var size := rng.randf_range(0.24, 0.72) * clampf(width * 0.30, 0.65, 1.7) * (1.0 + 0.15 * rush)
			var p := axis[k] + side * u * (left[k] if u > 0.0 else right[k])
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.12))
			_rocks.append(Transform3D(b.scaled(Vector3(size, size * rng.randf_range(0.65, 1.0), size)), Vector3(p.x, y[k] - size * 0.04, p.y)))
			if rng.randf() < 0.22:
				var q := axis[k] + side * signf(-u) * half * 0.86
				_blocks.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.25, 0.55)), Vector3(q.x, y[k] + 0.03, q.y)))
		i += rng.randf_range(0.7, 2.4) * lerpf(3.2, 1.0, rush) if river else rng.randf_range(1.5, 7.5)


## Glaçons pendus sous les corniches, au creux exact du surplomb.
func _hang(bank: PackedVector3Array, out_dir: PackedVector2Array, foot: PackedFloat32Array, rooms: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for j in range(2, foot.size() - 2):
		if rng.randf() > 0.72 or rooms[j] < 1.2:
			continue
		var o := j * WaterMesh.BANK_ROWS
		var nose := bank[o + 4]
		var under := bank[o + 5]
		var wall := bank[o + 6]
		var tall := under.y - foot[j]
		if tall < 0.35 or Vector2(nose.x - wall.x, nose.z - wall.z).length() < 0.14:
			continue
		var side := out_dir[j]
		var size := minf(tall * 0.7, 0.75) * rng.randf_range(0.4, 1.0)
		var x := Vector3(side.y, 0.0, -side.x)   # le long de la corniche, incliné avec elle
		var run := bank[o + 5 + WaterMesh.BANK_ROWS] - bank[o + 5 - WaterMesh.BANK_ROWS]
		var flat := run.dot(x)
		# Dans un virage serré, la barre de glaçons percerait la corniche.
		var bow := absf((bank[o + 5 + WaterMesh.BANK_ROWS] + bank[o + 5 - WaterMesh.BANK_ROWS] - under * 2.0).dot(Vector3(side.x, 0.0, side.y)))
		if absf(flat) < 0.2 or bow > 0.22:
			continue
		x.y = clampf(run.y / flat, -1.0, 1.0)
		_icicles.append(Transform3D(Basis(x * size, Vector3.UP * size, Vector3(side.x, 0.0, side.y) * size * 0.8), under.lerp(nose, 0.12) + Vector3.UP * 0.01))


func finish(water: Water) -> void:
	node = Node3D.new()
	var top := WaterMesh.instance(out_arrays.water, water.mat_flow, false)
	top.layers = WaterMirror.LAYER
	node.add_child(top)
	for b: Array in out_arrays.banks.filter(func(a: Array) -> bool: return not a[Mesh.ARRAY_INDEX].is_empty()):
		node.add_child(WaterMesh.instance(b, water.mat_bank))
	if not out_arrays.vaults.is_empty():
		node.add_child(WaterMesh.instance(out_arrays.vaults, water.mat_bank, false))
	out_arrays = {}
	var half := _rocks.size() / 2
	_multi(_rocks.slice(0, half), "rocher_%d" % (1 + seed_ % 5), water.mat_rock)
	_multi(_rocks.slice(half), "rocher_%d" % (1 + (seed_ / 5 + 2 + seed_) % 5), water.mat_rock)
	_multi(_blocks, "bloc_%d" % (1 + seed_ % 2), water.mat_ice)
	_multi(_icicles, "stalactites_%d" % (1 + seed_ % 2), water.mat_ice)
	if water.solids and not _known:
		_known = true
		for i in _rocks.size():
			_solid(water, _rocks[i], "rocher_%d" % (1 + (seed_ % 5 if i < half else (seed_ / 5 + 2 + seed_) % 5)), "Un rocher")
		for b in _blocks:
			_solid(water, b, "bloc_%d" % (1 + seed_ % 2), "Un bloc de glace")


func _solid(water: Water, t: Transform3D, model: String, label: String) -> void:
	var box := t * WaterMesh.model(model).get_aabb()
	var at := box.get_center()
	if box.end.y - t.origin.y > Solids.STEP_OVER:
		water.solids.add_round(at.x, at.z, minf(box.size.x, box.size.z) * 0.42, box.position.y, box.end.y, label)


func _multi(xf: Array[Transform3D], model: String, material: Material) -> void:
	if not xf.is_empty():
		var m := MeshKit.multi(WaterMesh.model(model), xf, PackedColorArray(), material)
		m.visibility_range_end = 220.0
		node.add_child(m)


## Empreinte dans la découpe du terrain ; la couleur porte le courant.
func draw_stencil() -> MeshInstance2D:
	if stencil == null:
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		for i in axis.size():
			var f := dir[i] * speed[i] / 10.0
			for u: float in [0.0, 1.0]:
				pts.append(_across(i, u))
				cols.append(Color(1.0, 0.5 + f.x, 0.5 + f.y))
			if i > 0:
				var o := i * 2
				idx.append_array([o - 2, o - 1, o, o, o - 1, o + 1])
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pts
		a[Mesh.ARRAY_COLOR] = cols
		a[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		stencil = MeshInstance2D.new()
		stencil.mesh = mesh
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
	# Les quadrilatères affichés font foi : dans un virage, le plus proche n'est pas toujours le bon.
	for k in int(width * 0.7) * 2 + 4:
		var i := best + ((k + 1) / 2 if k % 2 else -k / 2)
		if i < 0 or i >= axis.size() - 1:
			continue
		var a := _across(i, 0.0)
		var b := _across(i, 1.0)
		var c := _across(i + 1, 1.0)
		var d := _across(i + 1, 0.0)
		if _inside(p, a, b, c) or _inside(p, a, c, d):
			return i if p.distance_squared_to(axis[i]) < p.distance_squared_to(axis[i + 1]) else i + 1
	return -1


static func _inside(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var u := (b - a).cross(p - a)
	var v := (c - b).cross(p - b)
	var w := (a - c).cross(p - c)
	return (u >= 0.0 and v >= 0.0 and w >= 0.0) or (u <= 0.0 and v <= 0.0 and w <= 0.0)


func bank_point(i: int, x: float, z: float) -> Vector2:
	var side := Vector2(dir[i].y, -dir[i].x)
	var u := (Vector2(x, z) - axis[i]).dot(side)
	return axis[i] + side * (left[i] + 1.1 if u > (left[i] - right[i]) * 0.5 else -right[i] - 1.1)
