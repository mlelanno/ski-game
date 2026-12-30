class_name Pnj
extends RefCounted
## Un skieur non-joueur. Il suit une trace vers le bas, sans la physique complète du joueur : vitesse et virages
## sont calculés simplement, la carre et l'inclinaison en découlent, et SkierModel anime le tout.

const G := 9.81
const PAS := 8.0               ## mètres entre deux points d'une trace

## Une ligne à descendre : axe d'une vraie piste, ou ligne de pente hors piste.
class Trace:
	var pts := PackedVector2Array()
	var demi := 12.0           ## demi-largeur skiable
	var niveau := "bleue"
	var nom := ""
	var eclairee := false      ## ouverte le soir

	func reste(k: int) -> float:
		return (pts.size() - 1 - k) * PAS

	func sens(k: int) -> Vector2:
		k = clampi(k, 0, pts.size() - 2)
		return (pts[k + 1] - pts[k]).normalized()


var s := Skier.new()           ## état lu par SkierModel : seule la pose en dépend, sa physique ne tourne pas
var c := Skier.Controls.new()
var model: SkierModel
var foule: Foule
var trace: Trace
var k := 0
var niveau := 0.5              ## 0 débutant, 1 expert
var style := ""                ## "course", "freestyle", "freeride"…
var cote := 1.0                ## côté du virage en cours
var ampleur := 6.0
var periode := 2.6
var attente := 0.0             ## secondes d'arrêt restantes
var arrive := false            ## au bout de sa descente
var invite := false
var suivi: Pnj                 ## élève : le skieur qu'il suit
var ecart := Vector2.ZERO      ## x : décalage en travers de la piste ; y : distance derrière `suivi`
var graine := 0
var taille := 1.0             ## enfants plus petits
var teintes := Vector3.ZERO    ## couleurs codées pour les silhouettes
var retard := 0.0              ## temps écoulé depuis le dernier pas de calcul
var bloque := 0.0              ## temps passé à l'arrêt
var _couleurs: Array[Color] = []
var _pas := 0
var v := 0.0
var _virage := 0.0             ## temps avant le prochain changement de carre
var _souffle := 60.0           ## temps avant la prochaine pause
var _fuite := Vector2.ZERO     ## écart demandé par un obstacle
var _vy := 0.0
var _tour := 0.0               ## rotation en l'air
var _vrille := false
var _figure := 9.0


func regler(n: float, genre := "") -> void:
	niveau = clampf(n, 0.0, 1.0)
	style = genre.to_lower()
	periode = lerpf(3.4, 1.5, niveau)
	ampleur = lerpf(7.0, 4.5, niveau)
	if "slalom" in style:
		periode = 1.3
		ampleur = 4.0
	elif "course" in style or "géant" in style:
		periode = 2.1
		ampleur = 8.0
	_souffle = randf_range(25.0, 90.0)
	_virage = randf() * periode


## Pose le skieur au point `i` de la trace.
func poser(t: Trace, i: int, lance := true) -> void:
	trace = t
	k = clampi(i, 0, t.pts.size() - 2)
	arrive = false
	attente = 0.0
	var d := t.sens(k)
	var p := t.pts[k] + d.orthogonal() * (randf() - 0.5) * t.demi * 0.8
	placer(Vector3(p.x, 0.0, p.y), Vector3(d.x, 0.0, d.y))
	v = _voulue() * 0.8 if lance else 0.0


func placer(p: Vector3, cap: Vector3) -> void:
	s.yaw = atan2(-cap.x, -cap.z)
	s.pos = Vector3(p.x, foule.sol(p.x, p.z), p.z)
	s.view_pos = s.pos
	s.view_yaw = s.yaw
	s.normal = foule.station.normal_at(p.x, p.z)
	s.airborne = false
	s.vel = Vector3.ZERO
	_vy = 0.0
	_tour = 0.0
	_fuite = Vector2.ZERO


func _voulue() -> float:
	return lerpf(4.2, 17.0, niveau) * (0.9 + 0.2 * fposmod(graine * 0.37, 1.0))


## Avance de `dt` secondes. `joueur` : ce qu'il faut laisser passer.
func avancer(dt: float, joueur: Vector3) -> void:
	var ici := Vector2(s.pos.x, s.pos.z)
	while k < trace.pts.size() - 2 and (ici - trace.pts[k + 1]).dot(trace.sens(k)) > 0.0:
		k += 1
	if trace.reste(k) < PAS * 1.5 and not arrive:
		var t := foule.suite(trace, ici) if suivi == null else []
		if t.is_empty():
			arrive = true
		else:
			trace = t[0]
			k = t[1]
	# --- où aller
	var devant := clampi(k + 1 + int((6.0 + v * 0.9) / PAS), 0, trace.pts.size() - 1)
	var axe := trace.sens(devant)
	var travers := axe.orthogonal()
	_virage -= dt
	if _virage <= 0.0:
		cote = -cote
		_virage = periode * randf_range(0.85, 1.2)
	var but := trace.pts[devant] + travers * (cote * minf(ampleur, trace.demi * 0.72) + clampf(ecart.x, -trace.demi, trace.demi) * 0.45)
	var loin_du_suivi := 0.0
	if suivi:                                  # l'élève passe où le moniteur est passé
		var lui := Vector2(suivi.s.pos.x, suivi.s.pos.z)
		loin_du_suivi = ici.distance_to(lui)
		but = lui + travers * cote * 0.8
		if suivi.attente > 0.0 or suivi.arrive:
			but += travers * suivi.cote * ecart.y
			if loin_du_suivi < 2.0 + ecart.y:
				attente = maxf(attente, 0.3)
	_souffle -= dt
	if _souffle < 0.0 and suivi == null and not invite:
		_souffle = randf_range(40.0, 120.0) * lerpf(0.6, 1.5, niveau)
		attente = randf_range(5.0, 14.0)
	attente = maxf(attente - dt, 0.0)
	var stop := attente > 0.0 or arrive
	var vers := (but - ici).normalized()
	if stop and v < 5.0:                       # à l'arrêt, skis en travers de la pente
		vers = travers * cote
		_virage = periode * 0.5
	elif not stop:
		vers = (vers + _fuite).normalized()
	# --- virage ; ecart_cap > 0 : tourner à droite
	var ecart_cap := wrapf(s.yaw - atan2(-vers.x, -vers.y), -PI, PI)
	var max_tour := minf(lerpf(2.6, 9.5, niveau) / maxf(v, 1.0), 1.7) if v > 0.6 or not stop else 0.0
	var tour := clampf(ecart_cap * 2.4, -max_tour, max_tour) if not s.airborne else 0.0
	s.turn = lerpf(s.turn, tour, 1.0 - exp(-lerpf(3.0, 6.0, niveau) * dt))
	s.yaw = wrapf(s.yaw - s.turn * dt, -PI, PI)
	# --- vitesse
	var f := Vector2(-sin(s.yaw), -cos(s.yaw))
	var n := s.normal
	var pente := (n.x * f.x + n.z * f.y) / maxf(n.y, 0.3)    # > 0 : on descend
	var cible := 0.0 if stop else _voulue()
	if suivi and not stop:
		cible = clampf(suivi.v + (loin_du_suivi - ecart.y) * 0.5, 0.0, 9.0)
	cible /= 1.0 + absf(ecart_cap) * 0.25
	var plat := smoothstep(0.075, 0.02, pente)
	if not stop:
		cible = lerpf(cible, minf(cible, lerpf(2.2, 4.0, niveau)), plat)
	v = move_toward(v, cible, dt * (maxf(G * pente * 0.75, 0.9) if cible > v else lerpf(3.0, 6.5, niveau)))
	s.pushing = plat * float(not stop) if v < 5.0 else 0.0
	s.push_phase = fposmod(s.push_phase + dt * 0.75, 1.0)
	# --- déplacement
	_pas += 1
	var p := s.pos + Vector3(f.x, 0.0, f.y) * v * maxf(n.y, 0.5) * dt
	if _pas % 3 == 0:
		_eviter(p, f, joueur)
	var bute := foule.obstacle(p, 0.5)
	if bute != Vector3.ZERO:
		p += bute
		v *= exp(-3.0 * dt)
	var y := foule.sol(p.x, p.z)
	s.normal = s.normal.lerp(foule.station.normal_at(p.x, p.z), 1.0 - exp(-12.0 * dt)).normalized()
	p.y = _hauteur(dt, y, pente)
	s.vel = (p - s.pos) / maxf(dt, 0.001)
	s.vel = s.vel.limit_length(v + absf(_vy) + 0.01)
	s.pos = p
	s.view_pos = p
	s.view_yaw = s.yaw + _tour
	# --- ce que lit le corps
	var appui := atan(v * s.turn / G) * lerpf(0.75, 1.0, niveau)
	s.lean = lerpf(s.lean, clampf(appui, -0.9, 0.9), 1.0 - exp(-9.0 * dt))
	s.edge = clampf(s.lean / 0.75, -1.0, 1.0)
	c.steer = clampf(s.turn, -1.0, 1.0)
	s.braking = 1.0 if stop and v > 0.8 else smoothstep(0.32, 0.12, niveau) * float(not s.board) * 0.9
	s.crouch = (0.55 if "course" in style or "géant" in style else 0.12 * niveau) * smoothstep(8.0, 16.0, v)


## Hauteur des skis ; les bons skieurs s'offrent un petit saut de temps en temps.
func _hauteur(dt: float, y: float, pente: float) -> float:
	_figure -= dt
	if not s.airborne:
		if _figure > 0.0 or v < 9.0 or niveau < 0.75 or pente < 0.12:
			return y
		var libre := "freestyle" in style
		_figure = randf_range(12.0, 30.0) if invite or libre else randf_range(30.0, 90.0)
		s.airborne = true
		s.air_time = 0.0
		_vy = randf_range(2.6, 4.2) - v * pente
		_vrille = libre and randf() < 0.7
		return y
	s.air_time += dt
	_vy -= G * dt
	var h := s.pos.y + _vy * dt
	if _vrille:                                # un 360, terminé avant de toucher
		_tour = TAU * smoothstep(0.05, 0.6, s.air_time)
	if h <= y:
		s.airborne = false
		_vy = 0.0
		_tour = 0.0
		return y
	return h


## Regarde devant : arbres, murs, voisins et joueur. L'écart demandé s'ajoute au cap.
func _eviter(p: Vector3, f: Vector2, joueur: Vector3) -> void:
	var fuite := Vector2.ZERO
	var ici := Vector2(p.x, p.z)
	var lat := f.orthogonal()
	for loin: float in [2.0 + v * 0.35, 4.0 + v * 0.9]:
		var q := p + Vector3(f.x, 0.0, f.y) * loin
		var e := foule.obstacle(Vector3(q.x, foule.station.height_at(q.x, q.z), q.z), 1.6)
		if e == Vector3.ZERO:
			continue
		var d := Vector2(e.x, e.z).normalized().dot(lat)
		fuite += lat * (signf(d) if absf(d) > 0.05 else cote) * (1.6 if loin < 8.0 else 0.9)
		if absf(d) < 0.35 and loin < 7.0:
			v = maxf(v - 1.2, 1.2)
	for o: Vector3 in foule.voisins(self, joueur):
		var d := Vector2(o.x, o.z) - ici
		var l := d.length()
		if l < 9.0 and l > 0.01 and d.dot(f) > -1.0:
			fuite -= (d / l) * (1.0 - l / 9.0) * 1.5
			if l < 3.0:
				v = maxf(v - 0.8, 0.8)
	_fuite = _fuite.lerp(fuite, 0.6)


func habiller(veste: Color, pantalon: Color, casque: Color, ski: Color) -> void:
	_couleurs = [veste, pantalon, casque, ski]
	teintes = Silhouettes.teintes(veste, pantalon, casque, ski)


## Donne à un modèle animé les couleurs de la silhouette ; vêtements sans marque, matériel du catalogue.
func vetir(m: SkierModel) -> void:
	m.board = s.board
	var skis := SkierGear.articles("ski")
	var bottes := SkierGear.articles("chaussure")
	m.wear({"veste": "arcteryx_sabre", "pantalon": "arcteryx_sabre_pant_noir", "casque": "atomic_four",
		"ski": skis[graine % skis.size()].id, "chaussure": bottes[graine % bottes.size()].id})
	var c: Array = _couleurs.map(func(x: Color) -> String: return x.to_html(false))
	SkierGear.veste(m._mat("VesteSobre"), {"couleurs": [c[0], c[1], c[0]], "coupe": graine % 2})
	SkierGear.colorie(m._mat("PantalonSobre"), {"pantalon": c[1], "genou": _couleurs[1].darkened(0.2).to_html(false)})
	SkierGear.colorie(m._mat("CasqueLisse"), {"casque": c[2], "decor": _couleurs[2].darkened(0.3).to_html(false)})


func montrer(dt: float) -> void:
	if model:
		model.pose_from(s, c, dt)
