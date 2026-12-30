extends Node
## Export d'une station pour l'audit : godot res://tests/audit_export.tscn -- <station> <dossier>
## Parcourt les nœuds réellement construits, sans se fier au code de pose. À lancer avec affichage :
## sans carte graphique, Godot ne sait pas relire le contenu d'un MultiMesh.
## Écrit monde.json (index), maillages.bin et exemplaires.bin (flottants 32 bits), lus par audit_monde.py.

const PAS_LIGNE := 1.0   ## mètres entre deux positions contrôlées d'un véhicule

var w: World
var maillages := {}      ## Mesh -> indice
var index_maillages: Array[Dictionary] = []
var lots: Array[Dictionary] = []
var noms := {}           ## Mesh -> nom du modèle
var f_mailles: FileAccess
var f_poses: FileAccess
var place := 0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var dossier := a[1]
	DirAccess.make_dir_recursive_absolute(dossier)
	Save.persistent = false
	w = World.build(a[0])
	add_child(w)
	f_mailles = FileAccess.open(dossier + "/maillages.bin", FileAccess.WRITE)
	f_poses = FileAccess.open(dossier + "/exemplaires.bin", FileAccess.WRITE)
	for n: StringName in Modeles.noms():
		noms[Modeles.mesh(n)] = String(n)
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_villages()
	_eau()
	for paire: Array in [["remontees", w.lifts], ["village", w.village], ["decor", w.props], ["eau", w.water], ["activites", w.activities]]:
		_parcourir(paire[0], paire[1])
	_foret()
	var doc := {"station": a[0], "maillages": index_maillages, "lots": lots, "textes": _textes(), "lignes": _lignes(),
		"volumes": _volumes(), "batiments": _batiments(), "ronds": _ronds()}
	var f := FileAccess.open(dossier + "/monde.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(doc))
	f.close()
	print("AUDIT export %s : %d lots, %d modèles, %d exemplaires" % [a[0], lots.size(), index_maillages.size(), place])
	get_tree().quit()


## Le village ne monte ses détails qu'autour de la caméra : on les monte tous, par le même chemin.
func _villages() -> void:
	for c: Vector2i in w.village._quartiers:
		var lot := Modeles.Lot.new()
		w.village._composer(Vector3i(c.x, c.y, 2), lot)
		var n := Node3D.new()
		lot.noeuds(n, w.village._pres, 14.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		w.village.add_child(n)


func _eau() -> void:
	w.water.load_around(Vector3.ZERO, 1e6)


func _parcourir(systeme: String, racine: Node) -> void:
	for n: Node in racine.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.is_queued_for_deletion() or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var m := g.material_override as ShaderMaterial
		var shader := m.shader.resource_path.get_file().get_basename() if m and m.shader else ""
		var portee: Variant = m.get_shader_parameter("portee") if m else null
		if shader == "vehicules" or (portee is Vector2 and (portee as Vector2).x > 40.0):
			continue   # véhicules : voir _lignes ; versions lointaines : hors de portée du skieur
		if g is MultiMeshInstance3D:
			_multi(systeme, g, shader)
		elif g is MeshInstance3D and (g as MeshInstance3D).mesh:
			var b := g.global_transform
			_lot(systeme, g, (g as MeshInstance3D).mesh, shader, _ligne(b))


func _multi(systeme: String, n: MultiMeshInstance3D, shader: String) -> void:
	var mm := n.multimesh
	var nombre := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	if nombre == 0 or mm.mesh == null:
		return
	var brut := mm.buffer
	var pas := brut.size() / mm.instance_count
	var libre := 12 + (4 if mm.use_colors else 0) if mm.use_custom_data else -1
	var ici := n.global_transform
	var sortie := PackedFloat32Array()
	for i in nombre:
		var k := i * pas
		var t := Transform3D(Vector3(brut[k], brut[k + 4], brut[k + 8]), Vector3(brut[k + 1], brut[k + 5], brut[k + 9]),
			Vector3(brut[k + 2], brut[k + 6], brut[k + 10]), Vector3(brut[k + 3], brut[k + 7], brut[k + 11]))
		var l := _ligne(ici * t)
		if libre >= 0:
			for j in 4:
				l[12 + j] = brut[k + libre + j]
		sortie.append_array(l)
	_lot(systeme, n, mm.mesh, shader, sortie)


func _ligne(t: Transform3D) -> PackedFloat32Array:
	var b := t.basis
	return PackedFloat32Array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y, b.x.z, b.y.z, b.z.z, t.origin.z, 0, 0, 0, 0])


func _lot(systeme: String, n: Node, m: Mesh, shader: String, poses: PackedFloat32Array) -> void:
	lots.append({"systeme": systeme, "maillage": _maille(m, n), "shader": shader, "debut": place, "nombre": poses.size() / 16,
		"visible": not n is Node3D or (n as Node3D).visible})
	f_poses.store_buffer(poses.to_byte_array())
	place += poses.size() / 16


## Sommets, écarts (uv.x, uv.y, uv2.x), matière (uv2.y) : 7 flottants par sommet, puis les indices.
func _maille(m: Mesh, n: Node) -> int:
	if maillages.has(m):
		return maillages[m]
	var sommets := PackedFloat32Array()
	var indices := PackedInt32Array()
	for s in m.get_surface_count():
		if m is ArrayMesh and (m as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var t := m.surface_get_arrays(s)
		var v: PackedVector3Array = t[Mesh.ARRAY_VERTEX]
		var u: PackedVector2Array = t[Mesh.ARRAY_TEX_UV] if t[Mesh.ARRAY_TEX_UV] else PackedVector2Array()
		var u2: PackedVector2Array = t[Mesh.ARRAY_TEX_UV2] if t[Mesh.ARRAY_TEX_UV2] else PackedVector2Array()
		var base := sommets.size() / 7
		for i in v.size():
			var a := u[i] if i < u.size() else Vector2.ZERO
			var b := u2[i] if i < u2.size() else Vector2.ZERO
			sommets.append_array(PackedFloat32Array([v[i].x, v[i].y, v[i].z, a.x, a.y, b.x, b.y]))
		if t[Mesh.ARRAY_INDEX]:
			for i: int in t[Mesh.ARRAY_INDEX]:
				indices.append(base + i)
		else:
			for i in v.size():
				indices.append(base + i)
	var nom: String = noms.get(m, m.resource_path.get_file().get_basename() if m.resource_path != "" else "")
	if nom == "":
		nom = "%s:%s" % [m.get_class(), n.name if not String(n.name).begins_with("@") else String(n.get_parent().name).trim_prefix("@")]
	index_maillages.append({"nom": nom, "debut": f_mailles.get_position(), "sommets": sommets.size() / 7, "indices": indices.size()})
	f_mailles.store_buffer(sommets.to_byte_array())
	f_mailles.store_buffer(indices.to_byte_array())
	maillages[m] = index_maillages.size() - 1
	return maillages[m]


## Forêt et sous-bois : posés par cellule de 64 m autour de la caméra. On demande toutes les cellules.
func _foret() -> void:
	var s := w.station
	var g := w.forest.undergrowth
	var sources := [["arbre", s.nature.models, w.forest._tree_cell], ["petit", Undergrowth.models(s.id, false), g.small_cell],
		["gros", Undergrowth.models(s.id, true), g.large_cell]]
	var nx := ceili(s.half.x * 2.0 / 64.0)
	var nz := ceili(s.half.y * 2.0 / 64.0)
	for src: Array in sources:
		var tout := {}
		for i in nx:
			for j in nz:
				var c: Dictionary = (src[2] as Callable).call(Vector2i(i, j))
				for m: int in c:
					if not tout.has(m):
						tout[m] = PackedFloat32Array()
					tout[m].append_array(c[m])
		for m: int in tout:
			var maille := Models.mesh(src[1][m], 0)
			noms[maille] = String(src[1][m])
			_lot("foret_" + src[0], w.forest, maille, "tree", tout[m])


func _textes() -> Array:
	var r := []
	for n: Node in w.find_children("*", "Label3D", true, false):
		var l := n as Label3D
		r.append({"texte": l.text, "pose": Array(_ligne(l.global_transform)).slice(0, 12), "face": l.billboard,
			"taille": [l.get_aabb().size.x, l.get_aabb().size.y], "systeme": w.get_path_to(l).get_name(0), "portee": l.visibility_range_end})
	return r


## Remontées : ligne, appuis, et toutes les positions que prennent les véhicules.
func _lignes() -> Array:
	var r := []
	for l: Lift in w.lifts.lifts:
		var maille := -1
		var poses := PackedFloat32Array()
		var debut := place
		var cable := []
		for p in l.pts:
			cable.append([p.x, p.y, p.z])
		if w.lifts._loops.has(l):
			maille = _maille((w.lifts._loops[l].pres as MultiMeshInstance3D).multimesh.mesh, w.lifts)
			for cote: float in [1.0, -1.0]:
				for k in int(l.length / PAS_LIGNE):
					poses.append_array(_ligne(l.at(k * PAS_LIGNE, cote)))
		elif w.lifts._shuttles.has(l):
			var v: Node3D = w.lifts._shuttles[l][0]
			maille = _maille((v.get_child(0) as MultiMeshInstance3D).multimesh.mesh, w.lifts)
			for k in int(l.length / PAS_LIGNE):
				if l.kind == "telepherique":
					for cote: float in [1.0, -1.0]:
						poses.append_array(_ligne(l.at(k * PAS_LIGNE, cote)))
				else:
					var m := clampf(k * PAS_LIGNE, 6.5, l.length - 6.5)
					var a := w.lifts._sur_rail(l, m - 4.5)
					var b := w.lifts._sur_rail(l, m + 4.5)
					if a.distance_to(b) > 1.0:
						poses.append_array(_ligne(Transform3D(Basis.looking_at(b - a), (a + b) * 0.5 + Vector3(0, 0.22, 0))))
		f_poses.store_buffer(poses.to_byte_array())
		place += poses.size() / 16
		var appuis := []
		for k in l.pylons:
			appuis.append([l.supports[k].x, l.supports[k].y, l.supports[k].z])
		r.append({"nom": l.title(), "type": l.kind, "osm": l.info.get("osm", ""), "maillage": maille, "debut": debut, "nombre": poses.size() / 16,
			"cable": cable, "appuis": appuis, "cote": Lift.SIDE[l.kind], "bas": [l.bottom.x, l.bottom.y, l.bottom.z], "haut": [l.top.x, l.top.y, l.top.z]})
	return r


## Volumes durs : [x, z, longueur, largeur, angle, bas, haut, étiquette, registre]. Largeur 0 = cylindre.
func _volumes() -> Array:
	var r := []
	var vus := {}
	for cases: Dictionary in w.solids._cells.values().map(func(liste: Array) -> Dictionary: return {0: liste}):
		for s: Solids.Solid in cases[0]:
			if not vus.has(s):
				vus[s] = true
				var rond := s.kind == Solids.Kind.ROUND
				r.append([s.center.x, s.center.y, s.half.x * 2.0, 0.0 if rond else s.half.y * 2.0, s.angle, s.bottom, s.top, s.label, "solids"])
	for paire: Array in [["village", w.village.get("_cells")], ["gares", w.lifts.get("_cases")]]:
		if paire[1] is Dictionary:
			for liste: Array in (paire[1] as Dictionary).values():
				for b: Array in liste:
					r.append([b[0], b[1], b[2], b[3], b[4], -1e6, 1e6, "Un mur", paire[0]])
	return r


func _batiments() -> Array:
	var r := []
	for liste: Array in w.village._quartiers.values():
		r.append_array(liste)
	return r


## Troncs, souches et rochers tels que le skieur les rencontre : [x, z, rayon].
func _ronds() -> Array:
	var s := w.station
	for i in ceili(s.half.x * 2.0 / 64.0):
		for j in ceili(s.half.y * 2.0 / 64.0):
			s._index_trees(Vector2i(i, j))
	var r := []
	for liste: Array in s._tree_cells.values():
		for v: Vector3 in liste:
			r.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.001)])
	return r