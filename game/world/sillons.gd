class_name Sillons
extends RefCounted
## Traces des autres skieurs, creusées dans les mêmes cartes que celles du joueur (voir Tracks).
## Un petit nombre de rubans est gardé : les plus anciens s'effacent, sous la neige fraîche ou hors de portée.

const PAS := 0.4              ## mètres entre deux points
const POINTS := 20
const GARDES := 220
const PRES := 50.0            ## en deçà, le ruban s'allonge à vue

class Suivi:
	var bande: Tracks.Stroke
	var noeud: MeshInstance2D
	var ici := Vector2.INF

var _t: Tracks
var _suivis := {}             ## Pnj -> Suivi
var _finis: Array[MeshInstance2D] = []


func setup(t: Tracks) -> void:
	_t = t


## Un pas de plus pour ce skieur ; `total` : neige tombée, `mou` : enfoncement (m).
func marquer(p: Pnj, distance: float, total: float, mou: float) -> void:
	if p.s.airborne or p.assis or p.v < 0.4 or distance > 200.0:
		lacher(p)
		return
	var q := Vector2(p.s.pos.x, p.s.pos.z)
	var s: Suivi = _suivis.get(p)
	if s == null or s.ici.distance_to(q) > 6.0:
		lacher(p)
		s = Suivi.new()
		s.ici = q
		_ouvrir(s, true)
		_suivis[p] = s
		return
	if s.ici.distance_to(q) < PAS:
		return
	var sens := (q - s.ici).normalized()
	var yaw := p.s.view_yaw
	var droite := Vector3(cos(yaw), 0.0, -sin(yaw))
	var bord := p.s.edge
	if s.bande.points.is_empty():
		s.bande.points.append(_t._shape(s.ici, sens, droite, bord, mou, p.s.board, total))
	s.bande.points.append(_t._shape(q, sens, droite, bord, maxf(mou, 0.012 + 0.02 * absf(bord)), p.s.board, total))
	s.ici = q
	if s.bande.points.size() >= POINTS:
		_dessiner(s)
		_finis.append(s.noeud)
		var fin: Tracks.Point = s.bande.points[-1]
		_ouvrir(s, false)
		s.bande.points.append(fin)
	elif distance < PRES:
		_dessiner(s)


func lacher(p: Pnj) -> void:
	var s: Suivi = _suivis.get(p)
	if s == null:
		return
	_suivis.erase(p)
	if s.bande.points.size() > 1:
		s.bande.ends = true
		_dessiner(s)
		_finis.append(s.noeud)
	else:
		s.noeud.queue_free()
	while _finis.size() > GARDES:
		(_finis.pop_front() as MeshInstance2D).queue_free()


func _ouvrir(s: Suivi, debut: bool) -> void:
	s.bande = Tracks.Stroke.new()
	s.bande.starts = debut
	s.noeud = MeshInstance2D.new()
	s.noeud.material = _t._material
	s.noeud.mesh = ArrayMesh.new()
	_t._root.add_child(s.noeud)
	_t._root.move_child(s.noeud, 0)         # la trace du joueur reste par-dessus


func _dessiner(s: Suivi) -> void:
	_t._build(s.noeud.mesh as ArrayMesh, s.bande)
	_t._behind = [true, true, true]
