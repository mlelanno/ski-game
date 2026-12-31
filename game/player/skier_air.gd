class_name SkierAir
extends RefCounted
## Le corps en l'air : saltos et vrilles aux touches, grabs, aide à la réception.
## Le cap du skieur (Skier.yaw) ne bouge pas pendant une figure : la caméra peut le suivre. Le corps, lui,
## tourne de `flip` autour d'un axe couché, puis de `vrille` autour de sa propre colonne. Après un nombre
## entier de saltos il est donc toujours debout, quelle que soit la vrille.
## Réglages : tuning.gd, « figures ».

const NOMS := ["tuck", "brake", "steer"]

var flip := 0.0              ## salto (rad, + en arrière)
var vrille := 0.0            ## vrille (rad, + à droite)
var desaxe := 0.0            ## inclinaison de l'axe du salto (rad)
var v_flip := 0.0            ## vitesses de rotation (rad/s)
var v_vrille := 0.0
var grab := ""               ## "a", "b" ou rien
var reste := 0.0             ## secondes avant le sol, estimées
var sol := Vector3.UP        ## pente là où l'on va se poser
var pres := 0.0              ## 1 juste avant de toucher
var vrai := false            ## saut voulu (Espace) ou franc (tremplin, falaise)
var actif := false           ## une figure est à annoncer
var tourne := false          ## le joueur a lancé une rotation
var tremplin := false
var garde_vitesse := false   ## en course chronométrée, W tenu garde la recherche de vitesse
var numero := 0              ## change à chaque envol

var _tenu := {"tuck": true, "brake": true, "steer": true}      ## touche pas encore relâchée depuis l'envol
var _cote := false
var _depart := Vector3.ZERO
var _haut := 0.0
var _axe_max := 0.0
var _grabs := {"a": 0.0, "b": 0.0}
var _sens := 0.0             ## sens du salto en cours
var _fin := INF              ## angle où le salto relâché va s'arrêter
var _avant := Vector3.ZERO   ## flip, vrille, desaxe au pas précédent
var _vu := Vector3.ZERO


func reset() -> void:
	flip = 0.0
	vrille = 0.0
	desaxe = 0.0
	v_flip = 0.0
	v_vrille = 0.0
	grab = ""
	pres = 0.0
	tourne = false
	actif = false
	vrai = false
	_sens = 0.0
	_fin = INF
	_avant = Vector3.ZERO
	_vu = Vector3.ZERO


## La direction sert-elle à la figure ? Sinon elle oriente un peu les skis.
func pris() -> bool:
	return actif and (vrai or tourne or _cote)


## Orientation du corps par rapport au cap du skieur, lissée entre deux pas de calcul.
func corps() -> Basis:
	return rotation(_vu.x, _vu.y, _vu.z)


static func rotation(salto: float, tour: float, axe := 0.0) -> Basis:
	return Basis(Vector3(cos(axe), 0.0, sin(axe)), salto) * Basis(Vector3.UP, -tour)


## L'axe d'un salto désaxé penche vers le côté où l'on vrille.
static func axe_voulu(salto: float, tour: float) -> float:
	return -signf(salto) * signf(tour) * Tuning.FIG_AXE


func noter() -> void:
	_avant = Vector3(flip, vrille, desaxe)


func voir(a: float) -> void:
	_vu = _avant.lerp(Vector3(flip, vrille, desaxe), a)


# ---------------------------------------------------------------- envol

func partir(s: Skier, saute: bool) -> void:
	reset()
	numero += 1
	_depart = s.pos
	_haut = 0.0
	_axe_max = 0.0
	_grabs = {"a": 0.0, "b": 0.0}
	for n: String in NOMS:
		_tenu[n] = true
	if s.mode != Skier.Mode.GLISSE or s.engin or s.fall_timer > 0.0:
		return
	actif = true
	reste = _prevoir(s)
	tremplin = s.sur_tremplin()
	vrai = saute or tremplin and reste > 0.4 or reste > Tuning.FIG_FRANC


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
	pres = smoothstep(0.40, 0.05, reste)
	for n: String in NOMS:
		if absf(c.get(n)) < 0.3:
			_tenu[n] = false
	grab = "a" if c.grab_a else "b" if c.grab_b else ""
	if grab:
		_grabs[grab] += dt
	# Une touche tenue depuis l'élan ne compte que sur un vrai saut.
	var avant := c.tuck if (vrai and not garde_vitesse if _tenu.tuck else true) else 0.0
	var arriere := c.brake if (vrai if _tenu.brake else true) else 0.0
	var cote := c.steer if (vrai if _tenu.steer else vrai or reste > Tuning.FIG_TEMPS_LIBRE or tourne) else 0.0
	_cote = absf(cote) > 0.15
	_salto(s, dt, arriere - avant, _tenu.brake if arriere > avant else _tenu.tuck, cote)
	_vriller(s, dt, cote)
	tourne = tourne or absf(flip) > 0.3 or absf(vrille) > 0.3


static func _vers(v: float, but: float, rate: float, dt: float) -> float:
	return lerpf(v, but, 1.0 - exp(-rate * dt))


func _salto(s: Skier, dt: float, veut: float, tenu: bool, cote: float) -> void:
	var base := Tuning.FIG_FLIP * s.gear.leger
	var tours := roundf(flip / TAU)
	var ecart := flip - tours * TAU            # 0 = debout
	var debout := absf(ecart) < 0.35
	if absf(veut) < 0.3:
		_sens = 0.0
	elif debout and _sens == 0.0 or debout and ecart * _sens >= 0.0 and absf(flip) > 3.0:
		# Lancer un salto, ou enchaîner le suivant, seulement s'il reste assez d'air.
		var assez := Tuning.FIG_TEMPS_TENU + Tuning.FIG_TEMPS_DESAXE * float(absf(cote) > 0.3) if tenu and tours == 0.0 or not vrai else Tuning.FIG_TEMPS if tours == 0.0 else Tuning.FIG_TEMPS_SUITE
		_sens = signf(veut) if reste > assez else 0.0
	elif signf(veut) != _sens and _sens != 0.0:
		_sens = signf(veut)
	if _sens != 0.0:
		_fin = INF
	elif not is_finite(_fin):
		_fin = _choisir_fin(base)
	if _sens != 0.0:
		var fait := absf(flip) - floorf(absf(flip) / TAU + 0.02) * TAU if flip * _sens > 0.0 else 0.0
		var besoin := (TAU - fait) / maxf(reste - 0.07, 0.05)
		# Un saut un peu court fait tourner plus vite : le salto passe quand même.
		var allure := clampf(besoin, base, Tuning.FIG_FLIP_MAX) if besoin < Tuning.FIG_FLIP_MAX * 1.1 else base
		v_flip = _vers(v_flip, _sens * allure * minf(absf(veut), 1.0), 13.0, dt)
	elif is_finite(_fin):                      # relâché : le tour se finit seul, ou à peine entamé il revient
		var d := _fin - flip
		var vite := clampf(maxf(minf(absf(d) * 7.0, base), absf(d) / maxf(reste - 0.07, 0.05)), 0.0, Tuning.FIG_FLIP_MAX)
		v_flip = _vers(v_flip, signf(d) * vite, 16.0, dt)
	elif absf(ecart) < 0.9:                    # presque debout : le corps finit et se tient droit
		v_flip = _vers(v_flip, clampf(-ecart * 7.0, -base, base), 14.0, dt)
	else:
		v_flip = _vers(v_flip, signf(v_flip) * minf(absf(v_flip), Tuning.FIG_LENT), 6.0, dt)
	# Aide à la réception.
	if reste < (Tuning.FIG_AIDE if _sens == 0.0 else Tuning.FIG_AIDE_TENU) and not debout and not is_finite(_fin):
		var but := _rejoindre(flip, 0.0, TAU, v_flip, base * 1.08, Tuning.FIG_RETOUR)
		if is_finite(but):
			v_flip = _vers(v_flip, but, 30.0, dt)
	flip += v_flip * dt
	# Axe couché du côté de la vrille : c'est le flip désaxé.
	if absf(v_flip) > 1.0 and absf(cote) > 0.3:
		desaxe = move_toward(desaxe, axe_voulu(v_flip, cote), dt * (6.0 if debout else 1.6))
	elif debout and _sens == 0.0:
		desaxe = move_toward(desaxe, 0.0, dt * 2.0)
	_axe_max = maxf(_axe_max, absf(desaxe) * float(not debout))


## Où finit un salto relâché : au bout du premier tour s'il en a le temps ; ensuite, un tour entamé de moins
## d'un tiers revient debout. INF : plus le temps, ni de finir ni de revenir.
func _choisir_fin(base: float) -> float:
	var sens := signf(v_flip) if absf(v_flip) > 0.5 else signf(flip)
	var n := flip * sens / TAU
	var bas := floorf(n)
	var part := n - bas
	if absf(v_flip) < base * 0.5 and absf(n - roundf(n)) * TAU < 0.35:
		return roundf(n) * TAU * sens
	var t := maxf(reste - 0.07, 0.05)
	var finit := (1.0 - part) * TAU / t < Tuning.FIG_FLIP_MAX
	var revient := part * TAU / t < base
	if finit and (bas == 0.0 or part > 0.33 or not revient):
		return (bas + 1.0) * TAU * sens
	return bas * TAU * sens if revient else INF


func _vriller(s: Skier, dt: float, cote: float) -> void:
	var base := Tuning.FIG_VRILLE * s.gear.leger
	var plat := Vector2(s.vel.x, s.vel.z)
	var zero := s.yaw - atan2(-s.vel.x, -s.vel.z) if plat.length() > 2.0 else 0.0      # vrille qui remet dans l'axe de la course
	var ecart := wrapf(vrille - zero, -PI * 0.5, PI * 0.5)
	var tenu := absf(cote) > 0.15
	if tenu:
		v_vrille = _vers(v_vrille, cote * base, 11.0, dt)
	elif not tourne:
		v_vrille = _vers(v_vrille, 0.0, 8.0, dt)
	elif absf(ecart) < 0.75:
		v_vrille = _vers(v_vrille, clampf(-ecart * 6.0, -base * 0.7, base * 0.7), 11.0, dt)
	else:
		v_vrille = _vers(v_vrille, signf(v_vrille) * minf(absf(v_vrille), Tuning.FIG_LENT), 6.0, dt)
	if tourne and tenu and reste < Tuning.FIG_POSE:
		# Le plus grand demi-tour qu'on peut encore finir, atteint pile à temps.
		var sens := signf(cote)
		var t := maxf(reste - 0.03, 0.02)
		var vite := base * Tuning.FIG_POSE_ELAN
		var fait := (vrille - zero) * sens
		var but := floorf((fait + vite * t) / PI + 0.02) * PI
		v_vrille = _vers(v_vrille, sens * clampf((but - fait) / t, -Tuning.FIG_RETOUR, vite), 30.0, dt)
	elif tourne and reste < Tuning.FIG_AIDE:
		var but := _rejoindre(vrille, zero, PI, v_vrille, base * 1.1, Tuning.FIG_RETOUR)
		if is_finite(but):
			v_vrille = _vers(v_vrille, but, 30.0, dt)
	vrille += v_vrille * dt


## Vitesse qui mène à temps à l'orientation propre la plus facile à atteindre (`zero` + n × `pas`), INF s'il n'y en a pas.
func _rejoindre(angle: float, zero: float, pas: float, v: float, elan: float, retour: float) -> float:
	var t := maxf(reste - 0.03, 0.02)
	var bas := floorf((angle - zero) / pas) * pas + zero - angle
	var mieux := INF
	var effort := 1.0
	for d: float in [bas, bas + pas]:
		var e := absf(d) / (t * (elan if d * v >= 0.0 else retour))
		if e < effort or absf(d) < 0.05:
			effort = e
			mieux = clampf(d / t, -elan, elan)
	return mieux


# ---------------------------------------------------------------- réception

## Écart entre le corps et la verticale de la neige (rad).
func penche() -> float:
	return absf(wrapf(flip, -PI, PI))


## Ce qui vient d'être fait, au format du contrat (docs, « Figures »). Rend le corps à la glisse.
func bilan(s: Skier, reussie: bool, proprete: float) -> Dictionary:
	var g := ""
	for k: String in ["a", "b"]:
		if _grabs[k] >= Tuning.FIG_GRAB and _grabs[k] >= _grabs["a" if k == "b" else "b"]:
			g = Figures.nom_grab(k, s.board)
	var f := {
		"flips": flip / TAU, "vrilles": rad_to_deg(vrille), "desaxe": _axe_max > Tuning.FIG_AXE * 0.5, "grab": g,
		"air": s.air_time, "hauteur": _haut, "distance": Vector2(s.pos.x - _depart.x, s.pos.z - _depart.z).length(),
		"proprete": proprete if reussie else 0.0, "reussie": reussie, "tremplin": tremplin,
	}
	if reussie:
		f.flips = roundf(f.flips)
		f.vrilles = roundf(f.vrilles / 180.0) * 180.0
	f["nom"] = Figures.nom(f)
	f["points"] = Figures.points(f, [])
	return f
