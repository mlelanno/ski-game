class_name Models
extends RefCounted
## Modèles de nature : maillages L0 et L1 des fichiers .glb, partagés par tout le jeu.

const FOLDER := "res://assets/models/nature/"

static var _meshes := {}
static var _catalogue := {}
static var _lock := Mutex.new()


## Maillage d'un modèle ; reconstruit sans les niveaux automatiques de l'import, inutiles ici.
static func mesh(model: String, lod: int) -> ArrayMesh:
	var key := "%s/%d" % [model, lod]
	_lock.lock()
	if not _meshes.has(key):
		var root: Node = (load(FOLDER + model + ".glb") as PackedScene).instantiate()
		for i in 2:
			var source: Mesh = (root.find_child("L%d" % i, true, false) as MeshInstance3D).mesh
			var clean := ArrayMesh.new()
			clean.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(0))
			_meshes["%s/%d" % [model, i]] = clean
		root.free()
	var found: ArrayMesh = _meshes[key]
	_lock.unlock()
	return found


## Gabarits des arbres : case dans l'atlas, demi-largeur, hauteur, rayon du tronc.
static func catalogue() -> Dictionary:
	if _catalogue.is_empty():
		_catalogue = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "catalogue.json"))
	return _catalogue
