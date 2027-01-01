extends Node
## Progression et réglages. Tout tient dans un fichier JSON lisible.
## Jeu exporté : la sauvegarde est écrite à côté de l'exécutable (rien sur C: si le jeu est sur D:).

const DEFAULTS := {
	"volume": 0.8, "music": 0.5, "quality": 2, "fullscreen": false, "camera_shake": true,
	"invert_y": false, "sensitivity": 1.0, "outfit": 0, "gear": "ski", "day_speed": 1.0,
	"ui_scale": 1.0, "reduce_motion": false, "color_shapes": false, "hud_mode": 0, "hints": {},
	"depth_of_field": false, "graphics": {}, "keys": {}, "pad": {}, "wear": {},
	"show_fps": false, "rumble": true, "avalanches": true,
	"meteo_reelle": false, "heure_reelle": false, "updates": true,
	"presentation_tele": true, "joueur": {"nom": "Toi", "pays": "fr", "dossard": 7, "silhouette": 1, "peau": 1, "cheveux": 1},   ## courses façon télé
	"fantomes": 3,             ## épreuves : 0 aucun, 1 record, 2 meneur, 3 les deux
	"langue": "",              ## vide : celle de Windows
	"hors_connexion": false,   ## vrai : le jeu n'envoie aucune demande sur Internet
	"notifications": 1,        ## 0 toutes, 1 essentielles, 2 aucune
	"difficulte_courses": 1,   ## 0 facile, 1 normale, 2 difficile
	"presets": {},             ## tenues du joueur : nom -> {outfit, gear, wear}
}

var settings: Dictionary = DEFAULTS.duplicate(true)
var progress: Dictionary = {"la_bresse_v4": true}
var path := "user://sauvegarde.json"
var persistent := true  ## faux pendant les tests


func _ready() -> void:
	if OS.has_feature("template"):
		var folder := OS.get_executable_path().get_base_dir().path_join("sauvegarde")
		if DirAccess.make_dir_recursive_absolute(folder) == OK:
			var probe := FileAccess.open(folder.path_join(".test"), FileAccess.WRITE)
			if probe:
				probe.close()
				DirAccess.remove_absolute(folder.path_join(".test"))
				path = folder.path_join("sauvegarde.json")
	load_file()
	Langue.poser(settings.langue)


func load_file() -> void:
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		# Fichier abîmé : on le garde de côté plutôt que de l'écraser.
		DirAccess.rename_absolute(path, path + ".abime")
		return
	for key: String in DEFAULTS:
		var value: Variant = (data.get("settings", {}) as Dictionary).get(key, DEFAULTS[key])
		# copie : un dictionnaire pris dans la constante serait en lecture seule
		settings[key] = (value as Dictionary).duplicate(true) if value is Dictionary else value
	settings.quality = int(settings.quality)
	for key: String in ["outfit", "hud_mode", "notifications", "difficulte_courses"]:
		settings[key] = int(settings[key])
	progress = data.get("progress", {})
	_recaler()


## La carte de La Bresse a grandi : son centre a bougé. Les positions déjà notées suivent, une seule fois.
const LA_BRESSE_V4 := Vector2(-447.44, -333.59)

func _recaler() -> void:
	if progress.has("la_bresse_v4"):
		return
	progress["la_bresse_v4"] = true
	var ici: Dictionary = progress.get("la_bresse", {})
	var points: Array = [ici.get("repere", {})]
	var reprise: Variant = progress.get("reprise")
	if reprise is Dictionary and reprise.get("station") == "la_bresse":
		points.append(reprise)
	for p: Dictionary in points:
		if p.has("x") and p.has("z"):
			p["x"] = float(p.x) + LA_BRESSE_V4.x
			p["z"] = float(p.z) + LA_BRESSE_V4.y
	for l: Array in ici.get("traces", []):
		for i in l.size():
			l[i] = roundi(float(l[i]) + LA_BRESSE_V4[i % 2])


func store() -> void:
	if not persistent:
		return
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Sauvegarde impossible : " + path)
		return
	f.store_string(JSON.stringify({"version": 1, "settings": settings, "progress": progress}, "\t"))
	f.close()
	DirAccess.rename_absolute(tmp, path)


## Ensemble d'éléments terminés pour une station et une catégorie.
func items(station: String, category: String) -> Dictionary:
	if not progress.has(station):
		progress[station] = {}
	if not progress[station].has(category):
		progress[station][category] = {}
	return progress[station][category]


func done(station: String, category: String, key: String) -> bool:
	return items(station, category).has(key)


## Renvoie vrai si c'est nouveau.
func complete(station: String, category: String, key: String, value: Variant = true) -> bool:
	var set_ := items(station, category)
	var fresh := not set_.has(key)
	set_[key] = value
	if fresh:
		store()
	return fresh


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		store()
