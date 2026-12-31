extends Node
## Contrôle de la végétation : chaque modèle, puis chaque exemplaire posé dans chaque station.
## godot --headless --path game res://tests/v3_forets.tscn [-- station,station [une cellule sur N]]

const STATIONS := ["zermatt", "tignes_val_disere", "poiana_brasov", "niseko", "markstein", "jackson_hole"]
const SECTORS := 10

var _bad := 0
var _feet := {}     ## modèle -> point le plus bas de chaque secteur, à l'échelle 1
var _seen := {}
var _step := 1


func _ready() -> void:
	Save.persistent = false
	var a := OS.get_cmdline_user_args()
	_step = int(a[1]) if a.size() > 1 else 1
	_models()
	_margins()
	for id: String in (a[0].split(",") if a.size() > 0 else PackedStringArray(STATIONS)):
		_station(id)
	print("FORÊTS : %s" % ("tout est bon" if _bad == 0 else "%d DÉFAUTS" % _bad))
	get_tree().quit(0 if _bad == 0 else 1)


func _note(kind: String, where: String) -> void:
	_bad += 1
	_seen[kind] = int(_seen.get(kind, 0)) + 1
	if _seen[kind] <= 6:
		print("   DÉFAUT %s : %s" % [kind, where])


## Chaque case de l'atlas lointain garde une marge vide : sinon un tiret du voisin flotte au-dessus des cimes.
func _margins() -> void:
	var im: Image = (load(Models.FOLDER + "atlas_teinte.res") as Texture2D).get_image()
	im.clear_mipmaps()
	im.decompress()
	var trees := Models.catalogue()
	for m: String in trees:
		for view in 8:
			var tile := int(trees[m].tile) + view
			var box := Rect2i(tile % 32 * 128, tile / 32 * 256, 128, 256)
			for i in 256:
				var edge := [Vector2i(i / 2, 0), Vector2i(i / 2, 255), Vector2i(0, i), Vector2i(127, i)]
				if edge.any(func(p: Vector2i) -> bool: return im.get_pixelv(box.position + p).a > 0.1):
					_note("case d'atlas sans marge", "%s, vue %d" % [m, view])
					break


func _models() -> void:
	var names := []
	for f in ResourceLoader.list_directory(Models.FOLDER):
		if f.ends_with(".glb"):
			names.append(f.get_basename())
	var trees := Models.catalogue()
	for m: String in names:
		var before := 1 << 30
		for lod in Models.LODS:
			var mesh := Models.mesh(m, lod)
			var arrays := mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var tris: int = (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			if tris == 0 or tris > before:
				_note("niveau de détail", "%s L%d : %d triangles" % [m, lod, tris])
			before = tris
			if arrays[Mesh.ARRAY_TEX_UV2] == null or arrays[Mesh.ARRAY_COLOR] == null:
				_note("données de sommet", "%s L%d" % [m, lod])
			for n: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
				if absf(n.length() - 1.0) > 0.05:
					_note("normale", "%s L%d" % [m, lod])
					break
			if lod == 0:
				_feet[m] = _foot(points)
				if trees.has(m):
					_trunk(m, arrays, float(trees[m].trunk))
				elif mesh.get_aabb().position.y > 0.02:
					_note("modèle au-dessus du sol", m)
	print("MODÈLES : %d contrôlés sur %d, dont %d arbres, à %d niveaux de détail" % [_feet.size(), names.size(), trees.size(), Models.LODS])


## Le rayon qui arrête le skieur couvre le tronc visible entre les genoux et la tête, sans mur d'air.
func _trunk(m: String, arrays: Array, radius: float) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var far := PackedFloat32Array()
	for i in points.size():
		if uv[i].x < -1.5 and uv[i].y < 0.01 and points[i].y > 0.3 and points[i].y < 1.6:
			far.append(Vector2(points[i].x, points[i].z).length())
	if far.is_empty():
		return
	far.sort()
	var edge := far[int(far.size() * 0.8)]
	if edge > radius + 0.12 + 0.12 or edge < radius - 0.25:
		_note("rayon du tronc", "%s : visible %.2f m, dur %.2f m" % [m, edge, radius + 0.12])


func _foot(points: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var reach := 0.0
	for p in points:
		if p.y < 0.15:
			reach = maxf(reach, Vector2(p.x, p.z).length())
	for k in SECTORS:
		var best := Vector3.INF
		for p in points:
			if int(fposmod(atan2(p.z, p.x), TAU) / TAU * SECTORS) == k and p.y < best.y and Vector2(p.x, p.z).length() > reach * 0.35:
				best = p
		if best != Vector3.INF:
			out.append(best)
	return out


func _station(id: String) -> void:
	_seen.clear()
	var t0 := Time.get_ticks_msec()
	var w := World.build(id)
	var built := Time.get_ticks_msec() - t0
	var st := w.station
	var under := w.forest.undergrowth
	var fixed := under.fixed
	var trees := 0
	var hard := 0
	var plants := 0
	var volumes := w.solids.count
	var spent := 0
	var cells := 0
	var shown := 0
	var last := Vector2i((st.half * 2.0 / 64.0).ceil())
	for i in last.x:
		for j in range(i % _step, last.y, _step):
			var key := Vector2i(i, j)
			var trunks: Array[Vector3] = []
			var found := st.trees_in(key)
			for k in range(0, found.size(), 4):
				var r := 0.12 + float(st.nature.trunk[int(found[k + 3]) >> 3]) * StationData.tree_size(int(found[k + 2]))
				trunks.append(Vector3(found[k], found[k + 1], r))
				_tree(st, fixed, trunks, id)
			trees += trunks.size()
			var t := Time.get_ticks_usec()
			var cell := under.cell(key)
			spent += Time.get_ticks_usec() - t
			cells += 1
			if not cell.hard.is_empty() and shown < 200:
				shown += _drawn(w, cell.hard, id)
			var parts: Array[Array] = []
			for part: Array in cell.hard:
				hard += 1
				_part(w, part, trunks, parts, id)
			for m: int in cell.small:
				var items: PackedFloat32Array = cell.small[m]
				for k in range(0, items.size(), Scatter.STRIDE):
					if items[k + 15] > 0.5:
						continue
					plants += 1
					var p := Vector2(items[k + 3], items[k + 11])
					if st.free_at(p.x, p.y) < 1.0 or st.is_water(p.x, p.y):
						_note("plante sur un passage ou l'eau", "%s %s %s" % [id, under._small[m], p])
	print("%s : une cellule sur %d ; %d pièces dures retrouvées à l'image ; %d arbres, %d rochers et bois durs, %d plantes contrôlés ; %d volumes durs ; monde bâti en %.1f s, cellule en %.2f ms ; défauts : %s" % [
		id, _step, shown, trees, hard, plants, w.solids.count - volumes, built / 1000.0, spent / 1000.0 / maxi(cells, 1), _seen if not _seen.is_empty() else "aucun"])
	w.free()


## Ce qui arrête le skieur est dessiné : chaque pièce dure d'une cellule figure dans la pose autour d'elle.
func _drawn(w: World, hard: Array, id: String) -> int:
	var cam: Vector3 = hard[0][2] + Vector3(0, 2, 0)
	var places := {}
	for s: Scatter in [w.forest.small, w.forest.large]:
		s._gather(cam)
		while s._partial:
			s._gather(cam)
		for level in 3:
			for b: PackedFloat32Array in s._result[0][level]:
				for i in range(0, b.size(), Scatter.STRIDE):
					places[Vector3(b[i + 3], b[i + 7], b[i + 11]).snapped(Vector3.ONE * 0.01)] = true
	var found := 0
	for part: Array in hard:
		var pos: Vector3 = part[2]
		if pos.distance_to(cam) > w.forest.small._reach[2]:
			continue
		if places.has(pos.snapped(Vector3.ONE * 0.01)):
			found += 1
		else:
			_note("dur mais pas dessiné", "%s %s %s" % [id, part[0], pos])
	return found


func _tree(st: StationData, fixed: Solids, trunks: Array[Vector3], id: String) -> void:
	var t: Vector3 = trunks[-1]
	var where := "%s (%.0f, %.0f)" % [id, t.x, t.y]
	if st.free_at(t.x, t.y) < 1.5:
		_note("arbre sur un passage", where)
	if st.is_water(t.x, t.y):
		_note("arbre dans l'eau", where)
	var hit := fixed.touch(st.ground(t.x, t.y), t.z, 3.0)
	if hit != null:
		_note("arbre dans un objet", "%s : %s" % [where, hit.solid.label])
	for i in trunks.size() - 1:
		if Vector2(trunks[i].x - t.x, trunks[i].y - t.y).length() < trunks[i].z + t.z:
			_note("deux arbres au même endroit", where)


func _part(w: World, part: Array, trunks: Array[Vector3], parts: Array[Array], id: String) -> void:
	var st := w.station
	var model: String = part[0]
	var frame: Basis = part[1]
	var pos: Vector3 = part[2]
	var where := "%s %s (%.0f, %.0f)" % [id, model, pos.x, pos.z]
	var size := frame.y.length()
	var upright := model.begins_with("souche") or model.begins_with("chandelle")
	if not upright:     # les souches et chandelles épousent la pente dans le shader
		for p: Vector3 in _feet[model]:
			var q := pos + frame * p
			if q.y > st.height_at(q.x, q.z) + 0.03:
				_note("vide dessous", "%s : %.2f m" % [where, q.y - st.height_at(q.x, q.z)])
				break
	var own: Array[Vector3] = []
	for d in Models.discs(model):
		var q := pos + frame * Vector3(d.x, 0.0, d.y)
		own.append(Vector3(q.x, q.z, d.z * size))
	var crossed := ""
	for o in own:
		if st.free_at(o.x, o.y) < o.z + 0.5:
			crossed = "un passage"
		if st.is_water(o.x, o.y):
			crossed = "l'eau"
		for t in trunks:
			if Vector2(t.x - o.x, t.y - o.y).length() < t.z + o.z:
				crossed = "un arbre"
		for other: Array in parts:
			for t: Vector3 in other:
				if Vector2(t.x - o.x, t.y - o.y).length() < t.z + o.z:
					crossed = "une autre pièce"
		if w.forest.undergrowth.fixed.touch(st.ground(o.x, o.y), o.z, 2.0) != null:
			crossed = "un objet de la station"
	if crossed != "":
		_note("croise " + crossed, where)
	parts.append(own)
	# dur là où il est plein : un skieur qui arrive de quatre côtés est arrêté par toute pièce de plus de 0,5 m
	var tallest := Vector3(0, -1, 0)
	for v: Array in Models.volumes(model):
		var c := pos + frame * Vector3(v[1], (maxf(v[-2], 0.0) + float(v[-1])) * 0.5, v[2])
		c.y = pos.y + (frame * Vector3(v[1], v[-1], v[2])).y
		if c.y - st.height_at(c.x, c.z) > tallest.y:
			tallest = Vector3(c.x, c.y - st.height_at(c.x, c.z), c.z)
	if tallest.y > 0.5 and w.solids.touch(st.ground(tallest.x, tallest.z), 0.45, 1.75) == null:
		_note("traversable", where)
