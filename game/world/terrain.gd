class_name Terrain
extends Node3D
## Terrain CDLOD : un quadtree choisit des dalles, un seul MultiMesh les dessine.

const QUADS := 16
const MAX_PATCHES := 3000
const FAR_PATCH := 4000.0        ## dalle du relief lointain (m), 25 mailles de 160 m
const FAR_JOIN := 900.0          ## largeur du raccord autour du domaine (m), comme dans horizon.gdshaderinc
const FAR_TREES := [0, 130, 200, 260]   ## arbres par côté de la grille lointaine, selon la qualité
const FAR_SPACING := 7.0

var station: StationData
var material := ShaderMaterial.new()
var height_tex: ImageTexture
var base_patch := 32.0
var base_range := 200.0
var maps := ReliefMaps.new()
var patches := 0  ## dalles dessinées à la dernière image

var _mm := MultiMesh.new()
var _buffer := PackedFloat32Array()
var _levels := 0
var _bounds: Array[PackedVector2Array] = []   ## min/max par niveau de blocs
var _bound_cols: Array[int] = []
var _planes: Array[Plane] = []
var _absolus: Array[Vector3] = []         ## normales des plans de vue, en valeur absolue
var _portees: Array[float] = []           ## par niveau : carré de la distance où l'on affine
var _bord := Vector2.ZERO
var _etat := []                           ## ce dont dépendait la dernière sélection
var _cam := Vector3.ZERO
var _agl := 0.0
var _block := 0.0
var _heights_of := {}                         ## carré -> min/max, gardé d'une image à l'autre
var _horizon_mat := ShaderMaterial.new()
var _far_trees := MultiMeshInstance3D.new()


func setup(data: StationData) -> void:
	station = data
	_mark_ungroomed(data)
	height_tex = ImageTexture.create_from_image(data.height_image)
	material.shader = load("res://shaders/terrain.gdshader")
	material.set_shader_parameter("height_map", height_tex)
	material.set_shader_parameter("height_lin", height_tex)
	material.set_shader_parameter("surface_map", ImageTexture.create_from_image(data.surface_image))
	material.set_shader_parameter("detail_map", ImageTexture.create_from_image(data.detail_image))
	material.set_shader_parameter("half_size", data.half)
	material.set_shader_parameter("cell", data.cell)
	maps.setup(data, height_tex)
	add_child(maps)
	material.set_shader_parameter("form_map", maps.forms.get_texture())
	material.set_shader_parameter("shade_map", maps.shade.get_texture())
	material.set_shader_parameter("neige_grain", load("res://textures/neige_grain.webp"))
	_paint(material)
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = _patch_mesh()
	_mm.instance_count = MAX_PATCHES
	_mm.visible_instance_count = 0
	_buffer.resize(MAX_PATCHES * 12)
	var node := MultiMeshInstance3D.new()
	node.multimesh = _mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers |= ContactShade.LAYER
	node.custom_aabb = AABB(Vector3(-20000, -500, -20000), Vector3(40000, 7000, 40000))
	add_child(node)
	_build_bounds()
	_horizon()
	set_quality(Save.settings.quality)


func set_quality(q: int) -> void:
	# Le premier niveau descend à 12 cm entre deux sommets en qualité haute : les sillons sont en relief.
	base_patch = [12.0, 4.0, 1.0, 1.0][q]
	base_range = [63.0, 21.0, 8.0, 12.0][q]   # au moins 5,1 dalles, sinon le fondu de niveau casse
	material.set_shader_parameter("detail", [0.0, 0.7, 1.0, 1.0][q])
	material.set_shader_parameter("base_patch", base_patch)
	material.set_shader_parameter("base_range", base_range)
	var side: int = FAR_TREES[q]
	_far_trees.visible = side > 0
	_far_trees.multimesh.visible_instance_count = side * side
	(_far_trees.material_override as ShaderMaterial).set_shader_parameter("side_count", side)
	_horizon_mat.set_shader_parameter("wood_near", maxf(side * FAR_SPACING * 0.5, 1.0))
	_levels = 0
	while base_patch * pow(2, _levels) < maxf(station.half.x, station.half.y) * 2.0:
		_levels += 1


func apply_graphics(g: Dictionary) -> void:
	set_quality(int(g.snow_detail))


## Tout ce qui dessine le sol, du ski à l'horizon.
func materials() -> Array[ShaderMaterial]:
	return [material, _horizon_mat, _far_trees.material_override as ShaderMaterial]


func _patch_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for z in QUADS + 1:
		for x in QUADS + 1:
			v.append(Vector3(x, 0, z))
	for z in QUADS:
		for x in QUADS:
			var a := z * (QUADS + 1) + x
			var b := a + QUADS + 1
			idx.append_array([a, a + 1, b + 1, a, b + 1, b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _build_bounds() -> void:
	var bc := int(station.doc.bounds_cells)
	_block = bc * station.cell
	var w := ceili((station.cols - 1) / float(bc))
	var level := PackedVector2Array()
	for i in range(0, station.block_bounds.size(), 2):
		level.append(Vector2(station.block_bounds[i], station.block_bounds[i + 1]))
	_bounds = [level]
	_bound_cols = [w]
	while level.size() > 1:
		var h := level.size() / w
		var nw := (w + 1) / 2
		var nh := (h + 1) / 2
		var up := PackedVector2Array()
		up.resize(nw * nh)
		up.fill(Vector2(1e9, -1e9))
		for r in h:
			for c in w:
				var k := (r / 2) * nw + c / 2
				var b := level[r * w + c]
				up[k] = Vector2(minf(up[k].x, b.x), maxf(up[k].y, b.y))
		level = up
		w = nw
		_bounds.append(level)
		_bound_cols.append(w)


## Min/max d'altitude d'un carré, lu dans la pyramide de blocs.
func _min_max(x: float, z: float, size: float) -> Vector2:
	var block := float(station.doc.bounds_cells) * station.cell
	var lv := 0
	while block < size and lv < _bounds.size() - 1:
		block *= 2.0
		lv += 1
	var w := _bound_cols[lv]
	var h := _bounds[lv].size() / w
	var out := Vector2(1e9, -1e9)
	var c0 := clampi(int((x + station.half.x) / block), 0, w - 1)
	var c1 := clampi(int((x + size + station.half.x) / block), 0, w - 1)
	var r0 := clampi(int((z + station.half.y) / block), 0, h - 1)
	var r1 := clampi(int((z + size + station.half.y) / block), 0, h - 1)
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			var b := _bounds[lv][r * w + c]
			out = Vector2(minf(out.x, b.x), maxf(out.y, b.y))
	return out


func update_view(cam: Camera3D) -> void:
	_cam = cam.global_position
	_agl = maxf(_cam.y - station.height_at(_cam.x, _cam.z), 0.0)
	var plans := cam.get_frustum()
	var etat := [station, _cam, _agl, base_range, base_patch, _levels, _heights_of.size()]
	if plans != _planes or etat != _etat:           # caméra immobile : les mêmes carrés
		_planes = plans
		_absolus.clear()
		for p in _planes:
			_absolus.append(p.normal.abs())
		_portees.clear()
		for i in _levels + 1:
			_portees.append(pow(base_range * pow(2, i - 1), 2.0) - _agl * _agl)
		_bord = station.half
		patches = 0
		var root := base_patch * pow(2, _levels)
		_select(-root * 0.5, -root * 0.5, root, _levels, Vector2.ZERO, _planes.size())
		_mm.buffer = _buffer
		_mm.visible_instance_count = patches
		etat[6] = _heights_of.size()
		_etat = etat
	material.set_shader_parameter("cam_pos", _cam)
	material.set_shader_parameter("cam_agl", _agl)
	_horizon_mat.set_shader_parameter("cam_pos", _cam)
	# Les arbres lointains ne servent que si leur grille dépasse du domaine.
	var trees := _far_trees.material_override as ShaderMaterial
	var reach := float(trees.get_shader_parameter("side_count")) * FAR_SPACING * 0.5
	_far_trees.visible = reach > 0.0 and not station.inside(_cam.x, _cam.z, reach)
	trees.set_shader_parameter("cam_pos", _cam)


## Direction de l'astre qui éclaire : ombre portée des montagnes.
func set_light(to_light: Vector3) -> void:
	maps.update_light(to_light)
	material.set_shader_parameter("has_maps", 1.0 if maps.ready_frames > 2 else 0.0)


## Pigments de la station.
func _paint(m: ShaderMaterial) -> void:
	var c := Palette.station(station.id)
	# Roche naturelle : la teinte de la station, retenue.
	for key: String in ["rock_a", "rock_b"]:
		var tint: Color = c[key]
		var grey := tint.get_luminance()
		m.set_shader_parameter(key, tint.lerp(Color(grey, grey, grey), 0.7))
	m.set_shader_parameter("roche_paroi", load("res://textures/roche_paroi.webp"))
	m.set_shader_parameter("roche_grain", load("res://textures/roche_grain.webp"))
	m.set_shader_parameter("snow_col", Palette.SNOW_LIT)
	m.set_shader_parameter("forest_col", Palette.SPRUCE)


## Canal alpha de detail.bin : 1 sur les pistes que les données disent non damées (bosses).
## Même règle que pipeline/build.py, qui les laisse hors du masque de damage : `groomed` à faux ou itinéraire.
## Aux croisements, la piste damée l'emporte, sur sa largeur seulement.
func _mark_ungroomed(data: StationData) -> void:
	for groomed: bool in [false, true]:
		for p: Dictionary in data.doc.pistes:
			if (p.get("groomed") != false and p.difficulty != "itineraire") == groomed:
				for line: Array in p.lines:
					for i in range(1, line.size()):
						_stamp(data, Vector2(line[i - 1][0], line[i - 1][1]), Vector2(line[i][0], line[i][1]), groomed)
	for f: Dictionary in Parc.fiches(data.id):       # le snowpark est damé d'un bout à l'autre
		for c: Dictionary in ([f, f.pipe] if f.has("pipe") else [f]):
			_stamp(data, Vector2(c.x, c.z), Vector2(c.x, c.z) + Vector2(c.cx, c.cz) * (float(c.long) + 15.0), true)


func _stamp(data: StationData, a: Vector2, b: Vector2, erase: bool) -> void:
	var img := data.detail_image
	var reach := ceili(17.0 / data.cell)
	var n := maxi(1, ceili(a.distance_to(b) / data.cell))
	for k in n:
		var q := (a.lerp(b, k / float(n)) + data.half) / data.cell
		var c := Vector2i(q.round())
		if c.x < reach or c.y < reach or c.x >= data.cols - reach or c.y >= data.rows - reach:
			continue
		if erase and img.get_pixelv(c).a == 0.0:
			continue
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var o := c + Vector2i(dx, dz)
				var near := clampf(2.4 - Vector2(o).distance_to(q) * data.cell / 7.0, 0.0, 1.0)
				if erase and data.surface_image.get_pixelv(o).r < 0.42:   # à plus de 5 m du damage
					continue
				var px := img.get_pixelv(o)
				var next := minf(px.a, 1.0 - near) if erase else maxf(px.a, near)
				if next != px.a:
					px.a = next
					img.set_pixelv(o, px)


## `cuts` : nombre de plans de vue, en tête de `_planes`, que le carré peut encore traverser.
func _select(x: float, z: float, size: float, level: int, mm: Vector2, cuts: int) -> void:
	var hx := _bord.x
	var hz := _bord.y
	if x > hx or z > hz or x + size < -hx or z + size < -hz or patches >= MAX_PATCHES:
		return
	# Sous la taille d'un bloc de bornes, l'intervalle d'altitude du parent suffit.
	if size >= _block or mm == Vector2.ZERO:
		var key := Vector3(x, z, size)
		var known: Variant = _heights_of.get(key)
		if known == null:
			known = _min_max(x, z, size)
			_heights_of[key] = known
		mm = known
	var half := size * 0.5
	var left := 0
	if cuts > 0:
		var center := Vector3(x + half, (mm.x + mm.y) * 0.5, z + half)
		var ext := Vector3(half, (mm.y - mm.x) * 0.5 + 2.0, half)
		for i in cuts:
			var d := _planes[i].distance_to(center)
			var r := _absolus[i].dot(ext)
			if d > r:
				return
			if d >= -r:
				left = i + 1
	if level > 0:
		var dx := maxf(absf(_cam.x - x - half) - half, 0.0)
		var dz := maxf(absf(_cam.z - z - half) - half, 0.0)
		if dx * dx + dz * dz < _portees[level]:
			_select(x, z, half, level - 1, mm, left)
			_select(x + half, z, half, level - 1, mm, left)
			_select(x, z + half, half, level - 1, mm, left)
			_select(x + half, z + half, half, level - 1, mm, left)
			return
	var s := size / QUADS
	var k := patches * 12
	_buffer[k] = s
	_buffer[k + 3] = x
	_buffer[k + 5] = s
	_buffer[k + 10] = s
	_buffer[k + 11] = z
	patches += 1


## Relief réel autour du domaine : dalles de 160 m de maille au loin, de 40 m contre la limite.
func _horizon() -> void:
	var h: Dictionary = station.doc.horizon
	var half := (int(h.n) - 1) * float(h.cell) * 0.5
	var ex := float(station.doc.exaggeration)
	var tex := ImageTexture.create_from_image(station.horizon_image)
	_horizon_mat.shader = load("res://shaders/horizon.gdshader")
	var trees := ShaderMaterial.new()
	trees.shader = load("res://shaders/horizon_arbres.gdshader")
	for m: ShaderMaterial in [_horizon_mat, trees]:
		for key: String in ["height_map", "surface_map", "half_size", "cell"]:
			m.set_shader_parameter(key, material.get_shader_parameter(key))
		m.set_shader_parameter("horizon_map", tex)
		m.set_shader_parameter("horizon_lin", tex)
		m.set_shader_parameter("grid_step", float(h.cell))
		m.set_shader_parameter("grid_half", half)
		m.set_shader_parameter("treeline", (float(station.doc.treeline_m) - float(station.doc.base_alt)) * ex)
		m.set_shader_parameter("sea_level", (1.0 - float(station.doc.base_alt)) * ex)
		_paint(m)
	var mesh := _far_mesh()
	var n := roundi(half * 2.0 / FAR_PATCH)
	var close := station.half + Vector2.ONE * FAR_JOIN
	for r in n:
		for c in n:
			var corner := Vector2(c, r) * FAR_PATCH - Vector2.ONE * half
			if not _meets(corner, FAR_PATCH, close):
				_far_patch(mesh, corner, FAR_PATCH)
				continue
			for k in 16:
				var small := corner + Vector2(k % 4, k / 4) * FAR_PATCH * 0.25
				var center := small + Vector2.ONE * FAR_PATCH * 0.125
				if not station.inside(center.x, center.y, FAR_PATCH * 0.125 + 50.0):
					_far_patch(mesh, small, FAR_PATCH * 0.25)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _far_tree()
	mm.instance_count = int(FAR_TREES[-1]) ** 2
	var same := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0])
	var all := PackedFloat32Array()
	while all.size() < mm.instance_count * 12:
		all.append_array(all if all.size() > 0 and all.size() * 2 <= mm.instance_count * 12 else same)
	mm.buffer = all
	_far_trees.multimesh = mm
	_far_trees.material_override = trees
	_far_trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_far_trees.custom_aabb = AABB(Vector3(-33000, -4000, -33000), Vector3(66000, 9000, 66000))
	add_child(_far_trees)


func _meets(corner: Vector2, size: float, half: Vector2) -> bool:
	return corner.x < half.x and corner.y < half.y and corner.x + size > -half.x and corner.y + size > -half.y


func _far_patch(mesh: ArrayMesh, corner: Vector2, size: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _horizon_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(corner.x, 0, corner.y)
	node.scale = Vector3(size, 1.0, size)
	node.custom_aabb = AABB(Vector3(0, -4000, 0), Vector3(1, 9000, 1))
	add_child(node)


## Carré de 25 x 25 mailles, entouré d'une jupe (normale vers le bas) qui bouche les fentes.
func _far_mesh() -> ArrayMesh:
	const N := 25
	var v := PackedVector3Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	for z in range(-1, N + 2):
		for x in range(-1, N + 2):
			v.append(Vector3(clampi(x, 0, N) / float(N), 0, clampi(z, 0, N) / float(N)))
			normals.append(Vector3.UP if x == clampi(x, 0, N) and z == clampi(z, 0, N) else Vector3.DOWN)
	for z in N + 2:
		for x in N + 2:
			var a := z * (N + 3) + x
			var b := a + N + 3
			idx.append_array([a, a + 1, b + 1, a, b + 1, b])
	return _mesh_of(v, normals, idx)


## Conifère simple : deux étages en cône, 1 m de haut et de rayon.
func _far_tree() -> ArrayMesh:
	const N := 6
	var v := PackedVector3Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	for tier: Vector3 in [Vector3(0.06, 0.66, 1.0), Vector3(0.42, 1.0, 0.62)]:   # bas, sommet, rayon
		for i in N:
			var base := v.size()
			for k in 2:
				var a := (i + k) / float(N) * TAU
				v.append(Vector3(cos(a) * tier.z, tier.x, sin(a) * tier.z))
				normals.append(Vector3(cos(a), 0.45, sin(a)).normalized())
			v.append(Vector3(0, tier.y, 0))
			normals.append(Vector3(cos((i + 0.5) / N * TAU), 0.8, sin((i + 0.5) / N * TAU)).normalized())
			idx.append_array([base, base + 1, base + 2])
	return _mesh_of(v, normals, idx)


func _mesh_of(v: PackedVector3Array, normals: PackedVector3Array, idx: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
