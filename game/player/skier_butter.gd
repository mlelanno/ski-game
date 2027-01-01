class_name SkierButter
extends RefCounted
## Butter : après un petit saut, touche tenue, on glisse en appui sur les spatules ou sur les talons.
## Le cap du skieur reste dans l'axe de la course ; seul le corps pivote, comme en l'air (figure_air.corps_q).
## À la fin, le pivot devient le vrai cap des skis.

var sens := 0.0              ## 1 = spatules (nose), -1 = talons (tail), 0 = rien
var tour := 0.0              ## pivot du corps par rapport au cap (rad, + à droite)
var tour_v := 0.0            ## vitesse du pivot (rad/s)

var _temps := 0.0
var _vrille := 0.0           ## rotation faite pendant ce butter, saut d'entrée compris
var _depart := Vector3.ZERO
var _lent := 0.0             ## secondes passées presque à l'arrêt
var _attend := false         ## une bosse a décollé les skis : le butter reprend s'ils se reposent touche tenue
var _but := 0.0              ## appui demandé au moment de toucher
var _quoi := 1.0             ## appui du butter en cours ou en attente
var _gagne := 0.0
var _biais := Quaternion.IDENTITY      ## inclinaison gardée du vol, qui s'efface
var _c := Skier.Controls.new()


func reset() -> void:
	sens = 0.0
	tour = 0.0
	tour_v = 0.0
	_attend = false
	_but = 0.0


## Un pas en appui. Rend les commandes utiles à la glisse : ni poussée, ni freinage, ni virage.
func tick(s: Skier, dt: float, c: Skier.Controls) -> Skier.Controls:
	_temps += dt
	_lent = _lent + dt if s.speed() < Tuning.BUTTER_ARRET else 0.0
	if (c.tuck if sens > 0.0 else c.brake) < 0.3 or _lent > 1.0 or s.engin or s.mode != Skier.Mode.GLISSE or s.water_kind == Skier.Wet.OPEN:
		finir(s)
		return c
	tour_v = lerpf(tour_v, c.steer * Tuning.BUTTER_TOUR, minf(dt * 4.0, 1.0))
	tour += tour_v * dt
	_vrille += tour_v * dt
	_biais = _biais.slerp(Quaternion.IDENTITY, minf(dt * 10.0, 1.0))
	s.figure_air.corps_q = Basis(Vector3.UP, -tour) * Basis(_biais)
	s.vel = s.vel.move_toward(Vector3.ZERO, lerpf(Tuning.BUTTER_FROTTE.x, Tuning.BUTTER_FROTTE.y, absf(sin(tour))) * dt)
	_c.jump_held = c.jump_held
	return _c


## Point de la neige où les skis appuient.
func contact(s: Skier) -> Vector3:
	var a := s.yaw - tour
	return s.pos + Vector3(-sin(a), 0.0, -cos(a)) * sens * Tuning.BUTTER_CONTACT


# ---------------------------------------------------------------- entrée et sortie

## Juste avant de toucher : le pivot du vol passe au butter, le cap ne bouge pas.
func avant_sol(s: Skier) -> void:
	var a := s.figure_air
	_but = a.pique if s.mode == Skier.Mode.GLISSE and s.engin == null else 0.0
	tour = 0.0
	if _but == 0.0 and not (a.sorti and a.de_travers()):
		return
	tour_v = -a.vitesse.y
	_gagne = a.a_plat()
	tour = a.tour_pose
	_biais = a.corps_q.get_rotation_quaternion()


func apres_sol(s: Skier) -> void:
	if _but == 0.0 or s.fall_timer > 0.0:
		if tour != 0.0:
			_poser(s)
		if _attend and s.fall_timer <= 0.0:
			_annoncer(s)
		reset()
		return
	if _attend and _but != _quoi:      # il a changé d'appui pendant le petit vol
		_annoncer(s)
	if not _attend:
		_temps = 0.0
		_vrille = 0.0
		_depart = s.pos
	_attend = false
	sens = _but
	_quoi = _but
	_vrille += _gagne
	_lent = 0.0
	s.figure_air.corps_q = Basis(Vector3.UP, -tour) * Basis(_biais)
	s.figure_air.noter()


## Les skis quittent la neige : le corps garde son pivot et sa vitesse de rotation.
func envol(s: Skier, saute: bool) -> void:
	if sens == 0.0:
		return
	sens = 0.0
	_attend = not saute
	if saute:
		_annoncer(s)
	s.figure_air.reprendre(tour, tour_v)


func finir(s: Skier, dire := true) -> void:
	if sens == 0.0:
		return
	_poser(s)
	s.turn = tour_v * 0.4
	if dire:
		_annoncer(s)
	reset()


## Le pivot devient le cap ; à plus d'un quart de tour, on glisse en marche arrière.
func _poser(s: Skier) -> void:
	s.yaw = wrapf(s.yaw - tour, -PI, PI)
	s._before_yaw = s.yaw
	s.figure_air.reset()
	s.arriere = Vector2(s.vel.x, s.vel.z).length() > 2.5 and absf(wrapf(s.yaw - atan2(-s.vel.x, -s.vel.z), -PI, PI)) > PI * 0.5


func _annoncer(s: Skier) -> void:
	_attend = false
	var f := {
		"butter": "nose" if _quoi > 0.0 else "tail", "duree": _temps, "flips": 0.0,
		"vrilles": roundf(rad_to_deg(_vrille) / 180.0) * 180.0, "desaxe": false, "grab": "", "air": 0.0, "hauteur": 0.0,
		"distance": Vector2(s.pos.x - _depart.x, s.pos.z - _depart.z).length(), "proprete": 1.0, "reussie": true, "tremplin": false,
	}
	f["nom"] = Figures.nom(f)
	f["points"] = Figures.points(f, [])
	if f.points > 0:
		s.figure.emit(f)
