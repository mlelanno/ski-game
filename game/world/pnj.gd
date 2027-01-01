class_name Pnj
extends RefCounted
## Un skieur non-joueur. La courbure de sa trajectoire varie continûment d'un virage à l'autre ; la vitesse vient de
## la pente, des frottements et d'un freinage borné. L'inclinaison en découle (tan φ = v² / (R g)), SkierModel anime.

const G := 9.81
const PAS := 8.0               ## mètres entre deux points d'une trace
const GLISSE := 0.045          ## frottement des skis à plat
const AIR := 0.0036            ## traînée rapportée à la masse

enum Arret { NON, CHERCHE, FREINE, POSE }

## Une ligne à descendre : axe d'une vraie piste, ou ligne de pente hors piste.
class Trace:
	var pts := PackedVector2Array()
	var demi := 12.0           ## demi-largeur skiable
	var niveau := "bleue"
	var nom := ""
	var eclairee := false      ## ouverte le soir
	var chemin := false        ## liaison étroite : on suit la ligne sans enchaîner de virages
	var ensuite: Array = []    ## [Trace, point] au bout du chemin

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
var cote := 1.0                ## côté du virage en cours, > 0 à droite
var rayon := 14.0              ## rayon voulu (m)
var angle := 1.0               ## écart à la pente où l'on change de carre (rad)
var croisiere := 9.0           ## vitesse voulue (m/s)
var attente := 0.0             ## secondes d'arrêt restantes
var arret := Arret.NON
var arrive := false            ## au bout de sa descente, à l'arrêt
var invite := false
var file: Lift                 ## remontée dont il rejoint la file
var suivi: Pnj                 ## élève : son moniteur
var rang := 0.0                ## élève : distance derrière lui, le long de sa trace
var sillage := PackedVector2Array()   ## moniteur : derniers points, un par mètre
var voie := 0.0                ## décalage voulu en travers de la piste, > 0 à droite
var graine := 0
var ecart := Vector3.ZERO      ## où il était en prenant la perche, par rapport à sa place
var _qui := {}                 ## nom, pays, âge : demandés une fois, gardés
var taille := 1.0              ## enfants plus petits
var teintes := Vector3.ZERO    ## couleurs codées pour les silhouettes
var dette := 0.0               ## temps écoulé depuis la dernière pose, et place à ce moment
var vu := Vector3.ZERO
var retard := 0.0              ## temps écoulé depuis le dernier pas de calcul
var geste := Callable()        ## épreuves : retouche la posture juste avant de la montrer
var bloque := 0.0              ## temps passé à l'arrêt
var v := 0.0
var courbe := 0.0              ## courbure (1/m), > 0 à droite
var biais := 0.0               ## angle des skis par rapport au déplacement : dérapage
var releve := 0.0              ## s : il vient de quitter son siège, encore accroupi
var _dcourbe := 0.0
var _couleurs: Array[Color] = []
var _tient := 0.0              ## temps de traversée entre deux virages
var _souffle := 60.0           ## temps avant la prochaine pause
var _ordre := NAN              ## courbure imposée pour éviter quelqu'un
var lance := false             ## élan du départ : il patine quelle que soit la pente
var en_course := false         ## engagé dans une épreuve : ligne directe, frottements et poussée du joueur
var air := AIR
var glisse := GLISSE
var _prudence := 0.0           ## 0 à 1 : freiner, la voie est prise
var _pense := 0.0
var _bord := 1.0
var _temps := 0.0
var _vy := 0.0
var _tour := 0.0               ## rotation en l'air
var _vrille := 0.0             ## durée du saut si les skis partent en travers
var _figure := 9.0
var _chute := 0.0              ## écart à la ligne de pente, > 0 à droite
var _cherche := 0.0            ## temps laissé pour gagner le bord
var assis := false             ## sur un siège, ou tiré par un téléski
var tire := false
var siege := Transform3D.IDENTITY
var fondu := 1.0               ## passage d'une pose à l'autre : s'asseoir, se lever
var _poses: Array[Transform3D] = []
var _saut := 0.0               ## hauteur quittée au début du passage
var perche: Array[Vector3] = []  ## tiré : bas et haut de la tige de son téléski
var _elan := Vector3.ZERO      ## vitesse d'un corps renversé


func regler(n: float, genre := "") -> void:
	niveau = clampf(n, 0.0, 1.0)
	style = genre.to_lower()
	var alea := fposmod(graine * 0.137, 1.0)
	croisiere = _table([2.9, 4.8, 9.2, 11.4, 14.2, 17.0]) * (0.92 + 0.16 * alea)
	rayon = _table([7.5, 8.5, 10.5, 13.0, 15.0, 18.0]) * (0.9 + 0.2 * fposmod(graine * 0.71, 1.0))
	angle = _table([1.30, 1.18, 1.0, 0.92, 0.88, 0.80])
	if niveau > 0.72 and ("slalom" in style or "freeride" in style or (style == "" and alea < 0.55)):
		rayon *= 0.62                      # virages courts, dans la ligne de pente
		angle = 0.72
		croisiere = minf(croisiere, 14.0)
	_souffle = randf_range(20.0, 90.0)
	_temps = alea * 40.0
	cote = 1.0 if graine % 2 else -1.0


## Lit une table de six valeurs, du débutant à l'expert.
func _table(t: Array) -> float:
	var x := niveau * 5.0
	var i := mini(int(x), 4)
	return lerpf(t[i], t[i + 1], x - i)


## Pose le skieur au point `i` de la trace.
func poser(t: Trace, i: int, lance := true) -> void:
	trace = t
	k = clampi(i, 0, t.pts.size() - 2)
	arrive = false
	attente = 0.0
	arret = Arret.NON
	var d := t.sens(k)
	voie = clampf(voie, -t.demi * 0.45, t.demi * 0.45)
	var p := t.pts[k] - d.orthogonal() * voie
	d = d.rotated(cote * angle * randf_range(-0.6, 0.6)) if lance else d
	placer(Vector3(p.x, 0.0, p.y), Vector3(d.x, 0.0, d.y))
	v = croisiere * 0.8 if lance else 0.0


func placer(p: Vector3, cap: Vector3) -> void:
	s.yaw = atan2(-cap.x, -cap.z)
	s.pos = Vector3(p.x, foule.sol(p.x, p.z), p.z)
	s.view_pos = s.pos
	s.view_yaw = s.yaw
	s.normal = foule.station.normal_at(p.x, p.z)
	s.airborne = false
	s.vel = Vector3.ZERO
	courbe = 0.0
	_dcourbe = 0.0
	biais = 0.0
	_vy = 0.0
	_tour = 0.0
	_ordre = NAN


## Avance de `dt` secondes. `joueur` : ce qu'il faut laisser passer.
func avancer(dt: float, joueur: Vector3) -> void:
	if _a_terre(dt):
		return
	_temps += dt
	var ici := Vector2(s.pos.x, s.pos.z)
	while k < trace.pts.size() - 2 and (ici - trace.pts[k + 1]).dot(trace.sens(k)) > 0.0:
		k += 1
	if trace.reste(k) < (PAS * 1.5 + v if file == null else 3.0) and suivi == null and not arrive and arret == Arret.NON:
		_enchainer(ici)
	# --- où en est-on par rapport à l'axe de la piste
	var axe := trace.sens(mini(k + 1 + int(v * 0.6 / PAS), trace.pts.size() - 2))
	var lat := -(ici - trace.pts[k]).dot(trace.sens(k).orthogonal())
	var large := minf(absf(voie), trace.demi * 0.85) * signf(voie)
	var visee := clampf((large - lat) / (rayon * 1.6 + 5.0 + v * float(en_course)), -0.6, 0.6)
	var cap_axe := atan2(-axe.x, -axe.y)
	var ecart := wrapf(cap_axe - s.yaw, -PI, PI) - visee      # > 0 : tourné à droite de la direction voulue
	var f := Vector2(-sin(s.yaw), -cos(s.yaw))
	var n := s.normal
	var pente := (n.x * f.x + n.z * f.y) / maxf(n.y, 0.3)      # > 0 : on descend
	var pente_axe := (n.x * axe.x + n.z * axe.y) / maxf(n.y, 0.3)
	_chute = wrapf(atan2(-n.x, -n.z) - s.yaw, -PI, PI) if Vector2(n.x, n.z).length() > 0.03 else ecart + visee
	var plat := smoothstep(0.075, 0.035, pente_axe)
	_pense -= dt
	if lance:                                 # au départ d'une course, chacun tient son couloir
		_ordre = NAN
		_prudence = 0.0
	elif _pense < 0.0 and not s.airborne and arret != Arret.POSE:
		_pense = 0.2
		_regarder(ici, f, joueur)
	# --- courbure et vitesse voulues
	var tient := lerpf(0.36, 1.28, niveau)                    # tangente de l'inclinaison la plus forte tenue
	var courbe_max := minf(1.0 / minf(rayon, 7.0), G * tient / maxf(v * v, 1.0))
	var voulue := 0.0
	var cible := croisiere
	var poids := 1.0
	if suivi:
		var but := suivi._point_suivi(rang)
		var vers := but - ici
		var a := wrapf(s.yaw - atan2(-vers.x, -vers.y), -PI, PI)
		voulue = 2.0 * sin(a) / maxf(vers.length(), 1.5)
		cible = clampf(suivi.v + (vers.length() - 1.5) * 0.7, 0.0, 7.0)
		if vers.length() < 1.4 and suivi.v < 0.3:
			cible = 0.0
	elif arret == Arret.FREINE or arret == Arret.POSE:
		cible = 0.0
		var fin := _bord * 1.35 - _chute                      # finir en travers de la pente
		voulue = clampf(fin, -1.0, 1.0) * courbe_max * 0.8
		poids = 0.0
	else:
		if trace.chemin or plat > 0.99 or en_course:
			voulue = clampf(-2.0 * sin(clampf(ecart, -1.5, 1.5)) / (3.5 + v * 0.8), -courbe_max, courbe_max)
		else:
			voulue = lerpf(_virage(dt, ecart, lat, courbe_max), -2.0 * sin(clampf(ecart, -1.5, 1.5)) / (4.0 + v), plat)
		if not en_course:
			cible = lerpf(cible, minf(cible, lerpf(2.0, 4.6, niveau)), plat)
		if trace.chemin:
			cible = minf(cible, 4.2)
	if not is_nan(_ordre):
		voulue = _ordre
	cible *= 1.0 - (0.1 if en_course else 0.85) * _prudence
	_pauses(dt, lat, ecart + visee)
	# --- la carre bascule sans à-coup : ressort amorti sur la courbure
	var w := lerpf(3.0, 6.2, niveau) * (1.25 if rayon < 10.0 else 1.0)
	if not s.airborne:
		_dcourbe += (w * w * (voulue - courbe) - 2.0 * w * _dcourbe) * dt
		courbe = clampf(courbe + _dcourbe * dt, -courbe_max * 1.15, courbe_max * 1.15)
	s.turn = courbe * v if not s.airborne else 0.0
	if v < 1.6 and cible > 0.5 and not s.airborne:            # au départ, on tourne à petits pas
		s.turn += clampf(-ecart, -0.8, 0.8) * (1.0 - v / 1.6) * poids
	s.yaw = wrapf(s.yaw - s.turn * dt, -PI, PI)
	# --- gravité, frottements, freinage
	var acc := G * (pente - glisse) / sqrt(1.0 + pente * pente) - air * v * v
	var frein := 0.0
	if not s.airborne:
		var fort := lerpf(2.8, 5.0, niveau)
		if arret == Arret.FREINE:
			frein = fort
		else:
			frein = clampf((v - cible) * 1.5, 0.0, fort)
		if cible < 0.1 and v < 0.6:
			frein = maxf(frein, acc + 1.5)
		acc -= frein
		if en_course:                         # le patineur, avec les règles du joueur
			s.pushing = float(lance or v < minf(cible, Tuning.PUSH_END.y - 0.8) and acc < lerpf(1.6, 0.45, smoothstep(4.0, 9.0, v)) + 0.15 * s.pushing)
			acc += s.pushing * minf(Tuning.PUSH_FORCE, Tuning.PUSH_POWER / maxf(v, 1.0)) * (1.0 - smoothstep(Tuning.PUSH_END.x, Tuning.PUSH_END.y, v)) * Gait.skate_beat(s.push_phase)
		else:
			s.pushing = float(cible > 0.5 and pente < 0.10 and v < minf(cible, 4.5) - 0.2)
			if s.pushing > 0.0:
				acc += 2.0 * Gait.skate_beat(s.push_phase) * clampf(cible - v, 0.0, 1.0) + maxf(-acc, 0.0)
	v = maxf(v + acc * dt, 0.0)
	# --- déplacement
	var p := s.pos + Vector3(f.x, 0.0, f.y) * v * maxf(n.y, 0.5) * dt
	var bute := foule.obstacle(p, 0.45)
	if bute != Vector3.ZERO:
		p += bute
		p += foule.obstacle(p, 0.40)            # entre deux volumes, sortir aussi du second
		var face := absf(f.dot(Vector2(bute.x, bute.z).normalized()))      # de biais il frotte, de face il s'arrête
		v *= exp(-(lerpf(0.4, 8.0, face) if en_course else 4.0) * dt)
	if en_course:                               # ni à travers le joueur
		var vers := Vector3(p.x - joueur.x, 0.0, p.z - joueur.z)
		if vers.length() < 0.9 and vers.length() > 0.01 and absf(p.y - joueur.y) < 1.7:
			p += vers.normalized() * (0.9 - vers.length())
		for autre: Pnj in foule._invites.values():      # ni les uns à travers les autres : chacun cède sa part
			if autre == self or not autre.en_course or autre.s.fall_timer > 0.0:
				continue
			vers = Vector3(p.x - autre.s.pos.x, 0.0, p.z - autre.s.pos.z)
			if vers.length() < 0.9 and absf(p.y - autre.s.pos.y) < 1.7:
				p += (vers.normalized() if vers.length() > 0.01 else Vector3(f.y, 0.0, -f.x)) * (0.9 - vers.length()) * 0.6
	s.normal = n.lerp(foule.station.normal_at(p.x, p.z), 1.0 - exp(-10.0 * dt)).normalized()
	p.y = _hauteur(dt, foule.sol(p.x, p.z), pente)
	s.vel = (p - s.pos) / maxf(dt, 0.001)
	s.vel = s.vel.limit_length(v * 1.1 + absf(_vy) + 0.01)
	s.pos = p
	s.view_pos = p
	if suivi == null and rang < 0.0:
		_laisser(ici)
	_tenue(dt, frein, pente, voulue * rayon)
	_patiner(dt)


## Où sont les skis : en patinant, chacun son tour glisse et pousse (Gait, le même que pour le joueur).
func _patiner(dt: float) -> void:
	var patine := s.pushing > 0.5 and v > 0.3 and not s.airborne and not s.board
	if patine or model:
		s.gait.advance(dt, s.pos, s.yaw, v, s.normal, Gait.Kind.SKATE if patine else Gait.Kind.STAND)
		s.gait.marks.clear()
	if patine:
		s.push_phase = s.gait.phase


## Épaule contre épaule avec le joueur : il s'écarte du côté `n`, perd un peu d'élan et change de ligne.
func epaule(n: Vector3, loin: float, fort: float) -> void:
	s.pos += n * loin
	v *= 1.0 - clampf(fort * 0.03, 0.02, 0.12)
	voie = clampf(voie - Vector2(n.x, n.z).dot(trace.sens(k).orthogonal()) * 0.8, -trace.demi * 0.8, trace.demi * 0.8)


## Percuté à la vitesse `choc`, dont il prend la part `part` ; `haut` : ce qui le soulève. Faux s'il est déjà à terre
## ou sur un siège.
func renverser(choc: Vector3, part: float, haut: float) -> bool:
	if s.fall_timer > 0.0 or (assis and not tire):
		return false
	foule.tombe(self)
	var plat := Vector3(choc.x, 0, choc.z)
	_elan = Vector3(s.vel.x, 0, s.vel.z) * (1.0 - part) + plat * part
	_vy = clampf(plat.length() * haut, 0.0, 3.2)
	s.airborne = _vy > 0.6
	_vy += _pente_elan()
	s.air_time = 0.0
	s.fall_impact = plat
	s.fall_timer = 2.6 + Tuning.RISE_TIME
	s.fall_age = 0.0
	var droite := Vector3(cos(s.view_yaw), 0, -sin(s.view_yaw))
	s.fall_side = signf(plat.dot(droite) + 0.001)
	s.vel = _elan + Vector3.UP * _vy
	s.solids = foule.solids
	fondu = 1.0
	v = 0.0
	courbe = 0.0
	_dcourbe = 0.0
	_tour = 0.0
	releve = 0.0
	return true


## Vitesse verticale qui garde l'élan au ras de la pente.
func _pente_elan() -> float:
	var n := foule.station.normal_at(s.pos.x, s.pos.z)
	return -(n.x * _elan.x + n.z * _elan.z) / maxf(n.y, 0.3)


## À terre devant une voiture : sorti de `d`, il part avec l'élan qu'elle lui donne.
func ecarter(d: Vector3, elan: Vector3) -> void:
	s.pos += d
	s.view_pos = s.pos
	_elan = elan


## À terre : il glisse, s'arrête, puis se relève et reprend sa route où il est. Vrai tant que cela dure.
func _a_terre(dt: float) -> bool:
	if s.fall_timer <= 0.0:
		return false
	s.fall_age += dt
	if s.fall_timer > Tuning.RISE_TIME or _elan.length() < 1.0:
		s.fall_timer = maxf(s.fall_timer - dt, 0.0)
	var p := s.pos + _elan * dt
	var bute := foule.obstacle(p, 0.35)
	if bute != Vector3.ZERO:
		p += bute
		var n := bute.normalized()
		_elan -= n * minf(_elan.dot(n), 0.0) * 1.1
	var y := foule.sol(p.x, p.z)
	if s.airborne:
		_vy -= G * dt
		p.y = maxf(s.pos.y + _vy * dt, y)
		s.airborne = p.y > y
	else:
		p.y = y
		_elan = _elan.move_toward(Vector3.ZERO, 6.0 * dt)
		_vy = _pente_elan()
	s.vel = _elan + Vector3.UP * _vy
	s.normal = s.normal.lerp(foule.station.normal_at(p.x, p.z), 1.0 - exp(-8.0 * dt)).normalized()
	s.pos = p
	s.view_pos = p
	s.lean = 0.0
	s.edge = 0.0
	s.pushing = 0.0
	s.plow = 0.0
	s.leg = 0.0
	s.gait.advance(dt, p, s.yaw, 0.0, s.normal, Gait.Kind.WALK if s.mode == Skier.Mode.MARCHE else Gait.Kind.STAND)
	s.gait.marks.clear()
	return true


## Fin de trace : la suite de la piste, la file d'une remontée, ou l'arrêt.
func _enchainer(ici: Vector2) -> void:
	var t: Array = trace.ensuite if not trace.ensuite.is_empty() else (foule.suite(trace, ici) if file == null else [])
	if t.is_empty() and file == null and not invite:
		t = foule.files.accueillir(self)
	if t.is_empty():
		arret = Arret.FREINE
		attente = 1e9
		_bord = signf(courbe) if absf(courbe) > 0.01 else cote
		return
	trace = t[0]
	k = t[1]
	voie = clampf(voie, -trace.demi * 0.45, trace.demi * 0.45)


## Virages enchaînés : on tourne d'un côté jusqu'à l'angle voulu, on traverse un peu, on change de carre.
func _virage(dt: float, ecart: float, lat: float, courbe_max: float) -> float:
	var place := trace.demi * (0.95 if niveau > 0.3 else 0.85)
	var ferme := angle + clampf((v - croisiere) * 0.07, -0.22, 0.30)       # trop vite : on ferme davantage
	ferme = minf(ferme, acos(clampf(1.0 - place * 0.9 / rayon, -0.2, 1.0)))
	if _tient > 0.0:
		_tient -= dt
		if _tient <= 0.0 or lat * cote > place * 0.6:
			_tient = 0.0
			cote = -cote
			return cote / rayon
		return 0.0
	if ecart * cote > ferme or (lat * cote > place * 0.8 and ecart * cote > 0.12):
		var longue := lerpf(2.6, 0.0, smoothstep(0.05, 0.42, niveau)) * randf_range(0.5, 1.2)
		if longue > 0.15 and lat * cote < place * 0.5:
			_tient = longue
			return 0.0
		cote = -cote
	return cote * minf(1.0 / rayon, courbe_max)


## Pauses : on gagne le bord, on dérape, on regarde, on repart quand l'amont est libre.
func _pauses(dt: float, lat: float, ecart: float) -> void:
	match arret:
		Arret.NON:
			_souffle -= dt
			if _souffle < 0.0 and suivi == null and not invite and not trace.chemin and not s.airborne:
				_souffle = randf_range(45.0, 130.0) * lerpf(0.7, 1.4, niveau)
				attente = randf_range(5.0, 16.0)
				arret = Arret.CHERCHE
				_bord = signf(lat) if absf(lat) > 1.0 else cote
				voie = _bord * trace.demi * 0.85
				_pense = 0.0
				_vy = 0.0
				_cherche = 7.0
		Arret.CHERCHE:
			_cherche -= dt
			if _cherche < 0.0 or lat * _bord > trace.demi * 0.55:
				arret = Arret.FREINE
				_bord = signf(ecart) if absf(ecart) > 0.2 else _bord
		Arret.FREINE:
			if v < 0.12:
				arret = Arret.POSE
				v = 0.0
				courbe = 0.0
				_dcourbe = 0.0
				arrive = attente > 1e6
		Arret.POSE:
			v = 0.0
			attente -= dt
			if attente < 0.0 and foule.amont_libre(self):
				arret = Arret.NON
				cote = -_bord
				voie = clampf(randf_range(-1.0, 1.0) * trace.demi * 0.4, -8.0, 8.0)


## Ce que lit le corps : inclinaison d'équilibre, dérapage, chasse-neige, regard, flexion.
func _tenue(dt: float, frein: float, pente: float, lecture: float) -> void:
	var mou := 1.0 - exp(-7.0 * dt)
	var debutant := smoothstep(0.30, 0.16, niveau) * float(not s.board)
	var but := 0.0
	if arret == Arret.FREINE:
		but = clampf(_bord * 1.5 - _chute, -1.3, 1.3) * (1.0 - debutant) if v > 0.4 else biais
	elif arret != Arret.POSE and v > 1.5:
		var fort := minf(absf(courbe) * rayon, 1.0)
		but = signf(courbe) * fort * (1.0 - debutant) * (lerpf(0.26, 0.03, smoothstep(0.35, 0.85, niveau)) + clampf(frein * 0.07, 0.0, 0.3))
	biais = lerpf(biais, but, 1.0 - exp(-(4.5 if arret == Arret.FREINE else 6.0) * dt))
	if arret == Arret.POSE and absf(biais) > 0.001:           # arrêté, le corps et les skis ne font plus qu'un
		s.yaw = wrapf(s.yaw - biais, -PI, PI)
		biais = 0.0
	s.view_yaw = wrapf(s.yaw - biais + _tour, -PI, PI)
	var phi := atan(v * v * courbe / G)
	if arret == Arret.FREINE:
		phi += signf(biais) * 0.42 * absf(sin(biais)) * smoothstep(0.3, 4.0, v)
	s.lean = lerpf(s.lean, clampf(phi, -0.95, 0.95), 1.0 - exp(-14.0 * dt))
	s.edge = clampf(s.lean / 0.75, -1.0, 1.0)
	s.load_ = 1.0 / maxf(cos(s.lean), 0.5)
	s.plow = lerpf(s.plow, debutant * smoothstep(0.03, 0.08, absf(s.normal.x) + absf(s.normal.z)) * (0.72 + 0.09 * minf(frein, 3.0)) * smoothstep(0.3, 1.5, v), mou)
	s.balance = 1.0 - 0.14 * debutant * smoothstep(1.0, 4.0, v)
	s.braking = 0.0
	# flexion dans le virage, extension au changement de carre
	releve = maxf(releve - dt, 0.0)
	s.leg = 0.05 - 0.11 * minf(absf(courbe) * rayon, 1.0) * niveau - 0.36 * smoothstep(0.0, 0.7, releve)
	s.crouch = (0.45 if "course" in style or "géant" in style else 0.10 * niveau) * smoothstep(9.0, 16.0, v)
	if arret == Arret.POSE or v < 0.4:      # on regarde la piste, puis l'amont avant de repartir
		var tete := 1.5 * sin(_temps * 0.45 + graine) * smoothstep(0.1, 0.6, absf(sin(_temps * 0.21 + graine * 0.7)))
		if attente < 1.8 and arret == Arret.POSE:
			tete = _bord * 2.0
		c.steer = lerpf(c.steer, tete, 1.0 - exp(-3.0 * dt))
	else:
		c.steer = lerpf(c.steer, clampf(lecture, -1.0, 1.0) * 0.8, mou)


## Hauteur des skis ; un invité freestyle s'offre un petit saut de temps en temps.
func _hauteur(dt: float, y: float, pente: float) -> float:
	_figure -= dt
	if not s.airborne:
		if not invite or _figure > 0.0 or v < 9.0 or niveau < 0.75 or pente < 0.12 or arret != Arret.NON:
			return y
		_figure = randf_range(12.0, 30.0)
		s.airborne = true
		s.air_time = 0.0
		var elan := randf_range(2.6, 4.2)
		_vy = elan - v * pente
		_vrille = 2.0 * elan / G if "freestyle" in style and randf() < 0.7 else 0.0
		return y
	s.air_time += dt
	_vy -= G * dt
	var h := s.pos.y + _vy * dt
	if _vrille > 0.0:                          # trop court pour un tour : skis en travers, puis dans l'axe
		_tour = 1.25 * sin(PI * smoothstep(0.0, 1.0, s.air_time / _vrille))
	if h <= y:
		s.airborne = false
		_vy = 0.0
		_tour = 0.0
		return y
	return h


## Regarde deux secondes devant : le virage prévu passe-t-il ? Sinon l'autre côté, tout droit, ou on freine.
## Priorité à l'aval : on ne s'occupe que de ce qui est devant.
func _regarder(ici: Vector2, f: Vector2, joueur: Vector3) -> void:
	_prudence = move_toward(_prudence, 0.0, 0.25)
	var gens := foule.voisins(self, joueur, f, 8.0 + v * 2.2)
	if trace.chemin:                          # liaison étroite : on suit, sans coller à celui de devant
		_ordre = NAN
		for g in gens:
			var d := Vector2(g.x, g.y) - ici
			if d.length() < 2.2 and d.dot(f) > 0.5 and absf(d.dot(f.orthogonal())) < 0.6 and Vector2(g.z, g.w).dot(f) < v:
				_prudence = 0.8
		return
	var plan := courbe if is_nan(_ordre) else _ordre
	if _gene(ici, plan, gens) == 0.0:
		_ordre = NAN
		return
	var serre := minf(1.0 / minf(rayon, 9.0), G * lerpf(0.36, 1.2, niveau) / maxf(v * v, 1.0))
	var mieux := INF
	for essai: float in [0.0, -cote * serre, cote * serre]:
		var g := _gene(ici, essai, gens) + absf(essai - courbe) * 0.05
		if g < mieux:
			mieux = g
			_ordre = essai
	if absf(_ordre) > 0.001:
		cote = signf(_ordre)
		_tient = 0.0
	if mieux > 0.5:
		_prudence = minf(_prudence + 0.55, 1.0)


func _gene(ici: Vector2, essai: float, gens: Array[Vector4]) -> float:
	var total := 0.0
	var yaw := s.yaw
	var p := ici
	var vite := maxf(v, 1.5)
	var t := 0.0
	for pas: float in [0.35, 0.45, 0.6, 0.6]:
		yaw -= essai * vite * pas * 0.5
		p += Vector2(-sin(yaw), -cos(yaw)) * vite * pas
		yaw -= essai * vite * pas * 0.5
		t += pas
		for g in gens:
			var d := (p - Vector2(g.x, g.y) - Vector2(g.z, g.w) * t).length()
			if d < 2.1:
				total += (2.3 - d) / t
		if foule.obstacle(Vector3(p.x, foule.station.height_at(p.x, p.y), p.y), 1.1) != Vector3.ZERO:
			total += 1.5 / t
	return total


## Le moniteur se souvient d'où il est passé.
func _laisser(ici: Vector2) -> void:
	if sillage.is_empty() or sillage[-1].distance_to(ici) > 1.0:
		sillage.append(ici)
		if sillage.size() > 60:
			sillage.remove_at(0)


func _point_suivi(recul: float) -> Vector2:
	var i := sillage.size() - 1 - int(recul)
	if i < 0:
		return sillage[0] if not sillage.is_empty() else Vector2(s.pos.x, s.pos.z)
	return sillage[i]


func habiller(veste: Color, pantalon: Color, casque: Color, ski: Color) -> void:
	_couleurs = [veste, pantalon, casque, ski]
	teintes = Silhouettes.teintes(veste, pantalon, casque, SkierGear.teinte("ski", SkierGear.articles("ski")[graine % SkierGear.articles("ski").size()].id))


## Donne à un modèle animé les couleurs de la silhouette ; vêtements sans marque, matériel du catalogue.
func vetir(m: SkierModel) -> void:
	m.board = s.board
	m.porte = true
	var skis := SkierGear.articles("ski")
	var bottes := SkierGear.articles("chaussure")
	m.wear({"veste": "arcteryx_sabre", "pantalon": "arcteryx_sabre_pant_noir", "casque": "atomic_four",
		"ski": skis[graine % skis.size()].id, "chaussure": bottes[graine % bottes.size()].id})
	var c: Array = _couleurs.map(func(x: Color) -> String: return x.to_html(false))
	SkierGear.veste(m._mat("VesteSobre"), {"couleurs": [c[0], c[1], c[0]], "coupe": graine % 2})
	SkierGear.colorie(m._mat("PantalonSobre"), {"pantalon": c[1], "genou": _couleurs[1].darkened(0.2).to_html(false)})
	SkierGear.colorie(m._mat("CasqueLisse"), {"casque": c[2], "decor": _couleurs[2].darkened(0.3).to_html(false)})
	SkierGear.colorie(m._mat(m._worn.gant.forme), {"gant": "1d1e21", "decor": "33363b"})      # comme les silhouettes
	SkierGear.colorie(m._mat(m._worn.masque.forme), {"ecran": "94652f"})


## Commence à passer en douceur à une autre pose ; `saut` : hauteur entre l'ancienne origine et la nouvelle.
func passer(saut: float) -> void:
	fondu = 0.0
	_saut = saut
	_poses.clear()
	if model:
		for n in _pieces():
			_poses.append(n.transform)
		for i in model._skeleton.get_bone_count():
			_poses.append(model._skeleton.get_bone_pose(i))


func _pieces() -> Array[Node3D]:
	var out: Array[Node3D] = [model._plank]
	out.append_array(model._skis)
	out.append_array(model._poles)
	return out


## Hauteur ajoutée aux pieds pendant le passage.
func elan() -> float:
	return _saut * (1.0 - smoothstep(0.0, 1.0, fondu))


func montrer(dt: float) -> void:
	if model == null:
		return
	if geste.is_valid():
		geste.call(dt)
	if assis:
		model.perche.assign(perche if tire else [])
		model.pose_seated(siege, tire)
	else:
		model.pose_from(s, c, dt)
	model.position.y += elan()
	if fondu < 1.0 and not _poses.is_empty():
		var a := smoothstep(0.0, 1.0, fondu)
		var i := 0
		for n in _pieces():
			n.transform = _poses[i].interpolate_with(n.transform, a)
			i += 1
		for b in model._skeleton.get_bone_count():
			model._skeleton.set_bone_pose(b, _poses[i + b].interpolate_with(model._skeleton.get_bone_pose(b), a))


## Allure et geste de la silhouette qui remplace le modèle au loin.
func allure(temps: float) -> Vector2:
	if fondu < 1.0 and not tire:
		var a := smoothstep(0.0, 1.0, fondu) * 2.0 - 1.0
		return Vector2(Silhouettes.ASSEOIR, a if assis else -a)
	if assis and tire:
		return Vector2(Silhouettes.DEBOUT_SURF if s.board else Silhouettes.TIRE, sin(temps * 0.5 + graine))
	if assis:
		return Vector2(Silhouettes.ASSIS_SURF if s.board else Silhouettes.ASSIS, sin(temps * 0.35 + graine))
	if v < 0.35 or (s.pushing < 0.5 and v < 0.8):
		return Vector2(Silhouettes.DEBOUT_SURF if s.board else Silhouettes.DEBOUT, clampf(-c.steer * 0.7, -1.0, 1.0))
	if s.pushing > 0.5 and not s.board:
		return Vector2(Silhouettes.POUSSE, sin(s.push_phase * TAU))
	if s.plow > 0.35:
		return Vector2(Silhouettes.CHASSE, clampf(s.lean * 4.0, -1.0, 1.0))
	return Vector2(Silhouettes.SURF if s.board else Silhouettes.SKI, clampf(s.lean / 0.72, -1.0, 1.0))


## Qui c'est : toujours la même personne pour une même graine.
func identite() -> Dictionary:
	if _qui.is_empty():
		_qui = Identites.pnj(graine, str(foule.station.id), str(foule.station.doc.get("country", "")))
		if taille < 0.95:
			_qui.age = 6 + graine % 6
	return _qui
