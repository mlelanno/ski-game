class_name SkierModel
extends Node3D
## Skieur animé sans animation enregistrée : la physique donne l'équilibre, la
## cinématique inverse place genoux et coudes. Modèle : outils/blender/skieur.py.
## Repère local : x à droite, y perpendiculaire à la neige, -z vers l'avant.

const SCENE := "res://assets/models/skieur/skieur.glb"
const OUTFITS := [
	{"name": "Balise", "coat": Color("dd3b26"), "coat2": Color("232e5c"), "pants": Color("2b3768"), "pants2": Color("1c2547"), "hat": Color("f6b92b"), "lens": Color("3f9fb5"), "skis": Color("f4f1ea"), "deco": Color("dd3b26"), "scarf": Color("f6b92b"), "pack": Color("3b4a86")},
	{"name": "Glacier", "coat": Color("2b8bb0"), "coat2": Color("f4f1ea"), "pants": Color("20305f"), "pants2": Color("2b8bb0"), "hat": Color("f4f1ea"), "lens": Color("e08a1e"), "skis": Color("dd3b26"), "deco": Color("1c2547"), "scarf": Color("dd3b26"), "pack": Color("1c2547")},
	{"name": "Mélèze", "coat": Color("2f6f5c"), "coat2": Color("d9942f"), "pants": Color("5b3a2c"), "pants2": Color("43291f"), "hat": Color("d9942f"), "lens": Color("b5502f"), "skis": Color("e3c07a"), "deco": Color("1f4a48"), "scarf": Color("dd3b26"), "pack": Color("7a4a2c")},
	{"name": "Gentiane", "coat": Color("5b49b8"), "coat2": Color("ef7f9b"), "pants": Color("262a52"), "pants2": Color("3a3f78"), "hat": Color("ef7f9b"), "lens": Color("6fc7bd"), "skis": Color("6fc7bd"), "deco": Color("5b49b8"), "scarf": Color("f4f1ea"), "pack": Color("262a52")},
	{"name": "Refuge", "coat": Color("f0b02c"), "coat2": Color("8c2f45"), "pants": Color("8c2f45"), "pants2": Color("6a2236"), "hat": Color("1f7d80"), "lens": Color("2f3f80"), "skis": Color("1f7d80"), "deco": Color("f0b02c"), "scarf": Color("1f7d80"), "pack": Color("5b3a2c")},
	{"name": "Nuit polaire", "coat": Color("27325f"), "coat2": Color("4fb8a8"), "pants": Color("171d38"), "pants2": Color("27325f"), "hat": Color("4fb8a8"), "lens": Color("f6b92b"), "skis": Color("27325f"), "deco": Color("f6b92b"), "scarf": Color("dd3b26"), "pack": Color("3a4680")},
]
const SKIN := Color("e0a583")
const SOLE := 0.034            ## semelle de la chaussure au-dessus de la semelle du ski
const BONES := ["bassin", "taille", "buste", "cou", "tete", "foulard1", "foulard2", "foulard3",
	"epaule_g", "coude_g", "main_g", "hanche_g", "genou_g", "pied_g", "epaule_d", "coude_d", "main_d", "hanche_d", "genou_d", "pied_d"]

var board := false
var _root := Node3D.new()
var _skeleton: Skeleton3D
var _bone := {}                ## nom -> [indice, repère de repos]
var _j := {}                   ## nom -> articulation au repos
var _skis: Array[MeshInstance3D] = []
var _poles: Array[MeshInstance3D] = []
var _plank: MeshInstance3D
var _mats: Array[ShaderMaterial] = []

# Gestes lissés, en retard les uns sur les autres comme un vrai corps
var _lean := 0.0
var _tuck := 0.0
var _skid := 0.0
var _skid_side := 1.0
var _plow := 0.0
var _air := 0.0
var _push := 0.0
var _leg := 0.0
var _look := 0.0
var _counter := 0.0
var _wild := 0.0               ## déséquilibre
var _lie := 0.0                ## au sol
var _roll := 0.0
var _seat := 0.0
var _tow := 0.0
var _plant := 0.0
var _plant_side := 1
var _plant_at := Vector3.ZERO
var _was_edge := 0.0
var _fast := 0.0
var _time := 0.0
var _hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hands_v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _powder := 0.0
var _scarf: Array[Vector3] = []
var _scarf_old: Array[Vector3] = []
var _breeze := Vector3.ZERO


func _init() -> void:
	add_child(_root)
	var scene := (load(SCENE) as PackedScene).instantiate()
	_skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]
	for n: String in BONES:
		var i := _skeleton.find_bone(n)
		_bone[n] = [i, _skeleton.get_bone_global_rest(i)]
		_j[n] = _skeleton.get_bone_global_rest(i).origin
	_skeleton.get_parent().remove_child(_skeleton)
	_skeleton.owner = null
	_root.add_child(_skeleton)
	var body := _skeleton.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	body.extra_cull_margin = 2.0
	_paint(body)
	for i in 2:
		_skis.append(_gear(scene, "Ski"))
		_poles.append(_gear(scene, "Baton"))
	_plank = _gear(scene, "Planche")
	scene.free()


func _gear(scene: Node, key: String) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = (scene.find_child(key, true, false) as MeshInstance3D).mesh
	_root.add_child(n)
	_paint(n)
	return n


func _paint(n: MeshInstance3D) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/skier.gdshader")
	n.material_override = m
	_mats.append(m)


func dress(index: int, snowboard: bool) -> void:
	board = snowboard
	var o: Dictionary = OUTFITS[posmod(index, OUTFITS.size())]
	var ink := Color("1c2547")
	var table: Array[Color] = [o.coat, o.coat2, o.pants, o.pants2, o.hat, ink, o.lens, SKIN,
		Color("39436b"), Color("262d4d"), o.skis, o.deco, Color("8b98ad"), o.pack, o.scarf, ink]
	for m in _mats:
		m.set_shader_parameter("slots", PackedColorArray(table))
	for n in _skis + _poles:
		n.visible = not board
	_plank.visible = board


# ---------------------------------------------------------------- outils

static func _ease(rate: float, dt: float) -> float:
	return 1.0 - exp(-rate * dt)


static func _s(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)


## Repère posé en `a`, y vers `b`, z à l'opposé de `front`.
static func _aim(a: Vector3, b: Vector3, front: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	var z := -front + y * front.dot(y)
	z = z.normalized() if z.length_squared() > 1e-6 else y.cross(Vector3.RIGHT).normalized()
	return Transform3D(Basis(y.cross(z), y, z), a)


## Genou ou coude : troisième point du triangle, plié vers `hint`.
static func _joint(a: Vector3, b: Vector3, l1: float, l2: float, hint: Vector3) -> Vector3:
	var d := clampf(a.distance_to(b), 0.05, l1 + l2 - 0.001)
	var dir := (b - a).normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	return a + dir * x + (hint - dir * hint.dot(dir)).normalized() * h


## Place un os : `move` envoie la pose de repos vers la pose voulue.
func _put(bone: String, move: Transform3D) -> void:
	_skeleton.set_bone_pose(_bone[bone][0], move * (_bone[bone][1] as Transform3D))


static func _turned(origin: Vector3, basis_: Basis, rest: Vector3) -> Transform3D:
	return Transform3D(basis_, origin - basis_ * rest)


# ---------------------------------------------------------------- entrée : la physique

func pose_from(s: Skier, c: Skier.Controls, delta: float) -> void:
	var v := s.speed()
	_time += delta
	_seat = 0.0
	_tow = 0.0
	var up := s.normal if not s.airborne else s.normal.slerp(Vector3.UP, clampf(s.air_time * 0.9, 0.0, 0.6))
	var f := Vector3(-sin(s.view_yaw), 0, -cos(s.view_yaw))
	f = (f - up * f.dot(up)).normalized()
	var goal := Basis(f.cross(up).normalized(), up, -f).orthonormalized()
	_root.basis = _root.basis.orthonormalized().slerp(goal, _ease(22.0 if not s.airborne else 9.0, delta))
	position = s.view_pos - up * s.dip()

	var down := s.fall_timer > 0.0
	_fast = lerpf(_fast, clampf(v / 30.0, 0.0, 1.0), _ease(3.0, delta))
	# À l'arrêt ou presque, en travers de la pente, on se tient d'aplomb et non d'équerre avec la neige.
	var plumb := goal.inverse() * Vector3.UP
	var still := (1.0 - smoothstep(0.0, Tuning.PLUMB_SPEED, s.speed())) * float(not s.airborne)
	_lean = lerpf(_lean, s.lean * 0.95 + clampf(atan2(plumb.x, plumb.y), -0.6, 0.6) * still, _ease(16.0, delta))
	_tuck = lerpf(_tuck, s.crouch if s.charge < 0.05 else 0.35 * s.charge, _ease(8.0, delta))
	_air = lerpf(_air, float(s.airborne), _ease(9.0, delta))
	_push = lerpf(_push, s.pushing if s.mode == Skier.Mode.GLISSE else _s(0.1, 1.0, v), _ease(8.0, delta))
	_leg = lerpf(_leg, s.leg - 0.12 * s.charge, _ease(30.0, delta))
	if absf(s.edge) > 0.15:
		_skid_side = signf(s.edge)
	var stop := s.braking * float(not s.airborne)
	_skid = lerpf(_skid, stop * _s(3.5, 8.0, v) * _skid_side, _ease(9.0, delta))
	_plow = lerpf(_plow, stop * _s(7.0, 3.5, v), _ease(8.0, delta))
	var drift := 0.0
	if v > 3.0:
		drift = clampf(wrapf(atan2(-s.vel.x, -s.vel.z) - s.view_yaw, -PI, PI), -1.2, 1.2)
	_look = lerpf(_look, clampf(-c.steer * 0.55 - s.turn * 0.35 + drift * 0.6, -1.1, 1.1), _ease(10.0, delta))
	_counter = lerpf(_counter, clampf(s.edge * 0.38 + drift * 0.55, -0.8, 0.8), _ease(6.0, delta))
	_wild = lerpf(_wild, clampf((1.0 - s.balance) * 1.6, 0.0, 1.0), _ease(12.0, delta))
	_breeze = s.wind

	# Planté de bâton au changement de carre.
	if s.edge * _was_edge < 0.0 and absf(s.edge) > 0.02 and v > 3.5 and _tuck < 0.5 and not s.airborne and not down and not board:
		_plant = 1.0
		_plant_side = 1 if s.edge > 0.0 else 0
		var sx := 0.42 if s.edge > 0.0 else -0.42
		_plant_at = to_global(_root.basis * Vector3(sx, 0.0, -0.75)) + s.vel * 0.12
	if absf(s.edge) > 0.02:
		_was_edge = s.edge
	_plant = move_toward(_plant, 0.0, delta * 2.4)

	# Chute : culbute, glissade sur le flanc, puis on se redresse en secouant la neige.
	if down:
		var rise := _s(Tuning.RISE_TIME, 0.12, s.fall_timer)
		_lie = _s(0.0, 0.20, s.fall_age) * (1.0 - rise)
		var flips := TAU * (1.0 if v > 7.0 or _roll > 0.5 else 0.0)
		_roll = maxf(_roll, flips * _s(0.0, 0.95, s.fall_age))
		_skid_side = s.fall_side
		_powder = maxf(_powder, 0.95 * _s(0.1, 0.5, s.fall_age))
	else:
		_lie = lerpf(_lie, 0.0, _ease(12.0, delta))
		_roll = 0.0
		var storm := s.sky.snowfall() * 0.42 if s.sky else 0.0
		var plume := s.softness() * _fast * 0.5
		var goal_p := maxf(storm, plume)
		_powder = move_toward(_powder, goal_p, delta * (0.05 if goal_p > _powder else 0.22))
	_solve(s.push_phase, s.mode == Skier.Mode.PEAUX, delta, v)
	var bend := clampf((s.load_ - 1.0) * 0.035 + s.softness() * 0.06 * float(not s.airborne), -0.03, 0.10) * (1.0 - _air)
	for i in 2:
		_mats[1 + i * 2].set_shader_parameter("flex", bend)
	_mats[5].set_shader_parameter("flex", bend * 0.7)


## Assis sur un télésiège, ou debout au téléski.
func pose_seated(xf: Transform3D, standing := false) -> void:
	var dt := get_process_delta_time()
	_time += dt
	position = xf.origin
	_root.basis = xf.basis.orthonormalized()
	_seat = 0.0 if standing else 1.0
	_tow = 1.0 if standing else 0.0
	_lean = 0.0
	_tuck = 0.0
	_skid = 0.0
	_plow = 0.0
	_air = 0.0
	_push = 0.0
	_lie = 0.0
	_roll = 0.0
	_wild = 0.0
	_plant = 0.0
	_leg = -0.03
	_look = 0.7 * sin(_time * 0.23) * _s(0.2, 0.9, absf(sin(_time * 0.11)))
	_counter = _look * -0.15
	_powder = move_toward(_powder, 0.0, dt * 0.1)
	_solve(0.0, false, dt, 0.0)


# ---------------------------------------------------------------- corps

func _solve(phase: float, climbing: bool, dt: float, v: float) -> void:
	var lean := _lean * (1.0 - _lie) * (1.0 - _air * 0.6)
	var side_in := signf(lean)
	var amount := absf(lean)
	var stand := 1.0 - _seat
	var face := -1.25 * stand if board else 0.0      # en snowboard, le corps est de profil
	var beat := sin(phase * TAU)                       # poussée : > 0 on tire sur les bâtons
	var thrust := _push * maxf(beat, 0.0) * float(not climbing)
	var recover := _push * maxf(-beat, 0.0) * float(not climbing)
	var wave := Vector3(sin(_time * 9.0), sin(_time * 7.3 + 1.0), sin(_time * 8.1 + 2.0))
	var breath := sin(_time * 1.7) * 0.006 * (1.0 - _fast)

	# --- pieds et skis
	var skid_yaw := -_skid * 1.12
	var width := 0.125 + 0.05 * amount + 0.03 * _air + 0.14 * _plow + 0.05 * absf(_skid) + 0.10 * _lie + 0.02 * _tuck
	var soles: Array[Transform3D] = []
	for i in 2:
		var k := -1.0 if i == 0 else 1.0
		var ski_yaw := skid_yaw - k * _plow * 0.42
		var tilt := lean * 1.02 + signf(lean) * minf(amount, 0.3) * 0.35 + _skid * 0.42 - k * _plow * 0.30
		var ahead := -k * side_in * minf(amount, 0.6) * 0.17
		var at := Vector3(k * width, 0.0, ahead)
		var pitch := 0.0
		if board:
			at = Vector3(0, 0, -0.26 if i == 0 else 0.26)
			ski_yaw = skid_yaw
		if climbing or (_push > 0.05 and not climbing and not board):
			var stride := sin(phase * TAU + (0.0 if i == 0 else PI))
			at.z += stride * (0.24 if climbing else 0.05) * _push
			at.y += maxf(cos(phase * TAU + (0.0 if i == 0 else PI)), 0.0) * 0.05 * _push * float(climbing)
		at.y += _air * (0.10 + 0.03 * k * wave.x * _air)
		pitch += _air * (0.16 + 0.05 * k)
		if _lie > 0.0:
			ski_yaw += _lie * (k * 0.55 + 0.25 * wave.x * _fast)
			pitch += _lie * k * 0.35
			at += Vector3(0.0, 0.16 * (1.0 + k), 0.14 * k + 0.10 * wave.y * _fast) * _lie
		if _seat > 0.0:
			at = Vector3(k * 0.13, -0.43, -0.47)
			pitch = -0.10 + 0.05 * sin(_time * 1.3 + k)
			ski_yaw = -k * 0.03
			tilt = 0.0
			if board:
				at = Vector3(k * 0.0, -0.43, -0.47) + Vector3(0.26 * k, 0, 0)
		var b := Basis(Vector3.UP, ski_yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, -tilt)
		at = Basis(Vector3.UP, skid_yaw) * at if _seat == 0.0 else at
		at.y += absf(sin(tilt)) * (0.045 if not board else 0.11)
		if i == 0 or not board:
			(_plank if board else _skis[i]).transform = Transform3D(b if _seat == 0.0 or not board else Basis(Vector3.UP, PI * 0.5), at if not board else Vector3(0, at.y, 0) if _seat == 0.0 else Vector3(0, -0.43, -0.47))
		var foot := b
		if board:
			foot = b * Basis(Vector3.UP, (-PI * 0.5 + (0.26 if i == 0 else -0.10)) * stand)
		soles.append(Transform3D(foot, at + b.y * SOLE))

	# --- bassin : au-dessus des pieds, incliné vers l'intérieur du virage
	var height := 0.775 + breath + clampf(_leg, -0.36, 0.13) - 0.055 * float(not climbing) - 0.24 * _tuck - 0.07 * amount - 0.10 * absf(_skid) - 0.06 * _plow - 0.09 * thrust + 0.05 * recover - 0.12 * _air - 0.12 * _wild
	height = clampf(lerpf(height, 0.56, _lie), 0.40, 0.90)
	var off := lean * 0.86
	var back := 0.05 + 0.03 * float(not climbing) + 0.13 * _tuck + 0.16 * absf(_skid) + 0.05 * _plow + 0.05 * thrust + 0.05 * _air
	var hip := Vector3(sin(off) * height, cos(off) * height, back)
	if board:
		hip = Vector3(sin(off) * height - 0.10 * (1.0 - amount) - 0.10 * absf(_skid) * -signf(_skid), cos(off) * height, 0.0)
	if _seat > 0.0:
		hip = Vector3(0, 0.10, 0.03)
	var pelvis_yaw := face + skid_yaw * 0.45 + _counter * 0.6
	var pelvis_b := Basis.from_euler(Vector3(-0.28 - 0.42 * _tuck - 0.18 * thrust + 0.10 * _air + 0.35 * _seat, pelvis_yaw, -lean * 0.52 + 0.10 * _skid))
	if board and stand > 0.0:   # de profil, s'incliner c'est se pencher ou s'asseoir
		pelvis_b = Basis(Vector3.BACK, -lean * 0.45) * Basis(Vector3.UP, pelvis_yaw) * Basis(Vector3.RIGHT, -0.22 - 0.35 * _tuck)
	var mid := Vector3(0, (_j.hanche_g as Vector3).y, 0)
	var ankles: Array[Vector3] = []
	for i in 2:
		var rest: Vector3 = _j["pied_g" if i == 0 else "pied_d"]
		ankles.append(soles[i] * Vector3(0, rest.y - 0.021, rest.z))
	var l1: float = (_j.hanche_g as Vector3).distance_to(_j.genou_g)
	var l2: float = (_j.genou_g as Vector3).distance_to(_j.pied_g)
	for n in 3:   # jamais plus loin que la longueur des jambes
		for i in 2:
			var h := hip + pelvis_b * ((_j["hanche_g" if i == 0 else "hanche_d"] as Vector3) - mid)
			var over := h.distance_to(ankles[i]) - (l1 + l2 - 0.012)
			if over > 0.0:
				hip += (ankles[i] - h).normalized() * over
	var pelvis := _turned(hip, pelvis_b, mid)

	# --- buste : contre-rotation, angulation, dos rond
	var bow := 0.50 + 0.62 * _tuck + 0.62 * thrust - 0.22 * recover + 0.12 * absf(_skid) + 0.12 * amount - 0.12 * _air - 0.42 * _seat + 0.20 * _lie - 0.16 * _tow
	bow = clampf(bow + 0.10 * _fast + _wild * 0.35 * wave.z, 0.0, 1.32)
	var chest_yaw := face * 0.72 + skid_yaw * 0.10 + _counter
	var chest_b := Basis.from_euler(Vector3(-bow, chest_yaw, -lean * 0.24 + _wild * 0.35 * wave.x))
	if board and stand > 0.0:
		chest_b = Basis(Vector3.BACK, -lean * 0.30 - 0.0) * Basis(Vector3.UP, chest_yaw) * Basis(Vector3.RIGHT, -0.36 - 0.5 * _tuck)
	var waist := _turned(pelvis * (_j.taille as Vector3), pelvis_b.slerp(chest_b, 0.5), _j.taille)
	var chest := _turned(waist * (_j.buste as Vector3), chest_b, _j.buste)
	# Tête : elle regarde où l'on va, à plat malgré l'inclinaison.
	var shake := sin(_time * 26.0) * 0.45 * _s(0.75, 0.35, _lie) * _s(0.02, 0.2, _lie)
	var head_b := Basis.from_euler(Vector3(-0.10 - 0.14 * _tuck + 0.12 * _lie + 0.10 * thrust, _look + shake + face * 0.10, -lean * 0.16))
	var neck := _turned(chest * (_j.cou as Vector3), chest_b.slerp(head_b, 0.45), _j.cou)
	_put("bassin", pelvis)
	_put("taille", waist)
	_put("buste", chest)
	_put("cou", neck)
	_put("tete", _turned(neck * (_j.tete as Vector3), head_b, _j.tete))

	# --- jambes
	for i in 2:
		var s := "_g" if i == 0 else "_d"
		var k := -1.0 if i == 0 else 1.0
		var h := pelvis * (_j["hanche" + s] as Vector3)
		var ahead := (soles[i].basis * Vector3.FORWARD) + Vector3(sin(lean) * 0.7 + k * 0.10 - k * _plow * 0.35, 0.12, 0)
		var knee := _joint(h, ankles[i], l1, l2, ahead)
		_put("hanche" + s, _aim(h, knee, ahead) * _aim(_j["hanche" + s], _j["genou" + s], Vector3.FORWARD).affine_inverse())
		_put("genou" + s, _aim(knee, ankles[i], ahead) * _aim(_j["genou" + s], _j["pied" + s], Vector3.FORWARD).affine_inverse())
		var rest: Vector3 = _j["pied" + s]
		_put("pied" + s, _turned(soles[i].origin, soles[i].basis, Vector3(rest.x, 0.021, 0)))

	_arms(chest, hip, lean, phase, thrust, recover, climbing, wave, dt)
	_tie_scarf(chest, dt, v)

	# --- culbute et position couchée : tout le corps tourne autour du bassin
	var pivot := Vector3(0, 0.42, 0)
	var tumble := Basis(Vector3.RIGHT, -_roll) * Basis(Vector3.BACK, -_skid_side * 1.30 * _lie)
	var lift := 0.40 * absf(sin(_roll * 0.5)) - 0.27 * _lie
	_skeleton.transform = Transform3D(tumble, pivot - tumble * pivot + Vector3(0, lift, 0))
	for n: MeshInstance3D in _skis + _poles + [_plank]:
		n.transform = _skeleton.transform * n.transform


func _arms(chest: Transform3D, hip: Vector3, lean: float, phase: float, thrust: float, recover: float, climbing: bool, wave: Vector3, dt: float) -> void:
	var upper: float = (_j.epaule_g as Vector3).distance_to(_j.coude_g)
	var fore: float = (_j.coude_g as Vector3).distance_to(_j.main_g)
	var heart := chest * Vector3(0, 1.33, 0)
	var facing := Basis(Vector3.UP, _counter * 0.7 + (-1.0 if board and _seat == 0.0 else 0.0))
	for i in 2:
		var s := "_g" if i == 0 else "_d"
		var k := -1.0 if i == 0 else 1.0
		var inner := k * signf(lean) * minf(absf(lean), 0.7)       # > 0 : bras intérieur au virage
		var shoulder := chest * (_j["epaule" + s] as Vector3)
		# Mains devant, écartées, comme on tient un plateau.
		var goal := heart + facing * Vector3(k * (0.35 + 0.05 * _fast), -0.27 + 0.10 * inner, -0.37 - 0.05 * inner)
		goal.x += lean * 0.05
		goal = goal.lerp(heart + facing * Vector3(k * 0.10, -0.17, -0.40), _tuck * (1.0 - _push))
		goal = goal.lerp(heart + facing * Vector3(k * 0.50, -0.10, -0.12) + wave * 0.05, _air * (1.0 - 0.7 * _tuck))
		goal += facing * Vector3(k * 0.10, 0.03, 0.06) * (absf(_skid) + _plow * 0.6)
		if _push > 0.01:
			if climbing:
				var swing := sin(phase * TAU + (0.0 if i == 1 else PI))
				goal = goal.lerp(heart + Vector3(k * 0.27, -0.33, -0.22 - 0.26 * swing), _push)
			else:   # double poussée : loin devant, puis derrière les hanches
				var pull := smoothstep(-0.9, 0.9, sin(phase * TAU - 0.9))
				goal = goal.lerp(heart + Vector3(k * 0.27, lerpf(-0.05, -0.50, pull), lerpf(-0.46, 0.16, pull)), _push)
		if _plant > 0.0 and i == _plant_side:
			var reach := sin(clampf(_plant, 0.0, 1.0) * PI)
			goal += facing * Vector3(-k * 0.02, 0.06, -0.15) * reach
		if _wild > 0.01:   # moulinets pour se rattraper
			goal = goal.lerp(heart + Vector3(k * 0.45, 0.10 + 0.26 * sin(_time * 15.0 + i * 2.2), 0.26 * cos(_time * 15.0 + i * 2.2)), _wild * 0.8)
		if _lie > 0.0:
			goal = goal.lerp(heart + Vector3(k * 0.34, 0.24 + 0.14 * wave.x * _fast, -0.16 * k + 0.14 * wave.z * _fast), _lie)
		if board and _seat == 0.0:
			goal = goal.lerp(heart + Basis(Vector3.UP, -0.95) * Vector3(k * 0.44, -0.28 - 0.12 * absf(lean) * float(i == 0), -0.10), 1.0 - maxf(_wild, _lie))
		if _seat > 0.0:
			goal = Vector3(k * 0.17, 0.27, -0.26)
		if _tow > 0.0:
			goal = heart + Vector3(k * 0.05, -0.20 + 0.10 * k, -0.34)
		# Les mains suivent avec un peu de ressort.
		if dt >= 0.5 or _hands[i].distance_to(goal) > 1.5 or _seat > 0.0:
			_hands[i] = goal
			_hands_v[i] = Vector3.ZERO
		else:
			var left := minf(dt, 0.1)
			while left > 0.0:
				var h := minf(left, 1.0 / 120.0)
				_hands_v[i] += ((goal - _hands[i]) * 420.0 - _hands_v[i] * 27.0) * h
				_hands[i] += _hands_v[i] * h
				left -= h
		var hand := shoulder + (_hands[i] - shoulder).limit_length(upper + fore - 0.015)
		var bend := facing * Vector3(k * 0.75, -0.55, 0.45)
		if _tuck > 0.5:
			bend = Vector3(k * 0.45, -0.85, 0.2)
		var elbow := _joint(shoulder, hand, upper, fore, bend)
		var rest_bend := Vector3(k * 0.3, -0.3, 0.9)
		_put("epaule" + s, _aim(shoulder, elbow, bend) * _aim(_j["epaule" + s], _j["coude" + s], rest_bend).affine_inverse())
		_put("coude" + s, _aim(elbow, hand, bend) * _aim(_j["coude" + s], _j["main" + s], rest_bend).affine_inverse())
		var reach_dir := (hand - elbow).normalized()
		var wrist := _aim(hand, hand + reach_dir, bend) * _aim(_j["main" + s], (_j["main" + s] as Vector3) * 2.0 - (_j["coude" + s] as Vector3), rest_bend).affine_inverse()
		_put("main" + s, wrist)
		_pole(i, hand + reach_dir * 0.065, k, phase, climbing, hip)


## Le bâton traîne en arrière, pique au planté, se range sous le bras en recherche de vitesse.
func _pole(i: int, grip: Vector3, k: float, phase: float, climbing: bool, hip: Vector3) -> void:
	var length := 1.02
	var dir := Vector3(k * 0.16, -0.60, 0.72)
	dir = dir.lerp(Vector3(k * 0.10, -0.10, 1.0), _tuck * (1.0 - _push))
	dir = dir.lerp(Vector3(k * 0.45, -0.45, 0.75), maxf(_air, _wild))
	if _push > 0.01:
		var swing := sin(phase * TAU + (0.0 if i == 1 else PI)) if climbing else 0.0
		dir = dir.lerp(Vector3(k * 0.05, -0.85, 0.42 - 0.25 * swing), _push)
	if _lie > 0.0:
		dir = dir.lerp(Vector3(k * 0.9, 0.25, 0.4 * k), _lie)
	dir = dir.normalized()
	if _plant > 0.0 and i == _plant_side:
		var to := _root.basis.inverse() * (_plant_at - global_position) - grip
		var w := smoothstep(0.0, 0.35, _plant) * smoothstep(1.0, 0.75, _plant) * smoothstep(1.75, 1.15, to.length())
		if to.length() > 0.3 and w > 0.0:
			dir = dir.slerp(to.normalized(), w)
	if _seat > 0.0:
		dir = Vector3(-k * 0.35, -0.18, -0.95).normalized()
	elif _lie < 0.5 and _air < 0.5:   # la pointe effleure la neige sans la traverser
		var low := grip.y - 0.015
		if -dir.y * length > low:
			var y := -clampf(low / length, -0.9, 0.98)
			var flat := Vector3(dir.x, 0, dir.z)
			flat = flat.normalized() if flat.length() > 0.05 else Vector3.BACK
			dir = flat * sqrt(maxf(1.0 - y * y, 0.0)) + Vector3(0, y, 0)
	var y_axis := -dir
	var x := y_axis.cross(Vector3.BACK if absf(y_axis.z) < 0.9 else Vector3.UP).normalized()
	_poles[i].transform = Transform3D(Basis(x, y_axis, x.cross(y_axis)), grip)


## Le foulard montre le vent : trois maillons qui tombent, flottent et claquent.
func _tie_scarf(chest: Transform3D, dt: float, v: float) -> void:
	var names := ["foulard1", "foulard2", "foulard3"]
	var to_world := global_transform * _root.transform if is_inside_tree() else Transform3D(_root.basis, position)
	var anchor := to_world * (chest * (_j.foulard1 as Vector3))
	var link := [(_j.foulard1 as Vector3).distance_to(_j.foulard2), (_j.foulard2 as Vector3).distance_to(_j.foulard3), 0.14]
	if _scarf.size() < 4 or _scarf[0].distance_to(anchor) > 4.0 or dt >= 0.5:
		_scarf.assign([anchor, anchor + to_world.basis * Vector3(0, -0.08, 0.10), anchor + to_world.basis * Vector3(0, -0.18, 0.16), anchor + to_world.basis * Vector3(0, -0.30, 0.18)])
		_scarf_old = _scarf.duplicate()
	var shift := anchor - _scarf[0]
	var steps := clampi(ceili(dt / 0.012), 1, 9)
	var h := minf(dt, 0.1) / steps
	var gust := Vector3(sin(_time * 11.0), sin(_time * 13.7) * 0.7, cos(_time * 9.1))
	for n in steps:
		_scarf[0] += shift / steps
		for i in range(1, 4):
			var p := _scarf[i]
			var move := (p - _scarf_old[i]) / maxf(h, 1e-4)
			var air := _breeze - move + gust * (1.0 + v * 0.35)
			move += (Vector3(0, -9.8, 0) + air * air.length() * 0.16 + air * 0.8) * h
			_scarf_old[i] = p
			_scarf[i] = p + move.limit_length(60.0) * h
		for pass_ in 2:
			for i in range(1, 4):
				_scarf[i] = _scarf[i - 1] + (_scarf[i] - _scarf[i - 1]).normalized() * float(link[i - 1])
				var local := chest.affine_inverse() * (to_world.affine_inverse() * _scarf[i])
				if local.z < 0.13 and absf(local.x) < 0.26 and local.y < 1.45:   # ne traverse pas le dos ni le sac
					local.z = 0.13
					_scarf[i] = to_world * (chest * local)
	var back := to_world.affine_inverse()
	var rests := [_j.foulard1, _j.foulard2, _j.foulard3, Vector3(0.105, 1.10, 0.255)]
	for i in 3:
		var a := back * _scarf[i]
		var b := back * _scarf[i + 1]
		_put(names[i], _aim(a, b, chest.basis * Vector3(0, 0.6, -0.8)) * _aim(rests[i], rests[i + 1], Vector3(0, 0.6, -0.8)).affine_inverse())
