class_name Village
extends Node3D
## Bâtiments d'OpenStreetMap redessinés en chalets low-poly.

const WALLS := [Color("b9825a"), Color("a56f4c"), Color("c99b6d"), Color("8f6048"), Color("d3b08a")]
const PLASTER := [Color("f3e6d3"), Color("ecd9c6"), Color("e6dfe0")]
const SNOW := Color(0.96, 0.97, 1.0)
const CHUNK := 512.0

var _station: StationData
var _cells := {}   ## Vector2i(64 m) -> Array de bâtiments


func setup(data: StationData) -> void:
	_station = data
	var kits := {}
	for b: Array in data.doc.buildings:
		var chunk := Vector2i(floori(float(b[0]) / CHUNK), floori(float(b[1]) / CHUNK))
		if not kits.has(chunk):
			kits[chunk] = MeshKit.new()
		_build(kits[chunk], data, b)
		var cell := Vector2i(floori(float(b[0]) / 64.0), floori(float(b[1]) / 64.0))
		if not _cells.has(cell):
			_cells[cell] = []
		_cells[cell].append(b)
	for kit: MeshKit in kits.values():
		var node := MeshKit.instance(kit.mesh())
		node.visibility_range_end = 5500.0
		add_child(node)


func _build(k: MeshKit, data: StationData, b: Array) -> void:
	var length: float = b[2]
	var width: float = b[3]
	var wall_h := minf(b[5], 34.0)
	var basis_ := Basis(Vector3.UP, -float(b[4]))
	var low := 1e9
	var high := -1e9
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.5, 0.5]:
			var c := basis_ * Vector3(sx * length, 0, sz * width)
			var h := data.height_at(float(b[0]) + c.x, float(b[1]) + c.z)
			low = minf(low, h)
			high = maxf(high, h)
	var origin := Vector3(b[0], minf(high, low + 3.0), b[1])
	var rnd := absi(hash(Vector2(b[0], b[1])))
	var wood: Color = WALLS[rnd % WALLS.size()]
	var plaster: Color = PLASTER[rnd / 7 % PLASTER.size()]
	var deep := origin.y - low + 1.5
	var xf := Transform3D(basis_, origin)
	var stone_h := minf(2.7, wall_h * 0.5)
	k.box(xf.translated_local(Vector3(0, (stone_h - deep) * 0.5, 0)), Vector3(length, stone_h + deep, width), plaster)
	k.box(xf.translated_local(Vector3(0, (wall_h + stone_h) * 0.5, 0)), Vector3(length + 0.3, wall_h - stone_h, width + 0.3), wood)
	# Toit à deux pans, faîtage dans la longueur, avec une bonne couche de neige.
	var rise := clampf(width * 0.26, 1.0, 5.0)
	for layer in 2:
		var ox := length * 0.5 + (0.9 if layer == 0 else 0.7)
		var oz := width * 0.5 + (0.9 if layer == 0 else 0.7)
		var y := wall_h + (0.0 if layer == 0 else 0.42)
		var col := wood.darkened(0.35) if layer == 0 else SNOW
		var drop := 0.35
		var core := xf * Vector3(0, y - 1.5, 0)
		var ridge := [xf * Vector3(-ox, y + rise, 0), xf * Vector3(ox, y + rise, 0)]
		for s: float in [-1.0, 1.0]:
			var e0 := xf * Vector3(-ox, y - drop, oz * s)
			var e1 := xf * Vector3(ox, y - drop, oz * s)
			k.quad_out(ridge[0], ridge[1], e1, e0, core, col)
			if layer == 1:  # tranche de neige visible
				var d := Vector3(0, -0.4, 0)
				k.quad_out(e0, e1, e1 + d, e0 + d, core, col.darkened(0.06))
		for s: float in [-1.0, 1.0]:  # pignons
			var a := xf * Vector3(ox * s * (0.96 if layer == 0 else 1.0), y + rise, 0)
			var p := xf * Vector3(ox * s * (0.96 if layer == 0 else 1.0), y - drop, -oz)
			var q := xf * Vector3(ox * s * (0.96 if layer == 0 else 1.0), y - drop, oz)
			var c := wood if layer == 0 else SNOW.darkened(0.06)
			k.tri_out(a, p, q, core, c)
	# Fenêtres et balcons
	var glass := Color(0.33, 0.42, 0.55, 0.0)
	var floors := clampi(int(wall_h / 2.9), 1, 8)
	var nx := clampi(int(length / 3.6), 1, 9)
	for f in floors:
		var y := 1.5 + f * 2.9
		if y > wall_h - 0.6:
			break
		for s: float in [-1.0, 1.0]:
			for i in nx:
				var px := (float(i) + 0.5) / nx * length - length * 0.5
				k.box(xf.translated_local(Vector3(px, y, s * (width * 0.5 + 0.12))), Vector3(1.15, 1.15, 0.16), glass)
			if f > 0 and (rnd / 3 + f) % 2 == 0:
				k.box(xf.translated_local(Vector3(0, y - 0.95, s * (width * 0.5 + 0.7))), Vector3(length * 0.92, 0.75, 0.12), wood.lightened(0.18), SNOW)
				k.box(xf.translated_local(Vector3(0, y - 1.3, s * (width * 0.5 + 0.4))), Vector3(length * 0.92, 0.12, 0.8), wood.darkened(0.2))
	if rnd % 3 != 0:
		k.box(xf.translated_local(Vector3(length * 0.22, wall_h + rise * 0.9, width * 0.14)), Vector3(0.9, 2.0, 0.9), plaster.darkened(0.12), SNOW)


## Pousse un point hors des murs. Renvoie Vector3.ZERO si aucun contact.
func push_out(p: Vector3, radius := 0.6) -> Vector3:
	var c := Vector2i(floori(p.x / 64.0), floori(p.z / 64.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for b: Array in _cells.get(c + Vector2i(i, j), []):
				var dx := p.x - float(b[0])
				var dz := p.z - float(b[1])
				var ca := cos(float(b[4]))
				var sa := sin(float(b[4]))
				var lx := dx * ca + dz * sa
				var lz := -dx * sa + dz * ca
				var ox := float(b[2]) * 0.5 + radius - absf(lx)
				var oz := float(b[3]) * 0.5 + radius - absf(lz)
				if ox > 0.0 and oz > 0.0:
					var out := Vector2(ox * signf(lx), 0.0) if ox < oz else Vector2(0.0, oz * signf(lz))
					return Vector3(out.x * ca - out.y * sa, 0, out.x * sa + out.y * ca)
	return Vector3.ZERO


## Vrai si le point est dans un bâtiment (toit compris).
func blocks(p: Vector3, radius: float) -> bool:
	if push_out(p, radius) == Vector3.ZERO:
		return false
	var c := Vector2i(floori(p.x / 64.0), floori(p.z / 64.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for b: Array in _cells.get(c + Vector2i(i, j), []):
				if Vector2(p.x - float(b[0]), p.z - float(b[1])).length() < (float(b[2]) + float(b[3])) * 0.5 + radius \
						and p.y < _station.height_at(b[0], b[1]) + minf(b[5], 34.0) + 6.0:
					return true
	return false
