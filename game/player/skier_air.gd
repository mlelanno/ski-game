class_name SkierAir
extends RefCounted
## Le corps en l'air. L'impulsion à la lèvre donne un moment cinétique ; en vol il ne change plus.
## Groupé, le corps a moins d'inertie et tourne plus vite ; ouvert, il ralentit sans s'arrêter.
## Une vrille et un salto ensemble font un seul moment penché : le corps tourne autour de cet axe.
## Tout est dans le repère du cap (Skier.yaw), qui ne bouge pas pendant une figure : la caméra peut le suivre.
## Réglages : tuning.gd, « figures ».

const NOMS := ["tuck", "brake", "steer"]

var corps_q := Basis.IDENTITY     ## orientation du corps par rapport au cap
var moment := Vector3.ZERO        ## moment cinétique (kg·m²/s)
var vitesse := Vector3.ZERO       ## vitesse de rotation (rad/s)
var groupe := 0.0                 ## 1 = genoux à la poitrine, 0 = ouvert, un peu moins = étiré
var serre := 0.0                  ## 1 = bras près du corps, 0 = bras écartés
var flip := 0.0                   ## salto compté (rad, + en arrière)
var vrille := 0.0                 ## vrille comptée (rad, + à droite)
var grab := ""                    ## "a", "b" ou rien
var reste := 0.0                  ## secondes avant le sol, estimées
var sol := Vector3.UP             ## pente là où l'on va se poser
var vrai := false                 ## saut voulu (Espace) ou franc (tremplin, falaise)
var actif := false                ## une figure est à annoncer
var tourne := false               ## le joueur a lancé une rotation
var tremplin := false
var garde_vitesse := false        ## en course chronométrée, W tenu garde la recherche de vitesse
var numero := 0                   ## change à chaque envol
var pique := 0.0                  ## appui demandé à la réception d'un petit saut : 1 spatules, -1 talons (skier_butter.gd)
var sorti := false                ## ce saut part d'un butter
var tour_pose := 0.0              ## vrille au moment où le butter la reprend
var lance := Vector2.ZERO         ## part de l'élan déjà donnée : salto (+ arrière), vrille (+ droite)

var _tenu := {"tuck": true, "brake": true, "steer": true}      ## touche pas encore relâchée depuis l'envol
var _cote := false
var _voulu := false
var _de := 0.0                    ## vrille déjà faite avant l'envol, en butter
var _depart := Vector3.ZERO
var _haut := 0.0
var _grabs := {"a": 0.0, "b": 0.0}
var _plein := Vector2.ZERO        ## moment d'un élan complet : salto, vrille
var _refus := false               ## saut trop court pour le salto demandé : il faut relâcher
var _tard := Vector2.ONE          ## élan maximal, plus faible s'il n'est pas pris à la lèvre
var _but := Vector3.ZERO          ## moment demandé ; le corps met un instant à le prendre
var _moment_v := Vector3.ZERO
var _groupe_v := 0.0
var _serre_v := 0.0
var _avant := Quaternion.IDENTITY
var _vu := Quaternion.IDENTITY


func reset() -> void:
	corps_q = Basis.IDENTITY
	moment = Vector3.ZERO
	vitesse = Vector3.ZERO
	groupe = 0.0
	serre = 0.0
	flip = 0.0
	vrille = 0.0
	grab = ""
	tourne = false
	actif = false
	vrai = false
	pique = 0.0
	sorti = false
	_voulu = false
	_de = 0.0
	lance = Vector2.ZERO
	_refus = false
	_tard = Vector2.ONE
	_but = Vector3.ZERO
	_moment_v = Vector3.ZERO
	_groupe_v = 0.0
	_serre_v = 0.0
	_avant = Quaternion.IDENTITY
	_vu = Quaternion.IDENTITY


## La direction sert-elle à la figure ? Sinon elle oriente un peu les skis.
func pris() -> bool:
	return actif and (vrai or tourne or _cote)


## Orientation du corps par rapport au cap du skieur, lissée entre deux pas de calcul.
func corps() -> Basis:
	return Basis(_vu)


## Orientation après `salto` et `tour` (rad) d'un mouvement libre : la colonne décrit un cône autour d'un axe fixe.
static func rotation(salto: float, tour: float, desaxe: bool) -> Basis:
	var axe := Vector3.RIGHT
	if desaxe:
		axe = Vector3(cos(Tuning.FIG_AXE), -signf(salto) * signf(tour) * sin(Tuning.FIG_AXE), 0.0)
	return Basis(axe, salto) * Basis(Vector3.UP, -tour)


func noter() -> void:
	_avant = corps_q.get_rotation_quaternion()


func voir(a: float) -> void:
	_vu = _avant.slerp(corps_q.get_rotation_quaternion(), a)


# ---------------------------------------------------------------- envol

func partir(s: Skier, saute: bool) -> void:
	reset()
	numero += 1
	_depart = s.pos
	_haut = 0.0
	_grabs = {"a": 0.0, "b": 0.0}
	for n: String in NOMS:
		_tenu[n] = true
	if s.mode != Skier.Mode.GLISSE or s.engin or s.fall_timer > 0.0:
		return
	actif = true
	reste = _prevoir(s)
	tremplin = s.sur_tremplin()
	_voulu = saute
	vrai = saute or tremplin and reste > 0.4 or reste > Tuning.FIG_FRANC
	# Plus la rampe et la détente poussent vers le haut, plus l'élan est fort.
	var k := clampf(s.vel.y / 6.0, 0.0, 1.0)
	_plein = Vector2(lerpf(Tuning.FIG_SALTO.x, Tuning.FIG_SALTO.y, k) * Tuning.FIG_INERTIE.y,
			lerpf(Tuning.FIG_TOUR.x, Tuning.FIG_TOUR.y, k) * Tuning.FIG_INERTIE_TOUR.y) * s.gear.leger


## Le saut part d'un butter : le corps garde son pivot et continue de tourner.
func reprendre(tour: float, tour_v: float) -> void:
	if not actif:
		return
	sorti = true
	corps_q = Basis(Vector3.UP, -tour)
	noter()
	vrille = tour
	_de = tour
	lance.y = clampf(tour_v / Tuning.FIG_TOUR.y, -0.6, 0.6)
	moment = Vector3.DOWN * tour_v * Tuning.FIG_INERTIE_TOUR.x
	_but = moment


## Temps avant le sol sur la trajectoire actuelle, et pente à l'arrivée.
func _prevoir(s: Skier) -> float:
	var p := s.pos
	var v := s.vel
	var h := 0.05
	var t := 0.0
	var gap := 0.02
	while t < 4.0:
		v.y -= Skier.G * h
		p += v * h
		var g := p.y - s.ground(p.x, p.z)
		if g <= 0.0:
			sol = s.station.normal_at(p.x, p.z)
			return t + h * clampf(gap / maxf(gap - g, 0.001), 0.0, 1.0)
		gap = g
		t += h
		if t > 1.0:
			h = 0.1
	sol = Vector3.UP
	return t


# ---------------------------------------------------------------- un pas en l'air

func tick(s: Skier, dt: float, c: Skier.Controls) -> void:
	if not actif:
		return
	if s._ticks % 4 == 0:
		reste = _prevoir(s)
		_haut = maxf(_haut, s.pos.y - s.ground(s.pos.x, s.pos.z))
		if not vrai and s.air_time < 0.15 and s.air_time + reste > Tuning.FIG_FRANC:
			vrai = true
	else:
		reste = maxf(reste - dt, 0.0)
	for n: String in NOMS:
		if absf(c.get(n)) < 0.3:
			_tenu[n] = false
	grab = "a" if c.grab_a else "b" if c.grab_b else ""
	if grab:
		_grabs[grab] += dt
	# Une touche tenue depuis l'élan ne compte que sur un vrai saut.
	var avant := c.tuck if sorti or (vrai and not garde_vitesse if _tenu.tuck else true) else 0.0
	var arriere := c.brake if sorti or (vrai if _tenu.brake else true) else 0.0
	var cote := c.steer if (vrai if _tenu.steer else vrai or reste > Tuning.FIG_AIR_TOUR or tourne) else 0.0
	# Corriger sa ligne sur la lèvre n'est pas lancer une vrille : il faut appuyer franchement et tenir un instant.
	if lance.y == 0.0 and (absf(cote) < 0.3 or _tenu.steer and s.air_time < 0.05):
		cote = 0.0
	_cote = absf(cote) > 0.15
	if not _cote:
		cote = 0.0
	var salto := arriere - avant
	pique = -signf(salto) if absf(salto) >= 0.3 and (_voulu or sorti) and not tremplin and lance.x == 0.0 else 0.0
	if absf(salto) < 0.3:
		salto = 0.0
		_refus = false
	elif pique != 0.0 and s.air_time + reste < Tuning.BUTTER_AIR:      # trop court pour un salto : ce sera un butter
		salto = 0.0
	elif lance.x == 0.0 and (_refus or not _assez(s, _tenu.brake if salto > 0.0 else _tenu.tuck)):
		_refus = true
		salto = 0.0
	_elan(s, dt, salto, cote)
	_posture(s, dt, salto, cote)
	_tourner(s, dt)
	tourne = tourne or absf(flip) > 0.3 or absf(vrille - _de) > 0.3


## On ne lance pas à la lèvre un salto que ce saut ne laisse pas finir ; en l'air, le joueur décide.
func _assez(s: Skier, tenu: bool) -> bool:
	if not tenu:
		return reste > Tuning.FIG_AIR_SALTO
	var duree := 0.33 + TAU * Tuning.FIG_INERTIE.y / _plein.x
	return s.air_time + reste > duree * 0.95


## Les touches donnent l'élan tant que les skis poussent, ou juste après. Plus tard, seuls les bras et
## les hanches lancent le mouvement : c'est plus lent et plus faible.
func _elan(s: Skier, dt: float, salto: float, cote: float) -> void:
	var a_temps := s.air_time < Tuning.FIG_ELAN
	var dose := dt / (0.16 if a_temps else 0.42)
	var part := Tuning.FIG_DESAXE if (salto != 0.0 or lance.x != 0.0) and (cote != 0.0 or lance.y != 0.0) else Vector2.ONE
	if salto != 0.0:
		if lance.x == 0.0 and not a_temps:
			_tard.x = Tuning.FIG_TARD
		if lance.x * salto >= 0.0 and absf(lance.x) < _tard.x:
			var plus := signf(salto) * minf(dose * absf(salto), _tard.x - absf(lance.x))
			lance.x += plus
			_but.x += plus * _plein.x * part.x
	if cote != 0.0:
		if lance.y == 0.0 and not a_temps:
			_tard.y = Tuning.FIG_TARD
		if lance.y * cote >= 0.0 and absf(lance.y) < _tard.y:
			var plus := signf(cote) * minf(dose * absf(cote), _tard.y - absf(lance.y))
			lance.y += plus
			_but -= (Vector3.UP if a_temps else corps_q.y) * plus * _plein.y * part.y
			if lance.x == 0.0:      # une vrille n'est jamais tout à fait d'aplomb
				_but.x += absf(plus) * _plein.y * 0.08
	var k := Tuning.FIG_PRISE
	_moment_v += ((_but - moment) * k * k - _moment_v * 2.0 * k) * dt
	moment += _moment_v * dt


## Touche gardée : on se groupe. Relâchée : on s'ouvre. Touche contraire : on s'étire pour freiner.
func _posture(s: Skier, dt: float, salto: float, cote: float) -> void:
	var g := 0.0
	if salto * lance.x > 0.0:
		g = 1.0
	elif salto * lance.x < 0.0:
		g = -0.35
	if grab:
		g = maxf(g, 0.7)
	elif cote * lance.y > 0.0:
		g = maxf(g, 0.25)
	var b := 0.5 if grab else 0.0
	if cote * lance.y > 0.0:
		b = 1.0
	elif cote * lance.y < 0.0:
		b = -0.25
	var sort := smoothstep(0.03, 0.16, s.air_time)       # d'abord l'extension, ensuite le regroupement
	var pose := smoothstep(0.08, 0.30, reste)            # les jambes vont chercher la neige
	var k := Tuning.FIG_GROUPE
	_groupe_v += ((g * sort * lerpf(0.15, 1.0, pose) - groupe) * k * k - _groupe_v * 2.0 * k) * dt
	groupe += _groupe_v * dt
	_serre_v += ((b * sort * lerpf(0.2, 1.0, pose) - serre) * k * k - _serre_v * 2.0 * k) * dt
	serre += _serre_v * dt


## Rotation libre d'un corps allongé : inertie forte autour des hanches, faible autour de la colonne.
func _tourner(s: Skier, dt: float) -> void:
	var travers := lerpf(Tuning.FIG_INERTIE.x, Tuning.FIG_INERTIE.y, groupe)
	var long := lerpf(Tuning.FIG_INERTIE_TOUR.x, Tuning.FIG_INERTIE_TOUR.y, serre)
	var e := corps_q.y
	var propre := moment.dot(e) * (1.0 / long - 1.0 / travers)
	vitesse = moment / travers + e * propre
	var total := moment.length()
	if total > 0.01:
		# Axe couché : la colonne fait un tour complet, c'est un salto. Axe presque debout : c'est encore de la vrille.
		var couche := smoothstep(0.42, 0.62, Vector2(moment.x, moment.z).length() / total)
		flip += signf(moment.x) * total / travers * couche * dt
		vrille -= (propre + signf(moment.y) * total / travers * (1.0 - couche)) * dt
	var w := vitesse + _aide(s)
	if w.length_squared() > 1e-8:
		corps_q = (Basis(w.normalized(), w.length() * dt) * corps_q).orthonormalized()


## Petite correction d'assiette dans le dernier quart de seconde : quelques degrés, jamais plus.
func _aide(s: Skier) -> Vector3:
	if not tourne or reste > Tuning.FIG_AIDE_TEMPS or reste < 0.01:
		return Vector3.ZERO
	var fin := corps_q
	if vitesse.length_squared() > 1e-6:
		fin = Basis(vitesse.normalized(), vitesse.length() * reste) * fin
	var out := Vector3.ZERO
	var axe := fin.y.cross(Vector3.UP)
	if axe.length() > 0.01:
		out = axe.normalized() * minf(fin.y.angle_to(Vector3.UP), Tuning.FIG_AIDE)
	var e := wrapf(_cap(fin) - _course(s), -PI * 0.5, PI * 0.5)
	out += Vector3.UP * clampf(e, -Tuning.FIG_AIDE, Tuning.FIG_AIDE)
	return out * sin(PI * reste / Tuning.FIG_AIDE_TEMPS) * PI * 0.5 / Tuning.FIG_AIDE_TEMPS


# ---------------------------------------------------------------- réception

## Vers où pointent les skis, par rapport au cap (rad, + à droite).
static func _cap(b: Basis) -> float:
	return atan2(-b.z.x, b.z.z)


## Vers où l'on va, par rapport au cap (rad, + à droite).
static func _course(s: Skier) -> float:
	if Vector2(s.vel.x, s.vel.z).length() < 2.0:
		return 0.0
	return wrapf(s.yaw - atan2(-s.vel.x, -s.vel.z), -PI, PI)


## Écart entre le corps et la verticale de la neige (rad).
func penche() -> float:
	return corps_q.y.angle_to(Vector3.UP)


## Au sol : la vrille exacte, celle qui donne la direction réelle des skis.
func arrivee() -> float:
	if penche() < PI * 0.5:
		var c := _cap(corps_q)
		vrille = c + roundf((vrille - c) / TAU) * TAU
	return vrille


## Les skis arrivent-ils trop en travers pour se poser normalement ?
func de_travers() -> bool:
	var v := arrivee()
	return absf(v - roundf(v / PI) * PI) > Tuning.FALL_ANGLE * 0.8


## Retire la vrille du corps, qui passe au butter ; rend celle de ce saut.
func a_plat() -> float:
	tour_pose = arrivee()
	var faite := tour_pose - _de
	corps_q = Basis(Vector3.UP, tour_pose) * corps_q
	vrille = 0.0
	_de = 0.0
	return faite


## Ce qui vient d'être fait, au format du contrat (docs, « Figures »).
func bilan(s: Skier, reussie: bool, proprete: float) -> Dictionary:
	var g := ""
	for k: String in ["a", "b"]:
		if _grabs[k] >= Tuning.FIG_GRAB and _grabs[k] >= _grabs["a" if k == "b" else "b"]:
			g = Figures.nom_grab(k, s.board)
	var f := {
		"flips": flip / TAU, "vrilles": rad_to_deg(vrille - _de), "desaxe": absf(flip) > PI and absf(vrille - _de) > PI * 0.5, "grab": g,
		"air": s.air_time, "hauteur": _haut, "distance": Vector2(s.pos.x - _depart.x, s.pos.z - _depart.z).length(),
		"proprete": proprete if reussie else 0.0, "reussie": reussie, "tremplin": tremplin,
	}
	if reussie:
		f.flips = roundf(f.flips)
		f.vrilles = roundf(f.vrilles / 180.0) * 180.0
	f["nom"] = Figures.nom(f)
	f["points"] = Figures.points(f, [])
	return f
