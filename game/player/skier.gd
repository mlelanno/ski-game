class_name Skier
extends RefCounted
## Physique de glisse, sans moteur physique : testable image par image.
## Le skieur suit le relief ; la carre contrôle la dérive latérale.

signal landed(impact: float, air_time: float, spin: float)
signal crashed(reason: String)
signal jumped

const G := 9.81
const RADIUS := 0.55
const EDGE_MARGIN := 90.0
const CRUISE := 18.0      ## au-delà (65 km/h), l'air freine de plus en plus : on reste en balade

enum Mode { GLISSE, PEAUX }

class Controls:
	var steer := 0.0      ## -1 gauche, +1 droite
	var tuck := 0.0       ## recherche de vitesse
	var brake := 0.0
	var jump_held := false
	var jump_released := false

var station: StationData
var village: Village
var props: Props
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0           ## cap ; avant = (-sin, 0, -cos)
var board := false
var mode := Mode.GLISSE
var airborne := false
var air_time := 0.0
var spin := 0.0
var fall_timer := 0.0
var charge := 0.0
var normal := Vector3.UP
var on_piste := false
var piste_dist := -32.0
var slip := 0.0          ## dérive latérale (m/s), pour la neige projetée
var lean := 0.0
var crouch := 0.0
var turn := 0.0
var distance := 0.0
var top_speed := 0.0
var at_edge := false
var _safe := Vector3.ZERO


func setup(data: StationData) -> void:
	station = data


func ground(x: float, z: float) -> float:
	return station.height_at(x, z) + (props.ramp_height(x, z) if props else 0.0)


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func place(x: float, z: float, heading: Vector3 = Vector3.ZERO) -> void:
	pos = Vector3(x, ground(x, z), z)
	vel = Vector3.ZERO
	airborne = false
	fall_timer = 0.0
	spin = 0.0
	if heading.length_squared() > 0.001:
		yaw = atan2(-heading.x, -heading.z)
	normal = station.normal_at(x, z)
	_safe = pos


func speed() -> float:
	return vel.length()


func step(delta: float, c: Controls) -> void:
	# Pas fixes courts : même comportement à 30 ou 144 images/s.
	var n := maxi(1, ceili(delta / 0.0112))
	for i in n:
		_sub(delta / n, c)
		c.jump_released = false


func _sub(dt: float, c: Controls) -> void:
	if fall_timer > 0.0:
		fall_timer -= dt
		c = Controls.new()
		c.brake = 0.5
	if airborne:
		_air(dt, c)
	else:
		_snow(dt, c)
	_collide()
	_edges(dt)
	distance += Vector2(vel.x, vel.z).length() * dt
	top_speed = maxf(top_speed, vel.length())
	lean = lerpf(lean, clampf(turn * vel.length() * 0.055, -0.95, 0.95), minf(dt * 7.0, 1.0))
	crouch = lerpf(crouch, maxf(c.tuck, charge), minf(dt * 8.0, 1.0))


func _snow(dt: float, c: Controls) -> void:
	normal = normal.slerp(station.normal_at(pos.x, pos.z), minf(dt * 14.0, 1.0)).normalized()
	piste_dist = station.piste_distance(pos.x, pos.z)
	on_piste = piste_dist > 0.0
	var v := vel.length()
	var skins := mode == Mode.PEAUX
	# Rotation : vive à basse vitesse, ample à haute vitesse.
	var rate := lerpf(2.5, 0.85, clampf(v / 26.0, 0.0, 1.0)) * (0.85 if not on_piste else 1.0)
	rate *= 1.0 + c.brake * 0.35 - c.tuck * 0.35
	turn = lerpf(turn, c.steer * rate, minf(dt * 6.5, 1.0))
	yaw -= turn * dt

	var f := forward()
	f = (f - normal * f.dot(normal)).normalized()
	var side := f.cross(normal)
	var pull := Vector3.DOWN * G + normal * G * normal.y  # composante le long de la pente
	var vf := vel.dot(f)
	var vs := vel.dot(side)

	if skins:
		# Peaux de phoque : on monte tranquillement, sans glisser en arrière.
		var climb := f.y
		var want := (c.tuck * (5.2 - clampf(climb, 0.0, 0.7) * 4.5) - c.brake * 1.2) if fall_timer <= 0.0 else 0.0
		vf = move_toward(vf, want, dt * 9.0)
		vs = move_toward(vs, 0.0, dt * 14.0)
	else:
		vf += pull.dot(f) * dt
		vs += pull.dot(side) * dt
		var mu := 0.028 if on_piste else 0.052
		var drag := lerpf(0.0072, 0.0044, c.tuck) * (1.0 if on_piste else 1.35)
		vf -= signf(vf) * minf(absf(vf), (mu * G + drag * vf * vf + maxf(absf(vf) - CRUISE, 0.0) * 0.55) * dt)
		# Prise de carre : la dérive devient de la vitesse vers l'avant, avec une petite perte.
		var grip := (6.5 if on_piste else 4.2) * (1.0 - c.brake * 0.55)
		if board:
			grip *= 0.86
		var kept := exp(-grip * dt)
		var lost := vs * (1.0 - kept)
		vs *= kept
		if absf(vf) > 1.0:
			vf += signf(vf) * absf(lost) * clampf(absf(vf) / maxf(v, 0.1), 0.0, 1.0) * 0.55
		# Freinage : chasse-neige à basse vitesse, dérapage à haute vitesse.
		var stop := c.brake * (3.2 + v * 0.22) * dt
		vf = move_toward(vf, 0.0, stop + c.brake * absf(pull.dot(f)) * dt)  # le frein retient aussi dans le raide
		vs = move_toward(vs, 0.0, stop + c.brake * absf(pull.dot(side)) * dt)
		# Poussée de bâtons : on n'est jamais bloqué sur un replat.
		if c.tuck > 0.1 and v < 4.6 and fall_timer <= 0.0:
			vf += c.tuck * (4.6 - v) * 1.7 * dt + maxf(-pull.dot(f), 0.0) * c.tuck * dt * (1.0 if f.y < 0.22 else 0.0)
		# À l'arrêt en travers, on tient sur les carres.
		if v < 0.6 and c.tuck < 0.1 and absf(pull.dot(f)) < 1.3:
			vf = move_toward(vf, 0.0, dt * 2.0)
			vs = move_toward(vs, 0.0, dt * 6.0)
	slip = absf(vs) + c.brake * v * 0.5
	vel = f * vf + side * vs

	if c.jump_held and fall_timer <= 0.0 and not skins:
		charge = minf(charge + dt * 1.6, 1.0)
	elif c.jump_released and not skins:
		vel += (normal * 0.6 + Vector3.UP * 0.4) * (3.0 + charge * 3.4)
		charge = 0.0
		_take_off()
		jumped.emit()
	else:
		charge = 0.0

	var before := ground(pos.x, pos.z)
	pos += vel * dt
	var after := ground(pos.x, pos.z)
	if airborne:
		return
	# Le sol se dérobe-t-il plus vite que la chute libre ?
	var ballistic := before + (vel.y - G * dt) * dt
	var surface_vy := (after - before) / dt
	if vel.length() > 7.0 and ballistic - after > 0.012 + 0.0007 * v and _vy_memory - surface_vy > 1.4:
		vel.y = _vy_memory
		_take_off()
	else:
		_vy_memory = lerpf(_vy_memory, surface_vy, minf(dt * 30.0, 1.0))
		pos.y = after


var _vy_memory := 0.0

func _take_off() -> void:
	airborne = true
	air_time = 0.0
	spin = 0.0
	pos.y += 0.03


func _air(dt: float, c: Controls) -> void:
	air_time += dt
	vel.y -= G * dt
	vel *= 1.0 - 0.0052 * dt * vel.length()  # chute plafonnée vers 155 km/h
	turn = lerpf(turn, c.steer * (4.6 if c.jump_held or absf(c.steer) > 0.6 else 2.0), minf(dt * 4.0, 1.0))
	yaw -= turn * dt
	spin += turn * dt
	charge = 0.0
	pos += vel * dt
	var g := ground(pos.x, pos.z)
	if pos.y > g:
		return
	pos.y = g
	var n := station.normal_at(pos.x, pos.z)
	var impact := -vel.dot(n)
	vel += n * maxf(impact, 0.0)
	airborne = false
	normal = n
	_vy_memory = vel.y
	# Réception de travers : on pardonne en réalignant vers l'avant ou l'arrière le plus proche.
	var flat := Vector3(vel.x, 0, vel.z)
	if flat.length() > 2.0:
		var travel := atan2(-flat.x, -flat.z)
		var off := absf(wrapf(yaw - travel, -PI, PI))
		if off > 1.9 and board:
			pass  # atterrissage en « switch » permis en snowboard
		yaw = lerp_angle(yaw, travel, 0.75 if off < 1.9 else 1.0)
	if impact > 15.5:
		_crash("Réception un peu rude")
	landed.emit(maxf(impact, 0.0), air_time, spin)
	spin = 0.0


func _collide() -> void:
	if station == null:
		return
	var high := pos.y - station.height_at(pos.x, pos.z)
	if high < 6.0:
		for t: Vector3 in station.trees_near(pos.x, pos.z):
			var d := Vector2(pos.x - t.x, pos.z - t.y)
			var r := t.z + RADIUS
			if d.length_squared() < r * r:
				_bump(Vector3(d.x, 0, d.y).normalized() if d.length() > 0.01 else -forward(), r - d.length(), "Bonjour, l'arbre")
	if village and high < 9.0:
		var push := village.push_out(pos, RADIUS)
		if push != Vector3.ZERO:
			_bump(push.normalized(), push.length(), "Mur de chalet")


func _bump(n: Vector3, depth: float, reason: String) -> void:
	pos += n * (depth + 0.02)
	if not airborne:
		pos.y = ground(pos.x, pos.z)
	var into := -vel.dot(n)
	if into > 0.0:
		vel += n * into * 1.15
		if into > 6.0:
			_crash(reason)
		else:
			vel *= 0.86


func _crash(reason: String) -> void:
	if fall_timer > 0.0:
		return
	fall_timer = 1.7
	vel *= 0.35
	crashed.emit(reason)


func _edges(dt: float) -> void:
	var lim := station.half - Vector2.ONE * EDGE_MARGIN
	at_edge = absf(pos.x) > lim.x or absf(pos.z) > lim.y
	if at_edge:  # bord du monde : un vent doux ramène vers le domaine
		vel += Vector3(-pos.x, 0, -pos.z).normalized() * 26.0 * dt
		vel *= 1.0 - 1.2 * dt
		pos.x = clampf(pos.x, -station.half.x + 25.0, station.half.x - 25.0)
		pos.z = clampf(pos.z, -station.half.y + 25.0, station.half.y - 25.0)
