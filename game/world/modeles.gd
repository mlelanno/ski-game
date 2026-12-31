class_name Modeles
extends RefCounted
## Modèles sculptés dans Blender (outils/blender) et pose en lots.
## Une pièce = matrice (qui étire les ancres), centre de référence, graine et teintes.

const FAMILLES := ["bati/modules", "remontees/modules", "objets/modules", "faune/modules", "engins/modules", "vehicules/modules"]

static var _meshes := {}
static var _materials := {}
static var _lock := Mutex.new()


static func mesh(nom: StringName) -> Mesh:
	_lock.lock()
	if _meshes.is_empty():
		for famille: String in FAMILLES:
			var chemin := "res://assets/models/%s.glb" % famille
			if not ResourceLoader.exists(chemin):
				continue
			var racine: Node = (load(chemin) as PackedScene).instantiate()
			for n: Node in racine.find_children("*", "MeshInstance3D", true, false):
				if _meshes.has(StringName(n.name)):
					push_warning("Deux modèles du même nom : %s (%s)" % [n.name, famille])
				_meshes[StringName(n.name)] = (n as MeshInstance3D).mesh
			racine.free()
	_lock.unlock()
	return _meshes.get(nom)


## Même modèle, mais dont toute la pièce suit l'échelle de la pose. Les pièces ordinaires gardent leur
## épaisseur quand on les étire ; une gare agrandie, elle, doit grandir en bloc, sinon ses murs se détachent.
static func bloc(nom: StringName) -> Mesh:
	var cle := StringName(nom + "_bloc")
	var origine := mesh(nom)
	if origine == null or _meshes.has(cle):
		return _meshes.get(cle)
	var a := origine.surface_get_arrays(0)
	var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	for i in pts.size():
		pts[i] += Vector3(uv[i].x, uv[i].y, uv2[i].x)
		uv[i] = Vector2.ZERO
		uv2[i].x = 0.0
	a[Mesh.ARRAY_VERTEX] = pts
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_lock.lock()
	_meshes[cle] = m
	_lock.unlock()
	return m


static func noms() -> Array:
	mesh(&"corps")
	return _meshes.keys()


## Codes de teintes : a et b choisissent dans les gammes, motif 0 enduit, 1 madriers, 2 bardage, 3 pierre.
static func teintes(a: int, b: int, motif := 0, balcons := false) -> float:
	return float(a | b << 3 | motif << 6 | (512 if balcons else 0))


static func matiere(tints_a: Array, tints_b: Array, portee := Vector2(-1.0, 1e9), shader := "bati") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	m.set_shader_parameter("tints_a", _huit(tints_a))
	m.set_shader_parameter("tints_b", _huit(tints_b))
	m.set_shader_parameter("snow_col", neige())
	m.set_shader_parameter("stone_col", Palette.STONE)
	m.set_shader_parameter("glass_col", Palette.INK.lerp(Palette.WOOD_OLD, 0.4))
	m.set_shader_parameter("sky_col", Palette.SNOW_HALF)
	m.set_shader_parameter("portee", portee)
	return m


## Neige posée sur les objets : même albédo que la neige naturelle du terrain (massif.gdshaderinc).
static func neige() -> Color:
	return (Palette.SNOW_LIT.srgb_to_linear().lerp(Color(0.90, 0.94, 0.98), 0.75) * 0.84).linear_to_srgb()


static func _huit(couleurs: Array) -> PackedColorArray:
	var r := PackedColorArray()
	for i in 8:
		r.append(couleurs[i % couleurs.size()])
	return r


## Accumulateur : une liste d'exemplaires par modèle, puis un MultiMesh par modèle.
class Lot:
	extends RefCounted
	var pieces := {}
	var boite := AABB()
	var vide := true

	func pose(nom: StringName, xf: Transform3D, centre: Vector2, graine: float, t: float) -> void:
		if not pieces.has(nom):
			pieces[nom] = PackedFloat32Array()
		var b := xf.basis
		var o := xf.origin
		pieces[nom].append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y,
			b.x.z, b.y.z, b.z.z, o.z, centre.x, centre.y, graine, t]))
		if vide:
			boite = AABB(o, Vector3.ZERO)
			vide = false
		else:
			boite = boite.expand(o)

	## `ombre` : pour tous ; `portent` (préfixes ou suffixes) : seules ces pièces projettent leur ombre, en version allégée.
	func noeuds(parent: Node3D, mat: Material, marge := 20.0, ombre := GeometryInstance3D.SHADOW_CASTING_SETTING_ON, portent := []) -> void:
		for nom: StringName in pieces:
			var m := Modeles.bloc(StringName(nom.trim_suffix("_bloc"))) if nom.ends_with("_bloc") else Modeles.mesh(nom)
			if m == null:
				push_error("Modèle absent : %s" % nom)
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = m
			mm.instance_count = pieces[nom].size() / 16
			mm.buffer = pieces[nom]
			mm.custom_aabb = boite.grow(marge)
			var n := MultiMeshInstance3D.new()
			n.multimesh = mm
			n.material_override = mat
			n.cast_shadow = ombre
			parent.add_child(n)
			if portent.any(func(p: String) -> bool: return String(nom).contains(p)):
				var leger := Modeles.mesh(StringName(nom + "_m"))
				if leger == null:
					n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					continue
				var mo: MultiMesh = mm.duplicate()
				mo.mesh = leger
				var o := MultiMeshInstance3D.new()
				o.multimesh = mo
				o.material_override = mat
				o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				parent.add_child(o)

