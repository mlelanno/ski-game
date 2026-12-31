class_name Motoneige
extends Engin
## Ski-Doo Summit X 850 E-TEC, chenille de 165 pouces (cotes et source : data/materiel.json).
## Le moteur pousse la chenille, la chenille pousse la neige : tout le reste (patinage, élan qu'il
## faut garder en poudreuse, enlisement, dérapage) vient de l'écart entre leurs deux vitesses.
## Forces en newtons, x = avant du tapis de neige, neige = [plume, damée, glace] comme dans tuning.gd.

const G := 9.81
const MASSE := 320.0             ## machine pleine, pilote et sac
const BANDE := 60.0              ## masse équivalente de la chenille et du moteur
const PUISSANCE := 57000.0       ## à la chenille (W) : 165 ch, moins la courroie et la transmission
const POUSSEE := 4600.0          ## poussée maximale, courroie en prise courte
const PRISE := [0.86, 0.86, 0.32] ## adhérence de la chenille
const TENUE := [0.86, 0.92, 0.26] ## tenue de côté (g)
const TRAINEE := 0.54            ## ½ rho S Cx
const ROULE := 250.0             ## frottement des glissières et des skis
const FREIN := 0.78              ## (g)
const RECUL := 4.5               ## marche arrière (m/s)
const EMPATTEMENT := 1.9         ## du milieu de la chenille aux skis
const BRAQUAGE := 0.55
const AVANT := 0.80              ## appuis du châssis, à partir du milieu (m)
const ARRIERE := 1.25
const VOIE := 0.43
const DETENTE := 0.12            ## débattement avant que la chenille quitte la neige
const COUCHE := 0.75             ## gîte (rad) d'où elle ne revient pas
const CHOC := Vector2(13.0, 22.0) ## réception qui jette le pilote, puis qui tue (m/s)
const CHOC_MUR := Vector2(9.0, 20.0) ## obstacle qui éjecte le pilote, puis qui tue (m/s)
const COINCEE := 0.34            ## profondeur du trou où la chenille ne mord plus
const CRAMPONS := 47             ## 165 pouces au pas de 3,5

var bande := 0.0                 ## vitesse de la chenille (m/s)
var trou := 0.0                  ## neige creusée sous la chenille (m)
var bascule := 0.0               ## gîte ajoutée au terrain, vers la chute (rad)
var assiette := 0.0              ## nez en l'air (rad)
var roulis := 0.0                ## à droite (rad)
var couchee := false             ## sur le flanc, à relever

var _sol := 0.0
var _pente := 0.0
var _devers := 0.0
var _n := Vector3.UP
var _va := 0.0                   ## vitesse de tangage en l'air
var recule := false              ## marche arrière enclenchée
var bute := 0.0                  ## temps passé gaz ouverts contre un obstacle (s)

var _arret := 0.0
var _frein_avant := false
var _bip := AudioStreamPlayer.new()
var _bip_t := 0.0
var _pilote := 0.0
var _debout := 0.0
var _carre := 0.0                ## machine couchée sur sa carre en poudreuse (rad)
var _trace := 0.0
var _tour := 0.0                 ## avance de la chenille, en mètres
var _amorti := 0.0
var _amorti_v := 0.0
var _saut_avant := false

var _corps := Node3D.new()
var _guidon: MeshInstance3D
var _skis: Array[MeshInstance3D] = []
var _crampons := MultiMesh.new()
var _contour := PackedVector3Array()   ## (z, y, distance) le long de la chenille
var _long := 0.0
var _phare := SpotLight3D.new()


func _init() -> void:
	nom = "Motoneige"
	camera = Vector2(1.3, 0.35)
	_corps.rotation.y = PI
	add_child(_corps)
	var mat := Modeles.matiere([Palette.WOOD_NEW], [Palette.VERMILION], Vector2(-1.0, 1e9), "objets")
	piece(&"moto_corps", _corps, mat)
	piece(&"moto_chenille", _corps, mat)
	_guidon = piece(&"moto_guidon", _corps, mat)
	_guidon.position = Vector3(0, 1.06, 0.33)
	for k: float in [-1.0, 1.0]:
		_skis.append(piece(&"moto_ski", _corps, mat))
		_skis[-1].position = Vector3(k * 0.415, 0.0, 0.745)
		var flanc := Basis(Vector3(0, 0, -k), Vector3.UP, Vector3(k, 0, 0))
		marque("SUMMIT X", _corps, Transform3D(flanc * Basis(Vector3.BACK, -0.05 * k), Vector3(k * 0.232, 0.60, -0.95)), 0.075, Palette.INK)
		marque("SKI-DOO", _corps, Transform3D(flanc, Vector3(k * 0.417, 0.76, 0.42)), 0.055, Palette.PAPER)
	_ceinture()
	_crampons.transform_format = MultiMesh.TRANSFORM_3D
	_crampons.mesh = Modeles.mesh(&"moto_crampon")
	_crampons.instance_count = CRAMPONS
	var m := MultiMeshInstance3D.new()
	m.multimesh = _crampons
	m.material_override = mat
	_corps.add_child(m)
	_phare.position = Vector3(0, 0.95, 1.1)
	_phare.rotation = Vector3(-0.10, PI, 0)
	_phare.spot_range = 70.0
	_phare.spot_angle = 34.0
	_phare.light_energy = 9.0
	_phare.light_color = Color(1.0, 0.96, 0.90)
	_phare.visible = false
	_corps.add_child(_phare)
	_enrouler()
	_bip.stream = Parapente.note()
	_bip.bus = "Effets"
	_bip.volume_db = -20.0
	_bip.pitch_scale = 1.5
	add_child(_bip)


## Contour convexe de la chenille autour de ses roues : les mêmes que dans engins_conduits.py.
func _ceinture() -> void:
	var p := PackedVector2Array()
	for c: Vector3 in [Vector3(-1.585, 0.165, 0.135), Vector3(-1.35, 0.075, 0.055), Vector3(-0.42, 0.075, 0.055),
			Vector3(-0.12, 0.16, 0.055), Vector3(0.13, 0.42, 0.095), Vector3(-1.12, 0.45, 0.06)]:
		for a in 24:
			p.append(Vector2(c.x, c.y) + Vector2.from_angle(a * TAU / 24.0) * c.z)
	p = Geometry2D.convex_hull(p)
	for q in p:
		if not _contour.is_empty():
			_long += Vector2(_contour[-1].x, _contour[-1].y).distance_to(q)
		_contour.append(Vector3(q.x, q.y, _long))


## Fait défiler les rangées de crampons.
func _enrouler() -> void:
	var i := 0
	var pas := _long / CRAMPONS
	for k in CRAMPONS:
		var d := k * pas + fposmod(_tour, pas)
		while i < _contour.size() - 2 and _contour[i + 1].z < d:
			i += 1
		var a := _contour[i]
		var b := _contour[i + 1]
		var o := a.lerp(b, clampf((d - a.z) / maxf(b.z - a.z, 1e-4), 0.0, 1.0))
		var t := Vector3(0, b.y - a.y, b.x - a.x).normalized()
		var dehors := t.cross(Vector3.RIGHT)
		if dehors.dot(Vector3(0, o.y - 0.25, o.x + 0.7)) < 0.0:
			dehors = -dehors
		_crampons.set_instance_transform(k, Transform3D(Basis(dehors.cross(t), dehors, t), Vector3(0, o.y, o.x)))


# ---------------------------------------------------------------- conduite

## Moteur au ralenti, à l'endroit et au cap où elle est garée.
func prendre(s: Skier) -> void:
	lacher()
	bande = 0.0
	bascule = 0.0
	_carre = 0.0
	couchee = false
	recule = false
	bute = 0.0
	_arret = 0.0
	s.airborne = false
	s.vel = Vector3.ZERO
	s.pos = position
	s.yaw = rotation.y
	_sonder(s)
	s.pos.y = _sol
	roulis = _devers
	assiette = _pente


func tick(s: Skier, dt: float, c: Skier.Controls) -> void:
	s.mode = Skier.Mode.GLISSE
	gaz = doux(gaz, c.tuck, 0.32, dt)
	frein = doux(frein, c.brake, 0.28, dt)
	_braquer(c.steer, 0.36, dt)
	s.leg = 0.0
	s.chatter = 0.0
	s.charge = 0.0
	s.pushing = 0.0
	if s.airborne:
		_voler(s, dt)
	else:
		_rouler(s, dt, c)
	_heurts(s)
	_tour += bande * dt
	_saut_avant = c.jump_held
	_frein_avant = c.brake > 0.5
	nom = "Marche arrière" if recule else "Motoneige"
	camera = camera.lerp(Vector2(2.6, 1.3) if recule else Vector2(1.3, 0.35), minf(dt * 2.0, 1.0))


## Le châssis repose sur les skis et sur toute la longueur de la chenille.
func _sonder(s: Skier) -> void:
	var f := s.forward()
	var r := Vector3(-f.z, 0, f.x)
	var p := s.pos
	var ha := s.ground(p.x + f.x * AVANT, p.z + f.z * AVANT)
	var hb := s.ground(p.x - f.x * ARRIERE, p.z - f.z * ARRIERE)
	var hd := s.ground(p.x + r.x * VOIE, p.z + r.z * VOIE)
	var hg := s.ground(p.x - r.x * VOIE, p.z - r.z * VOIE)
	var centre := s._support()
	if s._deck > -INF:      # sur un toit ou une table : plat
		ha = centre
		hb = centre
		hd = centre
		hg = centre
	_sol = maxf(lerpf(hb, ha, ARRIERE / (AVANT + ARRIERE)), centre - 0.05)
	_pente = atan2(ha - hb, AVANT + ARRIERE)
	_devers = atan2(hg - hd, 2.0 * VOIE)
	_n = (r * 2.0 * VOIE + Vector3.UP * (hd - hg)).cross(f * (AVANT + ARRIERE) + Vector3.UP * (ha - hb)).normalized()


func _rouler(s: Skier, dt: float, c: Skier.Controls) -> void:
	_sonder(s)
	var appui := clampf(1.0 - (s.pos.y - _sol) / DETENTE, 0.0, 1.0)
	var f := s.forward()
	f = (f - _n * f.dot(_n)).normalized()
	var r := f.cross(_n)
	var vf := s.vel.dot(f)
	var vite := absf(vf)
	var meuble := s.softness()

	# --- enfoncement : la vitesse la porte, la chenille qui tourne sans avancer creuse
	var patine := bande - vf
	if meuble > 0.15 and absf(patine) > 2.5 and vite < 2.2:
		trou = minf(trou + 0.12 * meuble * dt, 0.32)
	else:
		trou = maxf(trou - dt * vite * 0.12, 0.0)
	if c.jump_held and not _saut_avant and vite < 2.0:   # on secoue la machine pour la sortir
		trou = maxf(trou - 0.10, 0.0)
		_amorti_v += 1.2
	var portee := s.depth * meuble * (0.30 - 0.20 * smoothstep(2.0, 13.0, vite))
	s.sink = portee + trou

	# --- moteur, chenille, prise
	var charge := MASSE * G * _n.y * appui
	var mu := lerpf(Tuning.by_hardness(PRISE, s.hardness), 0.45, s.rock) * lerpf(1.0, 0.22, smoothstep(COINCEE * 0.5, COINCEE, trou))
	# Marche arrière : tout de suite si on appuie à l'arrêt ; au bout d'un freinage, un court temps d'arrêt la précède.
	if c.brake < 0.5 or c.tuck > 0.1 or vf > 2.0:
		recule = false
		_arret = 0.0
	elif not recule and vf < 0.8:
		_arret += dt
		recule = not _frein_avant or _arret > 0.2
	bute = bute + dt if c.tuck > 0.5 and vite < 0.4 else maxf(bute - dt * 0.5, 0.0)
	var moteur := gaz * minf(PUISSANCE / maxf(bande, 1.0), POUSSEE)
	if gaz < 0.05 and bande > 3.0:
		moteur = -minf(420.0, bande * 60.0)
	var pousse := mu * charge * tanh(patine / 1.2)
	bande += (moteur - pousse) / BANDE * dt
	if recule:
		bande = move_toward(minf(bande, 0.0), -RECUL, 45.0 * dt)
		trou = maxf(trou - 0.16 * dt, 0.0)
	elif frein > 0.05:
		bande = move_toward(bande, 0.0, frein * 70.0 * dt)
		pousse = clampf(pousse, -FREIN * charge * frein, FREIN * charge)
	if appui <= 0.0:
		bande = lerpf(bande, maxf(vf, gaz * 40.0), minf(dt * 2.0, 1.0))
	bande = clampf(bande, -8.0, 60.0)

	# --- gravité, poussée, résistances
	var force := Vector3.DOWN * G
	if s.pos.y <= _sol + 0.001:
		force += _n * G * _n.y
	s.vel += (force + f * pousse / MASSE) * dt
	vf = s.vel.dot(f)
	var resiste := (ROULE + 1500.0 * s.sink + 900.0 * s.rock) * appui + 3.0 * vite + (TRAINEE + 2.4 * s.depth * meuble * appui) * vite * vite
	s.vel -= f * clampf(vf, -resiste / MASSE * dt, resiste / MASSE * dt)
	vf = s.vel.dot(f)
	if gaz < 0.05 and not recule and absf(vf) < 0.35 and _n.y > 0.80:   # la chenille embrayée la retient
		s.vel -= f * vf
		bande = 0.0
		vf = 0.0

	# --- virage : les skis demandent, la neige accorde ; gaz ouverts, l'avant s'allège et sous-vire
	var derape := smoothstep(2.0, 7.0, absf(patine))
	var tenue := lerpf(Tuning.by_hardness(TENUE, s.hardness), 0.4, s.rock) * appui
	var vs := s.vel.dot(r)
	var glisse := tenue * lerpf(1.0, 0.55, derape) * G * dt
	s.vel -= r * clampf(vs * minf(14.0 * dt, 1.0), -glisse, glisse)
	var permis := tenue * G * (1.0 - 0.32 * gaz * (1.0 - derape)) * (1.0 + 0.45 * derape * gaz) / maxf(vite, 1.5)
	var demande := vf * tan(BRAQUAGE * lerpf(1.0, 0.35, smoothstep(5.0, 25.0, vite)) * barre) / EMPATTEMENT
	# En poudreuse les skis ne mordent pas : c'est la machine, basculée par le pilote, qui tourne sur sa carre.
	var porte := meuble * smoothstep(3.0, 8.0, vf) * appui
	_carre = lerpf(_carre, barre * 0.60 * porte, minf(dt * 5.0, 1.0))
	demande = lerpf(demande, G * tan(_carre * 1.7) / maxf(vf, 3.0), porte)
	# Vers l'amont, la force du virage s'ajoute au dévers : l'avant se déleste avant qu'elle ne bascule.
	var penche := tan(clampf(-_devers, -1.3, 1.3))
	if demande * penche > 0.0:
		permis = minf(permis, G * maxf(0.70 + 0.25 * absf(_pilote) - absf(penche), 0.06) / maxf(vite, 1.5))
	s.turn = lerpf(s.turn, clampf(demande, -permis, permis), minf(dt * 7.0, 1.0))
	s.yaw -= s.turn * dt
	s.edge = barre * smoothstep(2.0, 10.0, vite) * 0.5
	s.slip = absf(vs) + absf(patine) * 0.35 * gaz * appui

	# --- gîte : force de côté contre le poids du pilote qui penche
	var cote := tan(clampf(-_devers, -1.3, 1.3)) + s.turn * vf / G     # > 0 : la pousse à gauche
	_pilote = lerpf(_pilote, clampf(barre * 0.8 + cote * 0.45, -1.0, 1.0), minf(dt * 4.0, 1.0))
	var trop := absf(cote) - 0.80 - 0.25 * maxf(_pilote * signf(cote), 0.0)
	if trop > 0.0 and appui > 0.2:
		bascule -= signf(cote) * trop * 4.0 * dt
	else:
		bascule = move_toward(bascule, 0.0, 1.4 * dt)
	roulis = lerp_angle(roulis, _devers + bascule + _carre, minf(dt * 14.0, 1.0))
	assiette = lerp_angle(assiette, _pente, minf(dt * 14.0, 1.0))
	if absf(bascule) > COUCHE:
		s._crash("La motoneige s'est couchée")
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
			var avant := s.vel.length()
			s.vel -= _n * vn
			_amorti_v += vn * 0.35
			if vn > -2.0:           # la suspension avale les petites bosses sans freiner
				s.vel = s.vel.normalized() * avant
			elif vn < -9.0:
				s._crash("De plein fouet dans la pente")
	elif haut > DETENTE:
		s.airborne = true
		s.air_time = 0.0
		s.spin = 0.0
		_va = clampf((assiette - _pente) * 1.5, -0.6, 0.6)
	_marquer(s, vite * dt)


## En l'air, la chenille fait gyroscope : gaz ouverts le nez monte, au frein il descend.
func _voler(s: Skier, dt: float) -> void:
	s.air_time += dt
	s.vel.y -= G * dt
	s.vel -= s.vel * s.vel.length() * TRAINEE / MASSE * dt
	bande = lerpf(bande, gaz * 40.0, minf(dt * (1.5 + 4.0 * frein), 1.0))
	var file := atan2(s.vel.y, Vector2(s.vel.x, s.vel.z).length())
	_va += (gaz * 1.5 - frein * 2.2 + (file - assiette) * 1.6 - _va * 1.2) * dt
	assiette = clampf(assiette + _va * dt, -1.2, 1.2)
	roulis = lerpf(roulis, barre * 0.35, minf(dt * 1.6, 1.0))
	s.turn = lerpf(s.turn, barre * 0.6, minf(dt * 3.0, 1.0))
	s.yaw -= s.turn * dt
	s.slip = 0.0
	s.edge = 0.0
	s.load_ = 0.0
	s.pos += s.vel * dt
	_sonder(s)
	if s.pos.y > _sol:
		return
	s.pos.y = _sol
	s.airborne = false
	s.normal = _n
	var choc := maxf(-s.vel.dot(_n), 0.0)
	s.vel += _n * choc
	_amorti_v -= choc * 0.45
	var senti := choc * (1.0 - 0.35 * s.softness() * clampf(s.depth * 2.0, 0.0, 1.0))
	s.landed.emit(choc, s.air_time, 0.0)
	if senti > CHOC.y:
		s._die("Une chute de trop haut")
	elif senti > CHOC.x:
		s._crash("Réception trop rude")
	elif absf(assiette - _pente) > 0.95:
		s._crash("Réception sur le nez" if assiette < _pente else "Partie en arrière")


## Contre un obstacle, le châssis encaisse : la machine s'arrête net, sans rebondir, et la courroie patine.
## Le pilote ne passe par-dessus le guidon qu'à une vraie vitesse.
func choc(s: Skier, n: Vector3, much: float, reason: String) -> void:
	s.pos += n * (much + 0.02)
	s.pos.y = s.ground(s.pos.x, s.pos.z) if not s.airborne and s._deck == -INF else maxf(s.pos.y, s.ground(s.pos.x, s.pos.z))
	var into := -s.vel.dot(n)
	if into <= 0.0:
		return
	var avant := s.vel
	s.vel += n * into * 1.02
	s.vel *= 1.0 - minf(into * 0.03, 0.25)
	bande = minf(bande, s.vel.dot(s.forward()) + 1.0) if into > 1.5 else bande
	_amorti_v -= minf(into * 0.12, 1.0)
	if into > CHOC_MUR.y and reason != Skier.NET:
		s._die(reason)
	elif into > CHOC_MUR.x and s.fall_timer <= 0.0:
		s._crash(reason, avant)
		if s.engin != self:
			s.vel = s.vel * 0.7 + Vector3(avant.x, 0, avant.z) * 0.25


## Quelqu'un devant : projeté, et la machine continue avec un peu moins d'élan.
func renverser(s: Skier, hit: Solids.Hit) -> bool:
	# Le capot l'écarte du côté où il se tient : il ne retombe pas sous la machine.
	var droite := s.forward().cross(Vector3.UP)
	var cote := 1.0 if (hit.solid.qui.s.pos - s.pos).dot(droite) >= 0.0 else -1.0
	if -s.vel.dot(hit.normal) < 1.5 or not hit.solid.qui.renverser(s.vel * 0.94 + droite * cote * s.speed() * 0.36, 0.8, 0.16):
		return false
	s.vel *= 0.84
	bande *= 0.9
	_amorti_v += 0.5
	return true


## Nez et arrière : la machine est plus longue que le skieur, que Skier surveille déjà.
func _heurts(s: Skier) -> void:
	var f := s.forward()
	for d: float in [1.05, -1.35]:
		var p := s.pos + f * d + Vector3.UP * (d * sin(assiette) + 0.05)
		var hit := s.solids.touch(p, 0.40, 1.1) if s.solids else null
		if hit and not (hit.solid.qui and renverser(s, hit)):
			s._bump(hit.normal, hit.push.length(), hit.solid.label)
			if s.engin != self:
				return
		if s.pos.y - _sol > 7.0:
			continue
		for t: Vector3 in s._trees:
			var ecart := Vector2(p.x - t.x, p.z - t.y)
			var libre := t.z + 0.42
			if ecart.length_squared() < libre * libre:
				var n := ecart.normalized()
				s._bump(Vector3(n.x, 0, n.y), libre - ecart.length(), "Un arbre")
				if s.engin != self:
					return
				break


func _marquer(s: Skier, avance: float) -> void:
	_trace += avance
	if s.snow == null or _trace < 0.3 or s.water_kind != Skier.Wet.NONE or s._deck > -INF or s.rock > 0.6:
		return
	_trace = 0.0
	var f := s.forward()
	s.snow.carve(s.pos - f * 0.6, Vector3(-f.z, 0, f.x), 0.0, maxf(s.sink, 0.035), true, 0.21)


# ---------------------------------------------------------------- image et son

## Elle attend, moteur coupé, posée sur la pente ou sur le flanc.
func garer(p: Vector3, cap: float, station: StationData, flanc := false) -> void:
	couchee = flanc
	bande = 0.0
	trou = 0.0
	bascule = 0.0
	_phare.visible = false
	position = p
	var n := station.normal_at(p.x, p.z, 1.0)
	var f := Vector3(-sin(cap), 0, -cos(cap))
	f = (f - n * f.dot(n)).normalized()
	basis = Basis(f.cross(n), n, -f)
	if flanc:
		basis = basis * Basis(Vector3.BACK, -1.35)
		position += n * 0.42
	_corps.position.y = 0.0
	visible = true


func pose(s: Skier, model: SkierModel, _c: Skier.Controls, delta: float) -> void:
	_amorti_v += (-_amorti * 160.0 - _amorti_v * 15.0) * delta
	_amorti = clampf(_amorti + _amorti_v * delta, -0.16, 0.10)
	basis = Basis(Vector3.UP, s.view_yaw) * Basis(Vector3.RIGHT, assiette) * Basis(Vector3.BACK, -roulis)
	var tremble := sin(Time.get_ticks_msec() * 0.09) * 0.0025 * (1.0 - smoothstep(0.0, 6.0, absf(bande)))
	position = s.view_pos - s.normal * (minf(s.sink, 0.20) if not s.airborne else 0.0)
	_corps.position.y = _amorti * 0.5 + tremble
	var tourne := barre * lerpf(0.42, 0.20, smoothstep(5.0, 25.0, absf(bande)))
	_guidon.rotation.y = lerpf(_guidon.rotation.y, -tourne, minf(delta * 12.0, 1.0))
	for k in _skis:
		k.rotation.y = _guidon.rotation.y
		var haut := -_amorti * 0.5
		var pique := 0.0
		if not s.airborne and s._deck == -INF:      # la suspension : chaque ski suit la neige devant lui, à peine enfoncé
			var o := transform * _corps.transform * Vector3(k.position.x, 0, k.position.z)
			var f := s.forward()
			var a := s.ground(o.x + f.x * 0.4, o.z + f.z * 0.4)
			var b := s.ground(o.x - f.x * 0.4, o.z - f.z * 0.4)
			haut = maxf(haut, minf(maxf((a + b) * 0.5, minf(a, b) + 0.05) - 0.05 - o.y, 0.20))
			pique = clampf(assiette - atan2(a - b, 0.8), -0.3, 0.3)
		k.position.y = lerpf(k.position.y, haut, minf(delta * 20.0, 1.0))
		k.rotation.x = lerpf(k.rotation.x, pique, minf(delta * 12.0, 1.0))
	_enrouler()
	_phare.visible = s.sky != null and s.sky.is_night()

	# Assis tranquille, debout quand ça monte, saute ou pousse en poudreuse.
	var leve := maxf(smoothstep(0.20, 0.42, _pente) * gaz, smoothstep(0.15, 0.5, s.softness()) * gaz * 0.8)
	_debout = lerpf(_debout, 1.0 if s.airborne else leve, minf(delta * 4.0, 1.0))
	var mains: Array[Vector3] = []
	for k: float in [-1.0, 1.0]:
		var m := Vector3(k * 0.33, 0.20, -0.17).rotated(Vector3.UP, _guidon.rotation.y) + Vector3(0, 1.06 + _amorti * 0.5, 0.33)
		mains.append(Vector3(-m.x, m.y, -m.z + 0.06))
	mains.reverse()
	model.pose_engin(transform, {
		"pieds": [Vector3(-0.31, 0.385, 0.02), Vector3(0.31, 0.385, 0.02)], "pique": 0.0,
		"bassin": Vector3(_pilote * lerpf(0.09, 0.15, _debout), lerpf(0.98, 1.18, _debout), lerpf(0.42, 0.34, _debout)),
		"buste": lerpf(0.48, 0.78, _debout), "penche": _pilote * 0.22, "regard": -barre * 0.35, "mains": mains}, false, false)


func sons(s: Skier) -> void:
	var regime := clampf(absf(bande) / 32.0, 0.0, 1.0)
	var force := maxf(gaz, regime * 0.6)
	var haut := smoothstep(0.10, 0.45, force)
	Sfx._goal.moteur_bas = (1.0 - haut) * 0.55 + 0.12
	Sfx._goal.moteur_haut = haut * (0.42 + 0.45 * gaz)
	Sfx._pitch.moteur_bas = 0.92 + 0.5 * force
	Sfx._pitch.moteur_haut = 0.68 + 0.30 * regime + 0.16 * gaz + (0.10 if s.airborne else 0.0)
	if not recule:
		_bip_t = 0.0
		return
	Sfx._goal.moteur_bas = 0.6
	Sfx._pitch.moteur_bas = 1.12
	_bip_t -= s.get_process_delta_time()
	if _bip_t <= 0.0:
		_bip_t = 0.7
		_bip.play()
