class_name Forest
extends Node3D
## Forêts en trois niveaux de détail. Les positions vivent dans une texture lue par le shader.

const NEAR := 0
const MID := 1
const FAR := 2

var station: StationData
var _materials: Array[ShaderMaterial] = []
var _nodes: Array[Array] = [[], [], []]


func setup(data: StationData, height_tex: Texture2D) -> void:
	station = data
	var tree_tex := ImageTexture.create_from_image(data.tree_image)
	var meshes: Array[Array] = _all_meshes()
	var shader: Shader = load("res://shaders/tree.gdshader")
	for i in 3:
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("tree_data", tree_tex)
		m.set_shader_parameter("height_map", height_tex)
		m.set_shader_parameter("half_size", data.half)
		m.set_shader_parameter("cell", data.cell)
		_materials.append(m)
	var size := float(data.doc.tree_chunk)
	var pools := {}  # un MultiMesh partagé par taille : 64, 128, 256…
	for c: Array in data.doc.tree_chunks:
		var origin := Vector2(c[0], c[1]) * size - data.half
		var mid := origin + Vector2.ONE * size * 0.5
		var lo := 1e9
		var hi := -1e9
		for dx: float in [0.0, 0.5, 1.0]:
			for dz: float in [0.0, 0.5, 1.0]:
				var h := data.height_at(origin.x + dx * size, origin.y + dz * size)
				lo = minf(lo, h)
				hi = maxf(hi, h)
		var first := int(c[2])
		for kind in 3:  # une plage par essence : aucun sommet calculé pour rien
			var total := int(c[4 + kind])
			if total == 0:
				continue
			for lod in 3:
				_add_node(pools, meshes, lod, kind, first, total, origin, mid, lo, hi)
			first += total
	set_quality(Save.settings.quality)


func _add_node(pools: Dictionary, meshes: Array[Array], lod: int, kind: int, first: int, total: int,
		origin: Vector2, mid: Vector2, lo: float, hi: float) -> void:
	var size := float(station.doc.tree_chunk)
	var count := total if lod < FAR else ceili(total / 3.0)
	var bucket := 16
	while bucket < count:  # paliers 16, 24, 32, 48, 64… : peu de MultiMesh, peu de gaspillage
		bucket = bucket * 3 / 2 if bucket & (bucket - 1) == 0 else bucket * 4 / 3
	var key := [lod, kind, bucket]
	if not pools.has(key):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[lod][kind]
		mm.instance_count = bucket
		pools[key] = mm
	var node := MultiMeshInstance3D.new()
	node.multimesh = pools[key]
	node.material_override = _materials[lod]
	node.position = Vector3(mid.x, 0, mid.y)
	node.custom_aabb = AABB(Vector3(-size * 0.5 - 4, lo - 40, -size * 0.5 - 4), Vector3(size + 8, hi - lo + 80, size + 8))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == NEAR else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_instance_shader_parameter("chunk_origin", origin)
	node.set_instance_shader_parameter("first", first)
	node.set_instance_shader_parameter("count", count)
	add_child(node)
	_nodes[lod].append(node)


## Renvoie la distance où la couleur du sol remplace les arbres.
func set_quality(q: int) -> float:
	var near: float = [130.0, 190.0, 260.0, 380.0][q]
	var mid: float = [600.0, 900.0, 1400.0, 2200.0][q]
	var far: float = [2200.0, 3500.0, 5000.0, 8000.0][q]
	var limits := [[0.0, near], [near, mid], [mid, far]]
	var margin := float(station.doc.tree_chunk) * 0.75
	for lod in 3:
		_materials[lod].set_shader_parameter("dist_min", limits[lod][0])
		_materials[lod].set_shader_parameter("dist_max", limits[lod][1])
		_materials[lod].set_shader_parameter("grow", 1.35 if lod == FAR else 1.0)
		for node: MultiMeshInstance3D in _nodes[lod]:
			node.visibility_range_begin = maxf(float(limits[lod][0]) * 0.92 - margin, 0.0)
			node.visibility_range_end = float(limits[lod][1]) * 1.08 + margin
	return far


func update_view(cam_pos: Vector3) -> void:
	for m in _materials:
		m.set_shader_parameter("cam_pos", cam_pos)


const SNOW := Color(0.95, 0.97, 1.0)
const PINE := Color(0.13, 0.38, 0.33)
const PINE_LIGHT := Color(0.22, 0.52, 0.41)
const BARK := Color(0.42, 0.32, 0.30)
const LARCH := Color(0.74, 0.47, 0.25)
const LARCH_LIGHT := Color(0.86, 0.60, 0.33)
const BIRCH := Color(0.93, 0.91, 0.90)
const TWIG := Color(0.76, 0.66, 0.70)


## [niveau de détail][essence]
func _all_meshes() -> Array[Array]:
	return [_near_mesh(), _mid_mesh(), _far_mesh()]


func _near_mesh() -> Array:
	var k := MeshKit.new()
	# épicéa chargé de neige
	k.cone(Vector3.ZERO, 0.28, 0.2, 1.6, 5, BARK)
	var y := 1.1
	for i in 4:
		var r := 2.05 - i * 0.43
		var h := 2.5 - i * 0.22
		k.cone(Vector3(0, y, 0), r, r * 0.36, h * 0.62, 7, PINE.lerp(PINE_LIGHT, i / 3.0), Color.TRANSPARENT, i * 0.5)
		k.cone(Vector3(0, y + h * 0.40, 0), r * 0.68, 0.0, h * 0.62, 7, SNOW if i % 2 == 1 or i == 3 else PINE_LIGHT.lerp(SNOW, 0.55), Color.TRANSPARENT, i * 0.5 + 0.2)
		y += h * 0.62
	var spruce := k.mesh()
	k = MeshKit.new()  # mélèze d'hiver
	k.cone(Vector3.ZERO, 0.26, 0.05, 8.4, 5, BARK)
	y = 1.9
	for i in 5:
		var r := 1.65 - i * 0.29
		k.cone(Vector3(0, y, 0), r, r * 0.12, 1.15, 6, LARCH.lerp(LARCH_LIGHT, i / 4.0), SNOW, i * 0.7)
		y += 1.22
	var larch := k.mesh()
	k = MeshKit.new()  # bouleau
	k.cone(Vector3.ZERO, 0.2, 0.1, 4.6, 5, BIRCH)
	k.at(Vector3(0, 1.5, 0), Vector3(0.36, 0.12, 0.36), Color(0.3, 0.28, 0.3))
	k.at(Vector3(0, 2.6, 0), Vector3(0.32, 0.1, 0.32), Color(0.3, 0.28, 0.3))
	k.blob(Vector3(0, 5.3, 0), Vector3(1.55, 1.75, 1.5), TWIG, TWIG.lerp(SNOW, 0.6))
	k.blob(Vector3(0.95, 4.1, 0.3), Vector3(1.0, 0.95, 1.0), TWIG.darkened(0.06), TWIG.lerp(SNOW, 0.5))
	k.blob(Vector3(-0.8, 4.4, -0.45), Vector3(0.95, 0.9, 0.95), TWIG.lightened(0.08), TWIG.lerp(SNOW, 0.5))
	return [spruce, larch, k.mesh()]


func _mid_mesh() -> Array:
	var k := MeshKit.new()
	k.cone(Vector3(0, 0.6, 0), 2.0, 0.55, 3.6, 5, PINE)
	k.cone(Vector3(0, 3.6, 0), 1.45, 0.0, 4.2, 5, PINE_LIGHT.lerp(SNOW, 0.5), Color.TRANSPARENT, 0.4)
	var spruce := k.mesh()
	k = MeshKit.new()
	k.cone(Vector3(0, 0.0, 0), 0.25, 0.1, 2.0, 3, BARK)
	k.cone(Vector3(0, 1.6, 0), 1.5, 0.0, 6.6, 5, LARCH.lerp(SNOW, 0.12))
	var larch := k.mesh()
	k = MeshKit.new()
	k.cone(Vector3.ZERO, 0.2, 0.12, 4.2, 3, BIRCH)
	k.cone(Vector3(0, 3.0, 0), 1.0, 1.55, 1.7, 5, TWIG)
	k.cone(Vector3(0, 4.7, 0), 1.55, 0.0, 2.1, 5, TWIG.lerp(SNOW, 0.35))
	return [spruce, larch, k.mesh()]


func _far_mesh() -> Array:
	var k := MeshKit.new()
	k.cone(Vector3.ZERO, 2.1, 0.0, 7.6, 4, PINE.lerp(SNOW, 0.16))
	var spruce := k.mesh()
	k = MeshKit.new()
	k.cone(Vector3.ZERO, 1.7, 0.0, 7.4, 4, LARCH.lerp(SNOW, 0.2))
	var larch := k.mesh()
	k = MeshKit.new()
	k.cone(Vector3(0, 1.5, 0), 1.7, 0.0, 5.2, 4, TWIG.lerp(SNOW, 0.2))
	return [spruce, larch, k.mesh()]
