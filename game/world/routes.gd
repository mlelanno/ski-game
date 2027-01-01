class_name Routes
extends RefCounted
## Routes, chemins, parkings et lampes d'une station (data/stations/<id>/routes.bin, fait par pipeline/routes.py).

static var _id := ""
static var _doc := {}


## Gardé pour la dernière station demandée. Appelable depuis le fil de chargement.
static func lire(id: String) -> Dictionary:
	if id != _id:
		_doc = StationData.document("res://data/stations/%s/routes.bin" % id)
		_id = id
	return _doc
