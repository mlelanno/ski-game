class_name Routes
extends RefCounted
## Routes, chemins, parkings et lampes d'une station (data/stations/<id>/routes.json, fait par pipeline/routes.py).

static var _id := ""
static var _doc := {}


## Gardé pour la dernière station demandée. Appelable depuis le fil de chargement.
static func lire(id: String) -> Dictionary:
	if id != _id:
		var texte := FileAccess.get_file_as_string("res://data/stations/%s/routes.json" % id)
		var lu: Variant = JSON.parse_string(texte) if texte else null
		_doc = lu if lu is Dictionary else {}
		_id = id
	return _doc
