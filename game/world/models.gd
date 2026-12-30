class_name Models
extends RefCounted
## Modèles de nature : trois niveaux de détail des fichiers .glb, partagés par tout le jeu.

const FOLDER := "res://assets/models/nature/"
const LODS := 3
## Couches de matieres_*.jpg, dans l'ordre d'outils/blender/taille.py.
const LAYERS := ["ecorce", "vieille", "hetre", "bouleau", "schiste", "gneiss", "calcaire", "andesite", "grauwacke"]

static var _meshes := {}
static var _catalogue := {}
static var _volumes := {}
static var _discs := {}
static var _feet := {}
static var _lock := Mutex.new()


## Maillage d'un modèle ; reconstruit sans les niveaux automatiques ni les tangentes de l'import, inutiles ici.
static func mesh(model: String, lod: int) -> ArrayMesh:
	var key := "%s/%d" % [model, lod]
	_lock.lock()
	if not _meshes.has(key):
		var root: Node = (load(FOLDER + model + ".glb") as PackedScene).instantiate()
		for i in LODS:
			var source: Mesh = (root.find_child("L%d" % i, true, false) as MeshInstance3D).mesh
			var a := source.surface_get_arrays(0)
			a[Mesh.ARRAY_TANGENT] = null
			var clean := ArrayMesh.new()
			clean.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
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


## Volumes durs d'un modèle, mesurés sur sa forme : ["rond", x, z, rayon, bas, haut] ou
## ["boite", x, z, longueur, largeur, angle, bas, haut], en mètres, à l'échelle 1.
static func volumes(model: String) -> Array:
	_lock.lock()
	if _volumes.is_empty():
		_volumes = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "volumes.json"))
	var found: Array = _volumes.get(model, [])
	_lock.unlock()
	return found


## Encombrement au sol d'un modèle, en disques (x, z, rayon). Sans volume dur : un petit disque.
static func discs(model: String) -> PackedVector3Array:
	var all := volumes(model)
	_lock.lock()
	if not _discs.has(model):
		var out := PackedVector3Array()
		for v: Array in all:
			if v[0] == "rond":
				out.append(Vector3(v[1], v[2], v[3]))
				continue
			var long := maxf(v[3], v[4]) * 0.5
			var wide := minf(v[3], v[4]) * 0.5
			var d := Vector2.from_angle(float(v[5]) + (0.0 if v[3] >= v[4] else PI / 2.0))
			var n := maxi(1, roundi(long / maxf(wide, 0.05)))
			for i in n:
				var p := Vector2(v[1], v[2]) + d * (long - wide) * (0.0 if n == 1 else lerpf(-1.0, 1.0, i / (n - 1.0)))
				out.append(Vector3(p.x, p.y, wide))
		if out.is_empty():
			out.append(Vector3(0, 0, 0.18))
		_discs[model] = out
	var found: PackedVector3Array = _discs[model]
	_lock.unlock()
	return found


## Pied visible d'un modèle : le point le plus bas de chaque secteur, à l'échelle 1. S'ils sont tous
## enterrés, aucun jour n'apparaît dessous.
static func feet(model: String, sectors := 30) -> PackedVector3Array:
	var points: PackedVector3Array = mesh(model, 0).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if not _feet.has(model) else PackedVector3Array()
	_lock.lock()
	if not _feet.has(model):
		var reach := 0.0
		for p in points:
			if p.y < 0.15:
				reach = maxf(reach, Vector2(p.x, p.z).length())
		var low: Array[Vector3] = []
		low.resize(sectors)
		low.fill(Vector3.INF)
		for p in points:
			var k := int(fposmod(atan2(p.z, p.x), TAU) / TAU * sectors) % sectors
			if p.y < low[k].y and Vector2(p.x, p.z).length() > reach * 0.35:
				low[k] = p
		_feet[model] = PackedVector3Array(low.filter(func(p: Vector3) -> bool: return p != Vector3.INF))
	var found: PackedVector3Array = _feet[model]
	_lock.unlock()
	return found
