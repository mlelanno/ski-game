class_name Pieton
extends Pnj
## Quelqu'un à pied : il suit les vrais chemins et le bord des rues, s'arrête, regarde, fait demi-tour.
## Gait place les pieds : celui qui est posé ne bouge plus.

const VIRE := 1.5              ## virage le plus vif (rad/s)

var ligne := PackedVector2Array()
var i := 0
var sens := 1
var porte := false             ## skis sur l'épaule
var allant := 1.3
var _pause := 0.0
var _avant := 20.0
var _ecarte := 0.0             ## cap ajouté pour contourner
var _coince := 0.0
var _vire := 0.0


func partir(l: PackedVector2Array, n: int, dir: int) -> void:
	ligne = l
	i = n
	sens = dir
	s.mode = Skier.Mode.MARCHE
	s.board = false
	allant = randf_range(1.0, 1.15) if porte else randf_range(1.2, 1.5)
	_avant = randf_range(8.0, 50.0)
	_temps = randf() * 40.0
	s.gait.phase = randf()
	var d := (l[clampi(n + dir, 0, l.size() - 1)] - l[n]).normalized()
	placer(Vector3(l[n].x, 0, l[n].y), Vector3(d.x, 0, d.y))
	v = allant


func avancer(dt: float, joueur: Vector3) -> void:
	if _a_terre(dt):
		return
	_temps += dt
	var ici := Vector2(s.pos.x, s.pos.z)
	if ici.distance_to(ligne[i]) < 1.1:
		i += sens
		if i < 0 or i >= ligne.size():
			_au_bout(ici)
	var vers := ligne[i] - ici
	var a := wrapf(s.yaw - atan2(-vers.x, -vers.y) + _ecarte, -PI, PI)      # > 0 : à droite
	var but := allant * maxf(cos(a), 0.25)
	_avant -= dt
	if _avant < 0.0:
		_avant = randf_range(25.0, 80.0)
		_pause = randf_range(3.0, 11.0)
	if _pause > 0.0:
		_pause -= dt
		but = 0.0
	_pense -= dt
	if _pense < 0.0:
		_pense = 0.25
		_voir(ici, joueur)
	but *= 1.0 - _prudence
	v = move_toward(v, but, 1.3 * dt)
	_vire = move_toward(_vire, clampf(a * 2.4, -VIRE, VIRE) * smoothstep(0.0, 0.35, v), 5.0 * dt)
	s.yaw = wrapf(s.yaw - _vire * dt, -PI, PI)
	var p := s.pos + Vector3(-sin(s.yaw), 0, -cos(s.yaw)) * v * dt
	var bute := foule.obstacle(p, 0.32)
	if bute != Vector3.ZERO:
		p += bute
	_coince = _coince + dt if v < 0.15 and _pause <= 0.0 or bute != Vector3.ZERO else 0.0
	if _coince > 2.5:                 # rien à faire ici : demi-tour
		_coince = 0.0
		sens = -sens
		i = clampi(i + sens, 0, ligne.size() - 1)
	p.y = foule.sol(p.x, p.z)
	s.vel = (p - s.pos) / maxf(dt, 0.001)
	s.normal = s.normal.lerp(foule.station.normal_at(p.x, p.z), 1.0 - exp(-6.0 * dt)).normalized()
	s.pos = p
	s.view_pos = p
	s.view_yaw = s.yaw
	s.turn = _vire
	s.gait.advance(dt, p, s.yaw, v, s.normal, Gait.Kind.WALK)
	s.push_phase = s.gait.phase
	if p.distance_squared_to(joueur) < 900.0 and foule.monde:
		for m: Array in s.gait.marks:
			foule.monde.snow.gait_mark(m, 0.02)
	s.gait.marks.clear()
	var tete := 1.6 * sin(_temps * 0.5 + graine) if v < 0.2 else 0.7 * sin(_temps * 0.31 + graine) * smoothstep(0.5, 0.9, absf(sin(_temps * 0.13 + graine)))
	c.steer = lerpf(c.steer, tete, 1.0 - exp(-3.0 * dt))


## Au bout du chemin : on en prend un autre qui passe ici, sinon on revient sur ses pas.
func _au_bout(ici: Vector2) -> void:
	var autre: Array = foule.pietons.croisement(ici, ligne)
	if autre.is_empty():
		sens = -sens
		i = clampi(i + sens, 0, ligne.size() - 1)
		_pause = randf_range(1.0, 6.0)
		return
	ligne = autre[0]
	i = autre[1]
	sens = 1 if i < ligne.size() / 2 else -1


## Un mur, une voiture ou quelqu'un devant : on s'écarte un peu, on ralentit.
func _voir(ici: Vector2, joueur: Vector3) -> void:
	_prudence = move_toward(_prudence, 0.0, 0.35)
	var f := Vector2(-sin(s.yaw), -cos(s.yaw))
	var gauche := f.orthogonal()
	var ecarte := 0.0
	var q := ici + f * 1.3
	var mur := foule.obstacle(Vector3(q.x, foule.station.height_at(q.x, q.y), q.y), 0.45)
	if mur != Vector3.ZERO:
		ecarte = 0.9 if Vector2(mur.x, mur.z).dot(gauche) < 0.0 else -0.9
		_prudence = maxf(_prudence, 0.4)
	for o in foule.voisins(self, joueur, f, 3.0):
		var d := Vector2(o.x, o.y) - ici
		if d.length() < 2.4 and absf(d.dot(gauche)) < 0.8:
			ecarte = 0.55 if d.dot(gauche) > -0.1 else -0.55
			if d.length() < 1.1:
				_prudence = minf(_prudence + 0.6, 1.0)
	_ecarte = lerpf(_ecarte, ecarte, 0.5)


func allure(_t: float) -> Vector2:
	if v < 0.15:
		return Vector2(Silhouettes.ARRET_PORTE if porte else Silhouettes.ARRET, clampf(-c.steer * 0.7, -1.0, 1.0))
	return Silhouettes.marche(s.push_phase, porte)


func vetir(m: SkierModel) -> void:
	super(m)
	m.porte = porte
	m.droit = true
	m._walk = 1.0
	for n in m._skis + m._poles:
		n.visible = porte
	(m._parts["ChaussuresSouple"] as MeshInstance3D).visible = true
	(m._parts[m._worn.chaussure.forme] as MeshInstance3D).visible = false
	SkierGear.colorie(m._mat("ChaussuresSouple"), {"gant": "#3a2c22" if graine % 3 else "#22252a"})
	(m._parts[m._worn.masque.forme] as MeshInstance3D).visible = false
	var tete: MeshInstance3D = m._parts["CasqueLisse"]
	tete.mesh = Silhouettes.bonnet(tete.mesh)
	var laine := _couleurs[2].to_html(false)
	var zones := {}
	zones[SkierGear.SLOTS[14]] = laine
	SkierGear.colorie(m._mat("CasqueLisse"), zones)
