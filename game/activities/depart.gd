class_name Depart
extends RefCounted
## Le départ d'un coureur, le même pour le joueur et ses rivaux : ramassé derrière la barrette ou aux poignées,
## une grosse poussée des deux bras, trois ou quatre pas de patineur, puis la pente fait le reste.

const TIRE := 0.42                     ## s que dure la poussée des bras
const DUREE := 2.1                     ## s d'élan en tout
const PROMPT := 1.09                   ## poussée bien synchronisée
const TOT := 0.15                      ## s avant et après le signal pour être synchronisé
const TARD := 0.25
const SEUL := 0.35                     ## sans appui, il part de lui-même
const PORTILLON := ["descente", "slalom", "geant"]
const GRILLE := ["course", "parallele"]
const FORCES := {"freeride": 0.75, "flambeaux": 0.7}      ## élan sans portillon, plus léger


## Part de l'élan que donne l'épreuve ; 0 : on part comme on veut.
static func force(genre: String) -> float:
	return 1.0 if genre in PORTILLON or genre in GRILLE else float(FORCES.get(genre, 0.0))


## Vitesse atteinte `t` secondes après le début de la poussée.
static func vitesse(t: float) -> float:
	if t <= 0.0:
		return 0.0
	if t < TIRE:
		return 3.3 * smoothstep(-0.25, 1.0, t / TIRE)
	return lerpf(3.3, 6.2, pow(clampf((t - TIRE) / (1.9 - TIRE), 0.0, 1.0), 0.85))


## Pose et appuis. `t` : temps depuis sa poussée, négatif tant qu'il attend ; `reste` : temps avant le signal.
static func poser(m: SkierModel, s: Skier, foule: Foule, t: float, reste: float, horloge: float, mains: bool) -> void:
	if t > TIRE * 1.2:
		finir(m)
		return
	m.poignees = mains
	if t >= 0.0:
		m.depart = 1.0 + clampf(t / TIRE, 0.0, 1.0)
		return
	var f := s.forward()
	var r := f.cross(Vector3.UP).normalized()
	s.normal = normale(foule, s.pos, f)
	var pret := smoothstep(1.4, 0.35, reste)
	m.depart = lerpf(0.45 + 0.3 * sin(horloge * 3.1), 1.0, pret)
	s.lean = 0.07 * sin(horloge * 1.55) * (1.0 - pret)
	m.prise.clear()
	m.pointes.clear()
	for k: float in [-1.0, 1.0]:
		if mains:
			var p := s.pos + f * 0.45 + r * k * 0.42
			m.pointes.append(Vector3(p.x, foule.sol(p.x, p.z) + 0.99, p.z))
		else:
			var p := s.pos + f * 0.80 + r * k * 0.37
			m.pointes.append(Vector3(p.x, foule.sol(p.x, p.z), p.z))


static func finir(m: SkierModel) -> void:
	m.depart = -1.0
	m.pointes.clear()


## La neige sous les skis, rampe de départ comprise.
static func normale(foule: Foule, p: Vector3, f: Vector3) -> Vector3:
	var n := foule.station.normal_at(p.x, p.z)
	var props := foule.monde.props
	var monte: float = props.ramp_height(p.x + f.x * 0.5, p.z + f.z * 0.5) - props.ramp_height(p.x - f.x * 0.5, p.z - f.z * 0.5)
	return (n / n.y - Vector3(f.x, 0, f.z) * monte).normalized()
