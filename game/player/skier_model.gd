class_name SkierModel
extends Node3D
## Personnage low-poly articulé : bonnet à pompon, grosse tête, gestes simples.

const OUTFITS := [
	{"name": "Soleil", "coat": Color("ff8a4c"), "pants": Color("2f4a6b"), "hat": Color("2e9e9b"), "skis": Color("f7d154")},
	{"name": "Glacier", "coat": Color("4aa8d8"), "pants": Color("f3efe6"), "hat": Color("e8624a"), "skis": Color("e8624a")},
	{"name": "Sapin", "coat": Color("3da07a"), "pants": Color("4b3d36"), "hat": Color("f0c04c"), "skis": Color("f3efe6")},
	{"name": "Myrtille", "coat": Color("8a6bbf"), "pants": Color("2b2f45"), "hat": Color("ff9fb0"), "skis": Color("6fd0c0")},
	{"name": "Rétro", "coat": Color("e84f7a"), "pants": Color("3ec1c9"), "hat": Color("f7e04c"), "skis": Color("8a6bbf")},
]
const SKIN := Color("f2c9a8")

var board := false
var _root := Node3D.new()       ## suit la pente et la carre
var _body := Node3D.new()
var _parts := {}
var _outfit: Dictionary
var _tumble := 0.0
var _walk := 0.0
var _spin_view := 0.0


func _init() -> void:
	add_child(_root)
	_root.add_child(_body)


func dress(index: int, snowboard: bool) -> void:
	board = snowboard
	_outfit = OUTFITS[index % OUTFITS.size()]
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	for c in _root.get_children():
		if c != _body:
			_root.remove_child(c)
			c.queue_free()
	_parts.clear()
	var coat: Color = _outfit.coat
	var pants: Color = _outfit.pants
	_part("torso", func(k: MeshKit) -> void:
		k.cone(Vector3(0, -0.02, 0), 0.24, 0.30, 0.34, 8, coat)
		k.cone(Vector3(0, 0.32, 0), 0.30, 0.17, 0.24, 8, coat.lightened(0.08))
		k.cone(Vector3(0, 0.50, 0), 0.19, 0.17, 0.12, 8, _outfit.hat)      # tour de cou
		k.at(Vector3(0, 0.24, 0.27), Vector3(0.34, 0.42, 0.2), pants.lightened(0.15), coat.darkened(0.2))  # sac
		k.at(Vector3(0, 0.05, -0.02), Vector3(0.52, 0.07, 0.46), coat.darkened(0.3)))
	_part("head", func(k: MeshKit) -> void:
		k.blob(Vector3(0, 0.2, 0), Vector3(0.235, 0.25, 0.235), SKIN)
		k.at(Vector3(0, 0.23, -0.19), Vector3(0.36, 0.14, 0.12), Color("24324a"))
		k.at(Vector3(0, 0.235, -0.255), Vector3(0.29, 0.09, 0.02), Color("ffb84a"))
		k.at(Vector3(0, 0.13, -0.245), Vector3(0.07, 0.06, 0.06), SKIN.darkened(0.08))
		k.cone(Vector3(0, 0.28, 0), 0.262, 0.262, 0.09, 9, Color("fff8ec"))
		k.cone(Vector3(0, 0.36, 0), 0.25, 0.10, 0.19, 9, _outfit.hat)
		k.blob(Vector3(0, 0.6, 0), Vector3.ONE * 0.10, Color("fff8ec")))
	for limb in ["thigh", "shin", "upper", "fore"]:
		for s in ["l", "r"]:
			var col := pants if limb in ["thigh", "shin"] else coat
			var thick := {"thigh": 0.19, "shin": 0.16, "upper": 0.145, "fore": 0.125}[limb] as float
			_part(limb + s, func(k: MeshKit) -> void: k.cone(Vector3(0, -0.5, 0), thick * 0.5, thick * 0.62, 1.0, 6, col))
	for s in ["l", "r"]:
		_part("boot" + s, func(k: MeshKit) -> void: k.at(Vector3(0, 0.11, -0.02), Vector3(0.15, 0.24, 0.33), Color("3a4256"), Color("ffffff")))
		_part("glove" + s, func(k: MeshKit) -> void: k.blob(Vector3.ZERO, Vector3.ONE * 0.095, Color("2b3247")))
		if not board:
			_part("ski" + s, func(k: MeshKit) -> void:
				k.at(Vector3(0, 0.022, 0), Vector3(0.115, 0.036, 1.55), _outfit.skis, _outfit.skis)
				k.box(MeshKit.between(Vector3(0, 0.025, -0.76), Vector3(0, 0.15, -0.98), 0.05).scaled_local(Vector3(2.1, 1, 0.7)), Vector3.ONE, _outfit.skis)
				k.at(Vector3(0, 0.043, -0.3), Vector3(0.12, 0.01, 0.4), coat))
			_part("pole" + s, func(k: MeshKit) -> void:
				k.box(MeshKit.between(Vector3(0, 0.06, 0), Vector3(0, -1.02, 0), 0.026), Vector3.ONE, Color("e8edf5"))
				k.cone(Vector3(0, -0.93, 0), 0.07, 0.07, 0.02, 6, _outfit.hat))
	if board:
		_part("board", func(k: MeshKit) -> void:
			k.at(Vector3(0, 0.025, 0), Vector3(0.27, 0.04, 1.2), _outfit.skis, _outfit.skis)
			for s: float in [-1.0, 1.0]:
				k.box(MeshKit.between(Vector3(0, 0.025, 0.58 * s), Vector3(0, 0.13, 0.83 * s), 0.05).scaled_local(Vector3(4.6, 1, 0.8)), Vector3.ONE, _outfit.skis)
			k.at(Vector3(0, 0.047, 0), Vector3(0.14, 0.01, 0.8), coat))


func _part(key: String, draw: Callable) -> void:
	var k := MeshKit.new()
	draw.call(k)
	var n := MeshKit.instance(k.mesh())
	_parts[key] = n
	(_root if key.begins_with("ski") or key == "board" else _body).add_child(n)


func _limb(key: String, a: Vector3, b: Vector3) -> void:
	(_parts[key] as Node3D).transform = MeshKit.between(a, b, 1.0)


## Genou / coude : troisième point du triangle, plié vers `hint`.
static func _joint(a: Vector3, b: Vector3, l1: float, l2: float, hint: Vector3) -> Vector3:
	var d := clampf(a.distance_to(b), 0.05, l1 + l2 - 0.001)
	var dir := (b - a).normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var out := (hint - dir * hint.dot(dir)).normalized()
	return a + dir * x + out * h


func pose_from(s: Skier, c: Skier.Controls, delta: float) -> void:
	position = s.pos
	var up := s.normal if not s.airborne else s.normal.slerp(Vector3.UP, clampf(s.air_time * 1.4, 0.0, 0.75))
	var f := s.forward()
	f = (f - up * f.dot(up)).normalized()
	var target := Basis(f.cross(up).normalized(), up, -f).orthonormalized()
	_root.basis = _root.basis.orthonormalized().slerp(target, minf(delta * 16.0, 1.0))
	var v := s.speed()
	if s.fall_timer > 0.0:
		_tumble += delta * lerpf(2.0, 9.0, clampf(s.fall_timer / 1.7, 0.0, 1.0))
	else:
		_tumble = lerp_angle(_tumble, 0.0, minf(delta * 6.0, 1.0))
	var skins := s.mode == Skier.Mode.PEAUX
	_walk += delta * v * (1.6 if skins else (1.2 if v < 4.5 and c.tuck > 0.1 and not s.airborne else 0.0))
	pose(s.lean, s.crouch, c.brake, s.airborne, skins or (v < 4.4 and c.tuck > 0.1), clampf(absf(s.lean), 0.0, 1.0))


## Assis sur un télésiège, ou debout au téléski.
func pose_seated(xf: Transform3D, standing := false) -> void:
	position = xf.origin
	_root.basis = xf.basis
	_tumble = 0.0
	pose(0.0, 0.15 if standing else 0.0, 0.0, false, false, 0.0, not standing)


func pose(lean: float, crouch: float, brake: float, air: bool, walking: bool, carve: float, seated := false) -> void:
	var hip_h := lerpf(0.80, 0.52, clampf(crouch * 0.9 + carve * 0.22 + float(air) * 0.35, 0.0, 1.0))
	var hip := Vector3(-lean * 0.34, hip_h, 0.10 + crouch * 0.12)
	var stance := 0.15 + carve * 0.05
	var plow := brake * 0.38
	var bob := sin(_walk * 2.0) if walking else 0.0
	_body.rotation = Vector3(_tumble, 0, _tumble * 0.3)
	_body.position = Vector3(0, 0.3 * absf(sin(_tumble * 0.5)), 0)
	for i in 2:
		var s := "l" if i == 0 else "r"
		var sign := -1.0 if i == 0 else 1.0
		var foot := Vector3(sign * stance, 0.05, sign * bob * 0.22 * float(walking))
		# Le ski aval avance un peu, le corps s'incline vers l'intérieur du virage.
		foot.y += maxf(sign * lean, 0.0) * 0.10
		var ankle_yaw := -sign * plow
		if board:
			foot = Vector3(0.0, 0.06, sign * 0.26)
			ankle_yaw = PI * 0.5
		if seated:
			foot = Vector3(sign * 0.15, -0.42, -0.50)
			hip = Vector3(0, 0.05, 0.02)
		var hip_side := hip + (Vector3(sign * 0.11, 0, 0) if not board or seated else Vector3(0, 0, sign * 0.11))
		var ankle := foot + Vector3(0, 0.15, 0.03)
		var bend := Vector3(0, 0.15, -1.0) if not board or seated else Vector3(-1.0, 0.1, 0.0)
		var knee := _joint(hip_side, ankle, 0.40, 0.42, bend)
		_limb("thigh" + s, knee, hip_side)
		_limb("shin" + s, ankle, knee)
		var boot: Node3D = _parts["boot" + s]
		boot.position = foot
		boot.rotation = Vector3(0, ankle_yaw, -lean * 0.45)
		if not board:
			var ski: Node3D = _parts["ski" + s]
			ski.position = foot - Vector3(0, 0.03, 0)
			ski.rotation = Vector3(0.22 if air else 0.0, ankle_yaw, -lean * 0.55)
	if board:
		var b: Node3D = _parts["board"]
		b.position = Vector3(0, 0.03 if not seated else -0.42, 0 if not seated else -0.5)
		b.rotation = Vector3(0.12 if air else 0.0, brake * 0.9 if not seated else 0.0, -lean * 0.6)
	# Buste : penché en avant, anti-rotation dans les virages.
	var pitch := lerpf(-0.30, -1.02, crouch) if not seated else 0.05
	var torso: Node3D = _parts["torso"]
	torso.position = hip + Vector3(0, 0.02, 0)
	torso.basis = Basis.from_euler(Vector3(pitch, (0.9 if board and not seated else 0.0) + lean * 0.25, -lean * 0.42))
	var head: Node3D = _parts["head"]
	head.position = torso.position + torso.basis * Vector3(0, 0.52, 0)
	head.basis = Basis.from_euler(Vector3(pitch * 0.25, -lean * 0.45, -lean * 0.25))
	for i in 2:
		var s := "l" if i == 0 else "r"
		var sign := -1.0 if i == 0 else 1.0
		var shoulder := torso.position + torso.basis * Vector3(sign * 0.26, 0.38, 0)
		var reach := Vector3(sign * (0.36 + absf(lean) * 0.10), hip.y + 0.12 - sign * lean * 0.18, -0.30)
		if crouch > 0.5 and not board:
			reach = reach.lerp(Vector3(sign * 0.14, hip.y + 0.20, -0.52), clampf(crouch * 2.0 - 1.0, 0.0, 1.0))
		if air:
			reach += Vector3(sign * 0.24, 0.22, 0.1)
		if board and not seated:
			reach = Vector3(0.05 + sign * 0.05, hip.y + 0.18, sign * 0.55) + Vector3(-0.12, absf(lean) * 0.12, 0)
		if walking:
			reach.z += -sign * bob * 0.25
		if seated:
			reach = Vector3(sign * 0.2, 0.2, -0.32)
		var elbow := _joint(shoulder, reach, 0.27, 0.27, Vector3(sign * 0.7, -0.5, 0.6))
		_limb("upper" + s, elbow, shoulder)
		_limb("fore" + s, reach, elbow)
		var hand := shoulder + (reach - shoulder).limit_length(0.54)
		(_parts["glove" + s] as Node3D).position = hand
		if not board:
			var pole: Node3D = _parts["pole" + s]
			pole.position = hand
			var tilt := lerpf(0.55, 1.42, crouch) if not walking else 0.28 - sign * bob * 0.3
			pole.rotation = Vector3(-tilt, 0, sign * 0.10)
			if seated:
				pole.rotation = Vector3(-1.45, 0.3, 0)
