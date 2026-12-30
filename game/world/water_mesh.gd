class_name WaterMesh
extends RefCounted
## Tableaux de maillages de l'eau. Sans état : appelable depuis un fil de travail.

const BANK_ROWS := 10
const BANK_OUT := 1.45                ## la berge passe sous la neige à cette distance de l'eau (m)
const BANK_MID := 0.80


## Bruit lissé à une dimension, 0..1, stable pour une même graine.
static func noise(x: float, seed_: int) -> float:
	var i := floori(x)
	var t := x - i
	t = t * t * (3.0 - 2.0 * t)
	return lerpf(_rand(i, seed_), _rand(i + 1, seed_), t)


static func _rand(i: int, seed_: int) -> float:
	return (hash(Vector2i(i, seed_)) & 0xffff) / 65535.0


## Arrondit une ligne relevée à la main : on coupe les angles sans quitter le tracé.
static func smooth(line: PackedVector2Array, closed: bool, passes := 2) -> PackedVector2Array:
	for k in passes:
		var out := PackedVector2Array()
		var n := line.size()
		if not closed:
			out.append(line[0])
		for i in (n if closed else n - 1):
			var a := line[i]
			var b := line[(i + 1) % n]
			if a.distance_squared_to(b) < 9.0:
				out.append((a + b) * 0.5)
			else:
				out.append(a.lerp(b, 0.25))
				out.append(a.lerp(b, 0.75))
		if not closed:
			out.append(line[n - 1])
		line = out
	return line


static func resample(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array([line[0]])
	var left := step
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var d := a.distance_to(b)
		while d >= left and d > 0.0:
			a = a.lerp(b, left / d)
			out.append(a)
			d -= left
			left = step
		left -= d
	if out.size() < 2 or out[-1].distance_to(line[-1]) > step * 0.4:
		out.append(line[-1])
	return out


## Berge de neige : bourrelet, corniche en surplomb, creux à l'ombre, puis pied de glace dans l'eau.
## `out_dir` : normale vers la terre. `top` : hauteur de la neige au bord, à 1,9 m et à 1,05 m (x, y, z). `foot` : niveau de l'eau.
## `marks` : rang de chaque point dans le cours d'eau, pour que deux tronçons voisins aient la même corniche.
static func bank(edge: PackedVector2Array, out_dir: PackedVector2Array, top: PackedVector3Array, foot: PackedFloat32Array, closed: bool, puff: float, seed_: int, talus := false, marks := PackedFloat32Array()) -> Array:
	var n := edge.size()
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(n * BANK_ROWS)
	cols.resize(n * BANK_ROWS)
	uvs.resize(n * BANK_ROWS)
	var along := 0.0
	for i in n:
		if i > 0:
			along += edge[i].distance_to(edge[i - 1])
		if not marks.is_empty():
			along = marks[i]
		var a := noise(along / 1.7, seed_)
		var b := noise(along / 4.3, seed_ + 7)
		var w := foot[i]
		var t := maxf(top[i].x, w + 0.22)
		var tall := t - w
		var p := puff * (0.45 + b * 0.9)
		var lip := minf((0.10 + 0.42 * a * b) * puff, tall * 0.7)
		var mid := maxf(top[i].z, w + 0.18)
		var rows := [
			[BANK_OUT, maxf(top[i].y, w - 4.0) - 0.12, Color(0, 0, 0)],
			[BANK_MID, mid + 0.02 * p, Color(0, 0, 0)],
			[0.42, lerpf(mid, t, 0.6) + 0.17 * p, Color(0, 0, 0)],
			[-lip * 0.55, t + 0.22 * p, Color(0.05, 0, 0)],
			[-lip, t + 0.05 * p, Color(0.45, 0, 0)],
			[-lip * 0.62, t - minf(0.15, tall * 0.35), Color(1, 0, 0.35)],
			[0.10 * (1.0 - a), lerpf(t, w, 0.55), Color(1, 0, 0.75)],
			[0.03, w + minf(0.12, tall * 0.3), Color(0.8, 0.25, 0.45)],
			[-0.16 - 0.34 * a * minf(puff * 1.1, 1.0), w + 0.045, Color(0, 1, 0.0)],
			[-0.30 - 0.40 * a * minf(puff * 1.1, 1.0), w - 0.25, Color(0, 1, 0.6)],
		]
		if talus and tall > 0.6:   # rive haute : court mur de neige, puis la pente qui a coulé sur la glace
			var more := minf(tall - 0.5, 3.2)
			rows[6] = [0.03, t - 0.36, Color(0.9, 0, 0.6)]
			rows[7] = [-0.12 - 0.1 * b, t - 0.50 - more * 0.08, Color(0.15, 0, 0.1)]
			rows[8] = [-0.25 - more * (1.0 + 0.7 * b), w + 0.10, Color(0, 0, 0)]
			rows[9] = [-0.45 - more * (1.35 + 0.9 * a), w - 0.12, Color(0, 0.35, 0)]
		for r in BANK_ROWS:
			var q := edge[i] + out_dir[i] * float(rows[r][0])
			var k := i * BANK_ROWS + r
			verts[k] = Vector3(q.x, rows[r][1], q.y)
			cols[k] = rows[r][2]
			uvs[k] = Vector2(r / float(BANK_ROWS - 1), along)
	return grid(verts, cols, uvs, n, BANK_ROWS, closed)


## Assemble une grille n x m en tableaux de surface, normales lissées comprises.
static func grid(verts: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, n: int, m: int, closed := false) -> Array:
	var idx := PackedInt32Array()
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	for i in (n if closed else n - 1):
		var a := i * m
		var b := ((i + 1) % n) * m
		for r in m - 1:
			idx.append_array([a + r, b + r, a + r + 1, a + r + 1, b + r, b + r + 1])
	for k in range(0, idx.size(), 3):
		var p := verts[idx[k]]
		var c := (verts[idx[k + 2]] - p).cross(verts[idx[k + 1]] - p)
		for j in 3:
			norms[idx[k + j]] += c
	for i in norms.size():
		norms[i] = norms[i].normalized() if norms[i].length_squared() > 1e-12 else Vector3.UP
	return pack(verts, norms, cols, uvs, idx)


static func pack(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, idx: PackedInt32Array) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = norms
	if not cols.is_empty():
		out[Mesh.ARRAY_COLOR] = cols
	if not uvs.is_empty():
		out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_INDEX] = idx
	return out


static func instance(arrays: Array, material: Material, shadow := true) -> MeshInstance3D:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshKit.instance(m, material)
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static var _models := {}

## Maillage d'un modèle de game/assets/models/eau.
static func model(name_: String) -> Mesh:
	if not _models.has(name_):
		var scene: Node = (load("res://assets/models/eau/%s.glb" % name_) as PackedScene).instantiate()
		_models[name_] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
	return _models[name_]


static func forget_models() -> void:
	_models.clear()
