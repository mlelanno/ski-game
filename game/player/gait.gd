class_name Gait
extends RefCounted
## Allure d'un corps debout : pas de patineur, marche, course, arrêt. Un pied ou un ski posé reste où il est
## dans la neige (le ski n'avance que dans son axe) ; c'est le corps qui passe au-dessus.
## Ne connaît ni la touche ni le joueur. Pour un passant ou un autre skieur :
##   var g := Gait.new()
##   g.advance(dt, position, cap, vitesse, normale, Gait.Kind.WALK)     à chaque image
##   modele.pose_gait(g, dt)
## `feet[i].at` est la position réelle dans le monde ; `marks` reçoit les contacts à dessiner dans la neige.

enum Kind { STAND, SKATE, WALK }
enum Mark { STEP, SKI, LIFT, POLE }

const CONTACT := 0.56          ## part du cycle où un ski de patineur est posé
const POLES := 0.27            ## moment du cycle où les deux bâtons piquent
const JAMBE := 0.62            ## un pied ne s'écarte pas plus du corps (m)
const HIP := 0.09              ## demi-largeur du bassin (m)

class Foot:
	var at := Vector3.ZERO     ## milieu du ski ou de la chaussure, au sol, dans le monde
	var heading := 0.0         ## cap dans le monde
	var down := true
	var part := 0.0            ## avancement de l'appui, ou du retour en l'air, 0..1
	var lift := 0.0
	var edge := 0.0            ## prise de carre intérieure (rad)
	var heel := 0.0            ## > 0 talon levé, < 0 pointe levée (rad)
	var pose := Vector3.ZERO   ## la même position, vue du corps
	var turn := 0.0            ## le même cap, vu du corps
	var seen := Vector3.ZERO   ## pose lissée entre deux pas de calcul
	var seen_turn := 0.0
	var _was := Vector3.ZERO
	var _was_turn := 0.0
	var _from := Vector3.ZERO
	var _from_turn := 0.0

var kind := Kind.STAND
var phase := 0.0               ## 0 : le pied gauche se pose ; 0,5 : le droit
var speed := 0.0
var place := Vector3.ZERO
var yaw := 0.0
var normal := Vector3.UP
var feet: Array[Foot] = [Foot.new(), Foot.new()]
var sway := 0.0                ## bassin vers le pied d'appui (m, > 0 à droite)
var pull := 0.0                ## traction sur les bâtons, 0..1
var reach := 0.0               ## bras : 0 devant, 1 derrière les hanches
var tips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   ## pointes plantées, dans le monde
var planted := false
var marks: Array = []          ## [Mark, pied, position, cap, carre] ; à vider par celui qui les lit
var _frame := Basis.IDENTITY
var _fresh := true
var _neuf := true


# ---------------------------------------------------------------- repères de la discipline

## Cycles par seconde : la longueur du pas grandit d'abord, puis la cadence près du maximum.
static func skate_rate(v: float) -> float:
	return lerpf(0.78, 0.86, smoothstep(0.0, 4.5, v)) + 0.34 * smoothstep(5.0, 9.5, v)


## Écart parcouru vers l'extérieur par un ski pendant son appui (m).
static func skate_reach(v: float) -> float:
	return lerpf(0.44, 0.58, smoothstep(2.0, 6.0, v))


## Ouverture d'un ski : large au départ, étroite à pleine vitesse, pour que le pied suive vraiment son ski.
static func skate_angle(v: float) -> float:
	return minf(atan(skate_reach(v) * skate_rate(v) / (maxf(v, 0.3) * CONTACT)), 0.48)


## Force de la poussée au fil du cycle, de moyenne 1 : jambe en fin d'appui, puis bâtons.
static func skate_beat(p: float) -> float:
	return 0.4 + 0.942 * absf(sin((p + 0.02) * TAU))


## Longueur de deux pas à pied (m), et part du cycle où le pied est posé.
static func stride(v: float) -> float:
	return 0.6 + 0.38 * v


static func stance(v: float) -> float:
	return lerpf(0.62, 0.38, smoothstep(2.0, 3.6, v))


# ---------------------------------------------------------------- avance

## `v` : vitesse vers l'avant, négative à reculons. Au premier appel ou après un saut de place, le corps se pose.
func advance(dt: float, at: Vector3, heading: float, v: float, up := Vector3.UP, what := Kind.WALK) -> void:
	if _fresh or at.distance_squared_to(place) > 4.0:
		phase = 0.0 if what != Kind.SKATE else 0.08
		_settle(at, heading, up, what)
	if what != kind:
		_change(what)
	var pas := at - place
	pas -= Vector3(-sin(heading), 0, -cos(heading)) * pas.dot(Vector3(-sin(heading), 0, -cos(heading)))
	var pivot := wrapf(heading - yaw, -PI, PI) if not _neuf else 0.0
	_neuf = false
	place = at
	yaw = heading
	normal = up
	speed = absf(v)
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	f = (f - up * f.dot(up)).normalized()
	_frame = Basis(f.cross(up), up, -f)
	for foot in feet:
		foot._was = foot.pose
		foot._was_turn = foot.turn
	match kind:
		Kind.SKATE: _skate(dt, v, Vector3(pas.x, 0, pas.z), pivot)
		Kind.WALK: _walk(dt, v)
		_: _stand(dt)
	view(1.0)


## Position affichée entre les deux derniers pas de calcul.
func view(a: float) -> void:
	for foot in feet:
		foot.seen = foot._was.lerp(foot.pose, a)
		foot.seen_turn = lerp_angle(foot._was_turn, foot.turn, a)


## Point du monde vu du corps, et l'inverse.
func local(p: Vector3) -> Vector3:
	return _frame.inverse() * (p - place)


func world(p: Vector3) -> Vector3:
	return place + _frame * p


func _settle(at: Vector3, heading: float, up: Vector3, what: Kind) -> void:
	place = at
	yaw = heading
	normal = up
	kind = what
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	f = (f - up * f.dot(up)).normalized()
	_frame = Basis(f.cross(up), up, -f)
	planted = false
	pull = 0.0
	sway = 0.0
	for i in 2:
		var foot := feet[i]
		foot.down = true
		foot.lift = 0.0
		foot.edge = 0.0
		foot.heel = 0.0
		foot.part = 0.3
		foot.pose = Vector3(-0.125 if i == 0 else 0.125, 0, 0)
		foot.turn = 0.0
		if _fresh or foot._was.distance_squared_to(foot.pose) > 1.0:
			foot._was = foot.pose
			foot._was_turn = 0.0
		foot.at = world(foot.pose)
		foot.heading = yaw
	_fresh = false


## Les deux pieds reviennent côte à côte sous le corps, sans saut.
func _stand(dt: float) -> void:
	var a := 1.0 - exp(-6.0 * dt)
	for i in 2:
		var foot := feet[i]
		foot.down = true
		foot.part = 0.3
		foot.lift = lerpf(foot.lift, 0.0, a)
		foot.edge = lerpf(foot.edge, 0.0, a)
		foot.heel = lerpf(foot.heel, 0.0, a)
		foot.pose = foot.pose.lerp(Vector3(-0.125 if i == 0 else 0.125, 0, 0), a)
		foot.turn = lerp_angle(foot.turn, 0.0, a)
		foot.at = world(foot.pose)
		foot.heading = yaw + foot.turn
	sway = lerpf(sway, 0.0, a)


func _change(what: Kind) -> void:
	for i in 2:
		if kind == Kind.SKATE and feet[i].down:
			marks.append([Mark.LIFT, i, feet[i].at, feet[i].heading, 0.0])
	kind = what
	planted = false
	pull = 0.0
	if what == Kind.SKATE:      # le ski gauche porte déjà, le droit se lève
		phase = 0.08


## `derive` : glissement de côté du corps pendant ce pas ; `pivot` : changement de cap. Le ski posé les suit,
## sinon la jambe s'étire et les skis se croisent en sortie de virage.
func _skate(dt: float, v: float, derive: Vector3, pivot: float) -> void:
	phase = fposmod(phase + skate_rate(speed) * dt, 1.0)
	var quick := smoothstep(1.5, 5.5, speed)
	var open := skate_angle(speed)
	for i in 2:
		var foot := feet[i]
		var k := -1.0 if i == 0 else 1.0
		var p := fposmod(phase + 0.5 * i, 1.0)
		# Le ski se pose presque sous le corps, un peu en avant ; au départ plus écarté, sinon les talons se croisent.
		var land := Vector3(k * lerpf(0.15, 0.0, quick), 0, -0.13)
		if p < CONTACT:
			if not foot.down:
				foot.down = true
				foot.at = world(land)
				foot.heading = yaw - k * open
			foot.part = p / CONTACT
			foot.lift = 0.0
			foot.edge = -0.05 * smoothstep(0.25, 0.0, foot.part) + 0.42 * smoothstep(0.35, 1.0, foot.part)
			# Il n'avance que dans son axe, un peu moins vite que le corps à la poussée.
			var axis := Vector3(-sin(foot.heading), 0, -cos(foot.heading))
			var gap := cos(wrapf(foot.heading - yaw, -PI, PI))
			foot.at += axis * (v / maxf(gap, 0.6) - 0.26 * skate_rate(speed) / CONTACT * minf(speed, 1.0)) * dt
			foot.at = place + (foot.at + derive - place).rotated(Vector3.UP, pivot)
			foot.heading += pivot
			foot.pose = local(foot.at)
			foot.pose = Vector3(clampf(foot.pose.x, -JAMBE, JAMBE), 0.0, clampf(foot.pose.z, -JAMBE, JAMBE))
			foot.at = world(foot.pose)
			foot.heading = lerp_angle(foot.heading, yaw - k * open, minf(dt * lerpf(5.0, 1.0, smoothstep(0.0, 0.7, foot.part)), 1.0))
			foot.turn = wrapf(foot.heading - yaw, -PI, PI)
			marks.append([Mark.SKI, i, foot.at, foot.heading, smoothstep(0.35, 1.0, foot.part)])
		else:
			if foot.down:
				foot.down = false
				foot._from = foot.pose
				foot._from_turn = foot.turn
				marks.append([Mark.LIFT, i, foot.at, foot.heading, 0.0])
			var q := (p - CONTACT) / (1.0 - CONTACT)
			var e := smoothstep(0.0, 1.0, q)
			foot.part = q
			foot.lift = 0.13 * sin(q * PI)
			foot.edge = 0.42 * (1.0 - smoothstep(0.0, 0.5, q)) - 0.05 * e
			foot.pose = foot._from.lerp(land, e) + Vector3(0, 0, 0.06 * sin(q * PI))
			foot.turn = lerp_angle(foot._from_turn, -k * open, e) * (1.0 - 0.45 * sin(q * PI))
			foot.at = world(foot.pose)
			foot.heading = yaw + foot.turn
	# Le bassin passe au-dessus du ski qui glisse, puis part vers l'autre pendant la poussée.
	sway = -lerpf(0.12, 0.19, quick) * sin((phase + 0.02) * TAU)
	_poles(dt)


## Double poussée une fois par cycle : les pointes restent plantées, les mains passent.
func _poles(dt: float) -> void:
	var rate := skate_rate(speed)
	var hold := minf(0.42, 1.55 / maxf(speed, 1.0)) * rate
	var p := fposmod(phase - POLES, 1.0)
	var far := lerpf(0.3, 1.0, smoothstep(1.0, 5.0, speed))      # lentement, la pointe reste près de la main
	if p < hold:
		if not planted:
			planted = true
			for i in 2:
				tips[i] = world(Vector3(-0.36 if i == 0 else 0.36, 0, -0.08))
				marks.append([Mark.POLE, i, tips[i], yaw, 0.0])
		for i in 2:      # le corps vire ou dérape : la pointe suit, elle ne passe pas sous les skis
			var vu := local(tips[i])
			var k := -1.0 if i == 0 else 1.0
			tips[i] = world(Vector3(k * clampf(vu.x * k, 0.24, 0.60), vu.y, vu.z))
		var q := p / hold
		reach = smoothstep(0.0, 1.0, q) * far
		pull = sin(q * PI)
	else:
		planted = false
		pull = move_toward(pull, 0.0, dt * 6.0)
		reach = far * (1.0 - smoothstep(0.12, 0.92, (p - hold) / (1.0 - hold)))


func _walk(dt: float, v: float) -> void:
	var run := smoothstep(2.0, 3.6, speed)
	var on := stance(speed)
	var far := stride(speed) * on * 0.5 * smoothstep(0.03, 0.5, speed) * signf(v)
	var rate := speed / stride(speed)
	for i in 2:      # arrêté ou pivotant : de petits pas ramènent les pieds sous le corps
		var home := Vector3(-0.105 if i == 0 else 0.105, 0, 0)
		var off := local(feet[i].at) - home
		if not feet[i].down or Vector2(off.x, off.z).length() > 0.07 + far * 1.6 or absf(wrapf(feet[i].heading - yaw, -PI, PI)) > 0.45:
			rate = maxf(rate, 0.95)
	phase = fposmod(phase + rate * dt, 1.0)
	for i in 2:
		var foot := feet[i]
		var k := -1.0 if i == 0 else 1.0
		var p := fposmod(phase + 0.5 * i, 1.0)
		var land := Vector3(k * lerpf(0.105, 0.075, run), 0, -far)
		if p < on:
			if not foot.down:
				foot.down = true
				foot.at = world(land)
				foot.heading = yaw - k * 0.10
				marks.append([Mark.STEP, i, foot.at, foot.heading, 0.0])
			var q := p / on
			foot.part = q
			foot.lift = 0.0
			foot.heel = (0.62 * smoothstep(0.58, 1.0, q) - 0.26 * smoothstep(0.20, 0.0, q)) * smoothstep(0.1, 0.8, speed)
			foot.pose = local(foot.at)
			foot.turn = wrapf(foot.heading - yaw, -PI, PI)
		else:
			if foot.down:
				foot.down = false
				foot._from = foot.pose
				foot._from_turn = foot.turn
				foot.part = foot.heel
			var q := (p - on) / (1.0 - on)
			var amp := smoothstep(0.1, 0.8, speed)
			foot.lift = sin(q * PI) * lerpf(lerpf(0.05, 0.075, amp), 0.17, run)
			foot.heel = lerpf(0.62, -0.26, smoothstep(0.10, 0.95, q)) * amp + run * 0.75 * sin(minf(q * 1.6, 1.0) * PI)
			foot.pose = foot._from.lerp(land, smoothstep(0.0, 1.0, q))
			foot.turn = lerp_angle(foot._from_turn, -k * 0.10, smoothstep(0.0, 1.0, q))
			foot.at = world(foot.pose)
			foot.heading = yaw + foot.turn
	sway = -0.026 * sin((phase - 0.05) * TAU) * smoothstep(0.1, 1.0, speed)
	pull = 0.0
	reach = 0.0
