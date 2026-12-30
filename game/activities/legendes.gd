class_name Legendes
extends Node
## Rencontres rares avec de vrais skieurs. Une seule légende attend à la fois dans la station, à son départ ;
## elle s'élance quand le joueur approche. La suivre ou la photographier l'ajoute à la collection.
## Fiches et sources dans data/legendes.json. Elles ne parlent pas : on n'invente pas leurs mots.

const FICHIER := "res://data/legendes.json"
const APPEL := 240.0          ## elle apparaît quand le joueur est à cette distance de son départ
const PRES := 90.0            ## annoncée à cette distance
const SUIVRE := 45.0          ## la suivre, c'est rester à moins de ça
const DUREE := 10.0           ## secondes de poursuite
const LOIN := 900.0
const REPOS := 150.0          ## secondes entre deux rencontres
const VEILLE := 480.0         ## au bout de ce temps, une autre légende prend le tour

signal vue(f: Dictionary)
signal croisee(f: Dictionary)

static var _fiches: Array = []

var foule: Foule
var station: StationData
var fiche := {}               ## celle qui attend ou qui skie
var noeud: Node3D
var _suivi := 0.0
var _repos := 0.0
var _veille := 0.0
var _arret := 0.0
var _annoncee := false
var _avant := Vector3.INF
var _tour := 0


static func fiches() -> Array:
	if _fiches.is_empty():
		_fiches = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	return _fiches


static func de(station_: String) -> Array:
	return fiches().filter(func(f: Dictionary) -> bool: return f.station == station_)


static func connue(id: String) -> bool:
	return Save.done("partout", "legendes", id)


static func trouvees(station_: String) -> int:
	return de(station_).filter(func(f: Dictionary) -> bool: return connue(f.id)).size()


func setup(data: StationData) -> void:
	station = data
	_suivante()


## D'abord celles qu'on n'a pas encore croisées.
func _suivante() -> void:
	var toutes := de(station.id)
	var neuves := toutes.filter(func(f: Dictionary) -> bool: return not connue(f.id))
	var choix := neuves if not neuves.is_empty() else toutes
	fiche = {} if choix.is_empty() else choix[_tour % choix.size()]
	_tour += 1
	_veille = 0.0


func _partir() -> void:
	if noeud:
		foule.congedie(fiche.id)
		noeud = null
	_repos = REPOS
	_suivante()


## Toutes les 0,15 s.
func suivre(pas: float, s: Skier) -> void:
	if foule == null or fiche.is_empty():
		return
	if noeud == null:
		_repos -= pas
		_veille += pas
		var d := Vector2(s.pos.x, s.pos.z).distance_to(Vector2(fiche.x, fiche.z))
		if _repos <= 0.0 and d < APPEL:
			_appeler(s)
		elif _veille > VEILLE and d > LOIN:
			_suivante()
		return
	if not is_instance_valid(noeud):
		noeud = null
		_repos = REPOS
		return
	var d := noeud.position.distance_to(s.pos)
	if d < PRES and not _annoncee:
		_annoncee = true
		vue.emit(fiche)
	if _annoncee and d < SUIVRE and s.speed() > 2.0 and not connue(fiche.id):
		_suivi += pas
		if _suivi >= DUREE:
			prendre()
	_arret = _arret + pas if _avant.is_finite() and noeud.position.distance_to(_avant) < 0.05 else 0.0
	_avant = noeud.position
	if d > LOIN or (_arret > 25.0 and d > 60.0):
		_partir()


func _appeler(s: Skier) -> void:
	# Un peu en contrebas du joueur s'il est déjà au départ, pour qu'il la voie s'élancer.
	var ici := Vector2(fiche.x, fiche.z)
	var pres := foule.autour(ici, 40.0)
	var cap := Vector2.ZERO
	if not pres.is_empty():
		pres.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
		var t: Pnj.Trace = pres[0][0]
		var k := mini(int(pres[0][1]) + 5, t.pts.size() - 2)
		ici = t.pts[k]
		cap = t.pts[k + 1] - t.pts[k]
	if ici.distance_to(Vector2(s.pos.x, s.pos.z)) < 12.0:
		return
	var tenue: Dictionary = (SkierModel.OUTFITS[0].choix as Dictionary).duplicate()
	tenue.merge(fiche.tenue, true)
	noeud = foule.invite(fiche.id, {"nom": fiche.nom, "tenue": tenue, "niveau": fiche.niveau, "style": fiche.style, "board": fiche.board},
		station.ground(ici.x, ici.y), Vector3(cap.x, 0, cap.y).normalized())
	_suivi = 0.0
	_arret = 0.0
	_avant = Vector3.INF
	_annoncee = false
	if noeud == null:
		_repos = REPOS


## La légende rejoint la collection.
func prendre() -> bool:
	if not Save.complete("partout", "legendes", fiche.id):
		return false
	croisee.emit(fiche)
	return true


## Vrai si elle est dans le cadre de la photo.
func dans_le_cadre(cam: Camera3D) -> bool:
	return noeud != null and is_instance_valid(noeud) and noeud.global_position.distance_to(cam.global_position) < 110.0 \
		and cam.is_position_in_frustum(noeud.global_position + Vector3(0, 1.0, 0))
