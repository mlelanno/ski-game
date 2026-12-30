class_name WaterMesh
extends RefCounted
## Tableaux de maillages de l'eau. Sans état : appelable depuis un fil de travail.

const BANK_ROWS := 10
const BANK_OUT := 1.45                ## la berge passe sous la neige à cette distance de l'eau (m)
const BANK_MID := 0.80
const NO_BANK := 0.5                 ## l'autre bras est plus près : les deux eaux se mêlent, sans berge entre elles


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
## `rooms` : place avant l'eau d'un autre bras ; deux berges proches se rejoignent à mi-chemin, sous 0,5 m il n'y en a plus.
## `marks` : rang de chaque point dans le cours d'eau, pour que deux tronçons voisins aient la même corniche.
static func bank(edge: PackedVector2Array, out_dir: PackedVector2Array, top: PackedVector3Array, foot: PackedFloat32Array, closed: bool, puff: float, seed_: int, talus := false, marks := PackedFloat32Array(), rooms := PackedFloat32Array()) -> Array:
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
		var span := share(rooms[i]) if not rooms.is_empty() else 1.0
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
		elif talus:   # rive basse : la neige soufflée coule en pente douce sur la glace, la tranche n'apparaît que par endroits
			var soft := smoothstep(0.25, 0.60, noise(along / 9.0, seed_ + 3))
			var reach := 0.7 + 1.9 * b
			for r in range(3, BANK_ROWS):
				var u := (r - 3) / 6.0
				var h := lerpf(t + 0.03, w - 0.05, u * u * (3.0 - 2.0 * u))
				rows[r] = [lerpf(rows[r][0], -reach * u, soft), lerpf(rows[r][1], h, soft), (rows[r][2] as Color).lerp(Color(0, 0, 0), soft)]
			rows[2][1] = lerpf(rows[2][1], lerpf(mid, t, 0.6) + 0.03, soft)
		for r in BANK_ROWS:
			var q := edge[i] + out_dir[i] * float(rows[r][0]) * (span if r < 3 else 1.0)
			var k := i * BANK_ROWS + r
			verts[k] = Vector3(q.x, rows[r][1], q.y)
			cols[k] = rows[r][2]
			uvs[k] = Vector2(tall, along)
	var out := grid(verts, cols, uvs, n, BANK_ROWS, closed)
	# Le dessus prend la pente du terrain : même lumière que la neige voisine, la berge ne se détache plus.
	var norms: PackedVector3Array = out[Mesh.ARRAY_NORMAL]
	for i in n:
		var a := (i - 1 + n) % n if closed else maxi(i - 1, 0)
		var b := (i + 1) % n if closed else mini(i + 1, n - 1)
		var run := edge[b] - edge[a]
		var rise := clampf((top[b].y - top[a].y) / maxf(run.length(), 0.2), -1.5, 1.5)
		var away := out_dir[i] * clampf((top[i].y - top[i].x) / (BANK_OUT * (maxf(share(rooms[i]), 0.1) if not rooms.is_empty() else 1.0)), -1.5, 1.5) + run.normalized() * rise
		var ground := Vector3(-away.x, 1.0, -away.y).normalized()
		for r in 3:
			var k := i * BANK_ROWS + r
			norms[k] = norms[k].lerp(ground, [1.0, 0.9, 0.55][r]).normalized()
	out[Mesh.ARRAY_NORMAL] = norms
	if not rooms.is_empty():
		var idx: PackedInt32Array = out[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for k in range(0, idx.size(), 3):
			if minf(minf(rooms[idx[k] / BANK_ROWS], rooms[idx[k + 1] / BANK_ROWS]), rooms[idx[k + 2] / BANK_ROWS]) >= NO_BANK:
				kept.append_array(idx.slice(k, k + 3))
		out[Mesh.ARRAY_INDEX] = kept
	return out


static func share(room: float) -> float:
	return clampf(room * 0.5 / BANK_OUT, 0.0, 1.0)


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
