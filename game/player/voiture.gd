class_name Logan
extends Engin
## Logan MCV 1.5 dCi de 2009, traction avant, boîte pilotée. Agréable d'abord : la barre ne demande jamais
## plus que l'adhérence, la glissade vient doucement, et l'on ne reste jamais coincé.

const G := 9.81
const MASSE := 1355.0            ## à vide et le conducteur
const EMPATTEMENT := 2.905
const DEMI := EMPATTEMENT * 0.5
const VOIE := 0.733              ## demi-voie
const RAYON := 0.302             ## pneu 185/65 R15 chargé
const BRAQUAGE := 0.614          ## 11,3 m entre trottoirs
const RAPPORTS := [3.727, 2.048, 1.393, 1.029, 0.756]
const PONT := 3.46
const RENDEMENT := 0.90
const COUPLE := [[800.0, 95.0], [1300.0, 150.0], [1900.0, 200.0], [2700.0, 194.0], [3750.0, 160.0], [4500.0, 105.0], [4800.0, 0.0]]
const TRAINEE := 0.50            ## ½ ρ S Cx
const ROULE := 170.0
const NEIGE := [0.31, 0.47, 0.24]    ## pneus d'hiver : poudreuse, neige tassée, glace
const ROUTE := 0.82
const FREIN := 0.95
const DETENTE := 0.14
const CHOC_FORT := 7.0
const RECUL := 5.5

var modele := VoitureModele.new()
var rapport := 1
var regime := 850.0
var recule := false
var frein_main := false
var patine := 0.0                ## 0..1 : roues avant qui tournent dans le vide
var bute := 0.0                  ## secondes à pousser sans avancer
var renversee := 0.0             ## secondes passées sur le flanc
var cale := 0.0                  ## moteur calé après un gros choc
var adherence := ROUTE
var parking := Vector3(INF, 0, INF)  ## le déneigé de l'auberge
var trafic: Node
var traces: Tracks
var foule: Foule

var assiette := 0.0
var roulis := 0.0
var _pente := 0.0
var _devers := 0.0
var _n := Vector3.UP
var _sol := 0.0
var _passage := 0.0              ## embrayage ouvert pendant un changement de rapport
var _depuis := 0.0
var _arret := 0.0
var _frein_avant := false
var _saut_avant := false
var _bascule := 0.0
var _coup := 0.0                 ## lacet donné par un choc
var _pompe := Vector3.ZERO       ## caisse sur ses ressorts : hauteur, plongée, roulis
var _pompe_v := Vector3.ZERO
var _acc := Vector2.ZERO         ## accélération ressentie (de côté, en long)
var _tour := 0.0
var _tour_av := 0.0
var _sain := []                  ## derniers endroits où elle roulait bien
var _sain_d := 0.0
var _sur_route := false
var _route_t := 0


func _init() -> void:
	nom = "Logan"
	add_child(modele)


func prendre(s: Skier) -> void:
	lacher()
	s.vel = Vector3.ZERO
	s.pos = position
	s.yaw = _cap()
	rapport = 1
	regime = 850.0
	recule = false
	bute = 0.0
	cale = 0.0
	renversee = 0.0
	_bascule = 0.0
	_coup = 0.0
	_saut_avant = true
	_sain = [[s.pos, s.yaw]]
	_sonder(s)
	assiette = _pente
	roulis = _devers
	modele.contact(true)


func _cap() -> float:
	return atan2(basis.z.x, basis.z.z)


## Moteur coupé, posée sur ses quatre roues.
func garer(p: Vector3, cap: float, station: StationData) -> void:
	lacher()
	renversee = 0.0
	_bascule = 0.0
	patine = 0.0
	_pompe = Vector3.ZERO
	_pompe_v = Vector3.ZERO
	position = p
	var n := station.normal_at(p.x, p.z, 1.5)
	var f := Vector3(-sin(cap), 0, -cos(cap))
	f = (f - n * f.dot(n)).normalized()
	basis = Basis(f.cross(n), n, -f)
	modele.corps.transform = Transform3D()
	modele.contact(false)
	visible = true


func tick(s: Skier, dt: float, c: Skier.Controls) -> void:
	s.mode = Skier.Mode.GLISSE
	gaz = doux(gaz, c.tuck, 0.28, dt)
	frein = doux(frein, c.brake, 0.22, dt)
	_braquer(c.steer, lerpf(0.30, 0.42, smoothstep(8.0, 25.0, s.speed())), dt)
	s.leg = 0.0
	s.chatter = 0.0
	s.charge = 0.0
	s.pushing = 0.0
	cale = maxf(cale - dt, 0.0)
	var appuie := c.jump_held and not _saut_avant
	frein_main = c.jump_held and renversee <= 0.0
	if renversee > 0.0:
		_sur_le_flanc(s, dt, appuie)
	elif s.airborne:
		_voler(s, dt)
	else:
		_rouler(s, dt, c)
		if appuie and bute > 2.5:
			degager(s)
	_heurts(s)
	_ecarter_gens(s)
	_saut_avant = c.jump_held
	_frein_avant = c.brake > 0.5
	nom = "Logan · R" if recule else "Logan · %d" % rapport
	camera = camera.lerp(Vector2(3.6, 1.3) if recule else Vector2(2.9, 0.75), minf(dt * 2.0, 1.0))


# ---------------------------------------------------------------- le sol

func _sonder(s: Skier) -> void:
	var f := s.forward() * DEMI
	var r := Vector3(-f.z, 0, f.x).normalized() * VOIE
	var p := s.pos
	var centre := s._support()
	var h := [centre, centre, centre, centre]
	if s._deck == -INF:
		h = [s.ground(p.x + f.x - r.x, p.z + f.z - r.z), s.ground(p.x + f.x + r.x, p.z + f.z + r.z),
			s.ground(p.x - f.x - r.x, p.z - f.z - r.z), s.ground(p.x - f.x + r.x, p.z - f.z + r.z)]
	var av: float = (h[0] + h[1]) * 0.5
	var ar: float = (h[2] + h[3]) * 0.5
	var g: float = (h[0] + h[2]) * 0.5
	var d: float = (h[1] + h[3]) * 0.5
	_sol = maxf((av + ar) * 0.5, centre - 0.13)      # le ventre ne traverse pas une bosse
	_pente = atan2(av - ar, EMPATTEMENT)
	_devers = atan2(g - d, 2.0 * VOIE)
	_n = (r * 2.0 + Vector3.UP * (d - g)).cross(f * 2.0 + Vector3.UP * (av - ar)).normalized()


func _prise(s: Skier) -> float:
	_route_t -= 1
	if _route_t < 0:
		_route_t = 12
		_sur_route = Vector2(s.pos.x - parking.x, s.pos.z - parking.z).length() < 16.0 \
				or trafic != null and trafic.relief(s.pos.x, s.pos.z) > 0.05
	var mu := ROUTE - 0.18 * clampf(s.wet, 0.0, 1.0) if _sur_route else lerpf(Tuning.by_hardness(NEIGE, s.hardness), 0.62, s.rock)
	return lerpf(adherence, mu, 0.08)


# ---------------------------------------------------------------- rouler

func _couple() -> float:
	for i in COUPLE.size() - 1:
		if regime < COUPLE[i + 1][0]:
			return remap(maxf(regime, COUPLE[i][0]), COUPLE[i][0], COUPLE[i + 1][0], COUPLE[i][1], COUPLE[i + 1][1])
	return 0.0


## Boîte : elle monte tôt en balade, tard pied au plancher ; elle ne change rien en plein virage glissé.
func _boite(vf: float, dt: float) -> float:
	_depuis += dt
	_passage = maxf(_passage - dt, 0.0)
	var arbre := absf(vf) / RAYON * 60.0 / TAU * PONT
	if recule:
		regime = lerpf(regime, maxf(850.0 + 700.0 * frein, arbre * 3.545), minf(dt * 8.0, 1.0))
		return 0.0
	var tours: float = arbre * RAPPORTS[rapport - 1]
	if _passage <= 0.0 and _depuis > 0.7:
		if rapport < 5 and tours > lerpf(2100.0, 4050.0, gaz * gaz) and patine < 0.6:
			_changer(1)
		elif rapport > 1 and tours < lerpf(1150.0, 1750.0, gaz):
			_changer(-1)
	# Au démarrage l'embrayage patine : le moteur tient son couple pendant que les roues le rattrapent.
	var but := maxf(tours * (1.0 + 0.45 * patine), lerpf(850.0, 1900.0, gaz))
	if _passage > 0.0:
		but = maxf(arbre * RAPPORTS[rapport - 1], 900.0)
	if cale > 0.0:
		but = 0.0
	regime = lerpf(regime, but, minf(dt * 9.0, 1.0))
	if _passage > 0.0 or cale > 0.0:
		return 0.0
	if gaz < 0.03:
		return -28.0 * RAPPORTS[rapport - 1] * PONT / RAYON * smoothstep(1000.0, 1800.0, tours)
	return gaz * _couple() * RAPPORTS[rapport - 1] * PONT * RENDEMENT / RAYON


func _changer(sens: int) -> void:
	rapport += sens
	_passage = 0.26 if sens > 0 else 0.18
	_depuis = 0.0
	modele.claque()


func _rouler(s: Skier, dt: float, c: Skier.Controls) -> void:
	_sonder(s)
	var appui := clampf(1.0 - (s.pos.y - _sol) / DETENTE, 0.0, 1.0)
	var f := s.forward()
	f = (f - _n * f.dot(_n)).normalized()
	var r := f.cross(_n)
	var vf := s.vel.dot(f)
	var vite := absf(vf)
	var meuble := 0.0 if _sur_route else s.softness()
	adherence = _prise(s)

	# --- enfoncement : la vitesse la porte un peu
	s.sink = 0.0 if _sur_route else minf(s.depth * meuble * (0.42 - 0.20 * smoothstep(3.0, 14.0, vite)), 0.20)

	# --- marche arrière, comme la motoneige : à l'arrêt, frein appuyé de nouveau ou tenu un instant
	if c.brake < 0.5 or c.tuck > 0.1 or vf > 1.2:
		recule = false
		_arret = 0.0
	elif not recule and vf < 0.5:
		_arret += dt
		recule = not _frein_avant or _arret > 0.22
	if recule:
		rapport = 1

	# --- moteur, roues avant, prise ; coincée, on finit toujours par mordre
	var force := _boite(vf, dt)
	bute = bute + dt if (c.tuck > 0.5 or recule) and vite < 0.5 else maxf(bute - dt * (4.0 if vite > 2.0 else 0.4), 0.0)
	var aide := 1.0 + 0.7 * smoothstep(0.8, 3.0, bute)
	if recule:
		force = -5200.0 * clampf((RECUL + vf) / 2.0, 0.0, 1.0) * maxf(frein, 0.4)
	var poids := MASSE * G * _n.y * appui
	var avant := poids * (0.60 - 0.16 * _acc.y / G) * adherence * aide
	var pousse := clampf(force, -avant, avant)
	patine = lerpf(patine, clampf((absf(force) - avant) / maxf(avant, 1.0), 0.0, 1.0) if force * vf >= -1.0 else 0.0, minf(dt * 8.0, 1.0))

	# --- gravité, poussée, résistances
	var va := s.vel
	var f_tot := Vector3.DOWN * G
	if s.pos.y <= _sol + 0.001:
		f_tot += _n * G * _n.y
	s.vel += (f_tot + f * pousse / MASSE) * dt
	vf = s.vel.dot(f)
	var resiste := (ROULE + 4200.0 * s.sink + 500.0 * s.rock) * appui + (TRAINEE + 5.0 * s.sink) * vite * vite
	if not recule:
		resiste += frein * FREIN * adherence * poids
	if frein_main:
		resiste += 0.42 * adherence * poids
	var tenue := gaz < 0.05 and not recule and vite < 0.6      # frein de parking dès qu'on lâche tout
	if tenue:
		resiste = maxf(resiste, 0.95 * adherence * poids)
	s.vel -= f * clampf(vf, -resiste / MASSE * dt, resiste / MASSE * dt)
	vf = s.vel.dot(f)
	vite = absf(vf)

	# --- direction : la barre donne ce que l'adhérence permet, un peu plus sur la neige pour sentir l'arrière partir
	var lat := adherence * G * _n.y * appui
	var glissant := 1.0 - smoothstep(0.50, 0.75, adherence)
	var angle := minf(BRAQUAGE, atan(EMPATTEMENT * lat * (1.12 + 0.28 * glissant) / maxf(vite * vite, 1.0)) + 0.012)
	var demande := vf * tan(angle * barre) / EMPATTEMENT
	var vs := s.vel.dot(r)
	var derive := atan2(vs, maxf(vite, 2.0)) * signf(vf + 0.01)
	var permis := lat * lerpf(1.02, 1.30, glissant) * (1.0 - 0.22 * patine) / maxf(vite, 1.5)
	if frein_main and vite > 3.0:
		permis = maxf(permis * 1.9, 0.55)
		lat *= 0.42
	demande = clampf(demande, -permis, permis)
	demande += clampf(derive * lerpf(1.7, 1.15, glissant), -0.9, 0.9) * smoothstep(1.5, 5.0, vite) * (0.25 if frein_main else 1.0)
	demande += _coup
	_coup = move_toward(_coup, 0.0, dt * 3.0)
	s.turn = lerpf(s.turn, demande, minf(dt * 9.0, 1.0))
	s.yaw -= s.turn * dt
	s.vel -= r * clampf(vs * minf(11.0 * dt, 1.0), -lat * dt, lat * dt)
	vs = s.vel.dot(r)
	if tenue and s.speed() < 0.35 and absf(tan(acos(clampf(_n.y, -1.0, 1.0)))) < adherence:
		s.vel = Vector3.ZERO
	s.edge = barre * smoothstep(3.0, 12.0, vite) * 0.4
	s.slip = maxf(absf(vs) - 0.25, 0.0) + patine * 3.0 + (frein * vite * 0.12 if not _sur_route and not recule else 0.0)

	# --- tonneau : seulement là où une vraie voiture basculerait
	var cote := tan(clampf(-_devers, -1.3, 1.3)) + s.turn * vf / G
	var trop := absf(cote) - 1.05
	if trop > 0.0 and appui > 0.2:
		_bascule -= signf(cote) * trop * 3.0 * dt
	else:
		_bascule = move_toward(_bascule, 0.0, 1.2 * dt)
	roulis = lerp_angle(roulis, _devers + _bascule, minf(dt * 16.0, 1.0))
	assiette = lerp_angle(assiette, _pente, minf(dt * 16.0, 1.0))
	if absf(_bascule) > 0.55:
		renversee = 0.001
		Sfx.play("metal", 1.0, 0.7)
		return

	# --- pas de position, puis contact
	s.pos += s.vel * dt
	_sonder(s)
	var haut := s.pos.y - _sol
	s.normal = s.normal.lerp(_n, minf(dt * 20.0, 1.0)).normalized()
	s.load_ = lerpf(s.load_, appui, minf(dt * 20.0, 1.0))
	if haut <= 0.0:
		s.pos.y = _sol
		var vn := s.vel.dot(_n)
		if vn < 0.0:
			var allure := s.vel.length()
			s.vel -= _n * vn
			_pompe_v.x += clampf(vn, -3.0, 0.0) * 0.30
			if vn > -2.0:
				s.vel = s.vel.normalized() * allure
	elif haut > DETENTE:
		s.airborne = true
		s.air_time = 0.0
		s.spin = 0.0
	var a := (s.vel - va) / dt
	_acc = _acc.lerp(Vector2(clampf(s.turn * vf, -9.0, 9.0), clampf(a.dot(f) + G * sin(_pente) * (0.0 if haut > 0.0 else 1.0), -9.0, 6.0)), minf(dt * 8.0, 1.0))
	_tour += vf * dt / RAYON
	_tour_av += (vf + signf(force) * patine * 9.0) * dt / RAYON
	if frein * float(not recule) > 0.9 and vite > 3.0 and adherence < 0.4:      # roues bloquées sur la neige, par à-coups
		_tour_av -= vf * dt / RAYON * 0.6
	_tracer(s, f, r)
	_sain_d += vite * dt
	if _sain_d > 6.0 and vf > 2.0 and _n.y > 0.94:
		_sain_d = 0.0
		_sain.append([s.pos, s.yaw])
		if _sain.size() > 12:
			_sain.pop_front()


func _voler(s: Skier, dt: float) -> void:
	s.air_time += dt
	s.vel.y -= G * dt
	s.vel -= s.vel * s.vel.length() * TRAINEE / MASSE * dt
	regime = lerpf(regime, 900.0 + gaz * 3300.0, minf(dt * 3.0, 1.0))
	_tour += s.vel.dot(s.forward()) * dt / RAYON
	_tour_av += (8.0 + gaz * 25.0) * dt / RAYON
	var file := atan2(s.vel.y, maxf(Vector2(s.vel.x, s.vel.z).length(), 1.0))
	assiette = lerpf(assiette, file * 0.7, minf(dt * 0.9, 1.0))      # l'avant est lourd : elle plonge dans sa trajectoire
	s.turn = lerpf(s.turn, barre * 0.25, minf(dt * 2.0, 1.0))
	s.yaw -= s.turn * dt
	s.slip = 0.0
	s.edge = 0.0
	s.load_ = 0.0
	_pompe_v.x += 1.2 * dt
	s.pos += s.vel * dt
	_sonder(s)
	if s.pos.y > _sol:
		return
	s.pos.y = _sol
	s.airborne = false
	s.normal = _n
	var choc_ := maxf(-s.vel.dot(_n), 0.0)
	s.vel += _n * choc_
	_pompe_v.x -= minf(choc_ * 0.32, 2.6)
	s.vel *= 1.0 - clampf((choc_ - 5.0) * 0.04, 0.0, 0.5)
	s.landed.emit(minf(choc_, 9.0), s.air_time, 0.0)
	if choc_ > 6.0:
		Sfx.play("metal", minf(choc_ / 12.0, 1.0), 0.6)
	if choc_ > 12.0:
		cale = 1.2


# ---------------------------------------------------------------- chocs et mauvais pas

## Sur le flanc : elle glisse, s'arrête, puis se remet d'elle-même (ou tout de suite avec Espace).
func _sur_le_flanc(s: Skier, dt: float, appuie: bool) -> void:
	renversee += dt
	_sonder(s)
	var sens := signf(_bascule)
	_bascule = move_toward(_bascule, sens * 1.45, dt * 2.6)
	roulis = _devers + _bascule
	assiette = lerp_angle(assiette, _pente, minf(dt * 8.0, 1.0))
	s.vel += (Vector3.DOWN * G + _n * G * _n.y) * dt
	s.vel -= s.vel.normalized() * minf(0.55 * G * dt, s.vel.length())
	s.turn = lerpf(s.turn, 0.0, minf(dt * 2.0, 1.0))
	s.pos += s.vel * dt
	_sonder(s)
	s.pos.y = _sol
	s.airborne = false
	s.slip = s.vel.length()
	regime = lerpf(regime, 850.0, minf(dt * 3.0, 1.0))
	if renversee > 0.8 and (appuie or renversee > 2.6 and s.vel.length() < 3.0 or renversee > 5.0):
		if absf(_devers) > 0.5:      # trop raide pour tenir debout ici
			degager(s)
		_bascule = sens * 0.45
		renversee = 0.0
		s.vel = Vector3.ZERO
		_pompe_v.x = -1.0
		Sfx.play("land_soft", 0.9)


## Repart du dernier endroit où elle roulait bien.
func degager(s: Skier) -> void:
	var ou: Array = _sain.pop_back() if _sain.size() > 1 else _sain[0]
	while _sain.size() > 1 and ou[0].distance_to(s.pos) < 5.0:
		ou = _sain.pop_back()
	if _sain.is_empty():
		_sain = [ou]
	s.pos = s.station.ground(ou[0].x, ou[0].z)
	s.yaw = ou[1]
	s.vel = Vector3.ZERO
	s.turn = 0.0
	s.airborne = false
	bute = 0.0
	_bascule = 0.0
	_sonder(s)
	assiette = _pente
	roulis = _devers
	if traces:
		traces.cut()
	Sfx.play("land_soft", 0.8)


## Contre un obstacle, la tôle encaisse : peu de rebond, elle pivote et longe. Le conducteur est attaché.
func choc(s: Skier, n: Vector3, much: float, _reason: String) -> void:
	s.pos += n * (much + 0.01)
	if not s.airborne and s._deck == -INF:
		_sonder(s)
		s.pos.y = _sol
	var into := -s.vel.dot(n)
	if into <= 0.0:
		return
	s.vel += n * into * (1.12 if into > 1.5 else 1.0)
	s.vel *= 1.0 - minf(into * 0.03, 0.35)
	_pompe_v.y -= clampf(into * 0.10, 0.0, 0.9) * signf(s.forward().dot(-n))
	if into > 1.2:
		Sfx.play("wall", clampf(into / 9.0, 0.15, 1.0), 0.8)
	if into > 3.5:
		Sfx.play("metal", clampf(into / 14.0, 0.2, 1.0), 0.75)
		s.landed.emit(minf(into, 9.0), 0.0, 0.0)
	if into > CHOC_FORT:
		cale = 1.0


## Quelqu'un devant : écarté du côté où il se tient, et la voiture perd de l'élan.
func renverser(s: Skier, hit: Solids.Hit) -> bool:
	var droite := s.forward().cross(Vector3.UP)
	var cote := 1.0 if (hit.solid.qui.s.pos - s.pos).dot(droite) >= 0.0 else -1.0
	if -s.vel.dot(hit.normal) < 1.5 or not hit.solid.qui.renverser(s.vel * 0.85 + droite * cote * s.speed() * 0.45, 0.8, 0.09):
		return false
	s.vel *= 0.80
	Sfx.play("land_soft", 1.0, 0.8)
	return true


## Quelqu'un à terre devant ou contre la caisse est poussé, puis dégagé sur le côté : on ne lui roule pas dessus.
func _ecarter_gens(s: Skier) -> void:
	if foule == null or s.airborne:
		return
	var f := s.forward()
	var droite := f.cross(Vector3.UP)
	for q: Pnj in foule._tous():
		if q.s.fall_timer <= 0.0 or q.assis or absf(q.s.pos.y - s.pos.y) > 2.0:
			continue
		var d := q.s.pos - s.pos
		var x := d.dot(droite)
		var z := d.dot(f)
		if absf(x) > 1.45 or absf(z) > 2.75:
			continue
		var cote := 1.0 if x >= 0.0 else -1.0
		var sort := droite * cote * (1.45 - absf(x))
		if 2.75 - z < 1.45 - absf(x):
			sort = f * (2.75 - z)
		q.ecarter(sort.limit_length(0.25), f * maxf(s.vel.dot(f), 0.0) + droite * cote * maxf(3.0, s.speed() * 0.45))


func _heurts(s: Skier) -> void:
	var f := s.forward()
	var droite := Vector3(-f.z, 0, f.x)
	for d: float in [1.42, 0.5, -0.5, -1.42]:
		var p := s.pos + f * d + Vector3.UP * (d * sin(assiette) + 0.10)
		var n := Vector3.ZERO
		var much := 0.0
		var quoi := ""
		var hit := s.solids.touch(p, 0.84, 1.3) if s.solids else null
		if hit:
			if hit.solid.qui and renverser(s, hit):
				continue
			n = hit.normal
			much = hit.push.length()
			quoi = hit.solid.label
		elif s.pos.y - _sol < 6.0:
			for t: Vector3 in s._trees:
				var ecart := Vector2(p.x - t.x, p.z - t.y)
				var libre := t.z + 0.80
				if ecart.length_squared() < libre * libre:
					var e := ecart.normalized()
					n = Vector3(e.x, 0, e.y)
					much = libre - ecart.length()
					quoi = "Un arbre"
					break
		if n != Vector3.ZERO:
			var into := maxf(-s.vel.dot(n), 0.0)
			_coup = clampf(_coup + d * n.dot(droite) * (into * 0.14 + 0.04), -1.8, 1.8)
			s._bump(n, much, quoi)


func _tracer(s: Skier, f: Vector3, r: Vector3) -> void:
	if traces == null:
		return
	if _sur_route or s.water_kind != Skier.Wet.NONE or s._deck > -INF or s.rock > 0.6:
		traces.cut()
		return
	for i in 2:
		var p := s.pos - f * DEMI + r * (VOIE if i == 1 else -VOIE)
		traces.ski(i, Vector2(p.x, p.z), s.yaw, 0.0, maxf(s.sink, 0.03), s.snow.total if s.snow else 0.0)


# ---------------------------------------------------------------- image et son

func pose(s: Skier, model: SkierModel, _c: Skier.Controls, delta: float) -> void:
	# Caisse sur ressorts : elle roule vers l'extérieur, plonge au frein, se cabre un peu aux gaz.
	var but := Vector3(0.0, _acc.y * 0.0065, _acc.x * 0.0085)
	var pas := minf(delta, 0.033) * 0.5
	for i in 2:
		_pompe_v += ((but - _pompe) * 130.0 - _pompe_v * 13.0) * pas
		_pompe += _pompe_v * pas
	_pompe.x = clampf(_pompe.x, -0.10, 0.07)
	_pompe.y = clampf(_pompe.y, -0.07, 0.07)
	basis = Basis(Vector3.UP, s.view_yaw) * Basis(Vector3.RIGHT, assiette) * Basis(Vector3.BACK, -roulis)
	position = s.view_pos - s.normal * (s.sink if not s.airborne else 0.0)
	if absf(_bascule) > 0.2:      # couchée, elle repose sur sa portière et non sur l'axe
		position += Vector3.UP * 0.80 * smoothstep(0.2, 1.45, absf(_bascule))
	var tremble := sin(Time.get_ticks_msec() * 0.11) * 0.0012 * (1.0 - smoothstep(1000.0, 2000.0, regime))
	modele.corps.transform = Transform3D(Basis(Vector3.RIGHT, _pompe.y) * Basis(Vector3.BACK, _pompe.z), Vector3(0, _pompe.x + tremble, 0))
	var vite := absf(s.vel.dot(s.forward()))
	var angle := minf(BRAQUAGE, atan(EMPATTEMENT * adherence * G * 1.2 / maxf(vite * vite, 1.0)) + 0.06) * barre
	modele.animer({"braque": angle, "tour": _tour, "tour_av": _tour_av, "frein": frein > 0.05 and not recule or frein_main,
		"recul": recule, "nuit": s.sky != null and s.sky.is_night(), "regime": regime, "gaz": gaz, "vite": vite, "froid": true,
		"neige": 0.0 if s.airborne or _sur_route else clampf(s.slip * 0.25 + vite * 0.02 + s.sink * 2.0, 0.0, 1.0) * smoothstep(1.0, 4.0, vite + patine * 6.0)}, delta)
	var ici := transform * modele.corps.transform
	model.pose_engin(ici, modele.assise(), false, false)


func lacher() -> void:
	super()
	_acc = Vector2.ZERO


func sons(s: Skier) -> void:
	modele.ronfler(regime, gaz if cale <= 0.0 else 0.0, _passage > 0.0)
	Sfx._goal.glisse_neige = minf(Sfx._goal.get("glisse_neige", 0.0), 0.3)
	if s.airborne:
		Sfx._goal.derapage = 0.0
