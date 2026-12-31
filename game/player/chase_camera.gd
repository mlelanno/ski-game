class_name ChaseCamera
extends Camera3D
## Caméra de poursuite : regarde où le skieur sera, épouse la pente, s'ouvre avec la
## vitesse et ne traverse ni mur, ni arbre, ni neige. Souris / stick droit : regarder autour.
## Tous les ressorts sont exacts : même mouvement à 30 et 144 images/s. Réglages : tuning.gd.

const PRESETS := Tuning.CAM_VIEWS
## Places essayées quand un mur gêne : [lacet autour du skieur, hauteur en plus], en radians.
const WAYS: Array[Vector2] = [Vector2(0, 0), Vector2(0, 0.24), Vector2(0, 0.48), Vector2(0.6, 0.1), Vector2(-0.6, 0.1),
		Vector2(1.2, 0.15), Vector2(-1.2, 0.15), Vector2(1.9, 0.15), Vector2(-1.9, 0.15), Vector2(0, 0.8)]
const EAVES := 0.9      ## débord des toits au-delà des murs
const CAM_KEEP := deg_to_rad(Tuning.CAM_KEEP)
const AIR := Vector2(2.4, 0.9)   ## en l'air : recul et hauteur en plus, pour voir toute la figure
const AIR_T := Vector2(0.2, 0.8) ## après ce temps de vol (s) : une bosse ne fait pas reculer la caméra
const PREVOIR := Vector2(0.28, 0.42)   ## secondes d'avance du regard, au pas puis à pleine vitesse
const MOVING := ["Une cabine", "Un train"]   ## volumes mobiles : jamais retenus dans _clear
const SEAT := "Un siège"                     ## passe trop vite pour que la vue s'en écarte
const THIN := 0.45      ## demi-côté (m) sous lequel un poteau ne bouche pas la vue : on s'en écarte seulement

var station: StationData
var village: Village
var lifts: LiftSystem
var solids: Solids
var skier: Skier               ## donne vitesse, virage et inclinaison ; facultatif
var preset := 1
var orbit := Vector2.ZERO      ## décalage lacet, tangage
var pres := 0.0                ## 1 : basse et tout près, avant un départ
var cote := 0.0                ## alors, décalée d'autant (rad)
var fov_goal := Tuning.CAM_FOV

var _focus := Vector3.ZERO
var _idle := 0.0
var _trauma := 0.0
var _cine_t := 0.0
var _clock := 0.0
var _near_walls := false
var _trees: Array[Vector3] = []   ## troncs proches : x, z, rayon
var _trees_at := Vector2i(1 << 30, 0)
var _moving: Array[Solids.Solid] = []     ## cabines et trains proches, relus à chaque image
var _clear := {}               ## case de 50 cm -> libre ; les murs ne bougent pas
var _broad := {}               ## case de 4 m -> murs à moins de 24 m
var _rear := false             ## le skieur recule : on regarde où il va, pas où pointent les skis
var _poles: Array[Solids.Solid] = []
var _cut := false              ## vrai le temps d'une image : aucun lissage
var _noise := FastNoiseLite.new()
# Ressorts : valeur puis vitesse
var _yaw := Vector2.ZERO
var _y := Vector2.ZERO
var _climb := 0.0              ## vitesse verticale lissée du skieur
var _rude := 0.0               ## terrain bosselé : écart moyen à cette vitesse (m/s)
var _back := Vector2.ZERO
var _high := Vector2.ZERO
var _rise := Vector2.ZERO
var _raise := Vector2.ZERO
var _swing := Vector2.ZERO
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
	var aile := skier.engin as Parapente if air else null      # sous la voile : elle et l'horizon dans l'image
	var libre := smoothstep(4.0, 25.0, skier.pos.y - station.height_at(skier.pos.x, skier.pos.z)) if aile else 0.0
	if _focus.distance_to(target) > 40.0:
		_cut = true
	var view: Array = PRESETS[preset]

	# Cap : la course réelle plutôt que les skis, en avance sur le virage.
	var vite := smoothstep(4.0, 28.0, speed)
	var figure := smoothstep(AIR_T.x, AIR_T.y, skier.air_time) if air and not skier.engin else 0.0
	var course := yaw
	var flat := Vector2(vel.x, vel.z).length()
	if flat > 0.5:
		var off := wrapf(atan2(-vel.x, -vel.z) - yaw, -PI, PI)
		if skier.engin and not riding and absf(off) > 1.5:     # marche arrière : on garde le regard devant
			off = 0.0
		if _rear:
			_rear = absf(off) > 1.1 and flat > Tuning.CAM_REAR.x
		else:
			_rear = absf(off) > 1.9 and flat > Tuning.CAM_REAR.y
		if _rear:         # demi-tour franc, jamais de cap intermédiaire où l'on regarderait de côté
			course += PI
			off = wrapf(off - PI, -PI, PI)
		course += off * smoothstep(1.5, 5.0, flat)
	else:
		_rear = false
	if air and not skier.engin:     # le corps peut tourner : seule la trajectoire guide la vue
		course = atan2(-vel.x, -vel.z) if flat > 1.5 else _yaw.x
	if not riding and skier.fall_timer > 0.0:
		course = _yaw.x     # pendant une chute, on ne tourne pas
	elif aile:
		course -= skier.turn * 0.22
	elif not riding and not air:
		course -= skier.turn * Tuning.CAM_LEAD * smoothstep(2.0, 8.0, speed)
	var late := wrapf(_yaw.x - course, -PI, PI)
	if absf(late) > 2.4 and absf(_yaw.y) > 0.3 and signf(late) == signf(_yaw.y):
		late -= TAU * signf(late)     # demi-tour entamé : on le finit dans le même sens
	_yaw.x = course + late
	var was := _yaw.x
	_yaw = _spring(_yaw, course, 2.6 + speed * 0.07, delta)
	if not _cut and absf(_yaw.x - was) > Tuning.CAM_SWING * delta:
		_yaw = Vector2(was + signf(_yaw.x - was) * Tuning.CAM_SWING * delta, signf(_yaw.x - was) * Tuning.CAM_SWING)

	# Hauteur : les bosses sont gommées, la descente est suivie sans retard.
	_climb = vel.y if _cut else lerpf(vel.y, _climb, exp(-5.0 * delta))
	_rude = 0.0 if _cut else lerpf(0.0 if air else absf(vel.y - _climb), _rude, exp(-2.5 * delta))
	_y.x += _climb * delta
	_y = _spring(_y, target.y, lerpf(10.0, 6.0, smoothstep(0.3, 2.0, _rude) * vite), delta)
	_focus = Vector3(target.x, _y.x if not riding else target.y, target.z)
	if riding:
		_y = Vector2(target.y, 0.0)

	var suit := 7.0 if pres > 0.0 else 3.0
	_back = _spring(_back, lerpf(float(view[0]), 2.9, pres) + Tuning.CAM_SPEED_BACK * smoothstep(Tuning.CAM_FAST.x, Tuning.CAM_FAST.y, speed) + (skier.engin.camera.x if skier.engin else AIR.x * figure), suit, delta)
	_high = _spring(_high, lerpf(float(view[1]), 0.85, pres) + (skier.engin.camera.y if skier.engin else AIR.y * figure), suit, delta)
	var a := _yaw.x + orbit.x + cote * pres
	var behind := Vector3(sin(a), 0, cos(a))
	var hill := station.height_at(_focus.x + behind.x * _back.x, _focus.z + behind.z * _back.x) - station.height_at(_focus.x, _focus.z)
	_rise = _spring(_rise, clampf(hill, -0.45 * _back.x, 0.9 * _back.x) * (0.85 if hill > 0.0 else 0.5) * (1.0 - libre), 4.0, delta)

	# Un obstacle : la caméra passe au-dessus, sinon tourne autour du skieur, sinon se rapproche.
	_look_around()
	var pivot := _focus + Vector3(0, 1.45, 0)
	var best := -1.0
	var pick := Vector2.ZERO
	for way in WAYS:
		var seat := _seat(way.y, behind.rotated(Vector3.UP, way.x))
		var got := _free(pivot, seat, 0.9, true)
		var steep := maxf((seat.y - _focus.y) / maxf(seat.distance_to(_focus), 0.1) - 0.75, 0.0) if preset < 2 else 0.0
		var worth := got - steep * 3.0 - absf(way.x) * 0.14 - way.y * 0.3 + (0.12 if absf(way.x - _swing.x) < 0.35 else 0.0)
		if worth > best + 0.05:
			best = worth
			pick = way
		if got > 0.97 and steep == 0.0 and way.x == 0.0 and absf(_swing.x) < 0.35:
			break
	_raise = _spring(_raise, pick.y, 6.0 if pick.y > _raise.x else 1.6, delta)
	_swing = _spring(_swing, pick.x, 2.6, delta)
	var want := _seat(_raise.x, behind.rotated(Vector3.UP, _swing.x))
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
	for s in _poles:
		if at.y < s.top + 0.3 and at.y > s.bottom - 0.3:
			var hit := Solids._overlap(s, Vector2(at.x, at.z), 0.3)
			if hit:
				at += hit.push
	at.y = maxf(at.y, _floor(at.x, at.z) + 0.4)
	# S'écarter d'un tronc ou du sol a pu mener dans un mur : on revient vers le skieur.
	if _near_walls:
		var from := at
		for i in range(1, 9):
			if not _hits(at, 0.2):
				break
			at = from.lerp(pivot, i * 0.11)
			at.y = maxf(at.y, _floor(at.x, at.z) + 0.4)
		# Skieur collé à une façade, sous le débord du toit : plus aucune marge, mais jamais dans le mur.
		if village != null and village.blocks(at, 0.15):
			for i in range(1, 11):
				at = from.lerp(pivot, i * 0.1)
				at.y = maxf(at.y, _floor(at.x, at.z) + 0.4)
				if not village.blocks(at, 0.15):
					break
			if village.blocks(at, 0.15):     # le skieur lui-même touche le mur : juste devant la façade
				at += village.push_out(at, 0.25)
				at.y = maxf(at.y, _floor(at.x, at.z) + 0.4)

	# Regard : la position future, pente et virage compris.
	var ahead := Vector3.ZERO
	if not riding:
		var bend := Vector3(vel.x, 0, vel.z).rotated(Vector3.UP, -clampf(skier.turn, -1.5, 1.5) * 0.3)
		var loin := lerpf(PREVOIR.x, PREVOIR.y, vite)
		ahead = bend * loin
		var there := station.height_at(_focus.x + ahead.x * 1.5, _focus.z + ahead.z * 1.5) - station.height_at(_focus.x, _focus.z)
		ahead.y = clampf(there * Tuning.CAM_SLOPE, -6.0, 4.0)
		if figure > 0.0:                # en vol : là où la gravité mène, borné pour garder le skieur au milieu
			ahead.y = lerpf(ahead.y, clampf(vel.y * loin - 4.9 * loin * loin, -3.0, 1.0), figure)
	ahead.y = lerpf(ahead.y, 0.0, libre)
	ahead -= behind * 1.6
	if aile:
		ahead.y += 1.5 + 1.0 * libre
	if _cut:
		_lead = ahead
		_lead_v = Vector3.ZERO
	else:
		var d := _lead - ahead
		var vif := lerpf(4.0, 6.0, vite) * (1.0 - 0.35 * smoothstep(0.3, 2.0, _rude))
		var k := (_lead_v + d * vif) * delta
		var e := exp(-vif * delta)
		_lead = ahead + (d + k) * e
		_lead_v = (_lead_v - k * vif) * e
	# Très près du skieur, on regarde devant lui et non dans son dos.
	var tight := smoothstep(4.0, 1.5, at.distance_to(pivot))
	var aim := _focus + Vector3(0, 1.15 + 0.35 * tight, 0) + _lead - behind * 3.0 * tight
	global_position = at
	# Le skieur ne sort jamais de l'image, même quand la caméra est serrée contre un mur.
	var to_him := (_focus + Vector3(0, 0.9, 0) - at).normalized()
	var to_aim := (aim - at).normalized()
	var gap := to_him.angle_to(to_aim)
	var keep := CAM_KEEP * (0.75 if aile else 0.45 if skier.engin and not riding else 1.0)      # un engin est plus grand que le skieur
	if gap > keep and gap < 3.0:
		aim = at + to_him.slerp(to_aim, keep / gap) * at.distance_to(aim)
	if at.distance_to(aim) > 0.2:
		look_at(aim, Vector3.UP)
	_roll = _spring(_roll, -aile.gite * 0.28 if aile else -skier.lean * Tuning.CAM_ROLL if not riding else 0.0, 4.0, delta)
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
func _seat(more: float, behind: Vector3) -> Vector3:
	var high := _high.x + _rise.x
	var tilt := clampf(atan2(high, _back.x) + orbit.y + more, -0.15, 1.45)
	var reach := sqrt(_back.x * _back.x + high * high)
	var flat := cos(tilt) * reach
	# Paroi : le terrain derrière monte plus vite que la caméra ; elle se serre alors au-dessus du skieur.
	var roof := _focus.y + reach * Tuning.CAM_CLIFF
	if station.height_at(_focus.x + behind.x * flat, _focus.z + behind.z * flat) + 1.5 > roof:
		var least := 0.0
		for i in 7:
			var half := (least + flat) * 0.5
			if station.height_at(_focus.x + behind.x * half, _focus.z + behind.z * half) + 1.5 > roof:
				flat = half
			else:
				least = half
		flat = least
	var want := _focus + behind * flat + Vector3(0, sin(tilt) * reach, 0)
	# Le fond suffit ici : la neige visible, 40 cm au plus, tient dans la marge.
	want.y = maxf(want.y, station.height_at(want.x, want.z) + 1.5)
	var mid := (_focus + want) * 0.5
	want.y = minf(want.y + maxf(station.height_at(mid.x, mid.z) + 1.0 - mid.y - 0.7, 0.0) * 2.0, maxf(want.y, roof))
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
	_poles.clear()
	_moving.clear()
	if solids:
		for s in solids.near(_focus.x, _focus.z, 12.0):
			if s.label in MOVING:
				_moving.append(s)
				_near_walls = true
			elif s.label != SEAT and maxf(s.half.x, s.half.y) < THIN:
				_poles.append(s)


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
	if _moving.any(func(s: Solids.Solid) -> bool: return s.top > p.y - 0.4 and s.bottom < p.y + 0.4 and Solids._overlap(s, Vector2(p.x, p.z), 0.4) != null):
		return true
	var cell := Vector3i((p * 2.0).floor())
	if not _clear.has(cell):
		if _clear.size() > 20000:
			_clear.clear()
		_clear[cell] = not _hits((Vector3(cell) + Vector3.ONE * 0.5) * 0.5, 0.72)
	return not _clear[cell] and (rough or _hits(p, 0.34))


func _hits(p: Vector3, radius: float) -> bool:
	var over := EAVES if p.y > station.height_at(p.x, p.z) + 2.3 else 0.0
	if (village != null and village.blocks(p, radius + over)) or (lifts != null and lifts.blocks(p, radius)):
		return true
	if solids:
		for s in solids.near(p.x, p.z, radius):
			if maxf(s.half.x, s.half.y) >= THIN and s.label != SEAT and s.label not in MOVING and s.top > p.y - radius and s.bottom < p.y + radius and Solids._overlap(s, Vector2(p.x, p.z), radius) != null:
				return true
	return false


## Place dégagée la plus proche pour poser le skieur : ni mur ni gare sur lui, vue libre devant,
## recul libre derrière. À défaut, celle qui s'en approche le plus.
func clear_spot(p: Vector3, heading: Vector3) -> Vector3:
	var f := Vector3(heading.x, 0, heading.z).normalized()
	var start := station.ground(p.x, p.z)
	var best := start
	var low := INF
	for ring in 21:
		for k in (16 if ring > 0 else 1):
			var a := atan2(f.z, f.x) + ceili(k * 0.5) * (1.0 if k % 2 else -1.0) * TAU / 16.0   # devant d'abord
			var q := start + Vector3(cos(a), 0, sin(a)) * ring * 1.5
			var bad := _crowding(station.ground(q.x, q.z), f, start.y) + ring * 0.01
			if bad < low:
				low = bad
				best = station.ground(q.x, q.z)
		if low < 1.0:
			break
	return best


## Arrivée depuis la carte : la piste ou une plateforme proche, douce et dégagée, face à la descente.
## `heading` peut être nul. Rend {pos, heading}.
func landing_spot(p: Vector3, heading: Vector3) -> Dictionary:
	var best := station.ground(p.x, p.z)
	var low := INF
	var ring := 0.0
	while ring <= 260.0:
		var n := 1 if ring == 0.0 else clampi(int(ring * 0.8), 8, 40)
		for k in n:
			var a := k * TAU / n + ring
			var q := station.ground(p.x + cos(a) * ring, p.z + sin(a) * ring)
			var bad := ring * 0.02
			if bad >= low or not station.inside(q.x, q.z, 90.0):
				continue
			var up := station.normal_at(q.x, q.z, 6.0)
			var deg := rad_to_deg(acos(clampf(up.y, 0.0, 1.0)))
			bad += maxf(deg - 12.0, 0.0) * 0.25 + maxf(deg - 22.0, 0.0) * 1.5 + (0.0 if station.piste_distance(q.x, q.z) > 3.0 else 1.6)
			bad += absf(q.y - best.y) * 0.02 if ring > 0.0 else 0.0
			if bad < low:
				var f := _downhill(q, heading)
				bad += _crowding(q, f, q.y)
				for far: float in [9.0, 12.0, 15.0]:     # pas le nez sur une façade
					bad += 0.8 if _hits(station.ground(q.x + f.x * far, q.z + f.z * far) + Vector3(0, 1.4, 0), 0.9) else 0.0
			if bad < low:
				low = bad
				best = q
		ring += 4.0 if ring < 40.0 else 10.0
	return {"pos": best, "heading": _downhill(best, heading)}


## Direction de la descente ; celle demandée est gardée si elle descend ou si le sol est plat.
func _downhill(q: Vector3, asked: Vector3) -> Vector3:
	var n := station.normal_at(q.x, q.z, 6.0)
	var down := Vector3(n.x, 0, n.z)
	var ask := Vector3(asked.x, 0, asked.z).normalized()
	if ask != Vector3.ZERO and (down.length() < 0.07 or ask.dot(down.normalized()) > 0.3):
		return ask
	return down.normalized() if down.length() > 0.001 else Vector3.FORWARD


## Gêne d'un point de départ : 0 si tout est libre.
func _crowding(q: Vector3, f: Vector3, level: float) -> float:
	if not station.inside(q.x, q.z, 30.0):
		return 100.0
	var bad := maxf(absf(q.y - level) - 9.0, 0.0) * 0.08     # quitter le niveau du départ : en dernier recours
	var up := Vector3(0, 1.4, 0)
	if village.push_out(q, 1.5) != Vector3.ZERO or lifts.blocks(q + up, 1.2):
		bad += 50.0
	if solids and solids.touch(q, 1.5) != null:
		bad += 50.0
	for t: Vector3 in station.trees_near(q.x, q.z):
		if Vector2(q.x - t.x, q.z - t.y).length() < t.z + 1.2:
			bad += 10.0
	if skier and skier.water:
		var kind := int(skier.water.call("surface_at", q.x, q.z).get("kind"))
		bad += 20.0 if kind == Skier.Wet.OPEN or kind == Skier.Wet.THIN else 0.0
	for far: float in [1.5, 3.0, 4.5, 6.0]:
		for way: float in [-1.0, 1.0]:
			var there := station.ground(q.x + f.x * far * way, q.z + f.z * far * way) + up
			bad += 6.0 / far if _hits(there, 0.9) else 0.0
	for back: float in [0.0, 6.0]:      # de part et d'autre du skieur, puis de la caméra
		for way: float in [-2.5, 2.5]:
			bad += 1.0 if _hits(station.ground(q.x - f.z * way - f.x * back, q.z + f.x * way - f.z * back) + up, 0.9) else 0.0
	var flat := station.normal_at(q.x, q.z, 8.0).y
	bad += maxf(0.94 - flat, 0.0) * 6.0       # au-delà de 20°, une place plus douce vaut quelques pas
	if flat < 0.72:      # paroi : la vue plongerait à la verticale ; plus c'est raide, plus on s'en écarte
		bad += 3.0 + (0.72 - flat) * 20.0
	return bad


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
