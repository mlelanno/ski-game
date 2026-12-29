class_name Skier
extends RefCounted
## Physique de glisse à pas fixe, sans moteur physique : testable image par image.
## Le skieur est une masse posée sur des jambes à ressort. La carre fait tourner,
## l'appui donne l'accroche, la neige et le vent décident du reste.
## Tous les réglages sont dans tuning.gd.

signal landed(impact: float, air_time: float, spin: float)
signal crashed(reason: String)
signal jumped
signal rescued               ## sorti de l'eau, reposé sur la berge

const G := 9.81
const RADIUS := 0.45
const EDGE_MARGIN := 90.0

enum Mode { GLISSE, PEAUX }
enum Wet { NONE, ICE, THIN, OPEN }   ## même ordre que Water.Surface.kind

class Controls:
	var steer := 0.0      ## -1 gauche, +1 droite
	var tuck := 0.0       ## recherche de vitesse
	var brake := 0.0
	var jump_held := false
	var jump_released := false

var station: StationData
var snow: SnowField
var sky: SkyCycle
var village: Village
var lifts: LiftSystem
var props: Props
var solids: Solids       ## obstacles durs : voir world/solids.gd
var water: Object        ## world.water s'il existe (contrat : DIRECTION.md, chapitre 8)

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0           ## cap ; avant = (-sin, 0, -cos)
var normal := Vector3.UP
var board := false
var mode := Mode.GLISSE

# État lisible par l'animation, la caméra, la neige projetée et le son
var airborne := false
var air_time := 0.0
var spin := 0.0
var fall_timer := 0.0
var fall_age := 0.0
var fall_side := 1.0
var charge := 0.0        ## flexion avant un saut
var edge := 0.0          ## prise de carre, -1..1 (positif = virage à droite)
var turn := 0.0          ## vitesse de rotation (rad/s, positif = droite)
var lean := 0.0          ## inclinaison d'équilibre (rad)
var crouch := 0.0
var braking := 0.0
var leg := 0.0           ## flexion (-) ou extension (+) des jambes (m)
var load_ := 1.0         ## appui en g : > 1 compression, < 1 allègement
var slip := 0.0          ## vitesse de dérapage (m/s)
var balance := 1.0       ## 1 = stable, 0 = chute
var push_phase := 0.0    ## cadence des bâtons ou des peaux
var pushing := 0.0
var chatter := 0.0       ## vibrations sous les skis, 0..1
var wind := Vector3.ZERO

# Neige sous les skis
var on_piste := false
var depth := 0.0
var hardness := 0.55
var wet := 0.0
var sink := 0.0          ## enfoncement (m)

# Glace et eau
var water_kind := Wet.NONE
var water_y := 0.0
var water_depth := 0.0
var ice_snow := 0.0      ## neige posée sur la glace du lac, 0 = glace vive
var wade := 0.0          ## 0 = on effleure, 1 = on patauge
var strain := 0.0        ## fatigue de la glace mince, elle cède à 1
var rescue := 0.0        ## secondes avant le retour sur la berge
var _flow := Vector2.ZERO
var _bank := Vector3.ZERO
var _bank_yaw := 0.0

var distance := 0.0
var top_speed := 0.0
var at_edge := false
var view_pos := Vector3.ZERO    ## position lissée entre deux pas, pour l'affichage
var view_yaw := 0.0

var _late := 0.0
var _ticks := 0
var _released := false
var _leg_v := 0.0
var _sink_v := 0.0
var _trace := 0.0
var _on_ramp := 0.0
var _has_relief := false
var _tilt := Vector3.ZERO      ## pente des bosses et des rides
var _before := Vector3.ZERO
var _before_yaw := 0.0
var _trees: Array = []
var _trees_cell := Vector2i(1 << 30, 0)
var _skirt_side := 1.0
var _skirt_tick := -100000
var _skirt_n := Vector3.ZERO


func setup(data: StationData, field: SnowField = null, cycle: SkyCycle = null) -> void:
	station = data
	snow = field
	sky = cycle
	_has_relief = snow != null and snow.has_method("relief_at")
	_trees_cell = Vector2i(1 << 30, 0)


func ground(x: float, z: float) -> float:
	var y := station.height_at(x, z)
	if water_kind != Wet.NONE:
		return lerpf(water_y, minf(y, water_y), wade)
	return y + _relief(x, z) + (props.ramp_height(x, z) if props else 0.0)


## Épaisseur de neige visible au-dessus du fond : bosses, vagues de vent, talus.
func _relief(x: float, z: float) -> float:
	return snow.call("relief_at", x, z) if _has_relief else 0.0


## Descente à appliquer au skieur affiché : il s'enfonce, sans passer sous le fond.
## À l'arrêt, les skis restent visibles, à peine pris dans la neige.
func dip() -> float:
	if airborne or water_kind != Wet.NONE:
		return 0.0
	var deep := minf(sink, _relief(pos.x, pos.z) if _has_relief else 0.12)
	return lerpf(minf(deep, Tuning.REST_SINK), deep, smoothstep(1.0, 6.0, speed()))


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func speed() -> float:
	return vel.length()


func place(x: float, z: float, heading: Vector3 = Vector3.ZERO) -> void:
	water_kind = Wet.NONE
	wade = 0.0
	strain = 0.0
	rescue = 0.0
	if water:   # posé sur un lac : debout sur la glace, pas sur le fond
		var s: Object = water.call("surface_at", x, z)
		if s and int(s.get("kind")) != Wet.NONE:
			water_kind = int(s.get("kind")) as Wet
			water_y = s.get("height")
	pos = Vector3(x, ground(x, z), z)
	vel = Vector3.ZERO
	airborne = false
	fall_timer = 0.0
	spin = 0.0
	edge = 0.0
	turn = 0.0
	lean = 0.0
	leg = 0.0
	charge = 0.0
	balance = 1.0
	load_ = 1.0
	_leg_v = 0.0
	_sink_v = 0.0
	_late = 0.0
	_ticks = 0
	_skirt_tick = -100000
	_released = false
	if heading.length_squared() > 0.001:
		yaw = atan2(-heading.x, -heading.z)
	normal = _surface(pos)
	_read_snow(1.0)
	sink = _sink_goal(0.0)
	_bank = pos
	_bank_yaw = yaw
	_before = pos
	_before_yaw = yaw
	view_pos = pos
	view_yaw = yaw


## Avance de `delta` secondes par pas fixes ; le reste est gardé pour l'image suivante.
func step(delta: float, c: Controls) -> void:
	_released = _released or c.jump_released
	c.jump_released = false
	_late += delta
	while _late >= Tuning.STEP - 1e-6:
		_late -= Tuning.STEP
		_before = pos
		_before_yaw = yaw
		_tick(Tuning.STEP, c)
		_released = false
	var a := clampf(_late / Tuning.STEP, 0.0, 1.0)
	view_pos = _before.lerp(pos, a)
	view_yaw = lerp_angle(_before_yaw, yaw, a)


func _tick(dt: float, c: Controls) -> void:
	_ticks += 1
	if fall_timer > 0.0:
		c = _fall(dt)
	if _ticks % 3 == 0:
		_read_snow(0.3)
		_read_water(dt * 3.0)
	if airborne:
		_air(dt, c)
	else:
		_glide(dt, c)
	_collide()
	_along_wall(dt, c)
	_edges(dt)
	if not (pos.is_finite() and vel.is_finite()):  # filet de sécurité, vérifié par les tests
		push_error("Glisse : valeur non finie")
		pos = _before
		vel = Vector3.ZERO
	var v := vel.length()
	distance += v * dt
	top_speed = maxf(top_speed, v)
	balance = minf(balance + dt * 0.45, 1.0)
	crouch = lerpf(crouch, maxf(c.tuck if pushing < 0.1 else 0.0, charge), minf(dt * 7.0, 1.0))
	braking = lerpf(braking, c.brake, minf(dt * 9.0, 1.0))
	var want := atan2(v * turn, G * maxf(normal.y, 0.4)) if not airborne else 0.0
	lean = lerpf(lean, clampf(want, -1.0, 1.0), minf(dt * 9.0, 1.0))


# ---------------------------------------------------------------- neige et vent

func _read_snow(k: float) -> void:
	if snow:
		var s := snow.sample(pos.x, pos.z)
		on_piste = s.piste
		depth = lerpf(depth, clampf(s.depth, 0.0, 1.5), k)
		hardness = lerpf(hardness, clampf(s.hardness, 0.0, 1.0), k)
		wet = lerpf(wet, clampf(s.wet, 0.0, 1.0), k)
	else:
		on_piste = station.piste_distance(pos.x, pos.z) > 0.0
		depth = lerpf(depth, 0.0 if on_piste else 0.35, k)
		hardness = lerpf(hardness, 0.55 if on_piste else 0.12, k)
	if sky and sky.has_method("wind_at"):
		wind = (sky.call("wind_at", pos) as Vector3) * Tuning.WIND_FEEL


## Lacs et torrents : glace vive, glace mince qui cède, eau qu'on effleure ou qui freine.
func _read_water(dt: float) -> void:
	if water == null:
		return
	var s: Object = water.call("surface_at", pos.x, pos.z)
	var kind: int = s.get("kind") if s else 0
	var v := vel.length()
	if kind == Wet.NONE:
		if water_kind != Wet.NONE:
			water_kind = Wet.NONE
			wade = 0.0
		strain = 0.0
		if not airborne and fall_timer <= 0.0 and v < 25.0 and _ticks % 30 == 0:
			_bank = pos
			_bank_yaw = yaw
		return
	water_y = s.get("height")
	_flow = s.get("flow")
	water_depth = float(s.get("depth")) if "depth" in s else maxf(water_y - station.height_at(pos.x, pos.z), 0.0)
	ice_snow = float(s.get("snow")) if "snow" in s and kind != Wet.OPEN else 0.0
	if kind == Wet.OPEN and (water_kind == Wet.ICE or water_kind == Wet.THIN) and v < Tuning.SKIM_SPEED:
		strain = 1.0   # la glace vient de s'ouvrir sous les skis
	if airborne:
		water_kind = kind as Wet
		return
	if kind == Wet.THIN and not water.has_method("break_ice"):   # sinon le lac décide lui-même
		var thick := maxf(float(s.get("thickness")), 0.01)
		strain += dt / Tuning.THIN_TIME * clampf(0.08 / thick, 0.3, 2.0) * clampf(1.15 - v / Tuning.THIN_SPEED, 0.0, 1.0)
		if strain >= 1.0:
			kind = Wet.OPEN
	water_kind = kind as Wet
	if kind == Wet.OPEN:
		wade = move_toward(wade, 0.0 if v > Tuning.SKIM_SPEED else 1.0, dt * 2.5)
	else:
		wade = 0.0
		depth = 0.03 * ice_snow
		wet = 0.0
		hardness = lerpf(1.0, 0.55, ice_snow)
	on_piste = false
	water.call("touch", pos, vel, load_ if fall_timer <= 0.0 else 1.6)
	if kind == Wet.OPEN and wade > 0.8 and (water_depth > Tuning.DEEP or strain >= 1.0):
		rescue += dt
		if rescue > Tuning.RESCUE_TIME:
			var to := _dry_bank()
			place(to.x, to.z, Vector3(-sin(_bank_yaw), 0, -cos(_bank_yaw)))
			rescued.emit()


## Berge la plus proche, ou dernier appui sec connu.
func _dry_bank() -> Vector3:
	if water.has_method("bank_near"):
		var p: Vector3 = water.call("bank_near", pos.x, pos.z)
		if int(water.call("surface_at", p.x, p.z).get("kind")) in [Wet.NONE, Wet.ICE]:
			return p
	return _bank


## Neige meuble : 1 = plume, 0 = damée ou glace.
func softness() -> float:
	return smoothstep(0.45, 0.12, hardness) * smoothstep(0.02, 0.16, depth)


func _sink_goal(v: float) -> float:
	var plane := Tuning.PLANE_SPEED * (1.0 + wet * 0.7)
	var hold := 1.0 - smoothstep(0.10, 0.55, hardness)
	return depth * hold * Tuning.SINK / (1.0 + 0.9 * (v / plane) * (v / plane))


## Pente sous les skis, tremplin compris (sans sentir le vide au bout du tremplin).
func _surface(p: Vector3) -> Vector3:
	if water_kind != Wet.NONE:
		return Vector3.UP
	var n := station.normal_at(p.x, p.z)
	if _has_relief:   # le ski, long de 1,70 m, lisse les petites rides
		if _ticks % 3 == 0:
			var e := 0.85
			_tilt = Vector3(_relief(p.x - e, p.z) - _relief(p.x + e, p.z), 0, _relief(p.x, p.z - e) - _relief(p.x, p.z + e)) / (2.0 * e)
		n = (n / n.y + _tilt).normalized()
	if props == null or (_ticks % 2 == 1 and _on_ramp == 0.0):
		return n
	_on_ramp = props.ramp_height(p.x, p.z)
	if _on_ramp > 0.0 and vel.length() > 0.5:
		var d := Vector3(vel.x, 0, vel.z).normalized()
		var rise := (_on_ramp - props.ramp_height(p.x - d.x * 0.4, p.z - d.z * 0.4)) / 0.4
		n = (n / n.y - d * clampf(rise, -0.8, 0.8)).normalized()
	return n


# ---------------------------------------------------------------- sur la neige

func _glide(dt: float, c: Controls) -> void:
	normal = _surface(pos)
	var lifted := vel.dot(normal)      # > 0 : le sol se dérobe ; < 0 : il pousse
	vel -= normal * lifted
	var v := vel.length()
	_legs(dt, lifted / dt, v, c)
	if airborne:
		return
	if water_kind == Wet.OPEN:
		_splash(dt, c)
	elif mode == Mode.PEAUX:
		_climb(dt, c)
	else:
		_slide(dt, v, c)
	if _jump(dt, c):
		return
	_mark(dt, v)
	pos += vel * dt
	var g := ground(pos.x, pos.z)
	if pos.y - g > 0.22 and v > 4.0:   # bout de tremplin, rebord franc
		_take_off(0.0)
	else:
		pos.y = g


## Les jambes encaissent les bosses. L'appui qui en sort commande l'accroche.
func _legs(dt: float, fall_away: float, v: float, c: Controls) -> void:
	var down := G * normal.y
	var rest := -0.24 * charge - 0.10 * c.tuck - 0.05 * absf(edge) - 0.06 * c.brake
	# Neige dure et vitesse : ça tape sous les pieds. Le motif dépend du lieu, pas du temps.
	var hard := smoothstep(0.58, 0.95, hardness) + 0.25 * smoothstep(20.0, 34.0, v) * (1.0 - softness())
	chatter = clampf(hard * v / 22.0, 0.0, 1.0)
	var buzz := chatter * Tuning.CHATTER * (sin(pos.x * 2.9 + pos.z * 1.7) + sin(pos.z * 4.3 - pos.x * 1.3))
	var force := maxf(Tuning.LEG_SPRING * (rest - leg) - Tuning.LEG_DAMP * _leg_v + down, 0.0)
	_leg_v += (force - down + fall_away + buzz) * dt
	leg += _leg_v * dt
	load_ = lerpf(load_, clampf(force / G, 0.0, 3.0), minf(dt * 25.0, 1.0))
	if leg > Tuning.LEG_MAX:
		if v > 5.0 and (fall_away > down or _leg_v > 1.2):
			_take_off(maxf(_leg_v, 0.0))
			return
		leg = Tuning.LEG_MAX
		_leg_v = minf(_leg_v, 0.0)
	elif leg < Tuning.LEG_MIN:
		if _leg_v < -4.0:
			_wobble((-_leg_v - 4.0) * 0.10)
		leg = Tuning.LEG_MIN
		_leg_v = 0.0
	# Poudreuse : on plonge et on remonte, avec un temps de retard.
	var w := TAU * Tuning.FLOAT_HZ
	_sink_v += ((_sink_goal(v) * clampf(load_, 0.4, 1.8) - sink) * w * w - _sink_v * w * 0.9) * dt
	sink = clampf(sink + _sink_v * dt, 0.0, maxf(depth, 0.02))


func _slide(dt: float, v: float, c: Controls) -> void:
	var soft := softness()
	var weight := maxf(load_, 0.15) * G
	# Prise de carre, plus lente dans la neige profonde ou lourde.
	var goal := signf(c.steer) * pow(absf(c.steer), Tuning.STEER_CURVE) * (1.0 - Tuning.TUCK_STEER * c.tuck * smoothstep(5.0, 9.0, v))
	edge = move_toward(edge, goal, Tuning.EDGE_RATE * (1.0 - 0.35 * soft - 0.25 * wet * soft) * dt)
	# Le ski tourne selon son rayon tant que la carre tient ; à basse vitesse on pivote.
	var bare := 1.0 - ice_snow if water_kind == Wet.ICE or water_kind == Wet.THIN else 0.0
	var slick := lerpf(1.0, Tuning.SLICK, bare)
	var hold := Tuning.by_hardness(Tuning.GRIP, hardness) * slick
	var rate := edge * minf(v / Tuning.RADIUS, maxf(hold * Tuning.OVERTURN, Tuning.ICE_TURN) * G / maxf(v, 1.0))
	rate += edge * Tuning.PIVOT * exp(-pow(v / Tuning.PIVOT_FADE, 2.0)) * (1.0 - 0.3 * soft)
	rate *= (1.0 + 0.35 * c.brake) * lerpf(1.25, 1.0, clampf(load_, 0.0, 1.0))
	turn = lerpf(turn, rate, minf(dt * 14.0, 1.0))
	yaw -= turn * dt
	if v > 1.0:
		var off := wrapf(atan2(-vel.x, -vel.z) - yaw, -PI, PI)
		yaw += sin(off) * Tuning.REALIGN * minf(v / 6.0, 1.0) * (1.0 - 0.6 * c.brake) * dt

	var f := forward()
	f = (f - normal * f.dot(normal)).normalized()
	var side := f.cross(normal)
	var pull := Vector3.DOWN * G + normal * G * normal.y  # part du poids dans la pente
	var slope_side := absf(pull.dot(side))
	var air := vel - wind
	pull -= air * air.length() * lerpf(Tuning.AIR_STAND, Tuning.AIR_TUCK, c.tuck)
	var vf := vel.dot(f)
	var vs := vel.dot(side)
	var along := pull.dot(f)
	var across := pull.dot(side)

	# Bâtons et pas de patineur : jamais bloqué sur un replat.
	pushing = move_toward(pushing, 1.0 if c.tuck > 0.1 and v < Tuning.PUSH_SPEED and along < 1.6 and fall_timer <= 0.0 else 0.0, dt * 5.0)
	if pushing > 0.0:
		push_phase = fposmod(push_phase + dt * (0.75 + v * 0.05), 1.0)
		var beat := 0.35 + 1.3 * maxf(sin(push_phase * TAU), 0.0) * 1.15
		var top := lerpf(Tuning.PUSH_SPEED, Tuning.PUSH_STEEP, smoothstep(0.12, 0.30, f.y))
		along += pushing * c.tuck * beat * maxf(top - v, 0.0) * Tuning.PUSH
		if f.y < 0.55:   # au-delà, trop raide pour monter
			along += maxf(-pull.dot(f), 0.0) * pushing * smoothstep(0.0, 0.6, c.tuck)

	vf += along * dt
	vs += across * dt
	# Frottements dans l'axe du ski.
	var rub := (lerpf(Tuning.by_hardness(Tuning.GLIDE, hardness), Tuning.SLICK_GLIDE, bare) + Tuning.WET_GLIDE * wet) * weight
	rub += sink * (1.0 + 0.6 * wet) * (Tuning.POWDER_DRAG + Tuning.POWDER_DRAG_V2 * v * v)
	if v < 0.6 and c.tuck < 0.1 and absf(along) < 1.2:  # à l'arrêt, on tient sur ses carres
		rub += 1.4
	vf = move_toward(vf, 0.0, rub * dt)
	# Accroche latérale : franche en coupe, puis limitée quand le ski décroche.
	var loose := smoothstep(0.7, 3.2, absf(vs))
	var grip := lerpf(hold, Tuning.by_hardness(Tuning.SKID, hardness) * slick, loose) * weight * (1.0 - 0.45 * c.brake)
	# En travers d'une pente raide, la carre taille une marche qui porte une part du poids.
	grip += slope_side * Tuning.by_hardness(Tuning.BENCH, hardness) * slick * clampf(load_, 0.0, 1.0)
	if board:
		grip *= 0.94
	vs = move_toward(vs, 0.0, minf(absf(vs) * Tuning.by_hardness(Tuning.BITE, hardness) + slope_side, grip) * dt)
	slip = absf(vs)
	vel = f * vf + side * vs
	if c.brake > 0.0:
		var stop := c.brake * (Tuning.by_hardness(Tuning.BRAKE, hardness) * lerpf(slick, 1.0, 0.3) * weight + 0.4 + sink * 3.0)
		vel = vel.move_toward(Vector3.ZERO, stop * dt)
		slip += c.brake * minf(v, 9.0) * 0.7


## Eau libre : elle porte les skis tant qu'on va vite, puis elle freine.
func _splash(dt: float, c: Controls) -> void:
	var v := vel.length()
	edge = move_toward(edge, c.steer, Tuning.EDGE_RATE * dt)
	turn = lerpf(turn, edge * lerpf(0.45, 1.3, wade), minf(dt * 8.0, 1.0))
	yaw -= turn * dt
	var stop := 0.5 + Tuning.SKIM_DRAG * v * v + wade * Tuning.WADE_DRAG * clampf(water_depth, 0.15, 1.0) + c.brake * 2.0
	vel = vel.move_toward(Vector3(_flow.x, 0, _flow.y) * wade, stop * dt)
	var f := forward()
	var across := vel - f * vel.dot(f)
	vel -= across * minf(dt * 1.6, 1.0)
	if c.tuck > 0.1 and v < 2.2:   # on patauge jusqu'à la berge
		vel += f * c.tuck * 7.0 * dt
	slip = v * 0.4
	pushing = 0.0


## Peaux de phoque : on monte tranquillement, sans glisser en arrière.
func _climb(dt: float, c: Controls) -> void:
	var f := forward()
	f = (f - normal * f.dot(normal)).normalized()
	var want := c.tuck * (Tuning.SKIN_SPEED - clampf(f.y, 0.0, 0.7) * 4.5) * (1.0 - minf(sink, 0.4)) - c.brake * 1.2
	var vf := move_toward(vel.dot(f), want, dt * 9.0)
	edge = move_toward(edge, 0.0, dt * 3.0)
	turn = lerpf(turn, c.steer * 1.9, minf(dt * 6.0, 1.0))
	yaw -= turn * dt
	push_phase = fposmod(push_phase + absf(vf) * dt * 0.42, 1.0)
	pushing = 0.0
	slip = 0.0
	vel = f * vf


func _jump(dt: float, c: Controls) -> bool:
	if mode == Mode.PEAUX or fall_timer > 0.0:
		charge = 0.0
		return false
	if _released:
		var kick := (Tuning.JUMP + charge * Tuning.JUMP_CHARGE + maxf(_leg_v, 0.0) * 0.5) * (1.0 - 0.25 * softness())
		vel += (normal * 0.65 + Vector3.UP * 0.35) * kick
		_take_off(0.0)
		jumped.emit()
		return true
	charge = minf(charge + dt * Tuning.CHARGE_RATE, 1.0) if c.jump_held else 0.0
	return false


## Laisse la trace dans la neige, à intervalles réguliers.
func _mark(dt: float, v: float) -> void:
	_trace += v * dt
	if snow == null or _trace < 0.3 or water_kind != Wet.NONE or _on_ramp > 0.0:
		return
	_trace = 0.0
	if fall_timer > Tuning.RISE_TIME:   # le corps creuse une large marque
		snow.carve(pos, Vector3(vel.z, 0, -vel.x).normalized(), 0.0, minf(0.10 + depth * 0.6, 0.45), true)
		return
	var a := yaw - braking * 1.1 * signf(edge if absf(edge) > 0.05 else fall_side)
	snow.carve(pos, Vector3(cos(a), 0, -sin(a)), edge, maxf(sink, 0.012 + 0.03 * absf(edge) * (1.0 - smoothstep(0.6, 0.95, hardness))), board)


# ---------------------------------------------------------------- en l'air

func _take_off(up: float) -> void:
	vel += normal * up
	airborne = true
	air_time = 0.0
	spin = 0.0
	charge = 0.0
	load_ = 0.0
	slip = 0.0
	chatter = 0.0
	pushing = 0.0
	pos.y += 0.02


func _air(dt: float, c: Controls) -> void:
	air_time += dt
	vel.y -= G * dt
	var air := vel - wind
	vel -= air * air.length() * lerpf(Tuning.AIR_STAND, Tuning.AIR_TUCK, c.tuck) * dt
	turn = lerpf(turn, c.steer * Tuning.AIR_SPIN, minf(dt * 5.0, 1.0))
	edge = move_toward(edge, 0.0, dt * 2.5)
	yaw -= turn * dt
	spin += turn * dt
	leg = lerpf(leg, -0.16, minf(dt * 5.0, 1.0))   # genoux ramenés, prêts à encaisser
	_leg_v = 0.0
	pos += vel * dt
	var g := ground(pos.x, pos.z)
	if pos.y <= g:
		pos.y = g
		_land()


func _land() -> void:
	normal = _surface(pos)
	airborne = false
	var impact := maxf(-vel.dot(normal), 0.0)
	vel += normal * impact
	# Une pente raide ou de la neige profonde adoucit la réception.
	var felt := impact * (1.0 - 0.40 * softness() * clampf(depth * 2.0, 0.0, 1.0))
	leg = minf(leg, 0.0)
	_leg_v = -felt * 0.8
	_sink_v = felt * 0.35
	var flat := Vector2(vel.x, vel.z)
	var off := 0.0
	if flat.length() > 5.0:
		off = absf(wrapf(yaw - atan2(-vel.x, -vel.z), -PI, PI))
		if off > PI * 0.5:     # réception en arrière : les skis reviendront dans l'axe
			off = PI - off
	turn *= 0.3
	if fall_timer <= 0.0:
		if felt > Tuning.FALL_LANDING:
			_crash("Réception trop rude")
		elif off > Tuning.FALL_ANGLE:
			_crash("Réception de travers")
		else:
			_wobble(maxf(felt - Tuning.HARD_LANDING, 0.0) * 0.16 + maxf(off - 0.5, 0.0) * 0.8)
	if water and water_kind != Wet.NONE:
		water.call("touch", pos, vel, 1.0 + impact / 3.0)
	landed.emit(impact, air_time, spin)
	spin = 0.0


# ---------------------------------------------------------------- chocs et chutes

func _wobble(amount: float) -> void:
	balance -= amount
	if balance <= 0.0:
		_crash("Perte d'équilibre")


func _crash(reason: String) -> void:
	if fall_timer > 0.0:
		return
	fall_timer = Tuning.FALL_TIME
	fall_age = 0.0
	fall_side = signf(edge) if absf(edge) > 0.05 else (1.0 if _ticks % 2 == 0 else -1.0)
	balance = 1.0
	vel *= 0.75
	crashed.emit(reason)


## Pendant la chute : le corps freine, puis on se relève dès que la vitesse retombe.
func _fall(dt: float) -> Controls:
	fall_age += dt
	if fall_timer > Tuning.RISE_TIME or vel.length() < 4.0 or fall_age > 4.0:
		fall_timer -= dt
	if not airborne and fall_timer > Tuning.RISE_TIME * 0.5:
		vel = vel.move_toward(Vector3.ZERO, (Tuning.FALL_SLIDE * maxf(load_, 0.5) * G + 0.02 * vel.length_squared()) * dt)
	var c := Controls.new()
	c.brake = 0.8 if fall_timer <= Tuning.RISE_TIME else 0.0
	return c


func _collide() -> void:
	var high := pos.y - station.height_at(pos.x, pos.z)
	if high < 7.0:
		var cell := Vector2i(floori(pos.x / 6.0), floori(pos.z / 6.0))
		if cell != _trees_cell:
			_trees_cell = cell
			_trees = station.trees_near(pos.x, pos.z)
		for t: Vector3 in _trees:
			var dx := pos.x - t.x
			var dz := pos.z - t.y
			var r := t.z + RADIUS
			if dx * dx + dz * dz < r * r:
				var d := sqrt(dx * dx + dz * dz)
				_bump(Vector3(dx, 0, dz) / d if d > 0.01 else -forward(), r - d, "Un arbre")
	if village and high < 9.0 and _ticks % 2 == 0:
		var push := village.push_out(pos, RADIUS)
		if push == Vector3.ZERO and lifts:
			push = lifts.push_out(pos, RADIUS)
		if push != Vector3.ZERO:
			_bump(push.normalized(), push.length(), "Un mur")


func _bump(n: Vector3, much: float, reason: String) -> void:
	pos += n * (much + 0.02)
	pos.y = ground(pos.x, pos.z) if not airborne else maxf(pos.y, ground(pos.x, pos.z))
	var into := -vel.dot(n)
	if into > 0.0:
		vel += n * into * 1.15
		if into > Tuning.HIT_FALL:
			vel *= 0.5
			_crash(reason)
		else:
			vel *= 1.0 - minf(into * 0.05, 0.1)
			_wobble(into * 0.05)
			_skirt(n)
			_deflect(n)


## Choc rasant : le mur redresse les skis dans son sens, au lieu de les laisser racler.
func _deflect(n: Vector3) -> void:
	var t := Vector3(vel.x, 0, vel.z)
	if t.length() < Tuning.SKIRT_SPEED or forward().dot(n) > 0.0 or forward().dot(t) < 0.0:
		return
	yaw += clampf(wrapf(atan2(-t.x, -t.z) - yaw, -PI, PI), -Tuning.GRAZE_TURN, Tuning.GRAZE_TURN)


## Contact lent : on retient le mur et le sens dans lequel le longer.
func _skirt(n: Vector3) -> void:
	var f := forward()
	if airborne or f.dot(n) > 0.0 or speed() > Tuning.SKIRT_SPEED:
		return
	if _ticks - _skirt_tick > Tuning.SKIRT_KEEP:   # nouveau contact : du côté où l'on regarde, sinon dans la pente
		var t := Vector3(-n.z, 0, n.x)
		var way := f.dot(t)
		_skirt_side = signf(way if absf(way) > 0.3 else normal.dot(t) + 0.001)
	_skirt_tick = _ticks
	_skirt_n = n


## Juste après un contact lent, les spatules dévient et l'on longe l'obstacle au lieu d'y rester
## collé. Freiner ou se détourner du mur suffit à reprendre la main.
func _along_wall(dt: float, c: Controls) -> void:
	if _ticks - _skirt_tick > Tuning.SKIRT_HOLD or airborne or fall_timer > 0.0 or c.brake > 0.2:
		return
	if forward().dot(_skirt_n) > 0.05 or speed() > Tuning.SKIRT_SPEED:
		return
	var t := Vector3(-_skirt_n.z, 0, _skirt_n.x) * _skirt_side
	var off := wrapf(atan2(-t.x, -t.z) - yaw, -PI, PI)
	yaw += clampf(off, -Tuning.SKIRT_TURN * dt, Tuning.SKIRT_TURN * dt)
	vel += t * clampf(Tuning.SKIRT_PACE - vel.dot(t), 0.0, 25.0 * dt)


## Bord du monde : un vent doux ramène vers le domaine.
func _edges(dt: float) -> void:
	var lim := station.half - Vector2.ONE * EDGE_MARGIN
	at_edge = absf(pos.x) > lim.x or absf(pos.z) > lim.y
	if at_edge:
		vel += Vector3(-pos.x, 0, -pos.z).normalized() * 26.0 * dt
		vel *= 1.0 - 1.2 * dt
		pos.x = clampf(pos.x, -station.half.x + 25.0, station.half.x - 25.0)
		pos.z = clampf(pos.z, -station.half.y + 25.0, station.half.y - 25.0)
		pos.y = ground(pos.x, pos.z) if not airborne else maxf(pos.y, ground(pos.x, pos.z))
