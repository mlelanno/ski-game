class_name Parapente
extends Engin
## Niviuk Kode 2 P, taille 24, chaussée de skis (cotes et source : data/materiel.json).
## Vol simple : freiner fait monter, avancer fait piquer, gauche et droite tournent. Rien d'autre à savoir.
## Tout vient de l'énergie : la hauteur gagnée est payée en vitesse, la traînée en prend toujours un peu,
## et une voile lente se remet d'elle-même à planer. Pas de décrochage, pas d'air qui monte.

const G := 9.81
const VOL := 12.0                ## vitesse mains hautes (m/s) : 43 km/h
const LENTE := 6.5               ## la plus lente : en dessous elle plonge un peu pour repartir
const TRAINEE := Vector2(0.00062, 2.6)   ## part en v², part en 1/v² ; finesse 9 à VOL
const FREINEE := 0.045           ## traînée ajoutée par les freins
const CABRE := 0.55              ## montée la plus raide, avec de l'élan (rad)
const PIQUE := 0.34              ## descente touche avancer tenue (rad) : 80 km/h
const GITE := Vector2(0.62, 0.12)   ## gîte barre à fond (rad), puis ce qu'ajoute le frein
const VIRAGE := 1.25             ## un peu plus serré que le calcul, pour viser une balise sans effort
const PENDULE := 7.0             ## réponse en roulis (rad/s), sans rebond : la gîte vient en un tiers de seconde
const DECOLLE := 6.0             ## vitesse qui fait quitter la neige, dans la pente (m/s)
const ENVOL := Vector2(1.6, 3.0)  ## coup de pouce au départ : accélération (m/s²), durée (s)
const VENT := 0.35               ## part du vent que la voile ressent
const CHOC := 5.5                ## contre un volume, vitesse de face qui froisse la voile (m/s)
const ATTACHE := Vector3(0, 1.13, -0.03)   ## mousquetons, depuis les pieds du pilote
const HAUT := 6.35               ## des mousquetons au milieu de la voile
## Ce qui touche les murs : dessous de la voile puis suspentes, depuis les mousquetons [x, y, z, rayon].
const CORPS := [[0.0, 6.35, -0.5, 0.35], [0.0, 6.30, 1.3, 0.35], [1.5, 6.15, -0.5, 0.35], [-1.5, 6.15, -0.5, 0.35], [1.5, 6.1, 1.2, 0.35], [-1.5, 6.1, 1.2, 0.35],
	[2.9, 5.6, -0.4, 0.35], [-2.9, 5.6, -0.4, 0.35], [2.9, 5.55, 1.0, 0.35], [-2.9, 5.55, 1.0, 0.35], [4.2, 4.7, 0.1, 0.35], [-4.2, 4.7, 0.1, 0.35],
	[0.0, 3.4, 0.0, 0.3], [1.3, 3.0, 0.0, 0.2], [-1.3, 3.0, 0.0, 0.2], [2.7, 3.6, 0.0, 0.2], [-2.7, 3.6, 0.0, 0.2]]
const SECOURS := 5.0             ## descente sous voile froissée (m/s)

var gonfle := 0.0                ## 0 = étalée derrière, 1 = en pression au-dessus
var barreau := 0.0               ## touche avancer, filtrée
var gite := 0.0                  ## à droite (rad)
var vario := 0.0
var finesse := 0.0               ## mesurée, pour les tests
var a_vole := false
var duree := 0.0                 ## du vol (s)

var _air := Vector3.ZERO         ## vent ressenti
var _air_vu := Vector3.ZERO
var _gite_v := 0.0
var _tangage := 0.0              ## la voile avance ou recule sur le pilote
var _tangage_v := 0.0
var _couche := 1.6
var _frein_vu := 0.0
var _barreau_vu := 0.0
var _pas := 0
var _vite := 0.0
var _debout := 1.0
var _haut := 0.0                 ## au-dessus du sol
var _proches: Array[Solids.Solid] = []
var _serre := 0.0                ## bouts repliés contre un mur, 0..1
var _jambes := Vector2.ZERO      ## elles traînent un peu derrière le bassin : côté, avant
var _dernier := Basis.IDENTITY   ## inclinaison du corps, sans le cap
var _bip := AudioStreamPlayer.new()
var _bip_t := 0.0
var _affiche := 0.0
var plat := 0.0                  ## temps passé à prendre de l'élan pour rien (s)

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
		if n == &"suspentes":
			p.mesh = _fils(p.mesh)
	_bip.stream = note()
	_bip.bus = "Effets"
	add_child(_bip)
	_sellette = piece(&"sellette", self, Modeles.matiere([Palette.INK], [Palette.INK], Vector2(-1.0, 1e9), "objets"))


## Suspentes du modèle, élévateurs, sangles et poignées, en rubans que voile.gdshader tourne vers l'œil.
static func _fils(m: Mesh) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var fils := []      # deux bouts, demi-largeur, genre, couleur
	var vus := {}
	for i in range(0, v.size() - 3, 4):      # chaque fil y est une croix de deux rubans : un seul suffit
		var p: Array[Vector3] = []
		for k in 4:
			p.append(v[i + k] + Vector3(uv[i + k].x, uv[i + k].y, uv2[i + k].x))
		p.sort_custom(func(x: Vector3, y: Vector3) -> bool: return x.y < y.y)
		var bouts := [(p[0] + p[1]) * 0.5, (p[2] + p[3]) * 0.5]
		var cle := str(bouts[0].snappedf(0.01), bouts[1].snappedf(0.01))
		if not vus.has(cle):
			vus[cle] = true
			fils.append([bouts[0], bouts[1], (p[0] - p[1]).length() * 0.5, 3.0 if absf(uv2[i].y - 3.0) < 0.5 else 0.0, col[i]])
	var noir := Color(0.12, 0.13, 0.15)
	for k: float in [-0.21, 0.21]:
		var o := Vector3(k, 0, 0)
		for r in 3:
			fils.append([o, Vector3(k, 0.52, 0.03 - 0.03 * r), 0.009, 0.0, Color(0.62, 0.10, 0.14) if r == 0 else noir])
		for b: Vector3 in [Vector3(k * 0.8, -0.40, -0.16), Vector3(k * 0.72, 0.10, -0.18)]:
			fils.append([o, b, 0.014, 0.0, noir])
		var main_ := Vector3(signf(k) * 0.30, 0.50, -0.10)
		fils.append([main_ + Vector3(0, 0.05, 0), main_ - Vector3(0, 0.05, 0), 0.016, 3.0, Color(0.62, 0.10, 0.14)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for f: Array in fils:
		for s: Array in [[0, 1.0], [0, -1.0], [1, 1.0], [0, 1.0], [1, 1.0], [1, -1.0]]:      # au second bout, le côté s'inverse
			var q: Vector3 = f[1 - s[0]]
			st.set_custom(0, Color(q.x, q.y, q.z, s[1]))
			st.set_uv(Vector2(f[2], 0))
			st.set_uv2(Vector2(0, f[3]))
			st.set_color(f[4])
			st.set_normal(Vector3.UP)
			st.add_vertex(f[s[0]])
	return st.commit()


## Étale la voile derrière le skieur.
func deployer() -> void:
	lacher()
	barreau = 0.0
	gonfle = 0.0
	gite = 0.0
	_gite_v = 0.0
	a_vole = false
	vario = 0.0
	_tangage = 0.0
	_tangage_v = 0.0
	_serre = 0.0
	duree = 0.0
	plat = 0.0
	nom = "Parapente"
	visible = true


func tient(s: Skier) -> bool:
	return s.airborne and gonfle > 0.3 and s.death_time < 0.0


func tick(s: Skier, dt: float, c: Skier.Controls) -> void:
	s.mode = Skier.Mode.GLISSE
	if _pas % 6 == 0:
		var w := s.sky.wind_at(s.pos) if s.sky else Vector3.ZERO
		_air_vu = Vector3(w.x, 0.0, w.z) * VENT
		_haut = s.pos.y - s.station.height_at(s.pos.x, s.pos.z)
	_air = _air.lerp(_air_vu, minf(dt * 4.0, 1.0))
	_pas += 1
	frein = doux(frein, c.brake, 0.30, dt)
	barreau = doux(barreau, c.tuck * (1.0 - frein) if s.airborne else 0.0, 0.35, dt)
	_main = doux(_main, c.steer, 0.16, dt)
	barre = _main * (0.55 + 0.45 * absf(_main))
	if s.airborne and gonfle > 0.5:
		camera = camera.lerp(Vector2(7.5, 1.6), minf(dt * 1.2, 1.0))
		plat = 0.0
		_voler(s, dt)
	else:
		camera = camera.lerp(Vector2(3.5, 0.8), minf(dt * 1.2, 1.0))
		_courir(s, dt, c)
	_tangage_v += (-_tangage * 9.0 - _tangage_v * 5.4) * dt
	_tangage += _tangage_v * dt
	if gonfle > 0.5:
		_heurter(s, dt)
		if _pas % 3 == 0:
			_obstacles(s)


# ---------------------------------------------------------------- skis au sol

## On glisse comme d'habitude ; l'air relatif gonfle la voile, qui monte puis allège les skis.
func _courir(s: Skier, dt: float, c: Skier.Controls) -> void:
	if s.airborne:
		s._air(dt, c)
	else:
		s._glide(dt, c)
	var a := s.vel - _air
	var face := a.dot(s.forward())
	var but := smoothstep(1.0, 3.0, face)
	gonfle = move_toward(gonfle, but, dt * (0.8 if but > gonfle else 0.55))
	gite = lerpf(gite, barre * 0.12 * gonfle, minf(dt * 4.0, 1.0))
	_gite_v = 0.0
	vario = 0.0
	_vite = a.length()
	plat = plat + dt if c.tuck > 0.3 and not s.airborne and s.fall_timer <= 0.0 else 0.0
	if s.airborne or gonfle < 0.6 or s.fall_timer > 0.0:
		return
	s.load_ = minf(s.load_, maxf(1.0 - gonfle * _vite * _vite / (DECOLLE * DECOLLE), 0.1))
	var descend := s.normal.dot(s.forward()) > 0.05
	var veut := not a_vole or c.tuck > 0.3        # une fois posé, on ne repart que si on pousse
	var saute: bool = (c.jump_released or s._released) and _vite > 4.0
	if saute or (veut and gonfle > 0.9 and _vite > (DECOLLE if descend else DECOLLE + 3.0)):
		s._take_off(1.8 if saute else 1.1)
		a_vole = true


# ---------------------------------------------------------------- vol

func _voler(s: Skier, dt: float) -> void:
	a_vole = true
	duree += dt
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

	var a := s.vel - _air
	_vite = maxf(a.length(), 1.0)
	var pente := asin(clampf(a.y / _vite, -1.0, 1.0))
	var cap := atan2(-a.x, -a.z) if Vector2(a.x, a.z).length() > 1.0 else s.yaw

	# --- assiette : ce que demandent les mains, dans la limite de l'élan qui reste
	var perd := _trainee(_vite)
	var but := -_trainee(VOL) + (_vite - VOL) * 0.03                    # mains hautes, elle revient seule à VOL
	but = clampf(but, -0.35, 0.25)
	but = lerpf(but, -PIQUE, barreau)
	var elan := clampf((_vite - LENTE) / (VOL - LENTE), 0.0, 1.0)
	var monte := lerpf(-perd - FREINEE - maxf(LENTE - _vite, 0.0) * 0.12, CABRE, elan)
	but = lerpf(but, monte, frein)
	pente += clampf((but - pente) * (1.0 - exp(-2.8 * dt)), -1.1 * dt, 1.1 * dt)

	# --- vitesse : monter la mange, piquer la rend, la traînée et les virages en prennent
	_vite = maxf(_vite - G * (sin(pente) + perd + FREINEE * frein + 0.05 * barre * barre) * dt, 1.0)

	if s.air_time < ENVOL.y and _vite < VOL:
		_vite += ENVOL.x * dt

	# --- virage : amorti juste ce qu'il faut, ni mollesse ni balancement
	_gite_v += ((barre * (GITE.x + GITE.y * frein) - gite) * PENDULE * PENDULE - _gite_v * 2.0 * PENDULE) * dt
	gite = clampf(gite + _gite_v * dt, -1.2, 1.2)
	var tourne := VIRAGE * G * tan(gite) / maxf(_vite, 9.0)
	cap -= tourne * dt
	s.yaw += wrapf(cap - s.yaw, -PI, PI) * minf(dt * 10.0, 1.0)
	s.turn = lerpf(s.turn, tourne, minf(dt * 8.0, 1.0))
	s.vel = Vector3(-sin(cap) * cos(pente), sin(pente), -cos(cap) * cos(pente)) * _vite + _air

	# --- près de la neige, l'air porte la voile : on se pose en douceur, même sans rien faire
	if _haut < 7.0:
		var n := s.station.normal_at(s.pos.x, s.pos.z, 4.0)
		var chute := (0.8 + 0.6 * maxf(_haut, 0.0)) * (1.0 + barreau - 0.4 * frein)
		s.vel += n * maxf(-s.vel.dot(n) - chute, 0.0) * minf(dt * 12.0, 1.0)

	_tangage_v += ((frein - _frein_vu) * 0.9 - (barreau - _barreau_vu) * 0.5)      # c'est le geste qui balance
	_frein_vu = frein
	_barreau_vu = barreau
	vario = lerpf(vario, s.vel.y, minf(dt * 2.5, 1.0))
	finesse = Vector2(a.x, a.z).length() / maxf(-a.y, 0.1)
	_avancer(s, dt)


## Ce que l'air prend, en part du poids.
static func _trainee(v: float) -> float:
	return minf(TRAINEE.x * v * v + TRAINEE.y / (v * v), 0.5)


func _avancer(s: Skier, dt: float) -> void:
	s.normal = s.normal.lerp(Vector3.UP, minf(dt * 3.0, 1.0)).normalized()
	s.pos += s.vel * dt
	var g := s._support()
	if s.pos.y > g:
		return
	s.pos.y = g
	gite *= 0.3
	s._land()


func _base(s: Skier, cap: float) -> Basis:
	return Basis(Vector3.UP, cap) * Basis(Vector3.BACK, -gite) * Basis(Vector3.RIGHT, _tangage + (1.0 - gonfle) * _couche)


## Volumes durs, à chaque pas : la voile, les suspentes et le pilote glissent le long, jamais au travers.
## La sortie la plus courte décide : on longe un mur, on se pose sur un toit, on reste sous un tablier.
func _heurter(s: Skier, dt: float) -> void:
	_serre = move_toward(_serre, 0.0, dt * 0.7)
	if s.solids == null:
		return
	if _pas % 6 == 0:
		_proches.clear()
		for x in s.solids.near(s.pos.x, s.pos.z, 7.5):
			if x.top > s.pos.y + 0.5 and x.bottom < s.pos.y + 10.0:
				_proches.append(x)
	if _proches.is_empty():
		return
	var choc := 0.0
	var quoi := ""
	var b := _base(s, s.yaw)
	for fois in 4:
		var pire := Vector3.ZERO
		var o := s.pos + ATTACHE
		for c: Array in CORPS:
			var r: float = c[3]
			var p := o + b * Vector3(c[0] * (1.0 - 0.6 * _serre), c[1], c[2])
			for x in _proches:
				var haut := x.top - p.y + r
				var bas := p.y + r - x.bottom
				if haut <= 0.0 or bas <= 0.0:
					continue
				var h := Solids._overlap(x, Vector2(p.x, p.z), r)
				if h == null:
					continue
				var sort := h.push
				if haut < minf(sort.length(), bas):
					sort = Vector3.UP * haut
				elif bas < sort.length() and s.airborne and bas < _haut:
					sort = Vector3.DOWN * bas
				if sort.length_squared() > pire.length_squared():
					pire = sort
					quoi = x.label
		if pire == Vector3.ZERO:
			break
		if not s.airborne:                        # encore au sol : la voile s'accroche et retombe
			gonfle = move_toward(gonfle, 0.0, dt * 2.0)
			s.vel *= 1.0 - minf(dt * 3.0, 1.0)
			Sfx.play("voile_claque", 0.8)
			return
		_serre = minf(_serre + dt * 5.0, 1.0)     # elle se replie contre l'obstacle
		var n := pire.normalized()
		s.pos += pire + n * 0.002
		s.pos.y = maxf(s.pos.y, s.station.height_at(s.pos.x, s.pos.z))
		var face := -s.vel.dot(n)
		if face > 0.0:
			s.vel += n * face * 1.05
			choc = maxf(choc, face)
		if fois == 3:                             # coincée entre deux murs : elle se ferme
			_serre = minf(_serre + dt * 20.0, 1.0)
	if choc > CHOC and s.airborne:
		s._crash(quoi)


## Pente, arbres, remontées et câbles.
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
		if s.lifts and s.lifts.blocks(p, 0.4):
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
		nom = Langue.t("Parapente · %s m/s", ("+" if vario >= 0.0 else "") + Langue.decimal(vario)) if s.airborne and gonfle > 0.5 else "Parapente"
	var vole := s.airborne and gonfle > 0.5
	_vario(vole, delta)
	# Assis dès qu'on est loin de la neige ; les jambes redescendent pour se poser.
	_debout = lerpf(_debout, 0.0 if vole and (_haut > 6.0 or s.vel.y > 0.5) and s.air_time > 0.8 else 1.0, 1.0 - exp(-delta * 2.6))
	_jambes = _jambes.lerp(Vector2(-_gite_v * 0.10, frein * 0.10 + _tangage * 0.6), 1.0 - exp(-delta * 7.0))
	var tire := [clampf(frein + maxf(-barre, 0.0) * 0.6, 0.0, 1.0), clampf(frein + maxf(barre, 0.0) * 0.6, 0.0, 1.0)]
	var mains: Array[Vector3] = []
	for i in 2:
		var k := -1.0 if i == 0 else 1.0
		mains.append(Vector3(k * (0.27 + 0.10 * tire[i]), 1.62 - 0.66 * tire[i], -0.12 - 0.06 * sin(tire[i] * PI)))
	var corps: Basis
	var cap := Basis(Vector3.UP, s.view_yaw)
	if vole or gonfle > 0.25 and s.fall_timer <= 0.0:
		# Du sol à l'air, une seule pose : debout skis à plat, puis assis sous la voile.
		var vers_haut := cap.inverse() * s.normal
		var tenu := Basis(Vector3.BACK, -gite) * Basis(Vector3.RIGHT, -_tangage * 0.4) if vole else Basis(Quaternion(Vector3.UP, vers_haut))
		_dernier = _dernier.slerp(tenu, 1.0 - exp(-delta * 9.0)).orthonormalized()
		corps = cap * _dernier
		var pieds: Array[Vector3] = []
		for k: float in [-1.0, 1.0]:
			var croise := -k * barre * 0.05                      # le genou extérieur passe sur l'autre
			pieds.append(Vector3(k * (0.28 if s.board else 0.15) + (_jambes.x + barre * 0.06) * (1.0 - _debout), lerpf(0.34 + croise + 0.06 * barreau, 0.02, _debout),
				lerpf(-0.56 - 0.12 * barreau, -0.04, _debout) - _jambes.y))
		model.pose_engin(Transform3D(corps, s.view_pos), {"pieds": pieds, "pique": lerpf(0.20 + _jambes.y * 0.8, 0.05, _debout),
			"bassin": Vector3(barre * 0.06, lerpf(0.72, 0.84, _debout), lerpf(0.04, 0.02, _debout)),
			"buste": lerpf(-0.22 + 0.10 * frein, 0.10, _debout), "penche": barre * 0.26, "regard": -barre * 0.75, "mains": mains}, true, false)
	else:
		model.prise = mains if s.fall_timer <= 0.0 else ([] as Array[Vector3])
		model.accroche(true, false)
		model.pose_from(s, c, delta)
		corps = model._root.basis.orthonormalized()
		_dernier = (cap.inverse() * corps).orthonormalized()
	var o := s.view_pos + corps * ATTACHE
	global_transform = Transform3D(Basis.IDENTITY, o)
	_sellette.basis = corps * Basis(Vector3.UP, PI)
	_sellette.visible = _debout < 0.6
	# Étalée, elle repose sur la neige derrière le skieur, quelle que soit la pente.
	var dos := Vector3(sin(s.view_yaw), 0, cos(s.view_yaw)) * HAUT
	var sol := s.station.height_at(o.x + dos.x, o.z + dos.z) + 0.25 - o.y
	_couche = PI * 0.5 - asin(clampf(sol / HAUT, -0.9, 0.9))
	_aile.basis = _base(s, s.view_yaw)
	# Bas des suspentes et commandes : tenus par le pilote, dans le repère de la voile.
	var vers := (_aile.basis * Basis(Vector3.UP, PI)).inverse()
	_toile.set_shader_parameter("pilote", vers * corps * Basis(Vector3.UP, PI))
	_toile.set_shader_parameter("main_g", vers * corps * (mains[0] - ATTACHE))
	_toile.set_shader_parameter("main_d", vers * corps * (mains[1] - ATTACHE))
	var pression := smoothstep(5.0, 12.0, _vite)
	_toile.set_shader_parameter("gonfle", gonfle)
	_toile.set_shader_parameter("serre", _serre)
	_toile.set_shader_parameter("frein_g", tire[0])
	_toile.set_shader_parameter("frein_d", tire[1])
	_toile.set_shader_parameter("flotte", lerpf(1.0, 0.18, pression * gonfle) + _serre * 0.8)


## Bips du variomètre : plus ça monte, plus ils sont hauts et rapprochés. Muet en descente.
func _vario(vole: bool, delta: float) -> void:
	_bip_t -= delta
	if not vole or vario < 0.3 or _bip_t > 0.0:
		return
	_bip_t = lerpf(0.62, 0.24, clampf(vario / 4.0, 0.0, 1.0))
	_bip.pitch_scale = 1.0 + 0.16 * minf(vario, 5.0)
	_bip.volume_db = -21.0
	_bip.play()


## Bip court, partagé avec la marche arrière de la motoneige.
static func note() -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	var d := PackedByteArray()
	d.resize(2 * 2400)
	for i in 2400:
		var env := smoothstep(0.0, 200.0, i) * smoothstep(2400.0, 1500.0, i)
		d.encode_s16(i * 2, int(12000.0 * env * sin(TAU * 620.0 * i / 22050.0)))
	w.data = d
	return w


func sons(s: Skier) -> void:
	Sfx._goal.voile = smoothstep(0.1, 0.8, gonfle) * (0.25 + 0.6 * smoothstep(4.0, 16.0, _vite))
	Sfx._pitch.voile = 0.85 + 0.25 * clampf(_vite / 16.0, 0.0, 1.0)
	if s.airborne:
		Sfx._goal.derapage = 0.0
