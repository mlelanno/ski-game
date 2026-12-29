class_name ChaseCamera
extends Camera3D
## Caméra haute et posée, façon balade. Souris / stick droit pour regarder autour.

const PRESETS := [[7.0, 2.9], [12.0, 5.6], [21.0, 11.0]]

var station: StationData
var village: Village
var lifts: LiftSystem
var preset := 1
var orbit := Vector2.ZERO      ## décalage lacet, tangage
var _yaw := 0.0
var _focus := Vector3.ZERO
var _idle := 0.0
var _dist := 12.0
var _height := 5.6
var _shake := 0.0
var free := false              ## mode photo
var cinematic := false         ## menu : tour lent
var _cine_t := 0.0
var fov_goal := 58.0


func setup(data: StationData) -> void:
	station = data
	near = 0.15
	far = 46000.0
	fov = 58.0


func snap(target: Vector3, yaw: float) -> void:
	_focus = target
	_yaw = yaw
	orbit = Vector2.ZERO
	follow(target, yaw, 0.0, 1.0)
	force_update_transform()


func look(delta_px: Vector2) -> void:
	var s: float = Save.settings.sensitivity
	orbit.x -= delta_px.x * 0.0032 * s
	orbit.y = clampf(orbit.y + delta_px.y * 0.0024 * s * (-1.0 if Save.settings.invert_y else 1.0), -0.5, 1.05)
	_idle = 0.0


func shake(amount: float) -> void:
	if Save.settings.camera_shake:
		_shake = maxf(_shake, amount)


func follow(target: Vector3, yaw: float, speed: float, delta: float) -> void:
	_idle += delta
	if _idle > 2.2 and speed > 2.0:
		orbit = orbit.lerp(Vector2.ZERO, minf(delta * 1.4, 1.0))
	var p: Array = PRESETS[preset]
	_dist = lerpf(_dist, float(p[0]) + speed * 0.10, minf(delta * 3.0, 1.0))
	_height = lerpf(_height, p[1], minf(delta * 3.0, 1.0))
	_yaw = lerp_angle(_yaw, yaw, minf(delta * (1.3 + speed * 0.05), 1.0))
	_focus = _focus.lerp(target, minf(delta * 14.0, 1.0))
	if _focus.distance_to(target) > 40.0:
		_focus = target
	var a := _yaw + orbit.x
	var tilt := clampf(atan2(_height, _dist) + orbit.y, -0.12, 1.45)
	var reach := sqrt(_dist * _dist + _height * _height)
	# Un mur gêne : la caméra monte d'abord au-dessus, et ne se rapproche qu'en dernier recours.
	var want := _seat(a, tilt, reach)
	for i in range(1, 5):
		if _clear(want):
			break
		want = _seat(a, minf(tilt + i * 0.22, 1.45), reach)
	if not _clear(want):
		want = _seat(a, tilt, reach)
		for i in 12:
			if _clear(want):
				break
			want = want.lerp(_focus + Vector3(0, 2.6, 0), 0.16)
	_shake = move_toward(_shake, 0.0, delta * 1.2)
	var jitter := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * _shake * 0.5
	global_position = want + jitter if delta >= 1.0 else global_position.lerp(want, minf(delta * 9.0, 1.0)) + jitter
	var aim := _focus + Vector3(0, 1.1, 0) + Vector3(-sin(a), 0, -cos(a)) * (2.0 + speed * 0.12)
	if global_position.distance_to(aim) > 0.2:
		look_at(aim, Vector3.UP)
	fov = lerpf(fov, 58.0 + clampf(speed - 8.0, 0.0, 26.0) * 0.5, minf(delta * 2.0, 1.0))


## Place de la caméra pour un angle donné, toujours au-dessus de la neige.
func _seat(a: float, tilt: float, reach: float) -> Vector3:
	var want := _focus + Vector3(sin(a) * cos(tilt), sin(tilt), cos(a) * cos(tilt)) * reach
	want.y = maxf(want.y, station.height_at(want.x, want.z) + 1.4)
	var mid := (_focus + want) * 0.5
	var mid_y := station.height_at(mid.x, mid.z) + 0.9
	if mid.y < mid_y:
		want.y += (mid_y - mid.y) * 2.0
	return want


func _clear(p: Vector3) -> bool:
	return not (village and (_walled(p, 1.2) or _walled(_focus.lerp(p, 0.5), 0.4)))


func _walled(p: Vector3, radius: float) -> bool:
	return village.blocks(p, radius) or lifts.blocks(p, radius)


## Tour lent autour d'un point, pour le menu.
func tour(center: Vector3, delta: float) -> void:
	_cine_t += delta * 0.035
	var a := _cine_t + 0.6
	var p := center + Vector3(sin(a) * 210.0, 75.0 + sin(_cine_t * 0.7) * 18.0, cos(a) * 210.0)
	p.y = maxf(p.y, station.height_at(p.x, p.z) + 32.0)
	global_position = p
	look_at(center + Vector3(0, 12, 0), Vector3.UP)
	fov = 52.0


func fly(move: Vector3, delta: float) -> void:
	var step := basis * Vector3(move.x, 0, move.z) + Vector3.UP * move.y
	global_position += step * delta * 16.0
	global_position.y = maxf(global_position.y, station.height_at(global_position.x, global_position.z) + 0.6)
	rotation = Vector3(clampf(rotation.x, -1.4, 1.4), rotation.y, 0)


func fly_look(delta_px: Vector2) -> void:
	rotation.y -= delta_px.x * 0.0028 * float(Save.settings.sensitivity)
	rotation.x = clampf(rotation.x - delta_px.y * 0.0024 * float(Save.settings.sensitivity), -1.4, 1.4)
