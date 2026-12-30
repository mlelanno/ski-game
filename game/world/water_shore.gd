class_name WaterShore
extends RefCounted
## Tronçon de rive d'un lac : la tranche de neige posée au bord de la glace.

var lake: WaterLake
var pts := PackedVector2Array()
var seed_ := 0
var start := 0                   ## rang du premier point sur le tour du lac : deux tronçons voisins se raccordent
var center := Vector2.ZERO
var radius := 0.0
var node: Node3D
var busy := false
var out_arrays := {}
var _dirs := PackedVector2Array()
var _tops := PackedVector3Array()
var _keep := PackedByteArray()


func bound() -> void:
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	center = r.get_center()
	radius = r.size.length() * 0.5


## Fil principal : lit le relief et la neige.
func prepare(water: Water) -> void:
	var n := pts.size()
	_dirs.resize(n)
	_tops.resize(n)
	_keep.resize(n)
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var d := Vector2(t.y, -t.x)
		if lake.sample(pts[i].x + d.x * 3.0, pts[i].y + d.y * 3.0).x > lake.sample(pts[i].x - d.x * 3.0, pts[i].y - d.y * 3.0).x:
			d = -d
		_dirs[i] = d
		_tops[i] = Vector3(water.snow_top(pts[i]), water.snow_top(pts[i] + d * WaterMesh.BANK_OUT), water.snow_top(pts[i] + d * WaterMesh.BANK_MID))
		var s := lake.sample(pts[i].x, pts[i].y)
		_keep[i] = int(s.z < 0.9 and absf(s.x) < lake.px * 1.5 or not lake._edges.is_empty())
		if _keep[i] and water.river_at(pts[i] + d * 0.6):   # la rivière entre à plat dans le lac
			_keep[i] = 0


func build() -> void:
	var foot := PackedFloat32Array()
	foot.resize(pts.size())
	foot.fill(lake.level)
	var marks := PackedFloat32Array()
	for i in pts.size():
		marks.append(start + i)
	var a := WaterMesh.bank(pts, _dirs, _tops, foot, false, 0.6, seed_, true, marks)
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for k in range(0, idx.size(), 3):
		if _keep[idx[k] / WaterMesh.BANK_ROWS]:
			kept.append_array(idx.slice(k, k + 3))
	a[Mesh.ARRAY_INDEX] = kept
	out_arrays = {} if kept.is_empty() else {"bank": a}


func finish(water: Water) -> void:
	node = Node3D.new()
	if out_arrays.has("bank"):
		node.add_child(WaterMesh.instance(out_arrays.bank, water.mat_bank))
	out_arrays = {}
