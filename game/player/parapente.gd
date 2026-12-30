class_name Parapente
extends Engin
## Niviuk Kode 2 P, taille 24, chaussée de skis (cotes et source : data/materiel.json).
## Portance et traînée d'une aile entière, pilote pendu dessous : la vitesse, la finesse, le taux de
## chute et le balancement en sortent. Finesse et vitesses ne sont pas publiées par Niviuk : les
## coefficients suivent la polaire des voiles école et EN-B (manuel Apco F5, kiteandfly.com/paragliding).

const G := 9.81
const MASSE := 95.0              ## pilote, skis, sellette et voile
const SURFACE := 21.22           ## projetée (m²)
## Polaire au niveau de la mer : [frein, portance, traînée]. 37 km/h et -1,15 m/s bras hauts,
## 33 et -1,1 au quart, 25 et -1,4 à 80 %, 21,5 juste avant le décrochage.
const POLAIRE := [[0.0, 0.657, 0.073], [0.25, 0.823, 0.098], [0.80, 1.46, 0.30], [1.0, 1.95, 0.50]]
const ACCELERE := Vector2(0.345, 0.0515)   ## barreau à fond : 51 km/h, -2,1 m/s
const AMORTI := 0.13             ## la voile avale ses ressources (par m/s de montée en trop)
const PENDULE := 1.7             ## battement propre du pilote sous la voile (rad/s)
const ATTACHE := Vector3(0, 1.13, -0.03)   ## mousquetons, depuis les pieds du pilote
const HAUT := 6.35               ## des mousquetons au milieu de la voile
const MAILLE := 350.0            ## une ascendance par carreau
const PLAFOND := 900.0           ## hauteur où elle s'éteint
const SECOURS := 5.0             ## descente sous voile froissée (m/s)

var gonfle := 0.0                ## 0 = étalée derrière, 1 = en pression au-dessus
var barreau := 0.0               ## accélérateur
var gite := 0.0                  ## à droite (rad)
var decroche := 0.0
var vario := 0.0
var finesse := 0.0               ## mesurée, pour les tests
var a_vole := false

var _air := Vector3.ZERO         ## vent, dynamique et thermiques là où l'on vole
var _air_vu := Vector3.ZERO
var _gite_v := 0.0
var _tenu := 0.0                 ## secondes de virage gardé
var _tangage := 0.0              ## la voile avance ou recule sur le pilote
var _tangage_v := 0.0
var _couche := 1.6
var _frein_vu := 0.0
var _barreau_vu := 0.0
var _pas := 0
var _vite := 0.0
var _debout := 1.0
var _foyers := {}                ## carreau -> (x, z, force)
var _heure := -1.0
var _affiche := 0.0

var _aile := Node3D.new()
var _toile := ShaderMaterial.new()
var _sellette: MeshInstance3D


func _init() -> void:
	nom = "Parapente"
	add_child(_aile)
	var tourne := Node3D.new()
	tourne.rotation.y = PI
	_aile.add_child(tourne)
	_toile.shader = load("res://shaders/voile.gdshader")
	for n: StringName in [&"voile", &"suspentes"]:
		var p := piece(n, tourne, _toile)
		p.extra_cull_margin = 6.0
	_sellette = piece(&"sellette", self, Modeles.matiere([Palette.INK], [Palette.INK], Vector2(-1.0, 1e9), "objets"))


## Étale la voile derrière le skieur.
func deployer() -> void:
	lacher()
	barreau = 0.0
	gonfle = 0.0
	gite = 0.0
	_gite_v = 0.0
	decroche = 0.0
	a_vole = false
	vario = 0.0
	_tangage = 0.0
	_tangage_v = 0.0
	nom = "Parapente"
	visible = true


func tient(s: Skier) -> bool:
	return s.airborne and gonfle > 0.3 and s.death_time < 0.0


func tick(s: Skier, dt: float, c: Skier.Controls) -> void:
	s.mode = Skier.Mode.GLISSE
	if _pas % 6 == 0:
		_air_vu = _souffle(s)
	_air = _air.lerp(_air_vu, minf(dt * 1.6, 1.0))
	_pas += 1
	# Les commandes : trois quarts de la course viennent vite, la fin se demande.
	frein = move_toward(frein, c.brake, dt * (3.2 if c.brake < frein else 2.2 if frein < 0.75 else 0.25))
	barreau = doux(barreau, c.tuck * (1.0 - frein) if s.airborne else 0.0, 0.7, dt)
	_braquer(c.steer, 0.40, dt)
	if s.airborne and gonfle > 0.5:
		camera = camera.lerp(Vector2(7.5, 1.4), minf(dt * 1.2, 1.0))
		_voler(s, dt)
	else:
		camera = camera.lerp(Vector2(3.5, 0.8), minf(dt * 1.2, 1.0))
		_courir(s, dt, c)
	_tangage_v += (-_tangage * 9.0 - _tangage_v * 2.6) * dt
	_tangage += _tangage_v * dt
	if _pas % 3 == 0 and gonfle > 0.5:
		_obstacles(s)


# ---------------------------------------------------------------- l'air

## Vent, soulèvement de la pente au vent et colonnes chaudes des versants au soleil.
func _souffle(s: Skier) -> Vector3:
	if s.sky == null:
		return Vector3.ZERO
	var w := s.sky.wind_at(s.pos)
	var haut := maxf(s.pos.y - s.station.height_at(s.pos.x, s.pos.z), 0.0)
	var n := s.station.normal_at(s.pos.x, s.pos.z, 60.0)
	var pente := -(w.x * n.x + w.z * n.z) / maxf(n.y, 0.3)      # > 0 : le vent monte la pente
	var monte := clampf(pente, -3.0, 4.5) * (0.9 if pente > 0.0 else 0.5) * exp(-haut / 130.0)
	monte += _thermique(s, w, haut)
	var rafale := (s.sky.gust() - 0.4) * 0.05
	return Vector3(w.x * (1.0 + rafale), monte, w.z * (1.0 + rafale))


func _thermique(s: Skier, w: Vector3, haut: float) -> float:
	var soleil := s.sky.clearness() * smoothstep(0.05, 0.6, s.sky.sun_height())
	if soleil < 0.05 or haut > PLAFOND:
		return 0.0
	if absf(s.sky.hour - _heure) > 0.3:
		_heure = s.sky.hour
		_foyers.clear()
	var ici := Vector2(s.pos.x, s.pos.z) - Vector2(w.x, w.z) * haut * 0.10    # la colonne penche sous le vent
	var c := Vector2i((ici / MAILLE).floor())
	var total := -0.25 * soleil          # l'air redescend doucement entre les colonnes
	var large := 42.0 + 0.09 * haut
	for i in range(-1, 2):
		for j in range(-1, 2):
			var f := _foyer(s, c + Vector2i(i, j))
			var d2 := ici.distance_squared_to(Vector2(f.x, f.y))
			total += f.z * exp(-d2 / (large * large))
	return total * soleil * smoothstep(5.0, 45.0, haut) * (1.0 - smoothstep(PLAFOND * 0.6, PLAFOND, haut))


## Le versant le mieux tourné vers le soleil parmi quelques endroits du carreau.
func _foyer(s: Skier, c: Vector2i) -> Vector3:
	if _foyers.has(c):
		return _foyers[c]
	var soleil := s.sky.sun_direction()
	var best := Vector3(c.x * MAILLE, c.y * MAILLE, 0.0)
	for k in 6:
		var q := (Vector2(c) + Vector2(_alea(c, k), _alea(c, k + 11)) * 0.8 + Vector2(0.1, 0.1)) * MAILLE
		var n := s.station.normal_at(q.x, q.y, 25.0)
		var chaud := maxf(n.dot(soleil), 0.0) * (0.35 + 1.3 * smoothstep(0.99, 0.85, n.y))
		if chaud > best.z:
			best = Vector3(q.x, q.y, chaud)
	best.z = 3.1 * smoothstep(0.30, 1.1, best.z)
	_foyers[c] = best
	return best


static func _alea(c: Vector2i, k: int) -> float:
	return fposmod(sin(c.x * 127.1 + c.y * 311.7 + k * 74.7) * 43758.5453, 1.0)


# ---------------------------------------------------------------- skis au sol

## On glisse comme d'habitude ; l'air relatif gonfle la voile, qui monte puis allège les skis.
func _courir(s: Skier, dt: float, c: Skier.Controls) -> void:
	if s.airborne:
		s._air(dt, c)
	else:
		s._glide(dt, c)
	var a := s.vel - _air
	var face := a.dot(s.forward())
	var but := smoothstep(1.4, 3.6, face)
	gonfle = move_toward(gonfle, but, dt * (0.42 if but > gonfle else 0.30))
	gite = lerpf(gite, barre * 0.12 * gonfle, minf(dt * 4.0, 1.0))
	_gite_v = 0.0
	vario = 0.0
	_vite = a.length()
	if s.airborne or gonfle < 0.6 or s.fall_timer > 0.0:
		return
	var q := 0.5 * _rho(s) * SURFACE * _vite * _vite * gonfle
	var p := _polaire(frein * 0.9)
	var cz := p.x
	s.vel -= a / maxf(_vite, 0.1) * q * p.y / MASSE * dt
	var porte := q * cz / (MASSE * G * s.normal.y)
	s.load_ = minf(s.load_, maxf(1.0 - porte, 0.1))
	if porte > 1.0 or (c.jump_released or s._released) and porte > 0.75:
		s._take_off(0.0 if porte > 1.0 else 1.2)
		a_vole = true


# ---------------------------------------------------------------- vol

func _voler(s: Skier, dt: float) -> void:
	a_vole = true
	s.air_time += dt
	s.spin = 0.0
	s.edge = 0.0
	s.slip = 0.0
	s.load_ = 0.0
	s.chatter = 0.0
	s.leg = lerpf(s.leg, 0.0, minf(dt * 4.0, 1.0))
	if s.fall_timer > 0.0:       # voile froissée après un choc : on descend dessous jusqu'au sol
		s.fall_timer = maxf(s.fall_timer, Tuning.RISE_TIME + 0.3)
		gonfle = move_toward(gonfle, 0.55, dt)
		gite = lerpf(gite, 0.0, minf(dt * 2.0, 1.0))
		s.vel = s.vel.lerp(Vector3(_air.x * 0.5, -SECOURS, _air.z * 0.5), minf(dt * 2.5, 1.0))
		_avancer(s, dt)
		return
	gonfle = move_toward(gonfle, 1.0, dt)

	# --- décrochage : commandes en bas trop longtemps ; la voile plonge devant quand on relâche
	if frein > 0.97:
		decroche = minf(decroche + dt * 1.1, 1.5)
	elif decroche > 0.0:
		if decroche >= 1.0:
			_tangage_v -= 1.6
		decroche = maxf(minf(decroche, 0.9) - dt * 1.2, 0.0)
	var perdu := smoothstep(0.85, 1.0, decroche)

	# --- aérodynamique, dans l'air qui bouge avec le vent
	var a := s.vel - _air
	_vite = maxf(a.length(), 1.0)
	var d := a / _vite
	var tenue := _polaire(frein).lerp(ACCELERE, barreau)
	var cz := tenue.x
	var cx := tenue.y
	var trop := a.y + _vite * cx / cz                            # montée en trop par rapport au vol établi
	cz *= clampf(1.0 - AMORTI * trop, 0.35, 1.5)
	cz = lerpf(cz, 0.25, perdu)
	cx = lerpf(cx, 1.1, perdu)
	var dessus := Vector3.UP - d * d.y
	dessus = dessus.normalized() if dessus.length() > 0.05 else -s.forward()
	var porte := dessus * cos(gite) + d.cross(dessus) * sin(gite)
	var q := 0.5 * _rho(s) * SURFACE * _vite * _vite * gonfle * gonfle
	s.vel += ((porte * cz - d * cx) * q / MASSE + Vector3.DOWN * G) * dt

	# --- virage : le poids d'abord, la commande ensuite ; le pilote balance sous la voile
	_tenu = move_toward(_tenu, absf(barre), dt * (0.8 if absf(barre) > _tenu else 2.5))
	var but := barre * (lerpf(0.30, 0.66, _tenu) + 0.13 * frein) * (1.0 - perdu)
	_gite_v += ((but - gite) * PENDULE * PENDULE - _gite_v * 2.0 * 0.5 * PENDULE) * dt
	gite = clampf(gite + _gite_v * dt, -1.2, 1.2)
	var cap := atan2(-a.x, -a.z)
	var ecart := wrapf(cap - s.yaw, -PI, PI) if Vector2(a.x, a.z).length() > 2.0 else 0.0
	var vire := ecart * minf(dt * 4.0, 1.0)
	s.yaw += vire
	s.turn = lerpf(s.turn, -vire / dt, minf(dt * 6.0, 1.0))
	_tangage_v += ((frein - _frein_vu) * 0.9 - (barreau - _barreau_vu) * 0.5)      # c'est le geste qui balance
	_frein_vu = frein
	_barreau_vu = barreau
	vario = lerpf(vario, s.vel.y, minf(dt * 1.5, 1.0))
	finesse = Vector2(a.x, a.z).length() / maxf(-a.y, 0.1)
	_avancer(s, dt)


func _avancer(s: Skier, dt: float) -> void:
	s.normal = s.normal.lerp(Vector3.UP, minf(dt * 3.0, 1.0)).normalized()
	s.pos += s.vel * dt
	var g := s._support()
	if s.pos.y > g:
		return
	s.pos.y = g
	gite *= 0.3
	s._land()


func _polaire(f: float) -> Vector2:
	for i in range(1, POLAIRE.size()):
		if f <= POLAIRE[i][0] or i == POLAIRE.size() - 1:
			var k := inverse_lerp(POLAIRE[i - 1][0], POLAIRE[i][0], minf(f, 1.0))
			return Vector2(POLAIRE[i - 1][1], POLAIRE[i - 1][2]).lerp(Vector2(POLAIRE[i][1], POLAIRE[i][2]), k)
	return Vector2.ONE


func _rho(s: Skier) -> float:
	return 1.225 * exp(-s.station.real_altitude(s.pos.y) / 8500.0)


func _base(s: Skier, cap: float) -> Basis:
	return Basis(Vector3.UP, cap) * Basis(Vector3.BACK, -gite) * Basis(Vector3.RIGHT, _tangage + (1.0 - gonfle) * _couche)


## La voile vole sept mètres plus haut et dépasse de quatre mètres et demi de chaque côté.
func _obstacles(s: Skier) -> void:
	var b := _base(s, s.yaw)
	var o := s.pos + ATTACHE
	var quoi := ""
	for p: Vector3 in [o + b * Vector3(0, HAUT, 0), o + b * Vector3(4.2, 4.7, 0), o + b * Vector3(-4.2, 4.7, 0)]:
		var g := s.station.height_at(p.x, p.z)
		if p.y < g + 0.3 and s.airborne:      # l'aile touche la pente : elle la repousse
			var n := s.station.normal_at(p.x, p.z, 3.0)
			s.vel += n * maxf(1.5 - s.vel.dot(n), 0.0) * 0.25
			_gite_v = lerpf(_gite_v, -gite * 2.0, 0.3)
		if s.solids and s.solids.blocks(p, 0.5):
			quoi = "Un mur"
		elif s.lifts and s.lifts.blocks(p, 0.4):
			quoi = "Une remontée"
		elif p.y < g + 9.0:
			for t: Vector3 in s.station.trees_near(p.x, p.z):
				var r := t.z + 0.9
				if Vector2(p.x - t.x, p.z - t.y).length_squared() < r * r:
					quoi = "Un arbre"
	if quoi == "" and _cable(s, o, b):
		quoi = "Un câble"
	if quoi == "":
		return
	if s.airborne:
		s.vel *= 0.4
		s._crash(quoi)
	else:                                       # encore au sol : la voile s'accroche et retombe
		gonfle = 0.0
		s.vel *= 0.6
		Sfx.play("voile_claque", 0.8)


func _cable(s: Skier, o: Vector3, b: Basis) -> bool:
	if s.lifts == null:
		return false
	for l: Lift in s.lifts.lifts:
		if not l.aerial() or not l.boite.grow(8.0).has_point(o):
			continue
		var d := l.nearest(o).x
		for sens: float in [1.0, -1.0]:
			var xf := l.at(d, sens)
			var h := xf.origin.y - s.pos.y
			if h < -0.3 or h > 7.8:
				continue
			var ecart := absf((o + b * Vector3(0, maxf(h - ATTACHE.y, 0.0), 0) - xf.origin).dot(xf.basis.x))
			if ecart < clampf((h - 4.0) * 1.6, 0.7, 4.4):       # la voile est large, le pilote étroit
				return true
	return false


# ---------------------------------------------------------------- image et son

func pose(s: Skier, model: SkierModel, c: Skier.Controls, delta: float) -> void:
	_affiche -= delta
	if _affiche <= 0.0:
		_affiche = 0.25
		nom = "Parapente · %s m/s" % ("%+.1f" % vario).replace(".", ",") if s.airborne and gonfle > 0.5 else "Parapente"
	var haut := s.pos.y - s.station.height_at(s.pos.x, s.pos.z)
	var vole := s.airborne and gonfle > 0.5
	_debout = lerpf(_debout, 0.0 if vole and (haut > 9.0 or s.vel.y > 0.5) and s.air_time > 1.2 else 1.0, minf(delta * 1.8, 1.0))
	var tire := [clampf(frein + maxf(-barre, 0.0) * 0.45, 0.0, 1.0), clampf(frein + maxf(barre, 0.0) * 0.45, 0.0, 1.0)]
	var mains: Array[Vector3] = []
	for i in 2:
		var k := -1.0 if i == 0 else 1.0
		mains.append(Vector3(k * (0.30 + 0.06 * tire[i]), 1.66 - 0.62 * tire[i], -0.10))
	var corps: Basis
	if vole:
		corps = Basis(Vector3.UP, s.view_yaw) * Basis(Vector3.BACK, -gite) * Basis(Vector3.RIGHT, -_tangage * 0.4)
		var pieds: Array[Vector3] = []
		for k: float in [-1.0, 1.0]:
			pieds.append(Vector3(k * (0.28 if s.board else 0.15), lerpf(0.38, 0.02, _debout), lerpf(-0.60, -0.04, _debout)))
		model.pose_engin(Transform3D(corps, s.view_pos), {"pieds": pieds, "pique": lerpf(0.22, 0.05, _debout),
			"bassin": Vector3(barre * 0.05, lerpf(0.72, 0.84, _debout), lerpf(0.04, 0.02, _debout)),
			"buste": lerpf(-0.12, 0.10, _debout), "penche": barre * 0.12, "regard": -barre * 0.5, "mains": mains}, true, false)
	else:
		model.prise = mains if s.fall_timer <= 0.0 else ([] as Array[Vector3])
		model.accroche(true, false)
		model.pose_from(s, c, delta)
		corps = model._root.basis
	var o := s.view_pos + corps * ATTACHE
	global_transform = Transform3D(Basis.IDENTITY, o)
	_sellette.basis = corps * Basis(Vector3.UP, PI)
	_sellette.visible = _debout < 0.6
	# Étalée, elle repose sur la neige derrière le skieur, quelle que soit la pente.
	var dos := Vector3(sin(s.view_yaw), 0, cos(s.view_yaw)) * HAUT
	var sol := s.station.height_at(o.x + dos.x, o.z + dos.z) + 0.25 - o.y
	_couche = PI * 0.5 - asin(clampf(sol / HAUT, -0.9, 0.9))
	_aile.basis = _base(s, s.view_yaw)
	var pression := smoothstep(5.0, 12.0, _vite)
	_toile.set_shader_parameter("gonfle", gonfle * (1.0 - 0.45 * smoothstep(0.85, 1.0, decroche)))
	_toile.set_shader_parameter("frein_g", tire[0])
	_toile.set_shader_parameter("frein_d", tire[1])
	_toile.set_shader_parameter("flotte", lerpf(1.0, 0.18, pression * gonfle) + (0.6 if decroche > 0.8 else 0.0))


func sons(s: Skier) -> void:
	Sfx._goal.voile = smoothstep(0.1, 0.8, gonfle) * (0.25 + 0.6 * smoothstep(4.0, 16.0, _vite)) + (0.5 if decroche > 0.8 else 0.0)
	Sfx._pitch.voile = 0.85 + 0.25 * clampf(_vite / 16.0, 0.0, 1.0)
	if s.airborne:
		Sfx._goal.derapage = 0.0
