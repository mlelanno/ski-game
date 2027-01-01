class_name Skier
extends RefCounted
## Physique de glisse à pas fixe, sans moteur physique : testable image par image.
## Le skieur est une masse posée sur des jambes à ressort. La carre fait tourner,
## l'appui donne l'accroche, la neige et le vent décident du reste.
## Tous les réglages sont dans tuning.gd.

signal landed(impact: float, air_time: float, spin: float)
signal figure(f: Dictionary)      ## à chaque réception ou chute après 0,35 s en l'air : voir figures.gd
signal crashed(reason: String)
signal jumped
signal rescued               ## reposé au sec après l'eau, ou en lieu sûr après la mort
signal died(cause: String)

const G := 9.81
const RADIUS := 0.45
const HEIGHT := 1.75
const EDGE_FADE := Vector2(320.0, 60.0)   ## distance au bord : début puis plein effet du vent
const EDGE_STOP := 25.0
const NET := "Un filet"      ## il arrête, mais amortit
const SOUPLES := [NET, "Une barrière", "Le public"]

enum Mode { GLISSE, PEAUX, MARCHE }   ## MARCHE : skis sur l'épaule ou au dos
enum Wet { NONE, ICE, THIN, OPEN }   ## même ordre que Water.Surface.kind

class Controls:
	var steer := 0.0      ## -1 gauche, +1 droite
	var tuck := 0.0       ## recherche de vitesse
	var brake := 0.0
	var jump_held := false
	var jump_released := false
	var grab_a := false
	var grab_b := false

	## Clavier, souris et manette.
	func lire() -> void:
		steer = Input.get_axis("steer_left", "steer_right")
		tuck = Input.get_action_strength("tuck")
		brake = Input.get_action_strength("brake")
		jump_held = Input.is_action_pressed("jump")
		jump_released = Input.is_action_just_released("jump")
		grab_a = _appui("grab_a", MOUSE_BUTTON_LEFT)
		grab_b = _appui("grab_b", MOUSE_BUTTON_RIGHT)

	static func _appui(action: String, bouton: MouseButton) -> bool:
		return Input.is_action_pressed(action) if InputMap.has_action(action) else Input.is_mouse_button_pressed(bouton)

var station: StationData
var snow: SnowField
var sky: SkyCycle
var village: Village
var lifts: LiftSystem
var props: Props:
	set(p):
		props = p
		_ramp_high = p != null and p.get_method_argument_count("ramp_height") > 2
var parc: Parc           ## snowpark : sa neige façonnée porte le skieur (world/parc.gd)
var solids: Solids       ## obstacles durs : voir world/solids.gd
var water: Object        ## world.water s'il existe (contrat : DIRECTION.md, chapitre 8)

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0           ## cap ; avant = (-sin, 0, -cos)
var normal := Vector3.UP
var board := false
var gear := GearStats.new()   ## effets du matériel porté
var mode := Mode.GLISSE
var engin: Engin         ## motoneige ou parapente : il déplace le skieur à la place de la glisse

# État lisible par l'animation, la caméra, la neige projetée et le son
var airborne := false
var air_time := 0.0
var spin := 0.0
var figure_air := SkierAir.new()   ## le corps en l'air : saltos, vrilles, grabs
var butter := SkierButter.new()     ## appui sur les spatules ou les talons après un petit saut
var recu := Vector2.ZERO           ## corps penché au moment de toucher, vu des skis : à droite, en arrière
var recu_age := 9.0                ## temps depuis cette réception (s)
var recu_main := 0.0               ## 1 = une main à la neige pour se rattraper
var arriere := false     ## on glisse en marche arrière
var fall_timer := 0.0
var fall_age := 0.0
var fall_side := 1.0
var fall_impact := Vector3.ZERO    ## vitesse juste avant la chute
var charge := 0.0        ## flexion avant un saut
var edge := 0.0          ## prise de carre, -1..1 (positif = virage à droite)
var turn := 0.0          ## vitesse de rotation (rad/s, positif = droite)
var lean := 0.0          ## inclinaison d'équilibre (rad)
var crouch := 0.0
var braking := 0.0
var _au_bord := false          ## S tenu au bord d'un tremplin : c'est l'élan d'une figure, plus un freinage
var leg := 0.0           ## flexion (-) ou extension (+) des jambes (m)
var load_ := 1.0         ## appui en g : > 1 compression, < 1 allègement
var slip := 0.0          ## vitesse de dérapage (m/s)
var balance := 1.0       ## 1 = stable, 0 = chute
var plow := 0.0          ## chasse-neige tenu, pour les débutants non-joueurs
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
var _afloat := 0.0       ## secondes passées sur l'eau libre

# Roche, mort et bord du monde
var rock := 0.0                    ## 0 = neige, 1 = roche nue sous les skis
var death_time := -1.0             ## secondes depuis la mort, négatif si vivant
var death_impact := Vector3.ZERO   ## vitesse juste avant le choc mortel
var edge_near := 0.0               ## 0 = dans le domaine, 1 = au bord de la carte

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
var _rampe := -100000          ## dernier pas passé sur une rampe
var _saut := -100000           ## dernier saut voulu
var _trouble := 0.0            ## secondes de calme à attendre avant de patiner
var _demi := false             ## on se remet dans le sens de la marche
var _ramp_high := false       ## les ponts tiennent compte de la hauteur : on passe dessous
var _has_relief := false
var _tilt := Vector3.ZERO      ## pente des bosses et des rides
var _before := Vector3.ZERO
var _before_yaw := 0.0
var _held := 0.0               ## secondes de touche à fond : le dérapage s'installe
var _battered := 0.0           ## mètres dévalés dans les rochers pendant une chute
var _deck := -INF              ## dessus du volume dur sous les skis
var _safe: Array[Vector4] = [] ## derniers endroits sûrs : position et cap
var _safe_tick: Array[int] = []
var _soaked := -100000         ## pas de la dernière sortie de l'eau
var _mishap := 0               ## pas où la chute ou le choc a commencé
var _trees: Array = []
var _trees_cell := Vector2i(1 << 30, 0)
var _skirt_side := 1.0
var _skirt_tick := -100000
var _skirt_n := Vector3.ZERO
var gait := Gait.new()         ## où sont vraiment les pieds et les skis : pose, traces et sons en partent


func setup(data: StationData, field: SnowField = null, cycle: SkyCycle = null) -> void:
	station = data
	snow = field
	sky = cycle
	_has_relief = snow != null and snow.has_method("relief_at")
	_trees_cell = Vector2i(1 << 30, 0)


func ground(x: float, z: float) -> float:
	var y := station.height_at(x, z)
	if water_kind != Wet.NONE:
		return water_y - wade * clampf(water_depth, 0.5, 1.0)
	if parc:
		var h := parc.hauteur(x, z, pos.y)
		if h > 0.0:
			return y + maxf(h, _relief(x, z))
	return y + _relief(x, z) + (_ramp(x, z) if props else 0.0)


## Épaisseur d'un tremplin, pont ou plancher sous les pieds ; 0 pour qui passe dessous.
func _ramp(x: float, z: float) -> float:
	return props.call("ramp_height", x, z, pos.y) if _ramp_high else props.ramp_height(x, z)


## Sol, ou dessus d'un volume dur assez large pour porter le skieur : toit, table, rocher.
func _support() -> float:
	var g := ground(pos.x, pos.z)
	_deck = -INF
	if solids:
		for s in solids.near(pos.x, pos.z, 0.1):
			if s.top > maxf(g, _deck) and s.top <= pos.y + Solids.STEP_OVER and minf(s.half.x, s.half.y) >= _footing() and Solids._overlap(s, Vector2(pos.x, pos.z), 0.01) != null:
				_deck = s.top
	return maxf(g, _deck)


## Demi-largeur du plus petit volume où l'on tient debout : une marche suffit à pied.
func _footing() -> float:
	return 0.12 if mode == Mode.MARCHE else 0.6


## Épaisseur de neige visible au-dessus du fond : bosses, vagues de vent, talus.
func _relief(x: float, z: float) -> float:
	return snow.call("relief_at", x, z) if _has_relief else 0.0


## Descente à appliquer au skieur affiché : il s'enfonce, sans passer sous le fond.
## À l'arrêt, les skis restent visibles, à peine pris dans la neige.
func dip() -> float:
	if airborne or water_kind != Wet.NONE or _deck > -INF:
		return 0.0
	var deep := minf(sink, _relief(pos.x, pos.z) if _has_relief else 0.12)
	if mode == Mode.MARCHE:
		return minf(deep, 0.45)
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
	_afloat = 0.0
	_held = 0.0
	_battered = 0.0
	_deck = -INF
	death_time = -1.0
	if water:   # posé sur un lac : debout sur la glace, pas sur le fond
		var s: Object = water.call("surface_at", x, z)
		if s and int(s.get("kind")) != Wet.NONE:
			water_kind = int(s.get("kind")) as Wet
			water_y = s.get("height")
	pos.y = 1e6     # sur le pont ou la terrasse, pas dessous
	pos = Vector3(x, ground(x, z), z)
	_soaked = -100000
	vel = Vector3.ZERO
	airborne = false
	fall_timer = 0.0
	spin = 0.0
	figure_air.reset()
	butter.reset()
	recu_age = 9.0
	arriere = false
	_demi = false
	_rampe = -100000
	_saut = -100000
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
	_safe.assign([Vector4(pos.x, pos.y, pos.z, yaw)])
	_safe_tick.assign([0])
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
		figure_air.noter()
		_tick(Tuning.STEP, c)
		_released = false
	var a := clampf(_late / Tuning.STEP, 0.0, 1.0)
	view_pos = _before.lerp(pos, a)
	view_yaw = lerp_angle(_before_yaw, yaw, a)
	figure_air.voir(a)
	gait.view(a)


func _tick(dt: float, c: Controls) -> void:
	_ticks += 1
	if death_time >= 0.0:
		death_time += dt
		fall_timer = maxf(fall_timer, Tuning.RISE_TIME + 0.1)
		if death_time > Tuning.DEATH_TIME:
			revive()
			return
	if fall_timer > 0.0:
		c = _fall(dt)
	if butter.sens != 0.0:
		c = butter.tick(self, dt, c)
	var from := pos
	if _ticks % 3 == 0:
		_read_snow(0.3)
		_read_water(dt * 3.0)
		if from.distance_squared_to(pos) > 0.0:     # remis au sec : le trajet depuis l'eau n'est pas une glissade
			from = pos
	if engin and (fall_timer <= 0.0 or engin.tient(self)):
		engin.tick(self, dt, c)
	elif airborne:
		_air(dt, c)
	else:
		_glide(dt, c)
	_hit_solids(from)
	_collide()
	_along_wall(dt, c)
	_edges(dt, c)
	_stride(dt)
	if _ticks % 60 == 0:
		_note_safe()
	if not (pos.is_finite() and vel.is_finite()):  # filet de sécurité, vérifié par les tests
		push_error("Glisse : valeur non finie")
		pos = _before
		vel = Vector3.ZERO
	var v := vel.length()
	distance += v * dt
	top_speed = maxf(top_speed, v)
	balance = minf(balance + dt * 0.45, 1.0)
	recu_age += dt
	crouch = lerpf(crouch, maxf(c.tuck if pushing < 0.1 and mode == Mode.GLISSE else 0.0, charge), minf(dt * 7.0, 1.0))
	braking = lerpf(braking, c.brake * float(airborne or not _au_bord), minf(dt * 9.0, 1.0))      # au bord du tremplin, on ne dérape plus
	var want := atan2(v * turn, G * maxf(normal.y, 0.4)) if not airborne else 0.0
	lean = lerpf(lean, clampf(want, -0.96, 0.96), minf(dt * 9.0, 1.0))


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
	if parc and parc.hauteur(pos.x, pos.z, pos.y) > 0.03:      # neige façonnée : damée, dure
		depth = 0.0
		hardness = 0.6
	rock = lerpf(rock, _rock_here(), k)
	if sky and sky.has_method("wind_at"):
		wind = (sky.call("wind_at", pos) as Vector3) * Tuning.WIND_FEEL


## Roche nue : celle que montre le terrain, sinon ce qu'on en devine à la pente.
func _rock_here() -> float:
	if water_kind != Wet.NONE or _deck > -INF:
		return 0.0
	if snow and snow.has_method("rock_at"):
		return clampf(float(snow.call("rock_at", pos.x, pos.z)), 0.0, 1.0)
	if on_piste:
		return 0.0
	return smoothstep(0.26, 0.34, 1.0 - station.normal_at(pos.x, pos.z, station.cell).y)


## Lacs et torrents : glace vive, glace mince qui cède, eau libre où l'on tombe.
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
		rescue = 0.0
		_afloat = 0.0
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
	if kind != Wet.OPEN:
		wade = 0.0
		rescue = 0.0
		_afloat = 0.0
		depth = 0.03 * ice_snow
		wet = 0.0
		hardness = lerpf(1.0, 0.55, ice_snow)
	on_piste = false
	water.call("touch", pos, vel, load_ if fall_timer <= 0.0 else 1.6)
	if kind != Wet.OPEN or death_time >= 0.0:
		return
	_afloat += dt
	if rescue <= 0.0 and (v < Tuning.SKIM_SPEED or _afloat > Tuning.SKIM_TIME or fall_timer > 0.0):
		rescue = 0.001
		fall_timer = 0.0
		_crash("À l'eau")
	if rescue > 0.0:
		rescue += dt
		fall_timer = maxf(fall_timer, Tuning.RISE_TIME + 0.1)
		wade = move_toward(wade, 1.0, dt * 3.0)
		if rescue > Tuning.RESCUE_TIME:
			_climb_out()


## Remet le skieur au sec, dos à l'eau.
func _climb_out() -> void:
	var bank := _dry_bank()
	var to := bank
	var away := Vector3(to.x - pos.x, 0, to.z - pos.z)
	if away.length() < 0.3:
		away = -Vector3(vel.x, 0, vel.z)
	away = away.normalized() if away.length() > 0.01 else -forward()
	var heading := away
	var low := INF
	var wider := 3.0 if _ticks - _soaked < int(8.0 / Tuning.STEP) else 1.0     # retombé aussitôt : on cherche plus loin
	for k in range(0 if wider == 1.0 else 8, 80):      # assez loin du bord, et en travers de la pente pour ne pas y glisser de nouveau
		var q := bank + away.rotated(Vector3.UP, k * 2.4) * sqrt(k) * 2.2 * wider
		var n := station.normal_at(q.x, q.z, 4.0)
		var bad := sqrt(k) * 0.3 + maxf(0.96 - n.y, 0.0) * 25.0
		if bad >= low or not _is_dry(q) or not _roomy(q):
			continue
		var face := away
		if n.y < 0.997:
			face = Vector3(n.z, 0, -n.x).normalized()
			if _dry_ahead(q, -face) > _dry_ahead(q, face):
				face = -face
		bad += (12.0 - _dry_ahead(q, face)) * 0.4
		if n.y < 0.997:
			bad += (12.0 - _dry_ahead(q, Vector3(n.x, 0, n.z).normalized())) * 0.25     # l'eau juste en contrebas
		for d: Vector3 in [Vector3(1.5, 0, 0), Vector3(-1.5, 0, 0), Vector3(0, 0, 1.5), Vector3(0, 0, -1.5)]:
			bad += 0.0 if _is_dry(q + d) else 2.0
		if bad < low:
			low = bad
			to = q
			heading = face
	place(to.x, to.z, heading)
	_soaked = 0
	rescued.emit()


## Mètres au sec droit devant, 12 au plus.
func _dry_ahead(q: Vector3, d: Vector3) -> float:
	for i in range(1, 9):
		if not _is_dry(q + d * i * 1.5):
			return (i - 1) * 1.5
	return 12.0


func _is_dry(p: Vector3) -> bool:
	return water == null or int(water.call("surface_at", p.x, p.z).get("kind") if water.call("surface_at", p.x, p.z) else 0) in [Wet.NONE, Wet.ICE]


## Personne ne se relève dans un mur : ni volume dur ni tronc sur place.
func _roomy(p: Vector3) -> bool:
	var q := Vector3(p.x, station.height_at(p.x, p.z), p.z)
	if solids and solids.touch(q, 1.0, HEIGHT) != null:
		return false
	for t: Vector3 in station.trees_near(p.x, p.z):
		if Vector2(p.x - t.x, p.z - t.y).length() < t.z + 0.8:
			return false
	return true


## Berge la plus proche, ou dernier appui sec connu.
func _dry_bank() -> Vector3:
	if water.has_method("bank_near"):
		var p: Vector3 = water.call("bank_near", pos.x, pos.z)
		if _is_dry(p):
			return p
	var s := _last_safe()
	return Vector3(s.x, s.y, s.z)


## Retient, deux fois par seconde, les endroits où l'on pourrait repartir debout.
func _note_safe() -> void:
	if airborne or fall_timer > 0.0 or water_kind != Wet.NONE or _deck > -INF or rock > 0.1 or normal.y < 0.82 or edge_near > 0.3:
		return
	if not _roomy(pos):
		return
	_safe.append(Vector4(pos.x, pos.y, pos.z, yaw))
	_safe_tick.append(_ticks)
	if _safe.size() > 12:
		_safe.pop_front()
		_safe_tick.pop_front()


## Le plus récent des endroits quittés assez tôt : ni au bord du trou, ni face à l'arbre.
func _last_safe() -> Vector4:
	for i in range(_safe.size() - 1, -1, -1):
		if _safe_tick[i] <= _mishap - int(Tuning.SAFE_BACK / Tuning.STEP):
			return _safe[i]
	return _safe[0]


## Repart du dernier endroit sûr. Appelé tout seul après DEATH_TIME, ou plus tôt par l'interface.
func revive() -> void:
	if death_time < 0.0:
		return
	var s := _last_safe()
	place(s.x, s.z, Vector3(-sin(s.w), 0, -cos(s.w)))
	rescued.emit()


func _die(cause: String) -> void:
	if death_time >= 0.0:
		return
	if airborne:
		_finir_figure(false)
	if fall_timer <= 0.0:
		_mishap = _ticks
	death_time = 0.0
	death_impact = vel
	fall_timer = Tuning.FALL_TIME
	fall_age = 0.0
	fall_side = signf(edge) if absf(edge) > 0.05 else 1.0
	vel *= 0.35
	died.emit(cause)


## Neige meuble : 1 = plume, 0 = damée ou glace.
func softness() -> float:
	return smoothstep(0.45, 0.12, hardness) * smoothstep(0.02, 0.16, depth)


func _sink_goal(v: float) -> float:
	var plane := Tuning.PLANE_SPEED * (1.0 + wet * 0.7)
	var hold := 1.0 - smoothstep(0.10, 0.55, hardness)
	return depth * hold * Tuning.SINK * gear.enfonce / (1.0 + 0.9 * (v / plane) * (v / plane))


## Pente sous les skis, tremplin compris (sans sentir le vide au bout du tremplin).
func _surface(p: Vector3) -> Vector3:
	if water_kind != Wet.NONE or _deck > -INF:
		return Vector3.UP
	if parc:
		var pente := parc.normale(p)
		if pente != Vector3.ZERO:
			_on_ramp = 1.0
			return pente
	var n := station.normal_at(p.x, p.z)
	if _has_relief:   # le ski, long de 1,70 m, lisse les petites rides
		if _ticks % 3 == 0:
			var e := 0.85
			_tilt = Vector3(_relief(p.x - e, p.z) - _relief(p.x + e, p.z), 0, _relief(p.x, p.z - e) - _relief(p.x, p.z + e)) / (2.0 * e)
		n = (n / n.y + _tilt).normalized()
	if props == null or (_ticks % 2 == 1 and _on_ramp == 0.0):
		return n
	_on_ramp = _ramp(p.x, p.z)
	if _on_ramp > 0.0:
		_rampe = _ticks
	if _on_ramp > 0.0 and vel.length() > 0.5:
		var d := Vector3(vel.x, 0, vel.z).normalized()
		var rise := (_on_ramp - _ramp(p.x - d.x * 0.4, p.z - d.z * 0.4)) / 0.4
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
	elif parc and parc.rail(self, dt, c):
		butter.finir(self)
	elif mode == Mode.PEAUX and fall_timer <= 0.0:
		_climb(dt, c)
	elif mode == Mode.MARCHE and fall_timer <= 0.0:
		_walk(dt, c)
	else:
		_slide(dt, v, c)
	_on_rock(dt, v)
	if _jump(dt, c):
		return
	_mark(dt, v)
	var avant := pos
	pos += vel * dt
	if parc and fall_timer <= 0.0 and parc.saute(avant, self):
		_take_off(0.0)
		return
	var g := _support()
	if pos.y - g > (Tuning.WALK_STEP if mode == Mode.MARCHE else 0.22) and (v > 4.0 or mode == Mode.MARCHE):   # bout de tremplin, rebord franc
		_take_off(0.0)
	else:
		pos.y = g


## Les jambes encaissent les bosses. L'appui qui en sort commande l'accroche.
func _legs(dt: float, fall_away: float, v: float, c: Controls) -> void:
	var down := G * normal.y
	var rest := -0.24 * charge - 0.10 * c.tuck * float(mode == Mode.GLISSE) - 0.05 * absf(edge) - 0.06 * c.brake
	# Neige dure et vitesse : ça tape sous les pieds. Le motif dépend du lieu, pas du temps.
	var hard := smoothstep(0.58, 0.95, hardness) + 0.25 * smoothstep(20.0, 34.0, v) * (1.0 - softness())
	chatter = clampf(hard * v / 22.0, 0.0, 1.0)
	var buzz := chatter * Tuning.CHATTER * gear.vibre * (sin(pos.x * 2.9 + pos.z * 1.7) + sin(pos.z * 4.3 - pos.x * 1.3))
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
	var weight := maxf(load_, 0.3) * G
	# Prise de carre, plus lente dans la neige profonde ou lourde.
	var goal := signf(c.steer) * pow(absf(c.steer), Tuning.STEER_CURVE) * (1.0 - Tuning.TUCK_STEER * c.tuck * smoothstep(5.0, 9.0, v))
	edge = move_toward(edge, goal, Tuning.EDGE_RATE * gear.carre * (1.0 - 0.2 * soft - 0.2 * wet * soft) * dt)
	# Touche à fond gardée : la coupe devient dérapage, les skis passent en travers et freinent.
	_held = _held + dt if absf(c.steer) > 0.85 and absf(edge) > 0.7 else maxf(_held - dt * 4.0, 0.0)
	_held = minf(_held, Tuning.INSIST.y)
	var skid := smoothstep(Tuning.INSIST.x, Tuning.INSIST.y, _held) * smoothstep(3.0, 7.0, v)
	# Le ski tourne selon son rayon tant que la carre tient ; à basse vitesse on pivote.
	var bare := 1.0 - ice_snow if water_kind == Wet.ICE or water_kind == Wet.THIN else 0.0
	var slick := lerpf(1.0, Tuning.SLICK, bare)
	var hold := Tuning.by_hardness(Tuning.GRIP, hardness) * gear.accroche * slick * lerpf(1.0, Tuning.ROCK_GRIP, rock)
	var rate := edge * minf(v / (Tuning.RADIUS * gear.rayon), maxf(hold * Tuning.OVERTURN, Tuning.ICE_TURN) * G / maxf(v, 1.0))
	rate *= 1.0 + Tuning.SKID_TURN * skid
	rate += edge * Tuning.PIVOT * exp(-pow(v / Tuning.PIVOT_FADE, 2.0)) * (1.0 - 0.3 * soft)
	rate *= (1.0 + 0.35 * c.brake) * lerpf(1.25, 1.0, clampf(load_, 0.0, 1.0))
	turn = lerpf(turn, rate, minf(dt * 14.0, 1.0))
	yaw -= turn * dt
	if v > 1.0:
		var off := wrapf(atan2(-vel.x, -vel.z) - yaw, -PI, PI)
		yaw += _realigner(off, v, c) * Tuning.REALIGN * minf(v / 6.0, 1.0) * (1.0 - 0.6 * c.brake) * (1.0 - 0.65 * skid) * dt

	var f := forward()
	f = (f - normal * f.dot(normal)).normalized()
	var side := f.cross(normal)
	var pull := Vector3.DOWN * G + normal * G * normal.y  # part du poids dans la pente
	var slope_side := absf(pull.dot(side))
	var air := vel - wind
	pull -= air * air.length() * lerpf(Tuning.AIR_STAND, Tuning.AIR_TUCK, c.tuck * (1.0 - pushing) * (1.0 - 0.7 * absf(edge)))
	var vf := vel.dot(f)
	var vs := vel.dot(side)
	var along := pull.dot(f)
	var across := pull.dot(side)

	# Bâtons et pas de patineur : jamais bloqué sur un replat.
	# Plus on va vite, plus il faut que ce soit plat : dans la pente, avancer veut dire chercher la vitesse.
	var ends := Tuning.PUSH_BOARD if board else Tuning.PUSH_END.y - (0.0 if pushing > 0.0 else 0.8)
	var drop := lerpf(1.6, 0.45, smoothstep(4.0, 9.0, v)) + 0.15 * float(pushing > 0.0)
	# Lancé et sur la carre, on finit son virage avant de patiner.
	if v > 4.5 and not board and (absf(edge) > 0.4 or absf(vs) > 0.9):
		_trouble = 0.25
	_trouble = maxf(_trouble - dt, 0.0)
	pushing = move_toward(pushing, 1.0 if c.tuck > 0.1 and _trouble == 0.0 and v < ends and along < drop and fall_timer <= 0.0 else 0.0, dt * 5.0)
	if pushing > 0.0:
		var beat := Gait.skate_beat(push_phase)
		var power := minf(Tuning.PUSH_FORCE, Tuning.PUSH_POWER * gear.poussee * (1.0 - 2.5 * clampf(f.y, 0.0, 0.4)) / maxf(v, 1.0)) * (1.0 - smoothstep(Tuning.PUSH_END.x, Tuning.PUSH_END.y, v))
		if board:
			push_phase = fposmod(push_phase + dt * (0.62 + v * 0.03), 1.0)
			beat = 0.35 + maxf(sin(push_phase * TAU), 0.0) * 1.5
			power = maxf(Tuning.PUSH_BOARD - v, 0.0) * Tuning.PUSH
		# Vraie montée : en canard, lentement, la carre retient le poids.
		var steep := smoothstep(0.08, 0.14, f.y)
		along += pushing * c.tuck * beat * lerpf(power, maxf(Tuning.PUSH_STEEP - v, 0.0) * Tuning.PUSH, steep)
		if f.y < 0.55:   # au-delà, trop raide pour monter
			along += maxf(-pull.dot(f), 0.0) * pushing * smoothstep(0.0, 0.6, c.tuck) * (steep if not board else 1.0)

	vf += along * dt
	vs += across * dt
	# Frottements dans l'axe du ski.
	var rub := (lerpf(Tuning.by_hardness(Tuning.GLIDE, hardness), Tuning.SLICK_GLIDE, bare) + Tuning.WET_GLIDE * wet + Tuning.ROCK_GLIDE * rock * (1.0 - 0.8 * pushing)) * weight     # aux bâtons, on enjambe
	rub += Tuning.TURN_DRAG * absf(v * turn)
	rub += sink * (1.0 + 0.6 * wet) * (Tuning.POWDER_DRAG + Tuning.POWDER_DRAG_V2 * v * v)
	if v < 0.6 and c.tuck < 0.1 and absf(along) < 1.2:  # à l'arrêt, on tient sur ses carres
		rub += 1.4
	vf = move_toward(vf, 0.0, rub * dt)
	# Accroche latérale : franche en coupe, puis limitée quand le ski décroche.
	var loose := smoothstep(0.7, 3.2, absf(vs))
	var grip := lerpf(hold, Tuning.by_hardness(Tuning.SKID, hardness) * slick * lerpf(1.0, Tuning.ROCK_GRIP, rock), loose) * weight * (1.0 - 0.45 * c.brake)
	# En travers d'une pente raide, la carre taille une marche qui porte une part du poids.
	grip += slope_side * Tuning.by_hardness(Tuning.BENCH, hardness) * slick * clampf(load_, 0.0, 1.0) * (1.0 - rock)
	if board:
		grip *= 0.94
	vs = move_toward(vs, 0.0, minf(absf(vs) * Tuning.by_hardness(Tuning.BITE, hardness) + slope_side, grip) * dt)
	slip = absf(vs) + pushing * absf(sin(push_phase * TAU)) * smoothstep(1.0, 3.0, v)     # la carre qui pousse racle
	vel = f * vf + side * vs
	_au_bord = c.brake > 0.0 and not _levre().is_empty()
	if c.brake > 0.0 and not _au_bord:
		var stop := c.brake * (Tuning.by_hardness(Tuning.BRAKE, hardness) * lerpf(slick, 1.0, 0.3) * weight + 0.4 + sink * 3.0)
		vel = vel.move_toward(Vector3.ZERO, stop * dt)
		slip += c.brake * minf(v, 9.0) * 0.7


## Roche nue : elle secoue et déséquilibre ; une paroi ne se skie pas.
func _on_rock(dt: float, v: float) -> void:
	if rock < 0.05 or water_kind != Wet.NONE or (mode == Mode.MARCHE and fall_timer <= 0.0):
		_battered = 0.0
		return
	chatter = maxf(chatter, rock * clampf(v / 8.0, 0.0, 1.0))
	if fall_timer > 0.0:
		_battered += rock * maxf(v, Tuning.ROCK_STUCK if normal.y < Tuning.WALL_STAND else 0.0) * dt     # coincé en paroi : on n'y reste pas
		if _battered > Tuning.ROCK_DEATH:
			_die("Les rochers")
		return
	_battered = maxf(_battered - dt * 5.0, 0.0)
	balance -= rock * (Tuning.ROCK_UPSET * v + Tuning.WALL_UPSET * smoothstep(0.68, 0.58, normal.y)) * dt
	_wobble(0.0, "La roche nue")


## Eau libre : l'élan franchit un filet d'eau, sinon on y tombe et elle arrête le corps.
func _splash(dt: float, c: Controls) -> void:
	var v := vel.length()
	edge = move_toward(edge, c.steer, Tuning.EDGE_RATE * gear.carre * dt)
	turn = lerpf(turn, edge * 0.45, minf(dt * 8.0, 1.0))
	yaw -= turn * dt
	var stop := 0.5 + Tuning.SKIM_DRAG * v * v + (Tuning.DUNK_DRAG if rescue > 0.0 else 0.0)
	vel = vel.move_toward(Vector3(_flow.x, 0, _flow.y) * wade, stop * dt)
	slip = v * 0.4
	pushing = 0.0


## Peaux de phoque : on monte tranquillement, sans glisser en arrière. Trop raide, elles lâchent.
func _climb(dt: float, c: Controls) -> void:
	var f := forward()
	f = (f - normal * f.dot(normal)).normalized()
	var hold := smoothstep(Tuning.SKIN_HOLD.x, Tuning.SKIN_HOLD.y, normal.y) * (1.0 - 0.7 * rock)
	var want := c.tuck * (Tuning.SKIN_SPEED * gear.montee - clampf(f.y, 0.0, 0.7) * 4.5) * (1.0 - minf(sink, 0.4)) * lerpf(0.0 if f.y > 0.3 else 0.3, 1.0, hold) - c.brake * 1.2
	var vf := _trek(dt, f, want, Tuning.SKIN_HOLD.x, c.steer * 1.9)
	push_phase = fposmod(push_phase + absf(vf) * dt * 0.42, 1.0)


## À pied : marche, course (saut gardé), plus lent dans le raide et dans la neige profonde.
func _walk(dt: float, c: Controls) -> void:
	var f := forward()
	f = (f - normal * f.dot(normal)).normalized()
	var steep := 1.0 - 0.75 * smoothstep(0.08, 0.60, f.y) - 0.45 * smoothstep(0.25, 0.65, -f.y)
	var deep := 1.0 - 0.65 * smoothstep(0.08, 0.45, sink)
	var hold := smoothstep(Tuning.WALK_HOLD.x, Tuning.WALK_HOLD.y, normal.y)
	var want := c.tuck * (Tuning.WALK_RUN if c.jump_held else Tuning.WALK_SPEED) * steep * deep * lerpf(0.0 if f.y > 0.3 else 0.3, 1.0, hold) - c.brake * 0.9
	_trek(dt, f, want, Tuning.WALK_HOLD.x, c.steer * 2.4)


## Avance à pied ou sur les peaux, à la vitesse voulue ; trop raide, on glisse vers le bas.
func _trek(dt: float, f: Vector3, want: float, lets_go: float, pivot: float) -> float:
	var down := Vector3.DOWN + normal * normal.y
	var away := down.normalized() * (1.0 - smoothstep(lets_go - 0.06, lets_go + 0.04, normal.y))
	var slide := maxf(vel.dot(away), 0.0) if away.length() > 0.01 else 0.0
	var vf := move_toward(vel.dot(f) - slide * away.dot(f), want, dt * 9.0)
	slide = minf(slide + down.length() * G * 0.6 * dt, 12.0) if away.length() > 0.01 else 0.0
	edge = move_toward(edge, 0.0, dt * 3.0)
	turn = lerpf(turn, pivot, minf(dt * 6.0, 1.0))
	yaw -= turn * dt
	pushing = 0.0
	slip = slide
	vel = f * vf + away * slide
	return vf


func _jump(dt: float, c: Controls) -> bool:
	if mode != Mode.GLISSE or fall_timer > 0.0:
		charge = 0.0
		return false
	if _released:
		var kick := (Tuning.JUMP + charge * Tuning.JUMP_CHARGE + maxf(_leg_v, 0.0) * 0.5) * (1.0 - 0.25 * softness()) * gear.leger
		vel += (normal * 0.65 + Vector3.UP * 0.35) * kick
		_take_off(0.0, true)
		jumped.emit()
		return true
	charge = minf(charge + dt * Tuning.CHARGE_RATE, 1.0) if c.jump_held else 0.0
	return false


## Laisse la trace dans la neige, à intervalles réguliers.
func _mark(dt: float, v: float) -> void:
	_trace += v * dt
	if snow == null or water_kind != Wet.NONE or _on_ramp > 0.0 or _deck > -INF or rock > 0.6:
		return
	if fall_timer <= 0.0 and gait.kind != Gait.Kind.STAND:      # chaque ski ou chaussure marque pour lui (_stride)
		return
	if _trace < 0.3:
		return
	_trace = 0.0
	if fall_timer > Tuning.RISE_TIME:   # le corps creuse une large marque
		snow.carve(pos, Vector3(vel.z, 0, -vel.x).normalized(), 0.0, minf(0.10 + depth * 0.6, 0.45), true)
		return
	var a := yaw - butter.tour - braking * 1.1 * signf(edge if absf(edge) > 0.05 else fall_side)
	snow.carve(butter.contact(self), Vector3(cos(a), 0, -sin(a)), edge, maxf(sink, 0.012 + 0.03 * absf(edge) * (1.0 - smoothstep(0.6, 0.95, hardness))), board)


## Avance les pieds, puis dessine leurs contacts : traits de ski, empreintes, trous de bâton.
func _stride(dt: float) -> void:
	var what := Gait.Kind.STAND
	if not airborne and fall_timer <= 0.0 and engin == null:
		if mode == Mode.MARCHE:
			what = Gait.Kind.WALK
		elif mode == Mode.GLISSE and pushing > 0.3 and not board:
			what = Gait.Kind.SKATE
	gait.advance(dt, pos, yaw, vel.dot(forward()), normal, what)
	if what != Gait.Kind.STAND:
		push_phase = gait.phase
	var bare := snow == null or water_kind != Wet.NONE or _on_ramp > 0.0 or _deck > -INF or rock > 0.6
	for m: Array in gait.marks:
		if not bare:
			snow.gait_mark(m, sink, hardness)
	gait.marks.clear()


# ---------------------------------------------------------------- en l'air

## Sens dans lequel les skis reviennent vers la course : en avant, ou talons devant si l'on glisse en arrière.
func _realigner(off: float, v: float, c: Controls) -> float:
	if arriere:
		if absf(off) < PI * 0.4:
			arriere = false
		elif v < 2.5 or _held > 1.1 or c.tuck > 0.5 and v < Tuning.PUSH_END.x:
			arriere = false      # presque arrêté, virage insistant ou poussée : on se retourne
			_demi = true
	if _demi and absf(off) < PI * 0.5:
		_demi = false
	if _demi:
		return signf(-edge if absf(edge) > 0.3 else off) * maxf(absf(sin(off)), 0.8)
	return -sin(off) if arriere else sin(off)


## Vrai juste après une rampe : modules du parc, tremplins et chantiers.
func sur_tremplin() -> bool:
	return _ticks - _rampe <= 30 or not _levre().is_empty()


func _levre() -> Dictionary:
	var parc: Variant = get("parc")
	return parc.levre(pos) if parc and parc.has_method("levre") else {}


func _take_off(up: float, saute := false) -> void:
	if not saute and charge > 0.15 and sur_tremplin():      # touche saut gardée jusqu'au bout : on s'élance quand même
		up += (Tuning.JUMP + charge * Tuning.JUMP_CHARGE) * 0.8 * gear.leger
		saute = true
		jumped.emit()
	vel += normal * up
	airborne = true
	air_time = 0.0
	spin = 0.0
	charge = 0.0
	load_ = 0.0
	slip = 0.0
	chatter = 0.0
	pushing = 0.0
	arriere = false
	_demi = false
	pos.y += 0.02
	if saute:
		_saut = _ticks
	figure_air.partir(self, _ticks - _saut < 40)      # la lèvre peut retoucher les skis juste après le saut
	butter.envol(self, saute)


func _air(dt: float, c: Controls) -> void:
	air_time += dt
	vel.y -= G * dt
	var air := vel - wind
	vel -= air * air.length() * lerpf(Tuning.AIR_STAND, Tuning.AIR_TUCK, c.tuck) * dt
	figure_air.tick(self, dt, c)
	# Pendant une figure le cap ne bouge plus : seul le corps tourne.
	var cap := c.steer * gear.leger * (Tuning.AIR_DRIFT if figure_air.actif else Tuning.AIR_SPIN)
	turn = lerpf(turn, 0.0 if figure_air.pris() else cap, minf(dt * 5.0, 1.0))
	edge = move_toward(edge, 0.0, dt * 2.5)
	yaw -= turn * dt
	spin += turn * dt
	leg = lerpf(leg, -0.16, minf(dt * 5.0, 1.0))   # genoux ramenés, prêts à encaisser
	_leg_v = 0.0
	pos += vel * dt
	var g := _support()
	if pos.y <= g:
		pos.y = g
		butter.avant_sol(self)
		_land()
		butter.apres_sol(self)


func _land() -> void:
	normal = _surface(pos)
	airborne = false
	var penche := figure_air.penche()
	var tour := figure_air.arrivee()
	var haut := Basis(Vector3.UP, tour) * figure_air.corps_q.y      # penché vers où, vu des skis
	yaw = wrapf(yaw - tour, -PI, PI)
	_before_yaw = yaw
	var impact := maxf(-vel.dot(normal), 0.0)
	vel += normal * impact
	# Une pente raide ou de la neige profonde adoucit la réception.
	var felt := impact * (1.0 - 0.40 * softness() * clampf(depth * 2.0, 0.0, 1.0))
	leg = minf(leg, 0.0)
	_sink_v = felt * 0.35
	var flat := Vector2(vel.x, vel.z)
	var off := 0.0
	if flat.length() > 2.5:
		off = absf(wrapf(yaw - atan2(-vel.x, -vel.z), -PI, PI))
		arriere = off > PI * 0.5 and mode == Mode.GLISSE
		if off > PI * 0.5:     # réception en arrière : les skis reviendront dans l'axe
			off = PI - off
		if flat.length() < 5.0:
			off = 0.0
	turn *= 0.3
	# Bien droit sur ses skis, on encaisse un choc bien plus fort que penché ou de travers.
	var rate := maxf(penche / Tuning.FIG_PENCHE, off / Tuning.FALL_ANGLE)
	var droit := 1.0 - smoothstep(0.5, 1.05, rate)
	_leg_v = -minf(felt, lerpf(felt, Tuning.LEG_LANDING, droit)) * 0.8
	if felt > Tuning.DEATH_LANDING and water_kind != Wet.OPEN:
		_die("Une chute de trop haut")
	elif fall_timer <= 0.0:
		if felt > lerpf(Tuning.FALL_LANDING, Tuning.FALL_LANDING_DROIT, droit) * gear.choc:
			_crash("Réception trop rude")
		elif penche > Tuning.FIG_PENCHE:
			_crash("Réception ratée")
		elif off > Tuning.FALL_ANGLE:
			_crash("Réception de travers")
		else:
			# Un petit écart se rattrape en fléchissant, un plus grand avec une main à la neige.
			recu = Vector2(haut.x, haut.z)
			recu_age = 0.0
			recu_main = smoothstep(0.0, 0.2, rate - Tuning.FIG_MAIN / Tuning.FIG_PENCHE)
			vel *= 1.0 - 0.3 * maxf(rate - 0.3, 0.0)
			_wobble(maxf(felt - Tuning.HARD_LANDING * gear.choc, 0.0) * lerpf(0.16, 0.05, droit) + maxf(rate - Tuning.FIG_PROPRE / Tuning.FIG_PENCHE, 0.0) * 0.8)
	if water and water_kind != Wet.NONE:
		water.call("touch", pos, vel, 1.0 + impact / 3.0)
	landed.emit(impact, air_time, spin + tour)
	spin = 0.0
	var net := 1.0 - 0.7 * maxf(penche - 0.10, 0.0) / Tuning.FIG_PENCHE - 0.5 * maxf(off - 0.10, 0.0) / Tuning.FALL_ANGLE - 0.05 * maxf(felt - 5.0, 0.0)
	_finir_figure(fall_timer <= 0.0, clampf(net, 0.05, 1.0))


## Annonce la figure, une seule fois par saut, et rend le corps à la glisse.
func _finir_figure(reussie: bool, proprete := 0.0) -> void:
	var a := figure_air
	var f := a.bilan(self, reussie, proprete) if a.actif and air_time >= 0.35 else {}
	if airborne:      # chute en plein vol
		yaw = wrapf(yaw - a.vrille, -PI, PI)
		_before_yaw = yaw
	a.reset()
	if f:
		figure.emit(f)


# ---------------------------------------------------------------- chocs et chutes

func _wobble(amount: float, reason := "Perte d'équilibre") -> void:
	balance -= amount
	if balance <= 0.0:
		_crash(reason)


func _crash(reason: String, before := Vector3.INF) -> void:
	if fall_timer > 0.0:
		return
	if airborne:
		_finir_figure(false)
	butter.finir(self, false)
	arriere = false
	_mishap = _ticks
	fall_impact = vel if before == Vector3.INF else before
	fall_timer = Tuning.FALL_TIME
	fall_age = 0.0
	fall_side = signf(edge) if absf(edge) > 0.05 else (1.0 if _ticks % 2 == 0 else -1.0)
	balance = 1.0
	vel *= 0.75
	crashed.emit(reason)


## Pendant la chute : le corps freine, puis on se relève dès que la vitesse retombe.
func _fall(dt: float) -> Controls:
	fall_age += dt
	var wall := rock > 0.5 and normal.y < Tuning.WALL_STAND and not airborne and water_kind == Wet.NONE
	if wall:      # personne ne se relève dans une paroi : on dévale jusqu'au pied
		fall_timer = maxf(fall_timer, Tuning.RISE_TIME + 0.1)
	elif fall_timer > Tuning.RISE_TIME or vel.length() < 4.0 or fall_age > 4.0:
		fall_timer -= dt
	if not airborne and fall_timer > Tuning.RISE_TIME * 0.5:
		vel = vel.move_toward(Vector3.ZERO, (Tuning.FALL_SLIDE * (1.0 - 0.75 * rock) * maxf(load_, 0.5 - 0.3 * rock) * G + 0.02 * vel.length_squared()) * dt)
	var c := Controls.new()
	c.brake = 0.8 if fall_timer <= Tuning.RISE_TIME else 0.0
	return c


## Volumes durs, au sol comme en l'air. Le trajet du pas est suivi tous les 20 cm : à grande vitesse
## on s'arrête sur la face touchée, jamais derrière.
func _hit_solids(from: Vector3) -> void:
	if solids == null or solids.count == 0:
		return
	var tall := HEIGHT if fall_timer <= 0.0 else 0.7
	var wide := RADIUS if mode != Mode.MARCHE else Tuning.WALK_RADIUS
	var to := pos
	var n := clampi(ceili(Vector2(to.x - from.x, to.z - from.z).length() / 0.2), 1, 12)
	for i in range(1, n + 1):
		var q := from.lerp(to, float(i) / n)
		var hit := solids.touch(q, wide, tall)
		if hit == null:
			continue
		if hit.solid.qui and _renverse(hit):
			return
		pos = q
		for again in 3:       # un angle entre deux volumes repousse deux fois
			_bump(hit.normal, hit.push.length(), hit.solid.label)
			hit = solids.touch(pos, wide, tall)
			if hit == null:
				return
		if solids.touch(from, wide, tall) == null:   # coincé : on ne passe pas
			pos = from
			vel = Vector3(0, minf(vel.y, 0.0), 0)
		return


## On rentre dans quelqu'un : assez vite, il tombe et l'on continue en perdant de l'élan. Vrai s'il ne barre plus la route.
func _renverse(hit: Solids.Hit) -> bool:
	if engin is Motoneige or engin is Logan:
		return engin.renverser(self, hit)
	var autre: Pnj = hit.solid.qui
	if autre.en_course and mode != Mode.MARCHE and fall_timer <= 0.0 and autre.s.fall_timer <= 0.0:
		var fort := -(vel - autre.s.vel).dot(hit.normal)      # entre coureurs, seul l'écart de vitesse compte
		if fort < Tuning.HIT_FALL or vel.dot(hit.normal) > 0.0:      # percuté par-derrière, il est poussé, pas renversé
			fort = minf(fort, Tuning.HIT_FALL)
			pos += hit.normal * hit.push.length() * 0.6
			vel += hit.normal * maxf(fort, 0.0) * 0.6
			autre.epaule(-hit.normal, hit.push.length() * 0.45, maxf(fort, 0.0))
			_wobble(maxf(fort, 0.0) * 0.03)
			return true
	var into := -vel.dot(hit.normal)
	if mode == Mode.MARCHE or into < Tuning.HIT_PERSON or fall_timer > 0.0 or not hit.solid.qui.renverser(vel, 0.6, 0.06):
		return false
	var before := vel
	vel += hit.normal * into * 0.55
	if into > Tuning.HIT_FALL:
		_crash(hit.solid.label, before)
	else:
		_wobble(into * 0.10)
	return true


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


func _bump(n: Vector3, much: float, reason: String) -> void:
	if engin is Motoneige or engin is Logan:
		engin.choc(self, n, much, reason)
		return
	pos += n * (much + 0.02)
	pos.y = ground(pos.x, pos.z) if not airborne and _deck == -INF else maxf(pos.y, ground(pos.x, pos.z))
	var into := -vel.dot(n)
	var before := vel
	if into > Tuning.HIT_DEATH and not reason in SOUPLES:
		_die(reason)
		into *= 0.35
	if mode == Mode.MARCHE and into <= Tuning.HIT_FALL:      # à pied on s'appuie au mur et on le longe
		vel += n * maxf(into, 0.0)
		return
	if into > 0.0:
		vel += n * into * 1.15
		if into > Tuning.HIT_FALL * (1.6 if reason in SOUPLES else 1.0):      # une barrière plie : en biais, on la longe
			vel *= 0.5
			_crash(reason, before)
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


## Bord du monde : le vent se lève de face, freine et ramène le cap vers le domaine.
func _edges(dt: float, c: Controls) -> void:
	var gap := station.half - Vector2(absf(pos.x), absf(pos.z))
	edge_near = smoothstep(EDGE_FADE.x, EDGE_FADE.y, minf(gap.x, gap.y))
	at_edge = edge_near > 0.8
	if edge_near <= 0.0:
		return
	if engin is Logan and minf(gap.x, gap.y) >= EDGE_STOP:      # la route longe le bord : le vent ne pousse pas une voiture
		return
	var home := Vector3(-signf(pos.x) * smoothstep(EDGE_FADE.x, EDGE_FADE.y, gap.x), 0, -signf(pos.z) * smoothstep(EDGE_FADE.x, EDGE_FADE.y, gap.y)).normalized()
	var out := -vel.dot(home)
	if out > 0.0:         # seul ce qui sort est freiné : une piste qui longe le bord reste libre
		vel += home * minf(edge_near * edge_near * (4.0 + out * 0.9) * dt, out)
	vel += home * 9.0 * pow(edge_near, 4.0) * dt
	if not airborne and absf(c.steer) < 0.3 and forward().dot(home) < 0.2:
		yaw += clampf(wrapf(atan2(-home.x, -home.z) - yaw, -PI, PI), -1.0, 1.0) * edge_near * 0.9 * dt
	if minf(gap.x, gap.y) < EDGE_STOP:
		pos.x = clampf(pos.x, -station.half.x + EDGE_STOP, station.half.x - EDGE_STOP)
		pos.z = clampf(pos.z, -station.half.y + EDGE_STOP, station.half.y - EDGE_STOP)
		pos.y = ground(pos.x, pos.z) if not airborne else maxf(pos.y, ground(pos.x, pos.z))
