class_name Legendes
extends Node
## Rencontres rares avec de vrais skieurs. Une seule à la fois dans la station, à son départ, à son heure et par
## son temps ; elle s'élance quand le joueur approche. La suivre ou la photographier l'ajoute à la collection.
## Fiches et sources dans data/legendes.json. Elles ne parlent pas : on n'invente pas leurs mots.

const FICHIER := "res://data/legendes.json"
const APPEL := 240.0          ## elle apparaît quand le joueur est à cette distance de son départ
const PRES := 90.0            ## annoncée à cette distance
const SUIVRE := 45.0          ## la suivre, c'est rester à moins de ça
const DUREE := 10.0           ## secondes de poursuite
const LOIN := 900.0
const CROISER := 12.0         ## la croiser d'aussi près compte quatre fois
const REPOS := 900.0          ## secondes entre deux rencontres
const CIEL := {0: "grand beau", 1: "neige", 3: "ciel voilé", 5: "mer de nuages", 6: "vent fort"}   ## SkyCycle.Weather

signal vue(f: Dictionary)
signal croisee(f: Dictionary)

static var _fiches: Array = []

var foule: Foule
var station: StationData
var ciel: SkyCycle
var fiche := {}               ## celle qui skie
var noeud: Node3D
var _suivi := 0.0
var _repos := 0.0
var _arret := 0.0
var _annoncee := false
var _avant := Vector3.INF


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


func setup(data: StationData, sky: SkyCycle) -> void:
	station = data
	ciel = sky


## Son heure et son temps : des choix du jeu, dits dans l'indice.
static func quand(f: Dictionary) -> String:
	var temps := PackedStringArray()
	for m: float in f.meteo:
		temps.append(Langue.t(CIEL[int(m)]))
	return Langue.t("Entre %d h et %d h, par %s.", [f.heures[0], f.heures[1], Langue.t(" ou ").join(temps)])


func _est_la(f: Dictionary) -> bool:
	return ciel == null or (ciel.hour >= f.heures[0] and ciel.hour < f.heures[1] and float(ciel.weather) in f.meteo)


func _partir() -> void:
	if noeud:
		if is_instance_valid(noeud):
			foule.congedie(fiche.id)
		noeud = null
	_repos = REPOS


## Toutes les 0,15 s.
func suivre(pas: float, s: Skier) -> void:
	if foule == null:
		return
	if noeud == null:
		_repos -= pas
		if _repos > 0.0:
			return
		var ici := Vector2(s.pos.x, s.pos.z)
		for neuve: bool in [true, false]:          # d'abord celles qu'on n'a pas encore croisées
			for f: Dictionary in de(station.id):
				if noeud == null and connue(f.id) != neuve and _est_la(f) and ici.distance_to(Vector2(f.x, f.z)) < APPEL:
					fiche = f
					_appeler(s)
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
		_suivi += pas * (4.0 if d < CROISER else 1.0)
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
		# La piste qui part d'ici, pas celle qui y finit.
		pres.sort_custom(func(a: Array, b: Array) -> bool: return float(a[2]) - 4.0 * mini(a[0].pts.size() - int(a[1]), 40) < float(b[2]) - 4.0 * mini(b[0].pts.size() - int(b[1]), 40))
		var t: Pnj.Trace = pres[0][0]
		var k := mini(int(pres[0][1]) + 5, t.pts.size() - 2)
		while k < t.pts.size() - 2 and (t.pts[k] as Vector2).distance_to(Vector2(s.pos.x, s.pos.z)) < 20.0:
			k += 1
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
