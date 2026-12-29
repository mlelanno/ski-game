class_name ChaseCamera
extends Camera3D
## Caméra de poursuite : regarde où le skieur sera, épouse la pente, s'ouvre avec la
## vitesse et ne traverse ni mur, ni arbre, ni neige. Souris / stick droit : regarder autour.
## Tous les ressorts sont exacts : même mouvement à 30 et 144 images/s. Réglages : tuning.gd.

const PRESETS := Tuning.CAM_VIEWS
const CAM_KEEP := deg_to_rad(Tuning.CAM_KEEP)

var station: StationData
var village: Village
var lifts: LiftSystem
var skier: Skier               ## donne vitesse, virage et inclinaison ; facultatif
var preset := 1
var orbit := Vector2.ZERO      ## décalage lacet, tangage
var fov_goal := Tuning.CAM_FOV

var _focus := Vector3.ZERO
var _idle := 0.0
var _trauma := 0.0
var _cine_t := 0.0
var _clock := 0.0
var _near_walls := false
var _trees: Array[Vector3] = []   ## troncs proches : x, z, rayon
var _trees_at := Vector2i(1 << 30, 0)
var _clear := {}               ## case de 50 cm -> libre ; les murs ne bougent pas
var _broad := {}               ## case de 4 m -> murs à moins de 24 m
var _cut := false              ## vrai le temps d'une image : aucun lissage
var _noise := FastNoiseLite.new()
# Ressorts : valeur puis vitesse
var _yaw := Vector2.ZERO
var _y := Vector2.ZERO
var _climb := 0.0              ## vitesse verticale lissée du skieur
var _back := Vector2.ZERO
var _high := Vector2.ZERO
var _rise := Vector2.ZERO
var _raise := Vector2.ZERO
var _roll := Vector2.ZERO
var _open := Vector2(Tuning.CAM_FOV, 0)
var _lead := Vector3.ZERO
var _lead_v := Vector3.ZERO
var _reach := 1.0              ## part du recul disponible sans obstacle


func setup(data: StationData) -> void:
	station = data
	near = 0.12
	far = 46000.0
	fov = Tuning.CAM_FOV
	_noise.frequency = 1.0


func snap(target: Vector3, yaw: float) -> void:
	orbit = Vector2.ZERO
	_trauma = 0.0
	_cut = true
	follow(target, yaw, 0.0, 1.0 / 60.0)
	_cut = false
	force_update_transform()


func look(delta_px: Vector2) -> void:
	var s: float = Save.settings.sensitivity
	orbit.x -= delta_px.x * 0.0032 * s
	orbit.y = clampf(orbit.y + delta_px.y * 0.0024 * s * (-1.0 if Save.settings.invert_y else 1.0), -0.5, 1.05)
	_idle = 0.0


func shake(amount: float) -> void:
	_trauma = clampf(maxf(_trauma, amount), 0.0, 1.0)


## Ressort amorti juste ce qu'il faut (ni rebond ni à-coup), résolu exactement.
func _spring(s: Vector2, goal: float, rate: float, dt: float) -> Vector2:
	if _cut:
		return Vector2(goal, 0.0)
	var d := s.x - goal
	var k := (s.y + rate * d) * dt
	var e := exp(-rate * dt)
	return Vector2(goal + (d + k) * e, (s.y - rate * k) * e)


func follow(target: Vector3, yaw: float, speed: float, delta: float) -> void:
	_clock += delta
	_idle += delta
	if _idle > 2.2 and speed > 2.0:
		orbit *= exp(-1.4 * delta)
	var riding := skier == null or speed <= 0.0
	var vel := skier.vel if not riding else Vector3.ZERO
	var air := not riding and skier.airborne
	if _focus.distance_to(target) > 40.0:
		_cut = true
	var view: Array = PRESETS[preset]

	# Cap : la course réelle plutôt que les skis, en avance sur le virage.
	var course := yaw
	var flat := Vector2(vel.x, vel.z).length()
	if flat > 1.0:
		var off := wrapf(atan2(-vel.x, -vel.z) - yaw, -PI, PI)
		course += off * smoothstep(2.0, 6.0, flat) * (1.0 if air else smoothstep(2.2, 1.2, absf(off)))
	if not riding and skier.fall_timer > 0.0:
		course = _yaw.x     # pendant une chute, on ne tourne pas
	elif not riding and not air:
		course -= skier.turn * Tuning.CAM_LEAD * smoothstep(2.0, 8.0, speed)
	_yaw.x = course + wrapf(_yaw.x - course, -PI, PI)
	_yaw = _spring(_yaw, course, 2.6 + speed * 0.07, delta)

	# Hauteur : les bosses sont gommées, la descente est suivie sans retard.
	_climb = vel.y if _cut else lerpf(vel.y, _climb, exp(-5.0 * delta))
	_y.x += _climb * delta
	_y = _spring(_y, target.y, 9.0, delta)
	_focus = Vector3(target.x, _y.x if not riding else target.y, target.z)
	if riding:
		_y = Vector2(target.y, 0.0)

	_back = _spring(_back, float(view[0]) + Tuning.CAM_SPEED_BACK * smoothstep(Tuning.CAM_FAST.x, Tuning.CAM_FAST.y, speed) + (1.6 if air else 0.0), 3.0, delta)
	_high = _spring(_high, float(view[1]) + (0.6 if air else 0.0), 3.0, delta)
	var a := _yaw.x + orbit.x
	var behind := Vector3(sin(a), 0, cos(a))
	var hill := station.height_at(_focus.x + behind.x * _back.x, _focus.z + behind.z * _back.x) - station.height_at(_focus.x, _focus.z)
	_rise = _spring(_rise, clampf(hill, -0.45 * _back.x, 0.9 * _back.x) * (0.85 if hill > 0.0 else 0.5), 4.0, delta)

	# Un obstacle : la caméra passe d'abord au-dessus, puis se rapproche en dernier recours.
	_look_around()
	var pivot := _focus + Vector3(0, 1.45, 0)
	var step := 0.0
	var best := 0.0
	var best_step := 0.0
	for i in 5:
		step = i * 0.24
		var got := _free(pivot, _seat(a, step, behind), 0.9, true)
		if got > best + 0.12:
			best = got
			best_step = step
		if best > 0.97:
			break
	_raise = _spring(_raise, best_step, 6.0 if best_step > _raise.x else 1.6, delta)
	var want := _seat(a, _raise.x, behind)
	var room := _free(pivot, want, 0.35, false)
	if _cut or room < _reach:
		_reach = room if _cut else maxf(room, lerpf(room, _reach, exp(-30.0 * delta)))
	else:
		_reach = lerpf(room, _reach, exp(-2.2 * delta))
	var at := pivot.lerp(want, minf(_reach, room))
	for t in _trees:
		var away := Vector2(at.x - t.x, at.z - t.y)
		if away.length() < t.z + 0.3 and at.y < station.height_at(t.x, t.y) + 14.0:
			away = (away if away.length() > 0.01 else Vector2(behind.x, behind.z)).normalized() * (t.z + 0.3)
			at.x = t.x + away.x
			at.z = t.y + away.y
	at.y = maxf(at.y, _floor(at.x, at.z) + 0.4)
	# S'écarter d'un tronc ou du sol a pu mener dans un mur : on revient vers le skieur.
	if _near_walls:
		var seat := at
		for i in range(1, 9):
			if not _hits(at, 0.2):
				break
			at = seat.lerp(pivot, i * 0.11)
			at.y = maxf(at.y, _floor(at.x, at.z) + 0.4)

	# Regard : la position future, pente et virage compris.
	var ahead := Vector3.ZERO
	if not riding:
		var bend := Vector3(vel.x, 0, vel.z).rotated(Vector3.UP, -clampf(skier.turn, -1.5, 1.5) * 0.3)
		ahead = bend * 0.30
		var there := station.height_at(_focus.x + ahead.x * 1.6, _focus.z + ahead.z * 1.6) - station.height_at(_focus.x, _focus.z)
		ahead.y = clampf(there * Tuning.CAM_SLOPE, -6.0, 4.0)
	ahead -= behind * 1.6
	if _cut:
		_lead = ahead
		_lead_v = Vector3.ZERO
	else:
		var d := _lead - ahead
		var k := (_lead_v + d * 5.0) * delta
		var e := exp(-5.0 * delta)
		_lead = ahead + (d + k) * e
		_lead_v = (_lead_v - k * 5.0) * e
	# Très près du skieur, on regarde devant lui et non dans son dos.
	var tight := smoothstep(4.0, 1.5, at.distance_to(pivot))
	var aim := _focus + Vector3(0, 1.15 + 0.35 * tight, 0) + _lead - behind * 3.0 * tight
	global_position = at
	# Le skieur ne sort jamais de l'image, même quand la caméra est serrée contre un mur.
	var to_him := (_focus + Vector3(0, 0.9, 0) - at).normalized()
	var to_aim := (aim - at).normalized()
	var gap := to_him.angle_to(to_aim)
	if gap > CAM_KEEP and gap < 3.0:
		aim = at + to_him.slerp(to_aim, CAM_KEEP / gap) * at.distance_to(aim)
	if at.distance_to(aim) > 0.2:
		look_at(aim, Vector3.UP)
	_roll = _spring(_roll, -skier.lean * Tuning.CAM_ROLL if not riding else 0.0, 4.0, delta)
	_tremble(speed, riding, air, delta)
	fov_goal = lerpf(Tuning.CAM_FOV, Tuning.CAM_FOV_FAST, smoothstep(Tuning.CAM_FAST.x, Tuning.CAM_FAST.y, speed)) if not riding else Tuning.CAM_FOV
	_open = _spring(_open, fov_goal, 2.4, delta)
	fov = _open.x
	_cut = false


## Secousses : bruit lisse sur l'angle seulement, la caméra ne traverse donc jamais rien.
func _tremble(speed: float, riding: bool, air: bool, delta: float) -> void:
	_trauma = move_toward(_trauma, 0.0, delta * 1.5)
	var power := Tuning.CAM_SHAKE * float(Save.settings.camera_shake)
	var hum := 0.0
	if not riding and not air:
		hum = skier.chatter * smoothstep(12.0, 32.0, speed) * 0.16
	var k := (_trauma * _trauma + hum) * power
	var t := _clock * 17.0
	rotate_object_local(Vector3.BACK, _roll.x + _noise.get_noise_2d(t, 40.0) * k * 0.05)
	if k > 0.0005:
		rotate_object_local(Vector3.RIGHT, _noise.get_noise_2d(t, 0.0) * k * 0.07)
		rotate_object_local(Vector3.UP, _noise.get_noise_2d(t, 20.0) * k * 0.05)


## Place voulue : derrière, au-dessus, et portée par la pente.
func _seat(a: float, more: float, behind: Vector3) -> Vector3:
	var high := _high.x + _rise.x
	var tilt := clampf(atan2(high, _back.x) + orbit.y + more, -0.15, 1.45)
	var reach := sqrt(_back.x * _back.x + high * high)
	var want := _focus + behind * cos(tilt) * reach + Vector3(0, sin(tilt) * reach, 0)
	# Le fond suffit ici : la neige visible, 40 cm au plus, tient dans la marge.
	want.y = maxf(want.y, station.height_at(want.x, want.z) + 1.5)
	var mid := (_focus + want) * 0.5
	want.y += maxf(station.height_at(mid.x, mid.z) + 1.0 - mid.y - 0.7, 0.0) * 2.0
	return want


## Surface visible : neige comprise.
func _floor(x: float, z: float) -> float:
	var y := station.height_at(x, z)
	return y + skier._relief(x, z) if skier else y


## Repère une fois pour toutes les obstacles du voisinage.
func _look_around() -> void:
	var here := Vector2i(floori(_focus.x * 0.5), floori(_focus.z * 0.5))
	if here != _trees_at:
		_trees_at = here
		var seen := {}
		for corner: Vector2 in [Vector2(-12, -12), Vector2(12, -12), Vector2(-12, 12), Vector2(12, 12)]:
			for t: Vector3 in station.trees_near(_focus.x + corner.x, _focus.z + corner.y):
				if Vector2(t.x - _focus.x, t.y - _focus.z).length() < 27.0:
					seen[t] = true
		_trees.assign(seen.keys())
	var cell := Vector3i((_focus * 0.25).floor())
	if not _broad.has(cell):
		if _broad.size() > 4000:
			_broad.clear()
		_broad[cell] = _hits(_focus, 28.0)
	_near_walls = _broad[cell]


## Part du trajet pivot -> place libre d'obstacles, 0..1. « rough » : réponse large et rapide.
func _free(from: Vector3, to: Vector3, crown: float, rough: bool) -> float:
	var length := from.distance_to(to)
	var hit := 1.0
	var a := Vector2(from.x, from.z)
	var ab := Vector2(to.x, to.z) - a
	var ll := maxf(ab.length_squared(), 0.01)
	for t in _trees:
		var c := Vector2(t.x, t.y) - a
		var u := c.dot(ab) / ll
		if u < 0.0 or u > 1.3:
			continue
		var r := t.z + crown
		if u > 1.0 and (c - ab).length() > r:
			continue
		var near2 := (c - ab * minf(u, 1.0)).length_squared()
		if near2 < r * r and lerpf(from.y, to.y, minf(u, 1.0)) < station.height_at(t.x, t.y) + 14.0:
			hit = minf(hit, clampf((c.length() - r - 0.1) / sqrt(ll), 0.05, 1.0))
	if not _near_walls:
		return hit
	var n := clampi(ceili(length / 0.7), 4, 24)
	var was_free := false
	for i in n + 1:
		var u := float(i) / n
		if u > hit:
			break
		if _walled(from.lerp(to, u), rough):
			if was_free:
				# Affine entre le dernier point libre et le mur.
				var lo := float(i - 1) / n
				var hi := u
				for j in 4:
					var mid := (lo + hi) * 0.5
					if _walled(from.lerp(to, mid), rough):
						hi = mid
					else:
						lo = mid
				return lo
		else:
			was_free = true
	# Le skieur est sous un abri : on reste avec lui dessous.
	return hit if was_free else minf(hit, 0.3)


func _walled(p: Vector3, rough: bool) -> bool:
	var cell := Vector3i((p * 2.0).floor())
	if not _clear.has(cell):
		if _clear.size() > 20000:
			_clear.clear()
		_clear[cell] = not _hits((Vector3(cell) + Vector3.ONE * 0.5) * 0.5, 0.72)
	return not _clear[cell] and (rough or _hits(p, 0.34))


func _hits(p: Vector3, radius: float) -> bool:
	return (village != null and village.blocks(p, radius)) or (lifts != null and lifts.blocks(p, radius))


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
	global_position.y = maxf(global_position.y, _floor(global_position.x, global_position.z) + 0.6)
	rotation = Vector3(clampf(rotation.x, -1.4, 1.4), rotation.y, 0)


func fly_look(delta_px: Vector2) -> void:
	rotation.y -= delta_px.x * 0.0028 * float(Save.settings.sensitivity)
	rotation.x = clampf(rotation.x - delta_px.y * 0.0024 * float(Save.settings.sensitivity), -1.4, 1.4)
