class_name SkierRagdoll
extends RefCounted
## Corps désarticulé après un choc mortel : des points reliés par des tiges (Verlet), en repère monde.
## Il part de la pose et de la vitesse du skieur, rebondit sur la neige et les volumes durs, puis s'immobilise.

const STEP := 1.0 / 120.0
## Liens : point, point, raideur. La longueur vient du modèle au repos.
const LIENS := [
	["bassin", "hanche_g", 1.0], ["bassin", "hanche_d", 1.0], ["hanche_g", "hanche_d", 1.0], ["cou", "epaule_g", 1.0], ["cou", "epaule_d", 1.0], ["epaule_g", "epaule_d", 1.0],
	["bassin", "cou", 1.0], ["bassin", "epaule_g", 0.5], ["bassin", "epaule_d", 0.5], ["cou", "hanche_g", 0.5], ["cou", "hanche_d", 0.5], ["epaule_g", "hanche_g", 0.12], ["epaule_d", "hanche_d", 0.12],
	["cou", "crane", 1.0], ["crane", "epaule_g", 0.35], ["crane", "epaule_d", 0.35], ["crane", "bassin", 0.2],
	["epaule_g", "coude_g", 1.0], ["coude_g", "main_g", 1.0], ["epaule_d", "coude_d", 1.0], ["coude_d", "main_d", 1.0],
	["hanche_g", "genou_g", 1.0], ["genou_g", "pied_g", 1.0], ["hanche_d", "genou_d", 1.0], ["genou_d", "pied_d", 1.0],
	["pied_g", "orteil_g", 1.0], ["genou_g", "orteil_g", 0.8], ["pied_d", "orteil_d", 1.0], ["genou_d", "orteil_d", 0.8],
]
## Distances minimales : ni genou replié à fond, ni membre dans le corps.
const ECARTS := [["hanche_g", "pied_g", 0.36], ["hanche_d", "pied_d", 0.36], ["epaule_g", "main_g", 0.24], ["epaule_d", "main_d", 0.24], ["genou_g", "genou_d", 0.17], ["pied_g", "pied_d", 0.18],
	["main_g", "bassin", 0.26], ["main_d", "bassin", 0.26], ["coude_g", "bassin", 0.24], ["coude_d", "bassin", 0.24], ["genou_g", "cou", 0.42], ["genou_d", "cou", 0.42], ["main_g", "crane", 0.18], ["main_d", "crane", 0.18]]
const RAYONS := {"bassin": 0.15, "cou": 0.11, "crane": 0.13, "hanche_g": 0.12, "hanche_d": 0.12, "epaule_g": 0.10, "epaule_d": 0.10, "genou_g": 0.08, "genou_d": 0.08, "pied_g": 0.09, "pied_d": 0.09, "orteil_g": 0.05, "orteil_d": 0.05}

## Ski, planche ou bâton éjecté.
class Debris:
	var node: Node3D
	var xf: Transform3D
	var vel: Vector3
	var spin: Vector3
	var stick := false           ## un bâton se couche, un ski se pose à plat

var points := {}                 ## nom -> position (monde)
var debris: Array[Debris] = []
var calm := 0.0                  ## vitesse moyenne des points
var _old := {}
var _long := {}
var _ecarts: Array = ECARTS
var _rest := 0.0
var _start := Vector3.ZERO


## `rest` : articulations au repos ; `now` : les mêmes en repère monde ; `impact` : vitesse avant le choc.
func _init(rest: Dictionary, now: Dictionary, impact: Vector3, board: bool) -> void:
	var liens := LIENS
	if board:   # les deux pieds restent pris dans la planche
		liens = LIENS + [["pied_g", "pied_d", 1.0]]
	for l: Array in liens:
		_long[l] = (rest[l[0]] as Vector3).distance_to(rest[l[1]]) if not (board and l[0] == "pied_g" and l[1] == "pied_d") else 0.56
	points = now.duplicate()
	_start = now.bassin
	# Le choc arrête surtout le bas du corps : le buste continue et bascule.
	var v := impact.limit_length(24.0) * 0.55
	for n: String in points:
		var high := clampf((points[n].y - _start.y + 0.5) * 0.7, 0.2, 1.2)
		_old[n] = points[n] - (v * high + Vector3.UP * minf(impact.length() * 0.10, 2.0)) * STEP


func eject(node: Node3D, xf: Transform3D, impact: Vector3, k: float, stick: bool) -> void:
	var d := Debris.new()
	d.node = node
	d.xf = xf
	d.stick = stick
	var v := impact.limit_length(24.0)
	var side := xf.basis.x.normalized() * k
	d.vel = v * (0.42 if stick else 0.50) + side * (1.2 + v.length() * 0.06) + Vector3.UP * (1.6 + v.length() * 0.07)
	d.spin = Vector3(3.1 * k, 2.4 * k, 1.7) * clampf(v.length() / 12.0, 0.4, 1.6)
	debris.append(d)


func advance(delta: float, ground: Callable, solids: Object) -> void:
	_rest = minf(_rest + delta, 0.1)
	while _rest >= STEP:
		_rest -= STEP
		_tick(ground, solids)


func _tick(ground: Callable, solids: Object) -> void:
	var sum := 0.0
	for n: String in points:
		var p: Vector3 = points[n]
		var move: Vector3 = ((p - _old[n]) * 0.9985).limit_length(0.25)
		sum += move.length() / STEP
		_old[n] = p
		points[n] = p + move + Vector3.DOWN * 9.8 * STEP * STEP
	calm = sum / points.size()
	for pass_ in 5:
		for l: Array in _long:
			_tie(l[0], l[1], _long[l], l[2])
		for e: Array in _ecarts:
			var d: Vector3 = points[e[1]] - points[e[0]]
			if d.length() < float(e[2]):
				_tie(e[0], e[1], e[2], 0.6)
		_joints()
	for n: String in points:
		points[n] = _collide(points[n], n, RAYONS.get(n, 0.055), ground, solids)
	for d in debris:
		_fly(d, ground, solids)


func _tie(a: String, b: String, length: float, stiff: float) -> void:
	var d: Vector3 = points[b] - points[a]
	var l := maxf(d.length(), 1e-4)
	var fix := d * ((l - length) / l * 0.5 * stiff)
	points[a] += fix
	points[b] -= fix


## Genoux et coudes ne plient que dans leur sens.
func _joints() -> void:
	var right: Vector3 = (points.hanche_d - points.hanche_g).normalized()
	var front := ((points.cou as Vector3) - (points.bassin as Vector3)).cross(right).normalized()
	for s: String in ["_g", "_d"]:
		_bend("hanche" + s, "genou" + s, "pied" + s, front, 0.02)
		_bend("epaule" + s, "coude" + s, "main" + s, -front, 0.0)


func _bend(a: String, m: String, b: String, toward: Vector3, least: float) -> void:
	var axis: Vector3 = (points[b] - points[a]).normalized()
	var side := toward - axis * toward.dot(axis)
	if side.length() < 0.35:
		return
	side = side.normalized()
	var out: float = (points[m] - (points[a] + points[b]) * 0.5).dot(side)
	if out < least:
		points[m] += side * (least - out) * 0.35
		points[a] -= side * (least - out) * 0.10
		points[b] -= side * (least - out) * 0.10


## Ce que la neige laisse d'un pas au contact.
func _frotte(move: Vector3) -> Vector3:
	var l := move.length()
	# Frottement sec du corps dans la neige, puis tassement qui l'arrête.
	return move * maxf(1.0 - 6.0 * STEP * STEP / maxf(l, 1e-6), 0.0) * (1.0 - (0.030 if l / STEP > 1.2 else 0.16))


func _pente(p: Vector3, ground: Callable) -> Vector3:
	return Vector3(float(ground.call(p.x - 0.3, p.z)) - float(ground.call(p.x + 0.3, p.z)), 0.6, float(ground.call(p.x, p.z - 0.3)) - float(ground.call(p.x, p.z + 0.3))).normalized()


func _collide(p: Vector3, n: String, r: float, ground: Callable, solids: Object) -> Vector3:
	var y: float = float(ground.call(p.x, p.z)) + r
	if p.y < y:
		var up := _pente(p, ground)
		# On ressort droit de la pente : à la verticale, une paroi lancerait le corps vers le haut.
		p += up * (y - p.y) * up.y
		var reste := maxf(float(ground.call(p.x, p.z)) + r - p.y, 0.0)
		# La neige freine et n'amortit presque pas de rebond.
		var move: Vector3 = p - _old[n]
		p.y += reste
		var into := minf(move.dot(up), 0.0)
		move -= up * into * 1.08
		_old[n] = p - _frotte(move)
	if solids:
		var hit: Object = solids.call("touch", p, r, r)
		if hit:
			var push: Vector3 = hit.get("push")
			var out: Vector3 = hit.get("normal")
			p += push
			var move: Vector3 = p - push - _old[n]
			move -= out * minf(move.dot(out), 0.0) * 1.2
			_old[n] = p - move * 0.90
	return p


func _fly(d: Debris, ground: Callable, solids: Object) -> void:
	d.vel += Vector3.DOWN * 9.8 * STEP
	d.xf.origin += d.vel * STEP
	if d.spin.length() > 0.01:
		d.xf.basis = Basis(d.spin.normalized(), d.spin.length() * STEP) * d.xf.basis
	var o := d.xf.origin
	if solids:
		var hit: Object = solids.call("touch", o, 0.12, 0.2)
		if hit:
			d.xf.origin += hit.get("push") as Vector3
			d.vel = d.vel.bounce(hit.get("normal")) * 0.4
	# Les deux bouts touchent la neige : on redresse, on glisse, on s'arrête.
	var along := d.xf.basis.y if d.stick else d.xf.basis.z
	var ends := [o - along * 1.0, o + along * 0.05] if d.stick else [o - along * 0.8, o + along * 0.8]
	var up := Vector3(float(ground.call(o.x - 0.4, o.z)) - float(ground.call(o.x + 0.4, o.z)), 0.8, float(ground.call(o.x, o.z - 0.4)) - float(ground.call(o.x, o.z + 0.4))).normalized()
	var low := 0.0
	for e: Vector3 in ends:
		low = maxf(low, float(ground.call(e.x, e.z)) + (0.02 if d.stick else 0.0) - e.y)
	if low <= 0.0:
		return
	var flat := (along - up * along.dot(up)).normalized()
	var goal := Basis(flat.cross(up), flat, up) if d.stick else Basis(up.cross(flat), up, flat)
	d.xf.basis = d.xf.basis.orthonormalized().slerp(goal.orthonormalized(), 0.10)
	d.xf.origin.y += low * 0.5
	d.vel -= up * minf(d.vel.dot(up), 0.0) * 1.15
	d.vel *= 0.975 if d.vel.length() > 0.6 else 0.80
	d.spin *= 0.90
